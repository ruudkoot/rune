(* libraries: test/unit test/property random rational io tensor sparse *)
(* Black-box acceptance and property tests for N-D SparseTensor (COO & CSF),
   mode-n unfold/fold, slice/permute, ttv/ttm/mttkrp/contract vs Einsum,
   explicit zeros vs pruning, and streaming FROSTT SparseTns. *)
structure SparseTensorCsfTests =
struct
  structure E = SparseError
  structure SL = SparseLimits
  structure D = TensorDtype
  structure T = Tensor
  structure EN = Einsum
  structure SM = SparseMat
  structure ST = SparseTensor
  structure STNS = SparseTns

  val check = Expect.that

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.Error {code, ...} => code = expected | _ => false,
      f)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun c128Approx (eps : real, a : D.complex128, b : D.complex128) : bool =
    approx (eps, #re a, #re b) andalso approx (eps, #im a, #im b)

  fun tensorCloseF64 (eps : real) (a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b
    andalso T.allClose {rtol = eps, atol = eps, equalNan = false} (a, b)

  fun tensorCloseC128 (eps : real) (a : T.c128, b : T.c128) : bool =
    T.shape a = T.shape b
    andalso ListPair.all (fn (x, y) => c128Approx (eps, x, y)) (T.toList a, T.toList b)

  fun tensorEqReal (a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b andalso ListPair.all Real.== (T.toList a, T.toList b)

  fun testRanksAndFormatsRoundTrip () =
    let
      (* Rank 0 scalar *)
      val s0 = ST.fromEntries D.f64 {shape = [], entries = [([], 3.5)]}
      val s0Empty = ST.empty D.f64 []
      (* Rank 1 *)
      val v1 = ST.fromCoords D.f64 {
        shape = [5],
        coords = [Vector.fromList [3, 1, 3]],
        values = Vector.fromList [2.0, ~1.5, 4.0]
      }
      (* Rank 2 *)
      val m2 = ST.fromEntries D.f64 {
        shape = [3, 4],
        entries = [([0, 2], 1.0), ([2, 1], ~2.5), ([1, 3], 4.0)]
      }
      (* Rank 3 *)
      val t3 = ST.fromEntries D.f64 {
        shape = [3, 4, 2],
        entries = [
          ([0, 1, 0], 1.5), ([2, 3, 1], ~2.0), ([0, 1, 0], 0.5),
          ([1, 0, 1], 3.25), ([2, 1, 0], 4.5)
        ]
      }
      (* Rank 4 *)
      val t4 = ST.fromEntries D.f64 {
        shape = [2, 3, 2, 4],
        entries = [
          ([0, 2, 1, 3], 7.0), ([1, 0, 0, 2], ~3.0),
          ([1, 2, 1, 0], 5.5), ([0, 0, 1, 1], 2.25)
        ]
      }

      val d3 = ST.toTensor t3
      val t3FromDense = ST.fromTensor {tol = 0.0} d3
      val csf3A = ST.toCsf [0, 1, 2] t3
      val csf3B = ST.toCsf [2, 0, 1] t3
      val coo3Back = ST.toCoo csf3B

      val d4 = ST.toTensor t4
      val csf4 = ST.toCsf [3, 1, 0, 2] t4
      val coo4Back = ST.toCoo csf4

      val t3F32 = ST.cast D.f32 csf3B
    in
      check ("rank 0 scalar",
        ST.rank s0 = 0 andalso ST.shape s0 = [] andalso ST.nnz s0 = 1
        andalso Real.== (ST.sub (s0, []), 3.5)
        andalso Real.== (T.get (ST.toTensor s0, []), 3.5)
        andalso ST.nnz s0Empty = 0 andalso Real.== (ST.sub (s0Empty, []), 0.0));
      check ("rank 1 duplicate sum & sub & canonicalize",
        ST.rank v1 = 1 andalso ST.shape v1 = [5]
        andalso ST.nnz v1 = 3
        andalso ST.nnz (ST.canonicalize v1) = 2
        andalso Real.== (ST.sub (v1, [3]), 6.0)
        andalso Real.== (ST.sub (v1, [1]), ~1.5)
        andalso Real.== (ST.sub (v1, [0]), 0.0));
      check ("rank 2 COO <-> CSF",
        ST.rank m2 = 2
        andalso tensorEqReal (ST.toTensor m2, ST.toTensor (ST.toCsf [1, 0] m2)));
      check ("rank 3 COO <-> CSF modeOrder round-trip & fromTensor",
        ST.format csf3A = ST.Csf [0, 1, 2]
        andalso ST.format csf3B = ST.Csf [2, 0, 1]
        andalso ST.format coo3Back = ST.Coo
        andalso List.length (ST.coords csf3B) = 3
        andalso RealVector.length (ST.valuesReal csf3B) = ST.nnz csf3B
        andalso tensorEqReal (d3, ST.toTensor csf3A)
        andalso tensorEqReal (d3, ST.toTensor csf3B)
        andalso tensorEqReal (d3, ST.toTensor coo3Back)
        andalso tensorEqReal (d3, ST.toTensor t3FromDense));
      check ("rank 4 COO <-> CSF [3,1,0,2]",
        ST.rank t4 = 4 andalso ST.format csf4 = ST.Csf [3, 1, 0, 2]
        andalso tensorEqReal (d4, ST.toTensor csf4)
        andalso tensorEqReal (d4, ST.toTensor coo4Back));
      check ("cast preserves CSF format and shape",
        ST.format t3F32 = ST.Csf [2, 0, 1]
        andalso ST.shape t3F32 = [3, 4, 2]
        andalso D.id (ST.dtype t3F32) = D.F32)
    end

  fun testExplicitZerosAndErrorGuards () =
    let
      val tZero = ST.fromEntries D.f64 {
        shape = [2, 2, 2],
        entries = [([0, 0, 0], 0.0), ([0, 1, 1], 1.0e~6), ([1, 1, 0], 2.5), ([1, 0, 1], ~0.0)]
      }
      val csfZero = ST.toCsf [2, 0, 1] tZero
      val elimCoo = ST.eliminateZeros tZero
      val elimCsf = ST.eliminateZeros csfZero
      val prunedCoo = ST.prune {tol = 1.0e~5} tZero
      val prunedCsf = ST.prune {tol = 1.0e~5} csfZero

      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
      val dNan = T.fromList D.f64 ([2, 2, 1], [1.0, nan, 2.0, 3.0])
      val dInf = T.fromList D.f64 ([2, 2], [1.0, posInf, 2.0, 3.0])

      (* Gate 2 regression: normFro NonFiniteInput (incl. +Inf + -Inf duplicate cancellation)
         and prune {tol=0.0} preserving NaN across Coo and Csf *)
      val stNanCoo = ST.fromEntries D.f64 {
        shape = [2, 2, 2],
        entries = [([0, 0, 0], nan), ([0, 1, 0], 0.0), ([1, 1, 1], 3.0)]
      }
      val stNanCsf = ST.toCsf [2, 0, 1] stNanCoo
      val pNanCoo = ST.prune {tol = 0.0} stNanCoo
      val pNanCsf = ST.prune {tol = 0.0} stNanCsf
      val stInfDup = ST.fromCoords D.f64 {
        shape = [2, 2],
        coords = [Vector.fromList [0, 0], Vector.fromList [1, 1]],
        values = Vector.fromList [posInf, negInf]
      }
      val stInfSingle = ST.fromEntries D.f64 {shape = [2, 2], entries = [([0, 0], negInf)]}

      val boxedReal : real D.dtype = D.ring ("BoxedRealST", {
        zero = 0.0, one = 1.0,
        add = op +, sub = op -, mul = op *, neg = ~,
        eq = Real.==, toString = Real.toString
      })
      val stBoxed = ST.fromEntries boxedReal {shape = [2, 2], entries = [([0, 0], 1.0)]}

      val tightLim : SL.t = {
        maxDim = 4,
        maxNnz = 2,
        maxFactorNnz = 2,
        maxDenseBytes = IntInf.fromInt 24,
        maxFormatBytes = IntInf.fromInt 64,
        maxTensorRank = 3,
        maxBlockSize = 2
      }
    in
      check ("explicit structural zeros preserved in COO & CSF",
        ST.nnz tZero = 4 andalso ST.nnz csfZero = 4);
      check ("eliminateZeros removes exact zeros while preserving format",
        ST.nnz elimCoo = 2 andalso ST.format elimCoo = ST.Coo
        andalso ST.nnz elimCsf = 2 andalso ST.format elimCsf = ST.Csf [2, 0, 1]);
      check ("prune {tol=1e-5} removes |v| <= tol while preserving format",
        ST.nnz prunedCoo = 1 andalso ST.format prunedCoo = ST.Coo
        andalso Real.== (ST.sub (prunedCoo, [1, 1, 0]), 2.5)
        andalso ST.nnz prunedCsf = 1 andalso ST.format prunedCsf = ST.Csf [2, 0, 1]);
      check ("prune {tol=0.0} preserves NaN across Coo and Csf while stripping 0.0",
        ST.nnz pNanCoo = 2 andalso Real.isNan (ST.sub (pNanCoo, [0, 0, 0]))
        andalso ST.nnz pNanCsf = 2 andalso Real.isNan (ST.sub (pNanCsf, [0, 0, 0]))
        andalso ST.format pNanCsf = ST.Csf [2, 0, 1]);
      expectSparseErr ("normFro rejects NaN", E.NonFiniteInput,
        fn () => ST.normFro stNanCoo);
      expectSparseErr ("normFro rejects -Inf", E.NonFiniteInput,
        fn () => ST.normFro stInfSingle);
      expectSparseErr ("normFro rejects (+Inf)+(-Inf) duplicate cancellation", E.NonFiniteInput,
        fn () => ST.normFro stInfDup);
      expectSparseErr ("fromTensor rejects NaN", E.NonFiniteInput,
        fn () => ST.fromTensor {tol = 0.0} dNan);
      expectSparseErr ("fromTensor rejects +Inf", E.NonFiniteInput,
        fn () => ST.fromTensor {tol = 0.0} dInf);
      expectSparseErr ("fromTensor rejects negative tol", E.InvalidOption,
        fn () => ST.fromTensor {tol = ~0.1} (T.ones D.f64 [2, 2]));
      expectSparseErr ("prune rejects NaN tol", E.InvalidOption,
        fn () => ST.prune {tol = nan} tZero);
      expectSparseErr ("toCsf rejects invalid modeOrder", E.InvalidOption,
        fn () => ST.toCsf [0, 0, 1] tZero);
      expectSparseErr ("valuesReal rejects boxed real dtype", E.InvalidDtype,
        fn () => ST.valuesReal stBoxed);
      expectSparseErr ("fromEntriesWithLimits maxNnz", E.LimitExceeded,
        fn () => ST.fromEntriesWithLimits tightLim D.f64 {
          shape = [3, 3], entries = [([0, 0], 1.0), ([1, 1], 2.0), ([2, 2], 3.0)]
        });
      expectSparseErr ("fromCoordsWithLimits maxTensorRank", E.LimitExceeded,
        fn () => ST.fromCoordsWithLimits tightLim D.f64 {
          shape = [2, 2, 2, 2],
          coords = [Vector.fromList [0], Vector.fromList [0], Vector.fromList [0], Vector.fromList [0]],
          values = Vector.fromList [1.0]
        });
      expectSparseErr ("toTensorWithLimits maxDenseBytes", E.LimitExceeded,
        fn () => ST.toTensorWithLimits tightLim (ST.fromEntries D.f64 {shape = [3, 3], entries = []}))
    end

  fun testSlicePermuteUnfoldFold () =
    let
      val t = ST.fromEntries D.f64 {
        shape = [3, 4, 5],
        entries = [
          ([0, 1, 2], 1.5), ([0, 3, 4], ~2.0),
          ([1, 0, 1], 3.0), ([1, 2, 3], 4.5),
          ([2, 1, 0], ~1.0), ([2, 3, 2], 6.0)
        ]
      }
      val csf = ST.toCsf [1, 2, 0] t
      val d = ST.toTensor t

      val sl1 = ST.slice (csf, [T.Idx 1, T.All, T.Range {start = SOME 1, stop = SOME 5, step = SOME 2}])
      val refSl1 = T.slice (d, [T.Idx 1, T.All, T.Range {start = SOME 1, stop = SOME 5, step = SOME 2}])

      val sl2 = ST.slice (t, [T.NewAxis, T.Ellipsis, T.Idx ~1])
      val refSl2 = T.slice (d, [T.NewAxis, T.Ellipsis, T.Idx ~1])

      val perm = ST.permute (csf, [2, 0, 1])
      val refPerm = T.permute (d, [2, 0, 1])

      fun checkUnfoldFold mode =
        let
          val mat = ST.unfold mode csf
          val folded = ST.fold {mode = mode, shape = ST.shape csf} mat
        in
          check ("unfold/fold mode " ^ Int.toString mode,
            tensorEqReal (d, ST.toTensor folded))
        end
    in
      check ("slice Idx/All/Range vs Tensor.slice",
        tensorEqReal (ST.toTensor sl1, refSl1));
      check ("slice NewAxis/Ellipsis/negative Idx vs Tensor.slice",
        tensorEqReal (ST.toTensor sl2, refSl2));
      check ("permute [2, 0, 1] vs Tensor.permute",
        tensorEqReal (ST.toTensor perm, refPerm));
      checkUnfoldFold 0;
      checkUnfoldFold 1;
      checkUnfoldFold 2
    end

  fun testAlgebraTtvTtmMttkrpContract () =
    let
      val a = ST.fromEntries D.f64 {
        shape = [3, 4, 2],
        entries = [
          ([0, 0, 0], 1.0), ([0, 2, 1], ~2.0),
          ([1, 1, 0], 3.5), ([1, 3, 1], 4.0),
          ([2, 0, 1], ~1.5), ([2, 2, 0], 2.0)
        ]
      }
      val b = ST.fromEntries D.f64 {
        shape = [3, 4, 2],
        entries = [
          ([0, 0, 0], ~1.0), ([0, 1, 0], 5.0),
          ([1, 3, 1], 2.0), ([2, 2, 0], 3.0)
        ]
      }
      val da = ST.toTensor a
      val db = ST.toTensor b

      val v1 = T.fromList D.f64 ([4], [1.0, ~2.0, 0.5, 3.0])
      val u1 = T.fromList D.f64 ([5, 4], List.tabulate (20, fn i => Real.fromInt (i - 7) * 0.25))

      (* MTTKRP factors for rank 3, R = 3 *)
      val f0 = T.fromList D.f64 ([3, 3], [1.0, 0.5, ~1.0, 2.0, ~1.5, 0.25, 0.0, 1.0, 2.0])
      val f1 = T.fromList D.f64 ([4, 3], List.tabulate (12, fn i => Real.fromInt (i - 4) * 0.5))
      val f2 = T.fromList D.f64 ([2, 3], [1.0, ~2.0, 0.5, 3.0, 1.0, ~1.5])
      val factors = [f0, f1, f2]

      val aCsf012 = ST.toCsf [0, 1, 2] a
      val aCsf201 = ST.toCsf [2, 0, 1] a

      val refTtv1 = EN.einsum ("ijk,j->ik", [da, v1])
      val refTtm1 = EN.einsum ("ijk,mj->imk", [da, u1])
      val refMtt0 = EN.einsum ("ijk,jr,kr->ir", [da, f1, f2])
      val refMtt1 = EN.einsum ("ijk,ir,kr->jr", [da, f0, f2])
      val refMtt2 = EN.einsum ("ijk,ir,jr->kr", [da, f0, f1])

      (* Sparse-sparse and sparse-dense contractions *)
      val cSparse = ST.contract {axesA = [1, 2], axesB = [1, 2]} (aCsf201, b)
      val refCSparse = EN.tensordot {axesA = [1, 2], axesB = [1, 2]} (da, db)
      val cDense = ST.contractDense {axesA = [1], axesB = [1]} (aCsf012, u1)
      val refCDense = EN.tensordot {axesA = [1], axesB = [1]} (da, u1)

      (* C128 MTTKRP *)
      val ca = ST.fromEntries D.c128 {
        shape = [2, 3, 2],
        entries = [
          ([0, 1, 0], {re = 1.0, im = 2.0}),
          ([1, 2, 1], {re = ~1.5, im = 0.5})
        ]
      }
      val cf0 = T.fromList D.c128 ([2, 2], [
        {re = 1.0, im = 0.0}, {re = 0.0, im = 1.0},
        {re = 2.0, im = ~1.0}, {re = 1.5, im = 0.5}
      ])
      val cf1 = T.fromList D.c128 ([3, 2], List.tabulate (6, fn i => {re = Real.fromInt i, im = ~0.5}))
      val cf2 = T.fromList D.c128 ([2, 2], [
        {re = 1.0, im = ~1.0}, {re = 2.0, im = 0.0},
        {re = 0.0, im = 1.0}, {re = ~1.0, im = 2.0}
      ])
      val caMtt0 = ST.mttkrp {mode = 0} (ST.toCsf [2, 1, 0] ca, [cf0, cf1, cf2])
      val refCaMtt0 = EN.einsum ("ijk,jr,kr->ir", [ST.toTensor ca, cf1, cf2])

      (* Overflow-safe normFro *)
      val huge = ST.fromEntries D.f64 {shape = [2, 2, 2], entries = [([0, 0, 0], 3.0e200), ([1, 1, 1], 4.0e200)]}
    in
      check ("add preserves explicit zero at [0,0,0] & matches dense",
        ST.nnz (ST.add (a, b)) = 7
        andalso Real.== (ST.sub (ST.add (a, b), [0, 0, 0]), 0.0)
        andalso tensorCloseF64 1.0e~12 (ST.toTensor (ST.add (a, b)), T.map2 D.f64 op + (da, db)));
      check ("scale & hadamard",
        tensorCloseF64 1.0e~12 (ST.toTensor (ST.scale (2.5, a)), T.map D.f64 (fn x => 2.5 * x) da)
        andalso tensorCloseF64 1.0e~12 (ST.toTensor (ST.hadamard (a, b)), T.map2 D.f64 op * (da, db)));
      check ("ttv mode 1 COO & CSF vs Einsum",
        tensorCloseF64 1.0e~12 (ST.toTensor (ST.ttv {mode = 1} (a, v1)), refTtv1)
        andalso tensorCloseF64 1.0e~12 (ST.toTensor (ST.ttv {mode = 1} (aCsf201, v1)), refTtv1));
      check ("ttm mode 1 COO & CSF vs Einsum",
        tensorCloseF64 1.0e~12 (ST.toTensor (ST.ttm {mode = 1} (a, u1)), refTtm1)
        andalso tensorCloseF64 1.0e~12 (ST.toTensor (ST.ttm {mode = 1} (aCsf201, u1)), refTtm1));
      check ("mttkrp mode 0/1/2 COO & CSF fiber-caching vs Einsum",
        tensorCloseF64 1.0e~12 (ST.mttkrp {mode = 0} (a, factors), refMtt0)
        andalso tensorCloseF64 1.0e~12 (ST.mttkrp {mode = 0} (aCsf012, factors), refMtt0)
        andalso tensorCloseF64 1.0e~12 (ST.mttkrp {mode = 0} (aCsf201, factors), refMtt0)
        andalso tensorCloseF64 1.0e~12 (ST.mttkrp {mode = 1} (aCsf012, factors), refMtt1)
        andalso tensorCloseF64 1.0e~12 (ST.mttkrp {mode = 1} (aCsf201, factors), refMtt1)
        andalso tensorCloseF64 1.0e~12 (ST.mttkrp {mode = 2} (aCsf012, factors), refMtt2)
        andalso tensorCloseF64 1.0e~12 (ST.mttkrp {mode = 2} (aCsf201, factors), refMtt2));
      check ("C128 CSF mttkrp vs Einsum",
        tensorCloseC128 1.0e~12 (caMtt0, refCaMtt0));
      check ("contract (sparse-sparse) vs Einsum.tensordot",
        tensorCloseF64 1.0e~12 (ST.toTensor cSparse, refCSparse));
      check ("contractDense (sparse-dense) vs Einsum.tensordot",
        tensorCloseF64 1.0e~12 (cDense, refCDense));
      check ("overflow-safe normFro",
        approx (1.0e186, ST.normFro huge, 5.0e200)
        andalso approx (1.0e~12, ST.normFro a, Math.sqrt (1.0 + 4.0 + 12.25 + 16.0 + 2.25 + 4.0)))
    end

  fun testSparseTnsStreaming () =
    let
      val orig = ST.fromEntries D.f64 {
        shape = [3, 4, 2],
        entries = [
          ([0, 0, 0], 1.5),
          ([0, 2, 1], 0.0),  (* explicit zero preserved *)
          ([2, 3, 1], ~4.25)
        ]
      }
      val (sink, getBytes) = ByteSink.toBytes ()
      val () = STNS.writeSink (sink, orig)
      val bytes = getBytes ()
      val hdr = STNS.inspectSource SL.default (ByteSource.fromBytes bytes)
      val rt = STNS.readSource SL.default D.f64 {shape = SOME [3, 4, 2]} (ByteSource.fromBytes bytes)
      val rtInferred = STNS.readSource SL.default D.f64 {shape = NONE} (ByteSource.fromBytes bytes)

      (* Comments, blank lines, and FROSTT 1-based text *)
      val tnsText = String.concat [
        "# FROSTT sample\n",
        "\n",
        "1 2 1 2.5\n",
        "3 1 2 -1.25\n"
      ]
      val tnsBytes = Byte.stringToBytes tnsText
      val parsed = STNS.readSource SL.default D.f64 {shape = NONE} (ByteSource.fromBytes tnsBytes)

      (* Bomb / error inputs *)
      val zeroBasedBytes = Byte.stringToBytes "0 1 1 1.0\n"
      val nanBytes = Byte.stringToBytes "1 1 1 NaN\n"
      val rank4Bytes = Byte.stringToBytes "1 1 1 1 2.0\n"
      val bigDimBytes = Byte.stringToBytes "1 99 1 2.0\n"
      val tightLim : SL.t = {
        maxDim = 10,
        maxNnz = 2,
        maxFactorNnz = 2,
        maxDenseBytes = IntInf.fromInt 10000,
        maxFormatBytes = IntInf.fromInt 32,
        maxTensorRank = 3,
        maxBlockSize = 4
      }
    in
      check ("SparseTns inspectSource header",
        #rank hdr = 3 andalso #shape hdr = [3, 4, 2] andalso #nnz hdr = 3);
      check ("SparseTns writeSink/readSource round-trip preserves explicit zero",
        ST.nnz rt = 3
        andalso Real.== (ST.sub (rt, [0, 2, 1]), 0.0)
        andalso tensorEqReal (ST.toTensor orig, ST.toTensor rt)
        andalso ST.shape rtInferred = [3, 4, 2]);
      check ("SparseTns comments and 1-based indexing",
        ST.shape parsed = [3, 2, 2]
        andalso Real.== (ST.sub (parsed, [0, 1, 0]), 2.5)
        andalso Real.== (ST.sub (parsed, [2, 0, 1]), ~1.25));
      expectSparseErr ("SparseTns rejects 0-based coordinate", E.IndexOutOfBounds,
        fn () => STNS.readSource SL.default D.f64 {shape = NONE} (ByteSource.fromBytes zeroBasedBytes));
      expectSparseErr ("SparseTns rejects NaN value", E.NonFiniteInput,
        fn () => STNS.readSource SL.default D.f64 {shape = NONE} (ByteSource.fromBytes nanBytes));
      expectSparseErr ("SparseTns inspectSource rejects maxTensorRank", E.LimitExceeded,
        fn () => STNS.inspectSource tightLim (ByteSource.fromBytes rank4Bytes));
      expectSparseErr ("SparseTns inspectSource rejects maxDim", E.LimitExceeded,
        fn () => STNS.inspectSource tightLim (ByteSource.fromBytes bigDimBytes));
      expectSparseErr ("SparseTns inspectSource rejects maxNnz", E.LimitExceeded,
        fn () => STNS.inspectSource tightLim (ByteSource.fromBytes bytes));
      expectSparseErr ("SparseTns inspectSource rejects maxFormatBytes", E.LimitExceeded,
        fn () => STNS.inspectSource tightLim (ByteSource.fromBytes (Byte.stringToBytes (tnsText ^ tnsText))))
    end

  fun testCsfAndMttkrpProperty () =
    let
      val gen = Gen.intRange (1, 40000)
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = 25,
        maxSize = 50,
        maxDiscards = 100,
        maxShrinks = 100,
        exhaustiveBelow = 0,
        smallScope = 5
      }
      val perms = [
        [0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]
      ]
      val prop = Prop.forAllGen (gen, Int.toString) (fn seedInt =>
        let
          val rng = Random.fromSeed (Word64.fromInt seedInt)
          val (vals, rng2) = Tensor.randUniform {low = ~3.0, high = 3.0} [3, 4, 3] rng
          val (mask, rng3) = Tensor.randUniform {low = 0.0, high = 1.0} [3, 4, 3] rng2
          val sparseDense = T.tabulate D.f64 ([3, 4, 3], fn [i, j, k] =>
            if T.get (mask, [i, j, k]) < 0.35 then T.get (vals, [i, j, k]) else 0.0
          | _ => 0.0)
          val st = ST.fromTensor {tol = 0.0} sparseDense
          val perm = List.nth (perms, seedInt mod 6)
          val csf = ST.toCsf perm st
          val (f0, rng4) = Tensor.randUniform {low = ~1.5, high = 1.5} [3, 2] rng3
          val (f1, rng5) = Tensor.randUniform {low = ~1.5, high = 1.5} [4, 2] rng4
          val (f2, _) = Tensor.randUniform {low = ~1.5, high = 1.5} [3, 2] rng5
          val m1 = ST.mttkrp {mode = 1} (csf, [f0, f1, f2])
          val ref1 = EN.einsum ("ijk,ir,kr->jr", [sparseDense, f0, f2])
        in
          Prop.holds (
            tensorEqReal (sparseDense, ST.toTensor csf)
            andalso tensorCloseF64 1.0e~11 (m1, ref1))
        end)
      val res = Check.check cfg "sparse-tensor-csf-mttkrp" prop
    in
      check ("QuickCheck CSF round-trip and MTTKRP parity", Check.passed res)
    end

  fun testAuditTensorTnsRegressions () =
    let
      (* 1. SparseTns strict float & complex parsing (1.e5, 1., .5) and rejection of garbage *)
      val tnsFloats = Byte.stringToBytes "1 1 1.e5\n1 2 1.\n2 1 .5\n"
      val stF = STNS.readSource SL.default D.f64 {shape = NONE} (ByteSource.fromBytes tnsFloats)
      val tnsCplx = Byte.stringToBytes "1 1 1.e2+2.e1j\n1 2 (1.e5,2.)\n"
      val stC = STNS.readSource SL.default D.c128 {shape = NONE} (ByteSource.fromBytes tnsCplx)
      val badTnsReal = ["1 1 1.5abc\n", "1 1 +-1.5\n", "1 1 ~1.5\n", "1 1 .\n"]
      val badTnsCplx = ["1 1 1+2+3j\n"]

      (* 2. SparseTns fixed-width integer range validation (no silent wrapping) *)
      val tns200 = Byte.stringToBytes "1 1 200\n"
      val tnsNeg1 = Byte.stringToBytes "1 1 -1\n"
      val tns300 = Byte.stringToBytes "1 1 300\n"
      val tnsHugeI = Byte.stringToBytes "1 1 999999999999999999999\n"

      (* 3. SparseTensor.slice with extreme Int.minInt / Int.maxInt step *)
      val bigPos = case Int.maxInt of SOME m => m | NONE => 1073741823
      val bigNeg = case Int.minInt of SOME m => m | NONE => ~1073741824
      val v4 = ST.fromEntries D.f64 {shape = [4], entries = [([0], 10.0), ([3], 40.0)]}
      val slBigPos = ST.slice (v4, [T.Range {start = NONE, stop = NONE, step = SOME bigPos}])
      val slBigNeg = ST.slice (v4, [T.Range {start = NONE, stop = NONE, step = SOME bigNeg}])

      (* 4. SparseTensor.normFro on overflowing C128 returns +Inf, not NaN *)
      val stC128Big = ST.fromEntries D.c128 {
        shape = [2, 2],
        entries = [([0, 0], {re = 1.5e308, im = 1.5e308})]
      }
      val nfBig = ST.normFro stC128Big

      (* 5. SparseTensor.mttkrp dense output limit guard on empty huge-mode tensor *)
      val hugeEmpty = ST.empty D.f64 [50000000, 2]
      val fac1 = T.ones D.f64 [2, 10]
      val fac0Dummy = T.zeros D.f64 [0, 10]

      (* 6. Rank-0 CSF, rank-1 ttm, outer & inner product contractions *)
      val s0 = ST.fromEntries D.f64 {shape = [], entries = [([], 9.0)]}
      val s0Csf = ST.toCsf [] s0
      val u1 = T.fromList D.f64 ([2, 4], [1.0, 0.0, 0.0, 2.0, 0.0, 0.0, 0.0, ~1.0])
      val ttm1d = ST.ttm {mode = 0} (v4, u1)
      val outerSp = ST.contract {axesA = [], axesB = []} (v4, v4)
      val innerSp = ST.contract {axesA = [0], axesB = [0]} (v4, v4)
      val innerDen = ST.contractDense {axesA = [0], axesB = [0]} (v4, T.fromList D.f64 ([4], [2.0, 0.0, 0.0, 3.0]))
    in
      check ("SparseTns parses 1.e5, 1., .5 and complex 1.e2+2.e1j / (1.e5,2.)",
        approx (1.0e~9, ST.sub (stF, [0, 0]), 100000.0)
        andalso approx (1.0e~12, ST.sub (stF, [0, 1]), 1.0)
        andalso approx (1.0e~12, ST.sub (stF, [1, 0]), 0.5)
        andalso c128Approx (1.0e~9, ST.sub (stC, [0, 0]), {re = 100.0, im = 20.0})
        andalso c128Approx (1.0e~9, ST.sub (stC, [0, 1]), {re = 100000.0, im = 2.0}));
      List.app (fn txt =>
        expectSparseErr ("SparseTns rejects malformed real token", E.InvalidFormat,
          fn () => STNS.readSource SL.default D.f64 {shape = NONE}
            (ByteSource.fromBytes (Byte.stringToBytes txt)))) badTnsReal;
      List.app (fn txt =>
        expectSparseErr ("SparseTns rejects malformed complex token", E.InvalidFormat,
          fn () => STNS.readSource SL.default D.c128 {shape = NONE}
            (ByteSource.fromBytes (Byte.stringToBytes txt)))) badTnsCplx;
      expectSparseErr ("SparseTns I8 rejects 200", E.InvalidFormat,
        fn () => STNS.readSource SL.default D.i8 {shape = NONE} (ByteSource.fromBytes tns200));
      expectSparseErr ("SparseTns U8 rejects -1", E.InvalidFormat,
        fn () => STNS.readSource SL.default D.u8 {shape = NONE} (ByteSource.fromBytes tnsNeg1));
      expectSparseErr ("SparseTns U8 rejects 300", E.InvalidFormat,
        fn () => STNS.readSource SL.default D.u8 {shape = NONE} (ByteSource.fromBytes tns300));
      expectSparseErr ("SparseTns I64 rejects >2^63", E.InvalidFormat,
        fn () => STNS.readSource SL.default D.i64 {shape = NONE} (ByteSource.fromBytes tnsHugeI));
      check ("SparseTensor.slice with extreme Int.maxInt/Int.minInt step",
        ST.shape slBigPos = [1] andalso Real.== (ST.sub (slBigPos, [0]), 10.0)
        andalso ST.shape slBigNeg = [1] andalso Real.== (ST.sub (slBigNeg, [0]), 40.0));
      check ("SparseTensor.normFro overflowing C128 returns +Inf not NaN",
        not (Real.isNan nfBig) andalso Real.== (nfBig, Real.posInf));
      expectSparseErr ("SparseTensor.mttkrp rejects huge dense output pre-allocation", E.LimitExceeded,
        fn () => ST.mttkrp {mode = 0} (hugeEmpty, [fac0Dummy, fac1]));
      check ("Rank-0 CSF, rank-1 ttm, outer/inner contractions",
        ST.format s0Csf = ST.Csf [] andalso Real.== (ST.sub (s0Csf, []), 9.0)
        andalso ST.shape ttm1d = [2]
        andalso approx (1.0e~12, ST.sub (ttm1d, [0]), 90.0)
        andalso approx (1.0e~12, ST.sub (ttm1d, [1]), ~40.0)
        andalso ST.shape outerSp = [4, 4]
        andalso approx (1.0e~12, ST.sub (outerSp, [0, 3]), 400.0)
        andalso ST.shape innerSp = []
        andalso approx (1.0e~12, ST.sub (innerSp, []), 1700.0)
        andalso T.shape innerDen = []
        andalso approx (1.0e~12, T.get (innerDen, []), 140.0))
    end

  val tests =
    Test.describe "sparse/tensor_csf"
      [Test.it "ranks-and-formats-round-trip" testRanksAndFormatsRoundTrip,
       Test.it "explicit-zeros-and-error-guards" testExplicitZerosAndErrorGuards,
       Test.it "slice-permute-unfold-fold" testSlicePermuteUnfoldFold,
       Test.it "algebra-ttv-ttm-mttkrp-contract" testAlgebraTtvTtmMttkrpContract,
       Test.it "sparse-tns-streaming" testSparseTnsStreaming,
       Test.it "audit-tensor-tns-regressions" testAuditTensorTnsRegressions,
       Test.it "csf-and-mttkrp-property" testCsfAndMttkrpProperty]
end

structure SparseTensorCsfTestsMain =
  Main (struct val name = "sparse/tensor_csf" val tests = SparseTensorCsfTests.tests end)
val () = SparseTensorCsfTestsMain.main ()
