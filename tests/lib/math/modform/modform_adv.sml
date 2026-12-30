(* libraries: test/unit rational math/algebra math/nt math/poly math/linalg math/realinf math/nf math/curve math/modform *)
(* M27 black-box acceptance tests for lib/math/modform Part 2: ModForm Advanced. *)

structure ModFormAdvTest =
struct
  structure R = Rational
  structure Z = IntInf
  structure IP = IntPoly
  structure RP = RatPoly
  structure RM = RatMat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure CE = ComplexElem
  structure ZS = ZnStar
  structure PF = PolyFactor
  structure LS = LSeries
  structure MF = ModForm

  fun z (n : int) : Z.int = Z.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun trivGroup (n : int) : ZS.group * ZS.dchar =
    let
      val g = ZS.init (z n)
    in
      (g, ZS.conreyChar (g, z 1))
    end

  fun conrey (n : int, m : int) : ZS.group * ZS.dchar =
    let
      val g = ZS.init (z n)
    in
      (g, ZS.conreyChar (g, z m))
    end

  fun mkParams (n : int, w : R.t, neb : ZS.group * ZS.dchar) : MF.params =
    {level = n, weight = w, nebentypus = neb}

  fun mkTrivParams (n : int, k : int) : MF.params =
    mkParams (n, R.fromInt k, trivGroup n)

  fun mkHalfParams (n : int, num : int) : MF.params =
    mkParams (n, q (num, 2), trivGroup n)

  fun parseRB (prec : int, s : string) : RB.t =
    case RB.fromString prec s of
      SOME b => b
    | NONE => raise Fail ("Bad RealBall literal: " ^ s)

  fun parseCB (prec : int, reStr : string, imStr : string) : CB.t =
    CB.rect (parseRB (prec, reStr), parseRB (prec, imStr))

  fun ratPolyAsRat (p : RP.t) : R.t option =
    if RP.isZero p then SOME R.zero
    else if RP.degree p = 0 then SOME (RP.coeff (p, 0))
    else NONE

  fun expectRatCoef (label : string, expected : R.t, p : RP.t) : unit =
    case ratPolyAsRat p of
      SOME r => Expect.eq R.toString (label, expected, fn () => r)
    | NONE => Expect.that (label ^ ": expected degree <= 0 RatPoly, got " ^ RP.toString ("y", p), false)

  fun expectIntCoefs (label : string, expected : int list, f : MF.form) : unit =
    let
      val n = List.length expected - 1
      val got = MF.coefs (f, n, NONE)
      fun checkIdx i =
        expectRatCoef (label ^ "[" ^ Int.toString i ^ "]",
          R.fromInt (List.nth (expected, i)),
          Vector.sub (got, i))
    in
      Expect.eq Int.toString (label ^ " len", List.length expected, fn () => Vector.length got);
      List.tabulate (List.length expected, checkIdx);
      ()
    end

  fun expectRatCoefs (label : string, expected : R.t list, f : MF.form) : unit =
    let
      val n = List.length expected - 1
      val got = MF.coefs (f, n, NONE)
      fun checkIdx i =
        expectRatCoef (label ^ "[" ^ Int.toString i ^ "]",
          List.nth (expected, i),
          Vector.sub (got, i))
    in
      Expect.eq Int.toString (label ^ " len", List.length expected, fn () => Vector.length got);
      List.tabulate (List.length expected, checkIdx);
      ()
    end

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

  fun expectComplexZero (label : string, prec : int, tolExp : int, actual : CB.t) : unit =
    expectComplexClose (label, prec, tolExp, actual, CB.zero)

  fun polyModEqZero (p : RP.t, modPoly : RP.t) : bool =
    let
      val (_, rem) = RP.divRem (p, modPoly)
    in
      RP.isZero rem
    end

  fun evalRatPolyAtPoly (polyCoeffs : R.t list, arg : RP.t) : RP.t =
    let
      fun loop ([], acc) = acc
        | loop (c :: cs, acc) = loop (cs, RP.add (RP.mul (acc, arg), RP.const c))
    in
      loop (polyCoeffs, RP.zero)
    end

  fun evalCBPoly (prec : int, p : CB.t PolyCtx.poly, xVal : CB.t) : CB.t =
    let
      val n = Vector.length p
      fun loop (k, acc) =
        if k < 0 then acc
        else loop (k - 1, CB.add prec (CB.mul prec (acc, xVal), Vector.sub (p, k)))
    in
      if n = 0 then CB.zero else loop (n - 1, CB.zero)
    end

  fun cbPolyCoeff (p : CB.t PolyCtx.poly, k : int) : CB.t =
    if k < 0 orelse k >= Vector.length p then CB.zero
    else Vector.sub (p, k)

  fun tryBlock (label : string, f : unit -> unit) : unit =
    f ()
    handle MathError.Error e => Expect.that (label ^ ": " ^ MathError.format e, false)
         | ex => Expect.that (label ^ ": raised " ^ exnMessage ex, false)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, ...} =>
      Expect.that (label, kind = expected)

  fun expectAnyError (label : string, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error _ => Expect.that (label, true)
         | R.DivByZero => Expect.that (label, true)

  fun mkSl2 (a : int, b : int, c : int, d : int) : Qfb.sl2 =
    {u00 = z a, u01 = z b, u10 = z c, u11 = z d}

  fun mobius (prec : int, a : int, b : int, c : int, d : int, tau : CB.t) : CB.t =
    let
      val num = CB.add prec (CB.mul prec (CB.fromInt a, tau), CB.fromInt b)
      val den = CB.add prec (CB.mul prec (CB.fromInt c, tau), CB.fromInt d)
    in
      CB.divide prec (num, den)
    end

  fun mkRatPoly (cs : R.t list) : RP.t = RP.fromCoeffs (Vector.fromList cs)
  fun mkIntPoly (cs : int list) : IP.t = IP.fromCoeffs (Vector.fromList (List.map z cs))

  (* ======================================================================== *)
  (* 1. Analytic eval, slashExpansion, and taylor                             *)
  (* ======================================================================== *)

  fun testAnalyticEvalSlashTaylor () =
    let
      val prec = 80
      val p1_4 = mkTrivParams (1, 4)
      val p1_6 = mkTrivParams (1, 6)
      val p1_12 = mkTrivParams (1, 12)
      val p11_2 = mkTrivParams (11, 2)
      val p7_3 = mkParams (7, R.fromInt 3, conrey (7, 6))
      val p4_12 = mkHalfParams (4, 1)

      val s4 = MF.init (p1_4, MF.FullSpace)
      val s6 = MF.init (p1_6, MF.FullSpace)
      val s12 = MF.init (p1_12, MF.NewCuspidal)
      val s11 = MF.init (p11_2, MF.NewCuspidal)
      val s7_3 = MF.init (p7_3, MF.NewCuspidal)
      val s4_12 = MF.init (p4_12, MF.FullSpace)

      val e4 = MF.ek 4
      val e6 = MF.ek 6
      val d = MF.delta ()
      val f11 = List.hd (MF.eigenBasis s11)
      val f7 = List.hd (MF.eigenBasis s7_3)
      val th = MF.theta NONE

      val tauI = CB.i
      val tauRho = CB.rect (RB.fromRational prec (q (~1, 2)),
        RB.mul2Exp (RB.sqrt prec (RB.fromInt 3), z ~1))
      val tau0 = CB.fromRationalPair prec (q (1, 10), q (4, 5))
      val dz = CB.fromRationalPair prec (q (1, 500), q (1, 1000))
      val tauPert = CB.add prec (tau0, dz)

      (* GP reference values at \p 38 *)
      val refE4I = parseCB (prec, "1.4557628922687093224624220035988692874", "0")
      val refE6Rho = parseCB (prec, "2.8815411007909456230708348069682397134", "0")
      val refDeltaI = parseCB (prec, "0.0017853698506421519043430549603422623106", "0")
      val refDeltaRho = parseCB (prec, "-0.0048051383770529482882598567093946813356", "0")
      val refDeltaTau0 = parseCB (prec,
        "0.0049691586004697812954151174790809045463",
        "0.0029401217784567832053618204001354097152")
      val refF11Tau0 = parseCB (prec,
        "0.0052817767742719504088359736030193979009",
        "0.0037745491826771076500659410336740158895")
      val refF7Tau0 = parseCB (prec,
        "0.0052683811245475231799600080279916884477",
        "0.0037338760037889026570957236544424398177")
      val refThI = parseCB (prec, "1.0037348854877390910476795950669538662", "0")
      val refThTau0 = parseCB (prec,
        "1.0106165974723870588749754002973069731",
        "0.0077134139242306862038161865210699463069")
    in
      tryBlock ("eval-points-and-modularity", fn () =>
        let
          val vE4I = MF.eval prec (s4, e4, tauI)
          val vE4Rho = MF.eval prec (s4, e4, tauRho)
          val vE6I = MF.eval prec (s6, e6, tauI)
          val vE6Rho = MF.eval prec (s6, e6, tauRho)
          val vDI = MF.eval prec (s12, d, tauI)
          val vDRho = MF.eval prec (s12, d, tauRho)
          val vDTau0 = MF.eval prec (s12, d, tau0)
          val vF11 = MF.eval prec (s11, f11, tau0)
          val vF7 = MF.eval prec (s7_3, f7, tau0)
          val vThI = MF.eval prec (s4_12, th, tauI)
          val vThTau0 = MF.eval prec (s4_12, th, tau0)

          (* Modular transformation checks *)
          val tauS = mobius (prec, 0, ~1, 1, 0, tau0)
          val dAtS = MF.eval prec (s12, d, tauS)
          val dExpectedS = CB.mul prec (CB.powInt prec (tau0, z 12), vDTau0)

          val gamma11 = mobius (prec, 1, 1, 11, 12, tau0)
          val f11AtG = MF.eval prec (s11, f11, gamma11)
          val aut11 = CB.powInt prec (CB.add prec (CB.mul prec (CB.fromInt 11, tau0), CB.fromInt 12), z 2)
          val f11ExpectedG = CB.mul prec (aut11, vF11)

          (* Weight 3 with chi = (-7/.): gamma = [3,2;7,5], d = 5, chi(5) = -1 *)
          val gamma7 = mobius (prec, 3, 2, 7, 5, tau0)
          val f7AtG = MF.eval prec (s7_3, f7, gamma7)
          val aut7 = CB.powInt prec (CB.add prec (CB.mul prec (CB.fromInt 7, tau0), CB.fromInt 5), z 3)
          val f7ExpectedG = CB.neg (CB.mul prec (aut7, vF7))

          (* Half-integral weight modularity on Gamma_0(4): gamma = [1,1;4,5], d = 5 = 1 mod 4 *)
          val gamma4 = mobius (prec, 1, 1, 4, 5, tau0)
          val thAtG = MF.eval prec (s4_12, th, gamma4)
          val factor4 = CB.sqrt prec (CB.add prec (CB.mul prec (CB.fromInt 4, tau0), CB.fromInt 5))
          val thExpectedG = CB.mul prec (factor4, vThTau0)
        in
          expectComplexClose ("eval E4(i)", prec, ~50, vE4I, refE4I);
          expectComplexZero ("eval E4(rho) = 0", prec, ~50, vE4Rho);
          expectComplexZero ("eval E6(i) = 0", prec, ~50, vE6I);
          expectComplexClose ("eval E6(rho)", prec, ~50, vE6Rho, refE6Rho);
          expectComplexClose ("eval Delta(i)", prec, ~50, vDI, refDeltaI);
          expectComplexClose ("eval Delta(rho)", prec, ~50, vDRho, refDeltaRho);
          expectComplexClose ("eval Delta(0.1+0.8i)", prec, ~50, vDTau0, refDeltaTau0);
          expectComplexClose ("eval f11(0.1+0.8i)", prec, ~50, vF11, refF11Tau0);
          expectComplexClose ("eval f7(0.1+0.8i)", prec, ~50, vF7, refF7Tau0);
          expectComplexClose ("eval Theta(i)", prec, ~50, vThI, refThI);
          expectComplexClose ("eval Theta(0.1+0.8i)", prec, ~50, vThTau0, refThTau0);
          expectComplexClose ("Delta modularity S", prec, ~48, dAtS, dExpectedS);
          expectComplexClose ("f11 modularity [1,1;11,12]", prec, ~48, f11AtG, f11ExpectedG);
          expectComplexClose ("f7 modularity [3,2;7,5] with chi(5)=-1", prec, ~48, f7AtG, f7ExpectedG);
          expectComplexClose ("Theta modularity [1,1;4,5]", prec, ~48, thAtG, thExpectedG)
        end);

      tryBlock ("slashExpansion-cusps", fn () =>
        let
          val matS = mkSl2 (0, ~1, 1, 0)
          val mat11 = mkSl2 (1, 0, 1, 1)
          val mat12 = mkSl2 (1, 0, 2, 1)
          val slD = MF.slashExpansion (s12, d, matS, 6)
          val slE4 = MF.slashExpansion (s4, e4, matS, 4)
          val slF11S = MF.slashExpansion (s11, f11, matS, 6)
          val slF11C = MF.slashExpansion (s11, f11, mat11, 5)
          val slThS = MF.slashExpansion (s4_12, th, matS, 5)
          val slThC = MF.slashExpansion (s4_12, th, mat12, 5)

          val expDS = [0, 1, ~24, 252, ~1472, 4830, ~6048]
          val expE4S = [1, 240, 2160, 6720, 17520]
          val expF11S = [q (0, 1), q (~1, 11), q (2, 11), q (1, 11), q (~2, 11), q (~1, 11), q (~2, 11)]
          val expF11C = [
            CB.zero,
            parseCB (prec, "-0.076477593893743742623801058992669792501",
                           "-0.049149165223236143827966904938062881403"),
            parseCB (prec, "0.075530002363979350096231663496295127913",
                           "0.16538763551900334025667552419618699274"),
            parseCB (prec, "-0.012937712570298649131253878965124515345",
                           "0.089983767443721157488735639797883526125"),
            parseCB (prec, "0.11906558799005182982853183135750791876",
                           "-0.13740901351895605159527924435860807640"),
            parseCB (prec, "0.087226633964954308171851641551484336278",
                           "-0.025612050621948154337401628667874263549")
          ]
          val expThS = [
            CB.fromRationalPair prec (q (1, 2), q (~1, 2)),
            CB.fromRationalPair prec (R.one, R.fromInt ~1),
            CB.zero,
            CB.zero,
            CB.fromRationalPair prec (R.one, R.fromInt ~1),
            CB.zero
          ]
          val expThC = [2, 0, 2, 0, 0, 0]
        in
          Expect.that ("slashExpansion Delta S len >= 7", Vector.length slD >= 7);
          List.tabulate (7, fn i =>
            expectComplexClose ("slashExpansion Delta S[" ^ Int.toString i ^ "]",
              prec, ~45, Vector.sub (slD, i), CB.fromInt (List.nth (expDS, i))));
          List.tabulate (5, fn i =>
            expectComplexClose ("slashExpansion E4 S[" ^ Int.toString i ^ "]",
              prec, ~45, Vector.sub (slE4, i), CB.fromInt (List.nth (expE4S, i))));
          List.tabulate (7, fn i =>
            expectComplexClose ("slashExpansion f11 S[" ^ Int.toString i ^ "]",
              prec, ~45, Vector.sub (slF11S, i), CB.fromRational prec (List.nth (expF11S, i))));
          List.tabulate (6, fn i =>
            expectComplexClose ("slashExpansion f11 [1,0;1,1][" ^ Int.toString i ^ "]",
              prec, ~45, Vector.sub (slF11C, i), List.nth (expF11C, i)));
          List.tabulate (6, fn i =>
            expectComplexClose ("slashExpansion Theta S[" ^ Int.toString i ^ "]",
              prec, ~45, Vector.sub (slThS, i), List.nth (expThS, i)));
          List.tabulate (6, fn i =>
            expectComplexClose ("slashExpansion Theta [1,0;2,1][" ^ Int.toString i ^ "]",
              prec, ~45, Vector.sub (slThC, i), CB.fromInt (List.nth (expThC, i))));
          ()
        end);

      tryBlock ("taylor-consistency", fn () =>
        let
          val ord = 8
          val tD = MF.taylor prec (d, tau0, ord)
          val tE4 = MF.taylor prec (e4, tauI, ord)
          val tF11 = MF.taylor prec (f11, tau0, ord)

          fun evalTaylorStd (coeffs : CB.t vector, h : CB.t) : CB.t =
            let
              val n = Vector.length coeffs
              fun loop (k, acc) =
                if k < 0 then acc
                else loop (k - 1, CB.add prec (CB.mul prec (acc, h), Vector.sub (coeffs, k)))
            in
              loop (n - 1, CB.zero)
            end

          val vDPert = MF.eval prec (s12, d, tauPert)
          val vF11Pert = MF.eval prec (s11, f11, tauPert)
          val vE4Pert = MF.eval prec (s4, e4, CB.add prec (tauI, dz))
        in
          Expect.eq Int.toString ("taylor Delta len", ord + 1, fn () => Vector.length tD);
          Expect.eq Int.toString ("taylor E4 len", ord + 1, fn () => Vector.length tE4);
          expectComplexClose ("taylor Delta[0] = Delta(tau0)", prec, ~50, Vector.sub (tD, 0), refDeltaTau0);
          expectComplexClose ("taylor E4(i)[0] = E4(i)", prec, ~50, Vector.sub (tE4, 0), refE4I);
          expectComplexClose ("taylor f11[0] = f11(tau0)", prec, ~50, Vector.sub (tF11, 0), refF11Tau0);
          expectComplexClose ("taylor Delta(tau0 + dz) = eval(tau0 + dz)",
            prec, ~40, evalTaylorStd (tD, dz), vDPert);
          expectComplexClose ("taylor E4(i + dz) = eval(i + dz)",
            prec, ~40, evalTaylorStd (tE4, dz), vE4Pert);
          expectComplexClose ("taylor f11(tau0 + dz) = eval(tau0 + dz)",
            prec, ~40, evalTaylorStd (tF11, dz), vF11Pert)
        end)
    end

  (* ======================================================================== *)
  (* 2. Modular symbols, period polynomials, Petersson inner product, Manin   *)
  (* ======================================================================== *)

  fun testSymbolsPeriodsPeterssonManin () =
    let
      val prec = 80
      val s12 = MF.init (mkTrivParams (1, 12), MF.NewCuspidal)
      val s11 = MF.init (mkTrivParams (11, 2), MF.NewCuspidal)
      val s37 = MF.init (mkTrivParams (37, 2), MF.NewCuspidal)
      val s13_3 = MF.init (mkParams (13, R.fromInt 3, conrey (13, 5)), MF.Cuspidal)

      val d = MF.delta ()
      val f11 = List.hd (MF.eigenBasis s11)
      val eb37 = MF.eigenBasis s37
      val f37a = List.nth (eb37, 0)
      val f37b = List.nth (eb37, 1)
      val b13 = MF.basis s13_3

      val symD = MF.symbol (s12, d)
      val sym11 = MF.symbol (s11, f11)
      val sym37a = MF.symbol (s37, f37a)
      val sym37b = MF.symbol (s37, f37b)
      val sym13_0 = MF.symbol (s13_3, List.nth (b13, 0))
      val sym13_1 = MF.symbol (s13_3, List.nth (b13, 1))
    in
      tryBlock ("symbolEval-additivity-and-hecke", fn () =>
        let
          val c0 = SOME R.zero
          val cHalf = SOME (q (1, 2))
          val cThird = SOME (q (1, 3))
          val cTwoThird = SOME (q (2, 3))
          val cInf = NONE

          val s11_0_inf = MF.symbolEval prec (sym11, c0, cInf)
          val s11_0_half = MF.symbolEval prec (sym11, c0, cHalf)
          val s11_half_inf = MF.symbolEval prec (sym11, cHalf, cInf)
          val s11_0_third = MF.symbolEval prec (sym11, c0, cThird)
          val s11_third_inf = MF.symbolEval prec (sym11, cThird, cInf)
          val s11_twothird_inf = MF.symbolEval prec (sym11, cTwoThird, cInf)

          val sD_0_inf = MF.symbolEval prec (symD, c0, cInf)
          val sD_0_half = MF.symbolEval prec (symD, c0, cHalf)
          val sD_half_inf = MF.symbolEval prec (symD, cHalf, cInf)

          (* T_2(f11) = -2*f11, T_3(f11) = -1*f11 on symbol [0, oo] *)
          val t2Sum = CB.add prec (s11_0_inf, CB.add prec (s11_half_inf, s11_0_inf))
          val t3Sum = CB.add prec (s11_0_inf,
            CB.add prec (s11_third_inf, CB.add prec (s11_twothird_inf, s11_0_inf)))

          val ref11_0_inf = parseCB (prec, "0", "0.040400186918863279214419198537327720301")
          val ref11_third_inf = parseCB (prec,
            "-0.23217787565035748556871976847827031974",
            "-0.060600280378294918821628797805991580451")
        in
          expectComplexClose ("f11 symbolEval(0, oo)", prec, ~48, s11_0_inf, ref11_0_inf);
          expectComplexClose ("f11 symbolEval(1/3, oo)", prec, ~48, s11_third_inf, ref11_third_inf);
          expectComplexClose ("f11 symbol additivity (0,1/2)+(1/2,oo)=(0,oo)",
            prec, ~48, CB.add prec (s11_0_half, s11_half_inf), s11_0_inf);
          expectComplexClose ("f11 symbol additivity (0,1/3)+(1/3,oo)=(0,oo)",
            prec, ~48, CB.add prec (s11_0_third, s11_third_inf), s11_0_inf);
          expectComplexClose ("Delta symbol additivity (0,1/2)+(1/2,oo)=(0,oo)",
            prec, ~48, CB.add prec (sD_0_half, sD_half_inf), sD_0_inf);
          expectComplexClose ("f11 symbol T_2 equivariance",
            prec, ~48, t2Sum, CB.mul prec (CB.fromInt ~2, s11_0_inf));
          expectComplexClose ("f11 symbol T_3 equivariance",
            prec, ~48, t3Sum, CB.neg s11_0_inf)
        end);

      tryBlock ("periodPol-and-periodPolBasis", fn () =>
        let
          val b4 = MF.periodPolBasis (4, NONE)
          val b6 = MF.periodPolBasis (6, NONE)
          val b8 = MF.periodPolBasis (8, NONE)
          val b12All = MF.periodPolBasis (12, NONE)
          val b12Even = MF.periodPolBasis (12, SOME 1)
          val b12Odd = MF.periodPolBasis (12, SOME ~1)

          val expB6 = mkRatPoly [R.fromInt ~1, R.zero, R.zero, R.zero, R.one]
          val expB8 = mkRatPoly [R.fromInt ~1, R.zero, R.zero, R.zero, R.zero, R.zero, R.one]
          val expB12E1 = mkRatPoly [R.zero, R.zero, R.fromInt ~1, R.zero, R.fromInt 3,
                                    R.zero, R.fromInt ~3, R.zero, R.one]
          val expB12E2 = mkRatPoly [R.fromInt ~1, R.zero, R.zero, R.zero, R.zero, R.zero,
                                    R.zero, R.zero, R.zero, R.zero, R.one]
          val expB12O = mkRatPoly [R.zero, R.fromInt 4, R.zero, R.fromInt ~25, R.zero, R.fromInt 42,
                                   R.zero, R.fromInt ~25, R.zero, R.fromInt 4]

          val ppAll = MF.periodPol prec (symD, NONE)
          val ppEven = MF.periodPol prec (symD, SOME 1)
          val ppOdd = MF.periodPol prec (symD, SOME ~1)

          val x0 = CB.fromRationalPair prec (q (3, 5), q (2, 7))
          val negX0 = CB.neg x0
          val invNegX0 = CB.neg (CB.inv prec x0)
          val u1 = CB.sub prec (CB.one, CB.inv prec x0)
          val u2 = CB.neg (CB.inv prec (CB.sub prec (x0, CB.one)))

          val pVal = evalCBPoly (prec, ppAll, x0)
          val pEvenVal = evalCBPoly (prec, ppEven, x0)
          val pEvenNegVal = evalCBPoly (prec, ppEven, negX0)
          val pOddVal = evalCBPoly (prec, ppOdd, x0)
          val pOddNegVal = evalCBPoly (prec, ppOdd, negX0)

          (* Eichler-Shimura relations for weight 12 (w-2 = 10):
             (1 + S)|P = P(X) + X^10 P(-1/X) = 0
             (1 + U + U^2)|P = P(X) + X^10 P(1 - 1/X) + (X-1)^10 P(-1/(X-1)) = 0 *)
          val esS = CB.add prec (pVal,
            CB.mul prec (CB.powInt prec (x0, z 10), evalCBPoly (prec, ppAll, invNegX0)))
          val esU = CB.add prec (pVal,
            CB.add prec (
              CB.mul prec (CB.powInt prec (x0, z 10), evalCBPoly (prec, ppAll, u1)),
              CB.mul prec (CB.powInt prec (CB.sub prec (x0, CB.one), z 10),
                           evalCBPoly (prec, ppAll, u2))))

          (* Exact ratio check on Delta odd and even period polynomials *)
          val c1Odd = cbPolyCoeff (ppOdd, 1)
          val c3Odd = cbPolyCoeff (ppOdd, 3)
          val c5Odd = cbPolyCoeff (ppOdd, 5)
          val c0Even = cbPolyCoeff (ppEven, 0)
          val c2Even = cbPolyCoeff (ppEven, 2)
          val c4Even = cbPolyCoeff (ppEven, 4)

          val refC0 = parseCB (prec, "0", "-0.0059589649895782378538355644158109773247")
          val refC1 = parseCB (prec, "0.037077104649480652945032138729501143624", "0")
          val refC5 = parseCB (prec, "0.38930959881954685592283745665976200805", "0")
        in
          Expect.eq Int.toString ("periodPolBasis(4) len", 0, fn () => List.length b4);
          Expect.eq Int.toString ("periodPolBasis(6) len", 1, fn () => List.length b6);
          Expect.that ("periodPolBasis(6)[0] = x^4 - 1", List.hd b6 = expB6);
          Expect.eq Int.toString ("periodPolBasis(8) len", 1, fn () => List.length b8);
          Expect.that ("periodPolBasis(8)[0] = x^6 - 1", List.hd b8 = expB8);
          Expect.eq Int.toString ("periodPolBasis(12, NONE) len", 3, fn () => List.length b12All);
          Expect.eq Int.toString ("periodPolBasis(12, 1) len", 2, fn () => List.length b12Even);
          Expect.eq Int.toString ("periodPolBasis(12, -1) len", 1, fn () => List.length b12Odd);
          Expect.that ("periodPolBasis(12, -1)[0]", List.hd b12Odd = expB12O);
          Expect.that ("periodPolBasis(12, 1) contains x^8-3x^6+3x^4-x^2 and x^10-1",
            List.exists (fn p => p = expB12E1) b12Even andalso
            List.exists (fn p => p = expB12E2) b12Even);

          expectComplexClose ("Delta periodPol = P+ + P-", prec, ~48,
            pVal, CB.add prec (pEvenVal, pOddVal));
          expectComplexClose ("Delta periodPol+ even symmetry", prec, ~48, pEvenNegVal, pEvenVal);
          expectComplexClose ("Delta periodPol- odd antisymmetry", prec, ~48, pOddNegVal, CB.neg pOddVal);
          expectComplexZero ("Delta periodPol S-relation", prec, ~45, esS);
          expectComplexZero ("Delta periodPol U-relation", prec, ~45, esU);

          expectComplexClose ("Delta periodPol coeff 0", prec, ~48, c0Even, refC0);
          expectComplexClose ("Delta periodPol coeff 1", prec, ~48, c1Odd, refC1);
          expectComplexClose ("Delta periodPol coeff 5", prec, ~48, c5Odd, refC5);
          (* Exact ratios: c3/c1 = -25/4, c5/c1 = 42/4 = 21/2 *)
          expectComplexClose ("Delta odd ratio c3/c1 = -25/4", prec, ~48,
            CB.divide prec (c3Odd, c1Odd), CB.fromRational prec (q (~25, 4)));
          expectComplexClose ("Delta odd ratio c5/c1 = 21/2", prec, ~48,
            CB.divide prec (c5Odd, c1Odd), CB.fromRational prec (q (21, 2)));
          (* Exact ratios in P+: c2/c0 = -691/36, c4/c0 = 2073/36 = 691/12 *)
          expectComplexClose ("Delta even ratio c2/c0 = -691/36", prec, ~48,
            CB.divide prec (c2Even, c0Even), CB.fromRational prec (q (~691, 36)));
          expectComplexClose ("Delta even ratio c4/c0 = 691/12", prec, ~48,
            CB.divide prec (c4Even, c0Even), CB.fromRational prec (q (691, 12)))
        end);

      tryBlock ("petersson-and-manin", fn () =>
        let
          val pDD = MF.petersson prec (symD, symD)
          val p11 = MF.petersson prec (sym11, sym11)
          val p37aa = MF.petersson prec (sym37a, sym37a)
          val p37bb = MF.petersson prec (sym37b, sym37b)
          val p37ab = MF.petersson prec (sym37a, sym37b)
          val p13_01 = MF.petersson prec (sym13_0, sym13_1)
          val p13_10 = MF.petersson prec (sym13_1, sym13_0)

          val (omDPlus, omDMinus) = MF.manin prec symD
          val (om11Plus, om11Minus) = MF.manin prec sym11

          val e11C = Ell.initC prec {
            a1 = CB.zero, a2 = CB.fromInt ~1, a3 = CB.one,
            a4 = CB.fromInt ~10, a6 = CB.fromInt ~20
          }
          val ellP11 = Ell.periods prec e11C
          val twoPi = CB.fromRealBall (RC.tau prec)
          val om1Re = #omega1 ellP11
          val om2Im = CB.fromRealBall (RB.abs (CB.im (#omega2 ellP11)))

          val refPDD = parseCB (prec, "1.0353620568043209223478168122251645932e-6", "0")
          val refP11 = parseCB (prec, "0.0039083456561245989852473854813821138618", "0")
          val refP37a = parseCB (prec, "0.0025651355843404394223114589451469276412", "0")
          val refP37b = parseCB (prec, "0.0097830038818604223756588381220015323363", "0")
          val refP13_01 = parseCB (prec,
            "4.4352751099827088575605396458661005538e-5",
            "-4.4352751099827088575605396458661005536e-5")
          val refOmDPlus = parseCB (prec, "0.018538552324740326472516069364750571812", "0")
          val refOmDMinus = parseCB (prec, "0", "-0.00033105361053212432521308691198949874026")
          val refOm11Plus = parseCB (prec, "0.46435575130071497113743953695654063948", "0")
          val refOm11Minus = parseCB (prec, "0", "-0.040400186918863279214419198537327720301")

          val ratio11Plus = CB.divide prec (CB.mul prec (twoPi, om11Plus), om2Im)
          val ratio11Minus = CB.divide prec (CB.mul prec (twoPi, CB.divI om11Minus), om1Re)
          val ratio11Pet = CB.divide prec
            (CB.fromRealBall (CB.im (CB.mul prec (om11Plus, CB.conj om11Minus))), p11)
          val ratioDPet = CB.divide prec
            (CB.fromRealBall (CB.im (CB.mul prec (omDPlus, CB.conj omDMinus))), pDD)
        in
          expectComplexClose ("petersson <Delta, Delta>", prec, ~50, pDD, refPDD);
          expectComplexClose ("petersson <f11, f11>", prec, ~50, p11, refP11);
          expectComplexClose ("petersson <f37a, f37a>", prec, ~48, p37aa, refP37a);
          expectComplexClose ("petersson <f37b, f37b>", prec, ~48, p37bb, refP37b);
          expectComplexZero ("petersson <f37a, f37b> = 0", prec, ~48, p37ab);
          expectComplexClose ("petersson S_3(13,chi5) <b0, b1>", prec, ~48, p13_01, refP13_01);
          expectComplexClose ("petersson Hermitian <b0, b1> = conj(<b1, b0>)",
            prec, ~48, p13_01, CB.conj p13_10);

          expectComplexClose ("manin Delta omega+", prec, ~48, omDPlus, refOmDPlus);
          expectComplexClose ("manin Delta omega-", prec, ~48, omDMinus, refOmDMinus);
          expectComplexClose ("manin f11 omega+", prec, ~48, om11Plus, refOm11Plus);
          expectComplexClose ("manin f11 omega-", prec, ~48, om11Minus, refOm11Minus);
          expectComplexClose ("manin f11 vs Ell.periods: 2*pi*om+ / |Im(om2)| = 2",
            prec, ~45, CB.fromRealBall (CB.abs prec ratio11Plus), CB.fromInt 2);
          expectComplexClose ("manin f11 vs Ell.periods: |2*pi*(-i*om-) / om1| = 1/5",
            prec, ~45, CB.fromRealBall (CB.abs prec ratio11Minus), CB.fromRational prec (q (1, 5)));
          expectComplexClose ("manin f11 Im(om+ conj(om-)) / <f11,f11> = 24/5",
            prec, ~45, CB.fromRealBall (CB.abs prec ratio11Pet), CB.fromRational prec (q (24, 5)));
          expectComplexClose ("manin Delta Im(om+ conj(om-)) / <D,D> = 4096/691",
            prec, ~45, CB.fromRealBall (CB.abs prec ratioDPet), CB.fromRational prec (q (4096, 691)))
        end)
    end

  (* ======================================================================== *)
  (* 3. Serre derivative derivE2 and Rankin-Cohen bracket                     *)
  (* ======================================================================== *)

  fun testDerivE2AndBracket () =
    let
      val e4 = MF.ek 4
      val e6 = MF.ek 6
      val d = MF.delta ()
      val th = MF.theta NONE
      val f11 = List.hd (MF.eigenBasis (MF.init (mkTrivParams (11, 2), MF.NewCuspidal)))
    in
      tryBlock ("derivE2", fn () =>
        let
          val dE4 = MF.derivE2 (e4, 1)
          val dE6 = MF.derivE2 (e6, 1)
          val dD1 = MF.derivE2 (d, 1)
          val dE4_2 = MF.derivE2 (e4, 2)
          val dF11 = MF.derivE2 (f11, 1)
          val (dD1Params, _) = MF.params dD1
          val (dF11Params, _) = MF.params dF11
        in
          Expect.that ("derivE2(E4, 1) = -1/3 * E6",
            MF.isEqual (dE4, MF.linear ([e6], [q (~1, 3)])));
          Expect.that ("derivE2(E6, 1) = -1/2 * E4^2",
            MF.isEqual (dE6, MF.linear ([MF.pow (e4, 2)], [q (~1, 2)])));
          Expect.that ("derivE2(E4, 2) = 1/6 * E4^2",
            MF.isEqual (dE4_2, MF.linear ([MF.pow (e4, 2)], [q (1, 6)])));
          Expect.that ("derivE2(Delta, 0) = Delta",
            MF.isEqual (MF.derivE2 (d, 0), d));
          Expect.that ("derivE2(Delta, 1) weight = 14", #weight dD1Params = R.fromInt 14);
          expectIntCoefs ("derivE2(Delta, 1) = 0 (dim S_14 = 0)", [0, 0, 0, 0, 0], dD1);
          Expect.that ("derivE2(f11, 1) weight = 4", #weight dF11Params = R.fromInt 4);
          Expect.eq Int.toString ("derivE2(f11, 1) level = 11", 11, fn () => #level dF11Params);
          expectRatCoefs ("derivE2(f11, 1)(0..6)",
            [R.zero, q (5, 6), q (1, 3), q (7, 6), q (~13, 3), q (~19, 6), q (~25, 3)],
            dF11)
        end);

      tryBlock ("bracket", fn () =>
        let
          val bE4E4_0 = MF.bracket (e4, e4, 0)
          val bE4E6_1 = MF.bracket (e4, e6, 1)
          val bE4E6_2 = MF.bracket (e4, e6, 2)
          val bThTh_0 = MF.bracket (th, th, 0)
          val bThTh_1 = MF.bracket (th, th, 1)
          val bThE4_1 = MF.bracket (th, e4, 1)
          val (bThE4Params, _) = MF.params bThE4_1
        in
          Expect.that ("[E4, E4]_0 = E4^2", MF.isEqual (bE4E4_0, MF.pow (e4, 2)));
          Expect.that ("[E4, E6]_1 = 3456 * Delta",
            MF.isEqual (bE4E6_1, MF.linear ([d], [R.fromInt 3456])));
          expectIntCoefs ("[E4, E6]_2 = 0 (dim S_14 = 0)", [0, 0, 0, 0, 0], bE4E6_2);
          Expect.that ("[Theta, Theta]_0 = Theta^2", MF.isEqual (bThTh_0, MF.mul (th, th)));
          expectIntCoefs ("[Theta, Theta]_1 = 0", [0, 0, 0, 0, 0], bThTh_1);
          Expect.that ("[Theta, E4]_1 weight = 13/2", #weight bThE4Params = q (13, 2));
          expectIntCoefs ("[Theta, E4]_1(0..8)",
            [0, ~112, ~480, 2880, ~1408, 1920, ~25920, 26880, 11520], bThE4_1)
        end)
    end

  (* ======================================================================== *)
  (* 4. Half-integral weight Kohnen plus-space & Shimura lifts                *)
  (* ======================================================================== *)

  fun testKohnenAndShimura () =
    let
      val s52_12 = MF.init (mkHalfParams (12, 5), MF.Cuspidal)
      val s52_20 = MF.init (mkHalfParams (20, 5), MF.Cuspidal)
      val s52_28 = MF.init (mkHalfParams (28, 5), MF.Cuspidal)
      val s52_44 = MF.init (mkHalfParams (44, 5), MF.Cuspidal)
      val s32_44 = MF.init (mkHalfParams (44, 3), MF.Cuspidal)

      val s4_5 = MF.init (mkTrivParams (5, 4), MF.NewCuspidal)
      val s4_7 = MF.init (mkTrivParams (7, 4), MF.NewCuspidal)
      val s4_11 = MF.init (mkTrivParams (11, 4), MF.NewCuspidal)
      val s2_11 = MF.init (mkTrivParams (11, 2), MF.NewCuspidal)
    in
      tryBlock ("kohnen-empty-12", fn () =>
        let
          val kb12 = MF.kohnenBasis s52_12
          val bij12 = MF.kohnenBijection s52_12
        in
          Expect.eq Int.toString ("S_{5/2}(12) kohnenBasis len", 0, fn () => List.length kb12);
          Expect.eq Int.toString ("S_{5/2}(12) kohnenBijection rank", 0, fn () => RM.rank bij12)
        end);

      tryBlock ("kohnen-shimura-20", fn () =>
        let
          val kb20 = MF.kohnenBasis s52_20
          val keb20 = MF.kohnenEigenBasis (s52_20, kb20)
          val bij20 = MF.kohnenBijection s52_20
          val kf20 = List.hd keb20
          val (shSpace20, shForm20) = MF.shimura (s52_20, kf20, z 1)
          val (shSpace20_5, shForm20_5) = MF.shimura (s52_20, kf20, z 5)
          val f4_5 = List.hd (MF.eigenBasis s4_5)
          val t9Kf20 = MF.hecke (s52_20, kf20, 9)
        in
          Expect.eq Int.toString ("S_{5/2}(20) kohnenBasis len", 1, fn () => List.length kb20);
          Expect.eq Int.toString ("S_{5/2}(20) kohnenEigenBasis len", 1, fn () => List.length keb20);
          Expect.eq Int.toString ("S_{5/2}(20) kohnenBijection rank = dim S_4(5)",
            MF.dim (mkTrivParams (5, 4), MF.NewCuspidal), fn () => RM.rank bij20);
          expectIntCoefs ("S_{5/2}(20) Kohnen eigenform",
            [0, 1, 0, 0, ~6, 5, 0, 0, 0, ~1, 0, 0, 0], kf20);
          Expect.eq Int.toString ("shimura(S_{5/2}(20), 1) level = 5",
            5, fn () => #level (#1 (MF.params shForm20)));
          Expect.that ("shimura(S_{5/2}(20), 1) weight = 4",
            #weight (#1 (MF.params shForm20)) = R.fromInt 4);
          Expect.that ("shimura(S_{5/2}(20), 1) = newform S_4(5)",
            MF.isEqual (shForm20, f4_5));
          expectIntCoefs ("shimura(S_{5/2}(20), 1)(0..10)",
            [0, 1, ~4, 2, 8, ~5, ~8, 6, 0, ~23, 20], shForm20);
          expectIntCoefs ("shimura(S_{5/2}(20), 5)(0..10)",
            [0, 5, ~20, 10, 40, ~25, ~40, 30, 0, ~115, 100], shForm20_5);
          Expect.eq Int.toString ("shimura space level",
            5, fn () => #level (#1 (MF.params (List.hd (MF.basis shSpace20)))));
          Expect.eq Int.toString ("shimura(5) space level",
            5, fn () => #level (#1 (MF.params (List.hd (MF.basis shSpace20_5)))));
          (* Hecke equivariance T_9(kf20) = a_3(f4_5) * kf20 = 2 * kf20 *)
          Expect.that ("S_{5/2}(20) T_9(kf) = 2 * kf",
            MF.isEqual (t9Kf20, MF.linear ([kf20], [R.fromInt 2])))
        end);

      tryBlock ("kohnen-shimura-28", fn () =>
        let
          val kb28 = MF.kohnenBasis s52_28
          val keb28 = MF.kohnenEigenBasis (s52_28, kb28)
          val bij28 = MF.kohnenBijection s52_28
          val kf28 = List.hd keb28
          val (_, shForm28) = MF.shimura (s52_28, kf28, z 1)
          val f4_7 = List.hd (MF.eigenBasis s4_7)
          val t9Kf28 = MF.hecke (s52_28, kf28, 9)
        in
          Expect.eq Int.toString ("S_{5/2}(28) kohnenBasis len", 1, fn () => List.length kb28);
          Expect.eq Int.toString ("S_{5/2}(28) kohnenEigenBasis len", 1, fn () => List.length keb28);
          Expect.eq Int.toString ("S_{5/2}(28) kohnenBijection rank = dim S_4(7)",
            MF.dim (mkTrivParams (7, 4), MF.NewCuspidal), fn () => RM.rank bij28);
          expectIntCoefs ("S_{5/2}(28) Kohnen eigenform",
            [0, 1, 0, 0, ~3, 0, 0, 0, 7, ~5, 0, 0, 0], kf28);
          Expect.that ("shimura(S_{5/2}(28), 1) = newform S_4(7)",
            MF.isEqual (shForm28, f4_7));
          expectIntCoefs ("shimura(S_{5/2}(28), 1)(0..8)",
            [0, 1, ~1, ~2, ~7, 16, 2, ~7, 15], shForm28);
          Expect.that ("S_{5/2}(28) T_9(kf) = -2 * kf",
            MF.isEqual (t9Kf28, MF.linear ([kf28], [R.fromInt ~2])))
        end);

      tryBlock ("kohnen-44-rank2-and-32", fn () =>
        let
          val kb44_52 = MF.kohnenBasis s52_44
          val keb44_52 = MF.kohnenEigenBasis (s52_44, kb44_52)
          val bij44_52 = MF.kohnenBijection s52_44
          val kf44_52 = List.hd keb44_52
          val (_, kf44Poly) = MF.params kf44_52
          val f4_11 = List.hd (MF.eigenBasis s4_11)
          val (_, f4_11Poly) = MF.params f4_11
          val t9Kf44 = MF.hecke (s52_44, kf44_52, 9)
          val a3S4 = MF.coef (f4_11, 3)

          val kb44_32 = MF.kohnenBasis s32_44
          val keb44_32 = MF.kohnenEigenBasis (s32_44, kb44_32)
          val bij44_32 = MF.kohnenBijection s32_44
          val kf44_32 = List.hd keb44_32
          val (_, shForm32) = MF.shimura (s32_44, kf44_32, z 3)
          val f11 = List.hd (MF.eigenBasis s2_11)
        in
          Expect.eq Int.toString ("S_{5/2}(44) kohnenBasis len", 2, fn () => List.length kb44_52);
          Expect.eq Int.toString ("S_{5/2}(44) kohnenBijection rank = dim S_4(11)",
            MF.dim (mkTrivParams (11, 4), MF.NewCuspidal), fn () => RM.rank bij44_52);
          Expect.eq Int.toString ("S_{5/2}(44) kohnenEigenBasis orbits", 1, fn () => List.length keb44_52);
          Expect.eq Int.toString ("S_{5/2}(44) eigenform field deg", 2, fn () => IP.degree kf44Poly);
          Expect.that ("S_{5/2}(44) field disc matches S_4(11) mod squares (factor 3)",
            Z.rem (IP.disc kf44Poly, z 3) = z 0 andalso Z.rem (IP.disc f4_11Poly, z 3) = z 0);
          (* Check T_9(kf44) has eigenvalue satisfying minimal poly of a_3(S_4(11)): (x+1)^2 = 48 *)
          let
            val lam9 = MF.coef (t9Kf44, 1)
            val f4Mod = RP.fromIntPoly kf44Poly
            val minPol = evalRatPolyAtPoly ([R.one, R.fromInt 2, R.fromInt ~47], lam9)
          in
            Expect.that ("S_{5/2}(44) T_9 eigenvalue satisfies x^2 + 2x - 47 = 0",
              polyModEqZero (minPol, f4Mod));
            (* Also verify a_3(S_4(11)) satisfies the same minimal poly *)
            Expect.that ("S_4(11) a_3 satisfies x^2 + 2x - 47 = 0",
              polyModEqZero (evalRatPolyAtPoly ([R.one, R.fromInt 2, R.fromInt ~47], a3S4),
                             RP.fromIntPoly f4_11Poly))
          end;

          Expect.eq Int.toString ("S_{3/2}(44) kohnenBasis len", 1, fn () => List.length kb44_32);
          Expect.eq Int.toString ("S_{3/2}(44) kohnenBijection rank = dim S_2(11)",
            MF.dim (mkTrivParams (11, 2), MF.NewCuspidal), fn () => RM.rank bij44_32);
          Expect.that ("shimura(S_{3/2}(44), 3) = f11", MF.isEqual (shForm32, f11))
        end)
    end

  (* ======================================================================== *)
  (* 5. Weight-1 Galois projective representations (D_n, A_4, S_4, A_5)       *)
  (* ======================================================================== *)

  fun testWeight1Galois () =
    let
      (* Dihedral D_3: N = 23, chi = (-23/.) *)
      val s1_23 = MF.init (mkParams (23, R.one, conrey (23, 22)), MF.NewCuspidal)
      val f1_23 = List.hd (MF.eigenBasis s1_23)

      (* Tetrahedral A_4: N = 124, chi = conrey(124, 67) *)
      val s1_124 = MF.init (mkParams (124, R.one, conrey (124, 67)), MF.NewCuspidal)
      val f1_124 = List.hd (MF.eigenBasis s1_124)
      val refA4Poly = mkIntPoly [984064, 0, 3505728, 0, 5836432, 0, 469152, 0, 14376, 0, 196, 0, 1]

      (* Octahedral S_4: N = 148, chi = conrey(148, 105) *)
      val s1_148 = MF.init (mkParams (148, R.one, conrey (148, 105)), MF.NewCuspidal)
      val f1_148 = List.hd (MF.eigenBasis s1_148)

      (* Icosahedral A_5 + D_5: N = 633, chi = conrey(633, 71) *)
      val s1_633 = MF.init (mkParams (633, R.one, conrey (633, 71)), MF.NewCuspidal)
      val eb633 = MF.eigenBasis s1_633
      val types633 = List.map (fn f => MF.galoisType (s1_633, f)) eb633
    in
      tryBlock ("galois-dihedral-D3", fn () =>
        Expect.eq (fn s => s) ("N=23 galoisType", "D_3", fn () => MF.galoisType (s1_23, f1_23)));

      tryBlock ("galois-A4", fn () =>
        let
          val ty = MF.galoisType (s1_124, f1_124)
          val rep = MF.galoisProjRep (s1_124, f1_124)
          fun sortAsc ([] : int list) = []
            | sortAsc (x :: xs) =
                sortAsc (List.filter (fn y => y <= x) xs) @ [x] @
                sortAsc (List.filter (fn y => y > x) xs)
          fun splitDegs (p, poly) =
            let
              val (_, facs) = PolyCtx.factorModPrime (z p, poly)
            in
              sortAsc (List.concat
                (List.map (fn (g, m) => List.tabulate (m, fn _ => IP.degree g)) facs))
            end
          val primes = [5, 7, 11, 13, 17, 19, 23, 29, 37, 41, 43]
        in
          Expect.eq (fn s => s) ("N=124 galoisType", "A_4", fn () => ty);
          Expect.eq Int.toString ("N=124 galoisProjRep deg", 12, fn () => IP.degree rep);
          Expect.that ("N=124 galoisProjRep irreducible", PF.isIrreducibleInt rep);
          Expect.that ("N=124 galoisProjRep splitting matches PARI A_4 field",
            List.all (fn p => splitDegs (p, rep) = splitDegs (p, refA4Poly)) primes)
        end);

      tryBlock ("galois-S4", fn () =>
        let
          val ty = MF.galoisType (s1_148, f1_148)
          val rep = MF.galoisProjRep (s1_148, f1_148)
        in
          Expect.eq (fn s => s) ("N=148 galoisType", "S_4", fn () => ty);
          Expect.eq Int.toString ("N=148 galoisProjRep deg", 24, fn () => IP.degree rep);
          Expect.that ("N=148 galoisProjRep irreducible", PF.isIrreducibleInt rep)
        end);

      tryBlock ("galois-A5", fn () =>
        (Expect.that ("N=633 chi=71 has D_5", List.exists (fn t => t = "D_5") types633);
         Expect.that ("N=633 chi=71 has A_5", List.exists (fn t => t = "A_5") types633)))
    end

  (* ======================================================================== *)
  (* 6. search, eigenSearch, lSeriesSpec, and error checks                    *)
  (* ======================================================================== *)

  fun testSearchLSeriesAndErrors () =
    let
      val prec = 64
      val p11_2 = mkTrivParams (11, 2)
      val p37_2 = mkTrivParams (37, 2)
      val p23_2 = mkTrivParams (23, 2)
      val p1_2 = mkTrivParams (1, 2)
      val p1_12 = mkTrivParams (1, 12)

      val s11 = MF.init (p11_2, MF.NewCuspidal)
      val s37 = MF.init (p37_2, MF.NewCuspidal)
      val s12 = MF.init (p1_12, MF.NewCuspidal)

      val f11 = List.hd (MF.eigenBasis s11)
      val eb37 = MF.eigenBasis s37
      val d = MF.delta ()
    in
      tryBlock ("search-and-eigenSearch", fn () =>
        let
          val srch11 = MF.search (p11_2, 5)
          val srch37 = MF.search (p37_2, 5)
          val srch23 = MF.search (p23_2, 2)
          val srch1 = MF.search (p1_2, 5)

          val es37b = MF.eigenSearch (p37_2, [(2, z 0)])
          val es37a = MF.eigenSearch (p37_2, [(2, z ~2)])
          val es11 = MF.eigenSearch (p11_2, [(2, z ~2), (3, z ~1)])
          val esDelta = MF.eigenSearch (p1_12, [(2, z ~24)])
          val esEmpty = MF.eigenSearch (p11_2, [(2, z 999)])
        in
          Expect.eq Int.toString ("search S_2(11) len", 1, fn () => List.length srch11);
          Expect.that ("search S_2(11)[0] = f11", MF.isEqual (List.hd srch11, f11));
          Expect.eq Int.toString ("search S_2(37) len", 2, fn () => List.length srch37);
          Expect.eq Int.toString ("search S_2(23, 2) len", 1, fn () => List.length srch23);
          Expect.eq Int.toString ("search S_2(1) len", 0, fn () => List.length srch1);

          Expect.eq Int.toString ("eigenSearch S_2(37) a2=0 len", 1, fn () => List.length es37b);
          expectIntCoefs ("eigenSearch 37b", [0, 1, 0, 1, ~2, 0, 0, ~1, 0], List.hd es37b);
          Expect.eq Int.toString ("eigenSearch S_2(37) a2=-2 len", 1, fn () => List.length es37a);
          expectIntCoefs ("eigenSearch 37a", [0, 1, ~2, ~3, 2, ~2, 6, ~1, 0], List.hd es37a);
          Expect.that ("eigenSearch 37a/37b distinct", not (MF.isEqual (List.hd es37a, List.hd es37b)));
          Expect.that ("eigenSearch 37a in eigenBasis(37)",
            List.exists (fn g => MF.isEqual (g, List.hd es37a)) eb37);
          Expect.eq Int.toString ("eigenSearch S_2(11) len", 1, fn () => List.length es11);
          Expect.that ("eigenSearch S_2(11)[0] = f11", MF.isEqual (List.hd es11, f11));
          Expect.eq Int.toString ("eigenSearch S_12(1) a2=-24 len", 1, fn () => List.length esDelta);
          Expect.that ("eigenSearch S_12(1)[0] = Delta", MF.isEqual (List.hd esDelta, d));
          Expect.eq Int.toString ("eigenSearch impossible len", 0, fn () => List.length esEmpty)
        end);

      tryBlock ("lSeriesSpec-Delta-and-f11", fn () =>
        let
          val specD = MF.lSeriesSpec (s12, d)
          val hD = LS.init prec (specD, {
            center = RB.fromInt 6,
            halfWidth = RB.fromInt 6,
            tMax = RB.fromInt 2,
            derivOrder = 0
          })
          val feqD = LS.checkFeq prec (hD, NONE)
          val valD6 = LS.eval prec (hD, CB.fromInt 6, 0)
          val valD12 = LS.eval prec (hD, CB.fromInt 12, 0)
          val lamD1 = LS.lambda prec (hD, CB.one, 0)
          val lamD11 = LS.lambda prec (hD, CB.fromInt 11, 0)
          val refD6 = parseCB (prec, "0.79212283864603056935594489048673583815", "0")
          val refD12 = parseCB (prec, "0.99454369291844374903333182051723443087", "0")

          val spec11 = MF.lSeriesSpec (s11, f11)
          val h11 = LS.init prec (spec11, {
            center = RB.one,
            halfWidth = RB.fromInt 1,
            tMax = RB.fromInt 2,
            derivOrder = 0
          })
          val feq11 = LS.checkFeq prec (h11, NONE)
          val val11_1 = LS.eval prec (h11, CB.one, 0)
          val val11_2 = LS.eval prec (h11, CB.fromInt 2, 0)
          val ref11_1 = parseCB (prec, "0.25384186085591068433775892335090946104", "0")
          val ref11_2 = parseCB (prec, "0.54604803621501351833412666043344433859", "0")
          val ell11 = Ell.initQ {
            model = {a1 = R.zero, a2 = R.fromInt ~1, a3 = R.one,
                     a4 = R.fromInt ~10, a6 = R.fromInt ~20},
            prec = prec
          }
          val ell11L1 = Ell.l1 prec (ell11, 0)
        in
          Expect.eq Int.toString ("Delta LSeries weight", 12, fn () => #weight specD);
          Expect.that ("Delta checkFeq < -30 (got " ^ Int.toString feqD ^ ")", feqD < ~30);
          expectComplexClose ("L(Delta, 6)", prec, ~40, #value valD6, refD6);
          expectComplexClose ("L(Delta, 12)", prec, ~40, #value valD12, refD12);
          expectComplexClose ("Lambda(Delta, 1) = Lambda(Delta, 11)", prec, ~40, #value lamD1, #value lamD11);

          Expect.eq Int.toString ("f11 LSeries weight", 2, fn () => #weight spec11);
          Expect.that ("f11 checkFeq < -30 (got " ^ Int.toString feq11 ^ ")", feq11 < ~30);
          expectComplexClose ("L(f11, 1)", prec, ~40, #value val11_1, ref11_1);
          expectComplexClose ("L(f11, 2)", prec, ~40, #value val11_2, ref11_2);
          expectRealClose ("L(f11, 1) matches Ell.l1(11a1)", prec, ~40,
            CB.re (#value val11_1), #value ell11L1)
        end);

      tryBlock ("errors-domain", fn () =>
        let
          val s52_20 = MF.init (mkHalfParams (20, 5), MF.Cuspidal)
          val kf20 = List.hd (MF.kohnenBasis s52_20)
        in
          expectMathError ("err-eval-lower-half-plane", MathError.Domain,
            fn () => MF.eval prec (s12, d, CB.neg CB.i));
          expectMathError ("err-eval-real-axis", MathError.Domain,
            fn () => MF.eval prec (s12, d, CB.one));
          expectMathError ("err-taylor-neg-order", MathError.Domain,
            fn () => MF.taylor prec (d, CB.i, ~1));
          expectMathError ("err-taylor-not-uhp", MathError.Domain,
            fn () => MF.taylor prec (d, CB.zero, 2));
          expectMathError ("err-derivE2-neg-order", MathError.Domain,
            fn () => MF.derivE2 (d, ~1));
          expectMathError ("err-bracket-neg-order", MathError.Domain,
            fn () => MF.bracket (MF.ek 4, MF.ek 6, ~1));
          expectMathError ("err-periodPolBasis-odd-weight", MathError.Domain,
            fn () => MF.periodPolBasis (5, NONE));
          expectMathError ("err-periodPolBasis-neg-weight", MathError.Domain,
            fn () => MF.periodPolBasis (~2, NONE));
          expectMathError ("err-shimura-integral-weight", MathError.Domain,
            fn () => MF.shimura (s11, f11, z 1));
          expectMathError ("err-shimura-non-pos-disc", MathError.Domain,
            fn () => MF.shimura (s52_20, kf20, z 0));
          expectMathError ("err-shimura-non-squarefree", MathError.Domain,
            fn () => MF.shimura (s52_20, kf20, z 4));
          expectMathError ("err-kohnenBasis-integral-weight", MathError.Domain,
            fn () => MF.kohnenBasis s11);
          expectMathError ("err-galoisType-weight2", MathError.Domain,
            fn () => MF.galoisType (s11, f11));
          expectMathError ("err-galoisProjRep-weight2", MathError.Domain,
            fn () => MF.galoisProjRep (s11, f11));
          expectAnyError ("err-search-bad-level",
            fn () => MF.search (mkTrivParams (0, 2), 1))
        end)
    end

  fun testAuditRegressionsAdv () =
    let
      val prec = 64
      val s1_12 = MF.init (mkTrivParams (1, 12), MF.FullSpace)
      val d = MF.delta ()
    in
      (* High-weight eval accuracy and half-integral lower-UHP eval (gamma0Multiplier) *)
      tryBlock ("audit-eval-high-weight-and-half-int-uhp", fn () =>
        let
          val vE12 = MF.eval prec (s1_12, MF.ek 12, parseCB (prec, "0", "0.35"))
          val refE12 = parseCB (prec, "295926.68274504527882433587214483299698", "0")
          val s4_32 = MF.init (mkHalfParams (4, 3), MF.FullSpace)
          val th = MF.theta NONE
          val th3 = MF.mul (MF.mul (th, th), th)
          val vTh3_a = MF.eval prec (s4_32, th3, parseCB (prec, "0.05", "0.1"))
          val refTh3_a = parseCB (prec,
            "7.2610994950922830206525917891397907974",
            "6.0599419383540146483136498947092517170")
          val vTh3_b = MF.eval prec (s4_32, th3, parseCB (prec, "0.1", "0.2"))
          val refTh3_b = parseCB (prec,
            "2.5384760877770999479045400590281431723",
            "2.1185521165529447825127081490193011468")
        in
          expectComplexClose ("E_12(0.35i) accuracy", prec, ~34, vE12, refE12);
          expectComplexClose ("Theta^3(0.05+0.1i) lower UHP", prec, ~35, vTh3_a, refTh3_a);
          expectComplexClose ("Theta^3(0.1+0.2i) lower UHP", prec, ~35, vTh3_b, refTh3_b)
        end);

      (* Kohnen plus-space and Shimura lift for cyclotomic order-3 character *)
      tryBlock ("audit-kohnen-shimura-cyclotomic", fn () =>
        let
          val s52_28c = MF.init (mkParams (28, q (5, 2), conrey (28, 9)), MF.Cuspidal)
          val kb = MF.kohnenBasis s52_28c
          val kf = List.hd kb
          val (sp2, sh1) = MF.shimura (s52_28c, kf, z 1)
          val (pSh, fpSh) = MF.params sh1
          val modP = RP.fromIntPoly fpSh
          val cs = MF.coefs (sh1, 8, NONE)
          val a1 = Vector.sub (cs, 1)
          val a2 = Vector.sub (cs, 2)
          val a6 = Vector.sub (cs, 6)
          val a8 = Vector.sub (cs, 8)
          val quadA2 = RP.add (RP.mul (a2, a2),
                         RP.add (RP.scale (R.fromInt 2, RP.mul (a1, a2)),
                                 RP.scale (R.fromInt 4, RP.mul (a1, a1))))
        in
          Expect.eq Int.toString ("dim S_{5/2}(28,chi9)", 4, fn () => List.length (MF.basis s52_28c));
          Expect.eq Int.toString ("kohnenBasis S_{5/2}(28,chi9) len", 1, fn () => List.length kb);
          Expect.eq Int.toString ("shimura S_{5/2}(28,chi9) t=1 level", 7, fn () => #level pSh);
          Expect.eq R.toString ("shimura S_{5/2}(28,chi9) t=1 weight", R.fromInt 4, fn () => #weight pSh);
          Expect.eq Int.toString ("shimura target space dim matches",
            MF.dim (pSh, MF.Cuspidal), fn () => List.length (MF.basis sp2));
          Expect.that ("shimura S_{5/2}(28,chi9) a_1 <> 0", not (RP.isZero a1));
          Expect.that ("shimura S_{5/2}(28,chi9) a_6 = 14*a_1",
            polyModEqZero (RP.sub (a6, RP.scale (R.fromInt 14, a1)), modP));
          Expect.that ("shimura S_{5/2}(28,chi9) a_8 = -24*a_1",
            polyModEqZero (RP.sub (a8, RP.scale (R.fromInt ~24, a1)), modP));
          Expect.that ("shimura S_{5/2}(28,chi9) a_2^2 + 2*a_1*a_2 + 4*a_1^2 = 0",
            polyModEqZero (quadA2, modP))
        end);

      (* Kohnen/Shimura with chiSgn = -1 and Shimura linearity on S_{3/2}(44) *)
      tryBlock ("audit-kohnen-shimura-chiSgn-neg1-and-linearity", fn () =>
        let
          val s52_28q = MF.init (mkParams (28, q (5, 2), conrey (28, 27)), MF.Cuspidal)
          val kb28q = MF.kohnenBasis s52_28q
          val kf28q = List.hd kb28q
          val (_, sh3q) = MF.shimura (s52_28q, kf28q, z 3)
          val (_, sh7q) = MF.shimura (s52_28q, kf28q, z 7)
          val (pSh3q, _) = MF.params sh3q
          val (pSh7q, _) = MF.params sh7q
          val a1_7 = RP.coeff (MF.coef (sh7q, 1), 0)
          val sh7Norm = MF.linear ([sh7q], [R.inv a1_7])
          val bij28q = MF.kohnenBijection s52_28q

          val s32_44 = MF.init (mkHalfParams (44, 3), MF.Cuspidal)
          val kb44 = MF.kohnenBasis s32_44
          val kf44 = List.hd kb44
          val (_, sh44_3) = MF.shimura (s32_44, kf44, z 3)
          val (_, sh44_1) = MF.shimura (s32_44, kf44, z 1)
          val (p44_3, _) = MF.params sh44_3
          val (p44_1, _) = MF.params sh44_1
          val bs44 = MF.basis s32_44
          val b44_1 = List.nth (bs44, 0)
          val b44_2 = List.nth (bs44, 1)
          val (_, shB1) = MF.shimura (s32_44, b44_1, z 1)
          val (_, shB2) = MF.shimura (s32_44, b44_2, z 1)
          val (_, shSum) = MF.shimura (s32_44, MF.linear ([b44_1, b44_2], [R.one, R.one]), z 1)
        in
          Expect.eq Int.toString ("kohnenBasis S_{5/2}(28,27) len", 1, fn () => List.length kb28q);
          Expect.eq Int.toString ("sh3 S_{5/2}(28,27) level", 7, fn () => #level pSh3q);
          Expect.eq Int.toString ("sh7 S_{5/2}(28,27) level", 7, fn () => #level pSh7q);
          Expect.that ("sh3 = -2 * sh7 on S_{5/2}(28,27)",
            MF.isEqual (sh3q, MF.linear ([sh7q], [R.fromInt ~2])));
          expectIntCoefs ("sh7 S_{5/2}(28,27) normalized(0..8)",
            [0, 1, ~1, ~2, ~7, 16, 2, ~7, 15], sh7Norm);
          Expect.eq Int.toString ("kohnenBijection S_{5/2}(28,27) rows", 1, fn () => RM.rows bij28q);
          Expect.eq Int.toString ("kohnenBijection S_{5/2}(28,27) cols", 1, fn () => RM.cols bij28q);
          Expect.that ("kohnenBijection S_{5/2}(28,27) invertible", not (R.isZero (RM.det bij28q)));

          Expect.eq Int.toString ("S_{3/2}(44) Kohnen t=3 level", 11, fn () => #level p44_3);
          Expect.eq Int.toString ("S_{3/2}(44) Kohnen t=1 level", 22, fn () => #level p44_1);
          Expect.that ("S_{3/2}(44) Kohnen t=1 non-zero a_2",
            not (RP.isZero (MF.coef (sh44_1, 2))));
          Expect.that ("shimura S_{3/2}(44) t=1 linear",
            MF.isEqual (shSum, MF.linear ([shB1, shB2], [R.one, R.one])))
        end);

      (* Non-self-dual quadratic-character newform L-series functional equation *)
      tryBlock ("audit-lSeriesSpec-quadratic-non-selfdual", fn () =>
        let
          val s3_19 = MF.init (mkParams (19, R.fromInt 3, conrey (19, 18)), MF.NewCuspidal)
          val ebs19 = MF.eigenBasis s3_19
          val fOrb2 =
            case List.find (fn ef => IP.degree (#2 (MF.params ef)) = 2) ebs19 of
              SOME f => f
            | NONE => raise Fail "expected degree-2 orbit in S_3(19,-19)"
          val spec19 = MF.lSeriesSpec (s3_19, fOrb2)
          val h19 = LS.init prec (spec19, {
            center = RB.fromRational prec (q (3, 2)),
            halfWidth = RB.fromInt 1,
            tMax = RB.fromInt 2,
            derivOrder = 0
          })
          val feq19 = LS.checkFeq prec (h19, NONE)
          val v19 = LS.eval prec (h19, CB.fromInt 2, 0)
          val refRe = parseRB (prec, "0.78833974546128869411044561868609100310")
          val refIm = parseRB (prec, "0.44416503035523510749957824783310340060")
        in
          Expect.that ("S_3(19,-19) orb2 checkFeq < -30 (got " ^ Int.toString feq19 ^ ")",
            feq19 < ~30);
          expectRealClose ("Re L(S_3(19,-19) orb2, 2)", prec, ~35, CB.re (#value v19), refRe);
          expectRealClose ("|Im L(S_3(19,-19) orb2, 2)|", prec, ~35, RB.abs (CB.im (#value v19)), refIm)
        end);

      (* Precision validation guards *)
      tryBlock ("audit-precision-guards", fn () =>
        let
          val symD = MF.symbol (s1_12, d)
        in
          expectMathError ("err-embed-prec0", MathError.Precision, fn () => MF.embed 0 (d, NONE));
          expectMathError ("err-eval-prec0", MathError.Precision, fn () => MF.eval 0 (s1_12, d, CB.i));
          expectMathError ("err-taylor-prec0", MathError.Precision, fn () => MF.taylor 0 (d, CB.i, 1));
          expectMathError ("err-periodPol-prec0", MathError.Precision, fn () => MF.periodPol 0 (symD, NONE));
          expectMathError ("err-petersson-prec0", MathError.Precision, fn () => MF.petersson 0 (symD, symD));
          expectMathError ("err-manin-prec0", MathError.Precision, fn () => MF.manin 0 symD)
        end)
    end

  val tests =
    Test.describe "math/modform/modform_adv"
      [Test.it "analytic-eval-slash-taylor" testAnalyticEvalSlashTaylor,
       Test.it "symbols-periods-petersson-manin" testSymbolsPeriodsPeterssonManin,
       Test.it "derivE2-and-bracket" testDerivE2AndBracket,
       Test.it "kohnen-and-shimura" testKohnenAndShimura,
       Test.it "weight1-galois" testWeight1Galois,
       Test.it "search-lseries-and-errors" testSearchLSeriesAndErrors,
       Test.it "audit-regressions-adv" testAuditRegressionsAdv]
end

structure ModFormAdvTestMain =
  Main (struct val name = "math/modform/modform_adv" val tests = ModFormAdvTest.tests end)
val () = ModFormAdvTestMain.main ()
