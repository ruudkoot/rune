(* libraries: test/unit rational math/algebra math/realinf *)
(* Black-box acceptance tests for BallAnalysis (39 PARI sums routines) and
   LSeries (Dokchitser/Cohen-Molin functional-equation L-series engine). *)
structure AnalysisLSeriesTest =
struct
  structure M = Mag
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure CE = ComplexElem
  structure SB = SpecialBall
  structure BA = BallAnalysis
  structure LS = LSeries
  structure R = Rational

  val P = 128
  val P256 = 256

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun cbRat (prec : int, pr : int, dr : int, pi : int, di : int) : CB.t =
    CB.fromRationalPair prec (q (pr, dr), q (pi, di))

  fun rbFromStr (prec : int, s : string) : RB.t =
    case RB.fromString prec s of
      SOME v => v
    | NONE => (Expect.fail ("bad real string: " ^ s); RB.indeterminate)

  fun expectRBClose (label : string, minAcc : int, actual : RB.t, expected : RB.t) : unit =
    (Expect.that (label ^ "-finite (got " ^ RB.toBallString (12, actual) ^ ")", RB.isFinite actual);
     Expect.that (label ^ "-acc (got " ^ Int.toString (RB.relAccuracyBits actual) ^ ")",
       RB.relAccuracyBits actual >= minAcc);
     Expect.that (label ^ "-overlaps (got " ^ RB.toBallString (12, actual) ^
       " vs " ^ RB.toBallString (12, expected) ^ ")",
       RB.overlaps (actual, expected)))

  fun expectCBClose (label : string, minAcc : int, actual : CB.t, expected : CB.t) : unit =
    (Expect.that (label ^ "-finite (got " ^ CB.toBallString (12, actual) ^ ")", CB.isFinite actual);
     Expect.that (label ^ "-acc (got " ^ Int.toString (CB.relAccuracyBits actual) ^ ")",
       CB.relAccuracyBits actual >= minAcc);
     Expect.that (label ^ "-overlaps (got " ^ CB.toBallString (12, actual) ^
       " vs " ^ CB.toBallString (12, expected) ^ ")",
       CB.overlaps (actual, expected)))

  fun expectHeuristicRBClose (label : string, minAcc : int, tolExp : int, actual : RB.t, expected : RB.t) : unit =
    (Expect.that (label ^ "-finite (got " ^ RB.toBallString (12, actual) ^ ")", RB.isFinite actual);
     Expect.that (label ^ "-acc (got " ^ Int.toString (RB.relAccuracyBits actual) ^ ")",
       RB.relAccuracyBits actual >= minAcc);
     Expect.that (label ^ "-within-tol (got " ^ RB.toBallString (15, actual) ^
       " vs " ^ RB.toBallString (15, expected) ^ ")",
       RB.overlaps (actual, RB.addError2Exp (expected, z tolExp))))

  fun expectHeuristicCBClose (label : string, minAcc : int, tolExp : int, actual : CB.t, expected : CB.t) : unit =
    (Expect.that (label ^ "-finite (got " ^ CB.toBallString (12, actual) ^ ")", CB.isFinite actual);
     Expect.that (label ^ "-acc (got " ^ Int.toString (CB.relAccuracyBits actual) ^ ")",
       CB.relAccuracyBits actual >= minAcc);
     Expect.that (label ^ "-within-tol (got " ^ CB.toBallString (15, actual) ^
       " vs " ^ CB.toBallString (15, expected) ^ ")",
       CB.overlaps (actual, CB.addError2Exp (expected, z tolExp))))

  fun expectRBContains (label : string, minAcc : int, container : RB.t, exact : RB.t) : unit =
    (Expect.that (label ^ "-finite (got " ^ RB.toBallString (12, container) ^ ")", RB.isFinite container);
     Expect.that (label ^ "-acc (got " ^ Int.toString (RB.relAccuracyBits container) ^ ")",
       RB.relAccuracyBits container >= minAcc);
     Expect.that (label ^ "-contains (got " ^ RB.toBallString (12, container) ^
       " vs " ^ RB.toBallString (12, exact) ^ ")",
       RB.contains (container, exact)))

  fun expectCBContains (label : string, minAcc : int, container : CB.t, exact : CB.t) : unit =
    (Expect.that (label ^ "-finite (got " ^ CB.toBallString (12, container) ^ ")", CB.isFinite container);
     Expect.that (label ^ "-acc (got " ^ Int.toString (CB.relAccuracyBits container) ^ ")",
       CB.relAccuracyBits container >= minAcc);
     Expect.that (label ^ "-contains (got " ^ CB.toBallString (12, container) ^
       " vs " ^ CB.toBallString (12, exact) ^ ")",
       CB.contains (container, exact)))

  fun expectRigorValid (label : string, r : MathError.rigor) : unit =
    case r of
      MathError.Certified => ()
    | MathError.Heuristic => ()

  fun expectRigorCertified (label : string, r : MathError.rigor) : unit =
    case r of
      MathError.Certified => ()
    | MathError.Heuristic => Expect.fail (label ^ ": expected MathError.Certified, got Heuristic")

  fun expectRigorHeuristic (label : string, r : MathError.rigor) : unit =
    case r of
      MathError.Heuristic => ()
    | MathError.Certified => Expect.fail (label ^ ": expected MathError.Heuristic, got Certified")

  (* ---- 1. BallAnalysis: Quadrature ---- *)
  fun testQuadrature () =
    let
      (* Finite..Finite: int_0^1 4/(1+x^2) dx = pi *)
      fun fPi p x = CB.divide p (CB.fromInt 4, CB.add p (CB.one, CB.sqr p x))
      val tabPi = BA.intNumInit P (BA.Finite RB.zero, BA.Finite RB.one, NONE)
      val tabPiM = BA.intNumInit P (BA.Finite RB.zero, BA.Finite RB.one, SOME 5)
      val resPi1 = BA.intNum P (fPi, BA.Finite RB.zero, BA.Finite RB.one, NONE)
      val resPi2 = BA.intNum P (fPi, BA.Finite RB.zero, BA.Finite RB.one, SOME tabPi)
      val resPi3 = BA.intNum P (fPi, BA.Finite RB.zero, BA.Finite RB.one, SOME tabPiM)
      val exactPi = CB.fromRealBall (RC.pi (P + 64))

      (* Finite..PosInf: int_0^oo exp(-x^2) dx = sqrt(pi)/2 *)
      fun fGauss p x = CE.exp p (CB.neg (CB.sqr p x))
      val resHalfGauss = BA.intNum P (fGauss, BA.Finite RB.zero, BA.PosInf, NONE)
      val exactHalfGauss = CB.fromRealBall (RB.mul2Exp (RC.sqrtPi (P + 64), z ~1))

      (* NegInf..PosInf: int_{-oo}^{oo} exp(-x^2) dx = sqrt(pi) *)
      val resFullGauss = BA.intNum P (fGauss, BA.NegInf, BA.PosInf, NONE)
      val exactFullGauss = CB.fromRealBall (RC.sqrtPi (P + 64))

      (* NegInf..Finite: int_{-oo}^0 exp(x) dx = 1 *)
      fun fExp p x = CE.exp p x
      val resNegInf = BA.intNum P (fExp, BA.NegInf, BA.Finite RB.zero, NONE)

      (* SingFinite: int_0^1 1/sqrt(x) dx = 2 *)
      fun fInvSqrt p x = CB.inv p (CB.sqrt p x)
      val sing0 = BA.SingFinite {point = RB.zero, alpha = RB.fromRational P (q (~1, 2))}
      val resSing1 = BA.intNum P (fInvSqrt, sing0, BA.Finite RB.one, NONE)

      (* SingFinite at right endpoint alone: int_0^1 1/sqrt(1-x) dx = 2 *)
      fun fInvSqrt1mx p x = CB.inv p (CB.sqrt p (CB.sub p (CB.one, x)))
      val sing1 = BA.SingFinite {point = RB.one, alpha = RB.fromRational P (q (~1, 2))}
      val resSingRight = BA.intNum P (fInvSqrt1mx, BA.Finite RB.zero, sing1, NONE)

      (* Two SingFinite endpoints: int_0^1 1/sqrt(x*(1-x)) dx = pi *)
      fun fBetaHalf p x = CB.inv p (CB.sqrt p (CB.mul p (x, CB.sub p (CB.one, x))))
      val resSing2 = BA.intNum P (fBetaHalf, sing0, sing1, NONE)

      (* ExpDecay: int_0^oo exp(-x)*cos(x) dx = 1/2 *)
      fun fExpCos p x = CB.mul p (CE.exp p (CB.neg x), CE.cos p x)
      val expPos = BA.ExpDecay {sign = 1, rate = RB.one}
      val resExpPos = BA.intNum P (fExpCos, BA.Finite RB.zero, expPos, NONE)

      (* ExpDecay at -oo: int_{-oo}^0 exp(2x) dx = 1/2 *)
      fun fExp2 p x = CE.exp p (CB.mul2Exp (x, z 1))
      val expNeg = BA.ExpDecay {sign = ~1, rate = RB.fromInt 2}
      val resExpNeg = BA.intNum P (fExp2, expNeg, BA.Finite RB.zero, NONE)

      (* intNumGaussInit / intNumGauss *)
      val gTab = BA.intNumGaussInit P (SOME 16)
      fun fPoly4 p x = CB.powInt p (x, z 4)
      val resGaussPoly = BA.intNumGauss P (fPoly4, CB.zero, CB.one, SOME gTab)
      fun fSin p x = CE.sin p x
      val resGaussSin = BA.intNumGauss P (fSin, CB.zero, CB.fromRealBall (RC.pi P), NONE)

      (* intCirc: Cauchy integral (1/(2*pi*i)) * oint f(z) dz *)
      fun fCauchy1 p zv = CB.divide p (CE.exp p zv, CB.sub p (zv, CB.one))
      val resCirc1 = BA.intCirc P (fCauchy1, CB.zero, RB.fromInt 2, NONE)
      fun fCauchy2 p zv = CB.inv p (CB.sub p (zv, CB.one))
      val resCirc2 = BA.intCirc P (fCauchy2, CB.one, RB.fromRational P (q (1, 2)), NONE)
      fun fCauchy3 p zv =
        CB.divide p (CB.add p (CB.powInt p (zv, z 3), CB.mul2Exp (zv, z 1)), CB.sqr p zv)
      val resCirc3 = BA.intCirc P (fCauchy3, CB.zero, RB.one, NONE)

      (* intNumOsc: int_0^oo exp(-x)*sin(x) dx = 1/2 *)
      fun fOscReal p x = RB.mul p (RE.exp p (RB.neg x), RE.sin p x)
      fun phaseId _ x = x
      val resOsc = BA.intNumOsc P (fOscReal, RB.zero, phaseId)

      (* intNumRomb: int_0^1 4/(1+x^2) dx = pi and int_0^2 x^3 dx = 4 *)
      fun fPiReal p x = RB.divide p (RB.fromInt 4, RB.add p (RB.one, RB.sqr p x))
      val resRombPi = BA.intNumRomb P (fPiReal, RB.zero, RB.one)
      fun fCubeReal p x = RB.powInt p (x, z 3)
      val resRombCube = BA.intNumRomb P (fCubeReal, RB.zero, RB.fromInt 2)

      (* intFuncInit *)
      val _ = BA.intFuncInit P (fPi, BA.Finite RB.zero, BA.Finite RB.one, SOME tabPi)
    in
      expectCBClose ("intNum-pi-none", 100, #value resPi1, exactPi);
      expectCBClose ("intNum-pi-tab", 100, #value resPi2, exactPi);
      expectCBClose ("intNum-pi-tab-m5", 100, #value resPi3, exactPi);
      expectRigorHeuristic ("intNum-rigor", #rigor resPi1);

      expectHeuristicCBClose ("intNum-half-gauss", 100, ~85, #value resHalfGauss, exactHalfGauss);
      expectCBClose ("intNum-full-gauss", 100, #value resFullGauss, exactFullGauss);
      expectHeuristicCBClose ("intNum-neg-inf", 100, ~100, #value resNegInf, CB.one);
      expectCBClose ("intNum-sing-1/sqrt(x)", 100, #value resSing1, CB.fromInt 2);
      expectCBClose ("intNum-sing-1/sqrt(1-x)", 100, #value resSingRight, CB.fromInt 2);
      expectCBClose ("intNum-sing-beta(1/2,1/2)", 100, #value resSing2, exactPi);
      expectCBClose ("intNum-expdecay-pos", 100, #value resExpPos, cbRat (P, 1, 2, 0, 1));
      expectCBClose ("intNum-expdecay-neg", 100, #value resExpNeg, cbRat (P, 1, 2, 0, 1));

      expectCBClose ("intNumGauss-x^4", 110, #value resGaussPoly, cbRat (P, 1, 5, 0, 1));
      expectCBClose ("intNumGauss-sin", 100, #value resGaussSin, CB.fromInt 2);
      expectRigorValid ("intNumGauss-rigor", #rigor resGaussPoly);

      expectCBClose ("intCirc-exp(z)/(z-1)", 100, #value resCirc1, CB.fromRealBall (RC.e (P + 64)));
      expectCBClose ("intCirc-1/(z-1)", 100, #value resCirc2, CB.one);
      expectCBClose ("intCirc-(z^3+2z)/z^2", 100, #value resCirc3, CB.fromInt 2);
      expectRigorValid ("intCirc-rigor", #rigor resCirc1);

      expectRBClose ("intNumOsc-exp(-x)sin(x)", 90, #value resOsc, RB.fromRational P (q (1, 2)));
      expectRigorValid ("intNumOsc-rigor", #rigor resOsc);

      expectRBClose ("intNumRomb-pi", 90, #value resRombPi, RC.pi (P + 64));
      expectRBClose ("intNumRomb-x^3", 100, #value resRombCube, RB.fromInt 4);
      expectRigorValid ("intNumRomb-rigor", #rigor resRombPi)
    end

  (* ---- 2. BallAnalysis: Sums & Products ---- *)
  fun testSumsAndProducts () =
    let
      val pi = RC.pi (P + 64)
      val pi2Over6 = RB.divide P (RB.sqr P pi, RB.fromInt 6)
      val pi2Over12 = RB.divide P (RB.sqr P pi, RB.fromInt 12)
      val pi4Over90 = RB.divide P (RB.powInt P (pi, z 4), RB.fromInt 90)
      val ln2 = RC.ln2 (P + 64)
      val zeta3 = SB.zetaReal (P + 64) (RB.fromInt 3)

      (* sumAlt: alternating harmonic = ln 2, Leibniz = pi/4, eta(2) = pi^2/12 *)
      fun altHarm p k =
        let val sgn = if IntInf.rem (k, z 2) = z 1 then 1 else ~1
        in CB.fromRational p (q (sgn, IntInf.toInt k)) end
      val resAltHarm = BA.sumAlt P (altHarm, z 1)

      fun altLeibniz p k =
        let val sgn = if IntInf.rem (k, z 2) = z 0 then 1 else ~1
        in CB.fromRational p (q (sgn, 2 * IntInf.toInt k + 1)) end
      val resAltLeibniz = BA.sumAlt P (altLeibniz, z 0)

      fun altEta2 p k =
        let
          val kf = CB.fromIntInf k
          val term = CB.inv p (CB.sqr p kf)
        in
          if IntInf.rem (k, z 2) = z 1 then term else CB.neg term
        end
      val resAltEta2 = BA.sumAlt P (altEta2, z 1)

      (* sumPos: zeta(2) and zeta(3) *)
      fun invSqReal p k = RB.inv p (RB.sqr p (RB.fromIntInf k))
      fun invCubeReal p k = RB.inv p (RB.powInt p (RB.fromIntInf k, z 3))
      val resPosZ2 = BA.sumPos P (invSqReal, z 1)
      val resPosZ3 = BA.sumPos P (invCubeReal, z 1)

      (* sumInf: exp(1) = sum 1/k! and complex geometric sum *)
      fun invFact p k =
        let
          fun fact (i, acc) =
            if IntInf.> (i, k) then acc else fact (IntInf.+ (i, z 1), IntInf.* (acc, i))
        in
          CB.inv p (CB.fromIntInf (fact (z 1, z 1)))
        end
      val resInfE = BA.sumInf P (invFact, z 0)

      fun geomTerm p k =
        CB.powInt p (cbRat (p, 1, 2, 1, 4), k)
      val resInfGeom = BA.sumInf P (geomTerm, z 0)
      val exactGeom = cbRat (P, 8, 5, 4, 5)

      (* sumNumInit / sumNum *)
      fun invSqCB p x = CB.inv p (CB.sqr p x)
      fun invCubeCB p x = CB.inv p (CB.powInt p (x, z 3))
      fun invPow4CB p x = CB.inv p (CB.powInt p (x, z 4))
      val sumTab = BA.sumNumInit P NONE
      val sumTabAsymp = BA.sumNumInit P (SOME (RB.fromInt ~2))
      val resSumNumZ2 = BA.sumNum P (invSqCB, z 1, SOME sumTab)
      val resSumNumZ2A = BA.sumNum P (invSqCB, z 1, SOME sumTabAsymp)
      val resSumNumZ4 = BA.sumNum P (invPow4CB, z 1, NONE)

      (* sumNumApInit / sumNumAp *)
      val apTab = BA.sumNumApInit P NONE
      val resApZ2 = BA.sumNumAp P (invSqCB, z 1, SOME apTab)
      val resApZ3 = BA.sumNumAp P (invCubeCB, z 1, NONE)

      (* sumNumLagrangeInit / sumNumLagrange *)
      val lagTab = BA.sumNumLagrangeInit P NONE
      val resLagZ2 = BA.sumNumLagrange P (invSqCB, z 1, SOME lagTab)
      val resLagZ3 = BA.sumNumLagrange P (invCubeCB, z 1, NONE)

      (* sumNumMonienInit / sumNumMonien *)
      val monTab = BA.sumNumMonienInit P NONE
      val resMonZ2 = BA.sumNumMonien P (invSqCB, z 1, SOME monTab)
      val resMonZ3 = BA.sumNumMonien P (invCubeCB, z 1, NONE)

      (* sumNumRat: sum_{n>=1} 1/(n(n+1)) = 1, sum_{n>=1} 1/n^2 = pi^2/6,
         sum_{n>=1} 1/(n^2+1) = (pi*coth(pi) - 1)/2 *)
      val resRatTele = BA.sumNumRat P (Vector.fromList [R.one], Vector.fromList [R.zero, R.one, R.one], z 1)
      val resRatZ2 = BA.sumNumRat P (Vector.fromList [R.one], Vector.fromList [R.zero, R.zero, R.one], z 1)
      val resRatCoth = BA.sumNumRat P (Vector.fromList [R.one], Vector.fromList [R.one, R.zero, R.one], z 1)
      val exactCoth =
        let
          val cothPi = RB.divide P (RE.cosh P pi, RE.sinh P pi)
        in
          CB.fromRealBall (RB.mul2Exp (RB.sub P (RB.mul P (pi, cothPi), RB.one), z ~1))
        end

      (* sumNumSidi *)
      fun invSqInt p k = CB.inv p (CB.sqr p (CB.fromIntInf k))
      val resSidiZ2 = BA.sumNumSidi P (invSqInt, z 1)
      val resSidiHarm = BA.sumNumSidi P (altHarm, z 1)

      (* sumEulerRat: sum_{p >= 2} 1/p^2 vs sum_{p >= 3} 1/p^2 + 1/4 *)
      val primeZeta2 = BA.sumEulerRat P (Vector.fromList [R.one], Vector.fromList [R.zero, R.zero, R.one], z 2)
      val primeZeta2From3 = BA.sumEulerRat P (Vector.fromList [R.one], Vector.fromList [R.zero, R.zero, R.one], z 3)
      val primeZeta2Ref = rbFromStr (P + 64, "0.4522474200410654985065433648322479341732313432398901980338")

      (* prodInf: prod_{k>=1} (1 - (1/4)^k) = sum_{m in Z} (-1)^m (1/4)^(m(3m-1)/2) (Euler pentagonal) *)
      fun pentTerm p k =
        CB.neg (CB.powInt p (CB.fromRational p (q (1, 4)), k))
      val resProdInf = BA.prodInf P (pentTerm, z 1)
      val pentSum =
        let
          val qVal = RB.fromRational P (q (1, 4))
          fun term m =
            let
              val e = (m * (3 * m - 1)) div 2
              val pwr = RB.powInt P (qVal, z e)
            in
              if m mod 2 = 0 then pwr else RB.neg pwr
            end
          fun loop m acc =
            if m > 20 then acc
            else loop (m + 1) (RB.add P (acc, RB.add P (term m, term (~m))))
        in
          CB.fromRealBall (loop 1 RB.one)
        end

      (* prodEuler: prod_{p in [2, 50]} (1 - p^(-4))^(-1) vs explicit *)
      fun eulerZ4Factor p pr =
        let val p4 = CB.powInt p (CB.fromIntInf pr, z 4)
        in CB.divide p (p4, CB.sub p (p4, CB.one)) end
      val resProdEuler = BA.prodEuler P (eulerZ4Factor, z 2, z 50)
      val explicitEuler50 =
        let
          val primes50 = [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47]
        in
          List.foldl (fn (pr, acc) => CB.mul P (acc, eulerZ4Factor P (z pr))) CB.one primes50
        end

      (* prodEulerRat: prod_{p>=2} p^2/(p^2-1) = pi^2/6, prod_{p>=2} (p^2+1)/(p^2-1) = 5/2 *)
      val resProdEulerZ2 = BA.prodEulerRat P
        (Vector.fromList [R.zero, R.zero, R.one],
         Vector.fromList [R.fromInt ~1, R.zero, R.one], z 2)
      val resProdEulerZ2From3 = BA.prodEulerRat P
        (Vector.fromList [R.zero, R.zero, R.one],
         Vector.fromList [R.fromInt ~1, R.zero, R.one], z 3)
      val resProdEulerRatio = BA.prodEulerRat P
        (Vector.fromList [R.one, R.zero, R.one],
         Vector.fromList [R.fromInt ~1, R.zero, R.one], z 2)

      (* prodNumRat: Wallis prod_{n>=1} (4n^2 - 1)/(4n^2) = 2/pi,
         telescoping prod_{n>=2} (n^2 - 1)/n^2 = 1/2,
         prod_{n>=1} (n(n+3))/((n+1)(n+2)) = 1/3 *)
      val resWallis = BA.prodNumRat P
        (Vector.fromList [R.fromInt ~1, R.zero, R.fromInt 4],
         Vector.fromList [R.zero, R.zero, R.fromInt 4], z 1)
      val resProdTele = BA.prodNumRat P
        (Vector.fromList [R.fromInt ~1, R.zero, R.one],
         Vector.fromList [R.zero, R.zero, R.one], z 2)
      val resProdThird = BA.prodNumRat P
        (Vector.fromList [R.zero, R.fromInt 3, R.one],
         Vector.fromList [R.fromInt 2, R.fromInt 3, R.one], z 1)
    in
      expectCBClose ("sumAlt-ln2", 95, #value resAltHarm, CB.fromRealBall ln2);
      expectCBClose ("sumAlt-pi/4", 95, #value resAltLeibniz, CB.fromRealBall (RB.mul2Exp (pi, z ~2)));
      expectCBClose ("sumAlt-eta(2)", 95, #value resAltEta2, CB.fromRealBall pi2Over12);
      expectRigorHeuristic ("sumAlt-rigor", #rigor resAltHarm);

      expectRBClose ("sumPos-zeta(2)", 95, #value resPosZ2, pi2Over6);
      expectRBClose ("sumPos-zeta(3)", 95, #value resPosZ3, zeta3);
      expectRigorHeuristic ("sumPos-rigor", #rigor resPosZ2);

      expectCBClose ("sumInf-e", 110, #value resInfE, CB.fromRealBall (RC.e (P + 64)));
      expectCBClose ("sumInf-geom", 110, #value resInfGeom, exactGeom);
      expectRigorValid ("sumInf-rigor", #rigor resInfE);

      expectCBClose ("sumNum-zeta(2)", 95, #value resSumNumZ2, CB.fromRealBall pi2Over6);
      expectCBClose ("sumNum-zeta(2)-asymp", 95, #value resSumNumZ2A, CB.fromRealBall pi2Over6);
      expectCBClose ("sumNum-zeta(4)", 95, #value resSumNumZ4, CB.fromRealBall pi4Over90);
      expectRigorHeuristic ("sumNum-rigor", #rigor resSumNumZ2);

      expectCBClose ("sumNumAp-zeta(2)", 95, #value resApZ2, CB.fromRealBall pi2Over6);
      expectCBClose ("sumNumAp-zeta(3)", 95, #value resApZ3, CB.fromRealBall zeta3);
      expectRigorHeuristic ("sumNumAp-rigor", #rigor resApZ2);

      expectCBClose ("sumNumLagrange-zeta(2)", 90, #value resLagZ2, CB.fromRealBall pi2Over6);
      expectCBClose ("sumNumLagrange-zeta(3)", 90, #value resLagZ3, CB.fromRealBall zeta3);
      expectRigorHeuristic ("sumNumLagrange-rigor", #rigor resLagZ2);

      expectCBClose ("sumNumMonien-zeta(2)", 90, #value resMonZ2, CB.fromRealBall pi2Over6);
      expectCBClose ("sumNumMonien-zeta(3)", 90, #value resMonZ3, CB.fromRealBall zeta3);
      expectRigorHeuristic ("sumNumMonien-rigor", #rigor resMonZ2);

      expectCBContains ("sumNumRat-telescoping=1", 110, resRatTele, CB.one);
      expectCBClose ("sumNumRat-zeta(2)", 110, resRatZ2, CB.fromRealBall pi2Over6);
      expectCBClose ("sumNumRat-coth", 105, resRatCoth, exactCoth);

      expectCBClose ("sumNumSidi-zeta(2)", 85, #value resSidiZ2, CB.fromRealBall pi2Over6);
      expectCBClose ("sumNumSidi-ln2", 85, #value resSidiHarm, CB.fromRealBall ln2);
      expectRigorHeuristic ("sumNumSidi-rigor", #rigor resSidiZ2);

      expectRBClose ("sumEulerRat-P(2)", 100, primeZeta2, primeZeta2Ref);
      expectRBClose ("sumEulerRat-P(2)-from3", 100,
        RB.add P (primeZeta2From3, RB.fromRational P (q (1, 4))), primeZeta2Ref);

      expectCBClose ("prodInf-pentagonal", 110, #value resProdInf, pentSum);
      expectRigorValid ("prodInf-rigor", #rigor resProdInf);

      expectCBClose ("prodEuler-p<=50", 110, resProdEuler, explicitEuler50);

      expectRBClose ("prodEulerRat-zeta(2)", 100, resProdEulerZ2, pi2Over6);
      expectRBClose ("prodEulerRat-zeta(2)-from3", 100,
        resProdEulerZ2From3, RB.mul P (RB.fromRational P (q (3, 4)), pi2Over6));
      expectRBContains ("prodEulerRat-5/2", 100, resProdEulerRatio, RB.fromRational P (q (5, 2)));

      expectCBClose ("prodNumRat-wallis=2/pi", 105, resWallis, CB.fromRealBall (RB.divide P (RB.fromInt 2, pi)));
      expectCBContains ("prodNumRat-tele=1/2", 110, resProdTele, cbRat (P, 1, 2, 0, 1));
      expectCBContains ("prodNumRat-1/3", 110, resProdThird, cbRat (P, 1, 3, 0, 1))
    end

  (* ---- 3. BallAnalysis: Limits, Asymptotics, Derivatives, Roots, CF, Laurent ---- *)
  fun testLimitsDerivsRootsCfLaurent () =
    let
      (* limitNum: (1 + 1/n)^n -> e, H_n - ln(n) -> gamma *)
      fun eSeq p n =
        let val ni = CB.fromIntInf n
        in CB.powInt p (CB.add p (CB.one, CB.inv p ni), n) end
      val resLimE = BA.limitNum P (eSeq, NONE)
      fun eulerGammaSeq p n =
        let
          val m = IntInf.toInt n
          fun loop (k, acc) =
            if k > m then acc
            else loop (k + 1, CB.add p (acc, CB.inv p (CB.fromInt k)))
        in
          CB.sub p (loop (1, CB.zero), CE.ln p (CB.fromIntInf n))
        end
      val resLimGamma = BA.limitNum P (eulerGammaSeq, SOME RB.one)
      (* asympNum: f(n) = 1 + 1/(2n) - 3/(4n^2) + 5/(8n^3) *)
      fun polyInvN p n =
        let
          val x = RB.inv p (RB.fromIntInf n)
          val x2 = RB.sqr p x
          val x3 = RB.mul p (x2, x)
        in
          RB.add p (RB.one,
            RB.add p (RB.mul p (RB.fromRational p (q (1, 2)), x),
              RB.add p (RB.mul p (RB.fromRational p (q (~3, 4)), x2),
                RB.mul p (RB.fromRational p (q (5, 8)), x3))))
        end
      val resAsymp = BA.asympNum P (polyInvN, NONE)
      (* asympNumRaw: f(n) = pi + e/n + i/n^2 *)
      fun rawSeq p n =
        let
          val ni = CB.fromIntInf n
          val piC = CB.fromRealBall (RC.pi p)
          val eC = CB.fromRealBall (RC.e p)
        in
          CB.add p (piC, CB.add p (CB.divide p (eC, ni), CB.divide p (CB.i, CB.sqr p ni)))
        end
      val resAsympRaw = BA.asympNumRaw P256 (rawSeq, CB.fromRealBall (RC.pi P256), NONE)
      (* derivNum *)
      fun expSq p zv = CE.exp p (CB.sqr p zv)
      fun sin2 p zv = CE.sin p (CB.mul2Exp (zv, z 1))
      fun poly5 p zv = CB.add p (CB.powInt p (zv, z 5), CB.mul p (CB.fromInt 3, CB.powInt p (zv, z 3)))
      val d0 = BA.derivNum P (expSq, CB.one, 0)
      val d1 = BA.derivNum P (expSq, CB.one, 1)
      val d2 = BA.derivNum P (sin2, CB.fromRational P (q (1, 2)), 2)
      val d3 = BA.derivNum P (poly5, CB.fromInt 2, 3)
      (* solveReal *)
      fun sqMin2 p x = RB.sub p (RB.sqr p x, RB.fromInt 2)
      fun sqMin4 p x = RB.sub p (RB.sqr p x, RB.fromInt 4)
      fun cosReal p x = RE.cos p x
      val rSqrt2 = BA.solveReal P (sqMin2, RB.one, RB.fromInt 2)
      val rTwo = BA.solveReal P (sqMin4, RB.one, RB.fromInt 3)
      val rPiHalf = BA.solveReal P (cosReal, RB.one, RB.fromInt 2)

      (* solveStep *)
      fun sinReal p x = RE.sin p x
      fun sqPlus1 p x = RB.add p (RB.sqr p x, RB.one)
      val rStepSome = BA.solveStep P (sinReal, RB.fromInt 2, RB.fromInt 4, RB.fromRational P (q (3, 10)))
      val rStepNone = BA.solveStep P (sqPlus1, RB.zero, RB.fromInt 2, RB.fromRational P (q (1, 2)))
      (* contFracInit / contFracEval: QD Stieltjes CF for ln(1+x)/x = sum (-1)^k x^k / (k+1) *)
      val lnSeriesTerms =
        Vector.tabulate (48, fn k =>
          let val r = q (if k mod 2 = 0 then 1 else ~1, k + 1)
          in RB.fromRational P r end)
      val cfTab = BA.contFracInit (lnSeriesTerms, NONE)
      val cfHalf = BA.contFracEval P (cfTab, CB.fromRational P (q (1, 2)))
      val exactLnHalf = CB.fromRealBall (RB.mul2Exp (RE.ln (P + 64) (RB.fromRational (P + 64) (q (3, 2))), z 1))
      (* laurentSeries: (exp(z) - 1) / z^3 around z0 = 0 *)
      fun laurentF p zv = CB.divide p (CB.sub p (CE.exp p zv, CB.one), CB.powInt p (zv, z 3))
      val resLaurent = BA.laurentSeries P (laurentF, CB.zero, 5)
      val laurVal = #value resLaurent
    in
      expectCBClose ("limitNum-e", 85, #value resLimE, CB.fromRealBall (RC.e (P + 64)));
      expectCBClose ("limitNum-gamma", 80, #value resLimGamma, CB.fromRealBall (RC.eulerGamma (P + 64)));
      expectRigorHeuristic ("limitNum-rigor", #rigor resLimE);

      Expect.that ("asympNum length >= 4", List.length (#value resAsymp) >= 4);
      Expect.that ("asympNum[0] = 1", R.compare (List.nth (#value resAsymp, 0), R.one) = EQUAL);
      Expect.that ("asympNum[1] = 1/2", R.compare (List.nth (#value resAsymp, 1), q (1, 2)) = EQUAL);
      Expect.that ("asympNum[2] = -3/4", R.compare (List.nth (#value resAsymp, 2), q (~3, 4)) = EQUAL);
      Expect.that ("asympNum[3] = 5/8", R.compare (List.nth (#value resAsymp, 3), q (5, 8)) = EQUAL);
      expectRigorHeuristic ("asympNum-rigor", #rigor resAsymp);

      Expect.that ("asympNumRaw length >= 3", List.length (#value resAsympRaw) >= 3);
      expectCBClose ("asympNumRaw[0] = pi", 60, List.nth (#value resAsympRaw, 0), CB.fromRealBall (RC.pi P256));
      Expect.that ("asympNumRaw[1] midpoint = e",
        CB.overlaps (CB.fromRealBall (RB.fromBigFloat (RB.mid (CB.re (List.nth (#value resAsympRaw, 1))))),
          CB.fromRealBall (RB.addError2Exp (RC.e P256, z ~60))));
      Expect.that ("asympNumRaw[2] im = 1",
        RB.overlaps (CB.im (List.nth (#value resAsympRaw, 2)), RB.one));
      expectRigorHeuristic ("asympNumRaw-rigor", #rigor resAsympRaw);

      expectCBClose ("derivNum-0", 110, #value d0, CB.fromRealBall (RC.e (P + 64)));
      expectCBClose ("derivNum-1", 100, #value d1, CB.fromRealBall (RB.mul2Exp (RC.e (P + 64), z 1)));
      expectCBClose ("derivNum-2", 95, #value d2,
        CB.fromRealBall (RB.mul P (RB.fromInt ~4, RE.sin (P + 64) RB.one)));
      expectCBClose ("derivNum-3", 90, #value d3, CB.fromInt 258);
      expectRigorValid ("derivNum-rigor", #rigor d1);

      expectRBContains ("solveReal-sqrt2", 105, #value rSqrt2, RC.sqrt2 (P + 64));
      expectRBContains ("solveReal-two", 105, #value rTwo, RB.fromInt 2);
      expectRBContains ("solveReal-pi/2", 105, #value rPiHalf, RB.mul2Exp (RC.pi (P + 64), z ~1));
      expectRigorValid ("solveReal-rigor", #rigor rSqrt2);

      (case #value rStepSome of
         SOME root => expectRBContains ("solveStep-pi", 105, root, RC.pi (P + 64))
       | NONE => Expect.fail "solveStep-pi returned NONE");
      Expect.that ("solveStep-none", not (Option.isSome (#value rStepNone)));
      expectRigorValid ("solveStep-rigor", #rigor rStepSome);

      Expect.that ("contFracEval ln(1+x)/x at 1/2 finite", CB.isFinite cfHalf);
      expectCBClose ("contFracEval ln(1+x)/x at 1/2 = 2*ln(3/2)", 50, cfHalf, exactLnHalf);

      Expect.eq Int.toString ("laurentSeries valuation", ~2, fn () => #valuation laurVal);
      Expect.that ("laurentSeries len >= 4", Vector.length (#coeffs laurVal) >= 4);
      expectCBClose ("laurentSeries c0=1", 90, Vector.sub (#coeffs laurVal, 0), CB.one);
      expectCBClose ("laurentSeries c1=1/2", 90, Vector.sub (#coeffs laurVal, 1), cbRat (P, 1, 2, 0, 1));
      expectCBClose ("laurentSeries c2=1/6", 85, Vector.sub (#coeffs laurVal, 2), cbRat (P, 1, 6, 0, 1));
      expectCBClose ("laurentSeries c3=1/24", 80, Vector.sub (#coeffs laurVal, 3), cbRat (P, 1, 24, 0, 1));
      expectRigorValid ("laurentSeries-rigor", #rigor resLaurent)
    end

  (* ---- 4. BallAnalysis: Domain & Precision Errors ---- *)
  fun testBallAnalysisErrors () =
    let
      fun isDomain (MathError.Error {kind = MathError.Domain, ...}) = true
        | isDomain _ = false
      fun isPrecision (MathError.Error {kind = MathError.Precision, ...}) = true
        | isPrecision _ = false
      fun isDomainOrPrec e = isDomain e orelse isPrecision e
    in
      Expect.raises ("solveReal same-sign bracket raises Domain",
        isDomain,
        fn () => ignore (BA.solveReal P (fn p => fn x => RB.add p (RB.sqr p x, RB.one), RB.zero, RB.one)));
      Expect.raises ("derivNum negative order raises Domain",
        isDomain,
        fn () => ignore (BA.derivNum P (fn _ => fn z => z, CB.zero, ~1)));
      Expect.raises ("intCirc non-positive radius raises Domain",
        isDomain,
        fn () => ignore (BA.intCirc P (fn _ => fn z => z, CB.zero, RB.zero, NONE)));
      Expect.raises ("laurentSeries negative order raises Domain",
        isDomain,
        fn () => ignore (BA.laurentSeries P (fn _ => fn z => z, CB.zero, ~1)));
      Expect.raises ("sumNumRat empty denominator raises MathError.Error",
        fn MathError.Error _ => true | _ => false,
        fn () => ignore (BA.sumNumRat P (Vector.fromList [R.one], Vector.fromList [], z 1)));
      Expect.raises ("sumNumRat zero denominator raises MathError.Error",
        fn MathError.Error _ => true | _ => false,
        fn () => ignore (BA.sumNumRat P (Vector.fromList [R.one], Vector.fromList [R.zero], z 1)));
      Expect.raises ("intNum prec <= 0 raises MathError.Error",
        fn MathError.Error _ => true | _ => false,
        fn () => ignore (BA.intNum 0 (fn _ => fn zv => zv, BA.Finite RB.zero, BA.Finite RB.one, NONE)))
    end

  (* ---- 4b. BallAnalysis: FFT and Ball Continued Fractions / Best Rational Appr ---- *)
  fun testFftAndContFrac () =
    let
      val sig4 = Vector.fromList [CB.fromInt 1, CB.fromInt 2, CB.fromInt 3, CB.fromInt 4]
      val emptyRoots = Vector.fromList []
      val spec4 = BA.fft P (emptyRoots, sig4)
      val rec4 = BA.fftInv P (emptyRoots, spec4)
      (* DFT([1,2,3,4]) with zeta_4 = i: [10, -2-2i, -2, -2+2i] *)
      val wantSpec = [CB.fromInt 10, cbRat (P, ~2, 1, ~2, 1), CB.fromInt ~2, cbRat (P, ~2, 1, 2, 1)]
      (* Precomputed roots: single generator w_4 = i, half roots [1, i] *)
      val spec4Gen = BA.fft P (Vector.fromList [CB.i], sig4)
      val spec4Half = BA.fft P (Vector.fromList [CB.one, CB.i], sig4)

      val cfPi = BA.contFracBall (RC.pi 128, 6)
      val cfSqrt2 = BA.contFracBall (RC.sqrt2 128, 5)
      val cfE = BA.contFracBall (RC.e 128, 7)
      val apprPi7 = BA.bestAppr (RC.pi 128, z 10)
      val apprPi113 = BA.bestAppr (RC.pi 128, z 150)
    in
      Expect.eq Int.toString ("fft len", 4, fn () => Vector.length spec4);
      List.tabulate (4, fn i =>
        expectCBClose ("fft[" ^ Int.toString i ^ "]", 90,
          Vector.sub (spec4, i), List.nth (wantSpec, i)));
      List.tabulate (4, fn i =>
        expectCBClose ("fftInv(fft)[" ^ Int.toString i ^ "]", 90,
          Vector.sub (rec4, i), Vector.sub (sig4, i)));
      List.tabulate (4, fn i =>
        expectCBClose ("fft-gen[" ^ Int.toString i ^ "]", 90,
          Vector.sub (spec4Gen, i), Vector.sub (spec4, i)));
      List.tabulate (4, fn i =>
        expectCBClose ("fft-half[" ^ Int.toString i ^ "]", 90,
          Vector.sub (spec4Half, i), Vector.sub (spec4, i)));
      Expect.raises ("fft non-pow2 raises Domain",
        fn MathError.Error {kind = MathError.Domain, ...} => true | _ => false,
        fn () => ignore (BA.fft 64 (emptyRoots, Vector.fromList [CB.one, CB.one, CB.one])));
      Expect.raises ("fft bad roots length raises DimensionMismatch",
        fn MathError.Error {kind = MathError.DimensionMismatch, ...} => true | _ => false,
        fn () => ignore (BA.fft 64 (Vector.fromList [CB.one, CB.i, CB.neg CB.one], sig4)));

      Expect.eq (fn xs => String.concatWith "," (List.map IntInf.toString xs))
        ("contFracBall(pi, 6)", [z 3, z 7, z 15, z 1, z 292, z 1], fn () => cfPi);
      Expect.eq (fn xs => String.concatWith "," (List.map IntInf.toString xs))
        ("contFracBall(sqrt2, 5)", [z 1, z 2, z 2, z 2, z 2], fn () => cfSqrt2);
      Expect.eq (fn xs => String.concatWith "," (List.map IntInf.toString xs))
        ("contFracBall(e, 7)", [z 2, z 1, z 2, z 1, z 1, z 4, z 1], fn () => cfE);
      Expect.that ("bestAppr(pi, 10) = 22/7", R.compare (apprPi7, q (22, 7)) = EQUAL);
      Expect.that ("bestAppr(pi, 150) = 355/113", R.compare (apprPi113, q (355, 113)) = EQUAL);
      Expect.raises ("bestAppr maxDenom < 1 raises Domain",
        fn MathError.Error {kind = MathError.Domain, ...} => true | _ => false,
        fn () => ignore (BA.bestAppr (RB.one, z 0)))
    end

  (* ---- 5. LSeries Helpers & Specs ---- *)
  fun mkZetaSpec () : LS.spec =
    {
      an = fn _ => fn n => Vector.tabulate (n, fn _ => CB.one),
      dualAn = NONE,
      gammaShifts = [CB.zero],
      weight = 1,
      conductor = RB.one,
      rootNumber = SOME CB.one,
      poles = [
        {pole = CB.one, principalPart = [CB.one]},
        {pole = CB.zero, principalPart = [CB.neg CB.one]}
      ]
    }

  fun mkChi4Spec () : LS.spec =
    {
      an = fn _ => fn n =>
        Vector.tabulate (n, fn i =>
          let val k = (i + 1) mod 4
          in
            if k = 1 then CB.one
            else if k = 3 then CB.neg CB.one
            else CB.zero
          end),
      dualAn = NONE,
      gammaShifts = [CB.one],
      weight = 1,
      conductor = RB.fromInt 4,
      rootNumber = SOME CB.one,
      poles = []
    }

  (* Primitive even character chi_5 mod 5: chi(1)=1, chi(2)=i, chi(3)=-i, chi(4)=-1 *)
  fun mkChi5Spec () : LS.spec =
    {
      an = fn _ => fn n =>
        Vector.tabulate (n, fn i =>
          let val k = (i + 1) mod 5
          in
            if k = 1 then CB.one
            else if k = 2 then CB.i
            else if k = 3 then CB.neg CB.i
            else if k = 4 then CB.neg CB.one
            else CB.zero
          end),
      dualAn = NONE,
      gammaShifts = [CB.zero],
      weight = 1,
      conductor = RB.fromInt 5,
      rootNumber = NONE,
      poles = []
    }

  (* Ramanujan tau(n): q * prod_{m>=1} (1 - q^m)^24 = sum_{n>=1} tau(n) q^n *)
  fun ramanujanTauVec (n : int) : IntInf.int vector =
    let
      val arr = Array.array (n + 1, z 0)
      val () = if n >= 0 then Array.update (arr, 0, z 1) else ()
      fun mulByOneMinusQm (m : int) =
        let
          fun loop (k : int) =
            if k < m then ()
            else
              (Array.update (arr, k, IntInf.- (Array.sub (arr, k), Array.sub (arr, k - m)));
               loop (k - 1))
        in
          loop n
        end
      fun applyPower24 (m : int) =
        let
          fun rep 0 = ()
            | rep r = (mulByOneMinusQm m; rep (r - 1))
        in
          rep 24
        end
      fun mLoop m =
        if m >= n then ()
        else (applyPower24 m; mLoop (m + 1))
      val () = mLoop 1
    in
      Vector.tabulate (n, fn i => Array.sub (arr, i))
    end

  fun mkDeltaSpec () : LS.spec =
    {
      an = fn _ => fn n =>
        let val taus = ramanujanTauVec n
        in Vector.tabulate (n, fn i => CB.fromIntInf (Vector.sub (taus, i))) end,
      dualAn = NONE,
      gammaShifts = [CB.zero, CB.one],
      weight = 12,
      conductor = RB.one,
      rootNumber = SOME CB.one,
      poles = []
    }

  (* Elliptic curve 37a1: y^2 + y = x^3 - x (conductor 37, weight 2, rank 1, rootNumber = -1) *)
  fun isPrimeInt (n : int) : bool =
    if n < 2 then false
    else
      let
        fun loop d =
          if d * d > n then true
          else if n mod d = 0 then false
          else loop (d + 1)
      in
        loop 2
      end

  fun ap37a1 (p : int) : int =
    if p = 37 then ~1
    else
      let
        val rhsCounts = Array.array (p, 0)
        fun countY (y : int) =
          if y >= p then ()
          else
            let val v = (y * y + y) mod p
            in
              Array.update (rhsCounts, v, Array.sub (rhsCounts, v) + 1);
              countY (y + 1)
            end
        val () = countY 0
        fun sumX (x : int, acc : int) =
          if x >= p then acc
          else
            let val v = ((x * x * x - x) mod p + p) mod p
            in sumX (x + 1, acc + Array.sub (rhsCounts, v)) end
        val ptsAffine = sumX (0, 0)
      in
        p - ptsAffine
      end

  fun ell37a1An (n : int) : int vector =
    let
      val arr = Array.array (n + 1, 0)
      val () = if n >= 1 then Array.update (arr, 1, 1) else ()
      fun fillPrimes p =
        if p > n then ()
        else
          (if isPrimeInt p then
             let
               val ap = ap37a1 p
               val () = Array.update (arr, p, ap)
               fun fillPow (pk : int, prev : int, prev2 : int) =
                 let val nextPk = pk * p
                 in
                   if nextPk > n then ()
                   else
                     let
                       val aNext =
                         if p = 37 then ap * prev
                         else ap * prev - p * prev2
                     in
                       Array.update (arr, nextPk, aNext);
                       fillPow (nextPk, aNext, prev)
                     end
                 end
             in
               fillPow (p, ap, 1)
             end
           else ();
           fillPrimes (p + 1))
      val () = fillPrimes 2
      fun fillComp k =
        if k > n then ()
        else
          (if Array.sub (arr, k) = 0 then
             let
               fun findFactor d =
                 if k mod d = 0 then d else findFactor (d + 1)
               val d = findFactor 2
               fun splitPow (m, pk) =
                 if m mod d = 0 then splitPow (m div d, pk * d) else (pk, m)
               val (pk, m) = splitPow (k, 1)
             in
               if m > 1 then
                 Array.update (arr, k, Array.sub (arr, pk) * Array.sub (arr, m))
               else ()
             end
           else ();
           fillComp (k + 1))
      val () = fillComp 2
    in
      Vector.tabulate (n, fn i => Array.sub (arr, i + 1))
    end

  fun mkEll37a1Spec () : LS.spec =
    {
      an = fn _ => fn n =>
        let val vec = ell37a1An n
        in Vector.tabulate (n, fn i => CB.fromInt (Vector.sub (vec, i))) end,
      dualAn = NONE,
      gammaShifts = [CB.zero, CB.one],
      weight = 2,
      conductor = RB.fromInt 37,
      rootNumber = SOME (CB.neg CB.one),
      poles = []
    }

  (* ---- 6. LSeries: Zeta ---- *)
  fun testLSeriesZeta () =
    let
      val PL = 64
      val zSpec = mkZetaSpec ()
      val box = {
        center = RB.fromRational PL (q (1, 2)),
        halfWidth = RB.fromInt 2,
        tMax = RB.fromInt 16,
        derivOrder = 1
      }
      val cInfo = LS.cost PL (zSpec, box)
      val h = LS.init PL (zSpec, box)
      val sOut = LS.specOf h

      val pi = RC.pi (PL + 64)
      val pi2Over6 = RB.divide PL (RB.sqr PL pi, RB.fromInt 6)
      val pi4Over90 = RB.divide PL (RB.powInt PL (pi, z 4), RB.fromInt 90)

      val ev2 = LS.eval PL (h, CB.fromInt 2, 0)
      val ev4 = LS.eval PL (h, CB.fromInt 4, 0)
      val ev0 = LS.eval PL (h, CB.zero, 0)
      val evM1 = LS.eval PL (h, CB.fromInt ~1, 0)
      val evM2 = LS.eval PL (h, CB.fromInt ~2, 0)
      val evDeriv0 = LS.eval PL (h, CB.zero, 1)
      val exactDeriv0 = CB.fromRealBall (RB.mul PL (RB.fromRational PL (q (~1, 2)), RE.ln (PL + 64) (RC.tau (PL + 64))))

      (* Near pole: zeta(1 + 1e-4) - 10000 = eulerGamma + O(1e-4) *)
      val eps = RB.fromRational PL (q (1, 10000))
      val nearPole = LS.eval PL (h, CB.fromRealBall (RB.add PL (RB.one, eps)), 0)
      val nearPoleSub = CB.sub PL (#value nearPole, CB.fromInt 10000)

      (* Completed Lambda(2) = pi^(-1) * Gamma(1) * zeta(2) = pi/6 *)
      val lam2 = LS.lambda PL (h, CB.fromInt 2, 0)
      val lamTest = CB.fromRationalPair PL (q (1, 2), q (3, 1))
      val lamTestConj = CB.fromRationalPair PL (q (1, 2), q (~3, 1))
      val lamS = LS.lambda PL (h, lamTest, 0)
      val lam1mS = LS.lambda PL (h, CB.sub PL (CB.one, lamTest), 0)

      (* Hardy Z(t) on critical line: sign change across first zero and vanishes at first zero *)
      val hardy0 = LS.hardy PL (h, RB.zero)
      val hardy14 = LS.hardy PL (h, RB.fromInt 14)
      val hardy14p5 = LS.hardy PL (h, RB.fromRational PL (q (29, 2)))
      val zetaHalfRef = rbFromStr (PL + 64, "-1.4603545088095868128894991525152980124672293310125814905428860878")

      (* checkFeq, orderZero, zeros *)
      val feqAcc = LS.checkFeq PL (h, NONE)
      val ordRes = LS.orderZero PL (h, NONE)
      val zList = LS.zeros PL (h, (RB.fromInt 13, RB.fromInt 16))
      val firstZeroRef = rbFromStr (PL + 64, "14.13472514173469379045725198356247027078425711569922317446935")
      val hardyAtFirstZero = LS.hardy PL (h, firstZeroRef)

      (* rootRes with missing rootNumber *)
      val zSpecNoRoot = {
        an = #an zSpec,
        dualAn = NONE,
        gammaShifts = [CB.zero],
        weight = 1,
        conductor = RB.one,
        rootNumber = NONE,
        poles = #poles zSpec
      }
      val hNoRoot = LS.init PL (zSpecNoRoot, {
        center = RB.fromRational PL (q (1, 2)),
        halfWidth = RB.one,
        tMax = RB.fromInt 5,
        derivOrder = 0
      })
      val rrRes = LS.rootRes PL hNoRoot

      (* thetaCost / thetaInit / theta: Jacobi theta identity 1 + theta(2) = (1/2)*(1 + theta(1/2)) *)
      val thCost = LS.thetaCost PL (zSpec, RB.fromRational PL (q (1, 2)), 0)
      val thData = LS.thetaInit PL (zSpec, RB.fromRational PL (q (1, 2)), 0)
      val th1 = LS.theta PL (thData, CB.one, 0)
      val th2 = LS.theta PL (thData, CB.fromInt 2, 0)
      val thHalf = LS.theta PL (thData, CB.fromRational PL (q (1, 2)), 0)
      val th1Exact = CB.mul2Exp (CB.add PL (CE.exp PL (CB.neg (CB.fromRealBall pi)),
        CE.exp PL (CB.mul PL (CB.fromInt ~4, CB.fromRealBall pi))), z 1)
    in
      Expect.that ("zeta cost terms > 0", #terms cInfo > 0);
      Expect.that ("zeta cost workBits >= PL", #workBits cInfo >= PL);
      Expect.eq Int.toString ("zeta specOf weight", 1, fn () => #weight sOut);
      Expect.eq Int.toString ("zeta specOf gammaShifts len", 1, fn () => List.length (#gammaShifts sOut));

      expectCBClose ("zeta(2)", 40, #value ev2, CB.fromRealBall pi2Over6);
      expectCBClose ("zeta(4)", 40, #value ev4, CB.fromRealBall pi4Over90);
      expectCBClose ("zeta(0) = -1/2", 40, #value ev0, cbRat (PL, ~1, 2, 0, 1));
      expectCBClose ("zeta(-1) = -1/12", 40, #value evM1, cbRat (PL, ~1, 12, 0, 1));
      Expect.that ("zeta(-2) encloses 0", CB.containsZero (#value evM2));
      expectCBClose ("zeta'(0) = -1/2*ln(2*pi)", 40, #value evDeriv0, exactDeriv0);
      expectCBClose ("zeta(1+1e-4)-1e4 ~ gamma", 15, nearPoleSub,
        CB.addError2Exp (CB.fromRealBall (RC.eulerGamma (PL + 64)), z ~16));

      expectCBClose ("Lambda(2) = pi/6", 40, #value lam2, CB.fromRealBall (RB.divide PL (pi, RB.fromInt 6)));
      expectCBClose ("Lambda(s) = Lambda(1-s)", 40, #value lamS, #value lam1mS);
      Expect.that ("Lambda(1/2-3i) = conj(Lambda(1/2+3i))",
        CB.overlaps (#value (LS.lambda PL (h, lamTestConj, 0)), CB.conj (#value lamS)));

      Expect.that ("hardy(0) finite and negative", RB.isFinite (#value hardy0) andalso RB.provablyLt (#value hardy0, RB.zero));
      Expect.that ("hardy(firstZero) near 0",
        RB.overlaps (#value hardyAtFirstZero, RB.addError2Exp (RB.zero, z ~60)));
      Expect.that ("hardy sign change across first zero",
        RB.provablyLt (RB.mul PL (#value hardy14, #value hardy14p5), RB.zero));

      Expect.that ("zeta checkFeq < -30 (got " ^ Int.toString feqAcc ^ ")", feqAcc < ~30);
      Expect.eq Int.toString ("zeta orderZero", 0, fn () => #order (#value ordRes));
      expectCBClose ("zeta orderZero leading", 40, #leadingCoeff (#value ordRes), CB.fromRealBall zetaHalfRef);

      Expect.that ("zeta zeros count >= 1", List.length (#value zList) >= 1);
      expectRBClose ("zeta zero #1", 35, List.nth (#value zList, 0), firstZeroRef);

      expectCBClose ("zeta rootRes rootNumber = 1", 35, #rootNumber (#value rrRes), CB.one);

      Expect.that ("zeta thetaCost > 0", thCost > 0);
      expectCBClose ("zeta theta(1) ~ 2*exp(-pi)+2*exp(-4pi)", 30, #value th1,
        CB.addError2Exp (th1Exact, z ~32));
      expectCBClose ("theta inversion 1+theta(2) = (1/2)*(1+theta(1/2))", 40,
        CB.add PL (CB.one, #value th2),
        CB.mul2Exp (CB.add PL (CB.one, #value thHalf), z ~1))
    end

  (* ---- 7. LSeries: Dirichlet chi_{-4}, Ramanujan Delta, Elliptic Curve 37a1 ---- *)
  fun testLSeriesModularAndElliptic () =
    let
      val PL = 64
      (* Dirichlet chi_{-4} *)
      val chi4 = mkChi4Spec ()
      val hChi4 = LS.init PL (chi4, {
        center = RB.fromRational PL (q (1, 2)),
        halfWidth = RB.fromInt 2,
        tMax = RB.fromInt 2,
        derivOrder = 0
      })
      val l1Chi4 = LS.eval PL (hChi4, CB.one, 0)
      val l2Chi4 = LS.eval PL (hChi4, CB.fromInt 2, 0)
      val l0Chi4 = LS.eval PL (hChi4, CB.zero, 0)
      val pi4 = CB.fromRealBall (RB.mul2Exp (RC.pi (PL + 64), z ~2))

      (* Ramanujan Delta *)
      val delta = mkDeltaSpec ()
      val hDelta = LS.init PL (delta, {
        center = RB.fromInt 6,
        halfWidth = RB.fromInt 5,
        tMax = RB.fromInt 1,
        derivOrder = 0
      })
      val deltaFeq = LS.checkFeq PL (hDelta, NONE)
      val deltaLam1 = LS.lambda PL (hDelta, CB.one, 0)
      val deltaLam11 = LS.lambda PL (hDelta, CB.fromInt 11, 0)
      val deltaOrd = LS.orderZero PL (hDelta, NONE)
      val delta6Exact =
        let
          val taus = ramanujanTauVec 15
          val twoPi = RC.tau (PL + 64)
          val prec = PL + 64
          (* Gamma(6, x) / 5! = exp(-x) * sum_{j=0}^5 x^j / j! *)
          fun gamma6Norm x =
            let
              fun polySum (j, term, acc) =
                if j >= 5 then acc
                else
                  let val nextT = RB.divide prec (RB.mul prec (term, x), RB.fromInt (j + 1))
                  in polySum (j + 1, nextT, RB.add prec (acc, nextT)) end
            in
              RB.mul prec (RE.exp prec (RB.neg x), polySum (0, RB.one, RB.one))
            end
          fun sumTerms (k, acc) =
            if k > 15 then acc
            else
              let
                val tauK = RB.fromIntInf (Vector.sub (taus, k - 1))
                val k6 = RB.powInt prec (RB.fromInt k, z 6)
                val gNorm = gamma6Norm (RB.mul prec (twoPi, RB.fromInt k))
                val term = RB.divide prec (RB.mul prec (tauK, gNorm), k6)
              in
                sumTerms (k + 1, RB.add prec (acc, term))
              end
        in
          RB.mul2Exp (sumTerms (1, RB.zero), z 1)
        end

      (* Elliptic curve 37a1 (rank 1) *)
      val e37 = mkEll37a1Spec ()
      val hE37 = LS.init PL (e37, {
        center = RB.one,
        halfWidth = RB.fromInt 1,
        tMax = RB.fromInt 1,
        derivOrder = 1
      })
      val e37Feq = LS.checkFeq PL (hE37, NONE)
      val e37Ord = LS.orderZero PL (hE37, NONE)
      val e37L1PrimeRef = rbFromStr (PL + 64, "0.3059997738340523018204836833216764744526377745903")
    in
      Expect.that ("chi4 checkFeq < -30 (got " ^ Int.toString (LS.checkFeq PL (hChi4, NONE)) ^ ")",
        LS.checkFeq PL (hChi4, NONE) < ~30);
      expectCBClose ("L(1, chi_{-4}) = pi/4", 40, #value l1Chi4, pi4);
      expectCBClose ("L(2, chi_{-4}) = Catalan", 40, #value l2Chi4, CB.fromRealBall (RC.catalan (PL + 64)));
      expectCBClose ("L(0, chi_{-4}) = 1/2", 40, #value l0Chi4, cbRat (PL, 1, 2, 0, 1));

      Expect.that ("Delta checkFeq < -30 (got " ^ Int.toString deltaFeq ^ ")", deltaFeq < ~30);
      expectCBClose ("Lambda(Delta, 1) = Lambda(Delta, 11)", 40, #value deltaLam1, #value deltaLam11);
      Expect.eq Int.toString ("Delta orderZero", 0, fn () => #order (#value deltaOrd));
      expectCBClose ("L(Delta, 6)", 40, #leadingCoeff (#value deltaOrd), CB.fromRealBall delta6Exact);

      Expect.that ("37a1 checkFeq < -30 (got " ^ Int.toString e37Feq ^ ")", e37Feq < ~30);
      Expect.eq Int.toString ("37a1 analytic rank", 1, fn () => #order (#value e37Ord));
      expectCBClose ("L'(37a1, 1)", 35, #leadingCoeff (#value e37Ord), CB.fromRealBall e37L1PrimeRef)
    end

  (* ---- 8. LSeries: Combinators (mul, divL, dual, shift) ---- *)
  fun testLSeriesCombinators () =
    let
      val PL = 64
      val zSpec = mkZetaSpec ()
      val chi4 = mkChi4Spec ()
      val chi5 = mkChi5Spec ()

      val box1 = {
        center = RB.fromInt 1,
        halfWidth = RB.fromInt 2,
        tMax = RB.fromInt 1,
        derivOrder = 0
      }

      (* mul: zeta_{Q(i)}(s) = zeta(s) * L(s, chi_{-4}) *)
      val dedekindQi = LS.mul (zSpec, chi4)
      val hQi = LS.init PL (dedekindQi, box1)
      val qiAt2 = LS.eval PL (hQi, CB.fromInt 2, 0)
      val pi = RC.pi (PL + 64)
      val exactQiAt2 = CB.fromRealBall (RB.mul PL (RB.divide PL (RB.sqr PL pi, RB.fromInt 6), RC.catalan (PL + 64)))

      (* divL: (zeta * chi4) / zeta = chi4 *)
      val quotChi4 = LS.divL (dedekindQi, zSpec)
      val hQuot = LS.init PL (quotChi4, box1)
      val quotAt1 = LS.eval PL (hQuot, CB.one, 0)
      val quotAt2 = LS.eval PL (hQuot, CB.fromInt 2, 0)

      (* dual: chi5 vs dual(chi5) *)
      val hChi5 = LS.init PL (chi5, {
        center = RB.fromRational PL (q (1, 2)),
        halfWidth = RB.fromInt 2,
        tMax = RB.fromInt 1,
        derivOrder = 0
      })
      val rrChi5 = LS.rootRes PL hChi5
      val chi5Dual = LS.dual chi5
      val hChi5Dual = LS.init PL (chi5Dual, {
        center = RB.fromRational PL (q (1, 2)),
        halfWidth = RB.fromInt 2,
        tMax = RB.fromInt 1,
        derivOrder = 0
      })
      val vChi5 = LS.eval PL (hChi5, CB.fromInt 2, 0)
      val vChi5Dual = LS.eval PL (hChi5Dual, CB.fromInt 2, 0)

      (* shift: zeta(s - 1) evaluated at s = 3 equals zeta(2) *)
      val zetaShift1 = LS.shift (zSpec, R.one)
      val hShift1 = LS.init PL (zetaShift1, {
        center = RB.fromRational PL (q (3, 2)),
        halfWidth = RB.fromInt 2,
        tMax = RB.fromInt 1,
        derivOrder = 0
      })
      val vShiftAt3 = LS.eval PL (hShift1, CB.fromInt 3, 0)
      val exactZ2 = CB.fromRealBall (RB.divide PL (RB.sqr PL pi, RB.fromInt 6))
    in
      Expect.that ("mul checkFeq < -30", LS.checkFeq PL (hQi, NONE) < ~30);
      expectCBClose ("zeta_{Q(i)}(2) = zeta(2)*G", 40, #value qiAt2, exactQiAt2);

      Expect.that ("divL checkFeq < -30", LS.checkFeq PL (hQuot, NONE) < ~30);
      expectCBClose ("divL(zeta*chi4, zeta)(1) = pi/4", 40, #value quotAt1,
        CB.fromRealBall (RB.mul2Exp (pi, z ~2)));
      expectCBClose ("divL(zeta*chi4, zeta)(2) = G", 40, #value quotAt2,
        CB.fromRealBall (RC.catalan (PL + 64)));

      Expect.that ("chi5 rootRes |eps| = 1",
        RB.overlaps (CB.abs PL (#rootNumber (#value rrChi5)), RB.one));
      expectCBClose ("dual(chi5)(2) = conj(chi5(2))", 40, #value vChi5Dual, CB.conj (#value vChi5));

      Expect.that ("shift checkFeq < -30", LS.checkFeq PL (hShift1, NONE) < ~30);
      expectCBClose ("shift(zeta, 1)(3) = zeta(2)", 40, #value vShiftAt3, exactZ2)
    end

  (* ---- 9. Gate 2 Regression Tests ---- *)
  fun testGate2Regressions () =
    let
      (* 1. BallAnalysis.derivNum wide-ball Cauchy contour path *)
      val wideBall = CB.addError (CB.one, M.fromReal 1e~3)
      val dWide = BA.derivNum 128 (fn p => fn w => CB.sqr p w, wideBall, 1)

      (* 2. BallAnalysis.derivNum high-precision Fornberg path *)
      val dHigh = BA.derivNum 320 (fn p => fn w => CB.powInt p (w, z 4), CB.one, 2)

      (* 3. BallAnalysis.laurentSeries high valuation (> 8) *)
      fun fHighVal p w = CB.add p (CB.powInt p (w, z 10), CB.powInt p (w, z 12))
      val resHighVal = BA.laurentSeries 128 (fHighVal, CB.zero, 3)
      val hv = #value resHighVal

      (* 4. Lacunary rational sum & product *)
      val sumCube1 = BA.sumNumRat 128
        (Vector.fromList [R.one], Vector.fromList [R.one, R.zero, R.zero, R.one], z 1)
      val sumCube1Num = BA.sumNum 128
        (fn p => fn x => CB.inv p (CB.add p (CB.powInt p (x, z 3), CB.one)), z 1, NONE)
      val sumCube1DirectPlusTail =
        let
          fun loop (k, acc) =
            if k > 200 then acc
            else loop (k + 1, RB.add 128 (acc, RB.inv 128 (RB.fromInt (k * k * k + 1))))
          val partial = loop (1, RB.zero)
          (* Tail sum_{k=201}^oo 1/(k^3+1) lies in [1/(2*201^2) - 1/(5*200^5), 1/(2*200^2)] *)
          val loTail = RB.sub 128 (RB.fromRational 128 (q (1, 2 * 201 * 201)),
            RB.inv 128 (RB.mul 128 (RB.fromInt 5, RB.powInt 128 (RB.fromInt 200, z 5))))
          val hiTail = RB.fromRational 128 (q (1, 2 * 200 * 200))
          val midTail = RB.mul2Exp (RB.add 128 (loTail, hiTail), z ~1)
          val tailBall = RB.addError2Exp (midTail, z ~22)
        in
          CB.fromRealBall (RB.add 128 (partial, tailBall))
        end

      val prodCubeTel = BA.prodNumRat 128
        (Vector.fromList [R.fromInt ~1, R.zero, R.zero, R.one],
         Vector.fromList [R.one, R.zero, R.zero, R.one], z 2)

      (* 5. LSeries.mul (zeta, zeta) at s = 2 encloses (pi^2/6)^2 *)
      val zSpec = mkZetaSpec ()
      val zetaSq = LS.mul (zSpec, zSpec)
      val hZetaSq = LS.init 64 (zetaSq, {
        center = RB.fromInt 1,
        halfWidth = RB.fromInt 2,
        tMax = RB.fromInt 1,
        derivOrder = 0
      })
      val vZetaSq2 = LS.eval 64 (hZetaSq, CB.fromInt 2, 0)
      val pi128 = RC.pi 128
      val zeta2SqExact = CB.fromRealBall (RB.sqr 128 (RB.divide 128 (RB.sqr 128 pi128, RB.fromInt 6)))

      (* 6. LSeries.theta complex-argument extension after real tMin = 1 init *)
      val th1 = LS.thetaInit 64 (zSpec, RB.one, 0)
      val thHalf = LS.thetaInit 64 (zSpec, RB.fromRational 64 (q (1, 2)), 0)
      val tComplex = CB.fromRationalPair 64 (q (1, 1), q (7, 10))
      val vTh1 = LS.theta 64 (th1, tComplex, 0)
      val vThHalf = LS.theta 64 (thHalf, tComplex, 0)

      (* 7. LSeries.zeros scanRange termination on inexact (rad > 0) endpoints *)
      val hZeta48 = LS.init 48 (zSpec, {
        center = RB.fromRational 48 (q (1, 2)),
        halfWidth = RB.fromInt 2,
        tMax = RB.fromInt 16,
        derivOrder = 0
      })
      val t143 = RB.fromRational 48 (q (143, 10))
      val t32 = RB.fromRational 48 (q (32, 10))
      val t145 = RB.add 48 (t143, RB.fromRational 48 (q (2, 10)))
      val tNeg143 = RB.fromRational 48 (q (~143, 10))
      val firstZeroRef = rbFromStr (96, "14.13472514173469379045725198356247027078425711569922317446935")
      val zPos1 = #value (LS.zeros 48 (hZeta48, (RB.fromInt 14, t143)))
      val zZero32 = #value (LS.zeros 48 (hZeta48, (RB.zero, t32)))
      val zEq = #value (LS.zeros 48 (hZeta48, (t143, t143)))
      val zTail = #value (LS.zeros 48 (hZeta48, (t143, t145)))
      val zNeg1 = #value (LS.zeros 48 (hZeta48, (tNeg143, RB.fromInt ~14)))
    in
      expectRigorHeuristic ("derivNum-wide-rigor", #rigor dWide);
      Expect.that ("derivNum-wide encloses 2.0", CB.contains (#value dWide, CB.fromInt 2));

      expectCBContains ("derivNum-fornberg-320 encloses 12.0", 280, #value dHigh, CB.fromInt 12);

      Expect.eq Int.toString ("laurentSeries-highVal valuation", 10, fn () => #valuation hv);
      Expect.that ("laurentSeries-highVal len >= 3", Vector.length (#coeffs hv) >= 3);
      expectCBContains ("laurentSeries-highVal c0=1", 80, Vector.sub (#coeffs hv, 0), CB.one);
      Expect.that ("laurentSeries-highVal c1=0",
        CB.isFinite (Vector.sub (#coeffs hv, 1)) andalso
        CB.containsZero (Vector.sub (#coeffs hv, 1)) andalso
        M.compare (RB.rad (CB.re (Vector.sub (#coeffs hv, 1))), M.from2Exp (z ~80)) <> GREATER);
      expectCBContains ("laurentSeries-highVal c2=1", 80, Vector.sub (#coeffs hv, 2), CB.one);

      expectCBClose ("sumNumRat-1/(n^3+1) vs sumNum", 90, sumCube1, #value sumCube1Num);
      Expect.that ("sumNumRat-1/(n^3+1) overlaps partial+tail",
        CB.overlaps (sumCube1, sumCube1DirectPlusTail));
      expectCBContains ("prodNumRat-(n^3-1)/(n^3+1)=2/3", 100, prodCubeTel, cbRat (128, 2, 3, 0, 1));

      Expect.that ("mul(zeta,zeta) checkFeq < -30", LS.checkFeq 64 (hZetaSq, NONE) < ~30);
      expectCBContains ("mul(zeta,zeta)(2) encloses (pi^2/6)^2", 40, #value vZetaSq2, zeta2SqExact);

      expectCBClose ("theta complex-arg tMin=1 vs 1/2", 40, #value vTh1, #value vThHalf);

      Expect.that ("zeros inexact t143 rad > 0", not (M.isZero (RB.rad t143)));
      Expect.that ("zeros inexact t32 rad > 0", not (M.isZero (RB.rad t32)));
      Expect.that ("zeros inexact t145 rad > 0", not (M.isZero (RB.rad t145)));
      Expect.that ("zeros inexact tNeg143 rad > 0", not (M.isZero (RB.rad tNeg143)));
      Expect.eq Int.toString ("zeros [14, 143/10] count", 1, fn () => List.length zPos1);
      expectRBClose ("zeros [14, 143/10] #1", 25, List.nth (zPos1, 0), firstZeroRef);
      Expect.eq Int.toString ("zeros [0, 32/10] empty", 0, fn () => List.length zZero32);
      Expect.eq Int.toString ("zeros [143/10, 143/10] empty", 0, fn () => List.length zEq);
      Expect.eq Int.toString ("zeros [143/10, 143/10+2/10] empty", 0, fn () => List.length zTail);
      Expect.eq Int.toString ("zeros [-143/10, ~14] count", 1, fn () => List.length zNeg1);
      expectRBClose ("zeros [-143/10, ~14] #1", 25, List.nth (zNeg1, 0), RB.neg firstZeroRef)
    end

  (* ---- 10. Audit Regressions: BallAnalysis ---- *)
  fun testAuditRegressionsAnalysis () =
    let
      fun isDomain (MathError.Error {kind = MathError.Domain, ...}) = true
        | isDomain _ = false
      fun isBudget (MathError.Error {kind = MathError.Budget, ...}) = true
        | isBudget _ = false

      (* 1. solveReal / brentRealRoot on skewed large-scale functions (negative p, scaled tol) *)
      val target12 = RB.fromIntInf (IntInf.pow (z 10, 12))
      val target15 = RB.fromIntInf (IntInf.pow (z 10, 15))
      fun fSq12 p x = RB.sub p (RB.sqr p x, target12)
      fun fCube15 p x = RB.sub p (RB.powInt p (x, z 3), target15)
      val rSq12 = BA.solveReal P (fSq12, RB.fromInt 100000, RB.fromInt 10000000)
      val rCube15 = BA.solveReal P (fCube15, RB.fromInt 10000, RB.fromInt 1000000)

      (* 2. sumNum and sumNumAp with pole at start - 1 (nUse = start + nCut) *)
      val pi = RC.pi (P + 64)
      val pi2Over6 = CB.fromRealBall (RB.divide P (RB.sqr P pi, RB.fromInt 6))
      fun fPole99 p x = CB.inv p (CB.sqr p (CB.sub p (x, CB.fromInt 99)))
      val resSumPole = BA.sumNum P (fPole99, z 100, NONE)
      val resApPole = BA.sumNumAp P (fPole99, z 100, NONE)

      (* 3. sumNum and sumNumAp with ExpDecay and negative start: sum_{n=-5}^oo exp(-n) = e^6/(e-1) *)
      fun fExpNeg p x = CE.exp p (CB.neg x)
      val eVal = RC.e (P + 64)
      val exactExpSum = CB.fromRealBall (RB.divide P (RB.powInt (P + 64) (eVal, z 6), RB.sub (P + 64) (eVal, RB.one)))
      val tabExp = BA.sumNumInit P (SOME RB.one)
      val tabApExp = BA.sumNumApInit P (SOME RB.one)
      val resSumExp = BA.sumNum P (fExpNeg, z ~5, SOME tabExp)
      val resApExp = BA.sumNumAp P (fExpNeg, z ~5, SOME tabApExp)

      (* 4. sumNumRat / prodNumRat degree-4 denominator (fixed Cauchy envelope 2^(2*dq-dp)) *)
      val polyNm1Pow4 = Vector.fromList [R.one, R.fromInt ~4, R.fromInt 6, R.fromInt ~4, R.one]
      val sumRat4 = BA.sumNumRat P (Vector.fromList [R.one], polyNm1Pow4, z 2)
      val exactZeta4 = CB.fromRealBall (RB.divide P (RB.powInt (P + 64) (pi, z 4), RB.fromInt 90))
      val prodRat4Num = Vector.fromList [R.zero, R.fromInt ~4, R.fromInt 6, R.fromInt ~4, R.one]
      val prodRat4 = BA.prodNumRat P (prodRat4Num, polyNm1Pow4, z 3)
      val exactProd4 = CB.fromRealBall (RB.divide P (RE.sinh (P + 64) pi, RB.mul2Exp (pi, z 2)))

      (* Huge polynomial root raises Budget cleanly instead of Overflow *)
      val bigR = IntInf.pow (z 10, 10)
      val bigQ = Vector.fromList [R.fromIntInf (IntInf.* (bigR, bigR)), R.fromIntInf (IntInf.* (z ~2, bigR)), R.one]

      (* 5. derivNum at huge |z| = 2^80 (order = 1) and wide-ball order = 2 *)
      val bigZ = CB.fromRealBall (RB.fromBigFloat (BF.from2Exp (z 80)))
      val dHugeZ = BA.derivNum 64 (fn p => fn w => CB.sqr p w, bigZ, 1)
      val wantDHugeZ = CB.fromRealBall (RB.fromBigFloat (BF.from2Exp (z 81)))
      val wideBall = CB.addError (CB.one, M.fromReal 1e~3)
      val dWide2 = BA.derivNum 128 (fn p => fn w => CB.powInt p (w, z 3), wideBall, 2)
      val wideBallSmall = CB.addError (CB.one, M.fromReal 1e~4)
      val dWide2Small = BA.derivNum 128 (fn p => fn w => CB.powInt p (w, z 3), wideBallSmall, 2)

      (* 6. contFracBall on exact integer/dyadic & inexact rational, bestAppr on deep dyadic *)
      val cfOne = BA.contFracBall (RB.one, 5)
      val cfDyadic = BA.contFracBall (RB.fromBigFloat (BF.fromManExp (z 43, z ~4)), 10)
      val cfRat = BA.contFracBall (RB.fromRational 64 (q (355, 113)), 10)
      val deepDyadic = RB.fromBigFloat (BF.from2Exp (z ~1000))
      val apprDeep = BA.bestAppr (deepDyadic, z 10)
    in
      expectRBContains ("audit-solveReal-sq12", 100, #value rSq12, RB.fromInt 1000000);
      expectRBContains ("audit-solveReal-cube15", 100, #value rCube15, RB.fromInt 100000);
      Expect.raises ("audit-solveReal-inf-raises-Domain", isDomain,
        fn () => ignore (BA.solveReal 64 (fn _ => fn x => x, RB.zero, RB.posInf)));

      expectCBClose ("audit-sumNum-pole-at-start-1", 90, #value resSumPole, pi2Over6);
      expectCBClose ("audit-sumNumAp-pole-at-start-1", 90, #value resApPole, pi2Over6);
      expectCBClose ("audit-sumNum-expdecay-neg-start", 90, #value resSumExp, exactExpSum);
      expectCBClose ("audit-sumNumAp-expdecay-neg-start", 90, #value resApExp, exactExpSum);

      expectCBClose ("audit-sumNumRat-deg4", 105, sumRat4, exactZeta4);
      expectCBClose ("audit-prodNumRat-deg4", 105, prodRat4, exactProd4);
      Expect.raises ("audit-sumNumRat-huge-root-Budget", isBudget,
        fn () => ignore (BA.sumNumRat 64 (Vector.fromList [R.one], bigQ, z 1)));

      expectCBClose ("audit-derivNum-hugeZ", 50, #value dHugeZ, wantDHugeZ);
      Expect.that ("audit-derivNum-wide-order2-contains-6",
        CB.isFinite (#value dWide2) andalso CB.contains (#value dWide2, CB.fromInt 6) andalso
        M.compare (RB.rad (CB.re (#value dWide2)), M.fromReal 0.25) = LESS);
      Expect.that ("audit-derivNum-wide-order2-scales-linearly",
        CB.isFinite (#value dWide2Small) andalso CB.contains (#value dWide2Small, CB.fromInt 6) andalso
        M.compare (RB.rad (CB.re (#value dWide2Small)), M.fromReal 0.025) = LESS);
      Expect.raises ("audit-derivNum-order200-Budget", isBudget,
        fn () => ignore (BA.derivNum 64 (fn _ => fn w => w, CB.one, 200)));

      Expect.eq (fn xs => String.concatWith "," (List.map IntInf.toString xs))
        ("audit-contFracBall-exact-one", [z 1], fn () => cfOne);
      Expect.eq (fn xs => String.concatWith "," (List.map IntInf.toString xs))
        ("audit-contFracBall-exact-43/16", [z 2, z 1, z 2, z 5], fn () => cfDyadic);
      Expect.eq (fn xs => String.concatWith "," (List.map IntInf.toString xs))
        ("audit-contFracBall-inexact-355/113", [z 3, z 7], fn () => cfRat);
      Expect.that ("audit-bestAppr-deep-dyadic=0", R.compare (apprDeep, R.zero) = EQUAL)
    end

  (* ---- 11. Audit Regressions: LSeries ---- *)
  fun testAuditRegressionsLSeries () =
    let
      fun isDomain (MathError.Error {kind = MathError.Domain, ...}) = true
        | isDomain _ = false
      fun isBudget (MathError.Error {kind = MathError.Budget, ...}) = true
        | isBudget _ = false

      val PL = 64
      val zSpec = mkZetaSpec ()
      val thZeta = LS.thetaInit PL (zSpec, RB.fromRational PL (q (1, 2)), 0)

      (* 1. cost with derivOrder = 25 does not overflow IntInf.toInt(25!) *)
      val boxDer25 = {
        center = RB.fromRational PL (q (1, 2)),
        halfWidth = RB.one,
        tMax = RB.one,
        derivOrder = 25
      }
      val costDer25 = LS.cost PL (zSpec, boxDer25)
      val boxDer100 = {
        center = RB.fromRational PL (q (1, 2)),
        halfWidth = RB.one,
        tMax = RB.one,
        derivOrder = 100
      }

      (* 2. checkFeq on broken spec (wrong rootNumber & indeterminate an) never returns < 0 *)
      val badRootSpec : LS.spec = {
        an = #an zSpec,
        dualAn = NONE,
        gammaShifts = [CB.zero],
        weight = 1,
        conductor = RB.one,
        rootNumber = SOME (CB.neg CB.one),
        poles = #poles zSpec
      }
      val smallBox = {
        center = RB.fromRational PL (q (1, 2)),
        halfWidth = RB.one,
        tMax = RB.one,
        derivOrder = 0
      }
      val hBadRoot = LS.init PL (badRootSpec, smallBox)
      val accBadRoot = LS.checkFeq PL (hBadRoot, NONE)
      val badIndSpec : LS.spec = {
        an = fn _ => fn n => Vector.tabulate (n, fn _ => CB.indeterminate),
        dualAn = NONE,
        gammaShifts = [CB.zero],
        weight = 1,
        conductor = RB.one,
        rootNumber = SOME CB.one,
        poles = []
      }
      val hBadInd = LS.init PL (badIndSpec, smallBox)
      val accBadInd = LS.checkFeq PL (hBadInd, NONE)

      (* 3. hardy with inexact rootNumber straddling -1 (branch-cut avoidance) *)
      val e37 = mkEll37a1Spec ()
      val e37Box = {
        center = RB.one,
        halfWidth = RB.one,
        tMax = RB.fromInt 2,
        derivOrder = 0
      }
      val e37Inexact : LS.spec = {
        an = #an e37,
        dualAn = #dualAn e37,
        gammaShifts = #gammaShifts e37,
        weight = #weight e37,
        conductor = #conductor e37,
        rootNumber = SOME (CB.addError2Exp (CB.neg CB.one, z ~40)),
        poles = #poles e37
      }
      val hE37Exact = LS.init PL (e37, e37Box)
      val hE37Inexact = LS.init PL (e37Inexact, e37Box)
      val zE37Exact = LS.hardy PL (hE37Exact, RB.one)
      val zE37Inexact = LS.hardy PL (hE37Inexact, RB.one)

      (* 4. hardy with negative weight (shift(zeta, -1) has weight = -1, k/2 = -1/2) *)
      val zetaNegShift = LS.shift (zSpec, R.fromInt ~1)
      val hNegShift = LS.init PL (zetaNegShift, {
        center = RB.fromRational PL (q (~1, 2)),
        halfWidth = RB.fromInt 2,
        tMax = RB.fromInt 16,
        derivOrder = 0
      })
      val hardyNeg14 = LS.hardy PL (hNegShift, RB.fromInt 14)
      val hardyNeg14p5 = LS.hardy PL (hNegShift, RB.fromRational PL (q (29, 2)))

      (* 5. dual conjugates complex gammaShifts when dualAn = NONE *)
      val complexGammaSpec : LS.spec = {
        an = #an zSpec,
        dualAn = NONE,
        gammaShifts = [CB.rect (RB.zero, RB.one)],
        weight = 1,
        conductor = RB.one,
        rootNumber = SOME CB.one,
        poles = []
      }
      val dualComplex = LS.dual complexGammaSpec

      (* 6. dirDivide O(n log n) verification on 200 terms of (zeta * chi4) / zeta *)
      val chi4 = mkChi4Spec ()
      val zNoPole : LS.spec = {
        an = #an zSpec,
        dualAn = NONE,
        gammaShifts = #gammaShifts zSpec,
        weight = #weight zSpec,
        conductor = #conductor zSpec,
        rootNumber = #rootNumber zSpec,
        poles = []
      }
      val quotChi4 = LS.divL (LS.mul (zNoPole, chi4), zNoPole)
      val got200 = (#an quotChi4) 64 200
      val want200 = (#an chi4) 64 200
      val all200Match =
        List.all (fn i => CB.overlaps (Vector.sub (got200, i), Vector.sub (want200, i)))
          (List.tabulate (200, fn i => i))
    in
      Expect.raises ("audit-theta-d1-negOne-cone-Domain", isDomain,
        fn () => ignore (LS.theta PL (thZeta, CB.neg CB.one, 0)));
      Expect.that ("audit-cost-deriv25-valid", #terms costDer25 > 0 andalso #workBits costDer25 >= PL);
      Expect.raises ("audit-cost-deriv100-Budget", isBudget,
        fn () => ignore (LS.cost PL (zSpec, boxDer100)));

      Expect.that ("audit-checkFeq-wrong-root-positive", accBadRoot >= 0);
      Expect.that ("audit-checkFeq-indeterminate-positive", accBadInd > 0);
      Expect.raises ("audit-checkFeq-neg-tOpt-Domain", isDomain,
        fn () => ignore (LS.checkFeq PL (hBadRoot, SOME (RB.fromInt ~2))));

      Expect.that ("audit-hardy-inexact-neg1-finite", RB.isFinite (#value zE37Inexact));
      Expect.that ("audit-hardy-inexact-neg1-overlaps",
        RB.overlaps (#value zE37Inexact, #value zE37Exact));

      Expect.that ("audit-hardy-neg-weight-finite",
        RB.isFinite (#value hardyNeg14) andalso RB.isFinite (#value hardyNeg14p5));
      Expect.that ("audit-hardy-neg-weight-sign-change",
        RB.provablyLt (RB.mul PL (#value hardyNeg14, #value hardyNeg14p5), RB.zero));

      Expect.that ("audit-dual-conjugates-gammaShifts",
        CB.overlaps (List.hd (#gammaShifts dualComplex), CB.rect (RB.zero, RB.negOne)));

      Expect.that ("audit-divL-dirDivide-200-terms", all200Match)
    end

  val tests =
    Test.describe "realinf/analysis_lseries"
      [Test.it "ball-analysis-quadrature" testQuadrature,
       Test.it "ball-analysis-sums-and-products" testSumsAndProducts,
       Test.it "ball-analysis-limits-derivs-roots-cf-laurent" testLimitsDerivsRootsCfLaurent,
       Test.it "ball-analysis-errors" testBallAnalysisErrors,
       Test.it "ball-analysis-fft-and-contfrac" testFftAndContFrac,
       Test.it "l-series-zeta" testLSeriesZeta,
       Test.it "l-series-modular-and-elliptic" testLSeriesModularAndElliptic,
       Test.it "l-series-combinators" testLSeriesCombinators,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "audit-regressions-analysis" testAuditRegressionsAnalysis,
       Test.it "audit-regressions-lseries" testAuditRegressionsLSeries]
end

structure AnalysisLSeriesTestMain = Main (struct
  val name = "realinf/analysis_lseries"
  val tests = AnalysisLSeriesTest.tests
end)
val () = AnalysisLSeriesTestMain.main ()
