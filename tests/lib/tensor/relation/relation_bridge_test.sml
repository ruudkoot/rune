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
      val allNullCol = RelCol.fromOptList cReal [NONE, NONE]
      val emptyCol = RelCol.fromList cReal []
      val emptyOptCol = RelCol.fromOptList cReal []
      val intCol = RelCol.fromList cInt [1, 2, 3]
      val tEmpty = TR.fromRelColF64 emptyCol
      val tEmptyOpt = TR.fromRelColF64 emptyOptCol
      val colEmptyBack = TR.toRelColF64 (cReal, tEmpty)

      (* Non-contiguous strided/reversed 1-D slice *)
      val strided = T.slice (tFromCol, [T.Range {start = SOME 3, stop = NONE, step = SOME ~2}])
      val colStrided = TR.toRelColF64 (cReal, strided)
      val rvStrided = RelCol.toRealVector cReal colStrided

      (* IEEE 754 special values: NaN, +inf, -inf, -0.0 *)
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
      val nanVal = 0.0 / 0.0
      val negZero = ~0.0
      val specRv = RealVector.fromList [nanVal, posInf, negInf, negZero]
      val specT = TR.fromRelColF64 (RelCol.fromRealVector cReal specRv)
      val specBack = RelCol.toRealVector cReal (TR.toRelColF64 (cReal, specT))
    in
      check ("RelCol zero-copy fromRelColF64 / toRelColF64",
        T.shape tFromCol = [4]
        andalso ListPair.all Real.== (T.toList tFromCol, [1.5, ~2.25, 3.75, 4.0])
        andalso RealVector.length rvBack = 4
        andalso Real.== (RealVector.sub (rvBack, 2), 3.75));
      check ("empty KReal column and [0] tensor round-trip",
        T.shape tEmpty = [0]
        andalso T.shape tEmptyOpt = [0]
        andalso RelCol.dataLen colEmptyBack = 0
        andalso not (RelCol.hasNulls colEmptyBack));
      check ("non-contiguous reversed strided 1-D tensor converts cleanly",
        RealVector.length rvStrided = 2
        andalso Real.== (RealVector.sub (rvStrided, 0), 4.0)
        andalso Real.== (RealVector.sub (rvStrided, 1), ~2.25));
      check ("IEEE 754 NaN, +/-inf, -0.0 survive round-trip",
        Real.isNan (RealVector.sub (specBack, 0))
        andalso Real.== (RealVector.sub (specBack, 1), posInf)
        andalso Real.== (RealVector.sub (specBack, 2), negInf)
        andalso Real.== (RealVector.sub (specBack, 3), 0.0)
        andalso Real.signBit (RealVector.sub (specBack, 3)));
      expectErr ("fromRelColF64 rejects nullable column", E.InvalidFormat,
        fn () => TR.fromRelColF64 nullableCol);
      expectErr ("fromRelColF64 rejects all-null non-empty column", E.InvalidFormat,
        fn () => TR.fromRelColF64 allNullCol);
      expectErr ("fromRelColF64 rejects non-real column", E.UnsupportedDtype,
        fn () => TR.fromRelColF64 intCol);
      expectErr ("toRelColF64 rejects 0-D scalar tensor", E.ShapeMismatch,
        fn () => TR.toRelColF64 (cReal, T.scalar D.f64 1.0));
      expectErr ("toRelColF64 rejects 2-D tensor", E.ShapeMismatch,
        fn () => TR.toRelColF64 (cReal, T.zeros D.f64 [2, 2]));
      expectErr ("toRelColF64 rejects 3-D tensor", E.ShapeMismatch,
        fn () => TR.toRelColF64 (cReal, T.zeros D.f64 [1, 1, 1]))
    end

  val tests =
    Test.describe "tensor/relation/bridge"
      [Test.it "relcol-bridges" testRelColBridges]
end

structure TensorRelationBridgeTestsMain =
  Main (struct val name = "tensor/relation/bridge" val tests = TensorRelationBridgeTests.tests end)
val () = TensorRelationBridgeTestsMain.main ()
