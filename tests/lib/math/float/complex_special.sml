(* libraries: test/unit unicode *)
(* Unit tests for Complex (overflow-safe arithmetic, branch cuts, Lanczos gamma,
   Borwein zeta) and Special (Cody erf/erfc, erfinv, gamma/lgamma/digamma/beta,
   regGammaP/Q, regBetaI, Bessel J0/J1/Jn, sinc). *)
structure MathComplexSpecialTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel, absTol, a, b) =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun approxC (eps, z : Complex.t, w : Complex.t) =
    approx (eps, #re z, #re w) andalso approx (eps, #im z, #im w)

  fun approxCRel (rel, absTol, z : Complex.t, w : Complex.t) =
    approxRel (rel, absTol, #re z, #re w) andalso approxRel (rel, absTol, #im z, #im w)

  fun complexBasics () =
    let
      val z = Complex.rect (3.0, 4.0)
      val w = Complex.rect (1.0, ~2.0)
      val p = Complex.polar (2.0, Math.pi / 3.0)
    in
      check ("zero", approxC (0.0, Complex.zero, Complex.rect (0.0, 0.0)));
      check ("one", approxC (0.0, Complex.one, Complex.rect (1.0, 0.0)));
      check ("i", approxC (0.0, Complex.i, Complex.rect (0.0, 1.0)));
      check ("fromReal", approxC (0.0, Complex.fromReal 7.5, Complex.rect (7.5, 0.0)));
      check ("isFinite true", Complex.isFinite z andalso not (Complex.isNan z));
      check ("isNan true", Complex.isNan (Complex.rect (0.0 / 0.0, 1.0)));
      check ("isFinite inf false", not (Complex.isFinite (Complex.rect (Real.posInf, 0.0))));
      check ("polar", approxC (1.0e~14, p, Complex.rect (1.0, Math.sqrt 3.0)));
      check ("add", approxC (1.0e~14, Complex.add (z, w), Complex.rect (4.0, 2.0)));
      check ("sub", approxC (1.0e~14, Complex.sub (z, w), Complex.rect (2.0, 6.0)));
      check ("mul", approxC (1.0e~14, Complex.mul (z, w), Complex.rect (11.0, ~2.0)));
      check ("divide", approxC (1.0e~14, Complex.divide (z, w), Complex.rect (~1.0, 2.0)));
      check ("neg", approxC (0.0, Complex.neg z, Complex.rect (~3.0, ~4.0)));
      check ("scale", approxC (1.0e~14, Complex.scale (2.5, z), Complex.rect (7.5, 10.0)));
      check ("conj", approxC (0.0, Complex.conj z, Complex.rect (3.0, ~4.0)));
      check ("abs", approx (1.0e~14, Complex.abs z, 5.0));
      check ("absSq", approx (1.0e~14, Complex.absSq z, 25.0));
      check ("arg", approx (1.0e~14, Complex.arg (Complex.rect (~1.0, 0.0)), Math.pi))
    end

  fun complexOverflowSafe () =
    let
      val zHi = Complex.rect (3.0e200, 4.0e200)
      val wHi = Complex.rect (1.0e200, 2.0e200)
      val qHi = Complex.divide (zHi, wHi)
      val zLo = Complex.rect (3.0e~200, 4.0e~200)
      val wLo = Complex.rect (1.0e~200, 2.0e~200)
      val qLo = Complex.divide (zLo, wLo)
      val expected = Complex.rect (2.2, ~0.4)
      val zBig = Complex.rect (1.0e250, ~2.0e250)
      val invBig = Complex.divide (Complex.one, zBig)
      val prod = Complex.mul (zBig, invBig)
    in
      check ("abs at 1e200", approxRel (1.0e~14, 0.0, Complex.abs zHi, 5.0e200));
      check ("abs at 1e-200", approxRel (1.0e~14, 0.0, Complex.abs zLo, 5.0e~200));
      check ("div at 1e200", approxC (1.0e~13, qHi, expected));
      check ("div at 1e-200", approxC (1.0e~13, qLo, expected));
      check ("z * (1/z) at 1e250", approxC (1.0e~13, prod, Complex.one));
      check ("tan large +im finite", approxC (1.0e~14, Complex.tan (Complex.rect (1.2, 500.0)), Complex.i));
      check ("tan large -im finite", approxC (1.0e~14, Complex.tan (Complex.rect (1.2, ~500.0)), Complex.neg Complex.i));
      check ("tanh large +re finite", approxC (1.0e~14, Complex.tanh (Complex.rect (500.0, 1.2)), Complex.one));
      check ("tanh large -re finite", approxC (1.0e~14, Complex.tanh (Complex.rect (~500.0, 1.2)), Complex.fromReal ~1.0))
    end

  fun complexTranscendental () =
    let
      val z = Complex.rect (0.7, ~1.3)
      val w = Complex.rect (1.5, 0.4)
      val eipi = Complex.add (Complex.exp (Complex.rect (0.0, Math.pi)), Complex.one)
      val sqM1 = Complex.sqrt (Complex.fromReal ~1.0)
      val sq2i = Complex.sqrt (Complex.rect (0.0, 2.0))
      val s2c2 = Complex.add (Complex.mul (Complex.sin z, Complex.sin z),
                              Complex.mul (Complex.cos z, Complex.cos z))
      val ch2sh2 = Complex.sub (Complex.mul (Complex.cosh z, Complex.cosh z),
                                Complex.mul (Complex.sinh z, Complex.sinh z))
      val a2 = Complex.asin (Complex.fromReal 2.0)
      val ac2 = Complex.acos (Complex.fromReal 2.0)
      val at2i = Complex.atan (Complex.rect (0.0, 2.0))
    in
      check ("Euler e^(i*pi) + 1 = 0", approxC (1.0e~14, eipi, Complex.zero));
      check ("sqrt(-1) = i", approxC (1.0e~14, sqM1, Complex.i));
      check ("sqrt(2i) = 1 + i", approxC (1.0e~14, sq2i, Complex.rect (1.0, 1.0)));
      check ("ln(-1) = i*pi", approxC (1.0e~14, Complex.ln (Complex.fromReal ~1.0), Complex.rect (0.0, Math.pi)));
      check ("exp(ln z) = z", approxC (1.0e~13, Complex.exp (Complex.ln z), z));
      check ("pow (z, w) = exp(w ln z)", approxC (1.0e~13, Complex.pow (z, w), Complex.exp (Complex.mul (w, Complex.ln z))));
      check ("powReal cube", approxC (1.0e~13, Complex.powReal (z, 3.0), Complex.mul (z, Complex.mul (z, z))));
      check ("sin^2 + cos^2 = 1", approxC (1.0e~13, s2c2, Complex.one));
      check ("cosh^2 - sinh^2 = 1", approxC (1.0e~13, ch2sh2, Complex.one));
      check ("sin(asin z) = z", approxC (1.0e~13, Complex.sin (Complex.asin z), z));
      check ("cos(acos z) = z", approxC (1.0e~13, Complex.cos (Complex.acos z), z));
      check ("tan(atan z) = z", approxC (1.0e~13, Complex.tan (Complex.atan z), z));
      check ("asin z + acos z = pi/2",
        approxC (1.0e~13, Complex.add (Complex.asin z, Complex.acos z), Complex.fromReal (0.5 * Math.pi)));
      check ("C99 asin(2+0i)", approxC (1.0e~13, a2, Complex.rect (0.5 * Math.pi, Math.ln (2.0 + Math.sqrt 3.0))));
      check ("C99 acos(2+0i)", approxC (1.0e~13, ac2, Complex.rect (0.0, ~(Math.ln (2.0 + Math.sqrt 3.0)))));
      check ("C99 atan(2i)", approxC (1.0e~13, at2i, Complex.rect (0.5 * Math.pi, 0.5 * Math.ln 3.0)));
      check ("sinh(asinh z) = z", approxC (1.0e~13, Complex.sinh (Complex.asinh z), z));
      check ("cosh(acosh z) = z", approxC (1.0e~13, Complex.cosh (Complex.acosh z), z));
      check ("tanh(atanh z) = z", approxC (1.0e~13, Complex.tanh (Complex.atanh z), z));
      check ("C99 -0.0 branch cuts",
        let
          val m0 = ~0.0
          val p0 = 0.0
          val sM1m = Complex.sqrt (Complex.rect (~1.0, m0))
          val sZmm = Complex.sqrt (Complex.rect (m0, m0))
          val as2m = Complex.asin (Complex.rect (2.0, m0))
          val ac2m = Complex.acos (Complex.rect (2.0, m0))
          val acHalfP = Complex.acos (Complex.rect (0.5, p0))
          val acHalfM = Complex.acos (Complex.rect (0.5, m0))
          val at2m = Complex.atan (Complex.rect (2.0, m0))
          val atM0p2 = Complex.atan (Complex.rect (m0, 2.0))
          val ashP0p2 = Complex.asinh (Complex.rect (p0, 2.0))
          val ashM0p2 = Complex.asinh (Complex.rect (m0, 2.0))
          val achM2p = Complex.acosh (Complex.rect (~2.0, p0))
          val achM2m = Complex.acosh (Complex.rect (~2.0, m0))
          val achHalfM = Complex.acosh (Complex.rect (0.5, m0))
          val ath2p = Complex.atanh (Complex.rect (2.0, p0))
          val ath2m = Complex.atanh (Complex.rect (2.0, m0))
          val athM2m = Complex.atanh (Complex.rect (~2.0, m0))
          val ac2Val = Math.ln (2.0 + Math.sqrt 3.0)
          val at2Val = Math.atan 2.0
          val athHalf = 0.5 * Math.ln 3.0
        in
          approxC (1.0e~14, sM1m, Complex.rect (0.0, ~1.0))
          andalso Real.== (#re sZmm, 0.0) andalso not (Real.signBit (#re sZmm))
          andalso Real.== (#im sZmm, 0.0) andalso Real.signBit (#im sZmm)
          andalso approxC (1.0e~13, as2m, Complex.rect (0.5 * Math.pi, ~ac2Val))
          andalso approxC (1.0e~13, ac2m, Complex.rect (0.0, ac2Val))
          andalso Real.== (#im acHalfP, 0.0) andalso Real.signBit (#im acHalfP)
          andalso Real.== (#im acHalfM, 0.0) andalso not (Real.signBit (#im acHalfM))
          andalso approx (1.0e~14, #re at2m, at2Val) andalso Real.== (#im at2m, 0.0) andalso Real.signBit (#im at2m)
          andalso approxC (1.0e~13, atM0p2, Complex.rect (~0.5 * Math.pi, athHalf))
          andalso approxC (1.0e~13, ashP0p2, Complex.rect (ac2Val, 0.5 * Math.pi))
          andalso approxC (1.0e~13, ashM0p2, Complex.rect (~ac2Val, 0.5 * Math.pi))
          andalso approxC (1.0e~13, achM2p, Complex.rect (ac2Val, Math.pi))
          andalso approxC (1.0e~13, achM2m, Complex.rect (ac2Val, ~Math.pi))
          andalso Real.== (#re achHalfM, 0.0) andalso not (Real.signBit (#re achHalfM))
          andalso approx (1.0e~13, #im achHalfM, ~(Math.acos 0.5))
          andalso approxC (1.0e~13, ath2p, Complex.rect (athHalf, 0.5 * Math.pi))
          andalso approxC (1.0e~13, ath2m, Complex.rect (athHalf, ~0.5 * Math.pi))
          andalso approxC (1.0e~13, athM2m, Complex.rect (~athHalf, ~0.5 * Math.pi))
        end)
    end

  fun complexGammaZeta () =
    let
      val z1 = Complex.rect (1.7, 2.3)
      val zRef = Complex.rect (0.25, ~1.5)
      val zNeg = Complex.rect (~1.7, 25.0)
      val lhsRef = Complex.mul (Complex.gamma zRef, Complex.gamma (Complex.sub (Complex.one, zRef)))
      val rhsRef = Complex.divide (Complex.fromReal Math.pi, Complex.sin (Complex.scale (Math.pi, zRef)))
      val lhsNeg = Complex.mul (Complex.gamma zNeg, Complex.gamma (Complex.sub (Complex.one, zNeg)))
      val rhsNeg = Complex.divide (Complex.fromReal Math.pi, Complex.sin (Complex.scale (Math.pi, zNeg)))
      val riemannZeros = [
        14.13472514173469379,
        21.02203963877155499,
        25.01085758014568876,
        30.42487612585951321,
        32.93506158773918969
      ]
    in
      check ("Gamma(5) = 24", approxC (1.0e~13, Complex.gamma (Complex.fromReal 5.0), Complex.fromReal 24.0));
      check ("Gamma(0.5) = sqrt(pi)", approxC (1.0e~14, Complex.gamma (Complex.fromReal 0.5), Complex.fromReal (Math.sqrt Math.pi)));
      check ("Gamma(z+1) = z*Gamma(z)",
        approxCRel (1.0e~13, 1.0e~13,
          Complex.gamma (Complex.add (z1, Complex.one)),
          Complex.mul (z1, Complex.gamma z1)));
      check ("Euler reflection z=0.25-1.5i", approxCRel (1.0e~13, 1.0e~13, lhsRef, rhsRef));
      check ("Euler reflection large Im z=-1.7+25i", approxCRel (1.0e~12, 1.0e~40, lhsNeg, rhsNeg));
      check ("zeta(2) = pi^2/6",
        approxC (1.0e~14, Complex.zeta (Complex.fromReal 2.0), Complex.fromReal (Math.pi * Math.pi / 6.0)));
      check ("zeta(4) = pi^4/90",
        approxC (1.0e~14, Complex.zeta (Complex.fromReal 4.0),
          Complex.fromReal (Math.pi * Math.pi * Math.pi * Math.pi / 90.0)));
      check ("zeta(0) = -1/2", approxC (1.0e~14, Complex.zeta Complex.zero, Complex.fromReal ~0.5));
      check ("zeta(-1) = -1/12", approxC (1.0e~13, Complex.zeta (Complex.fromReal ~1.0), Complex.fromReal (~1.0 / 12.0)));
      check ("zeta(-3) = 1/120", approxC (1.0e~13, Complex.zeta (Complex.fromReal ~3.0), Complex.fromReal (1.0 / 120.0)));
      check ("zeta(-2) = 0", approxC (1.0e~15, Complex.zeta (Complex.fromReal ~2.0), Complex.zero));
      check ("zeta(-4) = 0", approxC (1.0e~15, Complex.zeta (Complex.fromReal ~4.0), Complex.zero));
      List.app (fn t0 =>
        let val zv = Complex.zeta (Complex.rect (0.5, t0))
        in check ("zeta zero t=" ^ Real.toString t0, Complex.abs zv < 1.0e~13) end)
        riemannZeros
    end

  fun specialErfAndGamma () =
    let
      val ys = [~0.99999, ~0.9, ~0.5, ~0.1, 0.0, 0.1, 0.5, 0.9, 0.99999]
    in
      check ("erf 0", approx (1.0e~15, Special.erf 0.0, 0.0));
      check ("erf 0.3", approx (1.0e~14, Special.erf 0.3, 0.32862675945912744));
      check ("erf 1.0", approx (1.0e~14, Special.erf 1.0, 0.8427007929497149));
      check ("erf -2.0 odd", approx (1.0e~14, Special.erf ~2.0, ~(Special.erf 2.0)));
      check ("erfc 5.0 tail", approxRel (1.0e~14, 0.0, Special.erfc 5.0, 1.537459794428035e~12));
      check ("erfc 10.0 tail", approxRel (1.0e~14, 0.0, Special.erfc 10.0, 2.088487583762545e~45));
      check ("erf + erfc = 1", approx (1.0e~15, Special.erf 1.5 + Special.erfc 1.5, 1.0));
      List.app (fn y =>
        check ("erf(erfinv y) = y for " ^ Real.toString y,
          approx (1.0e~14, Special.erf (Special.erfinv y), y))) ys;
      check ("gamma(6) = 120", approx (1.0e~12, Special.gamma 6.0, 120.0));
      check ("gamma(-0.5) = -2*sqrt(pi)", approx (1.0e~14, Special.gamma ~0.5, ~2.0 * Math.sqrt Math.pi));
      check ("lgamma(100)", approxRel (1.0e~14, 0.0, Special.lgamma 100.0, 359.1342053695754));
      check ("digamma(1) = -gamma_EM", approx (1.0e~14, Special.digamma 1.0, ~0.5772156649015329));
      check ("digamma(0.5) = -gamma_EM - 2*ln2",
        approx (1.0e~14, Special.digamma 0.5, ~0.5772156649015329 - 2.0 * Math.ln 2.0));
      check ("digamma recurrence", approx (1.0e~14, Special.digamma 4.3 - Special.digamma 3.3, 1.0 / 3.3));
      check ("digamma negative reflection",
        approx (1.0e~13, Special.digamma ~0.5, Special.digamma 1.5));
      check ("beta(2, 3) = 1/12", approx (1.0e~15, Special.beta (2.0, 3.0), 1.0 / 12.0));
      check ("lbeta(500, 600)", approxRel (1.0e~14, 0.0, Special.lbeta (500.0, 600.0), ~759.7952301405985))
    end

  fun specialIncompleteBesselSinc () =
    let
      val x = 3.7
    in
      check ("regGammaP(1, x) = 1 - exp(-x)",
        approx (1.0e~14, Special.regGammaP (1.0, 2.5), 1.0 - Math.exp ~2.5));
      check ("regGammaP + regGammaQ = 1 (series)",
        approx (1.0e~15, Special.regGammaP (5.0, 3.0) + Special.regGammaQ (5.0, 3.0), 1.0));
      check ("regGammaP + regGammaQ = 1 (CF)",
        approx (1.0e~15, Special.regGammaP (5.0, 8.0) + Special.regGammaQ (5.0, 8.0), 1.0));
      check ("regGammaP continuity at x = a + 1",
        approx (1.0e~8, Special.regGammaP (4.0, 4.99999999), Special.regGammaP (4.0, 5.00000001)));
      check ("regGammaP large a=500 x=500",
        approx (1.0e~13, Special.regGammaP (500.0, 500.0) + Special.regGammaQ (500.0, 500.0), 1.0));
      check ("regBetaI exact (2, 3, 0.5)", approx (1.0e~14, Special.regBetaI (2.0, 3.0, 0.5), 0.6875));
      check ("regBetaI symmetry",
        approx (1.0e~14, Special.regBetaI (2.5, 4.5, 0.35) + Special.regBetaI (4.5, 2.5, 0.65), 1.0));
      check ("regBetaI (1, b, x) = 1 - (1-x)^b",
        approx (1.0e~14, Special.regBetaI (1.0, 3.5, 0.4), 1.0 - Math.pow (0.6, 3.5)));
      check ("besselJ0(0) = 1", approx (1.0e~15, Special.besselJ0 0.0, 1.0));
      check ("besselJ0 first zero", approx (1.0e~14, Special.besselJ0 2.4048255576957728, 0.0));
      check ("besselJ1(0) = 0", approx (1.0e~15, Special.besselJ1 0.0, 0.0));
      check ("besselJ1 odd", approx (1.0e~15, Special.besselJ1 ~2.5, ~(Special.besselJ1 2.5)));
      check ("besselJn recurrence",
        approx (1.0e~14,
          Special.besselJn (2, x) + Special.besselJn (4, x),
          (6.0 / x) * Special.besselJn (3, x)));
      check ("besselJn negative order",
        approx (1.0e~14, Special.besselJn (~3, x), ~(Special.besselJn (3, x))));
      check ("besselJ0 Hankel continuity near 40",
        approx (1.0e~6, Special.besselJ0 39.999999, Special.besselJ0 40.000001));
      check ("besselI0(0) = 1", approx (1.0e~15, Special.besselI0 0.0, 1.0));
      check ("besselI0(5) matches reference", approx (1.0e~12, Special.besselI0 5.0, 27.239871823604442));
      check ("besselI0(25) matches asymptotic reference",
        Real.abs (Special.besselI0 25.0 - 5774560606.4663105) / 5774560606.4663105 < 1.0e~12);
      check ("sincPi 0 = 1", approx (0.0, Special.sincPi 0.0, 1.0));
      check ("sincPi 1 = 0", approx (1.0e~15, Special.sincPi 1.0, 0.0));
      check ("sincPi -3 = 0", approx (1.0e~15, Special.sincPi ~3.0, 0.0));
      check ("sincPi 0.5 = 2/pi", approx (1.0e~15, Special.sincPi 0.5, 2.0 / Math.pi));
      check ("sincPi tiny", approx (1.0e~15, Special.sincPi 1.0e~6, 1.0 - (Math.pi * Math.pi * 1.0e~12) / 6.0));
      check ("sinc 0 = 1", approx (0.0, Special.sinc 0.0, 1.0));
      check ("sinc pi = 0", approx (1.0e~15, Special.sinc Math.pi, 0.0));
      check ("sinc (pi/2) = 2/pi", approx (1.0e~15, Special.sinc (0.5 * Math.pi), 2.0 / Math.pi));
      check ("sinc tiny", approx (1.0e~15, Special.sinc 1.0e~6, 1.0 - 1.0e~12 / 6.0));
      check ("expm1 accuracy & edges",
        Real.== (Special.expm1 0.0, 0.0) andalso not (Real.signBit (Special.expm1 0.0))
        andalso Real.== (Special.expm1 ~0.0, 0.0) andalso Real.signBit (Special.expm1 ~0.0)
        andalso approx (1.0e~26, Special.expm1 1.0e~12, 1.0e~12 + 0.5e~24)
        andalso approx (1.0e~26, Special.expm1 ~1.0e~12, ~1.0e~12 + 0.5e~24)
        andalso approx (1.0e~15, Special.expm1 1.5, Math.exp 1.5 - 1.0)
        andalso approx (1.0e~15, Special.expm1 ~100.0, ~1.0)
        andalso Real.== (Special.expm1 Real.negInf, ~1.0)
        andalso (not (Real.isFinite (Special.expm1 Real.posInf)) andalso Special.expm1 Real.posInf > 0.0)
        andalso Real.isNan (Special.expm1 (0.0 / 0.0)));
      check ("log1p accuracy & edges",
        Real.== (Special.log1p 0.0, 0.0) andalso not (Real.signBit (Special.log1p 0.0))
        andalso Real.== (Special.log1p ~0.0, 0.0) andalso Real.signBit (Special.log1p ~0.0)
        andalso approx (1.0e~26, Special.log1p 1.0e~12, 1.0e~12 - 0.5e~24)
        andalso approx (1.0e~26, Special.log1p ~1.0e~12, ~1.0e~12 - 0.5e~24)
        andalso approx (1.0e~15, Special.log1p 0.03, Math.ln 1.03)
        andalso approx (1.0e~15, Special.log1p 2.5, Math.ln 3.5)
        andalso (not (Real.isFinite (Special.log1p ~1.0)) andalso Special.log1p ~1.0 < 0.0)
        andalso Real.isNan (Special.log1p ~1.5)
        andalso Real.isNan (Special.log1p (0.0 / 0.0)));
      check ("hypot accuracy & edges",
        Real.== (Special.hypot (0.0, ~0.0), 0.0)
        andalso approx (1.0e~14, Special.hypot (~3.0, 4.0), 5.0)
        andalso approxRel (1.0e~14, 0.0, Special.hypot (3.0e200, 4.0e200), 5.0e200)
        andalso approxRel (1.0e~14, 0.0, Special.hypot (3.0e~200, 4.0e~200), 5.0e~200)
        andalso (not (Real.isFinite (Special.hypot (Real.posInf, 0.0 / 0.0)))
                 andalso Special.hypot (Real.posInf, 0.0 / 0.0) > 0.0)
        andalso Real.isNan (Special.hypot (1.0, 0.0 / 0.0)))
    end

  fun auditRegressions () =
    let
      (* 1. Complex Hull-Fairgrieve-Tang asin/acos/acosh cancellation & underflow *)
      val asSmallIm = Complex.asin (Complex.rect (0.5, 1.0e~10))
      val asTinyIm = Complex.asin (Complex.rect (0.5, 1.0e~200))
      val acNear1 = Complex.acos (Complex.rect (1.5, 1.0e~10))
      val asLarge = Complex.asin (Complex.rect (1000.0, 1.0))

      (* 2. Complex atanh underflow near x = 1, tiny y *)
      val athTiny = Complex.atanh (Complex.rect (1.0, 1.0e~200))

      (* 3. Complex trig/hyp/pow edge cases without 0*inf = NaN *)
      val sin0BigI = Complex.sin (Complex.rect (0.0, 1000.0))
      val cos0BigI = Complex.cos (Complex.rect (0.0, 1000.0))
      val sinhInf0 = Complex.sinh (Complex.rect (Real.posInf, 0.0))
      val coshInf0 = Complex.cosh (Complex.rect (Real.posInf, 0.0))
      val tanInfInf = Complex.tan (Complex.rect (Real.posInf, Real.posInf))
      val tanhInfInf = Complex.tanh (Complex.rect (Real.posInf, Real.posInf))
      val pow0Neg1 = Complex.pow (Complex.zero, Complex.fromReal ~1.0)
      val powR2Inf = Complex.powReal (Complex.fromReal 2.0, Real.posInf)
      val powRHalfInf = Complex.powReal (Complex.fromReal 0.5, Real.posInf)

      (* 4. Complex gamma/zeta log-domain reflection, spurious pole avoidance, huge Im *)
      val gNeg200 = Complex.gamma (Complex.fromReal ~200.5)
      val gNeg200C = Complex.gamma (Complex.rect (~200.5, 0.5))
      val tPole = 2.0 * Math.pi / Math.ln 2.0
      val zAtEtaZero = Complex.zeta (Complex.rect (1.0, tPole))
      val zNeg200 = Complex.zeta (Complex.fromReal ~200.5)
      val zPosInf = Complex.zeta (Complex.fromReal Real.posInf)
      val zHugeIm = Complex.zeta (Complex.rect (2.0, 1.0e30))

      (* 5. Special gamma negative normal/subnormal, erfc subnormal, Temme regGammaP, regBetaI *)
      val spGamNeg171 = Special.gamma ~171.000001
      val spGamNeg171Exact = Special.gamma (~171.0 - 1.0 / 1048576.0)
      val spErfcSub = Special.erfc 26.8
      val p1e6 = Special.regGammaP (1.0e6, 1.0e6)
      val p1e7 = Special.regGammaP (1.0e7, 1.0e7)
      val p1e8 = Special.regGammaP (1.0e8, 99900000.0)
      val bLargeSym = Special.regBetaI (1.0e7, 1.0e7, 0.5)
      val bTinySym = Special.regBetaI (1.0e~320, 1.0e~320, 0.5)

      (* 6. Special Bessel overflow / Debye / subnormal regressions *)
      val i0_710 = Special.besselI0 710.0
      val k0Sub = Special.besselK (0.0, 1.0e~315)
      val k0SubPow2 = Special.besselK (0.0, Real.fromManExp {man = 1.0, exp = ~1046})
      val ke1000 = Special.besselKe (1000.0, 1000.0)
      val ie1000 = Special.besselIe (1000.0, 1000.0)
      val ieHugeNu = Special.besselIe (1.0e20, 10.0)
      val jHugeN = Special.besselJn (1000000, 1.0)
      val jMinInt =
        case Int.minInt of
          SOME m => Special.besselJn (m, 1.0)
        | NONE => 0.0
    in
      check ("Complex.asin(0.5 + 1e-10i) HFT accuracy",
        approxRel (1.0e~13, 0.0, #re asSmallIm, 0.5235987755982989)
        andalso approxRel (1.0e~13, 0.0, #im asSmallIm, 1.1547005383792515e~10));
      check ("Complex.asin(0.5 + 1e-200i) underflow-free imag",
        approxRel (1.0e~13, 0.0, #im asTinyIm, 1.1547005383792515e~200));
      check ("Complex.acos(1.5 + 1e-10i) HFT accuracy",
        approxRel (1.0e~13, 0.0, #re acNear1, 8.944271909999159e~11)
        andalso approxRel (1.0e~13, 0.0, #im acNear1, ~0.9624236501192069));
      check ("Complex.asin(1000 + 1i) HFT accuracy & roundtrip",
        approxRel (1.0e~13, 0.0, #re asLarge, 1.5697963266282304)
        andalso approxRel (1.0e~13, 0.0, #im asLarge, 7.600902709542488)
        andalso approxCRel (1.0e~11, 1.0e~11, Complex.sin asLarge, Complex.rect (1000.0, 1.0)));
      check ("Complex.atanh(1 + 1e-200i) no y^2 underflow to +inf",
        approxRel (1.0e~12, 0.0, #re athTiny, 230.60508288968455)
        andalso approxRel (1.0e~13, 0.0, #im athTiny, 0.7853981633974483));
      check ("Complex sin/cos at x=0, y=1000 no 0*inf NaN",
        Real.== (#re sin0BigI, 0.0) andalso not (Real.isFinite (#im sin0BigI)) andalso #im sin0BigI > 0.0
        andalso not (Real.isFinite (#re cos0BigI)) andalso #re cos0BigI > 0.0 andalso Real.== (#im cos0BigI, 0.0));
      check ("Complex sinh/cosh at (+inf, 0) no inf*0 NaN",
        not (Real.isFinite (#re sinhInf0)) andalso #re sinhInf0 > 0.0 andalso Real.== (#im sinhInf0, 0.0)
        andalso not (Real.isFinite (#re coshInf0)) andalso #re coshInf0 > 0.0 andalso Real.== (#im coshInf0, 0.0));
      check ("Complex tan/tanh at (+inf, +inf) finite",
        approxC (1.0e~14, tanInfInf, Complex.i)
        andalso approxC (1.0e~14, tanhInfInf, Complex.one));
      check ("Complex pow/powReal special infinities",
        not (Real.isFinite (#re pow0Neg1)) andalso #re pow0Neg1 > 0.0 andalso Real.== (#im pow0Neg1, 0.0)
        andalso not (Real.isFinite (#re powR2Inf)) andalso #re powR2Inf > 0.0 andalso Real.== (#im powR2Inf, 0.0)
        andalso approxC (0.0, powRHalfInf, Complex.zero));
      check ("Complex.gamma(-200.5) and (-200.5+0.5i) smooth underflow not NaN",
        Complex.isFinite gNeg200 andalso Real.== (#re gNeg200, 0.0) andalso Real.== (#im gNeg200, 0.0)
        andalso Complex.isFinite gNeg200C andalso Complex.abs gNeg200C < 1.0e~300);
      check ("Complex.zeta at spurious eta zero 1 + i*2pi/ln2",
        approxC (1.0e~12, zAtEtaZero, Complex.rect (1.3465795428363172, 0.1098831367962695)));
      check ("Complex.zeta(-200.5) log-domain functional eq",
        approxRel (1.0e~11, 0.0, #re zNeg200, ~2.320000663352899e215)
        andalso Real.== (#im zNeg200, 0.0));
      check ("Complex.zeta(+inf)=1 and huge Im does not raise Overflow",
        approxC (0.0, zPosInf, Complex.one) andalso Complex.isFinite zHugeIm);
      check ("Special.gamma(-171.000001) log-domain avoids premature 0",
        approxRel (1.0e~11, 0.0, spGamNeg171, 8.057858962356251e~304)
        andalso approxRel (1.0e~11, 0.0, spGamNeg171Exact, 8.449279511664620e~304));
      check ("Special.erfc(26.8) preserves IEEE subnormal tail",
        spErfcSub > 0.0 andalso approxRel (1.0e~8, 0.0, spErfcSub, 2.484962157e~314));
      check ("Special.regGammaP Temme large a=1e6, 1e7, 1e8",
        approxRel (1.0e~12, 0.0, p1e6, 0.5001329807608725)
        andalso approxRel (1.0e~12, 0.0, p1e7, 0.5000420522087237)
        andalso approxRel (1.0e~9, 0.0, p1e8, 7.369931065195494e~24));
      check ("Special.regBetaI large symmetric, tiny symmetric, and inf bounds",
        approx (1.0e~12, bLargeSym, 0.5)
        andalso approx (1.0e~12, bTinySym, 0.5)
        andalso Real.== (Special.regBetaI (Real.posInf, 2.0, 0.5), 0.0)
        andalso Real.== (Special.regBetaI (2.0, Real.posInf, 0.5), 1.0));
      check ("Special.besselI0(710) finite without premature exp overflow",
        Real.isFinite i0_710 andalso approxRel (1.0e~11, 0.0, i0_710, 3.345334558619656e306));
      check ("Special.besselK(0, 1e-315) avoids 2/x overflow",
        approxRel (1.0e~12, 0.0, k0Sub, 725.4302358103012)
        andalso approxRel (1.0e~12, 0.0, k0SubPow2, 725.1478823813612));
      check ("Special.besselIe/Ke Debye uniform asymptotic at nu=1000 and nu=1e20",
        approxRel (1.0e~11, 0.0, ke1000, 2.5575074142019335e201)
        andalso approxRel (1.0e~11, 0.0, ie1000, 1.3824138771100608e~205)
        andalso Real.isFinite ieHugeNu andalso Real.== (ieHugeNu, 0.0));
      check ("Special.besselJn huge n and Int.minInt no Overflow",
        Real.== (jHugeN, 0.0) andalso Real.== (jMinInt, 0.0))
    end

  val tests =
    Test.describe "math/float/complex_special"
      [Test.it "complex-basics" complexBasics,
       Test.it "complex-overflow-safe" complexOverflowSafe,
       Test.it "complex-transcendental" complexTranscendental,
       Test.it "complex-gamma-zeta" complexGammaZeta,
       Test.it "special-erf-gamma" specialErfAndGamma,
       Test.it "special-incomplete-bessel-sinc" specialIncompleteBesselSinc,
       Test.it "audit-regressions" auditRegressions]
end

structure MathComplexSpecialTestsMain =
  Main (struct val name = "math/float/complex_special" val tests = MathComplexSpecialTests.tests end)
val () = MathComplexSpecialTestsMain.main ()
