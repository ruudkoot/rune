(* libraries: test/unit rational random math/algebra math/data math/nt math/poly math/padic math/linalg math/realinf math/nf math/curve *)
(* M24 black-box acceptance tests for lib/math/curve Part 2: Ell (Analytic, BSD, Heegner, 2-descent, p-adic) & EllDb. *)

structure EllArithDbTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure CE = ComplexElem
  structure RC = RealConst
  structure PS = PowerSeries

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  val ratCtx : R.t RingCtx.field_ctx = RingCtx.ratFieldCtx
  val ratRing : R.t RingCtx.ring_ctx = #ring ratCtx

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun modelQInts (a1 : int, a2 : int, a3 : int, a4 : int, a6 : int) : R.t Ell.weierstrass =
    {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3, a4 = R.fromInt a4, a6 = R.fromInt a6}

  fun modelCInts (a1 : int, a2 : int, a3 : int, a4 : int, a6 : int) : CB.t Ell.weierstrass =
    {a1 = CB.fromInt a1, a2 = CB.fromInt a2, a3 = CB.fromInt a3, a4 = CB.fromInt a4, a6 = CB.fromInt a6}

  fun ptQ (x : int, y : int) : R.t Ell.point =
    Ell.Affine (R.fromInt x, R.fromInt y)

  fun ptQRat (x : R.t, y : R.t) : R.t Ell.point =
    Ell.Affine (x, y)

  fun weierEqRat (w1 : R.t Ell.weierstrass, w2 : R.t Ell.weierstrass) : bool =
    #a1 w1 = #a1 w2 andalso #a2 w1 = #a2 w2 andalso
    #a3 w1 = #a3 w2 andalso #a4 w1 = #a4 w2 andalso
    #a6 w1 = #a6 w2

  fun ptEqRat (p1 : R.t Ell.point, p2 : R.t Ell.point) : bool =
    case (p1, p2) of
      (Ell.Inf, Ell.Inf) => true
    | (Ell.Affine (x1, y1), Ell.Affine (x2, y2)) => x1 = x2 andalso y1 = y2
    | _ => false

  fun mathErrorKindStr (k : MathError.kind) : string =
    case k of
      MathError.Domain => "Domain"
    | MathError.DivByZero => "DivByZero"
    | MathError.Singular => "Singular"
    | MathError.NotPrime => "NotPrime"
    | MathError.NotIrreducible => "NotIrreducible"
    | MathError.DimensionMismatch => "DimensionMismatch"
    | MathError.RingMismatch => "RingMismatch"
    | MathError.Precision => "Precision"
    | MathError.Budget => "Budget"
    | MathError.DataMissing => "DataMissing"
    | MathError.Unsupported => "Unsupported"

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": expected " ^ mathErrorKindStr expected ^
        ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun expectAnyMathError (label : string, kinds : MathError.kind list, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if List.exists (fn k => k = kind) kinds then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun parseRealBall (prec : int, s : string) : RB.t =
    case RB.fromString prec s of
      SOME b => b
    | NONE => raise Fail ("Bad RealBall literal: " ^ s)

  fun parseComplexBall (prec : int, s : string) : CB.t =
    case CB.fromString prec s of
      SOME b => b
    | NONE => raise Fail ("Bad ComplexBall literal: " ^ s)

  fun realBallClose (prec : int, tolExp : int, actual : RB.t, expected : RB.t) : bool =
    let
      val diff = RB.abs (RB.sub prec (actual, expected))
      val tol = RB.mul2Exp (RB.one, z tolExp)
    in
      RB.isFinite actual andalso RB.provablyLe (diff, tol)
    end

  fun expectRealClose (label : string, prec : int, tolExp : int, actual : RB.t, expected : RB.t) : unit =
    if realBallClose (prec, tolExp, actual, expected) then Expect.that (label, true)
    else Expect.that (label ^ ": actual=" ^ RB.toString {digits = 20, mode = RB.FmtBall} actual ^
      ", expected=" ^ RB.toString {digits = 20, mode = RB.FmtBall} expected, false)

  fun complexBallClose (prec : int, tolExp : int, actual : CB.t, expected : CB.t) : bool =
    let
      val diff = CB.abs prec (CB.sub prec (actual, expected))
      val tol = RB.mul2Exp (RB.one, z tolExp)
    in
      CB.isFinite actual andalso RB.provablyLe (diff, tol)
    end

  fun expectComplexClose (label : string, prec : int, tolExp : int, actual : CB.t, expected : CB.t) : unit =
    if complexBallClose (prec, tolExp, actual, expected) then Expect.that (label, true)
    else Expect.that (label ^ ": actual=" ^ CB.toString {digits = 20, mode = RB.FmtBall} actual ^
      ", expected=" ^ CB.toString {digits = 20, mode = RB.FmtBall} expected, false)

  fun expectComplexZero (label : string, prec : int, tolExp : int, actual : CB.t) : unit =
    expectComplexClose (label, prec, tolExp, actual, CB.zero)

  fun expectRealZero (label : string, prec : int, tolExp : int, actual : RB.t) : unit =
    expectRealClose (label, prec, tolExp, actual, RB.zero)

  fun isOnCurveC (prec : int, w : CB.t Ell.weierstrass, pt : CB.t Ell.point, tolExp : int) : bool =
    case pt of
      Ell.Inf => true
    | Ell.Affine (x, y) =>
        let
          val x2 = CB.sqr prec x
          val x3 = CB.mul prec (x2, x)
          val lhs = CB.add prec (CB.sqr prec y,
            CB.mul prec (CB.add prec (CB.mul prec (#a1 w, x), #a3 w), y))
          val rhs = CB.add prec (x3,
            CB.add prec (CB.mul prec (#a2 w, x2),
              CB.add prec (CB.mul prec (#a4 w, x), #a6 w)))
          val diff = CB.abs prec (CB.sub prec (lhs, rhs))
        in
          RB.provablyLe (diff, RB.mul2Exp (RB.one, z tolExp))
        end

  fun pointCloseC (prec : int, tolExp : int, p1 : CB.t Ell.point, p2 : CB.t Ell.point) : bool =
    case (p1, p2) of
      (Ell.Inf, Ell.Inf) => true
    | (Ell.Affine (x1, y1), Ell.Affine (x2, y2)) =>
        complexBallClose (prec, tolExp, x1, x2) andalso complexBallClose (prec, tolExp, y1, y2)
    | _ => false

  fun naiveHeightQ (p : R.t Ell.point) : R.t =
    case p of
      Ell.Inf => R.zero
    | Ell.Affine (x, _) =>
        let
          val num = IntInf.abs (R.num x)
          val den = IntInf.abs (R.den x)
          val m = if num >= den then num else den
        in
          R.fromIntInf m
        end

  fun padicZeroEq (f : Padic.field, x : Padic.t, minVal : int) : bool =
    if Padic.isZero x then Padic.valuation x >= minVal
    else Padic.valuation x >= minVal

  fun padicMatchesRatMod (f : Padic.field, x : Padic.t, expected : R.t, modExp : int) : bool =
    let
      val diff = Padic.sub (f, x, Padic.fromRat (f, expected, modExp + 4))
    in
      padicZeroEq (f, diff, modExp)
    end

  val fallbackHook : Ell.ell_hook option = NONE
  val usrShareCfg : MathData.config = {dataDir = SOME "/usr/share/pari", budget = MathBudget.default}

  (* ======================================================================== *)
  (* 1. Complex analytic & formal group                                       *)
  (* ======================================================================== *)

  fun testComplexAnalyticAndFormal () =
    let
      val prec = 128
      (* 37a1: [0, 0, 1, -1, 0], g2 = 4, g3 = -1 *)
      val w37Q = modelQInts (0, 0, 1, ~1, 0)
      val e37Q = Ell.initQ {model = w37Q, prec = prec}
      val w37C = modelCInts (0, 0, 1, ~1, 0)
      val e37C = Ell.initC prec w37C

      (* 11a1: [0, -1, 1, -10, -20] *)
      val w11Q = modelQInts (0, ~1, 1, ~10, ~20)
      val e11Q = Ell.initQ {model = w11Q, prec = prec}
      val e11C = Ell.initC prec (modelCInts (0, ~1, 1, ~10, ~20))

      (* CM curves j=1728 and j=0 *)
      val eCm1728C = Ell.initC prec (modelCInts (0, 0, 0, ~1, 0))
      val eCm0C = Ell.initC prec (modelCInts (0, 0, 0, 0, ~1))

      (* Non-real complex curve y^2 = x^3 + i*x + 1 *)
      val wNonRealC : CB.t Ell.weierstrass = {
        a1 = CB.zero, a2 = CB.zero, a3 = CB.zero, a4 = CB.i, a6 = CB.one
      }
      val eNonRealC = Ell.initC prec wNonRealC

      (* Legendre relation helper *)
      fun checkLegendre (label : string, eC : Ell.curve_c) : unit =
        let
          val {omega1, omega2, area} = Ell.periods prec eC
          val (eta1, eta2) = Ell.eta prec eC
          val lhs = CB.sub prec (CB.mul prec (omega1, eta2), CB.mul prec (omega2, eta1))
          val twoPiI = CB.mulI (CB.fromRealBall (RC.tau prec))
          val tauRatio = CB.divide prec (omega1, omega2)
        in
          Expect.that (label ^ ": Im(w1/w2) > 0", RB.isPositive (CB.im tauRatio));
          Expect.that (label ^ ": area > 0", RB.isPositive area);
          expectComplexClose (label ^ ": Legendre w1*e2 - w2*e1 = 2*pi*i", prec, ~90, lhs, twoPiI)
        end

      (* 37a1 periods, eta, eisNum against PARI 2.19.1 *)
      val p37 = Ell.periods prec e37C
      val (eta1_37, eta2_37) = Ell.eta prec e37C
      val pariW1 = parseComplexBall (prec, "2.993458646231959629832009979452508177798")
      val pariW2 = parseComplexBall (prec, "-2.451389381986790060854224831866525225350*i")
      val pariArea = parseRealBall (prec, "7.338132740789576739070721003332305588006")
      val pariEta1 = parseComplexBall (prec, "0.9426385559136229517651877941606753993026")
      val pariEta2 = parseComplexBall (prec, "1.327030578879676475719050209836237290603*i")

      val g2Norm37 = Ell.eisNum prec (e37C, 4, true)
      val g3Norm37 = Ell.eisNum prec (e37C, 6, true)
      val e4Unnorm37 = Ell.eisNum prec (e37C, 4, false)
      val e6Unnorm37 = Ell.eisNum prec (e37C, 6, false)
      val e2Val37 = Ell.eisNum prec (e37C, 2, false)

      (* wp, zeta, sigma *)
      val z0 = parseComplexBall (prec, "0.3 + 0.2*i")
      val (wpZ0, wpDZ0) = Ell.wp prec (e37C, z0)
      val (wpZ0Shift, _) = Ell.wp prec (e37C, CB.add prec (z0, #omega1 p37))
      val (wpZ0Shift2, _) = Ell.wp prec (e37C, CB.add prec (z0, #omega2 p37))
      val odeErr =
        CB.sub prec (CB.sqr prec wpDZ0,
          CB.sub prec (CB.sub prec (CB.mul prec (CB.fromInt 4, CB.powInt prec (wpZ0, z 3)),
                                    CB.mul prec (CB.fromInt 4, wpZ0)),
                       CB.neg CB.one))
      val pariWpZ0 = parseComplexBall (prec, "2.968977770038328367810357745642693812515 - 7.077030778727701375125568351283723995996*i")
      val pariWpDZ0 = parseComplexBall (prec, "8.313805762471533199499297048312756638214 + 41.94882042416009658875906196170256740318*i")

      (* Non-real wp ODE: g2 = -4*a4 = -4i, g3 = -4*a6 = -4 *)
      val (wpNR, wpDNR) = Ell.wp prec (eNonRealC, z0)
      val g2NR = Ell.eisNum prec (eNonRealC, 4, true)
      val g3NR = Ell.eisNum prec (eNonRealC, 6, true)
      val odeErrNR =
        CB.sub prec (CB.sqr prec wpDNR,
          CB.sub prec (CB.sub prec (CB.mul prec (CB.fromInt 4, CB.powInt prec (wpNR, z 3)),
                                    CB.mul prec (g2NR, wpNR)),
                       g3NR))

      (* zeta and sigma *)
      val zReal = parseComplexBall (prec, "0.3")
      val zeta03 = Ell.zeta prec (e37C, zReal)
      val zetaNeg03 = Ell.zeta prec (e37C, CB.neg zReal)
      val zetaZ0 = Ell.zeta prec (e37C, z0)
      val zetaShift1 = Ell.zeta prec (e37C, CB.add prec (z0, #omega1 p37))
      val zetaShift2 = Ell.zeta prec (e37C, CB.add prec (z0, #omega2 p37))
      val pariZeta03 = parseComplexBall (prec, "3.331550278084326304940919303120940083877")

      val sigma03 = Ell.sigma prec (e37C, zReal)
      val sigmaNeg03 = Ell.sigma prec (e37C, CB.neg zReal)
      val pariSigma03 = parseComplexBall (prec, "0.2999597584076681357616371033876562648977")
      val sigmaZ0 = Ell.sigma prec (e37C, z0)
      val sigmaShift1 = Ell.sigma prec (e37C, CB.add prec (z0, #omega1 p37))
      val sigmaRatioExp =
        CB.neg (CB.mul prec (CE.exp prec (CB.mul prec (eta1_37,
          CB.add prec (z0, CB.mul2Exp (#omega1 p37, z ~1)))), sigmaZ0))

      (* ellJ checks *)
      val jAtI = Ell.ellJ prec CB.i
      val rho = CB.mul2Exp (CB.add prec (CB.fromInt ~1, CB.sqrt prec (CB.fromInt ~3)), z ~1)
      val jAtRho = Ell.ellJ prec rho
      val jAt2I = Ell.ellJ prec (CB.mul2Exp (CB.i, z 1))
      val tauTest = parseComplexBall (prec, "0.3 + 1.4*i")
      val jTau = Ell.ellJ prec tauTest
      val jTauPlus1 = Ell.ellJ prec (CB.add prec (tauTest, CB.one))
      val jNegInvTau = Ell.ellJ prec (CB.neg (CB.inv prec tauTest))

      (* pointToZ / zToPoint on 37a1 *)
      val p37_1 = Ell.Affine (CB.zero, CB.zero)
      val p37_2 = Ell.Affine (CB.one, CB.zero)
      val p37_3 = Ell.Affine (CB.fromInt ~1, CB.fromInt ~1)
      val zP1 = Ell.pointToZ prec (e37C, p37_1)
      val zP2 = Ell.pointToZ prec (e37C, p37_2)
      val zP3 = Ell.pointToZ prec (e37C, p37_3)
      val zInf = Ell.pointToZ prec (e37C, Ell.Inf)
      val rtP1 = Ell.zToPoint prec (e37C, zP1)
      val rtP2 = Ell.zToPoint prec (e37C, zP2)
      val rtP3 = Ell.zToPoint prec (e37C, zP3)
      val rtInf = Ell.zToPoint prec (e37C, CB.zero)
      val ptZ0 = Ell.zToPoint prec (e37C, z0)
      val zRoundZ0 = Ell.pointToZ prec (e37C, ptZ0)

      (* taniyama on 37a1 and non-minimal 37a1 [2, 1, 1, 1] *)
      val (tanX, tanY) = Ell.taniyama (e37Q, 8)
      (* Y^2 + Y - (X^3 - X) = 0 *)
      val tanLHS = PS.add ratRing (PS.mul ratRing (tanY, tanY), tanY)
      val tanRHS = PS.sub ratRing (PS.mul ratRing (tanX, PS.mul ratRing (tanX, tanX)), tanX)
      val tanDiff = PS.sub ratRing (tanLHS, tanRHS)
      val ch37Nm : R.t Ell.change = {u = R.fromInt 2, r = R.one, s = R.one, t = R.one}
      val w37Nm = Ell.changeCurveCtx ratCtx (w37Q, ch37Nm)
      val e37NmQ = Ell.initQ {model = w37Nm, prec = 64}
      val (tanNmX, tanNmY) = Ell.taniyama (e37NmQ, 6)
      fun scaleSeries (c : R.t, s : R.t PS.ser) : R.t PS.ser =
        PS.mul ratRing (PS.fromCoeffs ratRing {valuation = 0, coeffs = Vector.fromList [c]}, s)
      val tanNmLHS = PS.add ratRing (PS.mul ratRing (tanNmY, tanNmY),
        PS.add ratRing (scaleSeries (#a1 w37Nm, PS.mul ratRing (tanNmX, tanNmY)),
                        scaleSeries (#a3 w37Nm, tanNmY)))
      val tanNmRHS = PS.add ratRing (PS.mul ratRing (tanNmX, PS.mul ratRing (tanNmX, tanNmX)),
        PS.add ratRing (scaleSeries (#a2 w37Nm, PS.mul ratRing (tanNmX, tanNmX)),
                        PS.add ratRing (scaleSeries (#a4 w37Nm, tanNmX),
                                        PS.fromCoeffs ratRing {valuation = 0, coeffs = Vector.fromList [#a6 w37Nm]})))
      val tanNmDiff = PS.sub ratRing (tanNmLHS, tanNmRHS)

      (* Formal group series on 37a1 and 11a1 *)
      val fd37 = Ell.formalDiff (e37Q, 8)
      val fl37 = Ell.formalLog (e37Q, 8)
      val fe37 = Ell.formalExp (e37Q, 8)
      val fw37 = Ell.formalW (e37Q, 11)
      val (fx37, fy37) = Ell.formalPoint (e37Q, 8)

      val flFe37 = PS.compose ratCtx (fl37, fe37)
      val feFl37 = PS.compose ratCtx (fe37, fl37)
      val dFl37 = PS.deriv ratRing fl37

      (* Check y^2 + y - (x^3 - x) = 0 for formalPoint *)
      val fpLHS = PS.add ratRing (PS.mul ratRing (fy37, fy37), fy37)
      val fpRHS = PS.sub ratRing (PS.mul ratRing (fx37, PS.mul ratRing (fx37, fx37)), fx37)
      val fpCurveDiff = PS.sub ratRing (fpLHS, fpRHS)
      val negInvFy = PS.neg ratRing (PS.inv ratCtx fy37)
      val tFromFp = PS.neg ratRing (PS.divF ratCtx (fx37, fy37))

      (* Also 11a1 formalLog/formalExp roundtrip *)
      val fl11 = Ell.formalLog (e11Q, 8)
      val fe11 = Ell.formalExp (e11Q, 8)
      val flFe11 = PS.compose ratCtx (fl11, fe11)

      fun checkSeriesZero (label : string, s : R.t PS.ser, upTo : int) : unit =
        let
          val v = PS.valuation s
          val maxK = Int.min (upTo, v + PS.relPrec s - 1)
          fun go k =
            if k > maxK then true
            else if R.isZero (PS.coeff ratRing (s, k)) then go (k + 1)
            else false
        in
          Expect.that (label, go v)
        end
    in
      checkLegendre ("37a1", e37C);
      checkLegendre ("11a1", e11C);
      checkLegendre ("j=1728", eCm1728C);
      checkLegendre ("j=0", eCm0C);
      checkLegendre ("non-real", eNonRealC);

      expectComplexClose ("37a1 omega1", prec, ~100, #omega1 p37, pariW1);
      expectComplexClose ("37a1 omega2", prec, ~100, #omega2 p37, pariW2);
      expectRealClose ("37a1 area", prec, ~100, #area p37, pariArea);
      expectComplexClose ("37a1 eta1", prec, ~100, eta1_37, pariEta1);
      expectComplexClose ("37a1 eta2", prec, ~100, eta2_37, pariEta2);

      expectComplexClose ("37a1 eisNum(4, true) = g2 = 4", prec, ~90, g2Norm37, CB.fromInt 4);
      expectComplexClose ("37a1 eisNum(6, true) = g3 = -1", prec, ~90, g3Norm37, CB.fromInt ~1);
      expectComplexClose ("37a1 eisNum(4, false) = c4 = 48", prec, ~90, e4Unnorm37, CB.fromInt 48);
      expectComplexClose ("37a1 eisNum(6, false) = 216", prec, ~90, e6Unnorm37, CB.fromInt 216);
      Expect.that ("37a1 eisNum(2, false) finite", CB.isFinite e2Val37);

      expectComplexClose ("37a1 wp(0.3+0.2i)", prec, ~90, wpZ0, pariWpZ0);
      expectComplexClose ("37a1 wp'(0.3+0.2i)", prec, ~90, wpDZ0, pariWpDZ0);
      expectComplexZero ("37a1 wp ODE", prec, ~85, odeErr);
      expectComplexClose ("37a1 wp period w1", prec, ~90, wpZ0Shift, wpZ0);
      expectComplexClose ("37a1 wp period w2", prec, ~90, wpZ0Shift2, wpZ0);
      expectComplexZero ("non-real wp ODE", prec, ~85, odeErrNR);

      expectComplexClose ("37a1 zeta(0.3)", prec, ~90, zeta03, pariZeta03);
      expectComplexClose ("37a1 zeta(-z) = -zeta(z)", prec, ~90, zetaNeg03, CB.neg zeta03);
      expectComplexClose ("37a1 zeta(z+w1) - zeta(z) = eta1", prec, ~90,
        CB.sub prec (zetaShift1, zetaZ0), eta1_37);
      expectComplexClose ("37a1 zeta(z+w2) - zeta(z) = eta2", prec, ~90,
        CB.sub prec (zetaShift2, zetaZ0), eta2_37);

      expectComplexClose ("37a1 sigma(0.3)", prec, ~90, sigma03, pariSigma03);
      expectComplexClose ("37a1 sigma(-z) = -sigma(z)", prec, ~90, sigmaNeg03, CB.neg sigma03);
      expectComplexClose ("37a1 sigma quasi-period w1", prec, ~85, sigmaShift1, sigmaRatioExp);

      expectComplexClose ("ellJ(i) = 1728", prec, ~90, jAtI, CB.fromInt 1728);
      expectComplexZero ("ellJ(rho) = 0", prec, ~90, jAtRho);
      expectComplexClose ("ellJ(2i) = 287496", prec, ~90, jAt2I, CB.fromInt 287496);
      expectComplexClose ("ellJ(tau+1) = ellJ(tau)", prec, ~90, jTauPlus1, jTau);
      expectComplexClose ("ellJ(-1/tau) = ellJ(tau)", prec, ~90, jNegInvTau, jTau);

      expectComplexZero ("37a1 pointToZ(Inf) = 0", prec, ~90, zInf);
      Expect.that ("37a1 zToPoint(0) = Inf", case rtInf of Ell.Inf => true | _ => false);
      Expect.that ("37a1 zToPoint(pointToZ((0,0)))", pointCloseC (prec, ~90, rtP1, p37_1));
      Expect.that ("37a1 zToPoint(pointToZ((1,0)))", pointCloseC (prec, ~90, rtP2, p37_2));
      Expect.that ("37a1 zToPoint(pointToZ((-1,-1)))", pointCloseC (prec, ~90, rtP3, p37_3));
      Expect.that ("37a1 zToPoint(z0) on curve", isOnCurveC (prec, w37C, ptZ0, ~85));
      expectComplexClose ("37a1 wp(pointToZ(zToPoint(z0))) = wp(z0)", prec, ~60,
        #1 (Ell.wp prec (e37C, zRoundZ0)), #1 (Ell.wp prec (e37C, z0)));
      Expect.that ("37a1 zToPoint(pointToZ(zToPoint(z0))) = zToPoint(z0)",
        pointCloseC (prec, ~60, Ell.zToPoint prec (e37C, zRoundZ0), ptZ0));
      (* (0,0) + (1,0) = (-1,-1) on 37a1: check homomorphism mod lattice *)
      let
        val sumZ12 = CB.add prec (zP1, zP2)
        val (wpA, wpDA) = Ell.wp prec (e37C, sumZ12)
        val (wpB, wpDB) = Ell.wp prec (e37C, zP3)
      in
        expectComplexClose ("37a1 wp(zP1 + zP2) = wp(zP3)", prec, ~85, wpA, wpB);
        expectComplexClose ("37a1 wp'(zP1 + zP2) = wp'(zP3)", prec, ~80, wpDA, wpDB);
        Expect.that ("37a1 zToPoint(zP1 + zP2) = P3",
          pointCloseC (prec, ~80, Ell.zToPoint prec (e37C, sumZ12), p37_3))
      end;

      (* Taniyama 37a1 and non-minimal 37a1 [2, 1, 1, 1] *)
      checkSeriesZero ("37a1 taniyama Y^2 + Y - X^3 + X = 0", tanDiff, 3);
      Expect.eq R.toString ("37a1 taniyama X coeff -2", R.fromInt 1, fn () => PS.coeff ratRing (tanX, ~2));
      Expect.eq R.toString ("37a1 taniyama X coeff -1", R.fromInt 2, fn () => PS.coeff ratRing (tanX, ~1));
      Expect.eq R.toString ("37a1 taniyama X coeff 0", R.fromInt 5, fn () => PS.coeff ratRing (tanX, 0));
      Expect.eq R.toString ("37a1 taniyama X coeff 3", R.fromInt 29, fn () => PS.coeff ratRing (tanX, 3));
      Expect.eq R.toString ("37a1 taniyama X coeff 4", R.fromInt 51, fn () => PS.coeff ratRing (tanX, 4));
      Expect.eq R.toString ("37a1 taniyama Y coeff -3", R.fromInt ~1, fn () => PS.coeff ratRing (tanY, ~3));
      Expect.eq R.toString ("37a1 taniyama Y coeff 0", R.fromInt ~21, fn () => PS.coeff ratRing (tanY, 0));
      Expect.eq R.toString ("37a1 taniyama Y coeff 3", R.fromInt ~180, fn () => PS.coeff ratRing (tanY, 3));
      checkSeriesZero ("37a1 nonmin taniyama curve eqn", tanNmDiff, 1);
      Expect.eq R.toString ("37a1 nonmin taniyama X coeff 0", q (19, 4), fn () => PS.coeff ratRing (tanNmX, 0));
      Expect.eq R.toString ("37a1 nonmin taniyama X coeff 2", q (285, 16), fn () => PS.coeff ratRing (tanNmX, 2));
      Expect.eq R.toString ("37a1 nonmin taniyama Y coeff 0", q (~369, 16), fn () => PS.coeff ratRing (tanNmY, 0));

      (* Formal group checks *)
      Expect.eq R.toString ("37a1 formalDiff coeff 0", R.one, fn () => PS.coeff ratRing (fd37, 0));
      Expect.eq R.toString ("37a1 formalDiff coeff 3", R.fromInt 2, fn () => PS.coeff ratRing (fd37, 3));
      Expect.eq R.toString ("37a1 formalDiff coeff 4", R.fromInt ~2, fn () => PS.coeff ratRing (fd37, 4));
      Expect.eq R.toString ("37a1 formalLog coeff 4", q (1, 2), fn () => PS.coeff ratRing (fl37, 4));
      Expect.eq R.toString ("37a1 formalLog coeff 5", q (~2, 5), fn () => PS.coeff ratRing (fl37, 5));
      Expect.eq R.toString ("37a1 formalExp coeff 4", q (~1, 2), fn () => PS.coeff ratRing (fe37, 4));
      Expect.eq R.toString ("37a1 formalExp coeff 5", q (2, 5), fn () => PS.coeff ratRing (fe37, 5));
      Expect.eq R.toString ("37a1 formalW coeff 3", R.one, fn () => PS.coeff ratRing (fw37, 3));
      Expect.eq R.toString ("37a1 formalW coeff 7", R.fromInt ~1, fn () => PS.coeff ratRing (fw37, 7));

      Expect.eq R.toString ("37a1 formalLog(formalExp) coeff 1 = 1", R.one, fn () => PS.coeff ratRing (flFe37, 1));
      checkSeriesZero ("37a1 formalLog(formalExp(t)) - t = 0",
        PS.sub ratRing (flFe37, PS.fromCoeffs ratRing {valuation = 1, coeffs = Vector.fromList [R.one]}), 7);
      checkSeriesZero ("37a1 formalExp(formalLog(t)) - t = 0",
        PS.sub ratRing (feFl37, PS.fromCoeffs ratRing {valuation = 1, coeffs = Vector.fromList [R.one]}), 7);
      checkSeriesZero ("37a1 d/dt formalLog - formalDiff = 0", PS.sub ratRing (dFl37, fd37), 6);
      checkSeriesZero ("37a1 formalPoint on curve", fpCurveDiff, 3);
      checkSeriesZero ("37a1 formalW = -1/y(t)", PS.sub ratRing (fw37, negInvFy), 8);
      checkSeriesZero ("37a1 -x(t)/y(t) = t",
        PS.sub ratRing (tFromFp, PS.fromCoeffs ratRing {valuation = 1, coeffs = Vector.fromList [R.one]}), 6);
      checkSeriesZero ("11a1 formalLog(formalExp(t)) - t = 0",
        PS.sub ratRing (flFe11, PS.fromCoeffs ratRing {valuation = 1, coeffs = Vector.fromList [R.one]}), 7)
    end

  (* ======================================================================== *)
  (* 2. Heights, L-series, BSD, modular degree, and Manin constant            *)
  (* ======================================================================== *)

  fun testHeightsLSeriesBsdModDegree () =
    let
      val prec = 96
      val e11 = Ell.initQ {model = modelQInts (0, ~1, 1, ~10, ~20), prec = prec}
      val e20 = Ell.initQ {model = modelQInts (0, 1, 0, 4, 4), prec = prec}
      val e37 = Ell.initQ {model = modelQInts (0, 0, 1, ~1, 0), prec = prec}
      val e389 = Ell.initQ {model = modelQInts (0, 1, 1, ~2, 0), prec = prec}
      val e571a = Ell.initQ {model = modelQInts (0, ~1, 1, ~929, ~10595), prec = prec}

      (* Canonical heights *)
      val h11Inf = Ell.height prec (e11, Ell.Inf)
      val h11Tors = Ell.height prec (e11, ptQ (5, 5))
      val p37 = ptQ (0, 0)
      val p37_2 = Ell.mulCtx ratCtx (Ell.modelQ e37, p37, z 2)
      val p37_3 = Ell.mulCtx ratCtx (Ell.modelQ e37, p37, z 3)
      val hP37 = Ell.height prec (e37, p37)
      val h2P37 = Ell.height prec (e37, p37_2)
      val h3P37 = Ell.height prec (e37, p37_3)
      val pariHP37 = parseRealBall (prec, "0.05111140823996884023588609975694202160954")

      (* 389a1 heights, bil, heightMatrix *)
      val p389_1 = ptQ (0, 0)
      val p389_2 = ptQ (~1, 1)
      val p389_sum = Ell.addCtx ratCtx (Ell.modelQ e389, p389_1, p389_2)
      val h389_1 = Ell.height prec (e389, p389_1)
      val h389_2 = Ell.height prec (e389, p389_2)
      val bil12 = Ell.bil prec (e389, p389_1, p389_2)
      val bil21 = Ell.bil prec (e389, p389_2, p389_1)
      val bil11 = Ell.bil prec (e389, p389_1, p389_1)
      val bilSum2 = Ell.bil prec (e389, p389_sum, p389_2)
      val hm389 = Ell.heightMatrix prec (e389, [p389_1, p389_2])
      val det389 = BallLinAlg.realDet prec hm389
      val pariH389_1 = parseRealBall (prec, "0.3270007736516049518432592454069970837642")
      val pariH389_2 = parseRealBall (prec, "0.6866670833055865857235521029540967890619")
      val pariBil12 = parseRealBall (prec, "-0.2684780988067260000936626447382204066835")
      val pariDet389 = parseRealBall (prec, "0.1524601779431437516243247570494558232437")

      (* L-series spec & functional equation *)
      val lspec11 = Ell.lSeriesSpec e11
      val box11 : LSeries.domain_box = {
        center = RB.one, halfWidth = RB.fromRational prec (q (1, 2)),
        tMax = RB.fromInt 2, derivOrder = 0
      }
      val ldata11 = LSeries.init prec (lspec11, box11)
      val feqBits11 = LSeries.checkFeq prec (ldata11, NONE)
      val l11Direct = LSeries.eval prec (ldata11, CB.one, 0)

      (* L1, analyticRank, BSD *)
      val l1_11 = Ell.l1 prec (e11, 0)
      val ar11 = Ell.analyticRank prec (e11, NONE)
      val bsd11 = Ell.bsd prec e11
      val pariL1_11 = parseRealBall (prec, "0.2538418608559106843377589233509094610439")

      val l1_37_0 = Ell.l1 prec (e37, 0)
      val l1_37_1 = Ell.l1 prec (e37, 1)
      val ar37 = Ell.analyticRank prec (e37, NONE)
      val bsd37 = Ell.bsd prec e37
      val pariL1_37 = parseRealBall (prec, "0.3059997738340523018204836833216764744526")
      val pariBsd37 = parseRealBall (prec, "5.986917292463919259664019958905016355595")
      val sha37 = RB.divide prec (#value l1_37_1, RB.mul prec (bsd37, hP37))

      val ar389 = Ell.analyticRank prec (e389, NONE)
      val bsd389 = Ell.bsd prec e389
      val pariL2_389 = parseRealBall (prec, "1.518633000576853540460385215789444038156")
      val pariBsd389 = parseRealBall (prec, "4.980425121710110150642715583884604920312")
      val sha389 = RB.divide prec (RB.mul2Exp (#leadingDeriv (#value ar389), z ~1),
        RB.mul prec (bsd389, det389))

      (* 571a1: rank 0, |Sha| = 4 *)
      val l1_571 = Ell.l1 prec (e571a, 0)
      val bsd571 = Ell.bsd prec e571a
      val sha571 = RB.divide prec (#value l1_571, bsd571)

      val e11_2 = Ell.initQ {model = modelQInts (0, ~1, 1, ~7820, ~263580), prec = prec}
      val e11_3 = Ell.initQ {model = modelQInts (0, ~1, 1, 0, 0), prec = prec}

      (* modDegree & maninConstant *)
      val (md11, _) = Ell.modDegree 64 e11
      val (md11_2, _) = Ell.modDegree 64 e11_2
      val (md11_3, _) = Ell.modDegree 64 e11_3
      val (md20, _) = Ell.modDegree 64 e20
      val (md37, _) = Ell.modDegree 64 e37
      val (md389, _) = Ell.modDegree 64 e389

      (* Regressions: 32a1^-3 (p=2 I*3 rootNo/L1), I*3 k6=10,11,12..14,c6=0, and 11a1^8 *)
      val e32 = Ell.initQ {model = modelQInts (0, 0, 0, 4, 0), prec = 128}
      val e32tM3 = Ell.twist (e32, z ~3)
      val l1_32tM3 = Ell.l1 128 (e32tM3, 0)
      val pariL1_32tM3 = parseRealBall (128, "1.513845634801247145471736256678195780197")
      val iStar3Cases : (string * R.t Ell.weierstrass * int * int) list =
        [("I*3 c6=0 32a1",        modelQInts (0, 0, 0, 4, 0),     ~1, 1),
         ("I*3 c6=0 32a1^-3",     modelQInts (0, 0, 0, 36, 0),    1,  1),
         ("I*3 c6=0 [0,0,0,20]",  modelQInts (0, 0, 0, 20, 0),    ~1, ~1),
         ("I*3 c6=0 [0,0,0,-12]", modelQInts (0, 0, 0, ~12, 0),   1,  ~1),
         ("I*3 k6=10 (+)",        modelQInts (0, ~4, 0, ~28, ~16), 1,  ~1),
         ("I*3 k6=10 (-)",        modelQInts (0, ~4, 0, 4, ~16),  ~1, 1),
         ("I*3 k6=11 (-)",        modelQInts (0, ~4, 0, ~28, 16), ~1, ~1),
         ("I*3 k6=11 (+)",        modelQInts (0, ~4, 0, 4, 16),   1,  ~1),
         ("I*3 k6=12 (-)",        modelQInts (0, ~4, 0, ~12, 16), ~1, 1),
         ("I*3 k6=13 (+)",        modelQInts (0, ~4, 0, ~44, 16), 1,  1),
         ("I*3 k6=13 (-)",        modelQInts (0, ~4, 0, 4, ~48),  ~1, 1),
         ("I*3 k6=14 (-)",        modelQInts (0, ~4, 0, ~60, ~48), ~1, ~1)]
      val e11t8 = Ell.twist (e11, z 8)
      val (e11t8Min, _) = Ell.minimalModel e11t8
      val gr11t8 = Ell.globalRed e11t8
      val lr11t8_2 = Ell.localRed (e11t8, z 2)
      val lr11t8_11 = Ell.localRed (e11t8, z 11)
    in
      expectRealZero ("height(11a1, Inf) = 0", prec, ~70, h11Inf);
      expectRealZero ("height(11a1, torsion (5,5)) = 0", prec, ~70, h11Tors);
      expectRealClose ("height(37a1, (0,0))", prec, ~70, hP37, pariHP37);
      expectRealClose ("height(37a1, 2*P) = 4*height(P)", prec, ~65, h2P37, RB.mul2Exp (hP37, z 2));
      expectRealClose ("height(37a1, 3*P) = 9*height(P)", prec, ~65, h3P37, RB.mul prec (RB.fromInt 9, hP37));

      expectRealClose ("height(389a1, (0,0))", prec, ~70, h389_1, pariH389_1);
      expectRealClose ("height(389a1, (-1,1))", prec, ~70, h389_2, pariH389_2);
      expectRealClose ("bil(389a1, P1, P2)", prec, ~70, bil12, pariBil12);
      expectRealClose ("bil symmetric", prec, ~70, bil12, bil21);
      expectRealClose ("bil(P1, P1) = height(P1)", prec, ~70, bil11, h389_1);
      expectRealClose ("bil bilinear", prec, ~65, bilSum2, RB.add prec (bil12, h389_2));

      Expect.eq Int.toString ("heightMatrix rows", 2, fn () => BallLinAlg.realRows hm389);
      Expect.eq Int.toString ("heightMatrix cols", 2, fn () => BallLinAlg.realCols hm389);
      expectRealClose ("heightMatrix(0,0)", prec, ~70, BallLinAlg.realSub (hm389, 0, 0), h389_1);
      expectRealClose ("heightMatrix(0,1)", prec, ~70, BallLinAlg.realSub (hm389, 0, 1), bil12);
      expectRealClose ("heightMatrix(1,0)", prec, ~70, BallLinAlg.realSub (hm389, 1, 0), bil12);
      expectRealClose ("heightMatrix(1,1)", prec, ~70, BallLinAlg.realSub (hm389, 1, 1), h389_2);
      Expect.that ("heightMatrix SPD (Cholesky succeeds)", isSome (BallLinAlg.realCholesky prec hm389));
      expectRealClose ("heightMatrix det = regulator", prec, ~65, det389, pariDet389);

      Expect.that ("11a1 LSeries checkFeq < 0", feqBits11 < 0);
      expectRealClose ("11a1 LSeries.eval(1) = l1(0)", prec, ~60, CB.re (#value l11Direct), #value l1_11);

      expectRealClose ("11a1 l1(0)", prec, ~60, #value l1_11, pariL1_11);
      Expect.eq Int.toString ("11a1 analyticRank", 0, fn () => #rank (#value ar11));
      expectRealClose ("11a1 bsd", prec, ~60, bsd11, pariL1_11);
      expectRealClose ("11a1 L(1)/bsd = 1", prec, ~55, RB.divide prec (#value l1_11, bsd11), RB.one);

      expectRealZero ("37a1 l1(0) = 0", prec, ~55, #value l1_37_0);
      expectRealClose ("37a1 l1(1)", prec, ~60, #value l1_37_1, pariL1_37);
      Expect.eq Int.toString ("37a1 analyticRank", 1, fn () => #rank (#value ar37));
      expectRealClose ("37a1 analyticRank leadingDeriv", prec, ~60, #leadingDeriv (#value ar37), pariL1_37);
      expectRealClose ("37a1 bsd", prec, ~60, bsd37, pariBsd37);
      expectRealClose ("37a1 Sha = 1", prec, ~55, sha37, RB.one);

      Expect.eq Int.toString ("389a1 analyticRank", 2, fn () => #rank (#value ar389));
      expectRealClose ("389a1 L''(1)", prec, ~55, #leadingDeriv (#value ar389), pariL2_389);
      expectRealClose ("389a1 bsd", prec, ~60, bsd389, pariBsd389);
      expectRealClose ("389a1 Sha = 1", prec, ~50, sha389, RB.one);

      expectRealClose ("571a1 Sha = 4", prec, ~50, sha571, RB.fromInt 4);

      Expect.eq IntInf.toString ("modDegree 11a1", z 1, fn () => md11);
      Expect.eq IntInf.toString ("modDegree 11a2", z 5, fn () => md11_2);
      Expect.eq IntInf.toString ("modDegree 11a3", z 5, fn () => md11_3);
      Expect.eq IntInf.toString ("modDegree 20a1", z 1, fn () => md20);
      Expect.eq IntInf.toString ("modDegree 37a1", z 2, fn () => md37);
      Expect.eq IntInf.toString ("modDegree 389a1", z 40, fn () => md389);

      Expect.eq IntInf.toString ("maninConstant 11a1", z 1, fn () => Ell.maninConstant e11);
      Expect.eq IntInf.toString ("maninConstant 20a1", z 1, fn () => Ell.maninConstant e20);
      Expect.eq IntInf.toString ("maninConstant 37a1", z 1, fn () => Ell.maninConstant e37);
      Expect.eq IntInf.toString ("maninConstant 389a1", z 1, fn () => Ell.maninConstant e389);

      (* Regression assertions: 32a1^-3, I*3 p=2 rootNo cases, and 11a1^8 *)
      Expect.eq Int.toString ("32a1^-3 rootNo = 1", 1, fn () => Ell.rootNo (e32tM3, NONE));
      Expect.eq Int.toString ("32a1^-3 rootNo(2) = 1", 1, fn () => Ell.rootNo (e32tM3, SOME (z 2)));
      expectRealClose ("32a1^-3 L(E, 1) = 1.5138456348...", 128, ~80, #value l1_32tM3, pariL1_32tM3);
      List.app (fn (lbl, w, expRn2, expRn) =>
        let
          val e = Ell.initQ {model = w, prec = 64}
          val lr2 = Ell.localRed (e, z 2)
        in
          Expect.eq (fn s => s) (lbl ^ " kodaira = I*3", "I*3", fn () => #kodairaCode lr2);
          Expect.eq Int.toString (lbl ^ " rootNo(2)", expRn2, fn () => Ell.rootNo (e, SOME (z 2)));
          Expect.eq Int.toString (lbl ^ " rootNo", expRn, fn () => Ell.rootNo (e, NONE))
        end) iStar3Cases;
      Expect.that ("11a1^8 minimalModel = [0,1,0,-41,-199]",
        weierEqRat (Ell.modelQ e11t8Min, modelQInts (0, 1, 0, ~41, ~199)));
      Expect.eq IntInf.toString ("11a1^8 conductor = 704", z 704, fn () => #conductor gr11t8);
      Expect.eq IntInf.toString ("11a1^8 tamagawaProd = 1", z 1, fn () => #tamagawaProd gr11t8);
      Expect.eq Int.toString ("11a1^8 c_2 = 1", 1, fn () => #tamagawa lr11t8_2);
      Expect.eq Int.toString ("11a1^8 c_11 = 1", 1, fn () => #tamagawa lr11t8_11)
    end

  (* ======================================================================== *)
  (* 3. Heegner points & 2-descent                                            *)
  (* ======================================================================== *)

  fun testHeegnerAndTwoDescent () =
    let
      val prec = 80
      val e11 = Ell.initQ {model = modelQInts (0, ~1, 1, ~10, ~20), prec = prec}
      val e37 = Ell.initQ {model = modelQInts (0, 0, 1, ~1, 0), prec = prec}
      val e43 = Ell.initQ {model = modelQInts (0, 1, 1, 0, 0), prec = prec}
      val e53 = Ell.initQ {model = modelQInts (1, ~1, 1, 0, 0), prec = prec}
      val e389 = Ell.initQ {model = modelQInts (0, 1, 1, ~2, 0), prec = prec}

      fun checkHeegnerTwist (label : string, e : Ell.curve_q, condPrime : int, bd : IntInf.int option) : unit =
        let
          val d = Ell.heegnerTwist (e, bd)
        in
          Expect.that (label ^ ": D < 0", d < z 0);
          Expect.that (label ^ ": fundamental discriminant", ArithFn.isFundamental d);
          Expect.eq Int.toString (label ^ ": kronecker(D, N) = 1", 1,
            fn () => ArithFn.kronecker (d, z condPrime))
        end

      fun checkHeegnerPoint (label : string, e : Ell.curve_q, minExpectedH : RB.t) : unit =
        let
          val pt = Ell.heegner prec e
          val w = Ell.modelQ e
          val h = Ell.height prec (e, pt)
        in
          Expect.that (label ^ ": non-Inf", not (ptEqRat (pt, Ell.Inf)));
          Expect.that (label ^ ": on curve", Ell.isOnCurveCtx ratCtx (w, pt));
          Expect.that (label ^ ": infinite order", Ell.orderQ (e, pt) = NONE);
          Expect.that (label ^ ": height >= h(gen)",
            RB.provablyGe (RB.add prec (h, RB.mul2Exp (RB.one, z ~40)), minExpectedH))
        end

      val e14 = Ell.initQ {model = modelQInts (1, 0, 1, 4, ~6), prec = prec}
      val e15 = Ell.initQ {model = modelQInts (1, 1, 1, ~10, ~10), prec = prec}
      val e65a2 = Ell.initQ {model = modelQInts (1, 0, 0, 4, 1), prec = prec}
      val e571a = Ell.initQ {model = modelQInts (0, ~1, 1, ~929, ~10595), prec = prec}

      val rctx11 = Ell.rankInit e11
      val rres11 = Ell.rank (rctx11, 2, [])
      val rres14 = Ell.rank (Ell.rankInit e14, 2, [])
      val rres15 = Ell.rank (Ell.rankInit e15, 2, [])
      val rres65 = Ell.rank (Ell.rankInit e65a2, 2, [])
      val rres571 = Ell.rank (Ell.rankInit e571a, 2, [])
      val rctx37 = Ell.rankInit e37
      val rres37 = Ell.rank (rctx37, 2, [])
      val rctx389 = Ell.rankInit e389
      val rres389 = Ell.rank (rctx389, 2, [])
      val rres389Hint = Ell.rank (rctx389, 2, [ptQ (0, 0)])

      (* twoCover on smooth quartics with known points & unsolvable quartic *)
      val q37 = intPoly [1, 0, 6, 4, 1] (* x^4 + 4*x^3 + 6*x^2 + 1 *)
      val q389 = intPoly [1, 8, ~2, ~4, 1] (* x^4 - 4*x^3 - 2*x^2 + 8*x + 1 *)
      val qNo = intPoly [~1, 0, 0, 0, ~1] (* -x^4 - 1, no real points *)
      val tc37 = Ell.twoCover (e37, q37)
      val tc389 = Ell.twoCover (e389, q389)
      val tcNo = Ell.twoCover (e37, qNo)

      fun checkTwoCover (label : string, e : Ell.curve_q, res : R.t Ell.point option) : unit =
        case res of
          NONE => Expect.that (label ^ ": expected SOME point", false)
        | SOME Ell.Inf => Expect.that (label ^ ": expected Affine point", false)
        | SOME pt =>
            Expect.that (label ^ ": point on curve", Ell.isOnCurveCtx ratCtx (Ell.modelQ e, pt))

      (* ratPoints on 389a1 *)
      val rpts389 = Ell.ratPoints (e389, z 4)

      (* saturation: non-trivial index = 6 *)
      val p37 = ptQ (0, 0)
      val sixP37 = Ell.mulCtx ratCtx (Ell.modelQ e37, p37, z 6)
      val (sat37Gens, sat37Idx) = Ell.saturation (e37, [sixP37], 20)

      val p389_1 = ptQ (0, 0)
      val p389_2 = ptQ (~1, 1)
      val twoP1 = Ell.mulCtx ratCtx (Ell.modelQ e389, p389_1, z 2)
      val threeP2 = Ell.mulCtx ratCtx (Ell.modelQ e389, p389_2, z 3)
      val (sat389Gens, sat389Idx) = Ell.saturation (e389, [twoP1, threeP2], 20)
      val sat389Reg = BallLinAlg.realDet prec (Ell.heightMatrix prec (e389, sat389Gens))
      val exp389Reg = parseRealBall (prec, "0.1524601779431437516243247570494558232437")

      (* saturation with 2-torsion shift on 65a2: 2*(1,2) + (-1/4,1/8) = (16, 57), idx = 2 *)
      val p65 = ptQ (1, 2)
      val t65 = ptQRat (q (~1, 4), q (1, 8))
      val shift65 = Ell.addCtx ratCtx (Ell.modelQ e65a2, Ell.mulCtx ratCtx (Ell.modelQ e65a2, p65, z 2), t65)
      val (sat65Gens, sat65Idx) = Ell.saturation (e65a2, [shift65], 20)

      (* generators *)
      val (gens11, reg11) = Ell.generators (fallbackHook, e11)
      val (gens37, reg37) = Ell.generators (fallbackHook, e37)
      val (gens389, reg389) = Ell.generators (fallbackHook, e389)
    in
      checkHeegnerTwist ("37a1", e37, 37, NONE);
      checkHeegnerTwist ("43a1", e43, 43, NONE);
      checkHeegnerTwist ("53a1", e53, 53, SOME (z ~200));

      checkHeegnerPoint ("37a1", e37, parseRealBall (prec, "0.05111140823996884023"));
      checkHeegnerPoint ("43a1", e43, parseRealBall (prec, "0.0628"));
      checkHeegnerPoint ("53a1", e53, parseRealBall (prec, "0.0886"));

      (* 2-descent rank *)
      Expect.eq Int.toString ("11a1 rank lower", 0, fn () => #lower rres11);
      Expect.eq Int.toString ("11a1 rank upper", 0, fn () => #upper rres11);
      Expect.eq Int.toString ("11a1 sha2Rank", 0, fn () => #sha2Rank rres11);
      Expect.that ("11a1 rank proven", #proven rres11);
      Expect.eq Int.toString ("11a1 rank gens = 0", 0, fn () => List.length (#generators rres11));

      Expect.eq Int.toString ("14a1 rank lower", 0, fn () => #lower rres14);
      Expect.eq Int.toString ("14a1 rank upper", 0, fn () => #upper rres14);
      Expect.eq Int.toString ("14a1 sha2Rank", 0, fn () => #sha2Rank rres14);
      Expect.that ("14a1 rank proven", #proven rres14);

      Expect.eq Int.toString ("15a1 rank lower", 0, fn () => #lower rres15);
      Expect.eq Int.toString ("15a1 rank upper", 0, fn () => #upper rres15);
      Expect.eq Int.toString ("15a1 sha2Rank", 0, fn () => #sha2Rank rres15);
      Expect.that ("15a1 rank proven", #proven rres15);

      Expect.eq Int.toString ("65a2 rank lower", 1, fn () => #lower rres65);
      Expect.eq Int.toString ("65a2 rank upper", 1, fn () => #upper rres65);
      Expect.eq Int.toString ("65a2 sha2Rank", 0, fn () => #sha2Rank rres65);
      Expect.that ("65a2 rank proven", #proven rres65);
      Expect.eq Int.toString ("65a2 rank gens = 1", 1, fn () => List.length (#generators rres65));

      Expect.eq Int.toString ("571a1 rank lower", 0, fn () => #lower rres571);
      Expect.eq Int.toString ("571a1 rank upper", 2, fn () => #upper rres571);
      Expect.eq Int.toString ("571a1 sha2Rank", 2, fn () => #sha2Rank rres571);
      Expect.that ("571a1 rank proven = false (|Sha|=4)", not (#proven rres571));
      Expect.eq Int.toString ("571a1 rank gens = 0", 0, fn () => List.length (#generators rres571));

      Expect.eq Int.toString ("37a1 rank lower", 1, fn () => #lower rres37);
      Expect.eq Int.toString ("37a1 rank upper", 1, fn () => #upper rres37);
      Expect.eq Int.toString ("37a1 sha2Rank", 0, fn () => #sha2Rank rres37);
      Expect.that ("37a1 rank proven", #proven rres37);
      Expect.eq Int.toString ("37a1 rank gens = 1", 1, fn () => List.length (#generators rres37));
      Expect.that ("37a1 rank gen on curve & infinite order",
        List.all (fn g => Ell.isOnCurveCtx ratCtx (Ell.modelQ e37, g) andalso Ell.orderQ (e37, g) = NONE)
          (#generators rres37));

      Expect.eq Int.toString ("389a1 rank lower", 2, fn () => #lower rres389);
      Expect.eq Int.toString ("389a1 rank upper", 2, fn () => #upper rres389);
      Expect.eq Int.toString ("389a1 sha2Rank", 0, fn () => #sha2Rank rres389);
      Expect.that ("389a1 rank proven", #proven rres389);
      Expect.eq Int.toString ("389a1 rank gens = 2", 2, fn () => List.length (#generators rres389));
      Expect.that ("389a1 rank gens independent (det > 0)",
        RB.isPositive (BallLinAlg.realDet prec (Ell.heightMatrix prec (e389, #generators rres389))));
      Expect.eq Int.toString ("389a1 rank with hint proven", 2, fn () => #lower rres389Hint);

      (* twoCover *)
      checkTwoCover ("37a1 twoCover", e37, tc37);
      checkTwoCover ("389a1 twoCover", e389, tc389);
      Expect.that ("unsolvable quartic twoCover = NONE", tcNo = NONE);

      (* ratPoints *)
      Expect.that ("389a1 ratPoints(4) contains (0,0)", List.exists (fn p => ptEqRat (p, ptQ (0, 0))) rpts389);
      Expect.that ("389a1 ratPoints(4) contains (-1,1)", List.exists (fn p => ptEqRat (p, ptQ (~1, 1))) rpts389);
      Expect.that ("389a1 ratPoints(4) contains (-3/4,7/8)",
        List.exists (fn p => ptEqRat (p, ptQRat (q (~3, 4), q (7, 8)))) rpts389);
      Expect.that ("389a1 ratPoints(4) contains (4,8)", List.exists (fn p => ptEqRat (p, ptQ (4, 8))) rpts389);
      Expect.that ("389a1 ratPoints(4) all on curve and height <= 4",
        List.all (fn p => Ell.isOnCurveCtx ratCtx (Ell.modelQ e389, p) andalso
          R.compare (naiveHeightQ p, R.fromInt 4) <> GREATER) rpts389);

      (* saturation *)
      Expect.eq IntInf.toString ("37a1 saturation(6*P) index = 6", z 6, fn () => sat37Idx);
      Expect.eq Int.toString ("37a1 saturation(6*P) 1 gen", 1, fn () => List.length sat37Gens);
      expectRealClose ("37a1 saturated gen height", prec, ~55,
        Ell.height prec (e37, hd sat37Gens), parseRealBall (prec, "0.051111408239968840235886"));

      Expect.eq IntInf.toString ("389a1 saturation(2*P1, 3*P2) index = 6", z 6, fn () => sat389Idx);
      Expect.eq Int.toString ("389a1 saturation 2 gens", 2, fn () => List.length sat389Gens);
      expectRealClose ("389a1 saturated regulator", prec, ~50, sat389Reg, exp389Reg);

      Expect.eq IntInf.toString ("65a2 saturation(2*P + T) index = 2", z 2, fn () => sat65Idx);
      Expect.eq Int.toString ("65a2 saturation 1 gen", 1, fn () => List.length sat65Gens);
      expectRealClose ("65a2 saturated gen height = h(1,2)", prec, ~50,
        Ell.height prec (e65a2, hd sat65Gens), Ell.height prec (e65a2, p65));

      (* generators *)
      Expect.eq Int.toString ("11a1 generators empty", 0, fn () => List.length gens11);
      expectRealClose ("11a1 generators reg = 1", prec, ~55, reg11, RB.one);
      Expect.eq Int.toString ("37a1 generators len = 1", 1, fn () => List.length gens37);
      expectRealClose ("37a1 generators reg", prec, ~55, reg37,
        parseRealBall (prec, "0.051111408239968840235886"));
      Expect.eq Int.toString ("389a1 generators len = 2", 2, fn () => List.length gens389);
      expectRealClose ("389a1 generators reg", prec, ~50, reg389, exp389Reg)
    end

  (* ======================================================================== *)
  (* 4. p-adic curves, Frobenius, s2, log, height, heightMatrix, regulator    *)
  (* ======================================================================== *)

  fun testPadicCurves () =
    let
      val p3 = z 3
      val f3 = Padic.makeField p3
      val p5 = z 5
      val f5 = Padic.makeField p5
      val p11 = z 11
      val f11 = Padic.makeField p11
      val p17 = z 17
      val f17 = Padic.makeField p17
      val prec = 6

      val e37 = Ell.initQ {model = modelQInts (0, 0, 1, ~1, 0), prec = 64}
      val e43 = Ell.initQ {model = modelQInts (0, 1, 1, 0, 0), prec = 64}
      val e389 = Ell.initQ {model = modelQInts (0, 1, 1, ~2, 0), prec = 64}

      fun toPadicW (f : Padic.field, w : R.t Ell.weierstrass, relPrec : int) : Padic.t Ell.weierstrass =
        {
          a1 = Padic.fromRat (f, #a1 w, relPrec),
          a2 = Padic.fromRat (f, #a2 w, relPrec),
          a3 = Padic.fromRat (f, #a3 w, relPrec),
          a4 = Padic.fromRat (f, #a4 w, relPrec),
          a6 = Padic.fromRat (f, #a6 w, relPrec)
        }

      (* initPadic on good reduction (389a1 / Q_5) and split multiplicative reduction (11a1 / Q_11) *)
      val w11 = modelQInts (0, ~1, 1, ~10, ~20)
      val _ = Ell.initPadic (f5, toPadicW (f5, Ell.modelQ e389, prec), prec)
      val _ = Ell.initPadic (f11, toPadicW (f11, w11, prec), prec)

      (* padicFrobenius on 37a1 (ap(5) = -2) and 389a1 (ap(5) = -3) *)
      val frob37 = Ell.padicFrobenius (e37, p5, prec)
      val frob389 = Ell.padicFrobenius (e389, p5, prec)
      fun matTrace (f : Padic.field, m : Padic.t vector vector) : Padic.t =
        Padic.add (f, Vector.sub (Vector.sub (m, 0), 0), Vector.sub (Vector.sub (m, 1), 1))
      fun matDet (f : Padic.field, m : Padic.t vector vector) : Padic.t =
        let
          val m00 = Vector.sub (Vector.sub (m, 0), 0)
          val m01 = Vector.sub (Vector.sub (m, 0), 1)
          val m10 = Vector.sub (Vector.sub (m, 1), 0)
          val m11 = Vector.sub (Vector.sub (m, 1), 1)
        in
          Padic.sub (f, Padic.mul (f, m00, m11), Padic.mul (f, m01, m10))
        end

      (* padicS2 on 389a1 at p=5: PARI 3 + 5 + 3*5^2 + 5^3 + 3*5^5 + O(5^6) *)
      val s2_389 = Ell.padicS2 (e389, p5, prec)
      val pariS2 = z (3 + 5 + 3*25 + 125 + 3*3125)

      (* padicLog on 389a1 at p=5 for Q1 = 9 * P1 (in formal group) *)
      val p389_1 = ptQ (0, 0)
      val p389_2 = ptQ (~1, 1)
      val q1 = Ell.mulCtx ratCtx (Ell.modelQ e389, p389_1, z 9)
      val q1x2 = Ell.mulCtx ratCtx (Ell.modelQ e389, q1, z 2)
      val plogQ1 = Ell.padicLog (e389, p5, prec, q1)
      val plogQ1x2 = Ell.padicLog (e389, p5, prec, q1x2)
      (* PARI: 4*5 + 4*5^2 + 3*5^3 + 2*5^4 + 2*5^5 + O(5^6) = 4*5 + 4*25 + 3*125 + 2*625 + 2*3125 *)
      val pariLogQ1 = z (4*5 + 4*25 + 3*125 + 2*625 + 2*3125)

      (* padicHeight, padicHeightMatrix, padicRegulator on 389a1 at p=5 *)
      val p1x2 = Ell.mulCtx ratCtx (Ell.modelQ e389, p389_1, z 2)
      val phP1 = Ell.padicHeight (e389, p5, prec, p389_1)
      val ph2P1 = Ell.padicHeight (e389, p5, prec, p1x2)
      val phP2 = Ell.padicHeight (e389, p5, prec, p389_2)
      val phMat = Ell.padicHeightMatrix (e389, p5, prec, [p389_1, p389_2])
      val pReg = Ell.padicRegulator (e389, p5, prec, [p389_1, p389_2])
      val phMatDet = matDet (f5, phMat)
      (* PARI Mazur-Tate cyclotomic height m[1] - s2 * m[2]:
         h(P1) = 2*5^3 + 3*5^4 + 4*5^5 + O(5^6)
         h(P2) = 3*5 + 2*5^2 + 5^4 + 5^5 + O(5^6)
         <P1,P2> = 3*5 + 5^2 + 5^3 + 5^4 + 2*5^5 + O(5^6)
         reg = 5^2 + 2*5^3 + 2*5^4 + 4*5^5 + O(5^6) *)
      val pariHpP1 = z (2*125 + 3*625 + 4*3125)
      val pariHpP2 = z (3*5 + 2*25 + 625 + 3125)
      val pariBilP1P2 = z (3*5 + 25 + 125 + 625 + 2*3125)
      val pariReg = z (25 + 2*125 + 2*625 + 4*3125)

      (* Regression cases: 37a1 p=5 prec=8, u=5 non-minimal, 43a1 p=3 prec=8 & 16, supersingular p=3 & p=17 *)
      val p37Pt = ptQ (0, 0)
      val s2_37_p5 = Ell.padicS2 (e37, p5, 8)
      val reg37_p5 = Ell.padicRegulator (e37, p5, 8, [p37Pt])
      val chU5 : R.t Ell.change = {u = R.fromInt 5, r = R.zero, s = R.zero, t = R.zero}
      val e37U5 = Ell.initQ {model = Ell.changeCurveCtx ratCtx (Ell.modelQ e37, chU5), prec = 64}
      val reg37U5_p5 = Ell.padicRegulator (e37U5, p5, 8, [p37Pt])
      val pari37S2_p5 = z (4 + 3*5 + 3*125 + 3*625 + 4*3125 + 3*15625)
      val pari37Reg_p5 = z (5 + 25 + 125 + 3*15625 + 4*78125)

      val p43Pt = ptQ (0, 0)
      val reg43_p3_8 = Ell.padicRegulator (e43, p3, 8, [p43Pt])
      val reg43_p3_16 = Ell.padicRegulator (e43, p3, 16, [p43Pt])
      fun pow3 k = IntInf.pow (z 3, k)
      val pari43Reg_8 = R.+ (q (2, 3), R.fromIntInf (z 2 * pow3 1 + z 2 * pow3 3 + z 2 * pow3 5))
      val pari43Reg_16 = R.+ (pari43Reg_8,
        R.fromIntInf (z 2 * pow3 8 + pow3 9 + z 2 * pow3 10 + pow3 11 + pow3 13 + z 2 * pow3 14))

      val reg37_p3_ss = Ell.padicRegulator (e37, p3, 6, [p37Pt])
      val reg37_p17_ss = Ell.padicRegulator (e37, p17, 6, [p37Pt])
      fun pow17 k = IntInf.pow (z 17, k)
      val pari37Reg_p17 = z 4 * pow17 1 + z 13 * pow17 2 + z 10 * pow17 3 + z 16 * pow17 4 + z 6 * pow17 5
    in
      Expect.eq Int.toString ("389a1 frob rows", 2, fn () => Vector.length frob389);
      Expect.eq Int.toString ("37a1 frob trace = ap(5) = -2", 0, fn () =>
        if padicMatchesRatMod (f5, matTrace (f5, frob37), R.fromInt ~2, prec) then 0 else 1);
      Expect.eq Int.toString ("37a1 frob det = 5", 0, fn () =>
        if padicMatchesRatMod (f5, matDet (f5, frob37), R.fromInt 5, prec) then 0 else 1);
      Expect.eq Int.toString ("389a1 frob trace = ap(5) = -3", 0, fn () =>
        if padicMatchesRatMod (f5, matTrace (f5, frob389), R.fromInt ~3, prec) then 0 else 1);
      Expect.eq Int.toString ("389a1 frob det = 5", 0, fn () =>
        if padicMatchesRatMod (f5, matDet (f5, frob389), R.fromInt 5, prec) then 0 else 1);

      Expect.that ("389a1 padicS2 matches PARI mod 5^6",
        padicMatchesRatMod (f5, s2_389, R.fromIntInf pariS2, prec));

      Expect.that ("389a1 padicLog(Q1) matches PARI mod 5^6",
        padicMatchesRatMod (f5, plogQ1, R.fromIntInf pariLogQ1, prec));
      Expect.that ("389a1 padicLog(2*Q1) = 2 * padicLog(Q1)",
        padicZeroEq (f5, Padic.sub (f5, plogQ1x2, Padic.mul (f5, Padic.fromInt (f5, z 2, prec + 2), plogQ1)), prec));

      Expect.that ("389a1 padicHeight(2*P1) = 4 * padicHeight(P1)",
        padicZeroEq (f5, Padic.sub (f5, ph2P1, Padic.mul (f5, Padic.fromInt (f5, z 4, prec + 2), phP1)), prec));
      Expect.that ("389a1 padicHeight(P1) matches PARI mod 5^6",
        padicMatchesRatMod (f5, phP1, R.fromIntInf pariHpP1, prec));
      Expect.that ("389a1 padicHeight(P2) matches PARI mod 5^6",
        padicMatchesRatMod (f5, phP2, R.fromIntInf pariHpP2, prec));

      Expect.eq Int.toString ("389a1 padicHeightMatrix size", 2, fn () => Vector.length phMat);
      Expect.that ("389a1 padicHeightMatrix symmetric",
        padicZeroEq (f5, Padic.sub (f5, Vector.sub (Vector.sub (phMat, 0), 1),
                                         Vector.sub (Vector.sub (phMat, 1), 0)), prec));
      Expect.that ("389a1 padicHeightMatrix(0,0) = padicHeight(P1)",
        padicZeroEq (f5, Padic.sub (f5, Vector.sub (Vector.sub (phMat, 0), 0), phP1), prec));
      Expect.that ("389a1 padicHeightMatrix(0,1) matches PARI mod 5^6",
        padicMatchesRatMod (f5, Vector.sub (Vector.sub (phMat, 0), 1), R.fromIntInf pariBilP1P2, prec));
      Expect.that ("389a1 padicRegulator = det(padicHeightMatrix)",
        padicZeroEq (f5, Padic.sub (f5, pReg, phMatDet), prec));
      Expect.that ("389a1 padicRegulator matches PARI mod 5^6",
        padicMatchesRatMod (f5, pReg, R.fromIntInf pariReg, prec));

      Expect.that ("37a1 padicS2 p=5 prec=8 matches PARI",
        padicMatchesRatMod (f5, s2_37_p5, R.fromIntInf pari37S2_p5, 8));
      Expect.that ("37a1 padicRegulator p=5 prec=8 matches PARI",
        padicMatchesRatMod (f5, reg37_p5, R.fromIntInf pari37Reg_p5, 8));
      Expect.that ("37a1 u=5 nonmin padicRegulator matches minimal mod 5^8",
        padicMatchesRatMod (f5, reg37U5_p5, R.fromIntInf pari37Reg_p5, 8));

      Expect.that ("43a1 padicRegulator p=3 prec=8 matches PARI mod 3^7",
        padicMatchesRatMod (f3, reg43_p3_8, pari43Reg_8, 7));
      Expect.that ("43a1 padicRegulator p=3 prec=16 matches PARI mod 3^15",
        padicMatchesRatMod (f3, reg43_p3_16, pari43Reg_16, 15));

      Expect.that ("37a1 supersingular padicRegulator p=3 matches PARI mod 3^6",
        padicMatchesRatMod (f3, reg37_p3_ss, R.fromInt 30, 6));
      Expect.that ("37a1 supersingular padicRegulator p=17 matches PARI mod 17^6",
        padicMatchesRatMod (f17, reg37_p17_ss, R.fromIntInf pari37Reg_p17, 6))
    end

  (* ======================================================================== *)
  (* 5. EllDb (embedded N <= 100 and external elldata) & domain/error checks  *)
  (* ======================================================================== *)

  fun testEllDbAndErrors () =
    let
      (* convertName / formatName *)
      val p11 = EllDb.convertName "11a1"
      val p37 = EllDb.convertName "37a1"
      val p389 = EllDb.convertName "389a1"
      val pBig = EllDb.convertName "1000ba2"

      (* Embedded N <= 100 tests using fallbackHook (no external elldata) *)
      val s11a1 = EllDb.searchByName (fallbackHook, "11a1")
      val s11a = EllDb.searchByName (fallbackHook, "11a")
      val s37 = EllDb.searchByConductor (fallbackHook, 37)
      val sNone = EllDb.searchByName (fallbackHook, "999999a1")

      (* Non-minimal transform of 11a1 for identify *)
      val w11 = modelQInts (0, ~1, 1, ~10, ~20)
      val ch11 : R.t Ell.change = {u = R.fromInt 2, r = R.fromInt 1, s = R.fromInt ~1, t = R.fromInt 3}
      val e11Twisted = Ell.initQ {model = Ell.changeCurveCtx ratCtx (w11, ch11), prec = 64}
      val id11Opt = EllDb.identify (fallbackHook, e11Twisted)

      val e37 = Ell.initQ {model = modelQInts (0, 0, 1, ~1, 0), prec = 64}
      val id37Opt = EllDb.identify (fallbackHook, e37)

      (* forEll on embedded N <= 100 *)
      val all11to37 = MathIter.fold (op ::) [] (EllDb.forEll (fallbackHook, 11, 37, false))
      val opt11to37 = MathIter.fold (op ::) [] (EllDb.forEll (fallbackHook, 11, 37, true))
      val emptyRange = MathIter.take (5, EllDb.forEll (fallbackHook, 50, 40, false))

      (* External elldata tests (real package including .gz, plus temp PARI elldata fixture) *)
      fun hasReadableEllData (cfg : MathData.config) : bool =
        MathData.hasPackage (cfg, MathData.EllData) andalso
        (not (List.null (EllDb.searchByName (SOME (MathTables.ellHook cfg), "389a1")))
         handle MathError.Error _ => false)

      fun testExternalEllData (cfg : MathData.config) : unit =
        let
          val h = SOME (MathTables.ellHook cfg)
          val s389 = EllDb.searchByName (h, "389a1")
          val s389Cond = EllDb.searchByConductor (h, 389)
          val e389 = Ell.initQ {model = modelQInts (0, 1, 1, ~2, 0), prec = 64}
          val id389 = EllDb.identify (h, e389)
          val opt388to390 = MathIter.fold (op ::) [] (EllDb.forEll (h, 388, 390, true))
          val (gens389Ext, _) = Ell.generators (h, e389)
        in
          Expect.eq Int.toString ("ext searchByName 389a1 len", 1, fn () => List.length s389);
          Expect.eq (fn s => s) ("ext searchByName 389a1 name", "389a1", fn () => #name (hd s389));
          Expect.eq Int.toString ("ext searchByConductor 389 >= 1", 1,
            fn () => if List.exists (fn e => #name e = "389a1") s389Cond then 1 else 0);
          Expect.that ("ext identify 389a1",
            case id389 of
              SOME (ent, _) => #name ent = "389a1"
            | NONE => false);
          Expect.that ("ext forEll 388..390 optimalOnly has 389a1",
            List.exists (fn e => #name e = "389a1") opt388to390 andalso
            List.all (fn e => #curveNum e = 1) opt388to390);
          Expect.eq Int.toString ("ext generators 389a1 len = 2", 2, fn () => List.length gens389Ext)
        end

      fun testTempExternalEllData () : unit =
        let
          val root = OS.FileSys.tmpName ()
          val () = (OS.FileSys.remove root handle OS.SysErr _ => ())
          val () = OS.FileSys.mkDir root
          val ellDir = OS.Path.concat (root, "elldata")
          val () = OS.FileSys.mkDir ellDir
          val ell0 = OS.Path.concat (ellDir, "ell0")
          val os = TextIO.openOut ell0
          val () = TextIO.output (os,
            "[[389,[\"389a1\",[0,1,1,-2,0],[[0,0],[1,0]]]],[571,[\"571a1\",[0,-1,1,-929,-10595],[]],[\"571b1\",[0,1,1,-4,2],[[1,0],[0,1]]]]]\n")
          val () = TextIO.closeOut os
          val tmpCfg : MathData.config = {dataDir = SOME root, budget = MathBudget.default}
          fun cleanup () =
            (OS.FileSys.remove ell0 handle OS.SysErr _ => ();
             OS.FileSys.rmDir ellDir handle OS.SysErr _ => ();
             OS.FileSys.rmDir root handle OS.SysErr _ => ())
        in
          (testExternalEllData tmpCfg;
           Expect.eq Int.toString ("tmp ext searchByConductor 571 len = 2", 2,
             fn () => List.length (EllDb.searchByConductor (SOME (MathTables.ellHook tmpCfg), 571)));
           cleanup ())
          handle ex => (cleanup (); raise ex)
        end

      (* Error check fixtures *)
      val e37_64 = Ell.initQ {model = modelQInts (0, 0, 1, ~1, 0), prec = 64}
      val e11_64 = Ell.initQ {model = w11, prec = 64}
      val offPt = ptQ (1, 1)
      val singC = modelCInts (0, 0, 0, 0, 0)
      val f5 = Padic.makeField (z 5)
      val singP : Padic.t Ell.weierstrass = {
        a1 = Padic.zero (f5, 4), a2 = Padic.zero (f5, 4), a3 = Padic.zero (f5, 4),
        a4 = Padic.zero (f5, 4), a6 = Padic.zero (f5, 4)
      }
    in
      Expect.eq Int.toString ("convertName 11a1 cond", 11, fn () => #conductor p11);
      Expect.eq Int.toString ("convertName 11a1 isoClass", 0, fn () => #isoClass p11);
      Expect.eq Int.toString ("convertName 11a1 curveNum", 1, fn () => #curveNum p11);
      Expect.eq (fn s => s) ("formatName 11a1", "11a1", fn () => EllDb.formatName p11);
      Expect.eq (fn s => s) ("formatName 37a1", "37a1", fn () => EllDb.formatName p37);
      Expect.eq (fn s => s) ("formatName 389a1", "389a1", fn () => EllDb.formatName p389);
      Expect.eq Int.toString ("convertName 1000ba2 isoClass = 26+26+0? ba=52", 52, fn () => #isoClass pBig);
      Expect.eq (fn s => s) ("formatName 1000ba2", "1000ba2", fn () => EllDb.formatName pBig);

      Expect.eq Int.toString ("embedded searchByName 11a1", 1, fn () => List.length s11a1);
      Expect.eq Int.toString ("embedded searchByName 11a", 3, fn () => List.length s11a);
      Expect.that ("embedded searchByConductor 37 includes 37a1",
        List.exists (fn e => #name e = "37a1") s37);
      Expect.eq Int.toString ("embedded searchByName missing", 0, fn () => List.length sNone);

      (case id11Opt of
         NONE => Expect.that ("embedded identify 11a1 twisted = SOME", false)
       | SOME (ent, ch) =>
           (Expect.eq (fn s => s) ("embedded identify 11a1 name", "11a1", fn () => #name ent);
            Expect.that ("embedded identify 11a1 change maps model",
              weierEqRat (Ell.changeCurveCtx ratCtx (Ell.modelQ e11Twisted, ch), #model ent))));
      Expect.that ("embedded identify 37a1",
        case id37Opt of SOME (ent, _) => #name ent = "37a1" andalso List.length (#generators ent) = 1 | NONE => false);

      Expect.that ("embedded forEll 11..37 non-empty and sorted",
        List.length all11to37 > List.length opt11to37 andalso
        List.exists (fn e => #name e = "11a2") all11to37 andalso
        not (List.exists (fn e => #name e = "11a2") opt11to37) andalso
        List.all (fn e => #curveNum e = 1) opt11to37);
      Expect.eq Int.toString ("forEll lo > hi empty", 0, fn () => List.length emptyRange);

      testTempExternalEllData ();
      if hasReadableEllData usrShareCfg then
        (testExternalEllData usrShareCfg;
         Expect.eq Int.toString ("usrShare .gz searchByName 1001a1 len = 1", 1,
           fn () => List.length (EllDb.searchByName (SOME (MathTables.ellHook usrShareCfg), "1001a1"))))
      else ();

      (* Domain / error checks *)
      expectAnyMathError ("err-initC-singular", [MathError.Singular, MathError.Domain],
        fn () => Ell.initC 64 singC);
      expectMathError ("err-ellJ-nonpos-im", MathError.Domain,
        fn () => Ell.ellJ 64 (CB.fromInt 1));
      expectAnyMathError ("err-taniyama-neg", [MathError.Domain, MathError.Precision],
        fn () => Ell.taniyama (e37_64, ~1));
      expectAnyMathError ("err-formalLog-neg", [MathError.Domain, MathError.Precision],
        fn () => Ell.formalLog (e37_64, ~1));
      expectAnyMathError ("err-height-offcurve", [MathError.Domain],
        fn () => Ell.height 64 (e37_64, offPt));
      expectAnyMathError ("err-bil-offcurve", [MathError.Domain],
        fn () => Ell.bil 64 (e37_64, offPt, ptQ (0, 0)));
      expectAnyMathError ("err-heegner-rank0", [MathError.Domain, MathError.Unsupported],
        fn () => Ell.heegner 64 e11_64);
      expectAnyMathError ("err-initPadic-singular", [MathError.Singular, MathError.Domain],
        fn () => Ell.initPadic (f5, singP, 6));
      expectAnyMathError ("err-padicFrobenius-notprime", [MathError.NotPrime, MathError.Domain],
        fn () => Ell.padicFrobenius (e37_64, z 4, 6));
      expectAnyMathError ("err-padicFrobenius-badprime", [MathError.Domain, MathError.Singular],
        fn () => Ell.padicFrobenius (e11_64, z 11, 6));
      expectAnyMathError ("err-convertName-empty", [MathError.Domain],
        fn () => EllDb.convertName "");
      expectAnyMathError ("err-convertName-bad", [MathError.Domain],
        fn () => EllDb.convertName "11A1");
      expectAnyMathError ("err-convertName-incomplete", [MathError.Domain],
        fn () => EllDb.convertName "11a");
      expectMathError ("err-convertName-zero-num", MathError.Domain,
        fn () => EllDb.convertName "11a0");
      expectMathError ("err-convertName-zero-cond", MathError.Domain,
        fn () => EllDb.convertName "0a1")
    end

  (* ======================================================================== *)
  (* Audit Regression Tests: Analytic, Heegner 4|N, 2-Descent, RatPoints, p-adic, EllDb *)
  (* ======================================================================== *)
  fun testAuditRegressionsArithDb () =
    let
      fun zi (s : string) : IntInf.int = Option.valOf (IntInf.fromString s)

      val e37 = Ell.initQ {model = modelQInts (0, 0, 1, ~1, 0), prec = 64}
      val e37C = Ell.initC 64 (modelCInts (0, 0, 1, ~1, 0))
      val e11 = Ell.initQ {model = modelQInts (0, ~1, 1, ~10, ~20), prec = 64}

      (* 1. eisNum high weight (k = 8, 10) & budget/precision guards *)
      val e8_37 = Ell.eisNum 64 (e37C, 8, false)
      val e10_37 = Ell.eisNum 64 (e37C, 10, false)

      (* 2. Heegner points when 4 | N (sqrtModPrimePow p = 2 fix) *)
      val e88 = Ell.initQ {model = modelQInts (0, 0, 0, ~4, 4), prec = 64}
      val e92 = Ell.initQ {model = modelQInts (0, 0, 0, ~1, 1), prec = 64}
      val hPt88 = Ell.heegner 64 e88
      val hPt92 = Ell.heegner 64 e92
      val h88Val = Ell.height 64 (e88, hPt88)
      val h92Val = Ell.height 64 (e92, hPt92)

      (* 3. 2-descent rank with rational 2-torsion (swapped isDual fix) *)
      val e65 = Ell.initQ {model = modelQInts (1, 0, 0, ~1, 0), prec = 64}
      val e96_2t = Ell.initQ {model = modelQInts (0, 1, 0, ~2, 0), prec = 64}
      val e256_2t = Ell.initQ {model = modelQInts (0, 0, 0, ~2, 0), prec = 64}
      val r65 = Ell.rank (Ell.rankInit e65, 2, [])
      val r96 = Ell.rank (Ell.rankInit e96_2t, 2, [])
      val r256 = Ell.rank (Ell.rankInit e256_2t, 2, [])

      (* 4. ratPoints on non-integral Weierstrass curve (non-square denominator x = +-1/2) *)
      val wRat : R.t Ell.weierstrass = {
        a1 = R.zero, a2 = R.zero, a3 = R.zero, a4 = q (1, 2), a6 = q (5, 8)
      }
      val eRat = Ell.initQ {model = wRat, prec = 64}
      val ptsRat = Ell.ratPoints (eRat, z 10)

      (* 5. padicLog at bad multiplicative primes (65a1 @ 5, 37a1 @ 37) *)
      val f5 = Padic.makeField (z 5)
      val f37 = Padic.makeField (z 37)
      val plog65_5 = Ell.padicLog (e65, z 5, 6, ptQ (~1, 1))
      val plog37_37 = Ell.padicLog (e37, z 37, 5, ptQ (0, 0))
      val emptyHMat = Ell.padicHeightMatrix (e37, z 5, 6, [])
      val emptyReg = Ell.padicRegulator (e37, z 5, 6, [])

      (* 6. EllDb overflow-safe parsing, forEll Int.maxInt, identify huge conductor *)
      val bigSmoothD = List.foldl IntInf.* (z ~1) (List.map z [3, 5, 7, 13, 17, 19, 23, 29, 31, 37])
      val eHugeCond = Ell.twist (e11, bigSmoothD)
    in
      (* eisNum high weight & error guards *)
      expectComplexClose ("37a1 eisNum k=8 ~ 2304", 64, ~40, e8_37, CB.fromInt 2304);
      expectComplexClose ("37a1 eisNum k=10 ~ 10368", 64, ~38, e10_37, CB.fromInt 10368);
      expectMathError ("err-eisNum-prec0", MathError.Precision,
        fn () => Ell.eisNum 0 (e37C, 4, false));
      expectMathError ("err-eisNum-budget", MathError.Budget,
        fn () => Ell.eisNum 64 (e37C, 502, false));
      expectMathError ("err-formalW-budget", MathError.Budget,
        fn () => Ell.formalW (e37, 2001));

      (* Heegner with 4 | N *)
      Expect.that ("88a1 heegner point on curve", Ell.isOnCurveCtx ratCtx (Ell.modelQ e88, hPt88));
      Expect.that ("88a1 heegner point non-torsion (h > 0.01)",
        RB.provablyGt (h88Val, RB.fromRational 64 (q (1, 100))));
      Expect.that ("92b1 heegner point on curve", Ell.isOnCurveCtx ratCtx (Ell.modelQ e92, hPt92));
      Expect.that ("92b1 heegner point non-torsion (h > 0.01)",
        RB.provablyGt (h92Val, RB.fromRational 64 (q (1, 100))));

      (* 2-descent with rational 2-torsion *)
      Expect.eq Int.toString ("65a1 rank lower = 1", 1, fn () => #lower r65);
      Expect.eq Int.toString ("65a1 rank upper = 1", 1, fn () => #upper r65);
      Expect.eq Int.toString ("y^2=x^3+x^2-2x rank lower = 0", 0, fn () => #lower r96);
      Expect.eq Int.toString ("y^2=x^3+x^2-2x rank upper = 0", 0, fn () => #upper r96);
      Expect.eq Int.toString ("y^2=x^3-2x rank lower = 1", 1, fn () => #lower r256);
      Expect.eq Int.toString ("y^2=x^3-2x rank upper = 1", 1, fn () => #upper r256);

      (* ratPoints on non-integral curve & twoCover degree check *)
      Expect.that ("non-integral ratPoints all on curve",
        List.all (fn pt => Ell.isOnCurveCtx ratCtx (wRat, pt)) ptsRat);
      Expect.that ("non-integral ratPoints finds (1/2, 1)",
        List.exists (fn pt => ptEqRat (pt, ptQRat (q (1, 2), R.one))) ptsRat);
      Expect.that ("non-integral ratPoints finds (-1/2, 1/2)",
        List.exists (fn pt => ptEqRat (pt, ptQRat (q (~1, 2), q (1, 2)))) ptsRat);
      Expect.that ("non-integral ratPoints finds (1/4, 7/8)",
        List.exists (fn pt => ptEqRat (pt, ptQRat (q (1, 4), q (7, 8)))) ptsRat);
      expectMathError ("err-ratPoints-budget", MathError.Budget,
        fn () => Ell.ratPoints (e37, z 1000001));
      expectMathError ("err-twoCover-deg2", MathError.Domain,
        fn () => Ell.twoCover (e37, intPoly [1, 1, 1]));
      expectMathError ("err-twoCover-deg5", MathError.Domain,
        fn () => Ell.twoCover (e37, intPoly [1, 0, 0, 0, 0, 1]));

      (* p-adic log at bad primes & empty/invalid argument guards *)
      Expect.that ("65a1 padicLog@5 at (-1,1) matches PARI mod 5^7",
        padicMatchesRatMod (f5, plog65_5, R.fromInt 31240, 7));
      Expect.that ("37a1 padicLog@37 at (0,0) matches PARI mod 37^6",
        padicMatchesRatMod (f37, plog37_37, R.fromIntInf (zi "2101052844"), 6));
      Expect.eq Int.toString ("padicHeightMatrix [] empty", 0, fn () => Vector.length emptyHMat);
      Expect.that ("padicRegulator [] = 1",
        padicMatchesRatMod (f5, emptyReg, R.one, 6));
      expectMathError ("err-padicLog-prec-budget", MathError.Budget,
        fn () => Ell.padicLog (e37, z 5, 201, ptQ (0, 0)));
      expectMathError ("err-padicLog-p-budget", MathError.Budget,
        fn () => Ell.padicLog (e37, z 2503, 4, ptQ (0, 0)));
      expectMathError ("err-padicHeight-badprime", MathError.Domain,
        fn () => Ell.padicHeight (e37, z 37, 4, ptQ (0, 0)));
      expectMathError ("err-padicHeightMatrix-empty-badprime", MathError.Domain,
        fn () => Ell.padicHeightMatrix (e37, z 4, 4, []));
      expectMathError ("err-padicRegulator-empty-badprime", MathError.Domain,
        fn () => Ell.padicRegulator (e37, z 4, 4, []));
      expectMathError ("err-l1-prec0", MathError.Precision,
        fn () => Ell.l1 0 (e37, 0));
      expectMathError ("err-analyticRank-prec0", MathError.Precision,
        fn () => Ell.analyticRank 0 (e37, NONE));
      expectMathError ("err-bil-prec0", MathError.Precision,
        fn () => Ell.bil 0 (e37, ptQ (0, 0), ptQ (0, 0)));

      (* EllDb overflow & boundary safety *)
      expectMathError ("err-convertName-iso-overflow", MathError.Domain,
        fn () => EllDb.convertName "11zzzzzzzzzzzzzz1");
      expectMathError ("err-convertName-cond-overflow", MathError.Domain,
        fn () => EllDb.convertName "99999999999999999999999a1");
      Expect.eq Int.toString ("searchByName cond-overflow = []", 0,
        fn () => List.length (EllDb.searchByName (NONE, "99999999999999999999999a1")));
      Expect.eq Int.toString ("searchByName iso-overflow = []", 0,
        fn () => List.length (EllDb.searchByName (NONE, "11zzzzzzzzzzzzzz")));
      (case Int.maxInt of
         SOME m =>
           Expect.eq Int.toString ("forEll maxInt..maxInt empty without overflow", 0,
             fn () => List.length (MathIter.take (5, EllDb.forEll (NONE, m, m, false))))
       | NONE => ());
      Expect.that ("identify huge conductor returns NONE without overflow",
        case EllDb.identify (NONE, eHugeCond) of NONE => true | SOME _ => false)
    end

  val tests =
    Test.describe "math/curve/ell_arith_db"
      [Test.it "complex-analytic-and-formal" testComplexAnalyticAndFormal,
       Test.it "heights-lseries-bsd-moddegree" testHeightsLSeriesBsdModDegree,
       Test.it "heegner-and-2descent" testHeegnerAndTwoDescent,
       Test.it "padic-curves-and-heights" testPadicCurves,
       Test.it "ell-db-and-errors" testEllDbAndErrors,
       Test.it "audit-regressions-arith-db" testAuditRegressionsArithDb]
end

structure EllArithDbTestMain =
  Main (struct val name = "math/curve/ell_arith_db" val tests = EllArithDbTest.tests end)
val () = EllArithDbTestMain.main ()
