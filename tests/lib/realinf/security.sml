(* libraries: rational test/unit *)
(* Security & DoS bomb-resistance tests covering all 6 resource-exhaustion
 * classes from docs/plans/lib/realinf.md:
 * 1. Huge-exponent parse & scale bombs ("1e999999999999", huge mul2Exp, exp("1e100"))
 * 2. Extreme-precision (prec < 1, prec > maxPrecBits -> BudgetError) & misaligned addition
 * 3. Exponential shared-DAG (x + x x 80) & deep-expression (> maxDagDepth -> PrecisionLimit)
 * 4. Unseparated-zero (sin(pi), exp(i*pi)+1, sqrt(2)^2-2, zeta(-2)) & half-ULP tie termination
 * 5. Near-pole (gamma(~1000000), zeta(1)), divergent hypergeomPFQ, besselJ, weierstrassP, bernoulliRat
 * 6. Pathological quadrature (sin(1/x)), (x-1)^20 roots, oversized matrix, non-converging PSLQ.
 *)

structure RealInfSecurityTest =
struct
  structure M = Mag
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure CE = ComplexElem
  structure SB = SpecialBall
  structure BL = BallLinAlg
  structure BC = BallCalc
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

  (* ---- Class 1: Huge-exponent parse & scale bombs ---- *)
  fun testClass1HugeExponents () =
    let
      val hugePos = BF.fromString (64, BF.ToNearestEven, "1e999999999999")
      val hugeNeg = BF.fromString (64, BF.ToNearestEven, "1e-999999999999")
      val hugeBall = RB.fromString 64 "1e999999999999"
      val hugeBin = BF.mul2Exp (BF.one, IntInf.+ (BF.maxExpBits, z 1000000))
      val hugeExpArg = RB.fromIntInf (IntInf.pow (z 10, 100))
      val hugeExpRes = RE.exp 64 hugeExpArg
      val hugeNegExpRes = RE.exp 64 (RB.neg hugeExpArg)
    in
      Expect.that ("BF parse 1e999999999999 returns NONE", not (Option.isSome hugePos));
      Expect.that ("BF parse 1e-999999999999 returns NONE", not (Option.isSome hugeNeg));
      Expect.that ("RB parse 1e999999999999 returns NONE", not (Option.isSome hugeBall));
      Expect.that ("BF mul2Exp beyond maxExpBits non-NaN",
        BF.isInf hugeBin orelse BF.isFinite hugeBin);
      Expect.that ("RE.exp(1e100) overflows cleanly without hanging",
        not (RB.isFinite hugeExpRes));
      Expect.that ("RE.exp(-1e100) encloses 0 cleanly",
        RB.isFinite hugeNegExpRes andalso RB.containsZero hugeNegExpRes)
    end

  (* ---- Class 2: Extreme-precision & misaligned-addition bombs ---- *)
  fun testClass2PrecisionAndMisaligned () =
    let
      val bigPos = BF.from2Exp (z 100000000)
      val bigTiny = BF.from2Exp (z ~100000000)
      val sumEven = BF.add (128, BF.ToNearestEven, bigPos, bigTiny)
      val sumUp = BF.add (128, BF.ToPosInf, bigPos, bigTiny)
    in
      Expect.raises ("BF prec < 1 raises BudgetError",
        fn BF.BudgetError _ => true | _ => false,
        fn () => BF.fromRational (0, BF.ToNearestEven, R.one));
      Expect.raises ("BF prec > maxPrecBits raises BudgetError",
        fn BF.BudgetError _ => true | _ => false,
        fn () => BF.fromRational (BF.maxPrecBits + 1, BF.ToNearestEven, R.one));
      Expect.raises ("RB.add prec > maxPrecBits raises BudgetError",
        fn BF.BudgetError _ => true | _ => false,
        fn () => RB.add (BF.maxPrecBits + 1) (RB.one, RB.one));
      Expect.that ("2^10^8 + 2^-10^8 ToNearestEven = 2^10^8",
        BF.same (sumEven, bigPos));
      Expect.that ("2^10^8 + 2^-10^8 ToPosInf strictly > 2^10^8",
        BF.compare (sumUp, bigPos) = GREATER)
    end

  (* ---- Class 3: Exponential shared-DAG & deep-expression bombs ---- *)
  fun testClass3DagBombs () =
    let
      fun doubleChain (0, acc) = acc
        | doubleChain (k, acc) = doubleChain (k - 1, RI.+ (acc, acc))
      val dag80 = doubleChain (80, RI.sqrt2)
      val dag80Val = RI.approxBall 128 dag80
      val refDag80 = RB.mul2Exp (RC.sqrt2 128, z 80)

      fun deepChain (0, acc) = acc
        | deepChain (k, acc) = deepChain (k - 1, RI.+ (acc, RI.sqrt2))
    in
      Expect.that ("shared DAG 80-doublings finite", RB.isFinite dag80Val);
      Expect.that ("shared DAG 80-doublings matches 2^80 * sqrt2", RB.overlaps (dag80Val, refDag80));
      Expect.raises ("deep DAG > 4096 raises PrecisionLimit",
        fn RI.PrecisionLimit _ => true | _ => false,
        fn () => RI.approxBall 64 (deepChain (4200, RI.zero)))
    end

  (* ---- Class 4: Unseparated-zero & half-ULP tie termination bombs ---- *)
  fun testClass4UnseparatedAndHalfUlp () =
    let
      val zSinPi = RI.sin RI.pi
      val zEuler = CI.+ (CI.exp (CI.scale (RI.pi, CI.i)), CI.one)
      val zSqrt2 = RI.- (RI.sqr RI.sqrt2, RI.fromInt 2)
      val zZetaNeg2 = SB.zetaReal 128 (RB.fromInt ~2)
      val halfUlpTie = RI.+ (RI.fromRational (q (1, 2000000)), zSinPi)
      val sTie = RI.toDecimalFixed {digits = 6, maxBits = 256} halfUlpTie
      val sSinPi = RI.toStringAt (12, zSinPi)
    in
      Expect.that ("decideCompare sin(pi) terminates NONE",
        not (Option.isSome (RI.decideCompare {maxBits = 256} (zSinPi, RI.zero))));
      Expect.that ("decideSign sqrt2^2-2 terminates NONE",
        not (Option.isSome (RI.decideSign {maxBits = 256} zSqrt2)));
      Expect.that ("ComplexInf.decideZero e^(i*pi)+1 terminates NONE",
        not (Option.isSome (CI.decideZero {maxBits = 256} zEuler)));
      Expect.that ("zeta(-2) encloses 0", RB.containsZero zZetaNeg2);
      Expect.that ("half-ULP tie falls back to ball without hanging",
        containsSubstr ("+/-", sTie) orelse containsSubstr ("\194\177", sTie));
      Expect.that ("toStringAt sin(pi) terminates", String.size sSinPi > 0)
    end

  (* ---- Class 5: Near-pole, divergent-series & huge-order special bombs ---- *)
  fun testClass5SpecialBombs () =
    let
      val gamPole = SB.gammaReal 64 (RB.fromInt ~1000000)
      val zetaPole = SB.zetaReal 64 RB.one
      val h2f1Pole = SB.hypergeom2F1 64 (CB.one, CB.one, CB.fromInt 2, CB.one)
      val pfqDiv = SB.hypergeomPFQ 64 ([CB.fromInt 100, CB.fromInt 100], [CB.one], CB.fromInt 10)
      val bessHuge = SB.besselJReal 64 (RB.fromInt 1000000, RB.fromInt 1000000)
      val wpPole = SB.weierstrassP 64 (CB.zero, CB.i)
      val bernOk =
        (ignore (SB.bernoulliRat 1000000); false)
        handle BF.BudgetError _ => true
             | Domain => true
             | Size => true
    in
      Expect.that ("gamma(-1000000) indeterminate", not (RB.isFinite gamPole));
      Expect.that ("zeta(1) indeterminate", not (RB.isFinite zetaPole));
      Expect.that ("hypergeom2F1(1,1,2,1) pole non-finite", not (CB.isFinite h2f1Pole));
      Expect.that ("divergent hypergeomPFQ indeterminate", not (CB.isFinite pfqDiv));
      Expect.that ("besselJ(1e6, 1e6) sound in [-1, 1]",
        not (RB.isFinite bessHuge) orelse
        RB.overlaps (bessHuge, RB.fromInterval 64 (BF.negOne, BF.one)));
      Expect.that ("weierstrassP(0, i) pole non-finite", not (CB.isFinite wpPole));
      Expect.that ("bernoulliRat 1000000 enforces budget cleanly", bernOk)
    end

  (* ---- Class 6: Pathological quadrature, multiplicity, matrix & PSLQ bombs ---- *)
  fun testClass6NumericalBombs () =
    let
      val qRes = BC.integrateReal
        {prec = 64, relTolBits = 50, absTolBits = 50, maxEvals = 128, maxDepth = 4}
        (fn p' => fn z' => CE.sin p' (CB.inv p' z'), RB.zero, RB.one)

      (* Build (x - 1)^20 = sum_{k=0}^{20} C(20,k) (-1)^{20-k} x^k *)
      fun binom (n, k) =
        let
          fun loop (i, acc) =
            if i >= k then acc
            else loop (i + 1, IntInf.div (IntInf.* (acc, z (n - i)), z (i + 1)))
        in
          loop (0, z 1)
        end
      val mult20Coeffs = List.tabulate (21, fn k =>
        let
          val c = binom (20, k)
          val sc = if (20 - k) mod 2 = 0 then c else IntInf.~ c
        in
          R.fromIntInf sc
        end)
      val mult20Roots = BC.isolateRealPolyRoots 64 mult20Coeffs
      val pslqNone = BL.pslq {prec = 96, maxSteps = 20, maxCoeffBits = 8}
        [RB.one, RC.pi 96, RC.e 96]
    in
      Expect.that ("sin(1/x) quadrature sound in [-1, 1]",
        not (RB.isFinite qRes) orelse
        RB.overlaps (qRes, RB.fromInterval 64 (BF.negOne, BF.one)));
      Expect.eq Int.toString ("(x-1)^20 isolates 1 distinct root", 1, fn () => List.length mult20Roots);
      (case mult20Roots of
         [r] => Expect.that ("(x-1)^20 root contains 1", RB.contains (r, RB.one))
       | _ => ());
      Expect.raises ("oversized matrix > maxMatrixDim raises LinAlgError",
        fn BL.LinAlgError _ => true | _ => false,
        fn () => BL.realIdentity (BL.maxMatrixDim + 1));
      Expect.that ("non-converging PSLQ terminates NONE", not (Option.isSome pslqNone))
    end

  val tests =
    Test.describe "realinf/security"
      [Test.it "class1-huge-exponents" testClass1HugeExponents,
       Test.it "class2-precision-and-misaligned" testClass2PrecisionAndMisaligned,
       Test.it "class3-dag-bombs" testClass3DagBombs,
       Test.it "class4-unseparated-and-half-ulp" testClass4UnseparatedAndHalfUlp,
       Test.it "class5-special-bombs" testClass5SpecialBombs,
       Test.it "class6-numerical-bombs" testClass6NumericalBombs]
end

structure RealInfSecurityTestMain = Main (struct
  val name = "realinf/security"
  val tests = RealInfSecurityTest.tests
end)
val () = RealInfSecurityTestMain.main ()
