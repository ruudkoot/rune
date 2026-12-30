(* libraries: rational math/algebra test/unit *)
(* Black-box tests for RealInf and ComplexInf (M12 of docs/plans/lib/realinf.md):
 * exact Rational / Gaussian-rational fast-path, demand-driven precision-cached
 * ball refinement, CAS lifting constructors (fromBallOracle, fromAdaptive,
 * fromPolyRoot, fromIntegral), budgeted comparisons and discontinuous rounding,
 * always-terminating formatters and REPL globals (including UTF-8 plus-minus
 * vs ASCII +/- round-trips), and lifted elementary & special functions.
 *)

structure RealComplexInfTest =
struct
  structure M = Mag
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure SB = SpecialBall
  structure RI = RealInf
  structure CI = ComplexInf
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun containsSubstr (needle : string, hay : string) : bool =
    let
      val nLen = String.size needle
      val hLen = String.size hay
      fun loop i =
        if i + nLen > hLen then false
        else if String.substring (hay, i, nLen) = needle then true
        else loop (i + 1)
    in
      if nLen = 0 then true else loop 0
    end

  fun expectApproxEq (label : string, prec : int, x : RI.t, refBall : RB.t) : unit =
    let
      val bx = RI.approxBall prec x
    in
      Expect.that (label ^ " finite", RB.isFinite bx);
      Expect.that (label ^ " overlaps ref", RB.overlaps (bx, refBall));
      Expect.that (label ^ " acc >= " ^ Int.toString (prec - 40),
        RB.relAccuracyBits bx >= prec - 40)
    end

  fun expectApproxZero (label : string, prec : int, x : RI.t) : unit =
    let
      val bx = RI.approxBall prec x
    in
      Expect.that (label ^ " finite", RB.isFinite bx);
      Expect.that (label ^ " containsZero", RB.containsZero bx);
      Expect.that (label ^ " tight zero",
        M.compare (RB.rad bx, M.from2Exp (z (40 - prec))) <> GREATER)
    end

  fun expectCApproxEq (label : string, prec : int, zv : CI.t, refBall : CB.t) : unit =
    let
      val bz = CI.approxBall prec zv
    in
      Expect.that (label ^ " finite", CB.isFinite bz);
      Expect.that (label ^ " overlaps ref", CB.overlaps (bz, refBall));
      Expect.that (label ^ " acc >= " ^ Int.toString (prec - 40),
        CB.relAccuracyBits bz >= prec - 40)
    end

  fun expectCApproxZero (label : string, prec : int, zv : CI.t) : unit =
    let
      val bz = CI.approxBall prec zv
    in
      Expect.that (label ^ " finite", CB.isFinite bz);
      Expect.that (label ^ " containsZero", CB.containsZero bz);
      Expect.that (label ^ " tight re zero",
        M.compare (RB.rad (CB.re bz), M.from2Exp (z (40 - prec))) <> GREATER);
      Expect.that (label ^ " tight im zero",
        M.compare (RB.rad (CB.im bz), M.from2Exp (z (40 - prec))) <> GREATER)
    end

  (* ---- 1. Exact rational & Gaussian-rational fast-path ---- *)
  fun testExactFastPath () =
    let
      val r42 = RI.fromInt 42
      val rBig = RI.fromIntInf (valOf (IntInf.fromString "123456789012345678901234567890"))
      val rFrac = RI.fromRational (q (~3, 7))
      val rBf = RI.fromBigFloat (BF.mul2Exp (BF.fromInt 5, z ~3)) (* 5/8 *)
      val rReal = RI.fromRealExact 0.75
      val rDec = valOf (RI.fromString "3.14e-2") (* 157/5000 *)
      val rRatStr = valOf (RI.fromString "-11/13")

      val sumExact = RI.+ (RI.* (rFrac, rBf), RI./ (rDec, rRatStr))
      val expectedRat =
        R.+ (R.* (q (~3, 7), q (5, 8)), R./ (q (157, 5000), q (~11, 13)))
      val absExact = RI.abs (RI.~ rFrac)
      val powExact = RI.powInt (rBf, z ~3) (* 512/125 *)
      val fact10 = RI.factorial 10

      (* Complex exact Gaussian rational fast-path *)
      val g1 = CI.fromRationalPair (q (3, 2), q (~4, 5))
      val g2 = valOf (CI.fromString "-1/4 + 2/5*i")
      val g3 = valOf (CI.fromString "-7*i")
      val gRect = CI.rect (rFrac, rBf)
      val gProd = CI.* (g1, g2)
      val gDiv = CI./ (CI.+ (g1, g2), g3)
      val gSqr = CI.sqr (CI.+ (CI.fromInt 3, CI.* (CI.fromInt 4, CI.i))) (* -7 + 24i *)
      val gAbsSq = CI.absSq g1
    in
      Expect.that ("r42 exact", RI.isExactRational r42);
      Expect.that ("rBig exact", RI.isExactRational rBig);
      Expect.that ("rFrac exact", RI.isExactRational rFrac);
      Expect.that ("rBf exact", RI.isExactRational rBf);
      Expect.that ("rReal exact", RI.isExactRational rReal);
      Expect.that ("rDec exact", RI.isExactRational rDec);
      Expect.that ("rRatStr exact", RI.isExactRational rRatStr);
      Expect.that ("RI.fromString bad", not (Option.isSome (RI.fromString "not_a_num")));

      Expect.that ("sumExact isExactRational", RI.isExactRational sumExact);
      (case RI.toRationalExact sumExact of
         SOME rq => Expect.that ("sumExact value", R.compare (rq, expectedRat) = EQUAL)
       | NONE => Expect.fail "sumExact expected SOME");
      Expect.that ("abs(-3/7) = 3/7",
        case RI.toRationalExact absExact of
          SOME rq => R.compare (rq, q (3, 7)) = EQUAL
        | NONE => false);
      Expect.that ("(5/8)^-3 = 512/125",
        case RI.toRationalExact powExact of
          SOME rq => R.compare (rq, q (512, 125)) = EQUAL
        | NONE => false);
      Expect.that ("10! exact = 3628800",
        case RI.toRationalExact fact10 of
          SOME rq => R.compare (rq, R.fromInt 3628800) = EQUAL
        | NONE => false);

      Expect.raises ("fromBigFloat inf Domain",
        fn MathError.Error {kind = MathError.Domain, ...} => true | _ => false,
        fn () => RI.fromBigFloat BF.posInf);
      Expect.raises ("fromRealExact nan Domain",
        fn MathError.Error {kind = MathError.Domain, ...} => true | _ => false,
        fn () => RI.fromRealExact (0.0 / 0.0));
      Expect.raises ("RI div exact zero",
        fn MathError.Error {kind = MathError.DivByZero, ...} => true | _ => false,
        fn () => RI./ (RI.one, RI.zero));
      Expect.raises ("RI inv exact zero",
        fn MathError.Error {kind = MathError.DivByZero, ...} => true | _ => false,
        fn () => RI.inv RI.zero);

      Expect.that ("g1 exact", CI.isExactGaussianRat g1);
      Expect.that ("g2 exact", CI.isExactGaussianRat g2);
      Expect.that ("g3 exact", CI.isExactGaussianRat g3);
      Expect.that ("gRect exact", CI.isExactGaussianRat gRect);
      Expect.that ("gProd exact", CI.isExactGaussianRat gProd);
      Expect.that ("gDiv exact", CI.isExactGaussianRat gDiv);
      Expect.that ("(3+4i)^2 = -7+24i",
        case CI.toGaussianRatExact gSqr of
          SOME (reQ, imQ) => R.compare (reQ, R.fromInt ~7) = EQUAL andalso
                             R.compare (imQ, R.fromInt 24) = EQUAL
        | NONE => false);
      Expect.that ("|3/2 - 4/5 i|^2 = 289/100",
        case RI.toRationalExact gAbsSq of
          SOME rq => R.compare (rq, q (289, 100)) = EQUAL
        | NONE => false);
      Expect.raises ("CI div exact zero",
        fn MathError.Error {kind = MathError.DivByZero, ...} => true | _ => false,
        fn () => CI./ (CI.one, CI.zero))
    end

  (* ---- 2. Demand-driven caching, CAS lifting, budgeted compare & rounding ---- *)
  fun testDemandCachingLiftingAndBudget () =
    let
      (* Oracle caching check *)
      val rCalls = ref 0
      val rCached = RI.fromBallOracle (fn p =>
        (rCalls := !rCalls + 1; RC.pi p))
      val b1 = RI.approxBall 128 rCached
      val n1 = !rCalls
      val b2 = RI.approxBall 128 rCached
      val b3 = RI.approxBall 64 rCached
      val n2 = !rCalls

      val cCalls = ref 0
      val cCached = CI.fromAdaptive (fn p =>
        (cCalls := !cCalls + 1; CB.rect (RC.e p, RC.ln2 p)))
      val cb1 = CI.approxBall 128 cCached
      val cn1 = !cCalls
      val cb2 = CI.approxBall 96 cCached
      val cn2 = !cCalls

      (* fromPolyRoot *)
      val sqrt2Poly = RI.fromPolyRoot ([R.fromInt ~2, R.zero, R.one],
                                       RB.fromInterval 64 (BF.fromInt 1, BF.fromInt 2))
      val cyc4Root = CI.fromPolyRoot ([R.one, R.zero, R.zero, R.zero, R.one],
                                      CB.addError2Exp (CB.fromRationalPair 64 (q (7, 10), q (7, 10)), z ~2))
      val invSqrt2 = RB.rsqrt 256 (RB.fromInt 2)

      (* fromIntegral *)
      val pi4Int = RI.fromIntegral (fn p => fn w => CB.inv p (CB.add p (CB.one, CB.sqr p w)),
                                    RI.zero, RI.one)
      val segInt = CI.fromIntegral (fn p => fn w => CB.inv p w,
                                    CI.rect (RI.one, RI.negOne),
                                    CI.rect (RI.one, RI.one))

      (* Unseparated zeros: sin(pi), exp(i*pi) + 1, sqrt(2)^2 - 2 *)
      val unsepSinPi = RI.sin RI.pi
      val unsepEuler = CI.+ (CI.exp (CI.scale (RI.pi, CI.i)), CI.one)
      val unsepSqrt2 = RI.- (RI.sqr RI.sqrt2, RI.fromInt 2)
      val threePlusUnsep = RI.+ (RI.fromInt 3, unsepSinPi)

      (* Shared-DAG 80-fold doubling bomb evaluates in O(80) via caching *)
      fun doubleChain (0, acc) = acc
        | doubleChain (k, acc) = doubleChain (k - 1, RI.+ (acc, acc))
      val dag80 = doubleChain (80, RI.sqrt2)
      val dag80Ref = RI.* (RI.powInt (RI.fromInt 2, z 80), RI.sqrt2)

      (* Deep-DAG (> 4096) raises PrecisionLimit cleanly without stack overflow *)
      fun deepChain (0, acc) = acc
        | deepChain (k, acc) = deepChain (k - 1, RI.+ (acc, RI.pi))
    in
      Expect.that ("oracle called at least once", n1 >= 1);
      Expect.that ("cached real oracle skips recompute at <= prec", n2 = n1);
      Expect.that ("cached real b1 overlaps b2/b3", RB.overlaps (b1, b2) andalso RB.overlaps (b1, b3));

      Expect.that ("cCalls >= 1", cn1 >= 1);
      Expect.that ("cached complex adaptive skips recompute at <= prec", cn2 = cn1);
      Expect.that ("cached complex overlaps", CB.overlaps (cb1, cb2));

      expectApproxEq ("fromPolyRoot sqrt2", 256, sqrt2Poly, RC.sqrt2 256);
      expectCApproxEq ("fromPolyRoot x^4+1", 256, cyc4Root, CB.rect (invSqrt2, invSqrt2));
      expectApproxEq ("fromIntegral atan(1) = pi/4", 160, pi4Int,
        RB.mul 160 (RC.pi 160, RB.fromRational 160 (q (1, 4))));
      expectCApproxEq ("fromIntegral 1/z seg = i*pi/2", 160, segInt,
        CB.rect (RB.zero, RC.halfPi 160));

      (* Budgeted comparisons must terminate honestly with NONE on unseparated zeros *)
      Expect.that ("compareAt unsep sin(pi) NONE",
        not (Option.isSome (RI.compareAt 128 (unsepSinPi, RI.zero))));
      Expect.that ("decideCompare unsep sin(pi) NONE",
        not (Option.isSome (RI.decideCompare {maxBits = 256} (unsepSinPi, RI.zero))));
      Expect.that ("signAt unsep sqrt2^2-2 NONE",
        not (Option.isSome (RI.signAt 128 unsepSqrt2)));
      Expect.that ("decideSign unsep NONE",
        not (Option.isSome (RI.decideSign {maxBits = 256} unsepSinPi)));
      Expect.that ("apartAt unsep false",
        not (RI.apartAt {maxBits = 256} (unsepSinPi, RI.zero)));
      Expect.that ("floorAt 3+sin(pi) NONE",
        not (Option.isSome (RI.floorAt {maxBits = 256} threePlusUnsep)));
      Expect.that ("ceilAt 3+sin(pi) NONE",
        not (Option.isSome (RI.ceilAt {maxBits = 256} threePlusUnsep)));
      Expect.that ("truncAt 3+sin(pi) NONE",
        not (Option.isSome (RI.truncAt {maxBits = 256} threePlusUnsep)));
      Expect.that ("roundAt 5/2+sin(pi) NONE",
        not (Option.isSome (RI.roundAt {maxBits = 256} (RI.+ (RI.fromRational (q (5, 2)), unsepSinPi)))));
      Expect.that ("ComplexInf.decideZero e^(i*pi)+1 NONE",
        not (Option.isSome (CI.decideZero {maxBits = 256} unsepEuler)));

      (* Positive separated checks *)
      Expect.that ("decideCompare (pi, e) = GREATER",
        RI.decideCompare {maxBits = 128} (RI.pi, RI.e) = SOME GREATER);
      Expect.that ("decideSign (e - sqrt2) = 1",
        RI.decideSign {maxBits = 128} (RI.- (RI.e, RI.sqrt2)) = SOME 1);
      Expect.that ("decideSign exact zero = 0",
        RI.decideSign {maxBits = 64} RI.zero = SOME 0);
      Expect.that ("apartAt (pi, e) true",
        RI.apartAt {maxBits = 128} (RI.pi, RI.e));
      Expect.that ("ComplexInf.decideZero exact 0 = true",
        CI.decideZero {maxBits = 64} CI.zero = SOME true);
      Expect.that ("ComplexInf.decideZero i = false",
        CI.decideZero {maxBits = 64} CI.i = SOME false);
      Expect.that ("ComplexInf.apartAt (pi+i, e+i) true",
        CI.apartAt {maxBits = 128} (CI.rect (RI.pi, RI.one), CI.rect (RI.e, RI.one)));

      Expect.that ("floorAt pi = 3", RI.floorAt {maxBits = 128} RI.pi = SOME (z 3));
      Expect.that ("ceilAt pi = 4", RI.ceilAt {maxBits = 128} RI.pi = SOME (z 4));
      Expect.that ("truncAt -pi = -3", RI.truncAt {maxBits = 128} (RI.~ RI.pi) = SOME (z ~3));
      Expect.that ("floorAt -pi = -4", RI.floorAt {maxBits = 128} (RI.~ RI.pi) = SOME (z ~4));
      Expect.that ("roundAt e = 3", RI.roundAt {maxBits = 128} RI.e = SOME (z 3));
      Expect.that ("roundAt 5/2 ties to even 2",
        RI.roundAt {maxBits = 64} (RI.fromRational (q (5, 2))) = SOME (z 2));
      Expect.that ("roundAt 7/2 ties to even 4",
        RI.roundAt {maxBits = 64} (RI.fromRational (q (7, 2))) = SOME (z 4));
      Expect.that ("toReal approx pi",
        Real.abs (RI.toReal RI.pi - 3.141592653589793) < 1e~14);
      Expect.that ("approxBigFloat pi overlaps",
        RB.contains (RI.approxBall 128 RI.pi, RB.fromBigFloat (RI.approxBigFloat 128 RI.pi)));
      expectApproxEq ("shared DAG 80-doubling = 2^80 * sqrt2", 128, dag80, RI.approxBall 128 dag80Ref);
      Expect.raises ("deep DAG > 4096 raises Budget",
        fn MathError.Error {kind = MathError.Budget, ...} => true | _ => false,
        fn () => RI.approxBall 64 (deepChain (4200, RI.zero)))
    end

  (* ---- 3. Formatters, REPL display globals and UTF-8 / ASCII round-trips ---- *)
  fun testFormattingAndRepl () =
    let
      val savedDigits = !RI.replDigits
      val savedMaxBits = !RI.replMaxBits
      val savedStyle = !RI.replStyle
      val savedAscii = !RI.replAscii
      val plusMinusUtf8 = "\194\177"

      val unsep = RI.sin RI.pi
      val fixedPi = RI.toDecimalFixed {digits = 10, maxBits = 128} RI.pi
      val sciE = RI.toDecimalSci {sigDigits = 8, maxBits = 128} RI.e
      val fixedUnsep = RI.toDecimalFixed {digits = 10, maxBits = 128}
        (RI.+ (RI.fromRational (q (1, 20000000000)), unsep))
      val ballStrPi = RI.toBallString {prec = 128, digits = 15} RI.pi
      val strAt12 = RI.toStringAt (12, RI.pi)

      val zPiE = CI.rect (RI.pi, RI.e)
      val cFixed = CI.toDecimalFixed {digits = 6, maxBits = 128} zPiE
      val cSci = CI.toDecimalSci {sigDigits = 6, maxBits = 128} zPiE
      val cBall = CI.toBallString {prec = 128, digits = 10} zPiE
      val cStrAt = CI.toStringAt (10, zPiE)

      val _ = RI.replDigits := 12
      val _ = RI.replMaxBits := 128
      val _ = RI.replStyle := RI.StyleBall
      val _ = RI.replAscii := false
      val replUtf8 = RI.toReplString RI.pi
      val replCUtd8 = CI.toReplString zPiE
      val _ = RI.replAscii := true
      val replAsciiStr = RI.toReplString RI.pi
      val replCAsciiStr = CI.toReplString zPiE

      val _ = RI.replStyle := RI.StyleFixed
      val replFixed = RI.toReplString RI.pi
      val _ = RI.replStyle := RI.StyleSci
      val replSci = RI.toReplString RI.e
      val _ = RI.replStyle := RI.StyleAuto
      val replAutoInt = RI.toReplString (RI.fromInt 42)
      val replAutoRat = RI.toReplString (RI.fromRational (q (7, 13)))
      val _ = RI.pretty RI.pi
      val _ = CI.pretty zPiE

      val parsedUtf8 = RB.fromString 128 ("(" ^ replUtf8 ^ ")")
      val parsedBall = RB.fromString 128 ballStrPi
      val parsedCBall = CB.fromString 128 cBall
      val parsedAscii = RB.fromString 128 ("[" ^ replAsciiStr ^ "]")

      val () =
        (RI.replDigits := savedDigits;
         RI.replMaxBits := savedMaxBits;
         RI.replStyle := savedStyle;
         RI.replAscii := savedAscii)
    in
      Expect.that ("toDecimalFixed pi starts 3.141592653",
        containsSubstr ("3.141592653", fixedPi));
      Expect.that ("toDecimalSci e starts 2.7182818",
        containsSubstr ("2.7182818", sciE));
      Expect.that ("toDecimalFixed unseparated terminates with ball",
        containsSubstr ("+/-", fixedUnsep) orelse containsSubstr (plusMinusUtf8, fixedUnsep));
      Expect.that ("toStringAt pi starts 3.14159265",
        containsSubstr ("3.14159265", strAt12));
      Expect.that ("toDecimalFixed complex contains 3.14159",
        containsSubstr ("3.14159", cFixed));
      Expect.that ("toDecimalSci complex contains 2.71828",
        containsSubstr ("2.71828", cSci));
      Expect.that ("ComplexInf.toStringAt contains 3.14159",
        containsSubstr ("3.14159", cStrAt));

      Expect.that ("replAscii=false uses UTF-8 plus-minus",
        containsSubstr (plusMinusUtf8, replUtf8) andalso containsSubstr (plusMinusUtf8, replCUtd8));
      Expect.that ("replAscii=true uses +/-",
        containsSubstr ("+/-", replAsciiStr) andalso containsSubstr ("+/-", replCAsciiStr));
      Expect.that ("StyleFixed prints 3.14159", containsSubstr ("3.14159", replFixed));
      Expect.that ("StyleSci prints 2.71828", containsSubstr ("2.71828", replSci));
      Expect.that ("StyleAuto exact int 42", replAutoInt = "42");
      Expect.that ("StyleAuto exact rat 7/13", containsSubstr ("0.53846153846", replAutoRat));

      Expect.that ("round-trip UTF-8 ball string via RealBall.fromString",
        case parsedUtf8 of
          SOME b => RB.overlaps (b, RC.pi 128)
        | NONE => false);
      Expect.that ("round-trip toBallString via RealBall.fromString",
        case parsedBall of
          SOME b => RB.overlaps (b, RC.pi 128)
        | NONE => false);
      Expect.that ("round-trip ASCII repl string via RealBall.fromString",
        case parsedAscii of
          SOME b => RB.overlaps (b, RC.pi 128)
        | NONE => false);
      Expect.that ("round-trip ComplexInf.toBallString via ComplexBall.fromString",
        case parsedCBall of
          SOME b => CB.overlaps (b, CB.rect (RC.pi 128, RC.e 128))
        | NONE => false)
    end

  (* ---- 4. Lifted constants, elementary and special functions ---- *)
  fun testLiftedFunctions () =
    let
      val p = 96
      val rHalf = RI.fromRational (q (1, 2))
      val rThird = RI.fromRational (q (1, 3))
      val rTwo = RI.fromInt 2
      val rThree = RI.fromInt 3

      (* RealInf identities across constants & elementary *)
      val pythag = RI.- (RI.+ (RI.sqr (RI.sin rHalf), RI.sqr (RI.cos rHalf)), RI.one)
      val trigSecCsc = RI.- (RI.sqr (RI.sec rHalf), RI.+ (RI.one, RI.sqr (RI.tan rHalf)))
      val trigCot = RI.- (RI.* (RI.tan rHalf, RI.cot rHalf), RI.one)
      val trigCsc = RI.- (RI.* (RI.sin rHalf, RI.csc rHalf), RI.one)
      val sinCosPi = RI.+ (RI.abs (RI.sinPi rTwo), RI.abs (RI.cosPi rHalf))
      val tanPiId = RI.- (RI.tanPi (RI.fromRational (q (1, 4))), RI.one)
      val sincId = RI.- (RI.sinc rHalf, RI./ (RI.sin rHalf, rHalf))
      val sincPiId = RI.- (RI.sincPi rHalf, RI./ (RI.sinPi rHalf, RI.* (RI.pi, rHalf)))

      val invTrig = RI.+ (RI.asin rHalf, RI.acos rHalf)
      val atan2Val = RI.atan2 (RI.negOne, RI.negOne) (* -3*pi/4 *)
      val recipTrigs = RI.- (RI.acot rTwo, RI.atan rHalf)
      val asecAcsc = RI.+ (RI.asec rTwo, RI.acsc rTwo) (* pi/2 *)

      val hypId = RI.- (RI.- (RI.sqr (RI.cosh rHalf), RI.sqr (RI.sinh rHalf)), RI.one)
      val hypTanh = RI.- (RI.* (RI.tanh rHalf, RI.coth rHalf), RI.one)
      val hypSech = RI.- (RI.sqr (RI.sech rHalf), RI.- (RI.one, RI.sqr (RI.tanh rHalf)))
      val hypCsch = RI.- (RI.* (RI.sinh rHalf, RI.csch rHalf), RI.one)
      val hypInv = RI.+ (RI.- (RI.sinh (RI.asinh rHalf), rHalf),
                         RI.+ (RI.- (RI.cosh (RI.acosh rTwo), rTwo),
                               RI.- (RI.tanh (RI.atanh rHalf), rHalf)))
      val hypRecipInv = RI.+ (RI.- (RI.acoth rTwo, RI.atanh rHalf),
                              RI.+ (RI.- (RI.asech rHalf, RI.acosh rTwo),
                                    RI.- (RI.acsch rHalf, RI.asinh rTwo)))

      val expLogs = RI.+ (RI.- (RI.expm1 RI.ln2, RI.one),
                          RI.+ (RI.- (RI.exp2 rThree, RI.fromInt 8),
                                RI.- (RI.exp10 rTwo, RI.fromInt 100)))
      val logs = RI.+ (RI.- (RI.log1p (RI.fromInt 1), RI.ln2),
                       RI.+ (RI.- (RI.log2 (RI.fromInt 8), rThree),
                             RI.+ (RI.- (RI.log10 (RI.fromInt 100), rTwo),
                                   RI.- (RI.logBase (rThree, RI.fromInt 27), rThree))))
      val agmPow = RI.+ (RI.- (RI.cbrt (RI.fromInt 27), rThree),
                         RI.+ (RI.- (RI.rootN (4, RI.fromInt 16), rTwo),
                               RI.+ (RI.- (RI.pow (rTwo, rThree), RI.fromInt 8),
                                     RI.- (RI.hypot (rThree, RI.fromInt 4), RI.fromInt 5))))
      val minMax = RI.+ (RI.- (RI.min (RI.pi, RI.e), RI.e),
                         RI.- (RI.max (RI.pi, RI.e), RI.pi))

      (* RealInf special functions *)
      val gammaRefl = RI.- (RI.* (RI.gamma rHalf, RI.rgamma rHalf), RI.one)
      val gammaHalf = RI.- (RI.sqr (RI.gamma rHalf), RI.pi)
      val lgammaId = RI.- (RI.exp (RI.lgamma rThree), rTwo)
      val digammaDiff = RI.- (RI.digamma (RI.+ (rHalf, RI.one)),
                              RI.+ (RI.digamma rHalf, RI.inv rHalf))
      val polygamma0 = RI.- (RI.polygamma (0, rHalf), RI.digamma rHalf)
      val betaId = RI.- (RI.beta (rHalf, rHalf), RI.pi)
      val lbetaId = RI.- (RI.exp (RI.lbeta (rHalf, rHalf)), RI.pi)
      val pochBin = RI.+ (RI.- (RI.risingFactorial (rTwo, 3), RI.fromInt 24),
                          RI.- (RI.binomial (RI.fromInt 5, 2), RI.fromInt 10))
      val incGamma = RI.- (RI.+ (RI.lowerGamma (rTwo, rHalf), RI.upperGamma (rTwo, rHalf)), RI.one)
      val regPQ = RI.- (RI.+ (RI.regGammaP (rTwo, rHalf), RI.regGammaQ (rTwo, rHalf)), RI.one)
      val regB = RI.- (RI.regBetaI (RI.one, rTwo, rHalf), RI.fromRational (q (3, 4)))
      val erfSum = RI.- (RI.+ (RI.erf rHalf, RI.erfc rHalf), RI.one)
      val erfInvId = RI.- (RI.erfinv (RI.erf rHalf), rHalf)
      val erfcInvId = RI.- (RI.erfcinv (RI.erfc rHalf), rHalf)
      val erfiId = RI.erfi rHalf
      val fresnelSId = RI.fresnelS rTwo
      val fresnelCId = RI.fresnelC rTwo
      val eiLi = RI.- (RI.logIntLi (RI.exp rTwo), RI.expIntEi rTwo)
      val siCi = RI.+ (RI.sinIntSi rTwo, RI.cosIntCi rTwo)
      val shiChi = RI.+ (RI.sinhIntShi rTwo, RI.coshIntChi rTwo)
      val zetaEta = RI.- (RI.apery, RI.zeta rThree)
      val eta1 = RI.- (RI.dirichletEta RI.one, RI.ln2)
      val hurwitz = RI.- (RI.hurwitzZeta (rTwo, RI.one), RI./ (RI.sqr RI.pi, RI.fromInt 6))
      val polylog2 = RI.- (RI.polylog (rTwo, rHalf),
                           RI.- (RI./ (RI.sqr RI.pi, RI.fromInt 12), RI.* (rHalf, RI.sqr RI.ln2)))
      val clausen2Pi = RI.clausen RI.tau
      val rThreeHalf = RI.* (rThree, rHalf)
      val besselWron = RI.- (RI.- (RI.* (RI.besselJ (rHalf, rTwo), RI.besselY (rThreeHalf, rTwo)),
                                   RI.* (RI.besselJ (rThreeHalf, rTwo), RI.besselY (rHalf, rTwo))),
                             RI.~ (RI./ (rTwo, RI.* (RI.pi, rTwo))))
      val besselModWron = RI.- (RI.+ (RI.* (RI.besselI (rHalf, rTwo), RI.besselK (rThreeHalf, rTwo)),
                                      RI.* (RI.besselI (rThreeHalf, rTwo), RI.besselK (rHalf, rTwo))),
                                RI.inv rTwo)
      val airyWron = RI.- (RI.- (RI.* (RI.airyAi rHalf, RI.airyBiPrime rHalf),
                                 RI.* (RI.airyAiPrime rHalf, RI.airyBi rHalf)),
                           RI.inv RI.pi)
      val polys = RI.+ (RI.- (RI.chebyshevT (3, rHalf), RI.fromRational (q (~1, 1))),
                        RI.+ (RI.- (RI.chebyshevU (2, rHalf), RI.zero),
                              RI.+ (RI.- (RI.legendreP (2, rHalf), RI.fromRational (q (~1, 8))),
                                    RI.- (RI.hermiteH (2, rHalf), RI.negOne))))
      val legQ0 = RI.- (RI.legendreQ (0, rHalf), RI.* (rHalf, RI.ln rThree))
      val lagJacGeg = RI.+ (RI.- (RI.laguerreL (1, rHalf, rHalf), RI.one),
                            RI.+ (RI.- (RI.jacobiP (0, rHalf, rThird, rHalf), RI.one),
                                  RI.- (RI.gegenbauerC (1, rThree, rHalf), rThree)))
      val ellLeg = RI.- (RI.- (RI.+ (RI.* (RI.ellipticK rHalf, RI.ellipticE rHalf),
                                     RI.* (RI.ellipticE rHalf, RI.ellipticK rHalf)),
                               RI.sqr (RI.ellipticK rHalf)),
                         RI.halfPi)
      val lambW = RI.- (RI.* (RI.lambertW (0, rTwo), RI.exp (RI.lambertW (0, rTwo))), rTwo)

      (* ComplexInf identities & special functions *)
      val z1 = CI.fromRationalPair (q (1, 2), q (1, 3))
      val z2 = CI.fromRationalPair (q (3, 4), q (~1, 4))
      val cPolar = CI.polar (rTwo, RI.halfPi) (* 2i *)
      val cAbsArg = RI.- (CI.abs cPolar, rTwo)
      val cArg = RI.- (CI.arg cPolar, RI.halfPi)
      val cConj = CI.- (CI.conj z1, CI.rect (CI.re z1, RI.~ (CI.im z1)))
      val cPowSqrt = CI.- (CI.sqr (CI.sqrt z1), z1)
      val cPowGen = CI.- (CI.pow (CI.fromInt ~1, CI.fromRational (q (1, 2))), CI.i)
      val cExpPiI = CI.+ (CI.expPiI CI.one, CI.one)
      val cExpm1Ln = CI.+ (CI.- (CI.expm1 z1, CI.- (CI.exp z1, CI.one)),
                           CI.- (CI.log1p z1, CI.ln (CI.+ (CI.one, z1))))
      val cTrig = CI.+ (CI.- (CI.+ (CI.sqr (CI.sin z1), CI.sqr (CI.cos z1)), CI.one),
                        CI.+ (CI.- (CI.* (CI.tan z1, CI.cot z1), CI.one),
                              CI.+ (CI.- (CI.* (CI.cos z1, CI.sec z1), CI.one),
                                    CI.- (CI.* (CI.sin z1, CI.csc z1), CI.one))))
      val cSinCosPi = CI.+ (CI.sinPi CI.one, CI.cosPi (CI.fromRational (q (1, 2))))
      val cTanPi = CI.- (CI.tanPi (CI.fromRational (q (1, 4))), CI.one)
      val cSinc = CI.- (CI.sinc z1, CI./ (CI.sin z1, z1))
      val cSincPiZ = CI.- (CI.sincPi z1, CI./ (CI.sinPi z1, CI.scale (RI.pi, z1)))
      val cInvTrig = CI.+ (CI.- (CI.sin (CI.asin z1), z1),
                           CI.+ (CI.- (CI.cos (CI.acos z1), z1),
                                 CI.+ (CI.- (CI.tan (CI.atan z1), z1),
                                       CI.- (CI.cot (CI.acot z1), z1))))
      val cHyp = CI.- (CI.- (CI.sqr (CI.cosh z1), CI.sqr (CI.sinh z1)), CI.one)
      val cHypInv = CI.+ (CI.- (CI.sinh (CI.asinh z1), z1),
                          CI.+ (CI.- (CI.cosh (CI.acosh z2), z2),
                                CI.- (CI.tanh (CI.atanh z1), z1)))
      val cHypCoth = CI.- (CI.* (CI.tanh z1, CI.coth z1), CI.one)

      val cGammaBeta = CI.+ (CI.- (CI.* (CI.gamma z1, CI.rgamma z1), CI.one),
                             CI.- (CI.exp (CI.lgamma z2), CI.gamma z2))
      val cDigamma = CI.- (CI.digamma (CI.+ (z1, CI.one)), CI.+ (CI.digamma z1, CI.inv z1))
      val cPoly = CI.+ (CI.- (CI.polygamma (0, z1), CI.digamma z1),
                        CI.- (CI.risingFactorial (CI.one, 3), CI.fromInt 6))
      val cBeta = CI.- (CI.beta (z1, z2),
                        CI./ (CI.* (CI.gamma z1, CI.gamma z2), CI.gamma (CI.+ (z1, z2))))
      val cIncGamma = CI.- (CI.+ (CI.lowerGamma (CI.fromInt 2, z1), CI.upperGamma (CI.fromInt 2, z1)), CI.one)
      val cErf = CI.+ (CI.- (CI.+ (CI.erf z1, CI.erfc z1), CI.one),
                       CI.- (CI.erfi z1, CI.* (CI.~ CI.i, CI.erf (CI.* (CI.i, z1)))))
      val cExpInt = CI.- (CI.expIntE1 z1, CI.expIntEn (1, z1))
      val cZeta = CI.- (CI.hurwitzZeta (z2, CI.one), CI.zeta z2)
      val cEta = CI.- (CI.dirichletEta (CI.fromInt 2),
                       CI./ (CI.sqr (CI.fromRealInf RI.pi), CI.fromInt 12))
      val cPolylog = CI.polylog (CI.fromInt 2, z1)
      val zHalf = CI.fromRational (q (1, 2))
      val zThreeHalf = CI.fromRational (q (3, 2))
      val cPi = CI.fromRealInf RI.pi
      val cBessel = CI.- (CI.- (CI.* (CI.besselJ (zHalf, z1), CI.besselY (zThreeHalf, z1)),
                                CI.* (CI.besselJ (zThreeHalf, z1), CI.besselY (zHalf, z1))),
                          CI.~ (CI./ (CI.fromInt 2, CI.* (cPi, z1))))
      val cBesselMod = CI.- (CI.+ (CI.* (CI.besselI (zHalf, z1), CI.besselK (zThreeHalf, z1)),
                                   CI.* (CI.besselI (zThreeHalf, z1), CI.besselK (zHalf, z1))),
                             CI.inv z1)
      val cAiry = CI.- (CI.- (CI.* (CI.airyAi z1, CI.airyBiPrime z1),
                              CI.* (CI.airyAiPrime z1, CI.airyBi z1)),
                        CI.inv cPi)
      val cH0f1 = CI.- (CI.hypergeom0F1 (zHalf, CI.~ (CI.scale (RI.fromRational (q (1, 4)), CI.sqr z1))),
                        CI.cos z1)
      val cH1f1 = CI.- (CI.hypergeom1F1 (CI.one, CI.fromInt 2, z1),
                        CI./ (CI.expm1 z1, z1))
      val cH2f1 = CI.- (CI.hypergeom2F1 (CI.one, CI.one, CI.fromInt 2, CI.~ z1),
                        CI./ (CI.log1p z1, z1))
      val cHPfq = CI.- (CI.hypergeomPFQ ([CI.one], [CI.fromInt 2], z1),
                        CI./ (CI.expm1 z1, z1))
      val cEll = CI.- (CI.ellipticPi (CI.zero, z1), CI.ellipticK z1)
      val cEllE = CI.ellipticE z1
      val cCarlson = CI.- (CI.carlsonRF (CI.zero, CI.- (CI.one, z1), CI.one), CI.ellipticK z1)
      val cCarlsonRDJ = CI.- (CI.carlsonRD (CI.one, CI.fromInt 2, CI.fromInt 3),
                              CI.carlsonRJ (CI.one, CI.fromInt 2, CI.fromInt 3, CI.fromInt 3))
      val tau = CI.fromRationalPair (q (1, 4), q (6, 5))
      val th0 = CI.jacobiTheta (CI.zero, tau)
      val cTheta = CI.- (CI.powInt (#t3 th0, z 4),
                         CI.+ (CI.powInt (#t2 th0, z 4), CI.powInt (#t4 th0, z 4)))
      val invs = CI.weierstrassInvariants tau
      val cWeierDelta = CI.- (#delta invs,
                              CI.- (CI.powInt (#g2 invs, z 3),
                                    CI.scale (RI.fromInt 27, CI.sqr (#g3 invs))))
      val wp = CI.weierstrassP (z1, tau)
      val wpp = CI.weierstrassPPrime (z1, tau)
      val cWeierOde = CI.- (CI.sqr wpp,
                            CI.- (CI.- (CI.scale (RI.fromInt 4, CI.powInt (wp, z 3)),
                                        CI.* (#g2 invs, wp)),
                                  #g3 invs))
      val halfC = CI.fromRational (q (1, 2))
      val cEta1 = CI.weierstrassZeta (halfC, tau)
      val cWeierZetaQ = CI.- (CI.- (CI.weierstrassZeta (CI.+ (z1, CI.one), tau),
                                    CI.weierstrassZeta (z1, tau)),
                              CI.scale (rTwo, cEta1))
      val cWeierSigQ = CI.+ (CI.weierstrassSigma (CI.+ (z1, CI.one), tau),
                             CI.* (CI.exp (CI.* (CI.scale (rTwo, cEta1), CI.+ (z1, halfC))),
                                   CI.weierstrassSigma (z1, tau)))
      val cLambW = CI.- (CI.* (CI.lambertW (0, z1), CI.exp (CI.lambertW (0, z1))), z1)
      val cAgm = RI.- (RI.agm (RI.one, RI.sqrt rHalf), RI./ (RI.halfPi, RI.ellipticK rHalf))
      val cAgmC = CI.agm (CI.one, z1)
    in
      expectApproxEq ("const pi", p, RI.pi, RC.pi p);
      expectApproxEq ("const tau", p, RI.tau, RC.tau p);
      expectApproxEq ("const halfPi", p, RI.halfPi, RC.halfPi p);
      expectApproxEq ("const e", p, RI.e, RC.e p);
      expectApproxEq ("const ln2", p, RI.ln2, RC.ln2 p);
      expectApproxEq ("const ln10", p, RI.ln10, RC.ln10 p);
      expectApproxEq ("const eulerGamma", p, RI.eulerGamma, RC.eulerGamma p);
      expectApproxEq ("const catalan", p, RI.catalan, RC.catalan p);
      expectApproxEq ("const apery", p, RI.apery, RC.apery p);
      expectApproxEq ("const goldenRatio", p, RI.goldenRatio, RC.goldenRatio p);
      expectApproxEq ("const sqrt2", p, RI.sqrt2, RC.sqrt2 p);
      expectApproxEq ("const glaisher", p, RI.glaisher, RC.glaisher p);
      expectApproxEq ("const khinchin", p, RI.khinchin, RC.khinchin p);

      expectApproxZero ("RI pythag", p, pythag);
      expectApproxZero ("RI sec/tan", p, trigSecCsc);
      expectApproxZero ("RI tan*cot", p, trigCot);
      expectApproxZero ("RI sin*csc", p, trigCsc);
      expectApproxZero ("RI sinPi/cosPi", p, sinCosPi);
      expectApproxZero ("RI tanPi(1/4)=1", p, tanPiId);
      expectApproxZero ("RI sinc", p, sincId);
      expectApproxZero ("RI sincPi", p, sincPiId);
      expectApproxEq ("RI asin+acos=pi/2", p, invTrig, RC.halfPi p);
      expectApproxEq ("RI atan2(-1,-1)=-3pi/4", p, atan2Val,
        RB.mul p (RC.pi p, RB.fromRational p (q (~3, 4))));
      expectApproxZero ("RI acot", p, recipTrigs);
      expectApproxEq ("RI asec+acsc=pi/2", p, asecAcsc, RC.halfPi p);
      expectApproxZero ("RI cosh^2-sinh^2=1", p, hypId);
      expectApproxZero ("RI tanh*coth=1", p, hypTanh);
      expectApproxZero ("RI sech^2=1-tanh^2", p, hypSech);
      expectApproxZero ("RI sinh*csch=1", p, hypCsch);
      expectApproxZero ("RI hyp inverse", p, hypInv);
      expectApproxZero ("RI hyp recip inverse", p, hypRecipInv);
      expectApproxZero ("RI expm1/exp2/exp10", p, expLogs);
      expectApproxZero ("RI logs", p, logs);
      expectApproxZero ("RI cbrt/rootN/pow/hypot", p, agmPow);
      expectApproxZero ("RI min/max", p, minMax);

      expectApproxZero ("RI gamma*rgamma=1", p, gammaRefl);
      expectApproxZero ("RI Gamma(1/2)^2=pi", p, gammaHalf);
      expectApproxZero ("RI exp(lgamma(3))=2", p, lgammaId);
      expectApproxZero ("RI digamma recurrence", p, digammaDiff);
      expectApproxZero ("RI polygamma(0)=digamma", p, polygamma0);
      expectApproxZero ("RI beta(1/2,1/2)=pi", p, betaId);
      expectApproxZero ("RI lbeta(1/2,1/2)", p, lbetaId);
      expectApproxZero ("RI poch/binom", p, pochBin);
      expectApproxZero ("RI lower+upperGamma", p, incGamma);
      expectApproxZero ("RI regP+regQ=1", p, regPQ);
      expectApproxZero ("RI regBetaI", p, regB);
      expectApproxZero ("RI erf+erfc=1", p, erfSum);
      expectApproxZero ("RI erfinv(erf(1/2))=1/2", p, erfInvId);
      expectApproxZero ("RI erfcinv(erfc(1/2))=1/2", p, erfcInvId);
      Expect.that ("RI erfi finite", RB.isFinite (RI.approxBall p erfiId));
      Expect.that ("RI fresnelS finite", RB.isFinite (RI.approxBall p fresnelSId));
      Expect.that ("RI fresnelC finite", RB.isFinite (RI.approxBall p fresnelCId));
      expectApproxZero ("RI li(exp 2)=Ei(2)", p, eiLi);
      Expect.that ("RI si+ci finite", RB.isFinite (RI.approxBall p siCi));
      Expect.that ("RI shi+chi finite", RB.isFinite (RI.approxBall p shiChi));
      expectApproxZero ("RI zeta(3)=apery", p, zetaEta);
      expectApproxZero ("RI eta(1)=ln2", p, eta1);
      expectApproxZero ("RI hurwitz(2,1)=pi^2/6", p, hurwitz);
      expectApproxZero ("RI Li2(1/2)", p, polylog2);
      expectApproxZero ("RI clausen(2pi)=0", p, clausen2Pi);
      expectApproxZero ("RI bessel J/Y wronskian", p, besselWron);
      expectApproxZero ("RI bessel I/K wronskian", p, besselModWron);
      expectApproxZero ("RI airy wronskian", p, airyWron);
      expectApproxZero ("RI ortho T/U/P/H", p, polys);
      expectApproxZero ("RI legendreQ(0, 1/2)", p, legQ0);
      expectApproxZero ("RI lag/jac/geg", p, lagJacGeg);
      expectApproxZero ("RI elliptic Legendre", p, ellLeg);
      expectApproxZero ("RI lambertW", p, lambW);

      expectApproxZero ("CI |2i|=2", p, cAbsArg);
      expectApproxZero ("CI arg(2i)=pi/2", p, cArg);
      expectCApproxZero ("CI conj", p, cConj);
      expectCApproxZero ("CI sqrt^2", p, cPowSqrt);
      expectCApproxZero ("CI (-1)^(1/2)=i", p, cPowGen);
      expectCApproxZero ("CI expPiI(1)+1=0", p, cExpPiI);
      expectCApproxZero ("CI expm1/log1p", p, cExpm1Ln);
      expectCApproxZero ("CI trig identities", p, cTrig);
      expectCApproxZero ("CI sinPi/cosPi", p, cSinCosPi);
      expectCApproxZero ("CI tanPi(1/4)=1", p, cTanPi);
      expectCApproxZero ("CI sinc", p, cSinc);
      expectCApproxZero ("CI sincPi", p, cSincPiZ);
      expectCApproxZero ("CI inv trig", p, cInvTrig);
      expectCApproxZero ("CI hyp", p, cHyp);
      expectCApproxZero ("CI inv hyp", p, cHypInv);
      expectCApproxZero ("CI tanh*coth", p, cHypCoth);
      expectCApproxZero ("CI gamma/lgamma", p, cGammaBeta);
      expectCApproxZero ("CI digamma", p, cDigamma);
      expectCApproxZero ("CI polygamma/poch", p, cPoly);
      expectCApproxZero ("CI beta", p, cBeta);
      expectCApproxZero ("CI lower+upperGamma", p, cIncGamma);
      expectCApproxZero ("CI erf/erfc/erfi", p, cErf);
      expectCApproxZero ("CI E1=En(1)", p, cExpInt);
      expectCApproxZero ("CI hurwitz=zeta", p, cZeta);
      expectCApproxZero ("CI eta(2)=pi^2/12", p, cEta);
      Expect.that ("CI polylog finite", CB.isFinite (CI.approxBall p cPolylog));
      expectCApproxZero ("CI bessel J/Y wronskian", p, cBessel);
      expectCApproxZero ("CI bessel I/K wronskian", p, cBesselMod);
      expectCApproxZero ("CI airy wronskian", p, cAiry);
      expectCApproxZero ("CI 0F1", p, cH0f1);
      expectCApproxZero ("CI 1F1", p, cH1f1);
      expectCApproxZero ("CI 2F1", p, cH2f1);
      expectCApproxZero ("CI pFq", p, cHPfq);
      expectCApproxZero ("CI ellipticPi(0)=K", p, cEll);
      Expect.that ("CI ellipticE finite", CB.isFinite (CI.approxBall p cEllE));
      expectCApproxZero ("CI carlsonRF=K", p, cCarlson);
      expectCApproxZero ("CI carlsonRD=RJ", p, cCarlsonRDJ);
      expectCApproxZero ("CI jacobiTheta quartic", p, cTheta);
      expectCApproxZero ("CI weierstrass delta", p, cWeierDelta);
      expectCApproxZero ("CI weierstrass ODE", p, cWeierOde);
      expectCApproxZero ("CI weierstrassZeta quasi-period", p, cWeierZetaQ);
      expectCApproxZero ("CI weierstrassSigma quasi-period", p, cWeierSigQ);
      expectCApproxZero ("CI lambertW", p, cLambW);
      expectApproxZero ("RI agm(1,sqrt2)=pi/K(1/2)", p, cAgm);
      Expect.that ("CI agm finite", CB.isFinite (CI.approxBall p cAgmC))
    end

  fun testAuditRegressions () =
    let
      val lazyZero = RI.fromBallOracle (fn _ => RB.zero)
      val unsepZero = RI.fromBallOracle (fn p => RB.fromMidRad (BF.zero, M.from2Exp (IntInf.fromInt (~p))))
      val zeroPi = CI.rect (RI.zero, RI.pi)
      val piZero = CI.rect (RI.pi, RI.zero)
      val zeroUnsep = CI.rect (RI.zero, unsepZero)
      val bigPow2 = RI.fromIntInf (IntInf.<< (z 1, Word.fromInt 25000))
      val ellK2 = RI.approxBall 64 (RI.ellipticK (RI.fromInt 2))
      val ellE2 = RI.approxBall 64 (RI.ellipticE (RI.fromInt 2))
      val ellE1 = RI.approxBall 64 (RI.ellipticE RI.one)
      val ellK1 = RI.approxBall 64 (RI.ellipticK RI.one)
    in
      (* RealInf.ellipticK / ellipticE real-domain checks *)
      Expect.that ("ellipticK(2) non-finite", not (RB.isFinite ellK2));
      Expect.that ("ellipticE(2) non-finite", not (RB.isFinite ellE2));
      Expect.that ("ellipticK(1) pole non-finite", not (RB.isFinite ellK1));
      Expect.that ("ellipticE(1) contains 1", RB.isFinite ellE1 andalso RB.contains (ellE1, RB.one));

      (* Lazy exact-zero scientific formatting *)
      Expect.eq (fn s => s) ("toStringAt lazyZero = 0", "0", fn () => RI.toStringAt (10, lazyZero));
      Expect.eq (fn s => s) ("toDecimalSci lazyZero = 0", "0",
        fn () => RI.toDecimalSci {sigDigits = 10, maxBits = 128} lazyZero);

      (* Large exact rational scientific formatting (fixed log10Two60) *)
      Expect.eq (fn s => s) ("toDecimalSci 2^25000", "5.622009816e7525",
        fn () => RI.toDecimalSci {sigDigits = 10, maxBits = 128} bigPow2);

      (* ComplexInf.decideZero on LazyRect (0, pi), (pi, 0), (0, unsep) *)
      Expect.that ("decideZero (0, pi) = SOME false",
        CI.decideZero {maxBits = 128} zeroPi = SOME false);
      Expect.that ("decideZero (pi, 0) = SOME false",
        CI.decideZero {maxBits = 128} piZero = SOME false);
      Expect.that ("apartAt ((0, pi), 0) = true",
        CI.apartAt {maxBits = 128} (zeroPi, CI.zero));
      Expect.that ("decideZero (0, unsep) = NONE",
        CI.decideZero {maxBits = 128} zeroUnsep = NONE);

      (* ComplexInf.fromString spaced unary signs *)
      (case CI.fromString "1 + -2i" of
         SOME c =>
           Expect.that ("ci-parse-1+-2i",
             case CI.toGaussianRatExact c of
               SOME (reQ, imQ) => R.compare (reQ, R.one) = EQUAL andalso R.compare (imQ, R.fromInt ~2) = EQUAL
             | NONE => false)
       | NONE => Expect.fail "ComplexInf.fromString failed on \"1 + -2i\"");
      (case CI.fromString "1 - -2i" of
         SOME c =>
           Expect.that ("ci-parse-1--2i",
             case CI.toGaussianRatExact c of
               SOME (reQ, imQ) => R.compare (reQ, R.one) = EQUAL andalso R.compare (imQ, R.fromInt 2) = EQUAL
             | NONE => false)
       | NONE => Expect.fail "ComplexInf.fromString failed on \"1 - -2i\"");
      (case CI.fromString "1/2 + -3/4i" of
         SOME c =>
           Expect.that ("ci-parse-1/2+-3/4i",
             case CI.toGaussianRatExact c of
               SOME (reQ, imQ) => R.compare (reQ, q (1, 2)) = EQUAL andalso R.compare (imQ, q (~3, 4)) = EQUAL
             | NONE => false)
       | NONE => Expect.fail "ComplexInf.fromString failed on \"1/2 + -3/4i\"")
    end

  val tests =
    Test.describe "realinf/realinf_complexinf"
      [Test.it "exact-fast-path" testExactFastPath,
       Test.it "demand-caching-lifting-budget" testDemandCachingLiftingAndBudget,
       Test.it "formatting-and-repl" testFormattingAndRepl,
       Test.it "lifted-functions" testLiftedFunctions,
       Test.it "audit-regressions" testAuditRegressions]
end

structure RealComplexInfTestMain = Main (struct
  val name = "realinf/realinf_complexinf"
  val tests = RealComplexInfTest.tests
end)
val () = RealComplexInfTestMain.main ()
