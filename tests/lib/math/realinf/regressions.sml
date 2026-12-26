(* libraries: rational test/unit *)
(* Regression tests for RealInf / ComplexInf resource-budget and DAG-depth bugs. *)

structure RealInfRegressionsTest =
struct
  structure M = Mag
  structure BF = BigFloat
  structure RB = RealBall
  structure RC = RealConst
  structure RI = RealInf
  structure CI = ComplexInf
  structure Q = Rational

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

  fun testHugeExpFixedAndRounding () =
    let
      val hugeLazy = RI.exp (RI.fromInt 20000000)
      val hugePow = RI.powInt (RI.fromInt 2, IntInf.fromInt 20000000)
      val hugeCLazy = CI.exp (CI.fromInt 20000000)

      fun checkFmt (label, f) =
        let
          val ok =
            (let val s = f ()
             in containsSubstr ("+/-", s) orelse containsSubstr ("\194\177", s) end)
            handle RI.PrecisionLimit _ => true
                 | BF.BudgetError _ => false
        in
          Expect.that (label, ok)
        end

      fun checkOpt (label, f) =
        let
          val ok =
            (case f () of
               NONE => true
             | SOME _ => false)
            handle RI.PrecisionLimit _ => true
                 | BF.BudgetError _ => false
        in
          Expect.that (label, ok)
        end
    in
      checkFmt ("RI.toDecimalFixed exp(2e7) handles >maxPrecBits without BudgetError",
        fn () => RI.toDecimalFixed {digits = 2, maxBits = 128} hugeLazy);
      checkFmt ("RI.toDecimalFixed 2^2e7 handles >maxPrecBits without BudgetError",
        fn () => RI.toDecimalFixed {digits = 0, maxBits = 128} hugePow);
      checkFmt ("CI.toDecimalFixed exp(2e7) handles >maxPrecBits without BudgetError",
        fn () => CI.toDecimalFixed {digits = 2, maxBits = 128} hugeCLazy);
      checkOpt ("RI.floorAt exp(2e7) returns NONE or PrecisionLimit without BudgetError",
        fn () => RI.floorAt {maxBits = 128} hugeLazy);
      checkOpt ("RI.ceilAt exp(2e7) returns NONE or PrecisionLimit without BudgetError",
        fn () => RI.ceilAt {maxBits = 128} hugeLazy);
      checkOpt ("RI.truncAt exp(2e7) returns NONE or PrecisionLimit without BudgetError",
        fn () => RI.truncAt {maxBits = 128} hugeLazy);
      checkOpt ("RI.roundAt exp(2e7) returns NONE or PrecisionLimit without BudgetError",
        fn () => RI.roundAt {maxBits = 128} hugeLazy)
    end

  fun testComplexRealDagDepthBypass () =
    let
      fun build (0, acc) = acc
        | build (k, acc) =
            let
              val z1 = CI.+ (acc, CI.fromRealInf RI.sqrt2)
              val r1 = CI.re z1
              val z2 = CI.fromRealInf r1
            in
              build (k - 1, z2)
            end
    in
      Expect.raises ("ComplexInf.re/fromRealInf alternating chain >4096 raises PrecisionLimit",
        fn RI.PrecisionLimit _ => true | _ => false,
        fn () => ignore (CI.approxBall 64 (build (5000, CI.fromRealInf RI.sqrt2))))
    end

  fun testBudgetCapDagEscalation () =
    let
      val maxLeafPrec = ref 0
      val trackedSqrt2 = RI.fromBallOracle (fn p =>
        (if p > !maxLeafPrec then maxLeafPrec := p else ();
         RC.sqrt2 p))
      fun build (0, acc) = acc
        | build (k, acc) = build (k - 1, RI.+ (acc, trackedSqrt2))
      val chain200 = build (200, RI.zero)
      val _ = RI.decideCompare {maxBits = 64} (chain200, RI.zero)
    in
      Expect.that ("decideCompare {maxBits=64} on 200-deep DAG must not escalate leaf prec (" ^
                   Int.toString (!maxLeafPrec) ^ " > 128)",
        !maxLeafPrec <= 128)
    end

  fun testTopExpZeroMidAndIndeterminateRefinement () =
    let
      val shrinkingZero =
        RI.fromBallOracle (fn p =>
          RB.fromMidRad (BF.zero, M.from2Exp (IntInf.fromInt (60 - p))))
      val lateSevenHalves =
        RI.fromBallOracle (fn p =>
          if p < 128 then RB.indeterminate
          else RB.fromRational p (Q.make (IntInf.fromInt 7, IntInf.fromInt 2)))
    in
      Expect.eq (fn s => s)
        ("toDecimalFixed refines past p=64 when midpoint is zero",
         "0.00",
         fn () => RI.toDecimalFixed {digits = 2, maxBits = 1024} shrinkingZero);
      Expect.eq (fn NONE => "NONE" | SOME n => "SOME " ^ IntInf.toString n)
        ("floorAt refines past p=64 when low-prec oracle returns indeterminate",
         SOME (IntInf.fromInt 3),
         fn () => RI.floorAt {maxBits = 1024} lateSevenHalves)
    end

  fun testLongDecimals () =
    let
      (* 40,000 digits: a reader that makes a product for each takes most of a minute *)
      val zeros = CharVector.tabulate (39998, fn _ => #"0")
      val v = IntInf.+ (IntInf.pow (IntInf.fromInt 10, 39999), IntInf.fromInt 7)
      fun floorOf s = Option.mapPartial (RI.floorAt {maxBits = 200000}) (RI.fromString s)
    in
      Expect.that ("a long integer", floorOf ("1" ^ zeros ^ "7") = SOME v);
      Expect.that ("a long fraction", floorOf ("-1" ^ zeros ^ ".7") = SOME (IntInf.~ (IntInf.+ (IntInf.pow (IntInf.fromInt 10, 39998), IntInf.fromInt 1))));
      Expect.that ("a long fraction's exponent", floorOf ("0." ^ zeros ^ "7e39999") = SOME (IntInf.fromInt 7))
    end

  val tests =
    Test.describe "realinf/regressions"
      [Test.it "long-decimals" testLongDecimals,
       Test.it "huge-exp-fixed-and-rounding" testHugeExpFixedAndRounding,
       Test.it "complex-real-dag-depth-bypass" testComplexRealDagDepthBypass,
       Test.it "budget-cap-dag-escalation" testBudgetCapDagEscalation,
       Test.it "topexp-zero-mid-and-indeterminate-refinement"
         testTopExpZeroMidAndIndeterminateRefinement]
end

structure RealInfRegressionsTestMain = Main (struct
  val name = "realinf/regressions"
  val tests = RealInfRegressionsTest.tests
end)
val () = RealInfRegressionsTestMain.main ()
