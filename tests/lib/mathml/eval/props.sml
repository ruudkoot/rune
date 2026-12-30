(* libraries: test/unit test/property rational mathml mathml/eval *)
(* QuickCheck property tests for lib/mathml/eval exact arithmetic, integer
   division, and chained relations. *)
structure MathmlEvalPropsTests =
struct
  val cfg = {
    tests = 30, maxSize = 24, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261215 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbSmallInt = Arb.intRange (~100, 100)
  val arbNonZeroInt = Arb.intRange (1, 50)

  fun propContentEvalMatchesArith () =
    Expect.that ("Content MathML exact rational arithmetic matches Rational.+",
      Check.passed (Check.check cfg "mathml-eval-rat" (Prop.forAll (Arb.pair (arbSmallInt, arbSmallInt)) (fn (a, b) =>
        let
          val expr = MathmlBuild.capply (MathmlBuild.cbuiltin "plus", [
            MathmlBuild.capply (MathmlBuild.cbuiltin "divide", [MathmlBuild.cnInt (IntInf.fromInt a), MathmlBuild.cnInt (IntInf.fromInt 3)]),
            MathmlBuild.capply (MathmlBuild.cbuiltin "divide", [MathmlBuild.cnInt (IntInf.fromInt b), MathmlBuild.cnInt (IntInf.fromInt 5)])
          ])
          val v = MathmlEval.eval MathmlEval.defaultConfig expr
          val exp = Rational.+ (Rational.make (IntInf.fromInt a, IntInf.fromInt 3), Rational.make (IntInf.fromInt b, IntInf.fromInt 5))
        in Prop.holds (case v of MathmlEval.VRat r => r = exp | _ => false) end))))

  fun propQuotientRemainderIdentity () =
    Expect.that ("Content MathML quotient/rem satisfies OpenMath integer1 identity a = b*q + r, |r| < |b|, a*r >= 0",
      Check.passed (Check.check cfg "mathml-eval-quotrem" (Prop.forAll (Arb.pair (arbSmallInt, arbNonZeroInt)) (fn (a, bMag) =>
        let
          val b = if a mod 2 = 0 then bMag else ~bMag
          val ai = IntInf.fromInt a
          val bi = IntInf.fromInt b
          val qv = MathmlEval.eval MathmlEval.defaultConfig
            (MathmlBuild.capply (MathmlBuild.cbuiltin "quotient", [MathmlBuild.cnInt ai, MathmlBuild.cnInt bi]))
          val rv = MathmlEval.eval MathmlEval.defaultConfig
            (MathmlBuild.capply (MathmlBuild.cbuiltin "rem", [MathmlBuild.cnInt ai, MathmlBuild.cnInt bi]))
        in
          Prop.holds (
            case (qv, rv) of
              (MathmlEval.VInt q, MathmlEval.VInt r) =>
                IntInf.+ (IntInf.* (bi, q), r) = ai
                andalso IntInf.< (IntInf.abs r, IntInf.abs bi)
                andalso IntInf.>= (IntInf.* (ai, r), IntInf.fromInt 0)
            | _ => false)
        end))))

  fun propChainedLtMonotonic () =
    Expect.that ("Content MathML 3-ary <lt/> matches strict monotonicity a < b andalso b < c",
      Check.passed (Check.check cfg "mathml-eval-lt3" (Prop.forAll (Arb.pair (arbSmallInt, Arb.pair (arbSmallInt, arbSmallInt))) (fn (a, (b, c)) =>
        let
          val expr = MathmlBuild.capply (MathmlBuild.cbuiltin "lt", [
            MathmlBuild.cnInt (IntInf.fromInt a),
            MathmlBuild.cnInt (IntInf.fromInt b),
            MathmlBuild.cnInt (IntInf.fromInt c)
          ])
          val v = MathmlEval.eval MathmlEval.defaultConfig expr
          val expected = a < b andalso b < c
        in Prop.holds (case v of MathmlEval.VBool got => got = expected | _ => false) end))))

  val tests =
    Test.describe "mathml/eval/props"
      [Test.it "content-eval-rational" propContentEvalMatchesArith,
       Test.it "quotient-remainder-identity" propQuotientRemainderIdentity,
       Test.it "chained-lt-monotonic" propChainedLtMonotonic]
end

structure MathmlEvalPropsMain = Main (struct val name = "mathml/eval/props" val tests = MathmlEvalPropsTests.tests end)
val () = MathmlEvalPropsMain.main ()
