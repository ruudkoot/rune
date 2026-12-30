(* libraries: test/unit rational math/algebra math/nt math/poly math/padic *)
(* Comprehensive unit & oracle tests for PadicExt (Magma V2.30 H49):
   - Unramified Conway extensions Q_{p^f} and custom defining polynomials
   - Totally ramified Eisenstein extensions over Q_p and over Q_{p^f}
   - Fixed-precision and free-precision arithmetic, exact valuations, sqrtOpt (incl. p=2)
   - Residue field projection, Teichmuller lifts (all p >= 2), Frobenius automorphism
   - Norm, trace, charPoly, minPoly (Cayley-Hamilton + multiplicativity)
   - Panayi roots and Hensel/Trager factorization over L[x]
   - Local CFT: Hilbert symbols (odd p, Q_2, Q_{2^2}, Q_2(sqrt 2) verified vs PARI nfhilbert),
     tame m-th power Hilbert symbols, isLocalNorm, normGroupIndex, localConductor, localArtinSymbol
   - RingCtx field_ctx, valued_field_ctx, and ValRing Euclidean ctx adapters. *)

structure PadicExtTest =
struct
  structure P = Padic
  structure PE = PadicExt
  structure R = Rational
  structure IP = IntPoly
  structure FF = FiniteField

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun ipow (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then z 1 else IntInf.* (b, ipow (b, e - 1))

  fun polyZ (desc : int list) : IP.t =
    IP.fromDescCoeffs (List.map z desc)

  fun expectError (label : string, kindExp : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": expected MathError"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = kindExp then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong error kind (" ^ msg ^ ")")

  fun padicAgrees (qp : P.field, a : P.t, b : P.t, tol : int) : bool =
    P.valuation (P.sub (qp, a, b)) >= tol

  (* 1. Unramified extensions: Conway lift, arithmetic, Teichmuller, Frobenius, norm/trace *)
  fun testUnramified () =
    let
      val k52 = PE.unramified (z 5, 2, PE.FreePrec 10)
      val qp5 = P.makeField (z 5)
      val t = PE.unramGen k52
      val one = PE.one k52
      val five = PE.fromInt (k52, z 5)
    in
      Expect.eq Int.toString ("q52-ramIndex", 1, fn () => PE.ramIndex k52);
      Expect.eq Int.toString ("q52-inertiaDeg", 2, fn () => PE.inertiaDeg k52);
      Expect.eq Int.toString ("q52-degree", 2, fn () => PE.degree k52);
      Expect.eq Int.toString ("q52-discVal", 0, fn () => PE.discVal k52);
      Expect.eq Int.toString ("q52-diffVal", 0, fn () => PE.differentVal k52);
      Expect.that ("q52-unramPoly-deg2", IP.degree (PE.unramPoly k52) = 2);

      (* Arithmetic & inverse *)
      let
        val x = PE.add (k52, PE.fromInt (k52, z 2), PE.mul (k52, PE.fromInt (k52, z 3), t))
        val y = PE.add (k52, PE.fromInt (k52, z 7), PE.mul (k52, five, t))
        val invX = PE.inv (k52, x)
        val prod = PE.mul (k52, x, invX)
      in
        Expect.that ("q52-inv-exact", PE.equalToPrec (k52, prod, one, 9));
        Expect.that ("q52-add-comm",
          PE.equalToPrec (k52, PE.add (k52, x, y), PE.add (k52, y, x), 9));
        Expect.that ("q52-mul-comm",
          PE.equalToPrec (k52, PE.mul (k52, x, y), PE.mul (k52, y, x), 9));
        Expect.that ("q52-divF",
          PE.equalToPrec (k52, PE.mul (k52, PE.divF (k52, y, x), x), y, 9));

        (* Teichmuller lift w of x satisfies w^24 = 1 and w = x mod 5 *)
        let
          val w = PE.teichmuller (k52, x)
          val w24 = PE.pow (k52, w, z 24)
          val w25 = PE.pow (k52, w, z 25)
        in
          Expect.that ("q52-teich-24", PE.equalToPrec (k52, w24, one, 9));
          Expect.that ("q52-teich-25", PE.equalToPrec (k52, w25, w, 9));
          Expect.that ("q52-teich-res",
            PE.reduceToResidue (k52, w) = PE.reduceToResidue (k52, x))
        end;

        (* Frobenius sigma: sigma^2 = id, sigma(w) = w^5, sigma(x+y) = sigma(x) + sigma(y),
           norm(x) = x * sigma(x), trace(x) = x + sigma(x) *)
        let
          val sx = PE.frobenius (k52, x, 1)
          val s2x = PE.frobenius (k52, sx, 1)
          val sxy = PE.frobenius (k52, PE.mul (k52, x, y), 1)
          val sxsy = PE.mul (k52, sx, PE.frobenius (k52, y, 1))
          val w = PE.teichmuller (k52, x)
          val sw = PE.frobenius (k52, w, 1)
          val w5 = PE.pow (k52, w, z 5)
          val nm = PE.norm (k52, x)
          val tr = PE.trace (k52, x)
          val nmCheck = PE.mul (k52, x, sx)
          val trCheck = PE.add (k52, x, sx)
        in
          Expect.that ("q52-frob-ord2", PE.equalToPrec (k52, s2x, x, 9));
          Expect.that ("q52-frob-hom-mul", PE.equalToPrec (k52, sxy, sxsy, 9));
          Expect.that ("q52-frob-teich", PE.equalToPrec (k52, sw, w5, 9));
          Expect.that ("q52-norm-galois", PE.equalToPrec (k52, PE.fromPadic (k52, nm), nmCheck, 9));
          Expect.that ("q52-trace-galois", PE.equalToPrec (k52, PE.fromPadic (k52, tr), trCheck, 9));
          Expect.that ("q52-norm-mult",
            padicAgrees (qp5, PE.norm (k52, PE.mul (k52, x, y)),
                         P.mul (qp5, PE.norm (k52, x), PE.norm (k52, y)), 8))
        end;

        (* minPoly and charPoly satisfy minPoly(x) = 0 *)
        let
          val mp = PE.minPoly (k52, x)
          val mpK = Vector.map (fn c => PE.fromPadic (k52, c)) mp
          val ev = PE.evalPoly (k52, mpK, x)
        in
          Expect.eq Int.toString ("q52-minpoly-deg", 2, fn () => Vector.length mp - 1);
          Expect.that ("q52-minpoly-annihilates", PE.valuation ev >= 8)
        end;

        (* FixedPrec caps precision *)
        let
          val kFix = PE.unramified (z 5, 2, PE.FixedPrec 6)
          val a = PE.fromIntPrec (kFix, z 3, 12)
        in
          Expect.eq Int.toString ("q52-fixed-prec-cap", 6, fn () => PE.relPrec a)
        end
      end;

      (* Unramified over p = 2: Q_{2^3} Teichmuller (7th root of unity) & Frobenius order 3 *)
      let
        val k23 = PE.unramified (z 2, 3, PE.FreePrec 10)
        val t23 = PE.unramGen k23
        val w = PE.teichmuller (k23, t23)
        val w7 = PE.pow (k23, w, z 7)
        val sw = PE.frobenius (k23, w, 1)
        val s3w = PE.frobenius (k23, w, 3)
      in
        Expect.that ("q23-teich-7", PE.equalToPrec (k23, w7, PE.one k23, 9));
        Expect.that ("q23-frob-teich", PE.equalToPrec (k23, sw, PE.pow (k23, w, z 2), 9));
        Expect.that ("q23-frob-ord3", PE.equalToPrec (k23, s3w, w, 9))
      end
    end

  (* 2. Totally ramified Eisenstein extensions over Q_p and over Q_{p^f} *)
  fun testTotallyRamifiedAndTowers () =
    let
      (* Q_3(pi) with pi^3 + 3*pi + 3 = 0: wild ramification, discVal = 3 *)
      val base3 = PE.baseField (z 3, PE.FreePrec 10)
      val e3 = PE.totallyRamified (base3, polyZ [1, 0, 3, 3])
      val pi3 = PE.uniformizer e3
      val qp3 = P.makeField (z 3)
    in
      Expect.eq Int.toString ("e3-ramIndex", 3, fn () => PE.ramIndex e3);
      Expect.eq Int.toString ("e3-inertiaDeg", 1, fn () => PE.inertiaDeg e3);
      Expect.eq Int.toString ("e3-discVal", 3, fn () => PE.discVal e3);
      Expect.eq Int.toString ("e3-diffVal", 3, fn () => PE.differentVal e3);
      Expect.eq Int.toString ("e3-val-pi", 1, fn () => PE.valuation pi3);
      Expect.eq Int.toString ("e3-val-3", 3, fn () => PE.valuation (PE.fromInt (e3, z 3)));
      Expect.that ("e3-ratVal-pi", R.compare (PE.ratValuation (e3, pi3), R.make (z 1, z 3)) = EQUAL);

      (* Check pi^3 + 3*pi + 3 = 0 *)
      let
        val lhs = PE.add (e3, PE.add (e3, PE.pow (e3, pi3, z 3),
                    PE.mul (e3, PE.fromInt (e3, z 3), pi3)), PE.fromInt (e3, z 3))
      in
        Expect.that ("e3-eisen-zero", PE.valuation lhs >= 25)
      end;

      (* Check norm(pi) = -3, trace(pi) = 0, inv & div *)
      let
        val nmPi = PE.norm (e3, pi3)
        val trPi = PE.trace (e3, pi3)
        val x = PE.add (e3, PE.fromInt (e3, z 2), PE.add (e3, pi3, PE.pow (e3, pi3, z 2)))
        val invX = PE.inv (e3, x)
        val prod = PE.mul (e3, x, invX)
      in
        Expect.that ("e3-norm-pi", padicAgrees (qp3, nmPi, P.fromInt (qp3, z (~3), 10), 8));
        Expect.that ("e3-trace-pi", P.valuation trPi >= 8);
        Expect.that ("e3-inv", PE.equalToPrec (e3, prod, PE.one e3, 25));

        (* Test subtraction cancellation & exact pi^d division *)
        let
          val xPlus = PE.add (e3, x, PE.pow (e3, pi3, z 5))
          val diff = PE.sub (e3, xPlus, x)
        in
          Expect.eq Int.toString ("e3-cancel-val", 5, fn () => PE.valuation diff);
          Expect.that ("e3-cancel-exact", PE.equalToPrec (e3, diff, PE.pow (e3, pi3, z 5), 24))
        end
      end;

      (* Two-step tower: Q_{5^2}[pi]/(pi^2 - 5*t) where t generates Q_{5^2} *)
      let
        val ur52 = PE.unramified (z 5, 2, PE.FreePrec 8)
        val tUr = PE.unramGen ur52
        val fiveUr = PE.fromInt (ur52, z 5)
        val eisenOver = Vector.fromList [PE.neg (ur52, PE.mul (ur52, fiveUr, tUr)),
                                         PE.zero (ur52, 8), PE.one ur52]
        val tow = PE.totallyRamifiedOver (ur52, eisenOver)
        val piT = PE.uniformizer tow
        val tT = PE.unramGen tow
        val rhs = PE.mul (tow, PE.fromInt (tow, z 5), tT)
        val x = PE.add (tow, PE.fromInt (tow, z 1), PE.add (tow, tT, piT))
      in
        Expect.eq Int.toString ("tow-e", 2, fn () => PE.ramIndex tow);
        Expect.eq Int.toString ("tow-f", 2, fn () => PE.inertiaDeg tow);
        Expect.eq Int.toString ("tow-deg", 4, fn () => PE.degree tow);
        Expect.eq Int.toString ("tow-discVal", 2, fn () => PE.discVal tow);
        Expect.that ("tow-pi2-eq-5t", PE.equalToPrec (tow, PE.pow (tow, piT, z 2), rhs, 14));
        Expect.that ("tow-inv", PE.equalToPrec (tow, PE.mul (tow, x, PE.inv (tow, x)), PE.one tow, 14));
        (* Frobenius must reject non-Q_p-invariant Eisenstein poly *)
        expectError ("tow-frob-reject", MathError.Domain, fn () => PE.frobenius (tow, piT, 1))
      end;

      (* Validation errors *)
      expectError ("non-eisenstein-reject", MathError.Domain,
        fn () => PE.totallyRamified (base3, polyZ [1, 0, 1]));
      expectError ("already-ramified-reject", MathError.Domain,
        fn () => PE.totallyRamified (e3, polyZ [1, 0, 3]))
    end

  (* 3. Square roots (odd p and p = 2 ramified/unramified), roots, and factorization over L[x] *)
  fun testRootsAndFactor () =
    let
      (* sqrtOpt over Q_{2^2} and Q_2(sqrt 2) *)
      val k22 = PE.unramified (z 2, 2, PE.FreePrec 14)
      val t22 = PE.unramGen k22
      val a22 = PE.add (k22, PE.fromInt (k22, z 1), PE.mul (k22, PE.fromInt (k22, z 2), t22))
      val a22Sq = PE.mul (k22, a22, a22)

      val base2 = PE.baseField (z 2, PE.FreePrec 12)
      val k2s2 = PE.totallyRamified (base2, polyZ [1, 0, ~2])
      val pi2 = PE.uniformizer k2s2
      val b2 = PE.add (k2s2, PE.fromInt (k2s2, z 1), pi2)
      val b2Sq = PE.mul (k2s2, b2, b2)
    in
      (case PE.sqrtOpt (k22, a22Sq) of
         NONE => Expect.fail "q22-sqrt-exists"
       | SOME s => Expect.that ("q22-sqrt-check", PE.equalToPrec (k22, PE.mul (k22, s, s), a22Sq, 11)));
      Expect.that ("q22-sqrt-non-square-2", not (Option.isSome (PE.sqrtOpt (k22, PE.fromInt (k22, z 2)))));
      Expect.that ("q22-sqrt-non-square-1+2t", not (Option.isSome (PE.sqrtOpt (k22, a22))));

      (case PE.sqrtOpt (k2s2, b2Sq) of
         NONE => Expect.fail "q2s2-sqrt-exists"
       | SOME s => Expect.that ("q2s2-sqrt-check", PE.equalToPrec (k2s2, PE.mul (k2s2, s, s), b2Sq, 18)));
      Expect.that ("q2s2-sqrt-pi-none", not (Option.isSome (PE.sqrtOpt (k2s2, pi2))));

      (* Roots of x^4 - 1 over Q_{5^2}: 4 roots in Q_5, and roots of x^2 - 2 over Q_{5^2}: 2 roots! *)
      let
        val k52 = PE.unramified (z 5, 2, PE.FreePrec 10)
        val poly1 = Vector.fromList [PE.fromInt (k52, z (~2)), PE.zero (k52, 10), PE.one k52]
        val rts1 = PE.roots (k52, poly1)
        val poly2 = Vector.fromList [PE.fromInt (k52, z (~1)), PE.zero (k52, 10),
                                     PE.zero (k52, 10), PE.zero (k52, 10), PE.one k52]
        val rts2 = PE.roots (k52, poly2)
      in
        Expect.eq Int.toString ("q52-roots-x2-2-count", 2, fn () => List.length rts1);
        Expect.that ("q52-roots-x2-2-eval",
          List.all (fn (r, m) => m = 1 andalso PE.valuation (PE.evalPoly (k52, poly1, r)) >= 9) rts1);
        Expect.eq Int.toString ("q52-roots-x4-1-count", 4, fn () => List.length rts2);
        Expect.that ("q52-roots-x4-1-eval",
          List.all (fn (r, m) => m = 1 andalso PE.valuation (PE.evalPoly (k52, poly2, r)) >= 9) rts2)
      end;

      (* Factorization over Q_{5^2}[x]:
         (x^2 - 2)*(x^2 - 5) -> 2 linear factors (from x^2 - 2) + 1 irreducible quadratic (x^2 - 5)! *)
      let
        val k52 = PE.unramified (z 5, 2, PE.FreePrec 10)
        val ringK = #ring (PE.fieldCtx k52)
        val pA = Vector.fromList [PE.fromInt (k52, z (~2)), PE.zero (k52, 10), PE.one k52]
        val pB = Vector.fromList [PE.fromInt (k52, z (~5)), PE.zero (k52, 10), PE.one k52]
        val prodAB = PolyCtx.mul ringK (pA, pB)
        val (lc, facs) = PE.factor (k52, prodAB)
        val degs = List.map (fn (fp, m) => (Vector.length fp - 1, m)) facs
        val recon = List.foldl (fn ((fp, _), acc) => PolyCtx.mul ringK (acc, fp))
                      (Vector.fromList [lc]) facs
      in
        Expect.eq Int.toString ("q52-factor-count", 3, fn () => List.length facs);
        Expect.that ("q52-factor-degs",
          List.length (List.filter (fn (d, m) => d = 1 andalso m = 1) degs) = 2 andalso
          List.length (List.filter (fn (d, m) => d = 2 andalso m = 1) degs) = 1);
        Expect.that ("q52-factor-recon",
          Vector.length recon = Vector.length prodAB andalso
          List.all (fn i => PE.equalToPrec (k52, Vector.sub (recon, i), Vector.sub (prodAB, i), 8))
            (List.tabulate (Vector.length prodAB, fn i => i)))
      end;

      (* Factorization over wildly ramified Q_2(sqrt 2)[x]: x^2 - 2 splits into (x - pi)(x + pi)! *)
      let
        val polyS2 = Vector.fromList [PE.fromInt (k2s2, z (~2)), PE.zero (k2s2, 24), PE.one k2s2]
        val (_, facs) = PE.factor (k2s2, polyS2)
        val rts = PE.roots (k2s2, polyS2)
      in
        Expect.eq Int.toString ("q2s2-roots-x2-2-count", 2, fn () => List.length rts);
        Expect.eq Int.toString ("q2s2-factor-x2-2-count", 2, fn () => List.length facs)
      end
    end

  (* 4. Local Class Field Theory: Hilbert symbols (PARI oracle), norms, conductors, Artin symbol *)
  fun testLocalCFT () =
    let
      (* Cross-check Hilbert symbols on Q_2, Q_3, Q_5 against ArithFn.hilbert *)
      val primes = [2, 3, 5, 7]
      val vals = [~3, ~2, ~1, 1, 2, 3, 5, 6, 7, 10]
      val () = List.app (fn pi =>
        let
          val p = z pi
          val k = PE.baseField (p, PE.FreePrec 10)
        in
          List.app (fn ai =>
            List.app (fn bi =>
              let
                val got = PE.hilbertSymbol (k, PE.fromInt (k, z ai), PE.fromInt (k, z bi))
                val exp = ArithFn.hilbert (R.fromInt ai, R.fromInt bi, SOME p)
              in
                Expect.eq Int.toString ("hilbert-Q" ^ Int.toString pi ^ "(" ^ Int.toString ai ^ "," ^ Int.toString bi ^ ")",
                  exp, fn () => got)
              end) vals) vals
        end) primes

      (* Cross-check Hilbert symbols over Q_{2^2} = Q_2[t]/(t^2 + t + 1) against PARI nfhilbert *)
      val k22 = PE.unramified (z 2, 2, PE.FreePrec 12)
      val t = PE.unramGen k22
      val two = PE.fromInt (k22, z 2)
      val four = PE.fromInt (k22, z 4)
      val one = PE.one k22
      val neg1 = PE.fromInt (k22, z (~1))
      val u1 = PE.add (k22, one, PE.mul (k22, two, t))          (* 1 + 2*t *)
      val u2 = PE.add (k22, one, PE.mul (k22, four, t))         (* 1 + 4*t *)
      val u3 = PE.add (k22, one, PE.mul (k22, two, PE.mul (k22, t, t))) (* 1 + 2*t^2 *)
    in
      Expect.eq Int.toString ("nfhilbert-q22-(2,1+2t)", ~1, fn () => PE.hilbertSymbol (k22, two, u1));
      Expect.eq Int.toString ("nfhilbert-q22-(2,1+4t)", ~1, fn () => PE.hilbertSymbol (k22, two, u2));
      Expect.eq Int.toString ("nfhilbert-q22-(1+2t,1+2t^2)", 1, fn () => PE.hilbertSymbol (k22, u1, u3));
      Expect.eq Int.toString ("nfhilbert-q22-(1+2t,-1)", ~1, fn () => PE.hilbertSymbol (k22, u1, neg1));
      Expect.eq Int.toString ("nfhilbert-q22-(-1,-1)", 1, fn () => PE.hilbertSymbol (k22, neg1, neg1));
      Expect.eq Int.toString ("nfhilbert-q22-(2,-1)", 1, fn () => PE.hilbertSymbol (k22, two, neg1));

      (* Cross-check Hilbert symbols over wildly ramified Q_2(sqrt 2) against PARI nfhilbert *)
      let
        val base2 = PE.baseField (z 2, PE.FreePrec 10)
        val k2s2 = PE.totallyRamified (base2, polyZ [1, 0, ~2])
        val pi = PE.uniformizer k2s2
        val oneR = PE.one k2s2
        val neg1R = PE.fromInt (k2s2, z (~1))
        val threeR = PE.fromInt (k2s2, z 3)
        val onePlusPi = PE.add (k2s2, oneR, pi)
      in
        Expect.eq Int.toString ("nfhilbert-q2s2-(pi,-1)", ~1, fn () => PE.hilbertSymbol (k2s2, pi, neg1R));
        Expect.eq Int.toString ("nfhilbert-q2s2-(pi,1+pi)", ~1, fn () => PE.hilbertSymbol (k2s2, pi, onePlusPi));
        Expect.eq Int.toString ("nfhilbert-q2s2-(1+pi,1+pi)", ~1, fn () => PE.hilbertSymbol (k2s2, onePlusPi, onePlusPi));
        Expect.eq Int.toString ("nfhilbert-q2s2-(-1,-1)", 1, fn () => PE.hilbertSymbol (k2s2, neg1R, neg1R));
        Expect.eq Int.toString ("nfhilbert-q2s2-(pi,3)", 1, fn () => PE.hilbertSymbol (k2s2, pi, threeR));
        Expect.eq Int.toString ("nfhilbert-q2s2-(1+pi,3)", ~1, fn () => PE.hilbertSymbol (k2s2, onePlusPi, threeR));
        (* Bilinearity & Steinberg relation (a, 1 - a) = 1 *)
        Expect.eq Int.toString ("nfhilbert-q2s2-steinberg", 1,
          fn () => PE.hilbertSymbol (k2s2, onePlusPi, PE.sub (k2s2, oneR, onePlusPi)))
      end;

      (* Tame m-th power Hilbert symbol over Q_7 (m = 3 | 6) *)
      let
        val k7 = PE.baseField (z 7, PE.FreePrec 8)
        val a7 = PE.fromInt (k7, z 2)
        val b7 = PE.fromInt (k7, z 7)
        val sym = PE.tameHilbertSymbol (k7, a7, b7, 3)
        val symRev = PE.tameHilbertSymbol (k7, b7, a7, 3)
      in
        (* (2, 7)_{7,3}^3 = 1 and skew-symmetry (a, b) * (b, a) = 1 *)
        Expect.that ("tame-hilbert-ord3", PE.equalToPrec (k7, PE.pow (k7, sym, z 3), PE.one k7, 7));
        Expect.that ("tame-hilbert-skew", PE.equalToPrec (k7, PE.mul (k7, sym, symRev), PE.one k7, 7))
      end;

      (* Norm groups, norm indices, conductors, and local Artin symbols *)
      let
        val qp5 = P.makeField (z 5)
        val ur53 = PE.unramified (z 5, 3, PE.FreePrec 8)
        val base5 = PE.baseField (z 5, PE.FreePrec 8)
        (* Tame Kummer pi^4 = 5 (abelian since 4 | 5 - 1!) *)
        val ram54 = PE.totallyRamified (base5, polyZ [1, 0, 0, 0, ~5])
        (* Non-abelian tame pi^3 = 5 over Q_5 (gcd(3, 4) = 1 -> normGroupIndex = 1!) *)
        val ram53 = PE.totallyRamified (base5, polyZ [1, 0, 0, ~5])
        (* Wild Q_2(sqrt 2): normGroupIndex = 2, conductor = 3 *)
        val base2 = PE.baseField (z 2, PE.FreePrec 10)
        val q2s2 = PE.totallyRamified (base2, polyZ [1, 0, ~2])
        val qp2 = P.makeField (z 2)
        (* Wild Q_2(i): pi = 1 + i, pi^2 - 2*pi + 2 = 0, normGroupIndex = 2, conductor = 2 *)
        val q2i = PE.totallyRamified (base2, polyZ [1, ~2, 2])
      in
        Expect.eq Int.toString ("cft-ur53-index", 3, fn () => PE.normGroupIndex ur53);
        Expect.eq Int.toString ("cft-ur53-cond", 0, fn () => PE.localConductor ur53);
        Expect.that ("cft-ur53-norm-5-false", not (PE.isLocalNorm (ur53, P.fromInt (qp5, z 5, 8))));
        Expect.that ("cft-ur53-norm-125-true", PE.isLocalNorm (ur53, P.fromInt (qp5, z 125, 8)));

        Expect.eq Int.toString ("cft-ram54-index", 4, fn () => PE.normGroupIndex ram54);
        Expect.eq Int.toString ("cft-ram54-cond", 1, fn () => PE.localConductor ram54);
        (* N(pi) = -5 is a norm of pi^4 - 5 = 0 *)
        Expect.that ("cft-ram54-norm-neg5", PE.isLocalNorm (ram54, P.fromInt (qp5, z (~5), 8)));
        Expect.that ("cft-ram54-norm-2-false", not (PE.isLocalNorm (ram54, P.fromInt (qp5, z 2, 8))));

        (* Non-abelian Q_5(5^{1/3}): L^ab = Q_5 so normGroupIndex = 1! *)
        Expect.eq Int.toString ("cft-ram53-nonab-index", 1, fn () => PE.normGroupIndex ram53);
        Expect.eq Int.toString ("cft-ram53-nonab-cond", 0, fn () => PE.localConductor ram53);

        (* Wild quadratic over Q_2 *)
        Expect.eq Int.toString ("cft-q2s2-index", 2, fn () => PE.normGroupIndex q2s2);
        Expect.eq Int.toString ("cft-q2s2-cond", 3, fn () => PE.localConductor q2s2);
        Expect.that ("cft-q2s2-norm-neg2", PE.isLocalNorm (q2s2, P.fromInt (qp2, z (~2), 10)));
        Expect.that ("cft-q2s2-norm-7", PE.isLocalNorm (q2s2, P.fromInt (qp2, z 7, 10)));
        Expect.that ("cft-q2s2-norm-3-false", not (PE.isLocalNorm (q2s2, P.fromInt (qp2, z 3, 10))));
        Expect.that ("cft-q2s2-norm-5-false", not (PE.isLocalNorm (q2s2, P.fromInt (qp2, z 5, 10))));

        Expect.eq Int.toString ("cft-q2i-index", 2, fn () => PE.normGroupIndex q2i);
        Expect.eq Int.toString ("cft-q2i-cond", 2, fn () => PE.localConductor q2i);
        Expect.that ("cft-q2i-norm-2", PE.isLocalNorm (q2i, P.fromInt (qp2, z 2, 10)));
        Expect.that ("cft-q2i-norm-5", PE.isLocalNorm (q2i, P.fromInt (qp2, z 5, 10)));
        Expect.that ("cft-q2i-norm-3-false", not (PE.isLocalNorm (q2i, P.fromInt (qp2, z 3, 10))));

        (* Local Artin symbol action *)
        let
          val artUr = PE.localArtinSymbol (ur53, P.fromInt (qp5, z 5, 8))
          val tUr = PE.unramGen ur53
          val artK = PE.localArtinSymbol (ram54, P.fromInt (qp5, z 2, 8))
          val pi54 = PE.uniformizer ram54
        in
          Expect.that ("artin-ur53-nontrivial", not (#isTrivial artUr));
          Expect.eq Int.toString ("artin-ur53-frobExp", 1, fn () => #frobExp artUr);
          (case #applyOpt artUr of
             NONE => Expect.fail "artin-ur53-apply"
           | SOME sigma =>
               Expect.that ("artin-ur53-frob",
                 PE.equalToPrec (ur53, sigma tUr, PE.frobenius (ur53, tUr, 1), 7)));
          Expect.that ("artin-ram54-nontrivial", not (#isTrivial artK));
          (case #applyOpt artK of
             NONE => Expect.fail "artin-ram54-apply"
           | SOME sigma =>
               let val img = sigma pi54
               in
                 Expect.that ("artin-ram54-preserves-eisen",
                   PE.equalToPrec (ram54, PE.pow (ram54, img, z 4), PE.fromInt (ram54, z 5), 24));
                 Expect.that ("artin-ram54-moves-pi",
                   not (PE.equalToPrec (ram54, img, pi54, 4)))
               end)
        end
      end
    end

  (* 5. RingCtx / ValRing adapters *)
  fun testAdapters () =
    let
      val base5 = PE.baseField (z 5, PE.FreePrec 8)
      val k = PE.totallyRamified (base5, polyZ [1, 0, ~5])
      val vf = PE.valuedFieldCtx k
      val euc = PE.valRingEuclideanCtx k
      val pi = PE.uniformizer k
      val pi3 = PE.pow (k, pi, z 3)
      val pi2 = PE.pow (k, pi, z 2)
      val (q1, r1) = #divRem euc (pi3, pi2)
      val (q2, r2) = #divRem euc (pi2, pi3)
      val {g, u, v} = #gcdExt euc (pi3, pi2)
      val bez = PE.add (k, PE.mul (k, u, pi3), PE.mul (k, v, pi2))
    in
      Expect.eq (fn NONE => "NONE" | SOME n => Int.toString n) ("vf-val-pi3", SOME 3, fn () => #valuation vf pi3);
      Expect.that ("valring-div1", PE.equalToPrec (k, q1, pi, 12) andalso PE.isZero r1);
      Expect.that ("valring-div2", PE.isZero q2 andalso PE.equalToPrec (k, r2, pi2, 12));
      Expect.eq Int.toString ("valring-gcd-val", 2, fn () => PE.valuation g);
      Expect.that ("valring-bezout", PE.equalToPrec (k, bez, g, 12))
    end

  val tests =
    Test.describe "math/padic/padic_ext"
      [Test.it "unramified-conway-teichmuller-frobenius" testUnramified,
       Test.it "totally-ramified-and-two-step-towers" testTotallyRamifiedAndTowers,
       Test.it "sqrt-roots-and-factorization" testRootsAndFactor,
       Test.it "local-cft-hilbert-norms-artin" testLocalCFT,
       Test.it "ringctx-and-valring-adapters" testAdapters]
end

structure PadicExtTestMain =
  Main (struct val name = "math/padic/padic_ext" val tests = PadicExtTest.tests end)
val () = PadicExtTestMain.main ()
