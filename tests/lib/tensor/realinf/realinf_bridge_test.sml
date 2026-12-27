(* libraries: test/unit math/realinf tensor tensor/realinf *)
(* Black-box acceptance tests for TensorRealInf:
   RealBall/ComplexBall/BallLinAlg round-trips + Ball tensor matmul. *)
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

  val tests =
    Test.describe "tensor/realinf/bridge"
      [Test.it "ball-bridges" testBallBridges]
end

structure TensorRealInfBridgeTestsMain =
  Main (struct val name = "tensor/realinf/bridge" val tests = TensorRealInfBridgeTests.tests end)
val () = TensorRealInfBridgeTestsMain.main ()
