(* libraries: test/unit math/float math/algebra *)
(* Black-box acceptance tests for math/float Special and Integrate:
   1. Special: clgamma, trigamma, polygamma (orders 0..3, reflection, poles),
      erfcx, logNdtr (including deep negative tail), log1mexp/log1pexp (Machler
      regimes), logit/expit, owensT, besselI/besselIe/besselK/besselKe.
   2. Integrate: adaptive Gauss-Kronrod quad (finite, singular, semi-infinite,
      infinite, sign flip, a=b, MathError.Error opts), pure tridiagonal
      Golub-Welsch gaussLegendre/gaussHermite/gaussLaguerre up to n = 64. *)
structure MathIntegrateSpecialTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun vecApprox (eps : real, u : real vector, v : real vector) : bool =
    Vector.length u = Vector.length v
    andalso List.all (fn i => approx (eps, Vector.sub (u, i), Vector.sub (v, i)))
      (List.tabulate (Vector.length u, fn i => i))

  fun approxC (eps : real, z : Complex.t, w : Complex.t) : bool =
    approx (eps, #re z, #re w) andalso approx (eps, #im z, #im w)

  fun approxCRel (rel : real, absTol : real, z : Complex.t, w : Complex.t) : bool =
    approxRel (rel, absTol, #re z, #re w) andalso approxRel (rel, absTol, #im z, #im w)

  fun isMathDomain (MathError.Error {kind = MathError.Domain, ...}) = true
    | isMathDomain _ = false

  fun stdPhi (x : real) : real =
    0.5 * Special.erfc (~x / Math.sqrt 2.0)

  fun testSpecialPolygammaAndTailFns () =
    let
      val pi = Math.pi
      val pi2 = pi * pi
      val pi3 = pi2 * pi
      val pi4 = pi2 * pi2
      val nan = 0.0 / 0.0
      val ln2 = Math.ln 2.0
      val zeta3 = 1.2020569031595942854

      fun fact 0 = 1.0
        | fact k = Real.fromInt k * fact (k - 1)

      fun signPow n = if n mod 2 = 0 then 1.0 else ~1.0

      (* Reflection checks at non-integer negative x *)
      val xRef1 = ~0.25
      val px1 = pi * xRef1
      val s1 = Math.sin px1
      val c1 = Math.cos px1
      val xRef2 = ~1.7
      val px2 = pi * xRef2
      val s2 = Math.sin px2
      val c2 = Math.cos px2

      (* Deep negative tail for logNdtr: x = -1000.0 *)
      val xDeep = ~1000.0
      val lnNdtrDeep = Special.logNdtr xDeep
      val asympDeep =
        ~0.5 * xDeep * xDeep
        - 0.5 * Math.ln (2.0 * pi)
        - Math.ln (~xDeep)
        + Special.log1p (~1.0 / (xDeep * xDeep) + 3.0 / Math.pow (xDeep, 4.0))

      (* erfcx asymptotic check at x = 100.0 *)
      val erfcx100 = Special.erfcx 100.0
      val asympErfcx100 =
        (1.0 / (Math.sqrt pi * 100.0)) * (1.0 - 0.5 / 10000.0 + 0.75 / 1.0e8)

      val logitPoints = [1.0e~12, 1.0e~5, 0.25, 0.5, 0.75, 1.0 - 1.0e~12]
      val expitPoints = [~20.0, ~3.5, 0.0, 3.5, 20.0]
    in
      (* trigamma and polygamma orders 0..3 *)
      check ("polygamma(0, x) = digamma(x)",
        approx (1.0e~14, Special.polygamma (0, 2.7), Special.digamma 2.7)
        andalso approx (1.0e~13, Special.polygamma (0, ~0.4), Special.digamma ~0.4));
      check ("polygamma(1, x) = trigamma(x)",
        approx (1.0e~14, Special.polygamma (1, 1.8), Special.trigamma 1.8)
        andalso approx (1.0e~13, Special.polygamma (1, ~1.3), Special.trigamma ~1.3));
      check ("trigamma(1) = pi^2/6 and trigamma(0.5) = pi^2/2",
        approx (1.0e~14, Special.trigamma 1.0, pi2 / 6.0)
        andalso approx (1.0e~14, Special.trigamma 0.5, pi2 / 2.0));
      check ("polygamma(2, 1) = -2*zeta(3)",
        approx (1.0e~13, Special.polygamma (2, 1.0), ~2.0 * zeta3));
      check ("polygamma(3, 1) = pi^4/15 and polygamma(3, 0.5) = pi^4",
        approx (1.0e~13, Special.polygamma (3, 1.0), pi4 / 15.0)
        andalso approx (1.0e~13, Special.polygamma (3, 0.5), pi4));
      List.app (fn n =>
        List.app (fn x =>
          let
            val lhs = Special.polygamma (n, x + 1.0)
            val rhs = Special.polygamma (n, x) + signPow n * fact n / Math.pow (x, Real.fromInt (n + 1))
          in
            check ("polygamma recurrence n=" ^ Int.toString n ^ " x=" ^ Real.toString x,
              approxRel (1.0e~13, 1.0e~14, lhs, rhs))
          end) [0.7, 3.4, 9.5]) [0, 1, 2, 3];

      (* Negative non-integer reflection *)
      check ("polygamma reflection n=0 at -0.25",
        approx (1.0e~13, Special.polygamma (0, xRef1),
          Special.polygamma (0, 1.0 - xRef1) - pi * (c1 / s1)));
      check ("polygamma reflection n=1 at -0.25 and -1.7",
        approx (1.0e~12, Special.trigamma xRef1 + Special.trigamma (1.0 - xRef1),
          pi2 / (s1 * s1))
        andalso approx (1.0e~12, Special.trigamma xRef2 + Special.trigamma (1.0 - xRef2),
          pi2 / (s2 * s2)));
      check ("polygamma reflection n=2 at -0.25 and -0.5",
        approx (1.0e~11, Special.polygamma (2, xRef1) - Special.polygamma (2, 1.0 - xRef1),
          ~2.0 * pi3 * c1 / (s1 * s1 * s1))
        andalso approx (1.0e~12, Special.polygamma (2, ~0.5), Special.polygamma (2, 1.5)));
      check ("polygamma reflection n=3 at -0.25",
        approxRel (1.0e~11, 1.0e~12,
          Special.polygamma (3, xRef1) + Special.polygamma (3, 1.0 - xRef1),
          2.0 * pi4 * (1.0 + 2.0 * c1 * c1) / Math.pow (s1, 4.0)));

      (* Poles and invalid order *)
      check ("polygamma negative order -> NaN",
        Real.isNan (Special.polygamma (~1, 1.5)));
      List.app (fn pole =>
        (check ("trigamma pole -> NaN at " ^ Real.toString pole, Real.isNan (Special.trigamma pole));
         List.app (fn n =>
           check ("polygamma pole -> NaN n=" ^ Int.toString n ^ " x=" ^ Real.toString pole,
             Real.isNan (Special.polygamma (n, pole)))) [0, 1, 2, 3]))
        [0.0, ~1.0, ~2.0, ~5.0];
      check ("polygamma NaN input -> NaN",
        Real.isNan (Special.trigamma nan) andalso Real.isNan (Special.polygamma (2, nan)));

      (* erfcx *)
      check ("erfcx(0) = 1", approx (1.0e~15, Special.erfcx 0.0, 1.0));
      check ("erfcx small x=1e-8",
        approx (1.0e~14, Special.erfcx 1.0e~8, 1.0 - 2.0 * 1.0e~8 / Math.sqrt pi + 1.0e~16));
      check ("erfcx moderate x=1.5",
        approxRel (1.0e~14, 0.0, Special.erfcx 1.5, Math.exp 2.25 * Special.erfc 1.5));
      check ("erfcx x=10.0",
        approxRel (1.0e~13, 0.0, Special.erfcx 10.0, Math.exp 100.0 * Special.erfc 10.0));
      check ("erfcx large x=100.0 finite & asymptotic",
        Real.isFinite erfcx100 andalso approxRel (1.0e~11, 0.0, erfcx100, asympErfcx100));
      check ("erfcx negative x=-2.5 and x=-10.0",
        approxRel (1.0e~13, 0.0, Special.erfcx ~2.5, 2.0 * Math.exp 6.25 - Special.erfcx 2.5)
        andalso approxRel (1.0e~13, 0.0, Special.erfcx ~10.0, 2.0 * Math.exp 100.0 - Special.erfcx 10.0));

      (* logNdtr *)
      check ("logNdtr(0) = -ln 2", approx (1.0e~15, Special.logNdtr 0.0, ~ln2));
      check ("logNdtr(10) upper tail",
        approxRel (1.0e~12, 0.0, Special.logNdtr 10.0, Special.log1p (~0.5 * Special.erfc (10.0 / Math.sqrt 2.0))));
      check ("logNdtr(-5) moderate tail",
        approxRel (1.0e~13, 0.0, Special.logNdtr ~5.0, Math.ln (stdPhi ~5.0)));
      check ("logNdtr(-1000) deep tail finite & accurate",
        Real.isFinite lnNdtrDeep andalso approxRel (1.0e~11, 0.0, lnNdtrDeep, asympDeep));

      (* log1mexp & log1pexp (Machler regimes) *)
      check ("log1mexp edge cases",
        (let val v0 = Special.log1mexp 0.0 in not (Real.isFinite v0) andalso v0 < 0.0 end)
        andalso Real.isNan (Special.log1mexp ~0.1));
      check ("log1mexp all regimes",
        approxRel (1.0e~13, 0.0, Special.log1mexp 1.0e~10, Math.ln 1.0e~10 - 0.5e~10)
        andalso approxRel (1.0e~14, 0.0, Special.log1mexp 0.3, Math.ln (~(Special.expm1 ~0.3)))
        andalso approxRel (1.0e~14, 0.0, Special.log1mexp ln2, Math.ln 0.5)
        andalso approxRel (1.0e~14, 0.0, Special.log1mexp 2.5, Special.log1p (~(Math.exp ~2.5)))
        andalso approxRel (1.0e~14, 0.0, Special.log1mexp 50.0, ~(Math.exp ~50.0)));
      check ("log1pexp all 4 Machler regimes",
        approxRel (1.0e~14, 0.0, Special.log1pexp ~50.0, Math.exp ~50.0)
        andalso approxRel (1.0e~14, 0.0, Special.log1pexp ~10.0, Special.log1p (Math.exp ~10.0))
        andalso approxRel (1.0e~14, 0.0, Special.log1pexp 5.0, Math.ln (1.0 + Math.exp 5.0))
        andalso approxRel (1.0e~14, 0.0, Special.log1pexp 25.0, 25.0 + Math.exp ~25.0)
        andalso approx (1.0e~14, Special.log1pexp 100.0, 100.0)
        andalso Real.== (Special.log1pexp 1000.0, 1000.0));

      (* logit & expit *)
      List.app (fn p =>
        check ("expit(logit p) = p for " ^ Real.toString p,
          approxRel (1.0e~13, 1.0e~14, Special.expit (Special.logit p), p))) logitPoints;
      List.app (fn x =>
        let
          val tol = if x > 10.0 then 1.0e~7 else 1.0e~12
        in
          check ("logit(expit x) = x for " ^ Real.toString x,
            approx (tol, Special.logit (Special.expit x), x))
        end) expitPoints;
      check ("logit endpoints & out-of-domain",
        (let val l0 = Special.logit 0.0 in not (Real.isFinite l0) andalso l0 < 0.0 end)
        andalso (let val l1 = Special.logit 1.0 in not (Real.isFinite l1) andalso l1 > 0.0 end)
        andalso Real.isNan (Special.logit ~0.01)
        andalso Real.isNan (Special.logit 1.01));
      check ("expit overflow-safe & symmetry",
        approx (1.0e~15, Special.expit 0.0, 0.5)
        andalso Real.== (Special.expit ~1000.0, 0.0)
        andalso Real.== (Special.expit 1000.0, 1.0)
        andalso approx (1.0e~14, Special.expit ~4.2 + Special.expit 4.2, 1.0))
    end

  fun testSpecialOwensTAndBessel () =
    let
      val pi = Math.pi
      val owensPts = [(0.5, 0.3), (1.2, 0.8), (2.5, 2.0), (0.1, 4.5), (4.0, 0.4)]
      val nuList = [0.0, 0.5, 1.0, 2.5, 5.0]
      val xMod = [0.1, 1.2, 5.0, 15.0]
      val xLarge = [50.0, 200.0]
    in
      (* owensT identities & quadrature verification *)
      check ("owensT(h, 0) = 0", approx (1.0e~15, Special.owensT (1.7, 0.0), 0.0));
      check ("owensT(0, a) = atan(a)/(2*pi)",
        approx (1.0e~14, Special.owensT (0.0, 1.7), Math.atan 1.7 / (2.0 * pi)));
      check ("owensT symmetries",
        approx (1.0e~15, Special.owensT (~1.3, 0.7), Special.owensT (1.3, 0.7))
        andalso approx (1.0e~15, Special.owensT (1.3, ~0.7), ~(Special.owensT (1.3, 0.7))));
      List.app (fn h =>
        let
          val phiH = stdPhi h
        in
          check ("owensT(h, 1) = 0.5*Phi(h)*(1 - Phi(h)) at h=" ^ Real.toString h,
            approx (1.0e~14, Special.owensT (h, 1.0), 0.5 * phiH * (1.0 - phiH)))
        end) [0.0, 0.7, 2.1, 4.0];
      List.app (fn (h, a) =>
        let
          val tVal = Special.owensT (h, a)
          val quadRef =
            #value (Integrate.quad Integrate.defaultQuadOpts
              (fn t => Math.exp (~0.5 * h * h * (1.0 + t * t)) / (1.0 + t * t),
               Integrate.Finite 0.0, Integrate.Finite a))
            / (2.0 * pi)
          val phiH = stdPhi h
          val phiAh = stdPhi (a * h)
          val recipSum = Special.owensT (h, a) + Special.owensT (a * h, 1.0 / a)
          val recipRhs = 0.5 * (phiH + phiAh) - phiH * phiAh
        in
          check ("owensT matches quad at (" ^ Real.toString h ^ "," ^ Real.toString a ^ ")",
            approx (1.0e~12, tVal, quadRef));
          check ("owensT reciprocity at (" ^ Real.toString h ^ "," ^ Real.toString a ^ ")",
            approx (1.0e~13, recipSum, recipRhs))
        end) owensPts;

      (* Modified Bessel I, Ie, K, Ke *)
      check ("besselI(0, x) = besselI0(x)",
        approxRel (1.0e~13, 0.0, Special.besselI (0.0, 0.0), 1.0)
        andalso approxRel (1.0e~13, 0.0, Special.besselI (0.0, 3.2), Special.besselI0 3.2)
        andalso approxRel (1.0e~13, 0.0, Special.besselI (0.0, 12.0), Special.besselI0 12.0));
      List.app (fn x =>
        let
          val iHalfRef = Math.sqrt (2.0 / (pi * x)) * Math.sinh x
          val kHalfRef = Math.sqrt (pi / (2.0 * x)) * Math.exp (~x)
          val keHalfRef = Math.sqrt (pi / (2.0 * x))
        in
          check ("besselI(0.5, x) closed form at x=" ^ Real.toString x,
            approxRel (1.0e~12, 0.0, Special.besselI (0.5, x), iHalfRef));
          check ("besselK(0.5, x) closed form at x=" ^ Real.toString x,
            approxRel (1.0e~12, 0.0, Special.besselK (0.5, x), kHalfRef));
          check ("besselKe(0.5, x) closed form at x=" ^ Real.toString x,
            approxRel (1.0e~12, 0.0, Special.besselKe (0.5, x), keHalfRef))
        end) xMod;

      List.app (fn nu =>
        (List.app (fn x =>
          let
            val iv = Special.besselI (nu, x)
            val ive = Special.besselIe (nu, x)
            val kv = Special.besselK (nu, x)
            val kve = Special.besselKe (nu, x)
            val iv1 = Special.besselI (nu + 1.0, x)
            val kv1 = Special.besselK (nu + 1.0, x)
            val wronsk = iv * kv1 + iv1 * kv
          in
            check ("besselIe scaling nu=" ^ Real.toString nu ^ " x=" ^ Real.toString x,
              approxRel (1.0e~12, 1.0e~15, ive, Math.exp (~x) * iv));
            check ("besselKe scaling nu=" ^ Real.toString nu ^ " x=" ^ Real.toString x,
              approxRel (1.0e~12, 1.0e~15, kve, Math.exp x * kv));
            check ("Bessel Wronskian I_nu*K_{nu+1} + I_{nu+1}*K_nu = 1/x",
              approxRel (1.0e~11, 0.0, wronsk, 1.0 / x))
          end) xMod;
         List.app (fn x =>
          let
            val ive = Special.besselIe (nu, x)
            val kve = Special.besselKe (nu, x)
            val ive1 = Special.besselIe (nu + 1.0, x)
            val kve1 = Special.besselKe (nu + 1.0, x)
            val wronskScaled = ive * kve1 + ive1 * kve
          in
            check ("besselIe/Ke finite at large x=" ^ Real.toString x ^ " nu=" ^ Real.toString nu,
              Real.isFinite ive andalso Real.isFinite kve andalso ive > 0.0 andalso kve > 0.0);
            check ("Scaled Bessel Wronskian at large x=" ^ Real.toString x ^ " nu=" ^ Real.toString nu,
              approxRel (1.0e~11, 0.0, wronskScaled, 1.0 / x))
          end) xLarge)) nuList;

      check ("besselI recurrence at nu=2.5, x=3.2",
        approxRel (1.0e~12, 0.0,
          Special.besselI (1.5, 3.2) - Special.besselI (3.5, 3.2),
          (5.0 / 3.2) * Special.besselI (2.5, 3.2)));
      check ("besselK recurrence at nu=2.5, x=3.2",
        approxRel (1.0e~12, 0.0,
          Special.besselK (3.5, 3.2) - Special.besselK (1.5, 3.2),
          (5.0 / 3.2) * Special.besselK (2.5, 3.2)))
    end

  fun testIntegrateQuadAndOrthogonalRules () =
    let
      val pi = Math.pi
      val opts = Integrate.defaultQuadOpts

      (* Finite intervals *)
      val rSin = Integrate.quad opts (Math.sin, Integrate.Finite 0.0, Integrate.Finite pi)
      val rGauss = Integrate.quad opts
        (fn x => Math.exp (~x * x), Integrate.Finite 0.0, Integrate.Finite 1.0)
      val rSing = Integrate.quad opts
        (fn x => 1.0 / Math.sqrt x, Integrate.Finite 0.0, Integrate.Finite 1.0)
      val rLogSing = Integrate.quad opts
        (fn x => ~(Math.ln x), Integrate.Finite 0.0, Integrate.Finite 1.0)

      (* Semi-infinite & infinite intervals *)
      val rSemiPos = Integrate.quad opts
        (fn x => Math.exp (~x), Integrate.Finite 0.0, Integrate.PosInf)
      val rSemiNeg = Integrate.quad opts
        (fn x => 1.0 / (1.0 + x * x), Integrate.NegInf, Integrate.Finite 0.0)
      val rInf = Integrate.quad opts
        (fn x => Math.exp (~x * x), Integrate.NegInf, Integrate.PosInf)

      (* Sign flip & zero-width *)
      val rFlip = Integrate.quad opts (Math.sin, Integrate.Finite pi, Integrate.Finite 0.0)
      val rZero = Integrate.quad opts (Math.cos, Integrate.Finite 2.0, Integrate.Finite 2.0)

      (* Orthogonal quadrature polynomial exactness up to degree 2n - 1 *)
      fun evalRule ({nodes, weights} : {nodes : RealVector.vector, weights : RealVector.vector},
                    f : real -> real) : real =
        let
          val n = RealVector.length nodes
          fun loop (i, acc) =
            if i >= n then acc
            else loop (i + 1, acc + RealVector.sub (weights, i) * f (RealVector.sub (nodes, i)))
        in
          loop (0, 0.0)
        end

      fun isAscending (v : RealVector.vector) : bool =
        let
          val n = RealVector.length v
          fun loop i =
            if i + 1 >= n then true
            else RealVector.sub (v, i) < RealVector.sub (v, i + 1) andalso loop (i + 1)
        in
          loop 0
        end

      fun allPositive (v : RealVector.vector) : bool =
        let
          val n = RealVector.length v
          fun loop i =
            if i >= n then true
            else RealVector.sub (v, i) > 0.0 andalso loop (i + 1)
        in
          loop 0
        end

      val gl6 = Integrate.gaussLegendre 6
      val gh6 = Integrate.gaussHermite 6
      val gla5 = Integrate.gaussLaguerre (5, 0.0)
      val gla6a = Integrate.gaussLaguerre (6, 1.5)
    in
      check ("quad sin on [0, pi] = 2",
        #converged rSin andalso approx (1.0e~11, #value rSin, 2.0) andalso #evaluations rSin > 0);
      check ("quad exp(-x^2) on [0, 1]",
        #converged rGauss andalso approx (1.0e~11, #value rGauss, 0.5 * Math.sqrt pi * Special.erf 1.0));
      check ("quad endpoint singularity 1/sqrt(x) on (0, 1) = 2",
        #converged rSing andalso approx (1.0e~7, #value rSing, 2.0));
      check ("quad endpoint singularity -ln(x) on (0, 1) = 1",
        #converged rLogSing andalso approx (1.0e~8, #value rLogSing, 1.0));
      check ("quad semi-infinite [0, +inf) exp(-x) = 1",
        #converged rSemiPos andalso approx (1.0e~9, #value rSemiPos, 1.0));
      check ("quad semi-infinite (-inf, 0] 1/(1+x^2) = pi/2",
        #converged rSemiNeg andalso approx (1.0e~9, #value rSemiNeg, 0.5 * pi));
      check ("quad infinite (-inf, +inf) exp(-x^2) = sqrt(pi)",
        #converged rInf andalso approx (1.0e~9, #value rInf, Math.sqrt pi));
      check ("quad a > b flips sign",
        #converged rFlip andalso approx (1.0e~12, #value rFlip, ~(#value rSin)));
      check ("quad a = b returns 0.0",
        #converged rZero andalso Real.== (#value rZero, 0.0));

      Expect.raises ("quad negative absTol raises MathError.Domain", isMathDomain,
        fn () => Integrate.quad {absTol = ~1.0e~6, relTol = 1.0e~8, maxSubdivisions = 50}
          (Math.sin, Integrate.Finite 0.0, Integrate.Finite 1.0));
      Expect.raises ("quad negative relTol raises MathError.Domain", isMathDomain,
        fn () => Integrate.quad {absTol = 1.0e~8, relTol = ~1.0e~6, maxSubdivisions = 50}
          (Math.sin, Integrate.Finite 0.0, Integrate.Finite 1.0));
      Expect.raises ("quad maxSubdivisions <= 0 raises MathError.Domain", isMathDomain,
        fn () => Integrate.quad {absTol = 1.0e~8, relTol = 1.0e~8, maxSubdivisions = 0}
          (Math.sin, Integrate.Finite 0.0, Integrate.Finite 1.0));
      Expect.raises ("quad NaN Finite bound raises MathError.Domain", isMathDomain,
        fn () => Integrate.quad opts (Math.sin, Integrate.Finite (0.0 / 0.0), Integrate.Finite 1.0));

      check ("gaussLegendre(6) ascending nodes & positive weights",
        RealVector.length (#nodes gl6) = 6
        andalso isAscending (#nodes gl6)
        andalso allPositive (#weights gl6));
      check ("gaussLegendre(6) exact up to degree 11",
        List.all (fn deg =>
          let
            val exact = if deg mod 2 = 1 then 0.0 else 2.0 / Real.fromInt (deg + 1)
            val got = evalRule (gl6, fn x => Math.pow (x, Real.fromInt deg))
          in
            approx (1.0e~13, got, exact)
          end) (List.tabulate (12, fn d => d)));

      check ("gaussHermite(6) ascending nodes & positive weights",
        RealVector.length (#nodes gh6) = 6
        andalso isAscending (#nodes gh6)
        andalso allPositive (#weights gh6));
      check ("gaussHermite(6) exact up to degree 11",
        List.all (fn deg =>
          let
            val exact =
              if deg mod 2 = 1 then 0.0
              else Special.gamma (0.5 * Real.fromInt (deg + 1))
            val got = evalRule (gh6, fn x => Math.pow (x, Real.fromInt deg))
          in
            approxRel (1.0e~12, 1.0e~13, got, exact)
          end) (List.tabulate (12, fn d => d)));

      check ("gaussLaguerre(5, 0) exact up to degree 9",
        isAscending (#nodes gla5) andalso allPositive (#weights gla5)
        andalso List.all (fn deg =>
          let
            val exact = Special.gamma (Real.fromInt (deg + 1))
            val got = evalRule (gla5, fn x => Math.pow (x, Real.fromInt deg))
          in
            approxRel (1.0e~12, 1.0e~13, got, exact)
          end) (List.tabulate (10, fn d => d)));
      check ("gaussLaguerre(6, 1.5) exact up to degree 11",
        isAscending (#nodes gla6a) andalso allPositive (#weights gla6a)
        andalso List.all (fn deg =>
          let
            val exact = Special.gamma (2.5 + Real.fromInt deg)
            val got = evalRule (gla6a, fn x => Math.pow (x, Real.fromInt deg))
          in
            approxRel (1.0e~11, 1.0e~12, got, exact)
          end) (List.tabulate (12, fn d => d)));

      Expect.raises ("gaussLegendre 0 raises MathError.Domain", isMathDomain,
        fn () => Integrate.gaussLegendre 0);
      Expect.raises ("gaussHermite -1 raises MathError.Domain", isMathDomain,
        fn () => Integrate.gaussHermite ~1);
      Expect.raises ("gaussLaguerre alpha=-1 raises MathError.Domain", isMathDomain,
        fn () => Integrate.gaussLaguerre (4, ~1.0))
    end

  fun testIntegrateAuditRegressions () =
    let
      val tightOpts : Integrate.quad_opts = {
        absTol = 1.0e~12,
        relTol = 1.0e~12,
        maxSubdivisions = 200
      }
      (* 1. Semi-infinite & infinite Gaussian with tight tolerances (exercises t near 0 / +-1 where f=0 and t^2 underflows) *)
      val rHalfGauss = Integrate.quad tightOpts
        (fn x => Math.exp (~(x * x)), Integrate.Finite 0.0, Integrate.PosInf)
      val rNegGauss = Integrate.quad tightOpts
        (fn x => Math.exp (~(x * x)), Integrate.NegInf, Integrate.Finite 0.0)
      val rFullGauss = Integrate.quad tightOpts
        (fn x => Math.exp (~(x * x)), Integrate.NegInf, Integrate.PosInf)

      (* 2. Singular integrand exercising Wynn epsilon extrapolation convergence (formerly corrupted to 0.0!) *)
      val rSingCube = Integrate.quad {absTol = 1.0e~11, relTol = 1.0e~11, maxSubdivisions = 200}
        (fn x => Math.pow (x, ~0.75), Integrate.Finite 0.0, Integrate.Finite 1.0)

      (* 3. Identically zero integrand *)
      val rZeroFn = Integrate.quad tightOpts
        (fn _ => 0.0, Integrate.Finite 0.0, Integrate.Finite 10.0)
    in
      check ("quad [0, +inf) exp(-x^2) tight tol no 0/0 NaN",
        #converged rHalfGauss andalso approx (1.0e~10, #value rHalfGauss, 0.5 * Math.sqrt Math.pi));
      check ("quad (-inf, 0] exp(-x^2) tight tol no 0/0 NaN",
        #converged rNegGauss andalso approx (1.0e~10, #value rNegGauss, 0.5 * Math.sqrt Math.pi));
      check ("quad (-inf, +inf) exp(-x^2) tight tol no 0/0 NaN",
        #converged rFullGauss andalso approx (1.0e~10, #value rFullGauss, Math.sqrt Math.pi));
      check ("quad x^(-3/4) on (0, 1) = 4 via Wynn extrapolation",
        #converged rSingCube andalso approx (1.0e~7, #value rSingCube, 4.0) andalso #absError rSingCube >= 0.0);
      check ("quad zero integrand returns 0 with 0 error",
        #converged rZeroFn andalso Real.== (#value rZeroFn, 0.0) andalso Real.== (#absError rZeroFn, 0.0))
    end

  fun testSpecialClgamma () =
    let
      val pi = Math.pi
      val testPts = [
        Complex.rect (1.7, 2.3),
        Complex.rect (0.25, 1.5),
        Complex.rect (0.25, ~1.5),
        Complex.rect (~1.7, 25.0),
        Complex.rect (~1.7, ~25.0),
        Complex.rect (~3.3, 0.4),
        Complex.rect (0.0, 1.0),
        Complex.rect (12.5, ~4.2)
      ]
      val zRec = Complex.rect (2.4, ~1.3)
      val recLhs = Special.clgamma (Complex.add (zRec, Complex.one))
      val recRhs = Complex.add (Special.clgamma zRec, Complex.ln zRec)
      (* Continuity across floor(x) seam at x = -1 and x = -2 away from poles, plus branch-cut approach *)
      val imUpM1a = #im (Special.clgamma (Complex.rect (~0.99999, 0.5)))
      val imUpM1b = #im (Special.clgamma (Complex.rect (~1.00001, 0.5)))
      val imUpM2a = #im (Special.clgamma (Complex.rect (~1.99999, 0.5)))
      val imUpM2b = #im (Special.clgamma (Complex.rect (~2.00001, 0.5)))
      val imDnM1a = #im (Special.clgamma (Complex.rect (~0.99999, ~0.5)))
      val imDnM1b = #im (Special.clgamma (Complex.rect (~1.00001, ~0.5)))
      val imNearCut1 = #im (Special.clgamma (Complex.rect (~0.5, 1.0e~6)))
      val imNearCut2 = #im (Special.clgamma (Complex.rect (~1.5, 1.0e~6)))
    in
      check ("clgamma(1) = 0, clgamma(2) = 0, clgamma(5) = ln 24",
        approxC (1.0e~14, Special.clgamma Complex.one, Complex.zero)
        andalso approxC (1.0e~14, Special.clgamma (Complex.fromReal 2.0), Complex.zero)
        andalso approxC (1.0e~14, Special.clgamma (Complex.fromReal 5.0), Complex.fromReal (Math.ln 24.0)));
      check ("clgamma(100) matches Special.lgamma",
        approxC (1.0e~13, Special.clgamma (Complex.fromReal 100.0), Complex.fromReal (Special.lgamma 100.0)));
      check ("clgamma(-0.5 + 0i) and Schwarz reflection (-0.5 - 0i)",
        approxC (1.0e~14, Special.clgamma (Complex.rect (~0.5, 0.0)),
          Complex.rect (Special.lgamma ~0.5, ~pi))
        andalso approxC (1.0e~14, Special.clgamma (Complex.rect (~0.5, ~0.0)),
          Complex.rect (Special.lgamma ~0.5, pi))
        andalso approxC (1.0e~14, Special.clgamma (Complex.rect (~1.5, 0.0)),
          Complex.rect (Special.lgamma ~1.5, ~2.0 * pi)));
      List.app (fn z =>
        check ("exp(clgamma z) = Complex.gamma z at (" ^ Real.toString (#re z) ^ "," ^ Real.toString (#im z) ^ ")",
          approxCRel (1.0e~11, 1.0e~40, Complex.exp (Special.clgamma z), Complex.gamma z)))
        testPts;
      check ("clgamma(z+1) = clgamma(z) + ln(z) recurrence",
        approxC (1.0e~13, recLhs, recRhs));
      check ("clgamma imaginary part continuous across floor(x) seams and branch-cut approach",
        Real.abs (imUpM1a - imUpM1b) < 1.0e~4
        andalso Real.abs (imUpM2a - imUpM2b) < 1.0e~4
        andalso Real.abs (imDnM1a - imDnM1b) < 1.0e~4
        andalso approx (1.0e~13, imUpM1a, ~imDnM1a)
        andalso approx (1.0e~4, imNearCut1, ~pi)
        andalso approx (1.0e~4, imNearCut2, ~2.0 * pi));
      check ("clgamma poles return +inf and NaN returns NaN",
        not (Real.isFinite (#re (Special.clgamma Complex.zero)))
        andalso #re (Special.clgamma Complex.zero) > 0.0
        andalso not (Real.isFinite (#re (Special.clgamma (Complex.fromReal ~2.0))))
        andalso Complex.isNan (Special.clgamma (Complex.rect (0.0 / 0.0, 1.0))))
    end

  fun testGolubWelschHighOrder () =
    let
      val pi = Math.pi
      fun isStrictAsc (v : RealVector.vector) : bool =
        let
          val n = RealVector.length v
          fun lp i =
            if i + 1 >= n then true
            else RealVector.sub (v, i) < RealVector.sub (v, i + 1) andalso lp (i + 1)
        in lp 0 end
      fun allPos (v : RealVector.vector) : bool =
        RealVector.all (fn w => Real.isFinite w andalso w > 0.0) v
      fun sumVec (v : RealVector.vector) : real =
        RealVector.foldl (op +) 0.0 v
      fun evalRule ({nodes, weights} : {nodes : RealVector.vector, weights : RealVector.vector},
                    f : real -> real) : real =
        let
          val n = RealVector.length nodes
          fun lp (i, acc) =
            if i >= n then acc
            else lp (i + 1, acc + RealVector.sub (weights, i) * f (RealVector.sub (nodes, i)))
        in lp (0, 0.0) end
      fun checkSym ({nodes, weights} : {nodes : RealVector.vector, weights : RealVector.vector}) : bool =
        let
          val n = RealVector.length nodes
          fun lp i =
            if i >= n div 2 then true
            else
              let val j = n - 1 - i
              in
                approx (1.0e~14, RealVector.sub (nodes, i), ~(RealVector.sub (nodes, j)))
                andalso approx (1.0e~14, RealVector.sub (weights, i), RealVector.sub (weights, j))
                andalso lp (i + 1)
              end
        in
          lp 0 andalso (n mod 2 = 0 orelse Real.== (RealVector.sub (nodes, n div 2), 0.0))
        end

      val ns = [1, 2, 16, 32, 64]
    in
      List.app (fn n =>
        let
          val gl = Integrate.gaussLegendre n
          val gh = Integrate.gaussHermite n
          val la = Integrate.gaussLaguerre (n, 0.5)
          val glCos = evalRule (gl, fn x => Math.cos (2.0 * x))
          val glCosExact = Math.sin 2.0
          val ghCos = evalRule (gh, fn x => Math.cos x)
          val ghCosExact = Math.sqrt pi * Math.exp (~0.25)
          (* integral_0^inf x^0.5 * exp(-x) / (1 + 0.1*x) * ... test polynomial exactness up to deg min(2n-1, 8) *)
          val deg = Int.min (2 * n - 1, 8)
          val laPow = evalRule (la, fn x => Math.pow (x, Real.fromInt deg))
          val laPowExact = Special.gamma (Real.fromInt deg + 1.5)
          val glPow = evalRule (gl, fn x => Math.pow (x, Real.fromInt (2 * (deg div 2))))
          val glPowExact = 2.0 / Real.fromInt (2 * (deg div 2) + 1)
          val ghPow = evalRule (gh, fn x => Math.pow (x, Real.fromInt (2 * (deg div 2))))
          val ghPowExact = Special.gamma (0.5 * Real.fromInt (2 * (deg div 2) + 1))
        in
          check ("gaussLegendre(" ^ Int.toString n ^ ") nodes/weights/sym",
            RealVector.length (#nodes gl) = n
            andalso isStrictAsc (#nodes gl)
            andalso allPos (#weights gl)
            andalso checkSym gl
            andalso approx (1.0e~13, sumVec (#weights gl), 2.0)
            andalso approx (1.0e~12, glPow, glPowExact)
            andalso (n < 16 orelse approx (1.0e~12, glCos, glCosExact)));
          check ("gaussHermite(" ^ Int.toString n ^ ") nodes/weights/sym",
            RealVector.length (#nodes gh) = n
            andalso isStrictAsc (#nodes gh)
            andalso allPos (#weights gh)
            andalso checkSym gh
            andalso approxRel (1.0e~12, 1.0e~13, sumVec (#weights gh), Math.sqrt pi)
            andalso approxRel (1.0e~11, 1.0e~12, ghPow, ghPowExact)
            andalso (n < 16 orelse approxRel (1.0e~11, 1.0e~12, ghCos, ghCosExact)));
          check ("gaussLaguerre(" ^ Int.toString n ^ ", 0.5) nodes/weights/exact",
            RealVector.length (#nodes la) = n
            andalso isStrictAsc (#nodes la)
            andalso allPos (#weights la)
            andalso approxRel (1.0e~12, 1.0e~13, sumVec (#weights la), Special.gamma 1.5)
            andalso approxRel (1.0e~11, 1.0e~12, laPow, laPowExact))
        end) ns;
      let
        val la64 = Integrate.gaussLaguerre (64, 2.0)
        val x4 = evalRule (la64, fn x => x * x * x * x)
      in
        check ("gaussLaguerre(64, 2.0) weight sum & x^4 exact",
          RealVector.length (#nodes la64) = 64
          andalso isStrictAsc (#nodes la64)
          andalso allPos (#weights la64)
          andalso approxRel (1.0e~11, 1.0e~12, sumVec (#weights la64), Special.gamma 3.0)
          andalso approxRel (1.0e~10, 1.0e~11, x4, Special.gamma 7.0))
      end
    end

  val tests =
    Test.describe "math/float/integrate_special"
      [Test.it "special-polygamma-and-tail-fns" testSpecialPolygammaAndTailFns,
       Test.it "special-owensT-and-bessel" testSpecialOwensTAndBessel,
       Test.it "special-clgamma" testSpecialClgamma,
       Test.it "integrate-quad-and-orthogonal-rules" testIntegrateQuadAndOrthogonalRules,
       Test.it "integrate-audit-regressions" testIntegrateAuditRegressions,
       Test.it "integrate-golub-welsch-high-order" testGolubWelschHighOrder]
end

structure MathIntegrateSpecialTestsMain =
  Main (struct val name = "math/float/integrate_special" val tests = MathIntegrateSpecialTests.tests end)
val () = MathIntegrateSpecialTestsMain.main ()
