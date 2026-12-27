(* libraries: test/unit relation tensor tensor/relation *)
(* Black-box acceptance tests for TensorRelation:
   RelCol (zero-copy fromRelColF64/toRelColF64, null/non-real rejections). *)
structure TensorRelationBridgeTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure TR = TensorRelation

  val check = Expect.that

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun testRelColBridges () =
    let
      val cReal = RelCol.real "x"
      val cInt = RelCol.int "k"
      val rv = RealVector.fromList [1.5, ~2.25, 3.75, 4.0]
      val colData = RelCol.fromRealVector cReal rv
      val tFromCol = TR.fromRelColF64 colData
      val colBack = TR.toRelColF64 (cReal, tFromCol)
      val rvBack = RelCol.toRealVector cReal colBack
      val nullableCol = RelCol.fromOptList cReal [SOME 1.0, NONE, SOME 3.0]
      val intCol = RelCol.fromList cInt [1, 2, 3]
    in
      check ("RelCol zero-copy fromRelColF64 / toRelColF64",
        T.shape tFromCol = [4]
        andalso ListPair.all Real.== (T.toList tFromCol, [1.5, ~2.25, 3.75, 4.0])
        andalso RealVector.length rvBack = 4
        andalso Real.== (RealVector.sub (rvBack, 2), 3.75));
      expectErr ("fromRelColF64 rejects nullable column", E.InvalidFormat,
        fn () => TR.fromRelColF64 nullableCol);
      expectErr ("fromRelColF64 rejects non-real column", E.UnsupportedDtype,
        fn () => TR.fromRelColF64 intCol);
      expectErr ("toRelColF64 rejects 2-D tensor", E.ShapeMismatch,
        fn () => TR.toRelColF64 (cReal, T.zeros D.f64 [2, 2]))
    end

  val tests =
    Test.describe "tensor/relation/bridge"
      [Test.it "relcol-bridges" testRelColBridges]
end

structure TensorRelationBridgeTestsMain =
  Main (struct val name = "tensor/relation/bridge" val tests = TensorRelationBridgeTests.tests end)
val () = TensorRelationBridgeTestsMain.main ()
