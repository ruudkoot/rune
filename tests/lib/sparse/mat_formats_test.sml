(* libraries: test/unit test/property random rational tensor sparse *)
(* Black-box acceptance and property tests for SparseError, SparseMat formats,
   SparseBuild (CooBuilder, Dok, Lil), explicit structural zeros vs pruning,
   all 17 built-in TensorDtype witnesses + Boxed (ring/field), and DynSparse. *)
structure SparseMatFormatsTests =
struct
  structure E = SparseError
  structure SL = SparseLimits
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure SM = SparseMat
  structure SB = SparseBuild
  structure DS = DynSparse
  structure Q = Rational

  val check = Expect.that

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.Error {code, ...} => code = expected | _ => false,
      f)

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun q (n : int, d : int) : Q.t = Q.make (IntInf.fromInt n, IntInf.fromInt d)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun c128Approx (eps : real, a : D.complex128, b : D.complex128) : bool =
    approx (eps, #re a, #re b) andalso approx (eps, #im a, #im b)

  fun tensorEqBy (eqFn : 'a * 'a -> bool) (a : 'a T.t, b : 'a T.t) : bool =
    T.shape a = T.shape b andalso ListPair.all eqFn (T.toList a, T.toList b)

  fun mkGf7 () : int D.dtype =
    let
      fun norm x = let val r = x mod 7 in if r < 0 then r + 7 else r end
      fun inv x =
        let
          val a = norm x
          fun find k =
            if k >= 7 then raise Div
            else if (a * k) mod 7 = 1 then k
            else find (k + 1)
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

  fun mkZ6Ring () : int D.dtype =
    let
      fun norm x = let val r = x mod 6 in if r < 0 then r + 6 else r end
    in
      D.exactRing ("Z/6Z", {
        zero = 0, one = 1,
        add = fn (a, b) => norm (a + b),
        sub = fn (a, b) => norm (a - b),
        mul = fn (a, b) => norm (a * b),
        neg = fn a => norm (~a),
        eq = fn (a, b) => norm a = norm b,
        toString = Int.toString
      })
    end

  fun testSparseError () =
    let
      val allCodes = [
        E.DimensionMismatch, E.IndexOutOfBounds, E.InvalidFormat, E.InvalidDtype,
        E.InvalidOption, E.NonFiniteInput, E.SingularMatrix, E.NotPositiveDefinite,
        E.NotSymmetric, E.NotHermitian, E.NotSquare, E.Breakdown,
        E.ConvergenceFailure, E.PatternMismatch, E.LimitExceeded,
        E.FillLimitExceeded, E.UnsupportedOperation
      ]
      val names = List.map E.codeToString allCodes
      fun allDistinct [] = true
        | allDistinct (x :: xs) = not (List.exists (fn y => y = x) xs) andalso allDistinct xs
      val defLim = SL.default
      val strLim = SL.strict
      val unlLim = SL.unlimited
      val badLims : SL.t list = [
        {maxDim = 0, maxNnz = 1, maxFactorNnz = 1, maxDenseBytes = IntInf.fromInt 1, maxFormatBytes = IntInf.fromInt 1, maxTensorRank = 1, maxBlockSize = 1},
        {maxDim = 1, maxNnz = ~1, maxFactorNnz = 1, maxDenseBytes = IntInf.fromInt 1, maxFormatBytes = IntInf.fromInt 1, maxTensorRank = 1, maxBlockSize = 1},
        {maxDim = 1, maxNnz = 1, maxFactorNnz = 0, maxDenseBytes = IntInf.fromInt 1, maxFormatBytes = IntInf.fromInt 1, maxTensorRank = 1, maxBlockSize = 1},
        {maxDim = 1, maxNnz = 1, maxFactorNnz = 1, maxDenseBytes = IntInf.fromInt 0, maxFormatBytes = IntInf.fromInt 1, maxTensorRank = 1, maxBlockSize = 1},
        {maxDim = 1, maxNnz = 1, maxFactorNnz = 1, maxDenseBytes = IntInf.fromInt 1, maxFormatBytes = IntInf.fromInt ~5, maxTensorRank = 1, maxBlockSize = 1},
        {maxDim = 1, maxNnz = 1, maxFactorNnz = 1, maxDenseBytes = IntInf.fromInt 1, maxFormatBytes = IntInf.fromInt 1, maxTensorRank = 0, maxBlockSize = 1},
        {maxDim = 1, maxNnz = 1, maxFactorNnz = 1, maxDenseBytes = IntInf.fromInt 1, maxFormatBytes = IntInf.fromInt 1, maxTensorRank = 1, maxBlockSize = ~1}
      ]
    in
      Expect.eq Int.toString ("17 error_code variants", 17, fn () => List.length allCodes);
      check ("codeToString non-empty and distinct",
        List.all (fn s => String.size s > 0) names andalso allDistinct names);
      List.app (fn c =>
        let
          val nm = E.codeToString c
          val msg = "test-" ^ nm
        in
          Expect.eq (fn s => s) ("format " ^ nm, "[" ^ nm ^ "] " ^ msg,
            fn () => E.format {code = c, message = msg});
          expectSparseErr ("fail raises " ^ nm, c, fn () => E.fail (c, msg));
          Expect.raises ("SparseError alias matches " ^ nm,
            fn E.SparseError {code, ...} => code = c | _ => false,
            fn () => E.fail (c, msg))
        end) allCodes;
      check ("SparseLimits.default >= strict and unlimited >= default",
        #maxDim unlLim >= #maxDim defLim andalso #maxDim defLim >= #maxDim strLim
        andalso #maxNnz unlLim >= #maxNnz defLim andalso #maxNnz defLim >= #maxNnz strLim
        andalso #maxFactorNnz unlLim >= #maxFactorNnz defLim andalso #maxFactorNnz defLim >= #maxFactorNnz strLim
        andalso IntInf.>= (#maxDenseBytes unlLim, #maxDenseBytes defLim)
        andalso IntInf.>= (#maxDenseBytes defLim, #maxDenseBytes strLim)
        andalso IntInf.>= (#maxFormatBytes unlLim, #maxFormatBytes defLim)
        andalso IntInf.>= (#maxFormatBytes defLim, #maxFormatBytes strLim)
        andalso #maxTensorRank unlLim >= #maxTensorRank defLim andalso #maxTensorRank defLim >= #maxTensorRank strLim
        andalso #maxBlockSize unlLim >= #maxBlockSize defLim andalso #maxBlockSize defLim >= #maxBlockSize strLim
        andalso #maxDim strLim > 0
        andalso #maxNnz strLim > 0);
      SL.validate defLim;
      SL.validate strLim;
      SL.validate unlLim;
      List.app (fn bl =>
        expectSparseErr ("SparseLimits.validate rejects non-positive bound", E.InvalidOption,
          fn () => SL.validate bl)) badLims
    end

  fun testAllSixFormatsRoundTrip () =
    let
      (* 4x6 matrix divisible by (2, 2) and (2, 3) *)
      val dense = T.fromList D.f64 ([4, 6], [
        1.0,  0.0,  0.0,  2.0,  0.0,  0.0,
        0.0,  3.0,  0.0,  0.0, ~4.0,  0.0,
        5.0,  0.0,  6.0,  0.0,  0.0,  7.0,
        0.0,  0.0,  0.0,  8.0,  0.0, ~9.0
      ])
      val csr0 = SM.fromTensor {tol = 0.0} dense
      val formats = [
        ("Csr", SM.Csr),
        ("Csc", SM.Csc),
        ("Coo", SM.Coo),
        ("Bsr(2,2)", SM.Bsr (2, 2)),
        ("Bsc(2,3)", SM.Bsc (2, 3)),
        ("Dia", SM.Dia)
      ]
      fun checkFormat (label, fmt) =
        let
          val m = SM.convert fmt csr0
          val backDense = SM.toTensor m
          val backCsr = SM.toCsr m
          val d0 = SM.diag 0 m
          val d2 = SM.diag 2 m
          val dm2 = SM.diag ~2 m
          val r2 = SM.rowEntries (m, 2)
          val c3 = SM.colEntries (m, 3)
        in
          check (label ^ " format tag", SM.format m = fmt);
          check (label ^ " shape", SM.shape m = (4, 6) andalso SM.rows m = 4 andalso SM.cols m = 6);
          check (label ^ " toTensor exact",
            tensorEqBy (fn (a, b) => Real.== (a, b)) (dense, backDense));
          check (label ^ " sub all entries",
            List.all (fn x => x) (List.concat (List.tabulate (4, fn r =>
              List.tabulate (6, fn c =>
                Real.== (SM.sub (m, r, c), T.get (dense, [r, c])))))));
          check (label ^ " diag 0/2/-2",
            tensorEqBy Real.== (d0, T.fromList D.f64 ([4], [1.0, 3.0, 6.0, 8.0]))
            andalso tensorEqBy Real.== (d2, T.fromList D.f64 ([4], [0.0, 0.0, 0.0, ~9.0]))
            andalso tensorEqBy Real.== (dm2, T.fromList D.f64 ([2], [5.0, 0.0])));
          check (label ^ " rowEntries(2) nonzero match",
            List.length (List.filter (fn (_, v) => not (Real.== (v, 0.0))) r2) = 3
            andalso ListPair.all (fn ((c1, v1), (c2, v2)) => c1 = c2 andalso Real.== (v1, v2))
              (List.filter (fn (_, v) => not (Real.== (v, 0.0))) r2, [(0, 5.0), (2, 6.0), (5, 7.0)]));
          check (label ^ " colEntries(3) nonzero match",
            List.length (List.filter (fn (_, v) => not (Real.== (v, 0.0))) c3) = 2
            andalso ListPair.all (fn ((r1, v1), (r2, v2)) => r1 = r2 andalso Real.== (v1, v2))
              (List.filter (fn (_, v) => not (Real.== (v, 0.0))) c3, [(0, 2.0), (3, 8.0)]));
          check (label ^ " round-trip toCsr",
            tensorEqBy Real.== (dense, SM.toTensor backCsr))
        end

      (* Direct raw constructors for all 6 formats *)
      val csrRaw = SM.fromCsrReal {
        rows = 2, cols = 3,
        rowPtr = Vector.fromList [0, 2, 3],
        colIdx = Vector.fromList [0, 2, 1],
        values = RealVector.fromList [1.5, ~2.5, 4.0]
      }
      val cscRaw = SM.fromCscReal {
        rows = 2, cols = 3,
        colPtr = Vector.fromList [0, 1, 2, 3],
        rowIdx = Vector.fromList [0, 1, 0],
        values = RealVector.fromList [1.5, 4.0, ~2.5]
      }
      val cooRaw = SM.fromCoo D.f64 {
        rows = 2, cols = 3,
        rowIdx = Vector.fromList [0, 1, 0],
        colIdx = Vector.fromList [0, 1, 2],
        values = Vector.fromList [1.5, 4.0, ~2.5]
      }
      val bsrRaw = SM.fromBsr D.f64 {
        rows = 2, cols = 4, blockShape = (2, 2),
        blockPtr = Vector.fromList [0, 1],
        blockIdx = Vector.fromList [1],
        blocks = T.fromList D.f64 ([1, 2, 2], [1.0, 2.0, 3.0, 4.0])
      }
      val bscRaw = SM.fromBsc D.f64 {
        rows = 2, cols = 4, blockShape = (2, 2),
        blockPtr = Vector.fromList [0, 0, 1],
        blockIdx = Vector.fromList [0],
        blocks = T.fromList D.f64 ([1, 2, 2], [1.0, 2.0, 3.0, 4.0])
      }
      val diaBuilt = SM.diags D.f64 {
        shape = (3, 4),
        offsets = Vector.fromList [~1, 0, 2],
        diags = [
          T.fromList D.f64 ([2], [7.0, 8.0]),
          T.fromList D.f64 ([3], [1.0, 2.0, 3.0]),
          T.fromList D.f64 ([2], [5.0, 6.0])
        ]
      }
      val diaRaw = SM.fromDia D.f64 {
        rows = 3, cols = 4,
        offsets = SM.diaOffsets diaBuilt,
        diags = SM.diaData diaBuilt
      }
      val symMat = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 2.0), (0, 2, 3.0), (2, 0, 3.0), (1, 1, 4.0)]
      }
      val structSymOnly = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 1, 1.0), (1, 0, 2.0)]
      }
      val hermMat = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [
          (0, 0, {re = 5.0, im = 0.0}),
          (0, 1, {re = 1.0, im = ~2.0}),
          (1, 0, {re = 1.0, im = 2.0}),
          (1, 1, {re = 3.0, im = 0.0})
        ]
      }
    in
      List.app checkFormat formats;
      (* Chain across all 6 formats without loss *)
      let
        val chained =
          SM.toCsr (SM.toDia (SM.toBsc (2, 3) (SM.toBsr (2, 2) (SM.toCoo (SM.toCsc csr0)))))
      in
        check ("6-format chain round-trip",
          tensorEqBy Real.== (dense, SM.toTensor chained))
      end;
      check ("fromCsrReal/fromCscReal/fromCoo equivalence",
        tensorEqBy Real.== (SM.toTensor csrRaw, SM.toTensor cscRaw)
        andalso tensorEqBy Real.== (SM.toTensor csrRaw, SM.toTensor cooRaw));
      check ("fromBsr/fromBsc equivalence",
        SM.blockShape bsrRaw = SOME (2, 2)
        andalso SM.blockShape bscRaw = SOME (2, 2)
        andalso SM.blockShape csrRaw = NONE
        andalso tensorEqBy Real.== (SM.toTensor bsrRaw, SM.toTensor bscRaw));
      check ("diags & fromDia equivalence",
        tensorEqBy Real.== (SM.toTensor diaBuilt, SM.toTensor diaRaw)
        andalso Real.== (SM.sub (diaRaw, 1, 0), 7.0)
        andalso Real.== (SM.sub (diaRaw, 0, 2), 5.0)
        andalso Real.== (SM.sub (diaRaw, 1, 3), 6.0));
      check ("symmetry & hermiticity queries",
        SM.isStructurallySymmetric symMat
        andalso SM.isSymmetric {tol = 0.0} symMat
        andalso SM.isStructurallySymmetric structSymOnly
        andalso not (SM.isSymmetric {tol = 0.0} structSymOnly)
        andalso SM.isHermitian {tol = 1.0e~12} hermMat
        andalso not (SM.isSymmetric {tol = 1.0e~12} hermMat));
      check ("empty 0x0 and rectangular 0x3",
        SM.nnz (SM.empty D.f64 (0, 0)) = 0
        andalso Real.== (SM.density (SM.empty D.f64 (0, 0)), 0.0)
        andalso T.shape (SM.toTensor (SM.empty D.f64 (0, 3))) = [0, 3]);
      check ("eye F64",
        tensorEqBy Real.== (SM.toTensor (SM.eye D.f64 3), T.identity D.f64 3))
    end

  fun testAll17DtypesAndBoxed () =
    let
      fun verifyDtype (label : string, dt : 'a D.dtype, eqFn : 'a * 'a -> bool, v1 : 'a, v2 : 'a) : unit =
        let
          val m = SM.fromTriplets dt {
            rows = 2, cols = 4,
            entries = [(0, 1, v1), (1, 2, v2)]
          }
          val dense = SM.toTensor m
          val fromD = SM.fromTensor {tol = 0.0} dense
          val csc = SM.toCsc m
          val coo = SM.toCoo csc
          val bsr = SM.toBsr (2, 2) coo
          val bsc = SM.toBsc (2, 2) bsr
          val dia = SM.toDia bsc
          val back = SM.toCsr dia
        in
          check (label ^ " dtype id", D.id (SM.dtype m) = D.id dt);
          check (label ^ " all-6-format round-trip",
            eqFn (SM.sub (m, 0, 1), v1)
            andalso eqFn (SM.sub (m, 1, 2), v2)
            andalso eqFn (SM.sub (m, 0, 0), D.zeroOf dt)
            andalso tensorEqBy eqFn (dense, SM.toTensor back)
            andalso tensorEqBy eqFn (dense, SM.toTensor fromD))
        end

      val gf7 = mkGf7 ()
      val z6 = mkZ6Ring ()
    in
      verifyDtype ("F64", D.f64, Real.==, 2.5, ~3.75);
      verifyDtype ("F32", D.f32, Real32.==, r32 1.25, r32 ~0.5);
      verifyDtype ("F16", D.f16, op =, D.Float16.fromReal 1.5, D.Float16.fromReal ~2.0);
      verifyDtype ("BF16", D.bf16, op =, D.BFloat16.fromReal 3.5, D.BFloat16.fromReal ~4.0);
      verifyDtype ("C128", D.c128, fn (a, b) => c128Approx (0.0, a, b),
        {re = 1.25, im = ~2.5}, {re = ~0.5, im = 3.0});
      verifyDtype ("C64", D.c64,
        fn (a, b) => Real32.== (#re a, #re b) andalso Real32.== (#im a, #im b),
        {re = r32 1.5, im = r32 ~0.25}, {re = r32 0.0, im = r32 2.0});
      verifyDtype ("I64", D.i64, op =, Int64.fromInt 42, Int64.fromInt ~17);
      verifyDtype ("I32", D.i32, op =, Int32.fromInt 123, Int32.fromInt ~99);
      verifyDtype ("I16", D.i16, op =, Int16.fromInt 320, Int16.fromInt ~45);
      verifyDtype ("I8", D.i8, op =, Int8.fromInt 12, Int8.fromInt ~7);
      verifyDtype ("U64", D.u64, op =, Word64.fromInt 1000, Word64.fromInt 7);
      verifyDtype ("U32", D.u32, op =, Word32.fromInt 500, Word32.fromInt 19);
      verifyDtype ("U16", D.u16, op =, Word16.fromInt 255, Word16.fromInt 3);
      verifyDtype ("U8", D.u8, op =, Word8.fromInt 200, Word8.fromInt 9);
      verifyDtype ("Bool", D.bool, op =, true, true);
      verifyDtype ("IntInf", D.intInf, op =,
        IntInf.fromInt 1000000000, IntInf.fromInt ~987654321);
      verifyDtype ("Rational", D.rational, op =, q (3, 7), q (~5, 11));
      verifyDtype ("Boxed-GF(7)", gf7, op =, 5, 3);
      verifyDtype ("Boxed-Z/6Z", z6, op =, 4, 5)
    end

  fun testBuildersCooDokLil () =
    let
      (* CooBuilder with Sum, KeepLast, Reject *)
      val b = SB.CooBuilder.create D.f64 (3, 4)
      val () = SB.CooBuilder.reserve (b, 8)
      val () = SB.CooBuilder.push (b, 0, 1, 2.0)
      val () = SB.CooBuilder.pushMany (b, [(0, 1, 3.5), (2, 3, ~1.0), (1, 0, 0.0)])
      val mSum = SB.CooBuilder.toCsr SB.Sum b
      val mLast = SB.CooBuilder.toCsc SB.KeepLast b
      val mCoo = SB.CooBuilder.toCoo b
      val b2 = SB.CooBuilder.create D.f64 (2, 4)
      val () = SB.CooBuilder.pushMany (b2, [(0, 0, 1.0), (0, 0, 2.0), (1, 2, 4.0)])
      val mBsr = SB.CooBuilder.toBsr (2, 2) SB.Sum b2

      (* Dok *)
      val dok = SB.Dok.create D.f64 (3, 3)
      val () = SB.Dok.set (dok, 0, 1, 2.0)
      val () = SB.Dok.addTo (dok, 0, 1, 3.0)
      val () = SB.Dok.addTo (dok, 2, 0, 4.0)
      val () = SB.Dok.set (dok, 1, 2, 0.0) (* explicit zero *)
      val dokHas12Before = SB.Dok.contains (dok, 1, 2)
      val dokNnzBefore = SB.Dok.nnz dok
      val dokCsr = SB.Dok.toCsr dok
      val () = SB.Dok.delete (dok, 1, 2)
      val dokHas12After = SB.Dok.contains (dok, 1, 2)
      val dokCsc = SB.Dok.toCsc dok
      val dokCoo = SB.Dok.toCoo dok

      (* Lil *)
      val lil = SB.Lil.create D.f64 (3, 3)
      val () = SB.Lil.set (lil, 1, 2, 9.0)
      val () = SB.Lil.set (lil, 1, 0, 4.0)
      val () = SB.Lil.set (lil, 1, 2, 5.0)
      val () = SB.Lil.setRow (lil, 0, [(2, ~1.0), (0, 2.0), (1, 0.0)])
      val lilRow0 = SB.Lil.rowEntries (lil, 0)
      val lilCsr = SB.Lil.toCsr lil
      val lilCsc = SB.Lil.toCsc lil
    in
      check ("CooBuilder.nnz", SB.CooBuilder.nnz b = 4);
      check ("CooBuilder Sum preserves explicit zero & sums duplicates",
        SM.nnz mSum = 3
        andalso Real.== (SM.sub (mSum, 0, 1), 5.5)
        andalso Real.== (SM.sub (mSum, 1, 0), 0.0)
        andalso Real.== (SM.sub (mSum, 2, 3), ~1.0));
      check ("CooBuilder KeepLast",
        Real.== (SM.sub (mLast, 0, 1), 3.5) andalso SM.format mLast = SM.Csc);
      check ("CooBuilder toCoo preserves insertion count",
        SM.format mCoo = SM.Coo andalso SM.nnz mCoo = 4);
      expectSparseErr ("CooBuilder Reject raises InvalidFormat on duplicate",
        E.InvalidFormat, fn () => SB.CooBuilder.toCsr SB.Reject b);
      check ("CooBuilder toBsr",
        SM.format mBsr = SM.Bsr (2, 2)
        andalso Real.== (SM.sub (mBsr, 0, 0), 3.0)
        andalso Real.== (SM.sub (mBsr, 1, 2), 4.0));

      check ("Dok get/set/addTo/contains/delete",
        dokHas12Before
        andalso dokNnzBefore = 3
        andalso SM.nnz dokCsr = 3
        andalso Real.== (SM.sub (dokCsr, 0, 1), 5.0)
        andalso not dokHas12After
        andalso SB.Dok.nnz dok = 2
        andalso Real.== (SB.Dok.get (dok, 1, 2), 0.0)
        andalso Real.== (SB.Dok.get (dok, 2, 0), 4.0)
        andalso SM.nnz dokCsc = 2
        andalso SM.nnz dokCoo = 2);

      check ("Lil set/setRow/rowEntries/toCsr/toCsc",
        SB.Lil.nnz lil = 5
        andalso Real.== (SB.Lil.get (lil, 1, 2), 5.0)
        andalso List.length lilRow0 = 3
        andalso Real.== (SM.sub (lilCsr, 0, 0), 2.0)
        andalso Real.== (SM.sub (lilCsr, 0, 2), ~1.0)
        andalso Real.== (SM.sub (lilCsc, 1, 2), 5.0))
    end

  fun testExplicitZerosVsPrune () =
    let
      val mTrip = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 0.0), (0, 1, 1.0e~6), (1, 1, 2.5), (2, 0, ~0.0), (2, 2, 0.0)]
      }
      val mCancel = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 3.0), (0, 0, ~3.0), (1, 1, 5.0)]
      }
      val mTrans = SM.transpose mTrip
      val mElim = SM.eliminateZeros mTrip
      val mPruned = SM.prune {tol = 1.0e~5} mTrip

      val dense = T.fromList D.f64 ([2, 2], [0.0, 1.0e~6, 2.0, ~1.0e~7])
      val fromT0 = SM.fromTensor {tol = 0.0} dense
      val fromTTol = SM.fromTensor {tol = 1.0e~6} dense

      (* Gate 2 regression: prune {tol=0.0} preserves NaN (F64 & C128) while removing 0.0 *)
      val nan = 0.0 / 0.0
      val mNanF64 = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, nan), (0, 1, 0.0), (1, 0, ~0.0), (1, 1, 2.0)]
      }
      val pNanF64 = SM.prune {tol = 0.0} mNanF64
      val mNanC128 = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [
          (0, 0, {re = nan, im = 0.0}),
          (0, 1, {re = 0.0, im = 0.0}),
          (1, 0, {re = 1.0, im = nan}),
          (1, 1, {re = 0.0, im = ~0.0})
        ]
      }
      val pNanC128 = SM.prune {tol = 0.0} mNanC128

      (* Gate 2 regression: tril/triu/diag with Int.maxInt/Int.minInt offsets do not Overflow *)
      val bigPos = case Int.maxInt of SOME m => m | NONE => 1073741823
      val bigNeg = case Int.minInt of SOME m => m | NONE => ~1073741824
      val mTri = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 1, 1.0), (1, 0, 2.0)]}
      val mTrilMax = SM.tril bigPos mTri
      val mTrilMin = SM.tril bigNeg mTri
      val mTriuMax = SM.triu bigPos mTri
      val mTriuMin = SM.triu bigNeg mTri
      val dMax = SM.diag bigPos mTri
      val dMin = SM.diag bigNeg mTri
    in
      check ("fromTriplets preserves explicit structural zeros",
        SM.nnz mTrip = 5);
      check ("fromTriplets cancelling duplicates preserve structural zero",
        SM.nnz mCancel = 2 andalso Real.== (SM.sub (mCancel, 0, 0), 0.0));
      check ("transpose preserves explicit zeros",
        SM.nnz mTrans = 5);
      check ("eliminateZeros removes exact zeros including -0.0 but keeps 1e-6",
        SM.nnz mElim = 2 andalso Real.== (SM.sub (mElim, 0, 1), 1.0e~6));
      check ("prune {tol=1e-5} removes entries with |v| <= tol",
        SM.nnz mPruned = 1 andalso Real.== (SM.sub (mPruned, 1, 1), 2.5));
      check ("prune {tol=0.0} preserves NaN (F64 & C128) while stripping 0.0",
        SM.nnz pNanF64 = 2 andalso Real.isNan (SM.sub (pNanF64, 0, 0))
        andalso Real.== (SM.sub (pNanF64, 1, 1), 2.0)
        andalso SM.nnz pNanC128 = 2
        andalso Real.isNan (#re (SM.sub (pNanC128, 0, 0)))
        andalso Real.isNan (#im (SM.sub (pNanC128, 1, 0))));
      check ("tril/triu/diag extreme Int.maxInt/Int.minInt offsets do not Overflow",
        SM.nnz mTrilMax = 2 andalso SM.nnz mTrilMin = 0
        andalso SM.nnz mTriuMax = 0 andalso SM.nnz mTriuMin = 2
        andalso T.size dMax = 0 andalso T.size dMin = 0);
      check ("fromTensor {tol} keeps |v| > tol",
        SM.nnz fromT0 = 3 andalso SM.nnz fromTTol = 1
        andalso Real.== (SM.sub (fromTTol, 1, 0), 2.0));
      expectSparseErr ("prune rejects negative tol",
        E.InvalidOption, fn () => SM.prune {tol = ~0.1} mTrip);
      expectSparseErr ("prune rejects NaN tol",
        E.InvalidOption, fn () => SM.prune {tol = 0.0 / 0.0} mTrip)
    end

  fun testErrorGuards () =
    let
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
      val tNan = T.fromList D.f64 ([2, 2], [1.0, nan, 2.0, 3.0])
      val tInf = T.fromList D.f64 ([2, 2], [1.0, posInf, 2.0, 3.0])
      val tNegInf = T.fromList D.f64 ([2, 2], [1.0, negInf, 2.0, 3.0])
      val tF32Nan = T.fromList D.f32 ([2, 2], [r32 1.0, r32 nan, r32 2.0, r32 3.0])
      val tC128Inf = T.fromList D.c128 ([1, 2], [{re = 1.0, im = 0.0}, {re = 0.0, im = posInf}])

      val mCsr = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 1.0)]}
      val mCsc = SM.toCsc mCsr
      val mCoo = SM.toCoo mCsr
      val mBsr = SM.toBsr (2, 2) mCsr
      val mDia = SM.toDia mCsr
      val boxedRealDt : real D.dtype = D.ring ("BoxedReal", {
        zero = 0.0, one = 1.0,
        add = op +, sub = op -, mul = op *, neg = ~,
        eq = Real.==, toString = Real.toString
      })
      val mBoxedReal = SM.fromTriplets boxedRealDt {rows = 2, cols = 2, entries = [(0, 0, 7.0)]}

      val tightLim : SL.t = {
        maxDim = 4,
        maxNnz = 2,
        maxFactorNnz = 2,
        maxDenseBytes = IntInf.fromInt 16,
        maxFormatBytes = IntInf.fromInt 64,
        maxTensorRank = 4,
        maxBlockSize = 2
      }
    in
      expectSparseErr ("fromTensor rejects NaN", E.NonFiniteInput,
        fn () => SM.fromTensor {tol = 0.0} tNan);
      expectSparseErr ("fromTensor rejects +Inf", E.NonFiniteInput,
        fn () => SM.fromTensor {tol = 0.0} tInf);
      expectSparseErr ("fromTensor rejects -Inf", E.NonFiniteInput,
        fn () => SM.fromTensor {tol = 0.0} tNegInf);
      expectSparseErr ("fromTensor rejects F32 NaN", E.NonFiniteInput,
        fn () => SM.fromTensor {tol = 0.0} tF32Nan);
      expectSparseErr ("fromTensor rejects C128 Inf", E.NonFiniteInput,
        fn () => SM.fromTensor {tol = 0.0} tC128Inf);
      expectSparseErr ("fromTensor rejects NaN tol", E.InvalidOption,
        fn () => SM.fromTensor {tol = nan} (T.identity D.f64 2));
      expectSparseErr ("fromTensor rejects negative tol", E.InvalidOption,
        fn () => SM.fromTensor {tol = ~0.5} (T.identity D.f64 2));
      expectSparseErr ("fromTensor rejects non-2D tensor", E.DimensionMismatch,
        fn () => SM.fromTensor {tol = 0.0} (T.ones D.f64 [3]));

      (* InvalidFormat on mismatched format-specific raw accessors *)
      expectSparseErr ("rowPtr on CSC -> InvalidFormat", E.InvalidFormat,
        fn () => SM.rowPtr mCsc);
      expectSparseErr ("colIdx on COO -> InvalidFormat", E.InvalidFormat,
        fn () => SM.colIdx mCoo);
      expectSparseErr ("colPtr on CSR -> InvalidFormat", E.InvalidFormat,
        fn () => SM.colPtr mCsr);
      expectSparseErr ("rowIdx on DIA -> InvalidFormat", E.InvalidFormat,
        fn () => SM.rowIdx mDia);
      expectSparseErr ("cooRows on CSR -> InvalidFormat", E.InvalidFormat,
        fn () => SM.cooRows mCsr);
      expectSparseErr ("cooCols on BSR -> InvalidFormat", E.InvalidFormat,
        fn () => SM.cooCols mBsr);
      expectSparseErr ("blockPtr on CSR -> InvalidFormat", E.InvalidFormat,
        fn () => SM.blockPtr mCsr);
      expectSparseErr ("blockIdx on CSC -> InvalidFormat", E.InvalidFormat,
        fn () => SM.blockIdx mCsc);
      expectSparseErr ("blocks on DIA -> InvalidFormat", E.InvalidFormat,
        fn () => SM.blocks mDia);
      expectSparseErr ("diaOffsets on CSR -> InvalidFormat", E.InvalidFormat,
        fn () => SM.diaOffsets mCsr);
      expectSparseErr ("diaData on BSR -> InvalidFormat", E.InvalidFormat,
        fn () => SM.diaData mBsr);

      (* InvalidDtype on valuesReal for non-F64 real witness *)
      expectSparseErr ("valuesReal on boxed real -> InvalidDtype", E.InvalidDtype,
        fn () => SM.valuesReal mBoxedReal);
      check ("valuesReal on F64 succeeds",
        RealVector.length (SM.valuesReal mCsr) = 1);

      (* LimitExceeded *)
      expectSparseErr ("fromTripletsWithLimits maxDim", E.LimitExceeded,
        fn () => SM.fromTripletsWithLimits tightLim D.f64 {rows = 5, cols = 2, entries = []});
      expectSparseErr ("fromTripletsWithLimits maxNnz", E.LimitExceeded,
        fn () => SM.fromTripletsWithLimits tightLim D.f64 {
          rows = 3, cols = 3,
          entries = [(0, 0, 1.0), (1, 1, 2.0), (2, 2, 3.0)]
        });
      expectSparseErr ("fromCooWithLimits maxNnz", E.LimitExceeded,
        fn () => SM.fromCooWithLimits tightLim D.f64 {
          rows = 3, cols = 3,
          rowIdx = Vector.fromList [0, 1, 2],
          colIdx = Vector.fromList [0, 1, 2],
          values = Vector.fromList [1.0, 2.0, 3.0]
        });
      expectSparseErr ("fromCsrWithLimits maxNnz", E.LimitExceeded,
        fn () => SM.fromCsrWithLimits tightLim D.f64 {
          rows = 3, cols = 3,
          rowPtr = Vector.fromList [0, 1, 2, 3],
          colIdx = Vector.fromList [0, 1, 2],
          values = Vector.fromList [1.0, 2.0, 3.0]
        });
      expectSparseErr ("toTensorWithLimits maxDenseBytes", E.LimitExceeded,
        fn () => SM.toTensorWithLimits tightLim (SM.eye D.f64 3));
      expectSparseErr ("CooBuilder.createWithLimits maxDim", E.LimitExceeded,
        fn () => SB.CooBuilder.createWithLimits tightLim D.f64 (5, 2));
      expectSparseErr ("CooBuilder push maxNnz", E.LimitExceeded,
        fn () =>
          let
            val b = SB.CooBuilder.createWithLimits tightLim D.f64 (3, 3)
          in
            SB.CooBuilder.pushMany (b, [(0, 0, 1.0), (1, 1, 2.0), (2, 2, 3.0)])
          end)
    end

  fun testDynSparse () =
    let
      val mI16 = SM.fromTriplets D.i16 {
        rows = 2, cols = 2,
        entries = [(0, 0, Int16.fromInt 2), (0, 1, Int16.fromInt ~3), (1, 1, Int16.fromInt 4)]
      }
      val mF32 = SM.fromTriplets D.f32 {
        rows = 2, cols = 2,
        entries = [(0, 0, r32 0.5), (1, 0, r32 1.5), (1, 1, r32 2.0)]
      }
      val mC64 = SM.fromTriplets D.c64 {
        rows = 2, cols = 2,
        entries = [(0, 1, {re = r32 1.0, im = r32 2.0})]
      }
      val mBool = SM.fromTriplets D.bool {
        rows = 2, cols = 2,
        entries = [(0, 0, true), (1, 1, true)]
      }
      val dI16 = DS.pack mI16
      val dF32 = DS.pack mF32
      val dC64 = DS.pack mC64
      val dBool = DS.pack mBool

      val (pI16, pF32) = DS.promotePair (dI16, dF32)
      val (pF32b, pC64) = DS.promotePair (dF32, dC64)
      val (pBool, pI16b) = DS.promotePair (dBool, dI16)
      val dSum = DS.add (dI16, dF32)
      val dProd = DS.matMul (dI16, dF32)
      val dVec = DS.matVec (dI16, DT.pack (T.fromList D.f32 ([2], [r32 1.0, r32 2.0])))
      val castF64 = DS.cast D.F64 dI16

      val gf7 = mkGf7 ()
      val z6 = mkZ6Ring ()
      val dGf7 = DS.pack (SM.fromTriplets gf7 {rows = 2, cols = 2, entries = [(0, 0, 3), (1, 1, 5)]})
      val dZ6 = DS.pack (SM.fromTriplets z6 {rows = 2, cols = 2, entries = [(0, 0, 2), (1, 1, 4)]})
      val (dGf7a, dGf7b) = DS.promotePair (dGf7, dGf7)
    in
      check ("DynSparse pack/unpack/metadata",
        DS.dtypeId dI16 = D.I16
        andalso DS.shape dI16 = (2, 2) andalso DS.rows dI16 = 2 andalso DS.cols dI16 = 2
        andalso DS.nnz dI16 = 3 andalso DS.format dI16 = SM.Csr
        andalso Option.isSome (DS.unpack D.i16 dI16)
        andalso not (Option.isSome (DS.unpack D.f64 dI16)));
      expectSparseErr ("unpackExn mismatch raises InvalidDtype", E.InvalidDtype,
        fn () => DS.unpackExn D.f64 dI16);

      (* NEP-50 promotePair *)
      check ("promotePair (I16, F32) -> (F32, F32)",
        DS.dtypeId pI16 = D.F32 andalso DS.dtypeId pF32 = D.F32);
      check ("promotePair (F32, C64) -> (C64, C64)",
        DS.dtypeId pF32b = D.C64 andalso DS.dtypeId pC64 = D.C64);
      check ("promotePair (Bool, I16) -> (I16, I16)",
        DS.dtypeId pBool = D.I16 andalso DS.dtypeId pI16b = D.I16);
      check ("promotePair same Boxed witness succeeds",
        DS.dtypeId dGf7a = D.id gf7 andalso DS.dtypeId dGf7b = D.id gf7);
      expectSparseErr ("promotePair distinct Boxed witnesses raises InvalidDtype", E.InvalidDtype,
        fn () => DS.promotePair (dGf7, dZ6));
      expectSparseErr ("promotePair Boxed with F64 raises InvalidDtype", E.InvalidDtype,
        fn () => DS.promotePair (dGf7, castF64));

      (* DynSparse arithmetic & format conversions *)
      let
        val sumF32 = DS.unpackExn D.f32 dSum
        val prodF32 = DS.unpackExn D.f32 dProd
        val vecF32 = DT.unpackExn D.f32 dVec
        val f64M = DS.unpackExn D.f64 castF64
        val diaD = DS.toDia (DS.toBsc (2, 2) (DS.toBsr (2, 2) (DS.toCoo (DS.toCsc dF32))))
      in
        check ("DynSparse.add I16 + F32",
          Real32.== (SM.sub (sumF32, 0, 0), r32 2.5)
          andalso Real32.== (SM.sub (sumF32, 0, 1), r32 ~3.0)
          andalso Real32.== (SM.sub (sumF32, 1, 0), r32 1.5)
          andalso Real32.== (SM.sub (sumF32, 1, 1), r32 6.0));
        check ("DynSparse.matMul I16 * F32",
          Real32.== (SM.sub (prodF32, 0, 0), r32 ~3.5)
          andalso Real32.== (SM.sub (prodF32, 0, 1), r32 ~6.0)
          andalso Real32.== (SM.sub (prodF32, 1, 0), r32 6.0)
          andalso Real32.== (SM.sub (prodF32, 1, 1), r32 8.0));
        check ("DynSparse.matVec I16 * F32",
          Real32.== (T.get (vecF32, [0]), r32 ~4.0)
          andalso Real32.== (T.get (vecF32, [1]), r32 8.0));
        check ("DynSparse.cast F64",
          Real.== (SM.sub (f64M, 0, 1), ~3.0));
        check ("DynSparse format conversions & Boxed round-trip",
          DS.format diaD = SM.Dia
          andalso DS.nnz (DS.eliminateZeros (DS.toDia dGf7)) = 2)
      end
    end

  fun testFormatRoundTripProperty () =
    let
      val gen = Gen.triple (Gen.intRange (1, 6), Gen.intRange (1, 6), Gen.intRange (1, 50000))
      fun show (r, c, s) =
        "r=" ^ Int.toString r ^ " c=" ^ Int.toString c ^ " s=" ^ Int.toString s
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = 30,
        maxSize = 50,
        maxDiscards = 150,
        maxShrinks = 100,
        exhaustiveBelow = 0,
        smallScope = 6
      }
      val prop = Prop.forAllGen (gen, show) (fn (r, c, s) =>
        let
          val rng = Random.fromSeed (Word64.fromInt s)
          val (raw, rng2) = Tensor.randUniform {low = ~5.0, high = 5.0} [r, c] rng
          val (maskR, _) = Tensor.randUniform {low = 0.0, high = 1.0} [r, c] rng2
          val sparseDense = T.tabulate D.f64 ([r, c], fn [i, j] =>
            if T.get (maskR, [i, j]) < 0.45 then T.get (raw, [i, j]) else 0.0
          | _ => 0.0)
          val csr = SM.fromTensor {tol = 0.0} sparseDense
          val round =
            SM.toCsr (SM.toDia (SM.toBsc (1, 1) (SM.toBsr (1, 1) (SM.toCoo (SM.toCsc csr)))))
        in
          Prop.holds (
            tensorEqBy Real.== (sparseDense, SM.toTensor round)
            andalso SM.nnz (SM.eliminateZeros round) = SM.nnz csr)
        end)
      val res = Check.check cfg "sparse-mat-6format-roundtrip" prop
    in
      check ("QuickCheck 6-format round-trip", Check.passed res)
    end

  fun testAuditRegressions () =
    let
      (* 1. RDia transpose with truncated L < diaMaxLen must recompute nnzCount cleanly *)
      val diaTrunc0 = SM.fromDia D.f64 {
        rows = 4, cols = 6,
        offsets = Vector.fromList [0],
        diags = T.fromList D.f64 ([1, 2], [3.0, 5.0])
      }
      val diaTrunc0T = SM.transpose diaTrunc0
      val diaTruncShift = SM.fromDia D.f64 {
        rows = 4, cols = 6,
        offsets = Vector.fromList [1],
        diags = T.fromList D.f64 ([1, 3], [0.0, 7.0, 9.0])
      }
      val diaTruncShiftT = SM.transpose diaTruncShift

      (* 2. prune zeroes dropped elements inside kept BSR/BSC blocks & DIA diagonals *)
      val mPruneBase = SM.fromTriplets D.f64 {
        rows = 4, cols = 4,
        entries = [(0, 0, 2.0), (0, 1, 0.05), (1, 1, 0.02), (2, 2, 3.0), (3, 3, 0.01)]
      }
      val refPruned = SM.toTensor (SM.prune {tol = 0.1} mPruneBase)
      val bsrPruned = SM.prune {tol = 0.1} (SM.toBsr (2, 2) mPruneBase)
      val bscPruned = SM.prune {tol = 0.1} (SM.toBsc (2, 2) mPruneBase)
      val diaPruned = SM.prune {tol = 0.1} (SM.toDia mPruneBase)

      (* 3. diags pre-allocation OOM guard and duplicate/OOB offset validation *)
      val bigOffs = Vector.tabulate (10, fn i => i)
      val dummyDiags = List.tabulate (10, fn _ => T.zeros D.f64 [0])

      (* 4. toDia & toBsr on huge column extent (no O(ncols) OOM allocation) *)
      val wideDiaSrc = SM.fromTriplets D.f64 {
        rows = 100, cols = 50000000,
        entries = [(99, 0, 4.5)]
      }
      val wideDia = SM.toDia wideDiaSrc
      val wideBsrSrc = SM.fromTriplets D.f64 {
        rows = 2, cols = 50000000,
        entries = [(1, 49999998, 6.25)]
      }
      val wideBsr = SM.toBsr (2, 2) wideBsrSrc

      (* 5. isSymmetric on U8 (no unsigned wraparound) & C128 fast path *)
      val u8Mat = SM.fromTriplets D.u8 {
        rows = 2, cols = 2,
        entries = [(0, 1, Word8.fromInt 1), (1, 0, Word8.fromInt 2)]
      }
      val c128Sym = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [
          (0, 0, {re = 1.0, im = 2.0}),
          (0, 1, {re = 3.0, im = ~4.0}),
          (1, 0, {re = 3.0, im = ~4.0})
        ]
      }

      (* 6. scale on Bool across all 6 formats *)
      val boolMat = SM.fromTriplets D.bool {
        rows = 2, cols = 2,
        entries = [(0, 0, true), (1, 1, true)]
      }
      val boolScaledBsr = SM.scale (false, SM.toBsr (2, 2) boolMat)
      val boolScaledDia = SM.scale (false, SM.toDia boolMat)

      (* 7. Incompatible cast raises SparseError.InvalidDtype (not TensorError) *)
      val gf7 = mkGf7 ()
      val mGf7 = SM.fromTriplets gf7 {rows = 2, cols = 2, entries = [(0, 0, 3), (1, 1, 5)]}
      val dGf7 = DS.pack mGf7
      val vGf7 = DT.pack (T.fromList gf7 ([2], [2, 4]))
      val yGf7 = DT.unpackExn gf7 (DS.matVec (dGf7, vGf7))
    in
      check ("RDia truncated transpose matches dense transpose without Subscript",
        tensorEqBy Real.== (SM.toTensor diaTrunc0T, T.transpose (SM.toTensor diaTrunc0))
        andalso tensorEqBy Real.== (SM.toTensor diaTruncShiftT, T.transpose (SM.toTensor diaTruncShift))
        andalso SM.nnz (SM.toCoo diaTrunc0T) = SM.nnz diaTrunc0T
        andalso SM.nnz (SM.toCoo diaTruncShiftT) = SM.nnz diaTruncShiftT);
      check ("prune zeroes sub-threshold entries inside kept BSR/BSC blocks & DIA diagonals",
        tensorEqBy Real.== (SM.toTensor bsrPruned, refPruned)
        andalso tensorEqBy Real.== (SM.toTensor bscPruned, refPruned)
        andalso tensorEqBy Real.== (SM.toTensor diaPruned, refPruned)
        andalso Real.== (SM.sub (bsrPruned, 0, 1), 0.0)
        andalso Real.== (SM.sub (diaPruned, 3, 3), 0.0));
      expectSparseErr ("diags huge nd*L rejected pre-allocation", E.LimitExceeded,
        fn () => SM.diags D.f64 {shape = (10000000, 10000000), offsets = bigOffs, diags = dummyDiags});
      expectSparseErr ("diags duplicate offset rejected", E.InvalidFormat,
        fn () => SM.diags D.f64 {
          shape = (3, 3), offsets = Vector.fromList [0, 0],
          diags = [T.ones D.f64 [3], T.ones D.f64 [3]]
        });
      check ("toDia & toBsr handle 50M columns without O(ncols) OOM",
        SM.format wideDia = SM.Dia
        andalso Real.== (SM.sub (wideDia, 99, 0), 4.5)
        andalso SM.format wideBsr = SM.Bsr (2, 2)
        andalso Real.== (SM.sub (wideBsr, 1, 49999998), 6.25));
      check ("isSymmetric handles U8 without wraparound & C128 fast path",
        SM.isSymmetric {tol = 1.0} u8Mat
        andalso not (SM.isSymmetric {tol = 0.5} u8Mat)
        andalso SM.isSymmetric {tol = 1.0e~12} c128Sym
        andalso not (SM.isHermitian {tol = 1.0e~12} c128Sym));
      check ("scale Bool false zeroes BSR & DIA entries cleanly",
        not (SM.sub (boolScaledBsr, 0, 0))
        andalso not (SM.sub (boolScaledDia, 1, 1)));
      expectSparseErr ("SparseMat.cast boxed->f64 raises SparseError.InvalidDtype", E.InvalidDtype,
        fn () => SM.cast D.f64 mGf7);
      check ("DynSparse.matVec on Boxed GF(7) succeeds",
        T.get (yGf7, [0]) = 6 andalso T.get (yGf7, [1]) = 6)
    end

  val tests =
    Test.describe "sparse/mat_formats"
      [Test.it "sparse-error" testSparseError,
       Test.it "all-6-formats-round-trip" testAllSixFormatsRoundTrip,
       Test.it "all-17-dtypes-and-boxed" testAll17DtypesAndBoxed,
       Test.it "builders-coo-dok-lil" testBuildersCooDokLil,
       Test.it "explicit-zeros-vs-prune" testExplicitZerosVsPrune,
       Test.it "error-guards" testErrorGuards,
       Test.it "dyn-sparse" testDynSparse,
       Test.it "audit-regressions" testAuditRegressions,
       Test.it "format-round-trip-property" testFormatRoundTripProperty]
end

structure SparseMatFormatsTestsMain =
  Main (struct val name = "sparse/mat_formats" val tests = SparseMatFormatsTests.tests end)
val () = SparseMatFormatsTestsMain.main ()
