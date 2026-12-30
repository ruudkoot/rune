(* libraries: test/unit math/realinf tensor tensor/realinf *)
(* Black-box acceptance and regression tests for TensorRealInf:
   RealBall/ComplexBall/BallLinAlg round-trips, strided views, wide-ball
   allClose soundness, precision bounds, and maxMatrixDim pre-allocation cap. *)
structure TensorRealInfBridgeTests =
struct
  structure E = TensorError
  structure T = Tensor
  structure TR = TensorRealInf
  structure RB = RealBall
  structure CB = ComplexBall
  structure BL = BallLinAlg

  val check = Expect.that

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun testBallBridges () =
    let
      val prec = 128
      val rbDt = TR.realBallDtype prec
      val cbDt = TR.complexBallDtype prec
      val rbT = T.fromList rbDt ([2, 2], [RB.fromInt 1, RB.fromInt 2, RB.fromInt 3, RB.fromInt 4])
      val rbMat = TR.toBallMat rbT
      val rbBack = TR.fromBallMat prec rbMat
      val rbProd = Blas.matmul (rbT, rbT)
      val cbT = T.fromList cbDt ([2, 2], [
        CB.fromInt 1, CB.i,
        CB.zero, CB.fromInt 2
      ])
      val cbMat = TR.toComplexBallMat cbT
      val cbBack = TR.fromComplexBallMat prec cbMat
    in
      check ("RealBall & ComplexBall are non-exact boxed fields (B26)",
        not (TensorDtype.isExact (TensorDtype.id rbDt))
        andalso not (TensorDtype.isExact (TensorDtype.id cbDt)));
      check ("RealBall & ComplexBall BallLinAlg round-trips + matmul",
        T.shape rbBack = [2, 2]
        andalso RB.overlaps (T.get (rbBack, [1, 1]), RB.fromInt 4)
        andalso RB.overlaps (T.get (rbProd, [0, 0]), RB.fromInt 7)
        andalso RB.overlaps (T.get (rbProd, [1, 1]), RB.fromInt 22)
        andalso BL.realRows rbMat = 2 andalso BL.realCols rbMat = 2
        andalso T.shape cbBack = [2, 2]
        andalso CB.overlaps (T.get (cbBack, [0, 1]), CB.i));
      expectErr ("realBallDtype non-positive prec raises InvalidShape", E.InvalidShape,
        fn () => TR.realBallDtype 0)
    end

  fun testSoundnessLimitsAndViews () =
    let
      val prec = 128
      val rbDt = TR.realBallDtype prec
      val cbDt = TR.complexBallDtype prec

      (* Wide zero-centered ball [0 +/- 100] must NOT be considered allClose to [0 +/- 0]! *)
      val wideZero = RB.fromMidRad (BigFloat.zero, Mag.fromInt 100)
      val tWide = T.fromList rbDt ([1], [wideZero])
      val tZero = T.fromList rbDt ([1], [RB.zero])
      val tIndet = T.fromList rbDt ([1], [RB.indeterminate])
      val closeWide = T.allClose {rtol = 1.0e~5, atol = 1.0e~8, equalNan = false} (tWide, tZero)
      val closeIndet = T.allClose {rtol = 1.0e~5, atol = 1.0e~8, equalNan = false} (tIndet, tZero)

      (* Same soundness check for ComplexBall *)
      val cbWide = CB.fromRealBall wideZero
      val tCbWide = T.fromList cbDt ([1], [cbWide])
      val tCbZero = T.fromList cbDt ([1], [CB.zero])
      val closeCbWide = T.allClose {rtol = 1.0e~5, atol = 1.0e~8, equalNan = false} (tCbWide, tCbZero)

      (* Non-contiguous transposed RealBall tensor -> toBallMat preserves transpose *)
      val rbBase = T.fromList rbDt ([2, 3], [
        RB.fromInt 1, RB.fromInt 2, RB.fromInt 3,
        RB.fromInt 4, RB.fromInt 5, RB.fromInt 6
      ])
      val rbTransMat = TR.toBallMat (T.transpose rbBase)

      (* Broadcast/zero-stride oversized matrix rejected BEFORE OOM allocation *)
      val oneElem = T.fromList rbDt ([1, 1], [RB.one])
      val bigView = T.broadcastTo (oneElem, [BL.maxMatrixDim + 1, BL.maxMatrixDim + 1])
      val emptyMat = T.zeros rbDt [0, 2]
    in
      check ("allClose rejects wide ball [0 +/- 100] vs 0 and indeterminate vs 0",
        not closeWide andalso not closeIndet andalso not closeCbWide);
      check ("toBallMat preserves transposed non-contiguous layout",
        BL.realRows rbTransMat = 3 andalso BL.realCols rbTransMat = 2
        andalso RB.containsInt (BL.realSub (rbTransMat, 2, 0), 3)
        andalso RB.containsInt (BL.realSub (rbTransMat, 0, 1), 4));
      expectErr ("realBallDtype prec > BigFloat.maxPrecBits raises LimitExceeded", E.LimitExceeded,
        fn () => TR.realBallDtype (BigFloat.maxPrecBits + 1));
      expectErr ("complexBallDtype prec > BigFloat.maxPrecBits raises LimitExceeded", E.LimitExceeded,
        fn () => TR.complexBallDtype (BigFloat.maxPrecBits + 1));
      expectErr ("toBallMat rejects empty [0, 2] tensor with InvalidShape", E.InvalidShape,
        fn () => TR.toBallMat emptyMat);
      expectErr ("toBallMat rejects matrix > maxMatrixDim with LimitExceeded before allocating",
        E.LimitExceeded,
        fn () => TR.toBallMat bigView)
    end

  val tests =
    Test.describe "tensor/realinf/bridge"
      [Test.it "ball-bridges" testBallBridges,
       Test.it "soundness-limits-and-views" testSoundnessLimitsAndViews]
end

structure TensorRealInfBridgeTestsMain =
  Main (struct val name = "tensor/realinf/bridge" val tests = TensorRealInfBridgeTests.tests end)
val () = TensorRealInfBridgeTestsMain.main ()
