(* libraries: rational test/unit *)
(* Regression tests for Layer 1-2 numerical edge cases (hypot/abs/absSq/FrobeniusNorm
   straddling zero and ComplexElem.acosh at -1). *)

structure RealInfRegressionsLayer12Test =
struct
  structure M = Mag
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure CE = ComplexElem
  structure BL = BallLinAlg
  structure R = Rational

  fun z n = IntInf.fromInt n

  fun testStraddlingZeroNormsAndHypot () =
    let
      val b1 = RB.fromMidRad (BF.zero, M.from2Exp (z ~40))
      val b2 = RB.fromMidRad (BF.from2Exp (z ~80), M.from2Exp (z ~40))
      val zb = CB.rect (b1, b2)
      val exactMag = RB.fromBigFloat (BF.from2Exp (z ~80))

      val h = RB.hypot 64 (b1, b2)
      val a = CB.abs 64 zb
      val a2 = CB.absSq 64 zb

      val box0 = CB.rect (RB.fromMidRad (BF.zero, M.from2Exp (z ~4)),
                          RB.fromMidRad (BF.zero, M.from2Exp (z ~4)))
      val sq = CB.sqrt 64 box0

      val rm = BL.realMat [[b1, b2]]
      val fnR = BL.realFrobeniusNorm 64 rm
      val cm = BL.complexMat [[zb]]
      val fnC = BL.complexFrobeniusNorm 64 cm

      val h6 = BL.realMat (List.tabulate (6, fn i =>
        List.tabulate (6, fn j => RB.fromRational 128 (R.make (z 1, z (i + j + 1))))))
      val fnH6 =
        case BL.realInv 128 h6 of
          NONE => RB.indeterminate
        | SOME inv =>
            BL.realFrobeniusNorm 128 (BL.realSubMat 128 (BL.realMul 128 (h6, inv), BL.realIdentity 6))
    in
      Expect.that ("RealBall.hypot straddling zero is finite and contains 2^-80 (" ^
                   RB.toBallString (10, h) ^ ")",
        RB.isFinite h andalso RB.isNonNegative h andalso RB.contains (h, exactMag));
      Expect.that ("ComplexBall.abs straddling zero is finite and contains 2^-80 (" ^
                   RB.toBallString (10, a) ^ ")",
        RB.isFinite a andalso RB.isNonNegative a andalso RB.contains (a, exactMag));
      Expect.that ("ComplexBall.absSq straddling zero is finite and non-negative (" ^
                   RB.toBallString (10, a2) ^ ")",
        RB.isFinite a2 andalso RB.isNonNegative a2);
      Expect.that ("ComplexBall.sqrt (0 +/- 2^-4 + (0 +/- 2^-4)i) is finite and contains 0 (" ^
                   CB.toBallString (10, sq) ^ ")",
        CB.isFinite sq andalso CB.containsZero sq);
      Expect.that ("BallLinAlg.realFrobeniusNorm straddling zero is finite and contains 2^-80 (" ^
                   RB.toBallString (10, fnR) ^ ")",
        RB.isFinite fnR andalso RB.isNonNegative fnR andalso RB.contains (fnR, exactMag));
      Expect.that ("BallLinAlg.complexFrobeniusNorm straddling zero is finite and contains 2^-80 (" ^
                   RB.toBallString (10, fnC) ^ ")",
        RB.isFinite fnC andalso RB.isNonNegative fnC andalso RB.contains (fnC, exactMag));
      Expect.that ("BallLinAlg.realFrobeniusNorm (H6*H6^-1 - I) is finite and contains 0 (" ^
                   RB.toBallString (10, fnH6) ^ ")",
        RB.isFinite fnH6 andalso RB.isNonNegative fnH6 andalso RB.containsZero fnH6)
    end

  fun testComplexAcoshNegOne () =
    let
      val res = CE.acosh 64 (CB.fromInt ~1)
      val expected = CB.rect (RB.zero, RC.pi 64)
    in
      Expect.that ("ComplexElem.acosh(-1) is finite and overlaps i*pi (" ^
                   CB.toBallString (15, res) ^ ")",
        CB.isFinite res andalso CB.overlaps (res, expected))
    end

  val tests =
    Test.describe "realinf/regressions_layer12"
      [Test.it "straddling-zero-hypot-abs-frobenius" testStraddlingZeroNormsAndHypot,
       Test.it "complex-acosh-neg-one" testComplexAcoshNegOne]
end

structure RealInfRegressionsLayer12TestMain = Main (struct
  val name = "realinf/regressions_layer12"
  val tests = RealInfRegressionsLayer12Test.tests
end)
val () = RealInfRegressionsLayer12TestMain.main ()
