(* libraries: test/unit test/property random rational tensor *)
(* Black-box acceptance & property tests for Tensor (all 17 + custom GF(7) dtypes,
   0-D scalars, zero-size tensors, constructors, zero-copy views, Tensor.Mut,
   DynTensor, and QuickCheck/seeded view-vs-coordinate equivalence). *)
structure TensorViewsTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure F16 = D.Float16
  structure BF16 = D.BFloat16
  structure T = Tensor
  structure M = Tensor.Mut
  structure DT = DynTensor
  structure Q = Rational

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun realListEq (xs : real list, ys : real list) : bool =
    List.length xs = List.length ys andalso ListPair.all Real.== (xs, ys)

  fun expectTensorErr (label, expectedCode, f) =
    Expect.raises (label,
      fn E.TensorError {code, ...} => code = expectedCode | _ => false,
      f)

  fun mkGf7 () : int D.dtype =
    let
      fun norm x = let val r = x mod 7 in if r < 0 then r + 7 else r end
      fun inv x =
        let
          val a = norm x
          fun find k = if k >= 7 then raise Div else if (a * k) mod 7 = 1 then k else find (k + 1)
        in
          find 1
        end
      val rops : int D.ring_ops = {
        zero = 0, one = 1,
        add = fn (a, b) => norm (a + b),
        sub = fn (a, b) => norm (a - b),
        mul = fn (a, b) => norm (a * b),
        neg = fn a => norm (~a),
        eq = fn (a, b) => norm a = norm b,
        toString = Int.toString
      }
    in
      D.exactField ("GF(7)", {
        ring = rops,
        div = fn (a, b) => norm (a * inv b),
        inv = inv,
        isZero = fn a => norm a = 0,
        abs = NONE
      })
    end

  fun testAllDtypesAndCreation () =
    let
      val gf7 = mkGf7 ()
      fun checkRoundTrip (label, dt : 'a D.dtype, eqFn : 'a * 'a -> bool, vals : 'a list) =
        let
          val t = T.fromList dt ([2, 2], vals)
          val v = T.toList t
          val tCopy = T.copy t
          val z = T.zeros dt [2, 2]
          val o1 = T.ones dt [2, 2]
          val fl = T.full dt ([2, 2], List.nth (vals, 1))
        in
          Expect.eq Int.toString (label ^ " size", 4, fn () => T.size t);
          Expect.eq Int.toString (label ^ " rank", 2, fn () => T.rank t);
          check (label ^ " shape", T.shape t = [2, 2]);
          check (label ^ " shapeVec", T.shapeVec t = Vector.fromList [2, 2]);
          check (label ^ " dim negative", T.dim (t, ~1) = 2 andalso T.dim (t, 0) = 2);
          check (label ^ " C-contiguous", T.isCContiguous t andalso T.isContiguous t);
          check (label ^ " get/toList match",
            ListPair.all eqFn (vals, v)
            andalso eqFn (T.get (t, [0, 0]), List.nth (vals, 0))
            andalso eqFn (T.get (t, [~1, ~1]), List.nth (vals, 3))
            andalso eqFn (T.get (tCopy, [1, 0]), List.nth (vals, 2)));
          check (label ^ " zeros/ones/full sizes",
            T.size z = 4 andalso T.size o1 = 4 andalso T.size fl = 4
            andalso eqFn (T.get (fl, [0, 1]), List.nth (vals, 1)))
        end
      val r32 = fn x => Real32.fromLarge IEEEReal.TO_NEAREST x
      fun c128Eq (a : D.complex128, b : D.complex128) =
        Real.== (#re a, #re b) andalso Real.== (#im a, #im b)
      fun c64Eq (a : D.complex64, b : D.complex64) =
        Real32.== (#re a, #re b) andalso Real32.== (#im a, #im b)
    in
      checkRoundTrip ("F64", D.f64, Real.==, [1.5, ~2.25, 3.0, 4.75]);
      checkRoundTrip ("F32", D.f32, Real32.==, [r32 1.5, r32 ~2.0, r32 3.25, r32 4.5]);
      checkRoundTrip ("F16", D.f16, op=, [F16.fromReal 1.0, F16.fromReal ~2.5, F16.fromReal 0.5, F16.fromReal 3.0]);
      checkRoundTrip ("BF16", D.bf16, op=, [BF16.fromReal 1.0, BF16.fromReal ~4.0, BF16.fromReal 2.5, BF16.fromReal 8.0]);
      checkRoundTrip ("C128", D.c128, c128Eq, [{re=1.0, im=2.0}, {re = ~1.0, im=0.5}, {re=0.0, im=3.0}, {re=4.0, im = ~2.0}]);
      checkRoundTrip ("C64", D.c64, c64Eq, [{re=r32 1.0, im=r32 2.0}, {re=r32 ~1.0, im=r32 0.5}, {re=r32 0.0, im=r32 3.0}, {re=r32 4.0, im=r32 ~2.0}]);
      checkRoundTrip ("I64", D.i64, op=, [Int64.fromInt ~10, Int64.fromInt 0, Int64.fromInt 7, Int64.fromInt 42]);
      checkRoundTrip ("I32", D.i32, op=, [Int32.fromInt ~10, Int32.fromInt 0, Int32.fromInt 7, Int32.fromInt 42]);
      checkRoundTrip ("I16", D.i16, op=, [Int16.fromInt ~10, Int16.fromInt 0, Int16.fromInt 7, Int16.fromInt 42]);
      checkRoundTrip ("I8", D.i8, op=, [Int8.fromInt ~10, Int8.fromInt 0, Int8.fromInt 7, Int8.fromInt 42]);
      checkRoundTrip ("U64", D.u64, op=, [0w1, 0w2, 0w3, 0w4]);
      checkRoundTrip ("U32", D.u32, op=, [0w1, 0w2, 0w3, 0w4]);
      checkRoundTrip ("U16", D.u16, op=, [0w1, 0w2, 0w3, 0w4]);
      checkRoundTrip ("U8", D.u8, op=, [0w1, 0w2, 0w254, 0w255]);
      checkRoundTrip ("Bool", D.bool, op=, [true, false, false, true]);
      checkRoundTrip ("IntInf", D.intInf, op=, [IntInf.fromInt ~999999999, 0, 123456789012345, 42]);
      checkRoundTrip ("Rational", D.rational, op=, [Q.make (1, 3), Q.make (~5, 7), Q.zero, Q.make (22, 7)]);
      checkRoundTrip ("GF(7)", gf7, op=, [0, 3, 6, 5])
    end

  fun testScalarsAndZeroSizeShapes () =
    let
      val s = T.scalar D.f64 3.25
      val s1 = T.reshape (s, [1, 1])
      val sBack = T.squeeze (s1, NONE)
      val bScalar = T.broadcastTo (s, [2, 3])
      val e1 = T.zeros D.f64 [0]
      val e2 = T.zeros D.i64 [2, 0, 3]
      val e3 = T.ones D.bool [0, 0]
      val e2t = T.transpose e2
      val e2r = T.reshape (e2, [0, 6])
      val e2f = T.flip (e2, [1])
      val e2b = T.broadcastTo (T.zeros D.f64 [2, 1, 3], [2, 0, 3])
    in
      check ("scalar metadata",
        T.isScalar s andalso T.rank s = 0 andalso T.size s = 1
        andalso T.shape s = [] andalso T.strides s = []
        andalso not (T.isEmpty s) andalso Real.== (T.item s, 3.25)
        andalso Real.== (T.get (s, []), 3.25));
      check ("scalar reshape/squeeze/broadcast",
        T.shape s1 = [1, 1] andalso Real.== (T.item s1, 3.25)
        andalso T.shape sBack = [] andalso T.shape bScalar = [2, 3]
        andalso T.strides bScalar = [0, 0]
        andalso List.all (fn x => Real.== (x, 3.25)) (T.toList bScalar));
      check ("zero-size shapes metadata",
        T.isEmpty e1 andalso T.size e1 = 0 andalso List.null (T.toList e1)
        andalso T.isEmpty e2 andalso T.size e2 = 0 andalso T.shape e2 = [2, 0, 3]
        andalso T.isEmpty e3 andalso T.size e3 = 0 andalso T.shape e3 = [0, 0]);
      check ("zero-size transpose/reshape/flip/broadcast",
        T.shape e2t = [3, 0, 2] andalso T.isEmpty e2t
        andalso T.shape e2r = [0, 6] andalso T.isEmpty e2r
        andalso T.shape e2f = [2, 0, 3] andalso T.toList e2f = []
        andalso T.shape e2b = [2, 0, 3] andalso T.isEmpty e2b);
      expectTensorErr ("item on empty raises", E.ShapeMismatch, fn () => T.item e1);
      expectTensorErr ("item on size-2 raises", E.ShapeMismatch, fn () => T.item (T.ones D.f64 [2]));
      expectTensorErr ("negative dim raises", E.InvalidShape, fn () => T.zeros D.f64 [2, ~1])
    end

  fun testZeroCopyBridgesAndConstructors () =
    let
      val rv = RealVector.fromList [10.0, 20.0, 30.0, 40.0, 50.0, 60.0]
      val t = T.fromRealVector ([2, 3], rv)
      val rvBack = T.toRealVector t
      val tT = T.transpose t
      val rvT = T.toRealVector tT
      (* fromBytes / toCompactBytes in COrder and FOrder *)
      val mC = T.fromList D.i32 ([2, 3], List.map Int32.fromInt [1, 2, 3, 4, 5, 6])
      val bytesC = T.toCompactBytes mC
      val mC2 = T.fromBytes D.i32 {shape = [2, 3], order = T.COrder, bytes = bytesC}
      val mF = T.asOrder T.FOrder mC
      val mFBytes = T.fromBytes D.i32 {shape = [2, 3], order = T.FOrder, bytes = bytesC}
      (* Constructors *)
      val ar = T.arange {start = 0.0, stop = 1.0, step = 0.25}
      val ari = T.arangeInt {start = 5, stop = ~1, step = ~2}
      val ls1 = T.linspace {start = 0.0, stop = 1.0, num = 5, endpoint = true}
      val ls2 = T.linspace {start = 0.0, stop = 1.0, num = 4, endpoint = false}
      val ls0 = T.linspace {start = 0.0, stop = 1.0, num = 0, endpoint = true}
      val lgs = T.logspace {start = 0.0, stop = 3.0, num = 4, base = 2.0, endpoint = true}
      val eyeMat = T.eye D.i64 {rows = 3, cols = 4, k = 1}
      val idMat = T.identity D.f64 3
      val d1 = T.diag (T.fromList D.i64 ([3], [Int64.fromInt 7, Int64.fromInt 8, Int64.fromInt 9]), 0)
      val d1Off = T.diag (T.fromList D.i64 ([2], [Int64.fromInt 4, Int64.fromInt 5]), ~1)
      val mat3 = T.tabulate D.i64 ([3, 4], fn [i, j] => Int64.fromInt (10 * i + j) | _ => Int64.fromInt 0)
      val dView = T.diag (mat3, 1)
      val gx = T.fromList D.f64 ([2], [1.0, 2.0])
      val gy = T.fromList D.f64 ([3], [10.0, 20.0, 30.0])
      val ij = T.meshgrid {indexing = T.COrder} [gx, gy]
      val xy = T.meshgrid {indexing = T.FOrder} [gx, gy]
    in
      check ("fromRealVector/toRealVector exact",
        RealVector.length rvBack = 6
        andalso realListEq (List.tabulate (6, fn i => RealVector.sub (rvBack, i)), [10.0, 20.0, 30.0, 40.0, 50.0, 60.0])
        andalso realListEq (List.tabulate (6, fn i => RealVector.sub (rvT, i)), [10.0, 40.0, 20.0, 50.0, 30.0, 60.0]));
      check ("fromBytes/toCompactBytes COrder", T.toList mC2 = T.toList mC);
      check ("asOrder FOrder layout",
        T.isFContiguous mF andalso not (T.isCContiguous mF)
        andalso T.strides mF = [1, 2]
        andalso T.toList mF = T.toList mC);
      check ("fromBytes FOrder interprets column-major",
        T.toList mFBytes = List.map Int32.fromInt [1, 3, 5, 2, 4, 6]);
      check ("arange", realListEq (T.toList ar, [0.0, 0.25, 0.5, 0.75]));
      check ("arangeInt negative step", T.toList ari = List.map Int64.fromInt [5, 3, 1]);
      check ("linspace endpoint true/false/0",
        realListEq (T.toList ls1, [0.0, 0.25, 0.5, 0.75, 1.0])
        andalso realListEq (T.toList ls2, [0.0, 0.25, 0.5, 0.75])
        andalso T.isEmpty ls0);
      check ("logspace base 2",
        ListPair.all (fn (a, b) => approx (1.0e~12, a, b)) (T.toList lgs, [1.0, 2.0, 4.0, 8.0]));
      check ("eye k=1",
        T.shape eyeMat = [3, 4]
        andalso T.toList eyeMat = List.map Int64.fromInt [0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
      check ("identity 3",
        T.shape idMat = [3, 3]
        andalso realListEq (T.toList idMat, [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]));
      check ("diag 1D->2D and 2D->1D",
        T.shape d1 = [3, 3]
        andalso T.toList d1Off = List.map Int64.fromInt [0, 0, 0, 4, 0, 0, 0, 5, 0]
        andalso T.toList dView = List.map Int64.fromInt [1, 12, 23]);
      check ("meshgrid ij vs xy",
        case (ij, xy) of
          ([i0, i1], [x0, x1]) =>
            T.shape i0 = [2, 3] andalso T.shape i1 = [2, 3]
            andalso realListEq (T.toList i0, [1.0, 1.0, 1.0, 2.0, 2.0, 2.0])
            andalso realListEq (T.toList i1, [10.0, 20.0, 30.0, 10.0, 20.0, 30.0])
            andalso T.shape x0 = [3, 2] andalso T.shape x1 = [3, 2]
            andalso realListEq (T.toList x0, [1.0, 2.0, 1.0, 2.0, 1.0, 2.0])
            andalso realListEq (T.toList x1, [10.0, 10.0, 20.0, 20.0, 30.0, 30.0])
        | _ => false)
    end

  fun testViewsReshapeSliceFlipUnfold () =
    let
      val base = T.arangeInt {start = 0, stop = 24, step = 1}
      val t = T.reshape (base, [2, 3, 4])
      val tInf = T.reshape (base, [2, ~1, 4])
      val perm = T.permute (t, [2, 0, 1])
      val sw = T.swapAxes (t, 0, 2)
      val mv = T.moveAxis (t, 0, ~1)
      val sq = T.squeeze (T.reshape (base, [1, 2, 1, 12, 1]), NONE)
      val usq = T.unsqueeze (sq, 1)
      (* Slice with Idx, Range, negative step, NewAxis, Ellipsis *)
      val s1 = T.slice (t, [T.Idx ~1, T.Range {start = SOME 2, stop = NONE, step = SOME ~1}, T.All])
      val s2 = T.slice (t, [T.NewAxis, T.Ellipsis, T.Range {start = SOME 1, stop = SOME 4, step = SOME 2}])
      val flp = T.flip (t, [0, 2])
      val dView = T.diagonal {offset = 1, axis1 = 1, axis2 = 2} t
      (* Broadcast *)
      val bcShp = T.broadcastShapes ([5, 1, 4], [3, 1])
      val bc = T.broadcastTo (T.fromList D.i64 ([1, 3], [Int64.fromInt 10, Int64.fromInt 20, Int64.fromInt 30]), [2, 3])
      val bca = T.broadcastArrays [T.fromList D.i64 ([2, 1], [Int64.fromInt 1, Int64.fromInt 2]),
                                   T.fromList D.i64 ([1, 3], [Int64.fromInt 10, Int64.fromInt 20, Int64.fromInt 30])]
      (* asStrided valid sliding window & overflow/bounds rejection *)
      val vec6 = T.arangeInt {start = 0, stop = 6, step = 1}
      val win = T.asStrided {shape = [3, 4], strides = [1, 1], offset = 0} vec6
      val unf = T.unfold {axis = 0, size = 3, step = 2} vec6
    in
      check ("reshape inferred -1 preserves contiguity",
        T.shape tInf = [2, 3, 4] andalso T.isCContiguous tInf andalso T.strides tInf = [12, 4, 1]);
      check ("permute/swapAxes/moveAxis shapes and strides",
        T.shape perm = [4, 2, 3] andalso T.strides perm = [1, 12, 4]
        andalso T.shape sw = [4, 3, 2] andalso T.strides sw = [1, 4, 12]
        andalso T.shape mv = [3, 4, 2] andalso T.strides mv = [4, 1, 12]);
      check ("squeeze/unsqueeze",
        T.shape sq = [2, 12] andalso T.shape usq = [2, 1, 12]);
      check ("slice Idx + negative step Range",
        T.shape s1 = [3, 4]
        andalso T.toList s1 = List.map Int64.fromInt [20, 21, 22, 23, 16, 17, 18, 19, 12, 13, 14, 15]);
      check ("slice NewAxis + Ellipsis",
        T.shape s2 = [1, 2, 3, 2]
        andalso T.get (s2, [0, 1, 2, 1]) = Int64.fromInt 23);
      check ("flip negative strides",
        T.strides flp = [~12, 4, ~1]
        andalso T.get (flp, [0, 0, 0]) = Int64.fromInt 15
        andalso T.get (flp, [1, 2, 3]) = Int64.fromInt 8);
      check ("diagonal view",
        T.shape dView = [2, 3]
        andalso T.toList dView = List.map Int64.fromInt [1, 6, 11, 13, 18, 23]);
      check ("broadcastShapes / broadcastTo / broadcastArrays",
        bcShp = [5, 3, 4]
        andalso T.strides bc = [0, 1]
        andalso T.toList bc = List.map Int64.fromInt [10, 20, 30, 10, 20, 30]
        andalso List.all (fn x => T.shape x = [2, 3]) bca);
      check ("asStrided sliding window",
        T.shape win = [3, 4]
        andalso T.toList win = List.map Int64.fromInt [0, 1, 2, 3, 1, 2, 3, 4, 2, 3, 4, 5]);
      check ("unfold axis=0 size=3 step=2",
        T.shape unf = [2, 3]
        andalso T.toList unf = List.map Int64.fromInt [0, 1, 2, 2, 3, 4]);
      (* Error cases *)
      expectTensorErr ("reshape two -1 raises", E.InvalidShape,
        fn () => T.reshape (base, [2, ~1, ~1]));
      expectTensorErr ("reshape wrong size raises", E.ShapeMismatch,
        fn () => T.reshape (base, [5, 5]));
      expectTensorErr ("asStrided negative OOB raises", E.OutOfBounds,
        fn () => T.asStrided {shape = [4], strides = [~1], offset = 1} vec6);
      expectTensorErr ("asStrided positive OOB raises", E.OutOfBounds,
        fn () => T.asStrided {shape = [4], strides = [2], offset = 0} vec6);
      expectTensorErr ("asStrided IntInf size limit raises", E.LimitExceeded,
        fn () => T.asStrided {shape = [1000000000, 1000000000], strides = [1000000000, 1], offset = 0} vec6);
      expectTensorErr ("asStrided huge stride OOB raises", E.OutOfBounds,
        fn () => T.asStrided {shape = [2, 2], strides = [1000000000, 1], offset = 0} vec6);
      expectTensorErr ("slice zero step raises", E.InvalidStride,
        fn () => T.slice (vec6, [T.Range {start = NONE, stop = NONE, step = SOME 0}]));
      expectTensorErr ("slice two Ellipsis raises", E.InvalidAxis,
        fn () => T.slice (t, [T.Ellipsis, T.Ellipsis]));
      expectTensorErr ("broadcast mismatch raises", E.BroadcastError,
        fn () => T.broadcastShapes ([2, 3], [2, 4]))
    end

  fun testTensorMutIsolationAndOps () =
    let
      val src = T.fromList D.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val m = M.thaw src
      val fz1 = M.freeze m
      val () = M.set (m, [0, 0], 999.0)
      val fz2 = M.freeze m
      (* Aliasing sliceView and transposeView *)
      val mv = M.sliceView (m, [T.Idx 1, T.Range {start = SOME 1, stop = SOME 3, step = SOME 1}])
      val () = M.fill (mv, ~7.0)
      val mt = M.transposeView (m, [1, 0])
      val () = M.set (mt, [0, 1], 42.0) (* sets [1, 0] *)
      val fz3 = M.freeze m
      (* withMut + copyInto/addInto/mulInto/scaleInto *)
      val res = M.withMut D.f64 [2, 3] (fn dst =>
        let
          val a = T.fromList D.f64 ([2, 1], [10.0, 20.0])
          val b = T.fromList D.f64 ([1, 3], [1.0, 2.0, 3.0])
          val () = M.addInto {a = a, b = b, dst = dst}
          val snap = M.freeze dst
          val () = M.mulInto {a = snap, b = T.full D.f64 ([2, 3], 2.0), dst = dst}
          val snap2 = M.freeze dst
        in
          M.scaleInto {alpha = 0.5, x = snap2, dst = dst}
        end)
      val mCopy = M.zeros D.i64 [2, 3]
      val () = M.copyInto {src = T.fromList D.i64 ([1, 3], [Int64.fromInt 7, Int64.fromInt 8, Int64.fromInt 9]), dst = mCopy}
    in
      check ("freeze isolation from subsequent thaw mutations",
        Real.== (T.get (fz1, [0, 0]), 1.0)
        andalso Real.== (T.get (fz2, [0, 0]), 999.0)
        andalso Real.== (M.get (m, [0, 0]), 999.0));
      check ("sliceView and transposeView alias mutable buffer",
        Real.== (T.get (fz3, [1, 1]), ~7.0)
        andalso Real.== (T.get (fz3, [1, 2]), ~7.0)
        andalso Real.== (T.get (fz3, [1, 0]), 42.0));
      check ("Mut metadata",
        M.shape m = [2, 3] andalso M.rank m = 2 andalso M.size m = 6
        andalso D.id (M.dtype m) = D.F64 andalso M.strides mt = [1, 3]);
      check ("withMut / addInto / mulInto / scaleInto",
        realListEq (T.toList res, [11.0, 12.0, 13.0, 21.0, 22.0, 23.0]));
      check ("copyInto broadcasts",
        T.toList (M.freeze mCopy) = List.map Int64.fromInt [7, 8, 9, 7, 8, 9])
    end

  fun testDynTensorNep50AndBoxed () =
    let
      val gf7 = mkGf7 ()
      val aI16 = T.fromList D.i16 ([2, 2], List.map Int16.fromInt [1, 2, 3, 4])
      val bF16 = T.fromList D.f16 ([2, 1], List.map F16.fromReal [0.5, 2.0])
      val da = DT.pack aI16
      val db = DT.pack bF16
      val (pa, pb) = DT.promotePair (da, db)
      val dSum = DT.add (da, db)
      val dSub = DT.sub (da, db)
      val dMul = DT.mul (da, db)
      val dDiv = DT.div (DT.pack (T.fromList D.f64 ([2], [6.0, 8.0])),
                         DT.pack (T.fromList D.i32 ([2], [Int32.fromInt 2, Int32.fromInt 4])))
      val dMat = DT.matmul (DT.pack (T.fromList D.i32 ([2, 3], List.map Int32.fromInt [1, 2, 3, 4, 5, 6])),
                            DT.pack (T.fromList D.f32 ([3, 2], List.map (fn x => Real32.fromLarge IEEEReal.TO_NEAREST x) [1.0, 0.0, 0.0, 1.0, 1.0, ~1.0])))
      val dTr = DT.contiguous (DT.transpose (DT.reshape (da, [2, 2])))
      val dSl = DT.slice (da, [T.Idx 0, T.All])
      (* Boxed GF(7) through DynTensor *)
      val gA = T.fromList gf7 ([2, 2], [1, 2, 3, 4])
      val gB = T.fromList gf7 ([2, 2], [2, 0, 1, 5])
      val dgMat = DT.matmul (DT.pack gA, DT.pack gB)
      val gMat = DT.unpackExn gf7 dgMat
    in
      check ("DynTensor metadata",
        DT.dtypeId da = D.I16 andalso DT.shape da = [2, 2]
        andalso DT.rank da = 2 andalso DT.size da = 4);
      check ("DynTensor unpack/unpackExn",
        Option.isSome (DT.unpack D.i16 da)
        andalso not (Option.isSome (DT.unpack D.i32 da)));
      expectTensorErr ("unpackExn wrong dtype raises", E.DtypeMismatch,
        fn () => DT.unpackExn D.f64 da);
      check ("DynTensor promotePair I16+F16 -> F32",
        DT.dtypeId pa = D.F32 andalso DT.dtypeId pb = D.F32);
      check ("DynTensor add/sub/mul promoted F32",
        DT.dtypeId dSum = D.F32 andalso DT.dtypeId dSub = D.F32 andalso DT.dtypeId dMul = D.F32
        andalso ListPair.all (fn (x, y) => Real32.== (x, Real32.fromLarge IEEEReal.TO_NEAREST y))
                (T.toList (DT.unpackExn D.f32 dSum), [1.5, 2.5, 5.0, 6.0]));
      check ("DynTensor div F64/I32 -> F64",
        DT.dtypeId dDiv = D.F64 andalso realListEq (T.toList (DT.unpackExn D.f64 dDiv), [3.0, 2.0]));
      check ("DynTensor matmul I32*F32 -> F64",
        DT.dtypeId dMat = D.F64 andalso DT.shape dMat = [2, 2]
        andalso realListEq (T.toList (DT.unpackExn D.f64 dMat), [4.0, ~1.0, 10.0, ~1.0]));
      check ("DynTensor transpose/slice/contiguous",
        T.toList (DT.unpackExn D.i16 dTr) = List.map Int16.fromInt [1, 3, 2, 4]
        andalso DT.shape dSl = [2]
        andalso T.toList (DT.unpackExn D.i16 dSl) = List.map Int16.fromInt [1, 2]);
      check ("DynTensor Boxed GF(7) matmul",
        (* [[1,2],[3,4]] * [[2,0],[1,5]] mod 7 = [[4,3],[3,6]] *)
        T.toList gMat = [4, 3, 3, 6])
    end

  fun testViewCoordinateProperties () =
    let
      (* 1. QuickCheck property: arbitrary slice/flip/permute preserves element values vs coordinates *)
      val arbDims = Arb.triple (Arb.intRange (2, 5), Arb.intRange (2, 5), Arb.intRange (2, 5))
      val arbPerm = Arb.enum [
        ([0, 1, 2], "012"), ([0, 2, 1], "021"), ([1, 0, 2], "102"),
        ([1, 2, 0], "120"), ([2, 0, 1], "201"), ([2, 1, 0], "210")
      ]
      val arbFlip = Arb.triple (Arb.bool, Arb.bool, Arb.bool)
      val propPermFlip =
        Prop.forAll (Arb.triple (arbDims, arbPerm, arbFlip))
          (fn ((d0, d1, d2), permAxes, (f0, f1, f2)) =>
            let
              val t = T.tabulate D.i64 ([d0, d1, d2], fn [i, j, k] => Int64.fromInt (100 * i + 10 * j + k) | _ => Int64.fromInt 0)
              val flipAxes =
                (if f0 then [0] else []) @ (if f1 then [1] else []) @ (if f2 then [2] else [])
              val t1 = T.flip (t, flipAxes)
              val t2 = T.permute (t1, permAxes)
              val t3 = T.contiguous t2
              val dims = [d0, d1, d2]
              val pDims = List.map (fn ax => List.nth (dims, ax)) permAxes
              fun checkCoords (i, j, k) =
                let
                  val outCoords = [i, j, k]
                  val srcCoords = Array.array (3, 0)
                  val () = ListPair.app (fn (ax, c) =>
                    let
                      val d = List.nth (dims, ax)
                      val fc =
                        if (ax = 0 andalso f0) orelse (ax = 1 andalso f1) orelse (ax = 2 andalso f2)
                        then d - 1 - c else c
                    in
                      Array.update (srcCoords, ax, fc)
                    end) (permAxes, outCoords)
                  val expected = T.get (t, [Array.sub (srcCoords, 0), Array.sub (srcCoords, 1), Array.sub (srcCoords, 2)])
                in
                  T.get (t2, outCoords) = expected andalso T.get (t3, outCoords) = expected
                end
              val ok =
                T.shape t2 = pDims
                andalso List.all (fn i =>
                  List.all (fn j =>
                    List.all (fn k => checkCoords (i, j, k))
                      (List.tabulate (List.nth (pDims, 2), fn x => x)))
                    (List.tabulate (List.nth (pDims, 1), fn x => x)))
                  (List.tabulate (List.nth (pDims, 0), fn x => x))
            in
              Prop.holds ok
            end)
      val rQC = Check.check Check.default "tensor/views permute+flip coord eq" propPermFlip

      (* 2. Seeded property loop across random slice/broadcastTo/unfold compositions *)
      val g0 = Random.fromSeed 0wx5A17C0DE12345678
      fun loop (0, _) = ()
        | loop (iter, g) =
            let
              val (len, g1) = Random.int (4, 12) g
              val (win, g2) = Random.int (1, Int.min (4, len)) g1
              val (step, g3) = Random.int (1, 3) g2
              val (start, g4) = Random.int (0, 2) g3
              val (bRows, g5) = Random.int (1, 3) g4
              val base = T.arangeInt {start = 0, stop = len, step = 1}
              val sl = T.slice (base, [T.Range {start = SOME start, stop = NONE, step = SOME 1}])
              val slLen = T.dim (sl, 0)
            in
              if slLen >= win then
                let
                  val unf = T.unfold {axis = 0, size = win, step = step} sl
                  val nWin = T.dim (unf, 0)
                  val bc = T.broadcastTo (T.unsqueeze (unf, 0), [bRows, nWin, win])
                  val ok =
                    List.all (fn r =>
                      List.all (fn w =>
                        List.all (fn j =>
                          T.get (bc, [r, w, j]) = Int64.fromInt (start + w * step + j))
                          (List.tabulate (win, fn x => x)))
                        (List.tabulate (nWin, fn x => x)))
                      (List.tabulate (bRows, fn x => x))
                in
                  check ("seeded slice+unfold+broadcastTo iter=" ^ Int.toString iter, ok)
                end
              else ();
              loop (iter - 1, g5)
            end
    in
      check ("QuickCheck permute+flip coordinate equivalence: " ^ Check.report "perm+flip" rQC,
        Check.passed rQC);
      loop (40, g0)
    end

  fun testSecurityAndEdgeCases () =
    let
      val maxI = case Int.maxInt of SOME m => m | NONE => 1000000000
      val minI = case Int.minInt of SOME m => m | NONE => ~1000000000
      val vec6 = T.arangeInt {start = 0, stop = 6, step = 1}
      val gf7 = mkGf7 ()

      (* Zero-size huge-dim strides without Overflow *)
      val zHugeC = T.zeros D.f64 [0, 1000000, 1000000]
      val zHugeF = T.asOrder T.FOrder (T.zeros D.f64 [1000000, 1000000, 0])

      (* Empty tensor slice / flip / diagonal / Mut.sliceView (cap = 0) *)
      val e03 = T.zeros D.f64 [0, 3]
      val e033 = T.zeros D.f64 [0, 3, 3]
      val eSlice = T.slice (e03, [T.All, T.Idx 1])
      val eFlip = T.flip (e03, [1])
      val eDiag = T.diagonal {offset = 1, axis1 = 1, axis2 = 2} e033
      val eMutSlice = M.sliceView (M.zeros D.f64 [0, 3], [T.All, T.Idx 1])

      (* Extreme steps and offsets without Int overflow *)
      val slMaxStep = T.slice (vec6, [T.Range {start = NONE, stop = NONE, step = SOME maxI}])
      val slMinStep = T.slice (vec6, [T.Range {start = NONE, stop = NONE, step = SOME minI}])
      val diagMinOff = T.diagonal {offset = minI, axis1 = 0, axis2 = 1} (T.zeros D.f64 [3, 3])
      val unfHugeStep = T.unfold {axis = 0, size = 3, step = maxI} vec6

      (* Contiguous non-zero offset F64 binRingOp / div fast paths *)
      val f6 = T.fromList D.f64 ([6], [2.0, 4.0, 6.0, 8.0, 10.0, 12.0])
      val fSliceA = T.slice (f6, [T.Range {start = SOME 1, stop = SOME 4, step = SOME 1}])
      val fSliceB = T.slice (f6, [T.Range {start = SOME 2, stop = SOME 5, step = SOME 1}])
      val fSliceAdd = T.add (fSliceA, fSliceB)
      val fSliceDiv = T.div (fSliceB, fSliceA)

      (* DynTensor.matmul on flipped/non-contiguous F64 & K=513 F16/BF16 F64-accum *)
      val aMat = T.flip (T.fromList D.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]), [0, 1])
      val bMat = T.transpose (T.fromList D.f64 ([2, 3], [1.0, 0.0, ~1.0, 2.0, 1.0, 0.5]))
      val dynFlipMM = DT.unpackExn D.f64 (DT.matmul (DT.pack aMat, DT.pack bMat))
      val refFlipMM = DT.unpackExn D.f64 (DT.matmul (DT.pack (T.contiguous aMat), DT.pack (T.contiguous bMat)))

      val kLarge = 513
      val f16A = T.tabulate D.f16 ([2, kLarge], fn [_, k] =>
        if k = 0 then F16.fromReal 1.0 else F16.fromReal 0.015625 | _ => F16.zero)
      val f16B = T.tabulate D.f16 ([kLarge, 2], fn [k, _] =>
        if k = 0 then F16.fromReal 1.0 else F16.fromReal 0.0078125 | _ => F16.zero)
      val f16MM = DT.unpackExn D.f16 (DT.matmul (DT.pack f16A, DT.pack f16B))

      val bf16A = T.tabulate D.bf16 ([2, kLarge], fn [_, k] =>
        if k = 0 then BF16.fromReal 1.0 else BF16.fromReal 0.03125 | _ => BF16.zero)
      val bf16B = T.tabulate D.bf16 ([kLarge, 2], fn [k, _] =>
        if k = 0 then BF16.fromReal 1.0 else BF16.fromReal 0.015625 | _ => BF16.zero)
      val bf16MM = DT.unpackExn D.bf16 (DT.matmul (DT.pack bf16A, DT.pack bf16B))
    in
      expectTensorErr ("maxBytes rejects C128 [40000000] (> 512 MiB)", E.LimitExceeded,
        fn () => T.zeros D.c128 [40000000]);
      expectTensorErr ("maxBytes rejects materializing broadcast C128 [40000000]", E.LimitExceeded,
        fn () => T.copy (T.broadcastTo (T.scalar D.c128 {re = 1.0, im = 0.0}, [40000000])));
      check ("zero-size huge dims avoid stride overflow",
        T.shape zHugeC = [0, 1000000, 1000000] andalso T.isEmpty zHugeC
        andalso T.shape zHugeF = [1000000, 1000000, 0] andalso T.isEmpty zHugeF);
      check ("empty tensor slice / flip / diagonal / Mut.sliceView avoid OOB",
        T.shape eSlice = [0] andalso T.shape eFlip = [0, 3]
        andalso T.shape eDiag = [0, 2] andalso M.shape eMutSlice = [0]);
      check ("extreme slice steps, minInt diagonal offset, huge unfold step",
        T.toList slMaxStep = [Int64.fromInt 0]
        andalso T.toList slMinStep = [Int64.fromInt 5]
        andalso T.shape diagMinOff = [0]
        andalso T.shape unfHugeStep = [1, 3]
        andalso T.toList unfHugeStep = List.map Int64.fromInt [0, 1, 2]);
      expectTensorErr ("cast empty Boxed GF(7) to f64 raises UnsupportedDtype", E.UnsupportedDtype,
        fn () => T.cast D.f64 (T.zeros gf7 [0]));
      check ("non-zero-offset F64 add/div fast paths",
        realListEq (T.toList fSliceAdd, [10.0, 14.0, 18.0])
        andalso ListPair.all (fn (a, b) => approx (1.0e~14, a, b))
                             (T.toList fSliceDiv, [1.5, 8.0 / 6.0, 1.25]));
      expectTensorErr ("DynTensor.matmul output overflow raises LimitExceeded", E.LimitExceeded,
        fn () => DT.matmul (DT.pack (T.zeros D.f64 [100000, 1]), DT.pack (T.zeros D.f64 [1, 100000])));
      check ("DynTensor.matmul flipped/transposed F64 matches contiguous",
        T.shape dynFlipMM = [2, 2]
        andalso ListPair.all (fn (a, b) => approx (1.0e~13, a, b))
                             (T.toList dynFlipMM, T.toList refFlipMM));
      check ("DynTensor.matmul K=513 F16/BF16 accumulates in F64",
        List.all (fn x => F16.toBits x = F16.toBits (F16.fromReal 1.0625)) (T.toList f16MM)
        andalso List.all (fn x => BF16.toBits x = BF16.toBits (BF16.fromReal 1.25)) (T.toList bf16MM))
    end

  val tests =
    Test.describe "tensor/views"
      [Test.it "all-17-dtypes-and-gf7-creation" testAllDtypesAndCreation,
       Test.it "0d-scalars-and-zero-size-shapes" testScalarsAndZeroSizeShapes,
       Test.it "zero-copy-bridges-and-constructors" testZeroCopyBridgesAndConstructors,
       Test.it "views-reshape-slice-flip-unfold" testViewsReshapeSliceFlipUnfold,
       Test.it "tensor-mut-isolation-and-ops" testTensorMutIsolationAndOps,
       Test.it "dyntensor-nep50-and-boxed" testDynTensorNep50AndBoxed,
       Test.it "view-coordinate-properties" testViewCoordinateProperties,
       Test.it "security-and-edge-cases" testSecurityAndEdgeCases]
end

structure TensorViewsTestsMain =
  Main (struct val name = "tensor/views" val tests = TensorViewsTests.tests end)
val () = TensorViewsTestsMain.main ()
