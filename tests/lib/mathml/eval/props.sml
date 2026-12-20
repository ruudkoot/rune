(* libraries: test/unit test/property rational mathml mathml/eval *)
(* QuickCheck property tests for lib/mathml/eval exact arithmetic. *)
structure MathmlEvalPropsTests =
struct
  val cfg = {
    tests = 30, maxSize = 24, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261215 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbSmallInt = Arb.intRange (~100, 100)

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

  val tests =
    Test.describe "mathml/eval/props"
      [Test.it "content-eval-rational" propContentEvalMatchesArith]
end

structure MathmlEvalPropsMain = Main (struct val name = "mathml/eval/props" val tests = MathmlEvalPropsTests.tests end)
val () = MathmlEvalPropsMain.main ()
