(* libraries: test/unit collections io pretty rational tensor sparse *)
(* Black-box acceptance tests for SparseMtx (Coordinate/Array, all field &
   symmetry qualifiers, explicit zeros, expandSymmetry, error guards), SparseHb
   (4-line/5-line headers, Fortran I/E/D/F formats, R/C/I/P, U/S/H/Z/R, RHS,
   error guards), SparsePretty, and SparseRepl. *)
structure SparseIoPrettyTests =
struct
  structure E = SparseError
  structure SL = SparseLimits
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure SM = SparseMat
  structure ST = SparseTensor
  structure DS = DynSparse
  structure MTX = SparseMtx
  structure HB = SparseHb
  structure SP = SparsePretty
  structure SR = SparseRepl

  val check = Expect.that

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.Error {code, ...} => code = expected | _ => false,
      f)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun tensorCloseF64 (eps : real) (a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b
    andalso T.allClose {rtol = eps, atol = eps, equalNan = false} (a, b)

  fun testSparseMtx () =
    let
      (* 1. General Coordinate Real with explicit zero preserved *)
      val mGen = SM.fromTriplets D.f64 {
        rows = 3, cols = 4,
        entries = [(0, 0, 1.5), (0, 2, 0.0), (2, 3, ~4.25)]
      }
      val (sink1, get1) = ByteSink.toBytes ()
      val () = MTX.writeSink {symmetry = MTX.General, comments = ["test comment"]} (sink1, DS.pack mGen)
      val b1 = get1 ()
      val h1 = MTX.inspectSource SL.default (ByteSource.fromBytes b1)
      val (h1b, d1) = MTX.readSource SL.default {expandSymmetry = true} (ByteSource.fromBytes b1)
      val m1 = DS.unpackExn D.f64 d1

      (* 2. Symmetric Coordinate Real: expandSymmetry true vs false *)
      val mSym = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 2.0), (1, 0, ~1.0), (0, 1, ~1.0), (2, 0, 3.5), (0, 2, 3.5), (2, 2, 4.0)]
      }
      val (sinkSym, getSym) = ByteSink.toBytes ()
      val () = MTX.writeSink {symmetry = MTX.Symmetric, comments = []} (sinkSym, DS.pack mSym)
      val bSym = getSym ()
      val (_, dSymExp) = MTX.readSource SL.default {expandSymmetry = true} (ByteSource.fromBytes bSym)
      val (_, dSymRaw) = MTX.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes bSym)

      (* 3. Skew-Symmetric Coordinate Real *)
      val mSkew = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(1, 0, 2.0), (0, 1, ~2.0), (2, 1, ~3.0), (1, 2, 3.0)]
      }
      val (sinkSkew, getSkew) = ByteSink.toBytes ()
      val () = MTX.writeSink {symmetry = MTX.SkewSymmetric, comments = []} (sinkSkew, DS.pack mSkew)
      val (_, dSkew) = MTX.readSource SL.default {expandSymmetry = true} (ByteSource.fromBytes (getSkew ()))

      (* 4. Hermitian Coordinate Complex *)
      val mHerm = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [
          (0, 0, {re = 5.0, im = 0.0}),
          (1, 0, {re = 1.0, im = 2.0}),
          (0, 1, {re = 1.0, im = ~2.0}),
          (1, 1, {re = 3.0, im = 0.0})
        ]
      }
      val (sinkH, getH) = ByteSink.toBytes ()
      val () = MTX.writeSink {symmetry = MTX.Hermitian, comments = []} (sinkH, DS.pack mHerm)
      val (_, dHerm) = MTX.readSource SL.default {expandSymmetry = true} (ByteSource.fromBytes (getH ()))

      (* 5. Integer & Pattern coordinate *)
      val mInt = SM.fromTriplets D.i64 {rows = 2, cols = 2, entries = [(0, 1, Int64.fromInt ~7), (1, 0, Int64.fromInt 42)]}
      val (sinkI, getI) = ByteSink.toBytes ()
      val () = MTX.writeSink {symmetry = MTX.General, comments = []} (sinkI, DS.pack mInt)
      val (hI, dI) = MTX.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (getI ()))

      val patText = "%%MatrixMarket matrix coordinate pattern general\n2 3 2\n1 2\n2 3\n"
      val (hPat, dPat) = MTX.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes patText))

      (* 6. Array Real (column-major dense) *)
      val arrText = "%%MatrixMarket matrix array real general\n2 3\n1.0\n2.0\n3.0\n4.0\n5.0\n6.0\n"
      val (hArr, dArr) = MTX.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes arrText))
      val mArr = DS.unpackExn D.f64 dArr

      (* Error texts *)
      val nanMtx = "%%MatrixMarket matrix coordinate real general\n2 2 1\n1 1 NaN\n"
      val infMtx = "%%MatrixMarket matrix coordinate real general\n2 2 1\n1 1 Inf\n"
      val upperSym = "%%MatrixMarket matrix coordinate real symmetric\n2 2 1\n1 2 3.0\n"
      val skewDiag = "%%MatrixMarket matrix coordinate real skew-symmetric\n2 2 1\n1 1 1.0\n"
      val hermImagDiag = "%%MatrixMarket matrix coordinate complex hermitian\n2 2 1\n1 1 1.0 0.5\n"
      val nonSqSym = "%%MatrixMarket matrix coordinate real symmetric\n2 3 1\n1 1 1.0\n"
      val hugeArr = "%%MatrixMarket matrix array real general\n1000 1000\n"
      val tightLim : SL.t = {
        maxDim = 10000, maxNnz = 5, maxFactorNnz = 5,
        maxDenseBytes = IntInf.fromInt 128, maxFormatBytes = IntInf.fromInt 256,
        maxTensorRank = 4, maxBlockSize = 16
      }
      val oobIntInfM = SM.fromTriplets D.intInf {
        rows = 2, cols = 2,
        entries = [(0, 0, IntInf.<< (IntInf.fromInt 1, 0w70))]
      }
      val oobU64M = SM.fromTriplets D.u64 {
        rows = 2, cols = 2,
        entries = [(0, 0, Word64.fromLargeInt (IntInf.<< (IntInf.fromInt 1, 0w63)))]
      }
    in
      check ("MTX general real round-trip preserves explicit zero & comments",
        #format h1 = MTX.Coordinate andalso #field h1 = MTX.RealField andalso #symmetry h1 = MTX.General
        andalso #rows h1 = 3 andalso #cols h1 = 4 andalso #nnz h1 = 3
        andalso #comments h1b = ["test comment"]
        andalso SM.nnz m1 = 3
        andalso Real.== (SM.sub (m1, 0, 2), 0.0)
        andalso tensorCloseF64 1.0e~12 (SM.toTensor mGen, SM.toTensor m1));
      check ("MTX symmetric expandSymmetry true vs false",
        tensorCloseF64 1.0e~12 (SM.toTensor mSym, SM.toTensor (DS.unpackExn D.f64 dSymExp))
        andalso SM.nnz (DS.unpackExn D.f64 dSymRaw) = 4);
      check ("MTX skew-symmetric round-trip",
        tensorCloseF64 1.0e~12 (SM.toTensor mSkew, SM.toTensor (DS.unpackExn D.f64 dSkew)));
      check ("MTX Hermitian round-trip",
        DS.dtypeId dHerm = D.C128
        andalso SM.isHermitian {tol = 1.0e~12} (DS.unpackExn D.c128 dHerm)
        andalso SM.nnz (DS.unpackExn D.c128 dHerm) = 4);
      check ("MTX integer & pattern",
        #field hI = MTX.IntegerField andalso DS.dtypeId dI = D.I64
        andalso Int64.toInt (SM.sub (DS.unpackExn D.i64 dI, 0, 1)) = ~7
        andalso #field hPat = MTX.PatternField andalso DS.dtypeId dPat = D.Bool
        andalso SM.sub (DS.unpackExn D.bool dPat, 1, 2));
      check ("MTX array column-major layout",
        #format hArr = MTX.Array
        andalso Real.== (SM.sub (mArr, 1, 0), 2.0)
        andalso Real.== (SM.sub (mArr, 0, 1), 3.0)
        andalso Real.== (SM.sub (mArr, 1, 2), 6.0));
      expectSparseErr ("MTX rejects NaN", E.NonFiniteInput,
        fn () => MTX.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes nanMtx)));
      expectSparseErr ("MTX rejects Inf", E.NonFiniteInput,
        fn () => MTX.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes infMtx)));
      expectSparseErr ("MTX symmetric rejects upper triangle", E.InvalidFormat,
        fn () => MTX.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes upperSym)));
      expectSparseErr ("MTX skew-symmetric rejects nonzero diagonal", E.InvalidFormat,
        fn () => MTX.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes skewDiag)));
      expectSparseErr ("MTX hermitian rejects imaginary diagonal", E.InvalidFormat,
        fn () => MTX.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes hermImagDiag)));
      expectSparseErr ("MTX symmetric rejects non-square", E.NotSquare,
        fn () => MTX.inspectSource SL.default (ByteSource.fromBytes (Byte.stringToBytes nonSqSym)));
      expectSparseErr ("MTX array bomb rejected pre-allocation", E.LimitExceeded,
        fn () => MTX.inspectSource tightLim (ByteSource.fromBytes (Byte.stringToBytes hugeArr)));
      expectSparseErr ("MTX writeSink rejects out-of-range IntInf", E.LimitExceeded,
        fn () =>
          let val (sk, _) = ByteSink.toBytes ()
          in MTX.writeSink {symmetry = MTX.General, comments = []} (sk, DS.pack oobIntInfM) end);
      expectSparseErr ("MTX writeSink rejects out-of-range U64", E.LimitExceeded,
        fn () =>
          let val (sk, _) = ByteSink.toBytes ()
          in MTX.writeSink {symmetry = MTX.General, comments = []} (sk, DS.pack oobU64M) end)
    end

  fun testSparseHb () =
    let
      (* 1. Real rectangular with optional dense RHS *)
      val mRect = SM.fromTriplets D.f64 {
        rows = 3, cols = 4,
        entries = [(0, 0, 1.5), (2, 0, ~2.0), (1, 2, 3.25), (0, 3, 4.0)]
      }
      val rhs = T.fromList D.f64 ([3, 2], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val (sink1, get1) = ByteSink.toBytes ()
      val () = HB.writeSink {title = "RectTest", key = "RECT01", symmetry = HB.HbRectangular}
        (sink1, DS.pack mRect, SOME (DT.pack rhs))
      val b1 = get1 ()
      val hdr1 = HB.inspectSource SL.default (ByteSource.fromBytes b1)
      val {header = hdr1b, mat = d1, rhs = rhsOpt1} =
        HB.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes b1)

      (* 2. Symmetric real (RSA) & Hermitian complex (CHA) *)
      val mSym = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 4.0), (1, 0, ~1.0), (0, 1, ~1.0), (2, 1, 2.0), (1, 2, 2.0), (2, 2, 5.0)]
      }
      val (sinkS, getS) = ByteSink.toBytes ()
      val () = HB.writeSink {title = "SymTest", key = "SYM01", symmetry = HB.HbSymmetric}
        (sinkS, DS.pack mSym, NONE)
      val {mat = dSym, ...} = HB.readSource SL.default {expandSymmetry = true} (ByteSource.fromBytes (getS ()))

      val mHerm = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [
          (0, 0, {re = 5.0, im = 0.0}),
          (1, 0, {re = 1.0, im = 2.0}),
          (0, 1, {re = 1.0, im = ~2.0}),
          (1, 1, {re = 3.0, im = 0.0})
        ]
      }
      val (sinkH, getH) = ByteSink.toBytes ()
      val () = HB.writeSink {title = "HermTest", key = "HERM01", symmetry = HB.HbHermitian}
        (sinkH, DS.pack mHerm, NONE)
      val {mat = dHerm, ...} = HB.readSource SL.default {expandSymmetry = true} (ByteSource.fromBytes (getH ()))

      (* 3. Hand-crafted 4-line HB with Fortran D format & Pattern (PSA) *)
      val hb4LineD = String.concat [
        "Title 4-line D-fmt                                                      KEY4D   \n",
        "             4             1             1             2             0\n",
        "RUA                        2             2             2             0\n",
        "(3I2)           (3I2)           (2D10.2)\n",
        " 1 2 3\n",
        " 1 2\n",
        "  1.50D+01 -2.50D+00\n"
      ]
      val {header = hD, mat = dD, rhs = rhsD} =
        HB.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes hb4LineD))
      val mD = DS.unpackExn D.f64 dD

      val hbPattern = String.concat [
        "Pattern matrix                                                          PAT1    \n",
        "             3             1             1             1             0\n",
        "PSA                        2             2             2             0\n",
        "(3I2)           (3I2)           (1F1.0)\n",
        " 1 2 3\n",
        " 1 2\n"
      ]
      val {header = hP, mat = dP, ...} =
        HB.readSource SL.default {expandSymmetry = true} (ByteSource.fromBytes (Byte.stringToBytes hbPattern))

      (* Error cases: non-monotonic pointer, OOB row, Fortran width bomb, NaN *)
      val badPtrHb = String.concat [
        "BadPtr                                                                  BAD1    \n",
        "             4             1             1             1             0\n",
        "RUA                        2             2             2             0\n",
        "(3I2)           (3I2)           (2E10.2)\n",
        " 1 3 2\n",
        " 1 2\n",
        "   1.0e+00   2.0e+00\n"
      ]
      val oobRowHb = String.concat [
        "OobRow                                                                  BAD2    \n",
        "             4             1             1             1             0\n",
        "RUA                        2             2             2             0\n",
        "(3I2)           (3I2)           (2E10.2)\n",
        " 1 2 3\n",
        " 1 9\n",
        "   1.0e+00   2.0e+00\n"
      ]
      val widthBombHb = String.concat [
        "WidthBomb                                                               BAD3    \n",
        "             4             1             1             1             0\n",
        "RUA                        2             2             2             0\n",
        "(3I9999)        (3I2)           (2E10.2)\n"
      ]
      val nanHb = String.concat [
        "NanVal                                                                  BAD4    \n",
        "             4             1             1             1             0\n",
        "RUA                        2             2             2             0\n",
        "(3I2)           (3I2)           (2E10.2)\n",
        " 1 2 3\n",
        " 1 2\n",
        "       NaN   2.0e+00\n"
      ]
      val nrhsHugeHb1 = String.concat [
        "NrhsBomb1                                                               B5      \n",
        "             5             1             1             1             1\n",
        "RUA                        0             0             0             0\n",
        "(3I2)           (3I2)           (2E10.2)        (2E10.2)\n",
        "F              999999999999999999999             0\n"
      ]
      val nrhsHugeHb2 = String.concat [
        "NrhsBomb2                                                               B6      \n",
        "             5             1             1             1             1\n",
        "RUA                        0             0             0             0\n",
        "(3I2)           (3I2)           (2E10.2)        (2E10.2)\n",
        "F                  200000000             0\n"
      ]
      val oobIntInfHb = SM.fromTriplets D.intInf {
        rows = 2, cols = 2,
        entries = [(0, 0, IntInf.<< (IntInf.fromInt 1, 0w70))]
      }
      val oobU64Hb = SM.fromTriplets D.u64 {
        rows = 2, cols = 2,
        entries = [(0, 0, Word64.fromLargeInt (IntInf.<< (IntInf.fromInt 1, 0w63)))]
      }
    in
      check ("HB rectangular + RHS round-trip",
        #valueType hdr1 = HB.HbReal andalso #symmetry hdr1 = HB.HbRectangular
        andalso #rows hdr1 = 3 andalso #cols hdr1 = 4 andalso #nnz hdr1 = 4 andalso #nrhs hdr1 = 2
        andalso #title hdr1b = "RectTest" andalso #key hdr1b = "RECT01"
        andalso tensorCloseF64 1.0e~12 (SM.toTensor mRect, SM.toTensor (DS.unpackExn D.f64 d1))
        andalso (case rhsOpt1 of
                   SOME r => tensorCloseF64 1.0e~12 (rhs, DT.unpackExn D.f64 r)
                 | NONE => false));
      check ("HB symmetric & Hermitian expansion",
        tensorCloseF64 1.0e~12 (SM.toTensor mSym, SM.toTensor (DS.unpackExn D.f64 dSym))
        andalso SM.isHermitian {tol = 1.0e~12} (DS.unpackExn D.c128 dHerm));
      check ("HB 4-line Fortran D format & Pattern",
        #nrhs hD = 0 andalso not (Option.isSome rhsD)
        andalso approx (1.0e~12, SM.sub (mD, 0, 0), 15.0)
        andalso approx (1.0e~12, SM.sub (mD, 1, 1), ~2.5)
        andalso #valueType hP = HB.HbPattern andalso DS.dtypeId dP = D.Bool);
      expectSparseErr ("HB rejects non-monotonic colPtr", E.InvalidFormat,
        fn () => HB.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes badPtrHb)));
      expectSparseErr ("HB rejects OOB rowIdx", E.IndexOutOfBounds,
        fn () => HB.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes oobRowHb)));
      expectSparseErr ("HB rejects Fortran width bomb", E.LimitExceeded,
        fn () => HB.inspectSource SL.default (ByteSource.fromBytes (Byte.stringToBytes widthBombHb)));
      expectSparseErr ("HB rejects NaN", E.NonFiniteInput,
        fn () => HB.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (Byte.stringToBytes nanHb)));
      expectSparseErr ("HB inspectSource NROW=0 NRHS=999999999999999999999 -> LimitExceeded", E.LimitExceeded,
        fn () => HB.inspectSource SL.default (ByteSource.fromBytes (Byte.stringToBytes nrhsHugeHb1)));
      expectSparseErr ("HB inspectSource NROW=0 NRHS=200000000 -> LimitExceeded", E.LimitExceeded,
        fn () => HB.inspectSource SL.default (ByteSource.fromBytes (Byte.stringToBytes nrhsHugeHb2)));
      expectSparseErr ("HB writeSink rejects out-of-range IntInf", E.LimitExceeded,
        fn () =>
          let val (sk, _) = ByteSink.toBytes ()
          in HB.writeSink {title = "T", key = "K", symmetry = HB.HbUnsymmetric} (sk, DS.pack oobIntInfHb, NONE) end);
      expectSparseErr ("HB writeSink rejects out-of-range U64", E.LimitExceeded,
        fn () =>
          let val (sk, _) = ByteSink.toBytes ()
          in HB.writeSink {title = "T", key = "K", symmetry = HB.HbUnsymmetric} (sk, DS.pack oobU64Hb, NONE) end)
    end

  fun testSparsePrettyAndRepl () =
    let
      val m = SM.fromTriplets D.f64 {
        rows = 4, cols = 4,
        entries = [(0, 0, 1.25), (0, 3, ~2.5), (1, 1, 3.0), (2, 2, 0.0), (3, 0, 4.5)]
      }
      val st = ST.fromEntries D.f64 {shape = [2, 3, 2], entries = [([0, 1, 0], 2.0), ([1, 2, 1], ~1.5)]}
      val dyn = DS.pack m

      val spyAsc = SP.spyString {width = 8, height = 4} m
      val spyUni = Pretty.render 80 (SP.spyDoc {width = 8, height = 4, unicode = true} m)
      val sumStr = Pretty.render 80 (SP.summaryDoc SP.defaultOptions m)
      val matStr = SP.toString m
      val customOpts : SP.print_options = {
        precision = 2, threshold = 2, edgeItems = 1, lineWidth = 60,
        spyWidth = 6, spyHeight = 4, showShape = true, showFormat = true,
        showDtype = true, unicode = true
      }
      val matTrunc = SP.toStringWith customOpts m
      val dynStr = SP.dynToString dyn
      val tenStr = SP.tensorToString st
      val facStr = Pretty.render 80 (SP.factorDoc {
        name = "SparseChol", rows = 100, cols = 100,
        nnzA = 460, nnzL = 1240, nnzU = 0, ordering = "AMD"
      })
      val convStr = Pretty.render 80 (SP.convergenceDoc {
        solver = "CG", converged = true, iterations = 12,
        residualNorm = 1.2e~9, relativeResidual = 3.4e~10,
        history = Vector.fromList [1.0, 0.1, 1.0e~4, 1.2e~9]
      })

      val origReplOpts = SR.getPrintOptions ()
      val () = SR.setPrintOptions customOpts
      val updatedReplOpts = SR.getPrintOptions ()
      val pMat = SR.prettySparseMat 3 (fn (x, _) => Compiler.PrettyString (Real.toString x)) m
      val pDyn = SR.prettyDynSparse 3 () dyn
      val pTen = SR.prettySparseTensor 3 (fn (x, _) => Compiler.PrettyString (Real.toString x)) st
      val () = SR.installPrinters ()
      val () = SR.setPrintOptions origReplOpts
      fun isNonEmptyPretty (Compiler.PrettyString s) = String.size s > 0
        | isNonEmptyPretty _ = true
    in
      check ("SparsePretty spyString/spyDoc/summaryDoc/toString/truncation",
        String.size spyAsc > 0 andalso String.size spyUni > 0
        andalso String.isSubstring "(4, 4)" sumStr
        andalso String.isSubstring "1.25" matStr
        andalso String.isSubstring "..." matTrunc
        andalso String.isSubstring "(4, 4)" dynStr
        andalso String.isSubstring "2, 3, 2" tenStr);
      check ("SparsePretty factorDoc & convergenceDoc",
        String.isSubstring "SparseChol" facStr
        andalso String.isSubstring "AMD" facStr
        andalso String.isSubstring "CG" convStr
        andalso String.isSubstring "12" convStr);
      check ("SparseRepl options & pretty hooks",
        #precision updatedReplOpts = 2
        andalso #precision (SR.getPrintOptions ()) = #precision origReplOpts
        andalso isNonEmptyPretty pMat
        andalso isNonEmptyPretty pDyn
        andalso isNonEmptyPretty pTen)
    end

  fun testAuditIoPrettyRegressions () =
    let
      (* 1. Matrix Market strict real/int parsing (trailing dot, leading dot, scientific, reject garbage) *)
      val mtxFloats = String.concat [
        "%%MatrixMarket matrix coordinate real general\n",
        "2 3 5\n",
        "1 1 1.e5\n",
        "1 2 1.\n",
        "1 3 .5\n",
        "2 1 -2.E-03\n",
        "2 2 +3.e+02\n"
      ]
      val (_, dMtxF) = MTX.readSource SL.default {expandSymmetry = false}
        (ByteSource.fromBytes (Byte.stringToBytes mtxFloats))
      val mMtxF = DS.unpackExn D.f64 dMtxF

      (* Matrix Market Array Symmetric & SkewSymmetric *)
      val mtxArrSym = String.concat [
        "%%MatrixMarket matrix array real symmetric\n",
        "3 3\n",
        "1.\n2.\n3.\n4.\n5.\n6.\n"
      ]
      val (_, dArrSym) = MTX.readSource SL.default {expandSymmetry = true}
        (ByteSource.fromBytes (Byte.stringToBytes mtxArrSym))
      val mArrSym = DS.unpackExn D.f64 dArrSym

      val mtxArrSkew = String.concat [
        "%%MatrixMarket matrix array real skew-symmetric\n",
        "3 3\n",
        "2.\n3.\n4.\n"
      ]
      val (_, dArrSkew) = MTX.readSource SL.default {expandSymmetry = true}
        (ByteSource.fromBytes (Byte.stringToBytes mtxArrSkew))
      val mArrSkew = DS.unpackExn D.f64 dArrSkew

      val badMtxToks = [
        "%%MatrixMarket matrix coordinate real general\n1 1 1\n1 1 1.5abc\n",
        "%%MatrixMarket matrix coordinate real general\n1 1 1\n1 1 +-1.5\n",
        "%%MatrixMarket matrix coordinate real general\n1 1 1\n1 1 ~1.5\n",
        "%%MatrixMarket matrix coordinate real general\n1 1 1\n1 1 .\n",
        "%%MatrixMarket matrix coordinate integer general\n1 1 1\n1 1 +-5\n",
        "%%MatrixMarket matrix coordinate integer general\n1 1 1\n1 1 ~5\n"
      ]
      val mtxSkewMinInt = String.concat [
        "%%MatrixMarket matrix coordinate integer skew-symmetric\n",
        "2 2 1\n",
        "2 1 -9223372036854775808\n"
      ]
      val maxI64 = Int64.fromLarge (IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w63), IntInf.fromInt 1))
      val badSkewI64 = SM.fromTriplets D.i64 {
        rows = 2, cols = 2,
        entries = [(0, 1, maxI64), (1, 0, maxI64)]
      }

      (* 2. Harwell-Boeing Fortran floats (1.E+05, 1.D-03, 1.-04, -2.5-02, 1., .25) & RB Ee format *)
      val hbFortran = String.concat [
        "Fortran floats                                                          FTN1    \n",
        "             5             1             1             3             0\n",
        "RRA                        3             2             6             0\n",
        "(3I2)           (6I2)           (2E16.8E3)\n",
        " 1 4 7\n",
        " 1 2 3 1 2 3\n",
        "          1.E+05          1.D-03\n",
        "           1.-04         -2.5-02\n",
        "              1.             .25\n"
      ]
      val {mat = dHbFtn, ...} = HB.readSource SL.default {expandSymmetry = false}
        (ByteSource.fromBytes (Byte.stringToBytes hbFortran))
      val mHbFtn = DS.unpackExn D.f64 dHbFtn

      (* HB writeSink sanitizes newlines in title/key *)
      val (skTitle, getTitle) = ByteSink.toBytes ()
      val () = HB.writeSink {title = "Line1\nLine2\rLine3", key = "K\n1", symmetry = HB.HbUnsymmetric}
        (skTitle, DS.pack (SM.eye D.f64 2), NONE)
      val {header = hdrTitle, mat = dTitle, ...} =
        HB.readSource SL.default {expandSymmetry = false} (ByteSource.fromBytes (getTitle ()))

      val hbBadCases = [
        (* Trailing garbage in float *)
        String.concat [
          "BadFlt                                                                  B1      \n",
          "             4             1             1             1             0\n",
          "RUA                        2             2             1             0\n",
          "(3I2)           (1I2)           (1E10.2)\n",
          " 1 2 2\n", " 1\n", "  1.5abc  \n"
        ],
        (* Double exponent sign *)
        String.concat [
          "BadExp                                                                  B2      \n",
          "             4             1             1             1             0\n",
          "RUA                        2             2             1             0\n",
          "(3I2)           (1I2)           (1E16.2)\n",
          " 1 2 2\n", " 1\n", "   1.23e-04-05  \n"
        ],
        (* Real Hermitian invalid *)
        String.concat [
          "BadRha                                                                  B3      \n",
          "             4             1             1             1             0\n",
          "RHA                        2             2             1             0\n",
          "(3I2)           (1I2)           (1E10.2)\n",
          " 1 2 2\n", " 1\n", "   1.0e+00\n"
        ],
        (* Upper triangle in RSA invalid *)
        String.concat [
          "BadUpper                                                                B4      \n",
          "             4             1             1             1             0\n",
          "RSA                        2             2             1             0\n",
          "(3I2)           (1I2)           (1E10.2)\n",
          " 1 1 2\n", " 1\n", "   1.0e+00\n"
        ],
        (* Mismatched VALFMT: I for RUA *)
        String.concat [
          "BadValFmt                                                               B5      \n",
          "             4             1             1             1             0\n",
          "RUA                        2             2             1             0\n",
          "(3I2)           (1I2)           (1I10)\n",
          " 1 2 2\n", " 1\n", "         1\n"
        ]
      ]

      val hbSkewMinInt = String.concat [
        "SkewMinI64                                                              B6      \n",
        "             4             1             1             1             0\n",
        "IZA                        2             2             1             0\n",
        "(3I2)           (1I2)           (1I20)\n",
        " 1 2 2\n", " 2\n", "-9223372036854775808\n"
      ]

      (* 3. SparsePretty edge cases: empty, 1x1, extreme width/edgeItems *)
      val bigInt = case Int.maxInt of SOME m => m | NONE => 1073741823
      val spyEmpty = SP.spyString {width = 10, height = 5} (SM.empty D.f64 (0, 5))
      val spy1x1 = SP.spyString {width = bigInt, height = bigInt}
        (SM.fromTriplets D.f64 {rows = 1, cols = 1, entries = [(0, 0, 1.0)]})
      val mBigCsr = SM.fromTriplets D.f64 {
        rows = 5, cols = 5,
        entries = [(0, 0, 1.0), (1, 1, 2.0), (2, 2, 3.0), (3, 3, 4.0), (4, 4, 5.0)]
      }
      val fastTruncOpts : SP.print_options = {
        precision = 2, threshold = 2, edgeItems = 2, lineWidth = 80,
        spyWidth = 10, spyHeight = 5, showShape = true, showFormat = true,
        showDtype = true, unicode = false
      }
      val hugeEdgeOpts : SP.print_options = {
        precision = 2, threshold = 2, edgeItems = bigInt, lineWidth = 80,
        spyWidth = 10, spyHeight = 5, showShape = true, showFormat = true,
        showDtype = true, unicode = false
      }
      val sFastTrunc = SP.toStringWith fastTruncOpts mBigCsr
      val sHugeEdge = SP.toStringWith hugeEdgeOpts mBigCsr
    in
      check ("MTX parses 1.e5, 1., .5, -2.E-03, +3.e+02 accurately",
        approx (1.0e~9, SM.sub (mMtxF, 0, 0), 100000.0)
        andalso approx (1.0e~12, SM.sub (mMtxF, 0, 1), 1.0)
        andalso approx (1.0e~12, SM.sub (mMtxF, 0, 2), 0.5)
        andalso approx (1.0e~12, SM.sub (mMtxF, 1, 0), ~0.002)
        andalso approx (1.0e~12, SM.sub (mMtxF, 1, 1), 300.0));
      check ("MTX array symmetric & skew-symmetric column-major lower triangle",
        approx (1.0e~12, SM.sub (mArrSym, 0, 2), 3.0)
        andalso approx (1.0e~12, SM.sub (mArrSym, 2, 1), 5.0)
        andalso approx (1.0e~12, SM.sub (mArrSym, 1, 2), 5.0)
        andalso approx (1.0e~12, SM.sub (mArrSkew, 1, 0), 2.0)
        andalso approx (1.0e~12, SM.sub (mArrSkew, 0, 1), ~2.0)
        andalso approx (1.0e~12, SM.sub (mArrSkew, 0, 2), ~3.0)
        andalso approx (1.0e~12, SM.sub (mArrSkew, 1, 2), ~4.0));
      List.app (fn txt =>
        expectSparseErr ("MTX rejects malformed scalar token", E.InvalidFormat,
          fn () => MTX.readSource SL.default {expandSymmetry = false}
            (ByteSource.fromBytes (Byte.stringToBytes txt)))) badMtxToks;
      expectSparseErr ("MTX skew-symmetric Int64.minInt negation raises LimitExceeded", E.LimitExceeded,
        fn () => MTX.readSource SL.default {expandSymmetry = true}
          (ByteSource.fromBytes (Byte.stringToBytes mtxSkewMinInt)));
      expectSparseErr ("MTX writeSink skew-symmetric Int64.maxInt+maxInt raises NotSymmetric", E.NotSymmetric,
        fn () =>
          let val (sk, _) = ByteSink.toBytes ()
          in MTX.writeSink {symmetry = MTX.SkewSymmetric, comments = []} (sk, DS.pack badSkewI64) end);

      check ("HB parses Fortran 1.E+05, 1.D-03, 1.-04, -2.5-02, 1., .25 & (2E16.8E3)",
        approx (1.0e~9, SM.sub (mHbFtn, 0, 0), 100000.0)
        andalso approx (1.0e~12, SM.sub (mHbFtn, 1, 0), 0.001)
        andalso approx (1.0e~12, SM.sub (mHbFtn, 2, 0), 0.0001)
        andalso approx (1.0e~12, SM.sub (mHbFtn, 0, 1), ~0.025)
        andalso approx (1.0e~12, SM.sub (mHbFtn, 1, 1), 1.0)
        andalso approx (1.0e~12, SM.sub (mHbFtn, 2, 1), 0.25));
      check ("HB writeSink sanitizes newlines in title/key",
        #rows hdrTitle = 2 andalso #cols hdrTitle = 2
        andalso tensorCloseF64 1.0e~12 (SM.toTensor (SM.eye D.f64 2), SM.toTensor (DS.unpackExn D.f64 dTitle)));
      List.app (fn txt =>
        expectSparseErr ("HB rejects malformed input", E.InvalidFormat,
          fn () => HB.readSource SL.default {expandSymmetry = true}
            (ByteSource.fromBytes (Byte.stringToBytes txt)))) hbBadCases;
      expectSparseErr ("HB skew-symmetric Int64.minInt negation raises LimitExceeded", E.LimitExceeded,
        fn () => HB.readSource SL.default {expandSymmetry = true}
          (ByteSource.fromBytes (Byte.stringToBytes hbSkewMinInt)));
      expectSparseErr ("HB writeSink integer RHS out-of-range IntInf raises LimitExceeded", E.LimitExceeded,
        fn () =>
          let
            val (sk, _) = ByteSink.toBytes ()
            val mI = SM.eye D.i64 2
            val badRhs = T.fromList D.intInf ([2], [IntInf.<< (IntInf.fromInt 1, 0w70), IntInf.fromInt 0])
          in
            HB.writeSink {title = "T", key = "K", symmetry = HB.HbUnsymmetric}
              (sk, DS.pack mI, SOME (DT.pack badRhs))
          end);

      check ("SparsePretty empty/1x1/extreme-width/fast-CSR-truncation",
        String.isSubstring "(empty)" spyEmpty
        andalso String.isSubstring "#" spy1x1
        andalso String.isSubstring "(0, 0): 1.00" sFastTrunc
        andalso String.isSubstring "..." sFastTrunc
        andalso String.isSubstring "(4, 4): 5.00" sFastTrunc
        andalso not (String.isSubstring "..." sHugeEdge))
    end

  val tests =
    Test.describe "sparse/io_pretty"
      [Test.it "sparse-mtx" testSparseMtx,
       Test.it "sparse-hb" testSparseHb,
       Test.it "sparse-pretty-and-repl" testSparsePrettyAndRepl,
       Test.it "audit-io-pretty-regressions" testAuditIoPrettyRegressions]
end

structure SparseIoPrettyTestsMain =
  Main (struct val name = "sparse/io_pretty" val tests = SparseIoPrettyTests.tests end)
val () = SparseIoPrettyTestsMain.main ()
