(* libraries: test/unit rational math/float math/realinf mathml mathml/eval *)
(* Unit tests for MathmlContent (OpenMath CDs, section 4.6 Pragmatic <-> Strict,
   <share> DAG/cycle handling, W3C ctop) and MathmlEval (Rat, Complex, RealBall,
   matrices, sum/product, lexical lambda, strict <cn>, symbolic diff, DoS caps)
   (docs/plans/lib/mathml.md, M4-M5). *)
structure MathmlContentEvalTests =
struct
  val check = Expect.that
  val defCfg = MathmlEval.defaultConfig

  fun parseExpr (bodyXml : string) : MathmlTypes.node =
    hd (#body (MathmlXml.parse ("<math xmlns=\"http://www.w3.org/1998/Math/MathML\">" ^ bodyXml ^ "</math>")))

  fun evalXml (bodyXml : string) : MathmlEval.value =
    MathmlEval.eval defCfg (parseExpr bodyXml)

  fun expectEvalError (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle MathmlError.Error {kind = MathmlError.EvalError, ...} => true | _ => false

  fun expectLimitError (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle MathmlError.Error {kind = MathmlError.LimitExceeded, ...} => true | _ => false

  fun isIntEq (v : MathmlEval.value, expected : int) : bool =
    case v of MathmlEval.VInt k => k = IntInf.fromInt expected | _ => false

  fun isRatEq (v : MathmlEval.value, p : int, q : int) : bool =
    case v of MathmlEval.VRat r => r = Rational.make (IntInf.fromInt p, IntInf.fromInt q) | _ => false

  fun isBoolEq (v : MathmlEval.value, expected : bool) : bool =
    case v of MathmlEval.VBool b => b = expected | _ => false

  fun isRealNear (v : MathmlEval.value, expected : real, eps : real) : bool =
    case MathmlEval.toReal v of SOME r => Real.abs (r - expected) < eps | NONE => false

  fun testPragmaticStrictAndShare () =
    let
      val prag = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><plus/><cn type=\"rational\">1<sep/>3</cn><cn type=\"rational\">1<sep/>6</cn></apply></math>"
      )
      val strictDoc = MathmlContent.documentToStrict MathmlLimits.defaults prag
      val evalRes = MathmlEval.eval defCfg (hd (#body prag))

      (* <share> DAG reuse + cycle detection (both expandShares and direct eval) *)
      val dagDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><plus/><apply id=\"s1\"><times/><cn type=\"integer\">3</cn><cn type=\"integer\">4</cn></apply><share src=\"#s1\"/></apply></math>"
      )
      val dagExp = MathmlContent.expandShares MathmlLimits.defaults dagDoc
      val dagVal = MathmlEval.eval defCfg (hd (#body dagExp))
      val dagDirectVal = MathmlEval.eval defCfg (hd (#body dagDoc))

      val cycDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply id=\"loop\"><plus/><cn type=\"integer\">1</cn><share src=\"#loop\"/></apply></math>"
      )
      val cycBlocked =
        (ignore (MathmlContent.expandShares MathmlLimits.defaults cycDoc); false)
        handle MathmlError.Error {kind = MathmlError.ShareCycle, ...} => true | _ => false
      val cycDirectBlocked =
        (ignore (MathmlEval.eval defCfg (hd (#body cycDoc))); false)
        handle MathmlError.Error {kind = MathmlError.ShareCycle, ...} => true | _ => false

      (* W3C ctop Content -> Presentation *)
      val presDoc = MathmlContent.documentToPresentation MathmlLimits.defaults prag
      val presOk =
        case #body presDoc of
          [MathmlTypes.Mrow {children = [MathmlTypes.Mfrac _, MathmlTypes.Mo _, MathmlTypes.Mfrac _], ...}] => true
        | _ => false
    in
      check ("section 4.6 Pragmatic -> Strict + exact Rational evaluation (1/3 + 1/6 = 1/2)",
             isRatEq (evalRes, 1, 2)
             andalso MathmlValidate.isValid MathmlTypes.Mathml3StrictContent strictDoc);
      check ("<share> DAG expansion (3*4 + 3*4 = 24) and cycle rejection (including direct eval)",
             isIntEq (dagVal, 24) andalso isIntEq (dagDirectVal, 24)
             andalso cycBlocked andalso cycDirectBlocked);
      check ("W3C ctop Content -> Presentation renders rationals as <mfrac>", presOk)
    end

  fun testCertifiedBallMatrixSumAndDiff () =
    let
      (* Certified 128-bit RealBall evaluation of sin(pi/6) = 0.5 *)
      val sinPi6 = parseExpr "<apply><sin/><apply><divide/><pi/><cn type=\"integer\">6</cn></apply></apply>"
      val ball = MathmlEval.evalBall {env = [], precisionBits = 128, limits = MathmlLimits.defaults} sinPi6
      val mid = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid ball)

      (* Certified 128-bit RealBall on decimal literal 0.1 encloses exact 1/10 *)
      val bDec = MathmlEval.evalBall {env = [], precisionBits = 128, limits = MathmlLimits.defaults}
        (parseExpr "<cn type=\"real\">0.1</cn>")
      val bTenth = RealBall.fromRational 128 (Rational.make (IntInf.fromInt 1, IntInf.fromInt 10))
      val decOverlaps = RealBall.overlaps (bDec, bTenth)

      (* Certified RealBall on negative/zero base integer powers, odd roots, hyperbolic & inverse trig *)
      val bNegPow = MathmlEval.evalBall {env = [], precisionBits = 128, limits = MathmlLimits.defaults}
        (parseExpr "<apply><power/><cn type=\"integer\">-2</cn><cn type=\"integer\">3</cn></apply>")
      val bZeroPow = MathmlEval.evalBall {env = [], precisionBits = 128, limits = MathmlLimits.defaults}
        (parseExpr "<apply><power/><cn type=\"integer\">0</cn><cn type=\"integer\">0</cn></apply>")
      val bCubeRoot = MathmlEval.evalBall {env = [], precisionBits = 128, limits = MathmlLimits.defaults}
        (parseExpr "<apply><root/><degree><cn type=\"integer\">3</cn></degree><cn type=\"integer\">-8</cn></apply>")
      val bSinh = MathmlEval.evalBall {env = [], precisionBits = 128, limits = MathmlLimits.defaults}
        (parseExpr "<apply><sinh/><cn type=\"integer\">1</cn></apply>")
      val bAsin = MathmlEval.evalBall {env = [], precisionBits = 128, limits = MathmlLimits.defaults}
        (parseExpr "<apply><arcsin/><cn type=\"rational\">1<sep/>2</cn></apply>")

      (* Sum_{k=1}^{10} k^2 = 385 *)
      val sumVal = evalXml (
        "<apply><sum/><bvar><ci>k</ci></bvar><lowlimit><cn type=\"integer\">1</cn></lowlimit><uplimit><cn type=\"integer\">10</cn></uplimit>"
        ^ "<apply><power/><ci>k</ci><cn type=\"integer\">2</cn></apply></apply>"
      )

      (* 2x2 Matrix determinant det([[3, 8], [4, 6]]) = 18 - 32 = -14 *)
      val detVal = evalXml (
        "<apply><determinant/><matrix><matrixrow><cn type=\"integer\">3</cn><cn type=\"integer\">8</cn></matrixrow>"
        ^ "<matrixrow><cn type=\"integer\">4</cn><cn type=\"integer\">6</cn></matrixrow></matrix></apply>"
      )

      (* Symbolic differentiation: d/dx (x^3 + sin(x)) evaluated at x = 2 -> 3*4 + cos(2) *)
      val fExpr = parseExpr "<apply><plus/><apply><power/><ci>x</ci><cn type=\"integer\">3</cn></apply><apply><sin/><ci>x</ci></apply></apply>"
      val df = MathmlEval.diff {var = "x"} fExpr
      val dfAt2 = MathmlEval.eval {env = [("x", MathmlEval.VReal 2.0)], precisionBits = 0, limits = MathmlLimits.defaults} df
      val expDf = 12.0 + Math.cos 2.0
    in
      check ("Certified 128-bit RealBall evaluation of sin(pi/6) = 0.5 and exact decimal 0.1 enclosure",
             Real.abs (mid - 0.5) < 1e~12 andalso decOverlaps);
      check ("Certified RealBall handles (-2)^3=-8, 0^0=1, cbrt(-8)=-2, sinh(1), arcsin(1/2)",
             RealBall.containsInt (bNegPow, IntInf.fromInt ~8)
             andalso RealBall.containsInt (bZeroPow, IntInf.fromInt 1)
             andalso RealBall.containsInt (bCubeRoot, IntInf.fromInt ~2)
             andalso Real.abs (RealBall.toReal bSinh - Math.sinh 1.0) < 1e~12
             andalso Real.abs (RealBall.toReal bAsin - Math.pi / 6.0) < 1e~12);
      check ("Bounded integer summation sum_{k=1..10} k^2 = 385", isIntEq (sumVal, 385));
      check ("Matrix determinant det([[3,8],[4,6]]) = -14", isIntEq (detVal, ~14));
      check ("Symbolic diff d/dx(x^3 + sin(x)) at x=2 matches 12 + cos(2)",
             isRealNear (dfAt2, expDf, 1e~10))
    end

  fun testArithmeticNumericLiteralsAndEdgeCases () =
    let
      (* Exact powers, 0^0, negative integer exponents, O(1) +/-1 and 0 powers *)
      val p00 = evalXml "<apply><power/><cn type=\"integer\">0</cn><cn type=\"integer\">0</cn></apply>"
      val pNeg = evalXml "<apply><power/><cn type=\"integer\">2</cn><cn type=\"integer\">-3</cn></apply>"
      val pRat = evalXml "<apply><power/><cn type=\"rational\">3<sep/>2</cn><cn type=\"integer\">3</cn></apply>"
      val pNegOneHuge = evalXml "<apply><power/><cn type=\"integer\">-1</cn><cn type=\"integer\">1000000001</cn></apply>"
      val pZeroHuge = evalXml "<apply><power/><cn type=\"integer\">0</cn><cn type=\"integer\">1000000000</cn></apply>"

      (* quotient, rem (OpenMath integer1 truncated-toward-zero sign rule), factorof, n-ary gcd/lcm *)
      val qNeg = evalXml "<apply><quotient/><cn type=\"integer\">-7</cn><cn type=\"integer\">3</cn></apply>"
      val rNeg = evalXml "<apply><rem/><cn type=\"integer\">-7</cn><cn type=\"integer\">3</cn></apply>"
      val facT = evalXml "<apply><factorof/><cn type=\"integer\">3</cn><cn type=\"integer\">12</cn></apply>"
      val facF = evalXml "<apply><factorof/><cn type=\"integer\">5</cn><cn type=\"integer\">12</cn></apply>"
      val gcd3 = evalXml "<apply><gcd/><cn type=\"integer\">12</cn><cn type=\"integer\">18</cn><cn type=\"integer\">30</cn></apply>"
      val lcm3 = evalXml "<apply><lcm/><cn type=\"integer\">4</cn><cn type=\"integer\">6</cn><cn type=\"integer\">15</cn></apply>"

      (* Odd root of negative real *)
      val cbrtNeg = evalXml "<apply><root/><degree><cn type=\"integer\">3</cn></degree><cn type=\"integer\">-8</cn></apply>"

      (* Exact floor/ceiling on large rational/integer without float truncation or Int.Overflow *)
      val ceilBigRat = evalXml (
        "<apply><ceiling/><apply><divide/>"
        ^ "<cn type=\"integer\">100000000000000000001</cn>"
        ^ "<cn type=\"integer\">100000000000000000000</cn></apply></apply>"
      )
      val floorBigInt = evalXml "<apply><floor/><cn type=\"integer\">10000000000000000000000000</cn></apply>"

      (* Strict <cn> base, hexdouble, scientific notation ("1.e5", ".5", "1.") *)
      val hexInt = evalXml "<cn type=\"integer\" base=\"16\">FF</cn>"
      val binInt = evalXml "<cn type=\"integer\" base=\"2\">-1011</cn>"
      val binReal = evalXml "<cn type=\"real\" base=\"2\">101.1</cn>"
      val sciDot = evalXml "<cn>1.e5</cn>"
      val leadDot = evalXml "<cn>.5</cn>"
      val trailDot = evalXml "<cn>1.</cn>"
      val hexDbl1 = evalXml "<cn type=\"hexdouble\">3FF0000000000000</cn>"
      val hexDblNeg = evalXml "<cn type=\"hexdouble\">C004000000000000</cn>"
      val badLitsRejected =
        expectEvalError (fn () => evalXml "<cn type=\"integer\">3abc</cn>")
        andalso expectEvalError (fn () => evalXml "<cn type=\"integer\">1-2</cn>")
        andalso expectEvalError (fn () => evalXml "<cn type=\"integer\">1+2</cn>")
        andalso expectEvalError (fn () => evalXml "<cn type=\"integer\">~5</cn>")
        andalso expectEvalError (fn () => evalXml "<cn>.</cn>")
        andalso expectEvalError (fn () => evalXml "<cn>.e5</cn>")
        andalso expectEvalError (fn () => evalXml "<cn>1.2xyz</cn>")

      (* Constants: infinity, notanumber, eulergamma, exponentiale, imaginaryi *)
      val infEqInf = evalXml "<apply><eq/><infinity/><infinity/></apply>"
      val nanEqNan = evalXml "<apply><eq/><notanumber/><notanumber/></apply>"
      val nanNeqNan = evalXml "<apply><neq/><notanumber/><notanumber/></apply>"
      val nanMax = evalXml "<apply><max/><notanumber/><cn>5</cn></apply>"
      val nanLt = evalXml "<apply><lt/><notanumber/><cn>1</cn></apply>"
      val gammaVal = evalXml "<eulergamma/>"

      (* Division by zero errors *)
      val divZeroErrors =
        expectEvalError (fn () => evalXml "<apply><divide/><cn type=\"integer\">1</cn><cn type=\"integer\">0</cn></apply>")
        andalso expectEvalError (fn () => evalXml "<apply><power/><cn type=\"integer\">0</cn><cn type=\"integer\">-1</cn></apply>")
        andalso expectEvalError (fn () => evalXml "<apply><quotient/><cn type=\"integer\">5</cn><cn type=\"integer\">0</cn></apply>")
        andalso expectEvalError (fn () => evalXml "<apply><rem/><cn type=\"integer\">5</cn><cn type=\"integer\">0</cn></apply>")
        andalso expectEvalError (fn () => evalXml "<apply><root/><degree><cn type=\"integer\">0</cn></degree><cn type=\"integer\">8</cn></apply>")
    in
      check ("exact powers (0^0=1, 2^-3=1/8, (3/2)^3=27/8, (-1)^(10^9+1)=-1, 0^(10^9)=0)",
             isIntEq (p00, 1) andalso isRatEq (pNeg, 1, 8) andalso isRatEq (pRat, 27, 8)
             andalso isIntEq (pNegOneHuge, ~1) andalso isIntEq (pZeroHuge, 0));
      check ("quotient(-7,3)=-2, rem(-7,3)=-1, factorof, n-ary gcd=6, n-ary lcm=60, cbrt(-8)=-2",
             isIntEq (qNeg, ~2) andalso isIntEq (rNeg, ~1)
             andalso isBoolEq (facT, true) andalso isBoolEq (facF, false)
             andalso isIntEq (gcd3, 6) andalso isIntEq (lcm3, 60)
             andalso isRealNear (cbrtNeg, ~2.0, 1e~12));
      check ("exact floor/ceiling on large rationals and big integers",
             isIntEq (ceilBigRat, 2)
             andalso (case floorBigInt of MathmlEval.VInt k => IntInf.toString k = "10000000000000000000000000" | _ => false));
      check ("strict <cn> base/hexdouble/decimal parsing (1.e5, .5, 1., base 2/16, hexdouble) and rejection of junk",
             isIntEq (hexInt, 255) andalso isIntEq (binInt, ~11)
             andalso isRealNear (binReal, 5.5, 1e~12)
             andalso isRealNear (sciDot, 100000.0, 1e~9)
             andalso isRealNear (leadDot, 0.5, 1e~12)
             andalso isRealNear (trailDot, 1.0, 1e~12)
             andalso isRealNear (hexDbl1, 1.0, 1e~15)
             andalso isRealNear (hexDblNeg, ~2.5, 1e~15)
             andalso badLitsRejected);
      check ("IEEE NaN/Inf/eulergamma semantics and division-by-zero EvalError checks",
             isBoolEq (infEqInf, true) andalso isBoolEq (nanEqNan, false)
             andalso isBoolEq (nanNeqNan, true) andalso isBoolEq (nanLt, false)
             andalso (case nanMax of MathmlEval.VReal x => Real.isNan x | _ => false)
             andalso isRealNear (gammaVal, 0.5772156649, 1e~8)
             andalso divZeroErrors)
    end

  fun testRelationsLogicPiecewiseComplexLinAlgSets () =
    let
      (* Chained n-ary relations & exact large integer comparison *)
      val ltTrue = evalXml "<apply><lt/><cn type=\"integer\">1</cn><cn type=\"integer\">2</cn><cn type=\"integer\">3</cn></apply>"
      val ltFalse = evalXml "<apply><lt/><cn type=\"integer\">1</cn><cn type=\"integer\">3</cn><cn type=\"integer\">2</cn></apply>"
      val leqTrue = evalXml "<apply><leq/><cn type=\"integer\">1</cn><cn type=\"integer\">2</cn><cn type=\"integer\">2</cn><cn type=\"integer\">3</cn></apply>"
      val eqBigFalse = evalXml "<apply><eq/><cn type=\"integer\">100000000000000000000</cn><cn type=\"integer\">100000000000000000001</cn></apply>"
      val ltBigTrue = evalXml "<apply><lt/><cn type=\"integer\">100000000000000000000</cn><cn type=\"integer\">100000000000000000001</cn></apply>"

      (* Logic: xor, equivalent, implies *)
      val xorEven = evalXml "<apply><xor/><true/><false/><true/></apply>"
      val xorOdd = evalXml "<apply><xor/><true/><false/><false/></apply>"
      val equivT = evalXml "<apply><equivalent/><false/><false/></apply>"

      (* Piecewise with <otherwise> appearing BEFORE matching <piece> *)
      val pwVal = evalXml (
        "<piecewise>"
        ^ "<otherwise><cn type=\"integer\">99</cn></otherwise>"
        ^ "<piece><cn type=\"integer\">42</cn><apply><gt/><cn type=\"integer\">5</cn><cn type=\"integer\">2</cn></apply></piece>"
        ^ "</piecewise>"
      )

      (* Complex numbers: i^2 = -1, exp(i*pi) + 1 = 0, conjugate, real, imaginary, abs *)
      val iSq = evalXml "<apply><power/><imaginaryi/><cn type=\"integer\">2</cn></apply>"
      val eulerId = evalXml "<apply><plus/><apply><exp/><apply><times/><imaginaryi/><pi/></apply></apply><cn type=\"integer\">1</cn></apply>"
      val zConjIm = evalXml "<apply><imaginary/><apply><conjugate/><cn type=\"complex-cartesian\">3<sep/>4</cn></apply></apply>"
      val zAbs = evalXml "<apply><abs/><cn type=\"complex-cartesian\">3<sep/>4</cn></apply>"

      (* O(n^3) 10x10 Bareiss integer determinant (upper-triangular diag 1..10 with row 0 <-> row 9 swap = -10! = -3628800) *)
      val mat10Rows =
        let
          fun mkRow i =
            let
              val effI = if i = 0 then 9 else if i = 9 then 0 else i
              fun mkCol j =
                if j = effI then MathmlEval.VInt (IntInf.fromInt (effI + 1))
                else if j > effI then MathmlEval.VInt (IntInf.fromInt 1)
                else MathmlEval.VInt (IntInf.fromInt 0)
            in List.tabulate (10, mkCol) end
        in List.tabulate (10, mkRow) end
      val det10 = MathmlEval.eval
        {env = [("M", MathmlEval.VMatrix mat10Rows)], precisionBits = 0, limits = MathmlLimits.defaults}
        (parseExpr "<apply><determinant/><ci>M</ci></apply>")

      (* Non-square matrix determinant rejected *)
      val nonSquareErr = expectEvalError (fn () =>
        MathmlEval.eval
          {env = [("M", MathmlEval.VMatrix [[MathmlEval.VInt (IntInf.fromInt 1), MathmlEval.VInt (IntInf.fromInt 2)]])],
           precisionBits = 0, limits = MathmlLimits.defaults}
          (parseExpr "<apply><determinant/><ci>M</ci></apply>"))

      (* transpose, outerproduct, vectorproduct, selector, scalarproduct mismatch *)
      val trVal = evalXml (
        "<apply><transpose/><matrix>"
        ^ "<matrixrow><cn type=\"integer\">1</cn><cn type=\"integer\">2</cn><cn type=\"integer\">3</cn></matrixrow>"
        ^ "<matrixrow><cn type=\"integer\">4</cn><cn type=\"integer\">5</cn><cn type=\"integer\">6</cn></matrixrow>"
        ^ "</matrix></apply>"
      )
      val crossVal = evalXml (
        "<apply><vectorproduct/>"
        ^ "<vector><cn type=\"integer\">1</cn><cn type=\"integer\">0</cn><cn type=\"integer\">0</cn></vector>"
        ^ "<vector><cn type=\"integer\">0</cn><cn type=\"integer\">1</cn><cn type=\"integer\">0</cn></vector>"
        ^ "</apply>"
      )
      val outerVal = evalXml (
        "<apply><outerproduct/>"
        ^ "<vector><cn type=\"integer\">2</cn><cn type=\"integer\">3</cn></vector>"
        ^ "<vector><cn type=\"integer\">4</cn><cn type=\"integer\">5</cn></vector>"
        ^ "</apply>"
      )
      val selVal = evalXml "<apply><selector/><vector><cn type=\"integer\">10</cn><cn type=\"integer\">20</cn><cn type=\"integer\">30</cn></vector><cn type=\"integer\">2</cn></apply>"
      val dotMismatchErr = expectEvalError (fn () => evalXml (
        "<apply><scalarproduct/>"
        ^ "<vector><cn type=\"integer\">1</cn><cn type=\"integer\">2</cn></vector>"
        ^ "<vector><cn type=\"integer\">3</cn></vector></apply>"
      ))

      (* Sets deduplication + operations *)
      val cardDup = evalXml "<apply><card/><set><cn type=\"integer\">1</cn><cn type=\"integer\">2</cn><cn type=\"integer\">1</cn></set></apply>"
      val interCard = evalXml (
        "<apply><card/><apply><intersect/>"
        ^ "<set><cn type=\"integer\">1</cn><cn type=\"integer\">2</cn><cn type=\"integer\">3</cn></set>"
        ^ "<set><cn type=\"integer\">2</cn><cn type=\"integer\">3</cn><cn type=\"integer\">4</cn></set>"
        ^ "</apply></apply>"
      )
      val subTrue = evalXml (
        "<apply><prsubset/>"
        ^ "<set><cn type=\"integer\">1</cn><cn type=\"integer\">2</cn></set>"
        ^ "<set><cn type=\"integer\">1</cn><cn type=\"integer\">2</cn><cn type=\"integer\">3</cn></set></apply>"
      )
    in
      check ("chained n-ary relations and exact large-integer equality/ordering",
             isBoolEq (ltTrue, true) andalso isBoolEq (ltFalse, false)
             andalso isBoolEq (leqTrue, true) andalso isBoolEq (eqBigFalse, false)
             andalso isBoolEq (ltBigTrue, true));
      check ("logic xor/equivalent and piecewise preferring matching <piece> over earlier <otherwise>",
             isBoolEq (xorEven, false) andalso isBoolEq (xorOdd, true)
             andalso isBoolEq (equivT, true) andalso isIntEq (pwVal, 42));
      check ("complex arithmetic: i^2=-1, exp(i*pi)+1=0, conjugate, abs",
             isRealNear (iSq, ~1.0, 1e~12)
             andalso (case eulerId of MathmlEval.VComplex z => Complex.abs z < 1e~12 | _ => false)
             andalso isRealNear (zConjIm, ~4.0, 1e~12)
             andalso isRealNear (zAbs, 5.0, 1e~12));
      check ("O(n^3) Bareiss 10x10 integer determinant = -3628800 and non-square rejected",
             isIntEq (det10, ~3628800) andalso nonSquareErr);
      check ("transpose, vectorproduct, outerproduct, selector, and scalarproduct mismatch error",
             (case trVal of MathmlEval.VMatrix [r1, r2, r3] => length r1 = 2 andalso length r2 = 2 andalso length r3 = 2 | _ => false)
             andalso (case crossVal of MathmlEval.VVector [x, y, z] => isIntEq (x, 0) andalso isIntEq (y, 0) andalso isIntEq (z, 1) | _ => false)
             andalso (case outerVal of MathmlEval.VMatrix [[a, b], [c, d]] => isIntEq (a, 8) andalso isIntEq (b, 10) andalso isIntEq (c, 12) andalso isIntEq (d, 15) | _ => false)
             andalso isIntEq (selVal, 20)
             andalso dotMismatchErr);
      check ("set deduplication (card({1,2,1})=2), intersect, and prsubset",
             isIntEq (cardDup, 2) andalso isIntEq (interCard, 2) andalso isBoolEq (subTrue, true))
    end

  fun testLambdaHygieneSumConditionAndDiffSimplify () =
    let
      (* Lexical capture / hygiene: env={y=10}, ((lambda f. ((lambda y. f(y)) 5)) (lambda x. x + y)) = 5 + 10 = 15 *)
      val hygieneExpr = parseExpr (
        "<apply>"
        ^ "<lambda><bvar><ci>f</ci></bvar>"
        ^   "<apply><lambda><bvar><ci>y</ci></bvar><apply><ci>f</ci><ci>y</ci></apply></lambda><cn type=\"integer\">5</cn></apply>"
        ^ "</lambda>"
        ^ "<lambda><bvar><ci>x</ci></bvar><apply><plus/><ci>x</ci><ci>y</ci></apply></lambda>"
        ^ "</apply>"
      )
      val hygieneVal = MathmlEval.eval
        {env = [("y", MathmlEval.VInt (IntInf.fromInt 10))], precisionBits = 0, limits = MathmlLimits.defaults}
        hygieneExpr

      (* Curried lambda with shadowing: env={x=100}, ((lambda x. lambda y. x + y) 3) 4 = 7 *)
      val curryExpr = parseExpr (
        "<apply><apply>"
        ^ "<lambda><bvar><ci>x</ci></bvar><lambda><bvar><ci>y</ci></bvar><apply><plus/><ci>x</ci><ci>y</ci></apply></lambda></lambda>"
        ^ "<cn type=\"integer\">3</cn></apply><cn type=\"integer\">4</cn></apply>"
      )
      val curryVal = MathmlEval.eval
        {env = [("x", MathmlEval.VInt (IntInf.fromInt 100))], precisionBits = 0, limits = MathmlLimits.defaults}
        curryExpr

      (* sum with <condition>: sum_{k=1..10, rem(k,2)=0} k = 2+4+6+8+10 = 30 *)
      val sumCond = evalXml (
        "<apply><sum/><bvar><ci>k</ci></bvar>"
        ^ "<lowlimit><cn type=\"integer\">1</cn></lowlimit><uplimit><cn type=\"integer\">10</cn></uplimit>"
        ^ "<condition><apply><eq/><apply><rem/><ci>k</ci><cn type=\"integer\">2</cn></apply><cn type=\"integer\">0</cn></apply></condition>"
        ^ "<ci>k</ci></apply>"
      )

      (* sum with <domainofapplication><set>2, 5, 7</set></domainofapplication> = 14 *)
      val sumDom = evalXml (
        "<apply><sum/><bvar><ci>v</ci></bvar>"
        ^ "<domainofapplication><set><cn type=\"integer\">2</cn><cn type=\"integer\">5</cn><cn type=\"integer\">7</cn></set></domainofapplication>"
        ^ "<ci>v</ci></apply>"
      )

      (* product_{k=1..5} k = 120 *)
      val prodVal = evalXml (
        "<apply><product/><bvar><ci>k</ci></bvar>"
        ^ "<lowlimit><cn type=\"integer\">1</cn></lowlimit><uplimit><cn type=\"integer\">5</cn></uplimit>"
        ^ "<ci>k</ci></apply>"
      )

      (* Symbolic diff: n-ary product d/dx(2*x*y) = 2*y; d/dx(2^x) at 3 = 8*ln(2); d/dx(x^x) at 2 = 4*(ln(2)+1); d/dx(tan x) at 0.5 *)
      val dProd = MathmlEval.diff {var = "x"} (parseExpr "<apply><times/><cn type=\"integer\">2</cn><ci>x</ci><ci>y</ci></apply>")
      val dProdVal = MathmlEval.eval {env = [("x", MathmlEval.VInt (IntInf.fromInt 7)), ("y", MathmlEval.VInt (IntInf.fromInt 5))], precisionBits = 0, limits = MathmlLimits.defaults} dProd

      val dExp2 = MathmlEval.diff {var = "x"} (parseExpr "<apply><power/><cn type=\"integer\">2</cn><ci>x</ci></apply>")
      val dExp2At3 = MathmlEval.eval {env = [("x", MathmlEval.VReal 3.0)], precisionBits = 0, limits = MathmlLimits.defaults} dExp2

      val dXX = MathmlEval.diff {var = "x"} (parseExpr "<apply><power/><ci>x</ci><ci>x</ci></apply>")
      val dXXAt2 = MathmlEval.eval {env = [("x", MathmlEval.VReal 2.0)], precisionBits = 0, limits = MathmlLimits.defaults} dXX

      val dTan = MathmlEval.diff {var = "x"} (parseExpr "<apply><tan/><ci>x</ci></apply>")
      val dTanAtHalf = MathmlEval.eval {env = [("x", MathmlEval.VReal 0.5)], precisionBits = 0, limits = MathmlLimits.defaults} dTan

      (* Constant folding in simplify *)
      val foldedPlus = MathmlEval.simplify (parseExpr "<apply><plus/><cn type=\"integer\">2</cn><cn type=\"integer\">3</cn></apply>")
      val foldedTimes = MathmlEval.simplify (parseExpr "<apply><times/><cn type=\"integer\">3</cn><cn type=\"integer\">4</cn></apply>")
      val foldedSubSelf = MathmlEval.simplify (parseExpr "<apply><minus/><ci>x</ci><ci>x</ci></apply>")
    in
      check ("lambda lexical closure avoids dynamic variable capture (15) and handles currying/shadowing (7)",
             isIntEq (hygieneVal, 15) andalso isIntEq (curryVal, 7));
      check ("sum with <condition> (30), <domainofapplication> set (14), and product (120)",
             isIntEq (sumCond, 30) andalso isIntEq (sumDom, 14) andalso isIntEq (prodVal, 120));
      check ("symbolic diff handles n-ary times, 2^x, x^x, and tan(x)",
             isIntEq (dProdVal, 10)
             andalso isRealNear (dExp2At3, 8.0 * Math.ln 2.0, 1e~10)
             andalso isRealNear (dXXAt2, 4.0 * (Math.ln 2.0 + 1.0), 1e~10)
             andalso isRealNear (dTanAtHalf, 1.0 / (Math.cos 0.5 * Math.cos 0.5), 1e~10));
      check ("simplify folds integer constants and cancels x - x -> 0",
             (case foldedPlus of MathmlTypes.Cn {parts = ["5"], ...} => true | _ => false)
             andalso (case foldedTimes of MathmlTypes.Cn {parts = ["12"], ...} => true | _ => false)
             andalso (case foldedSubSelf of MathmlTypes.Cn {parts = ["0"], ...} => true | _ => false))
    end

  fun testSecurityAndDoSBounds () =
    let
      (* Huge exponentiation & chained bit-explosion blocked before OOM *)
      val hugePow1 = expectLimitError (fn () =>
        evalXml "<apply><power/><cn type=\"integer\">2</cn><cn type=\"integer\">1000000000</cn></apply>")
      val hugePow2 = expectLimitError (fn () =>
        evalXml "<apply><power/><apply><power/><cn type=\"integer\">2</cn><cn type=\"integer\">10000</cn></apply><cn type=\"integer\">10000</cn></apply>")

      (* Huge factorial blocked cleanly (no IntInf.toInt Overflow) *)
      val hugeFact = expectLimitError (fn () =>
        evalXml "<apply><factorial/><cn type=\"integer\">100000000000000000000</cn></apply>")

      (* Huge sum range rejected immediately in O(1) *)
      val hugeSum = expectLimitError (fn () =>
        evalXml "<apply><sum/><bvar><ci>i</ci></bvar><lowlimit><cn type=\"integer\">1</cn></lowlimit><uplimit><cn type=\"integer\">1000000000</cn></uplimit><ci>i</ci></apply>")

      (* Huge precisionBits rejected cleanly *)
      val hugePrec = expectLimitError (fn () =>
        MathmlEval.evalBall {env = [], precisionBits = 1000000, limits = MathmlLimits.defaults}
          (parseExpr "<cn type=\"integer\">1</cn>"))

      (* Type mismatches raise MathmlError.EvalError (never uncaught Option.Option) *)
      val typeErrors =
        expectEvalError (fn () => evalXml "<apply><plus/><true/><cn type=\"integer\">1</cn></apply>")
        andalso expectEvalError (fn () => evalXml "<apply><sin/><true/></apply>")
        andalso expectEvalError (fn () => evalXml "<apply><lt/><true/><cn type=\"integer\">1</cn></apply>")
    in
      check ("exponentiation bit-explosion, huge factorial, huge sum, and huge precisionBits raise LimitExceeded",
             hugePow1 andalso hugePow2 andalso hugeFact andalso hugeSum andalso hugePrec);
      check ("type mismatches raise MathmlError.EvalError instead of uncaught Option.Option", typeErrors)
    end

  val tests =
    Test.describe "mathml/content_and_eval"
      [Test.it "pragmatic-strict-share-and-ctop" testPragmaticStrictAndShare,
       Test.it "certified-ball-matrix-sum-and-diff" testCertifiedBallMatrixSumAndDiff,
       Test.it "arithmetic-numeric-literals-and-edge-cases" testArithmeticNumericLiteralsAndEdgeCases,
       Test.it "relations-logic-piecewise-complex-linalg-sets" testRelationsLogicPiecewiseComplexLinAlgSets,
       Test.it "lambda-hygiene-sum-condition-and-diff-simplify" testLambdaHygieneSumConditionAndDiffSimplify,
       Test.it "security-and-dos-bounds" testSecurityAndDoSBounds]
end

structure MathmlContentEvalMain = Main (struct val name = "mathml/content_and_eval" val tests = MathmlContentEvalTests.tests end)
val () = MathmlContentEvalMain.main ()
