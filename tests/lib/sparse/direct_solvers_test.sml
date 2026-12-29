(* libraries: test/unit random rational tensor sparse *)
(* Black-box acceptance tests for direct sparse solvers:
   SparseChol (simplicial & supernodal BLAS-3, rank-1 update/downdate),
   SparseLdlt (1x1 & 2x2 Bunch-Kaufman, Sylvester inertia),
   SparseLu (Gilbert-Peierls & KLU BTF-LU, MC64 equilibration, solveT/solveH),
   SparseQr (least-squares, min-norm, applyQ/applyQH, rankTol),
   and SparseDirect (Auto dispatch, SparseBackend F64 hooks, condest). *)
structure SparseDirectSolversTests =
struct
  structure E = SparseError
  structure SLIM = SparseLimits
  structure SBK = SparseBackend
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure L = Lapack
  structure SM = SparseMat
  structure SO = SparseOrder
  structure SC = SparseChol
  structure SL = SparseLdlt
  structure SLU = SparseLu
  structure SQR = SparseQr
  structure SD = SparseDirect

  val check = Expect.that

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.Error {code, ...} => code = expected | _ => false,
      f)

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun c128Approx (eps : real, a : D.complex128, b : D.complex128) : bool =
    approx (eps, #re a, #re b) andalso approx (eps, #im a, #im b)

  fun relBackwardF64 (a : SM.f64, x : T.f64, b : T.f64) : real =
    let
      val r =
        if T.rank b = 1 then T.map2 D.f64 op - (SM.matVec (a, x), b)
        else T.map2 D.f64 op - (SM.matMulDense (a, x), b)
      val rNorm = B.nrm2 (T.reshape (r, [T.size r]))
      val xNorm = B.nrm2 (T.reshape (x, [T.size x]))
      val bNorm = B.nrm2 (T.reshape (b, [T.size b]))
      val denom = SM.normFro a * xNorm + bNorm + 1.0e~30
    in
      rNorm / denom
    end

  fun relBackwardF32 (a : SM.f32, x : T.f32, b : T.f32) : real =
    let
      val a64 = SM.cast D.f64 a
      val x64 = T.cast D.f64 x
      val b64 = T.cast D.f64 b
    in
      relBackwardF64 (a64, x64, b64)
    end

  fun relBackwardC128 (a : SM.c128, x : T.c128, b : T.c128) : real =
    let
      val r =
        if T.rank b = 1 then T.map2 D.c128 (fn (u, v) => {re = #re u - #re v, im = #im u - #im v}) (SM.matVec (a, x), b)
        else T.map2 D.c128 (fn (u, v) => {re = #re u - #re v, im = #im u - #im v}) (SM.matMulDense (a, x), b)
      val rNorm = B.nrm2 (T.reshape (r, [T.size r]))
      val xNorm = B.nrm2 (T.reshape (x, [T.size x]))
      val bNorm = B.nrm2 (T.reshape (b, [T.size b]))
      val denom = SM.normFro a * xNorm + bNorm + 1.0e~30
    in
      rNorm / denom
    end

  fun relBackwardC64 (a : SM.c64, x : T.c64, b : T.c64) : real =
    relBackwardC128 (SM.cast D.c128 a, T.cast D.c128 x, T.cast D.c128 b)

  fun makeGridSpd (g : int) : SM.f64 =
    let
      val n = g * g
      fun idx (r, c) = r * g + c
      val entries = ref ([] : (int * int * real) list)
      fun add (i, j, v) = entries := (i, j, v) :: !entries
      fun lpR r =
        if r >= g then ()
        else
          let
            fun lpC c =
              if c >= g then ()
              else
                let
                  val u = idx (r, c)
                  val () = add (u, u, 4.1)
                  val () = if r + 1 < g then (add (u, idx (r + 1, c), ~1.0); add (idx (r + 1, c), u, ~1.0)) else ()
                  val () = if c + 1 < g then (add (u, idx (r, c + 1), ~1.0); add (idx (r, c + 1), u, ~1.0)) else ()
                in
                  lpC (c + 1)
                end
          in
            lpC 0; lpR (r + 1)
          end
    in
      lpR 0;
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  fun makeHpdC128 () : SM.c128 =
    SM.fromTriplets D.c128 {
      rows = 4, cols = 4,
      entries = [
        (0, 0, {re = 6.0, im = 0.0}), (0, 1, {re = 1.0, im = 1.5}), (1, 0, {re = 1.0, im = ~1.5}),
        (1, 1, {re = 7.0, im = 0.0}), (1, 2, {re = ~0.5, im = 1.0}), (2, 1, {re = ~0.5, im = ~1.0}),
        (2, 2, {re = 5.0, im = 0.0}), (2, 3, {re = 1.0, im = ~0.5}), (3, 2, {re = 1.0, im = 0.5}),
        (3, 3, {re = 6.0, im = 0.0}), (0, 3, {re = 0.5, im = ~0.5}), (3, 0, {re = 0.5, im = 0.5})
      ]
    }

  fun testSparseChol () =
    let
      (* 9x9 grid -> n = 81 > 64 triggers supernodal BLAS-3 path *)
      val grid81 = makeGridSpd 9
      val b81 = #1 (Tensor.randUniform {low = ~2.0, high = 2.0} [81] (Random.fromSeed 0w101))
      val B81 = #1 (Tensor.randUniform {low = ~2.0, high = 2.0} [81, 3] (Random.fromSeed 0w202))

      val optsSimp = {
        ordering = SO.Amd, supernodal = false, relaxMerge = 4,
        refineSteps = 1, limits = SLIM.default
      }
      val optsSup = {
        ordering = SO.Amd, supernodal = true, relaxMerge = 4,
        refineSteps = 1, limits = SLIM.default
      }
      val facSimp = SC.factorize (SC.analyze optsSimp grid81, grid81)
      val facSup = SC.factorize (SC.analyze optsSup grid81, grid81)
      val xSimp = SC.solveVec (facSimp, b81)
      val xSup = SC.solveVec (facSup, b81)
      val XSup = SC.solveDense (facSup, B81)
      val dense81 = SM.toTensor grid81
      val {logabsdet = refLogdet81, ...} = L.slogdet dense81

      (* All orderings on small SPD *)
      val spd5 = makeGridSpd 3 (* 9x9 *)
      val b9 = T.fromList D.f64 ([9], List.tabulate (9, fn i => Real.fromInt (i + 1)))
      val orderings = [
        SO.Natural, SO.Rcm, SO.Amd, SO.Colamd, SO.NestedDissection,
        SO.UserPerm (Vector.tabulate (9, fn i => 8 - i))
      ]

      (* F32, C128, C64 *)
      val spdF32 = SM.cast D.f32 spd5
      val bF32 = T.cast D.f32 b9
      val xF32 = SC.solve SC.defaultOptions (spdF32, bF32)

      val hpdC128 = makeHpdC128 ()
      val bC128 = T.fromList D.c128 ([4], [
        {re = 1.0, im = 2.0}, {re = ~1.0, im = 0.5},
        {re = 3.0, im = ~1.0}, {re = 0.5, im = 1.5}
      ])
      val facC128 = SC.factorize (SC.analyze SC.defaultOptions hpdC128, hpdC128)
      val xC128 = SC.solveVec (facC128, bC128)
      val {logabsdet = refLogdetC, ...} = L.slogdet (SM.toTensor hpdC128)

      val hpdC64 = SM.cast D.c64 hpdC128
      val bC64 = T.cast D.c64 bC128
      val xC64 = SC.solve SC.defaultOptions (hpdC64, bC64)

      (* Refactor with same sparsity pattern + structural zero reuse *)
      val spd5Refact = SM.scale (2.0, spd5)
      val facSpd5 = SC.factorize (SC.analyze SC.defaultOptions spd5, spd5)
      val facSpd5b = SC.refactor (facSpd5, spd5Refact)
      val xRefact = SC.solveVec (facSpd5b, b9)

      (* Rank-1 cholUpdate and cholDowndate *)
      val w = T.fromList D.f64 ([9], [0.5, 0.0, ~0.25, 0.3, 0.0, ~0.4, 0.1, 0.2, ~0.15])
      val facUpd = SC.cholUpdate (facSpd5, w)
      val xUpd = SC.solveVec (facUpd, b9)
      val wwT = SM.fromTensor {tol = 0.0} (B.matmul (T.reshape (w, [9, 1]), T.reshape (w, [1, 9])))
      val aPlus = SM.add (spd5, wwT)

      val facDown = SC.cholDowndate (facUpd, w)
      val xDown = SC.solveVec (facDown, b9)

      (* C128 cholUpdate / cholDowndate *)
      val wc = T.fromList D.c128 ([4], [
        {re = 0.4, im = ~0.2}, {re = 0.1, im = 0.3}, {re = ~0.2, im = 0.1}, {re = 0.3, im = ~0.1}
      ])
      val facCUpd = SC.cholUpdate (facC128, wc)
      val xCUpd = SC.solveVec (facCUpd, bC128)
      val wcConj = T.map D.c128 (fn {re, im} => {re = re, im = ~im}) wc
      val wc2 = T.reshape (wc, [4, 1])
      val wcH = T.reshape (wcConj, [1, 4])
      val aCPlus = SM.add (hpdC128, SM.fromTensor {tol = 0.0} (B.matmul (wc2, wcH)))
      val facCDown = SC.cholDowndate (facCUpd, wc)
      val xCDown = SC.solveVec (facCDown, bC128)

      (* Error cases *)
      val notPd = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 1.0), (0, 1, 2.0), (1, 0, 2.0), (1, 1, 1.0)]
      }
      val unsym = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 3.0), (0, 1, 1.0), (1, 1, 3.0)]
      }
      val notHerm = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [(0, 0, {re = 3.0, im = 0.0}), (0, 1, {re = 1.0, im = 1.0}), (1, 0, {re = 1.0, im = 1.0}), (1, 1, {re = 3.0, im = 0.0})]
      }
      val diffPat = SM.fromTriplets D.f64 {rows = 9, cols = 9, entries = List.tabulate (9, fn i => (i, i, 2.0))}
      val nanMat = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 0.0 / 0.0), (1, 1, 1.0)]}
      val tightFill : SLIM.t = {
        maxDim = 1000, maxNnz = 1000, maxFactorNnz = 5,
        maxDenseBytes = IntInf.fromInt 100000, maxFormatBytes = IntInf.fromInt 100000,
        maxTensorRank = 8, maxBlockSize = 16
      }
      val optsTightFill = {
        ordering = SO.Natural, supernodal = false, relaxMerge = 4,
        refineSteps = 0, limits = tightFill
      }
    in
      check ("Chol simplicial vs supernodal BLAS-3 on 81x81 grid + logdet",
        relBackwardF64 (grid81, xSimp, b81) < 1.0e~12
        andalso relBackwardF64 (grid81, xSup, b81) < 1.0e~12
        andalso relBackwardF64 (grid81, XSup, B81) < 1.0e~12
        andalso approx (1.0e~10, SC.logdet facSimp, T.get (refLogdet81, []))
        andalso approx (1.0e~10, SC.logdet facSup, T.get (refLogdet81, []))
        andalso SO.isValidPerm (81, SC.perm facSup)
        andalso SC.nnzFactor facSup >= 81);
      List.app (fn ord =>
        let
          val opts = {ordering = ord, supernodal = false, relaxMerge = 4, refineSteps = 1, limits = SLIM.default}
          val x = SC.solve opts (spd5, b9)
        in
          check ("Chol ordering solve backward error",
            relBackwardF64 (spd5, x, b9) < 1.0e~12)
        end) orderings;
      check ("Chol F32, C128, C64 & logdet",
        relBackwardF32 (spdF32, xF32, bF32) < 1.0e~5
        andalso relBackwardC128 (hpdC128, xC128, bC128) < 1.0e~12
        andalso approx (1.0e~11, SC.logdet facC128, T.get (refLogdetC, []))
        andalso relBackwardC64 (hpdC64, xC64, bC64) < 1.0e~5);
      check ("Chol refactor",
        relBackwardF64 (spd5Refact, xRefact, b9) < 1.0e~12);
      check ("Chol rank-1 cholUpdate & cholDowndate (F64 & C128)",
        relBackwardF64 (aPlus, xUpd, b9) < 1.0e~11
        andalso relBackwardF64 (spd5, xDown, b9) < 1.0e~11
        andalso relBackwardC128 (aCPlus, xCUpd, bC128) < 1.0e~11
        andalso relBackwardC128 (hpdC128, xCDown, bC128) < 1.0e~11);
      expectSparseErr ("Chol PatternMismatch on refactor", E.PatternMismatch,
        fn () => SC.refactor (facSpd5, diffPat));
      expectSparseErr ("Chol NotPositiveDefinite", E.NotPositiveDefinite,
        fn () => SC.solve SC.defaultOptions (notPd, T.ones D.f64 [2]));
      expectSparseErr ("Chol downdate NotPositiveDefinite", E.NotPositiveDefinite,
        fn () => SC.cholDowndate (facSpd5, T.full D.f64 ([9], 10.0)));
      expectSparseErr ("Chol NotSymmetric", E.NotSymmetric,
        fn () => SC.analyze SC.defaultOptions unsym);
      expectSparseErr ("Chol NotHermitian", E.NotHermitian,
        fn () => SC.analyze SC.defaultOptions notHerm);
      expectSparseErr ("Chol NonFiniteInput", E.NonFiniteInput,
        fn () => SC.analyze SC.defaultOptions nanMat);
      expectSparseErr ("Chol FillLimitExceeded", E.FillLimitExceeded,
        fn () => SC.analyze optsTightFill spd5)
    end

  fun testSparseLdlt () =
    let
      (* Saddle-point / Stokes-like indefinite matrix with zero diagonal block *)
      val saddle = SM.fromTriplets D.f64 {
        rows = 5, cols = 5,
        entries = [
          (0, 0, 4.0), (0, 1, 1.0), (1, 0, 1.0), (1, 1, 3.0),
          (2, 2, 2.0),
          (0, 3, 1.0), (3, 0, 1.0), (1, 3, ~1.0), (3, 1, ~1.0),
          (1, 4, 2.0), (4, 1, 2.0), (2, 4, 1.0), (4, 2, 1.0)
        ]
      }
      val b5 = T.fromList D.f64 ([5], [1.0, ~2.0, 3.0, 0.5, ~1.5])
      val B5 = T.fromList D.f64 ([5, 2], [1.0, 0.0, ~2.0, 1.0, 3.0, ~1.0, 0.5, 2.0, ~1.5, 0.5])

      (* Pure 2x2 permutation-block matrix [[0, 1], [1, 0]] with pivTol = 0.0 (F64 & C128) *)
      val block2x2 = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 1, 1.0), (1, 0, 1.0)]
      }
      val b2 = T.fromList D.f64 ([2], [6.0, ~4.0])
      val block2x2C = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [(0, 1, {re = 0.0, im = 1.0}), (1, 0, {re = 0.0, im = ~1.0})]
      }
      val b2C = T.fromList D.c128 ([2], [{re = 2.0, im = 1.0}, {re = ~1.0, im = 3.0}])

      val optsSimple = {
        mode = SL.LdltSimple, ordering = SO.Amd, pivTol = 0.0,
        refineSteps = 1, limits = SLIM.default
      }
      val optsIndef = SL.defaultOptions
      val optsIndefPiv0 = {
        mode = SL.LdltIndefinite, ordering = SO.Natural, pivTol = 0.0,
        refineSteps = 1, limits = SLIM.default
      }

      val facSad = SL.factorize (SL.analyze optsIndef saddle, saddle)
      val xSad = SL.solveVec (facSad, b5)
      val XSad = SL.solveDense (facSad, B5)
      val xBlock = SL.solve optsIndef (block2x2, b2)
      val xBlockPiv0 = SL.solve optsIndefPiv0 (block2x2, b2)
      val xBlockPiv0C = SL.solve optsIndefPiv0 (block2x2C, b2C)

      (* Compare inertia & slogdet against Lapack.eigh and Lapack.slogdet *)
      val {values = eigSad, ...} = L.eigh {uplo = L.Lower} (SM.toTensor saddle)
      val expPos = List.length (List.filter (fn v => v > 1.0e~12) (T.toList eigSad))
      val expNeg = List.length (List.filter (fn v => v < ~1.0e~12) (T.toList eigSad))
      val inSad = SL.inertia facSad
      val {sign = sSad, logabsdet = lSad} = SL.slogdet facSad
      val {sign = refS, logabsdet = refL} = L.slogdet (SM.toTensor saddle)

      (* Refactor with same sparsity pattern + PatternMismatch check *)
      val saddle2 = SM.scale (2.0, saddle)
      val saddleDiffPat = SM.add (saddle, SM.scale (0.25, SM.eye D.f64 5))
      val facSad2 = SL.refactor (facSad, saddle2)
      val xSad2 = SL.solveVec (facSad2, b5)

      (* F32, C128, C64 indefinite *)
      val sadF32 = SM.cast D.f32 saddle
      val xSadF32 = SL.solve optsIndef (sadF32, T.cast D.f32 b5)

      val hermIndef = SM.fromTriplets D.c128 {
        rows = 3, cols = 3,
        entries = [
          (0, 0, {re = 2.0, im = 0.0}), (0, 1, {re = 1.0, im = ~1.5}), (1, 0, {re = 1.0, im = 1.5}),
          (1, 1, {re = ~3.0, im = 0.0}), (1, 2, {re = 0.5, im = 1.0}), (2, 1, {re = 0.5, im = ~1.0}),
          (2, 2, {re = 1.5, im = 0.0})
        ]
      }
      val bc3 = T.fromList D.c128 ([3], [{re = 1.0, im = 1.0}, {re = 0.0, im = ~2.0}, {re = 2.5, im = 0.5}])
      val facHerm = SL.factorize (SL.analyze optsIndef hermIndef, hermIndef)
      val xHerm = SL.solveVec (facHerm, bc3)
      val {values = eigHerm, ...} = L.eigh {uplo = L.Lower} (SM.toTensor hermIndef)
      val inHerm = SL.inertia facHerm
      val expHPos = List.length (List.filter (fn v => v > 1.0e~12) (T.toList eigHerm))
      val expHNeg = List.length (List.filter (fn v => v < ~1.0e~12) (T.toList eigHerm))

      val hermC64 = SM.cast D.c64 hermIndef
      val xHermC64 = SL.solve optsIndef (hermC64, T.cast D.c64 bc3)

      (* Simple mode on SPD *)
      val spd = makeGridSpd 3
      val b9 = T.ones D.f64 [9]
      val xSimple = SL.solve optsSimple (spd, b9)

      (* Singular symmetric matrix *)
      val sing = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 1.0), (0, 1, 1.0), (1, 0, 1.0), (1, 1, 1.0)]
      }
    in
      check ("LdltIndefinite saddle-point solve, inertia, slogdet",
        relBackwardF64 (saddle, xSad, b5) < 1.0e~12
        andalso relBackwardF64 (saddle, XSad, B5) < 1.0e~12
        andalso #pos inSad = expPos andalso #neg inSad = expNeg andalso #zero inSad = 0
        andalso approx (1.0e~11, sSad, T.get (refS, []))
        andalso approx (1.0e~11, lSad, T.get (refL, []))
        andalso SO.isValidPerm (5, SL.perm facSad)
        andalso SL.nnzFactor facSad > 0);
      check ("LdltIndefinite solves 2x2 zero-diagonal block (incl. pivTol=0.0 F64 & C128) while LdltSimple fails",
        relBackwardF64 (block2x2, xBlock, b2) < 1.0e~13
        andalso relBackwardF64 (block2x2, xBlockPiv0, b2) < 1.0e~13
        andalso relBackwardC128 (block2x2C, xBlockPiv0C, b2C) < 1.0e~13);
      expectSparseErr ("LdltSimple fails on zero-diagonal 2x2 block", E.SingularMatrix,
        fn () => SL.solve optsSimple (block2x2, b2));
      check ("LdltSimple solves SPD",
        relBackwardF64 (spd, xSimple, b9) < 1.0e~12);
      check ("Ldlt refactor",
        relBackwardF64 (saddle2, xSad2, b5) < 1.0e~12);
      expectSparseErr ("Ldlt PatternMismatch on refactor", E.PatternMismatch,
        fn () => SL.refactor (facSad, saddleDiffPat));
      check ("Ldlt F32, C128, C64 & complex inertia",
        relBackwardF32 (sadF32, xSadF32, T.cast D.f32 b5) < 1.0e~5
        andalso relBackwardC128 (hermIndef, xHerm, bc3) < 1.0e~12
        andalso #pos inHerm = expHPos andalso #neg inHerm = expHNeg
        andalso relBackwardC64 (hermC64, xHermC64, T.cast D.c64 bc3) < 1.0e~5);
      expectSparseErr ("Ldlt SingularMatrix", E.SingularMatrix,
        fn () => SL.solve optsIndef (sing, T.ones D.f64 [2]))
    end

  fun testSparseLu () =
    let
      (* Permuted 2-SCC BTF unsymmetric matrix *)
      val base = SM.fromTriplets D.f64 {
        rows = 5, cols = 5,
        entries = [
          (0, 0, 3.0), (0, 1, ~1.0), (1, 0, 2.0), (1, 1, 4.0),
          (0, 3, 1.5), (1, 4, ~0.5),
          (2, 2, 2.0), (2, 3, 1.0), (3, 3, 5.0), (3, 4, ~2.0), (4, 2, ~1.0), (4, 4, 3.0)
        ]
      }
      val rP = Vector.fromList [3, 0, 4, 1, 2]
      val cP = Vector.fromList [2, 4, 0, 3, 1]
      val a = SM.permute {rowPerm = SOME rP, colPerm = SOME cP} base
      val b = T.fromList D.f64 ([5], [1.0, ~2.0, 3.5, 0.5, ~1.0])
      val B = T.fromList D.f64 ([5, 2], [1.0, 0.0, ~2.0, 1.0, 3.5, ~0.5, 0.5, 2.0, ~1.0, 1.0])

      val optsGp = {
        ordering = SO.Colamd, btf = false, equilibrate = true,
        pivTol = 0.1, refineSteps = 1, limits = SLIM.default
      }
      val optsKlu = SLU.defaultOptions (* btf = true *)

      val facGp = SLU.factorize (SLU.analyze optsGp a, a)
      val facKlu = SLU.factorize (SLU.analyze optsKlu a, a)
      val xGp = SLU.solveVec (facGp, b)
      val xKlu = SLU.solveVec (facKlu, b)
      val XKlu = SLU.solveDense (facKlu, B)
      val xT = SLU.solveT (facKlu, b)
      val {sign = sKlu, logabsdet = lKlu} = SLU.slogdet facKlu
      val {sign = refS, logabsdet = refL} = L.slogdet (SM.toTensor a)
      val k1 = SLU.condest (facKlu, a)

      (* Badly scaled zero-diagonal matrix needing MC64 equilibration + pivoting *)
      val badZeroDiag = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [
          (0, 1, 1.0e5), (0, 2, 1.0),
          (1, 0, 1.0e~4), (1, 2, 2.0e~4),
          (2, 0, 3.0), (2, 1, 4.0)
        ]
      }
      val bBad = T.fromList D.f64 ([3], [1.0e5, 1.0e~4, 7.0])
      val xBad = SLU.solve optsKlu (badZeroDiag, bBad)

      (* Complex C128 solveT vs solveH *)
      val cA = SM.fromTriplets D.c128 {
        rows = 3, cols = 3,
        entries = [
          (0, 0, {re = 2.0, im = 1.0}), (0, 1, {re = ~1.0, im = 2.0}),
          (1, 0, {re = 0.5, im = ~0.5}), (1, 1, {re = 3.0, im = ~1.0}), (1, 2, {re = 1.0, im = 1.0}),
          (2, 1, {re = ~2.0, im = 0.5}), (2, 2, {re = 4.0, im = 2.0})
        ]
      }
      val bc = T.fromList D.c128 ([3], [{re = 1.0, im = ~1.0}, {re = 2.0, im = 0.5}, {re = ~1.5, im = 3.0}])
      val facC = SLU.factorize (SLU.analyze optsKlu cA, cA)
      val xC = SLU.solveVec (facC, bc)
      val xCT = SLU.solveT (facC, bc)
      val xCH = SLU.solveH (facC, bc)
      val {l = nnzL, u = nnzU} = SLU.nnzFactor facC

      (* F32 & C64 *)
      val aF32 = SM.cast D.f32 a
      val xF32 = SLU.solve optsKlu (aF32, T.cast D.f32 b)
      val cC64 = SM.cast D.c64 cA
      val xC64 = SLU.solve optsKlu (cC64, T.cast D.c64 bc)

      (* Refactor *)
      val a2 = SM.scale (1.5, a)
      val xRefact = SLU.solveVec (SLU.refactor (facKlu, a2), b)

      (* Error guards *)
      val sing = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 1.0), (0, 1, 2.0), (1, 0, 2.0), (1, 1, 4.0)]}
      val rect = SM.fromTriplets D.f64 {rows = 2, cols = 3, entries = [(0, 0, 1.0)]}
      val tightLim : SLIM.t = {
        maxDim = 100, maxNnz = 100, maxFactorNnz = 3,
        maxDenseBytes = IntInf.fromInt 10000, maxFormatBytes = IntInf.fromInt 10000,
        maxTensorRank = 8, maxBlockSize = 16
      }
      val optsTight = {
        ordering = SO.Colamd, btf = false, equilibrate = false,
        pivTol = 0.1, refineSteps = 0, limits = tightLim
      }

      (* Gate 2 regression: exact boundary maxFactorNnz = nnzL + nnzU vs -1, plus maxNnz in analyze *)
      val facExact = SLU.factorize (SLU.analyze optsGp a, a)
      val {l = exL, u = exU} = SLU.nnzFactor facExact
      val exactSum = exL + exU
      fun limWith (mNnz, mFac) : SLIM.t = {
        maxDim = 100, maxNnz = mNnz, maxFactorNnz = mFac,
        maxDenseBytes = IntInf.fromInt 10000, maxFormatBytes = IntInf.fromInt 10000,
        maxTensorRank = 8, maxBlockSize = 16
      }
      val optsExactOk = {
        ordering = SO.Colamd, btf = false, equilibrate = true,
        pivTol = 0.1, refineSteps = 0, limits = limWith (100, exactSum)
      }
      val optsExactFail = {
        ordering = SO.Colamd, btf = false, equilibrate = true,
        pivTol = 0.1, refineSteps = 0, limits = limWith (100, exactSum - 1)
      }
      val optsNnzFail = {
        ordering = SO.Colamd, btf = false, equilibrate = true,
        pivTol = 0.1, refineSteps = 0, limits = limWith (SM.nnz a - 1, 1000)
      }
    in
      check ("LU Gilbert-Peierls & KLU BTF-LU solve, slogdet, btfBlocks, condest",
        relBackwardF64 (a, xGp, b) < 1.0e~12
        andalso relBackwardF64 (a, xKlu, b) < 1.0e~12
        andalso relBackwardF64 (a, XKlu, B) < 1.0e~12
        andalso relBackwardF64 (SM.transpose a, xT, b) < 1.0e~12
        andalso SLU.btfBlocks facGp = 1
        andalso SLU.btfBlocks facKlu >= 2
        andalso approx (1.0e~11, sKlu, T.get (refS, []))
        andalso approx (1.0e~11, lKlu, T.get (refL, []))
        andalso k1 >= 1.0 andalso Real.isFinite k1);
      check ("LU equilibrated solve on badly scaled zero-diagonal system",
        relBackwardF64 (badZeroDiag, xBad, bBad) < 1.0e~12);
      check ("LU C128 solve / solveT / solveH + F32 + C64 + refactor",
        relBackwardC128 (cA, xC, bc) < 1.0e~12
        andalso relBackwardC128 (SM.transpose cA, xCT, bc) < 1.0e~12
        andalso relBackwardC128 (SM.adjoint cA, xCH, bc) < 1.0e~12
        andalso relBackwardF32 (aF32, xF32, T.cast D.f32 b) < 1.0e~5
        andalso relBackwardC64 (cC64, xC64, T.cast D.c64 bc) < 1.0e~5
        andalso relBackwardF64 (a2, xRefact, b) < 1.0e~12
        andalso nnzL >= 3 andalso nnzU >= 3);
      expectSparseErr ("LU SingularMatrix", E.SingularMatrix,
        fn () => SLU.solve optsKlu (sing, T.ones D.f64 [2]));
      expectSparseErr ("LU NotSquare", E.NotSquare,
        fn () => SLU.analyze optsKlu rect);
      expectSparseErr ("LU FillLimitExceeded", E.FillLimitExceeded,
        fn () => SLU.factorize (SLU.analyze optsTight a, a));
      check ("LU exact maxFactorNnz = nnzL + nnzU succeeds",
        relBackwardF64 (a, SLU.solve optsExactOk (a, b), b) < 1.0e~12);
      expectSparseErr ("LU maxFactorNnz = nnzL + nnzU - 1 raises FillLimitExceeded", E.FillLimitExceeded,
        fn () => SLU.factorize (SLU.analyze optsExactFail a, a));
      expectSparseErr ("LU analyze enforces maxNnz LimitExceeded", E.LimitExceeded,
        fn () => SLU.analyze optsNnzFail a)
    end

  fun testSparseQr () =
    let
      (* Overdetermined 7x4 system *)
      val aOver = SM.fromTriplets D.f64 {
        rows = 7, cols = 4,
        entries = [
          (0, 0, 2.0), (0, 2, 1.0),
          (1, 0, ~1.0), (1, 1, 3.0),
          (2, 1, 2.0), (2, 3, ~1.0),
          (3, 2, 4.0), (3, 3, 1.5),
          (4, 0, 1.0), (4, 3, 2.0),
          (5, 1, ~1.5), (5, 2, 2.0),
          (6, 0, 0.5), (6, 2, ~1.0), (6, 3, 1.0)
        ]
      }
      val bOver = T.fromList D.f64 ([7], [1.0, 2.0, ~1.0, 3.0, 0.5, ~2.0, 1.5])
      val BOver = T.fromList D.f64 ([7, 2], [
        1.0, 0.0, 2.0, 1.0, ~1.0, 2.0, 3.0, ~1.0, 0.5, 1.5, ~2.0, 0.5, 1.5, ~2.0
      ])
      val facOver = SQR.factorize (SQR.analyze SQR.defaultOptions aOver, aOver)
      val xOver = SQR.solve (facOver, bOver)
      val XOver = SQR.solveLeastSquares SQR.defaultOptions (aOver, BOver)
      val {solution = refLstsq, ...} = L.lstsq {rcond = NONE} (SM.toTensor aOver, bOver)

      (* Normal equation residual A^T (A x - b) = 0 *)
      val resOver = T.map2 D.f64 op - (SM.matVec (aOver, xOver), bOver)
      val normalRes = B.nrm2 (SM.matVecT (aOver, resOver))

      (* Q orthogonality and A P = Q R *)
      val eye7 = T.identity D.f64 7
      val qMat = SQR.applyQ (facOver, eye7)
      val qHq = SQR.applyQH (facOver, qMat)
      val rSp = SQR.rFactor facOver
      val qR = B.matmul (qMat, SM.toTensor rSp)
      val aPerm = SM.toTensor (SM.permute {rowPerm = NONE, colPerm = SOME (SQR.colPerm facOver)} aOver)

      (* Underdetermined 3x6 system *)
      val aUnder = SM.fromTriplets D.f64 {
        rows = 3, cols = 6,
        entries = [
          (0, 0, 1.0), (0, 2, 2.0), (0, 4, ~1.0),
          (1, 1, 3.0), (1, 2, ~1.0), (1, 5, 2.0),
          (2, 0, ~1.0), (2, 3, 4.0), (2, 5, 1.0)
        ]
      }
      val bUnder = T.fromList D.f64 ([3], [2.0, ~1.0, 3.0])
      val xUnder = SQR.solveMinNorm SQR.defaultOptions (aUnder, bUnder)
      val {solution = refMinNorm, ...} = L.lstsq {rcond = NONE} (SM.toTensor aUnder, bUnder)

      (* C128 overdetermined & underdetermined *)
      val cOver = SM.fromTriplets D.c128 {
        rows = 4, cols = 2,
        entries = [
          (0, 0, {re = 1.0, im = 1.0}), (0, 1, {re = 0.0, im = 2.0}),
          (1, 0, {re = 2.0, im = ~1.0}),
          (2, 1, {re = 1.5, im = 0.5}),
          (3, 0, {re = 0.5, im = 0.5}), (3, 1, {re = ~1.0, im = 1.0})
        ]
      }
      val bcOver = T.fromList D.c128 ([4], [
        {re = 1.0, im = 0.0}, {re = 2.0, im = 1.0}, {re = ~1.0, im = 2.0}, {re = 0.5, im = ~0.5}
      ])
      val xcOver = SQR.solveLeastSquares SQR.defaultOptions (cOver, bcOver)
      val {solution = refCOver, ...} = L.lstsq {rcond = NONE} (SM.toTensor cOver, bcOver)

      (* F32 & C64 *)
      val xF32 = SQR.solveLeastSquares SQR.defaultOptions (SM.cast D.f32 aOver, T.cast D.f32 bOver)
      val xC64 = SQR.solveLeastSquares SQR.defaultOptions (SM.cast D.c64 cOver, T.cast D.c64 bcOver)

      (* Rank-deficient detection with rankTol *)
      val rankDef = SM.fromTriplets D.f64 {
        rows = 4, cols = 3,
        entries = [
          (0, 0, 1.0), (0, 1, 2.0), (0, 2, 1.0),
          (1, 0, 2.0), (1, 1, 4.0), (1, 2, 0.0),
          (2, 0, ~1.0), (2, 1, ~2.0), (2, 2, 3.0),
          (3, 2, 2.0)
        ]
      }
      val facRankDef = SQR.factorize (
        SQR.analyze {ordering = SO.Colamd, rankTol = SOME 1.0e~10, limits = SLIM.default} rankDef,
        rankDef)
      val {v = nnzV, r = nnzR} = SQR.nnzFactor facRankDef

      (* Refactor *)
      val aOver2 = SM.scale (2.0, aOver)
      val xOver2 = SQR.solve (SQR.refactor (facOver, aOver2), bOver)
    in
      check ("QR overdetermined least-squares vs Lapack.lstsq & normal eqs",
        normalRes < 1.0e~12
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (xOver, refLstsq)
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
          (T.slice (XOver, [T.All, T.Idx 0]), refLstsq));
      check ("QR applyQ/applyQH orthogonality and A P = Q R",
        T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (qHq, eye7)
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (qR, aPerm));
      check ("QR underdetermined min-norm vs Lapack.lstsq",
        relBackwardF64 (aUnder, xUnder, bUnder) < 1.0e~12
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (xUnder, refMinNorm));
      check ("QR C128, F32, C64 & refactor",
        T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (xcOver, refCOver)
        andalso T.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (T.cast D.f64 xF32, refLstsq)
        andalso T.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (T.cast D.c128 xC64, refCOver)
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
          (xOver2, T.map D.f64 (fn v => 0.5 * v) xOver));
      check ("QR rankTol rank-deficient detection & nnzFactor",
        SQR.rank facRankDef = 2 andalso nnzV > 0 andalso nnzR > 0);
      expectSparseErr ("QR rank-deficient solve raises SingularMatrix", E.SingularMatrix,
        fn () => SQR.solve (facRankDef, T.ones D.f64 [4]))
    end

  fun testSparseDirectAndBackendHooks () =
    let
      val spd = makeGridSpd 3
      val indef = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 2.0), (0, 1, 1.0), (1, 0, 1.0), (1, 1, ~3.0), (2, 2, 1.0)]
      }
      val unsym = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 3.0), (0, 1, 2.0), (1, 1, 4.0), (1, 2, ~1.0), (2, 0, 1.0), (2, 2, 5.0)]
      }
      val rect = SM.fromTriplets D.f64 {
        rows = 4, cols = 2,
        entries = [(0, 0, 2.0), (1, 1, 3.0), (2, 0, 1.0), (2, 1, ~1.0), (3, 1, 1.5)]
      }
      val b9 = T.ones D.f64 [9]
      val b3 = T.fromList D.f64 ([3], [1.0, ~2.0, 3.0])
      val b4 = T.fromList D.f64 ([4], [1.0, 2.0, 0.5, ~1.0])
      val hpd = makeHpdC128 ()
      val bc4 = T.ones D.c128 [4]

      val xSpd = SD.solve SD.defaultOptions (spd, b9)
      val xIndef = SD.solve SD.defaultOptions (indef, b3)
      val xUnsym = SD.solve SD.defaultOptions (unsym, b3)
      val xRect = SD.solve SD.defaultOptions (rect, b4)
      val xHpd = SD.solve SD.defaultOptions (hpd, bc4)

      val {solution = refRect, ...} = L.lstsq {rcond = NONE} (SM.toTensor rect, b4)

      (* condest *)
      val sing = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 1.0), (1, 0, 1.0)]}
      val kSpd = SD.condest spd
      val kSing = SD.condest sing
      val kEmpty = SD.condest (SM.empty D.f64 (0, 0))

      (* SparseBackend 1-D F64 hooks & multi-RHS fallback *)
      val cholCalls = ref 0
      val luCalls = ref 0
      val qrCalls = ref 0
      val mock : SBK.backend = {
        name = "mock-direct",
        minNnz = 4,
        minFlops = IntInf.fromInt 1,
        spmvF64 = fn _ => NONE, spmmF64 = fn _ => NONE, spgemmF64 = fn _ => NONE,
        cholSolveF64 = fn (desc, _) =>
          (cholCalls := !cholCalls + 1;
           SOME (RealVector.tabulate (#nrows desc, fn _ => 111.0))),
        luSolveF64 = fn (desc, _) =>
          (luCalls := !luCalls + 1;
           SOME (RealVector.tabulate (#nrows desc, fn _ => 222.0))),
        qrSolveF64 = fn (desc, _) =>
          (qrCalls := !qrCalls + 1;
           SOME (RealVector.tabulate (#ncols desc, fn _ => 333.0))),
        eigshF64 = fn _ => NONE, eigsF64 = fn _ => NONE
      }
      fun withMethod m = {
        method = m, ordering = SO.Amd, btf = true, equilibrate = true,
        pivTol = 0.1, refineSteps = 1, limits = SLIM.default
      }
    in
      check ("SparseDirect Auto solves SPD, Indef, Unsym, Rect, HPD",
        relBackwardF64 (spd, xSpd, b9) < 1.0e~12
        andalso relBackwardF64 (indef, xIndef, b3) < 1.0e~12
        andalso relBackwardF64 (unsym, xUnsym, b3) < 1.0e~12
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (xRect, refRect)
        andalso relBackwardC128 (hpd, xHpd, bc4) < 1.0e~12);
      check ("SparseDirect condest SPD, singular (+Inf), empty (0.0)",
        kSpd >= 1.0 andalso Real.isFinite kSpd
        andalso not (Real.isFinite kSing) andalso kSing > 0.0
        andalso Real.== (kEmpty, 0.0));
      SBK.withBackend mock (fn () =>
        let
          val c1 = SD.solve (withMethod SD.Chol) (spd, b9)
          val l1 = SD.solve (withMethod SD.Lu) (unsym, b3)
          val q1 = SD.solve (withMethod SD.Qr) (rect, b4)
          val c2d = SD.solve (withMethod SD.Chol) (spd, T.ones D.f64 [9, 2])
        in
          check ("SparseDirect 1-D F64 invokes cholSolveF64/luSolveF64/qrSolveF64",
            !cholCalls = 1 andalso Real.== (T.get (c1, [0]), 111.0)
            andalso !luCalls = 1 andalso Real.== (T.get (l1, [0]), 222.0)
            andalso !qrCalls = 1 andalso Real.== (T.get (q1, [0]), 333.0));
          check ("SparseDirect 2-D multi-RHS falls back to pure-SML",
            !cholCalls = 1 andalso relBackwardF64 (spd, c2d, T.ones D.f64 [9, 2]) < 1.0e~12)
        end);
      check ("SparseBackend restored after SparseDirect test",
        #name (SBK.currentBackend ()) = #name SBK.pureBackend)
    end

  fun testDirectEdgeCasesAndRegressions () =
    let
      (* 1. 0x0 and 1x1 matrices across all 5 direct solver modules *)
      val e00 = SM.empty D.f64 (0, 0)
      val b0 = T.zeros D.f64 [0]
      val s11 = SM.fromTriplets D.f64 {rows = 1, cols = 1, entries = [(0, 0, 4.0)]}
      val b1 = T.fromList D.f64 ([1], [8.0])

      val xC0 = SC.solve SC.defaultOptions (e00, b0)
      val xL0 = SL.solve SL.defaultOptions (e00, b0)
      val xU0 = SLU.solve SLU.defaultOptions (e00, b0)
      val xQ0 = SQR.solveLeastSquares SQR.defaultOptions (e00, b0)
      val xQm0 = SQR.solveMinNorm SQR.defaultOptions (e00, b0)
      val xD0 = SD.solve SD.defaultOptions (e00, b0)

      val xC1 = SC.solve SC.defaultOptions (s11, b1)
      val xL1 = SL.solve SL.defaultOptions (s11, b1)
      val xU1 = SLU.solve SLU.defaultOptions (s11, b1)
      val xQ1 = SQR.solveLeastSquares SQR.defaultOptions (s11, b1)
      val xQm1 = SQR.solveMinNorm SQR.defaultOptions (s11, b1)
      val xD1 = SD.solve SD.defaultOptions (s11, b1)

      (* 2. Supernodal SparseChol cholUpdate & cholDowndate (81x81 F64 & C128) *)
      val grid81 = makeGridSpd 9
      val b81 = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [81] (Random.fromSeed 0w303))
      val w81 = T.fromList D.f64 ([81], List.tabulate (81, fn i => if i mod 4 = 0 then 0.3 else 0.0))
      val optsSup = {
        ordering = SO.Amd, supernodal = true, relaxMerge = 4,
        refineSteps = 1, limits = SLIM.default
      }
      val facSup81 = SC.factorize (SC.analyze optsSup grid81, grid81)
      val facSupUp = SC.cholUpdate (facSup81, w81)
      val xSupUp = SC.solveVec (facSupUp, b81)
      val wDotX = B.dot (w81, xSupUp)
      val axUp = T.map2 D.f64 op + (SM.matVec (grid81, xSupUp), T.map D.f64 (fn wi => wi * wDotX) w81)
      val resSupUp = B.nrm2 (T.map2 D.f64 op - (axUp, b81)) / (SM.normFro grid81 * B.nrm2 xSupUp + B.nrm2 b81)
      val facSupDn = SC.cholDowndate (facSupUp, w81)
      val xSupDn = SC.solveVec (facSupDn, b81)

      (* 3. Near-singular Chambers mixed stable cholDowndate (1 - ||L^-1 w||^2 = 1e-10) *)
      val aNear = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 4.0), (0, 1, 1.0), (1, 0, 1.0), (1, 1, 4.0), (1, 2, 1.0), (2, 1, 1.0), (2, 2, 4.0)]
      }
      val lNearDense = L.cholesky {uplo = L.Lower} (SM.toTensor aNear)
      val zNear = T.fromList D.f64 ([3, 1], [Math.sqrt (1.0 - 1.0e~10), 1.0e~7, 1.0e~7])
      val wNearCol = B.matmul (lNearDense, zNear)
      val wNear = T.reshape (wNearCol, [3])
      val aNearTarget = SM.fromTensor {tol = 0.0}
        (T.map2 D.f64 op - (SM.toTensor aNear, B.matmul (wNearCol, T.reshape (wNear, [1, 3]))))
      val b3Near = T.fromList D.f64 ([3], [1.0, ~2.0, 3.0])
      val facNear = SC.factorize (SC.analyze SC.defaultOptions aNear, aNear)
      val facNearDn = SC.cholDowndate (facNear, wNear)
      val xNearDn = SC.solveVec (facNearDn, b3Near)

      (* 4. Extreme-scale Chol update/downdate (no d*d + u*u overflow/underflow) *)
      val aHi = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 2.0e307), (1, 1, 2.0e307)]}
      val wHi = T.fromList D.f64 ([2], [1.4e154, 0.5e154])
      val facHi = SC.factorize (SC.analyze SC.defaultOptions aHi, aHi)
      val facHiUp = SC.cholUpdate (facHi, wHi)
      val facHiDn = SC.cholDowndate (facHiUp, wHi)
      val aLo = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 4.0e~300), (1, 1, 4.0e~300)]}
      val wLo = T.fromList D.f64 ([2], [1.0e~150, 0.5e~150])
      val facLo = SC.factorize (SC.analyze SC.defaultOptions aLo, aLo)
      val facLoUp = SC.cholUpdate (facLo, wLo)
      val facLoDn = SC.cholDowndate (facLoUp, wLo)

      (* 5. Small-scale non-symmetric matrix rejected by Chol & Ldlt *)
      val tinyUnsym = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 2.0e~15), (0, 1, 1.0e~15), (1, 1, 2.0e~15)]
      }

      (* 6. Extreme-scale LDLT Bunch-Kaufman (1e200 and 1e-200) + refineSteps = 2 *)
      val indefHi = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [
          (0, 0, 1.0e200), (0, 1, 1.0e201), (1, 0, 1.0e201),
          (1, 1, 1.0e200), (1, 2, 1.0e201), (2, 1, 1.0e201), (2, 2, 1.0e200)
        ]
      }
      val indefLo = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [
          (0, 0, 1.0e~200), (0, 1, 1.0e~199), (1, 0, 1.0e~199),
          (1, 1, 1.0e~200), (1, 2, 1.0e~199), (2, 1, 1.0e~199), (2, 2, 1.0e~200)
        ]
      }
      val optsLdltRef2 = {
        mode = SL.LdltIndefinite, ordering = SO.Natural,
        pivTol = #pivTol SL.defaultOptions, refineSteps = 2, limits = SLIM.default
      }
      val facLdltHi = SL.factorize (SL.analyze optsLdltRef2 indefHi, indefHi)
      val facLdltLo = SL.factorize (SL.analyze optsLdltRef2 indefLo, indefLo)
      val inHi = SL.inertia facLdltHi
      val inLo = SL.inertia facLdltLo
      val xLdltHi = SL.solveVec (facLdltHi, T.fromList D.f64 ([3], [1.1e201, 2.1e201, 1.1e201]))
      val xLdltLo = SL.solveVec (facLdltLo, T.fromList D.f64 ([3], [1.1e~199, 2.1e~199, 1.1e~199]))

      (* 7. Extreme-scale LU with equilibration + btf = false, pivTol = 0.0 *)
      val luExt = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 1.0e200), (0, 1, 1.0e199), (1, 0, 1.0e~201), (1, 1, 2.0e~200)]
      }
      val bLuExt = T.fromList D.f64 ([2], [1.1e200, 2.1e~200])
      val xLuExt = SLU.solve SLU.defaultOptions (luExt, bLuExt)

      (* 8. SparseQr: solveMinNorm with UserPerm of length n, underdetermined solve with gap pivot, C128 min-norm *)
      val aUnder36 = SM.fromTriplets D.f64 {
        rows = 3, cols = 6,
        entries = [
          (0, 0, 1.0), (0, 2, 2.0), (0, 4, ~1.0),
          (1, 1, 3.0), (1, 2, ~1.0), (1, 5, 2.0),
          (2, 0, ~1.0), (2, 3, 4.0), (2, 5, 1.0)
        ]
      }
      val bUnder3 = T.fromList D.f64 ([3], [2.0, ~1.0, 3.0])
      val optsQrUser = {
        ordering = SO.UserPerm (Vector.fromList [5, 4, 3, 2, 1, 0]),
        rankTol = NONE, limits = SLIM.default
      }
      val xMinUser = SQR.solveMinNorm optsQrUser (aUnder36, bUnder3)
      val {solution = refMin36, ...} = L.lstsq {rcond = NONE} (SM.toTensor aUnder36, bUnder3)

      val aGap = SM.fromTriplets D.f64 {
        rows = 2, cols = 3,
        entries = [(0, 0, 1.0), (0, 1, 2.0), (1, 2, 3.0)]
      }
      val bGap = T.fromList D.f64 ([2], [5.0, 9.0])
      val facGap = SQR.factorize (SQR.analyze {ordering = SO.Natural, rankTol = NONE, limits = SLIM.default} aGap, aGap)
      val xGap = SQR.solve (facGap, bGap)

      val cUnder = SM.fromTriplets D.c128 {
        rows = 2, cols = 4,
        entries = [
          (0, 0, {re = 1.0, im = 1.0}), (0, 2, {re = 2.0, im = ~1.0}),
          (1, 1, {re = 0.0, im = 3.0}), (1, 3, {re = ~1.0, im = 2.0})
        ]
      }
      val bcUnder = T.fromList D.c128 ([2], [{re = 1.0, im = 2.0}, {re = ~1.0, im = 1.0}])
      val xcMin = SQR.solveMinNorm SQR.defaultOptions (cUnder, bcUnder)
      val {solution = refCMin, ...} = L.lstsq {rcond = NONE} (SM.toTensor cUnder, bcUnder)

      (* 9. SparseDirect Auto Chol->Ldlt fallback (pure & with failing backend hook) + Auto underdetermined *)
      val symIndefPosDiag = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 1.0), (0, 1, 2.0), (1, 0, 2.0), (1, 1, 1.0)]
      }
      val b2Ind = T.fromList D.f64 ([2], [5.0, 4.0])
      val xAutoFallback = SD.solve SD.defaultOptions (symIndefPosDiag, b2Ind)
      val xAutoUnder = SD.solve SD.defaultOptions (aUnder36, bUnder3)

      val mockFailChol : SBK.backend = {
        name = "mock-npd-chol",
        minNnz = 1,
        minFlops = IntInf.fromInt 1,
        spmvF64 = fn _ => NONE, spmmF64 = fn _ => NONE, spgemmF64 = fn _ => NONE,
        cholSolveF64 = fn _ => E.fail (E.NotPositiveDefinite, "mock npd"),
        luSolveF64 = fn _ => NONE,
        qrSolveF64 = fn _ => NONE,
        eigshF64 = fn _ => NONE, eigsF64 = fn _ => NONE
      }
      val xAutoHookFallback = SBK.withBackend mockFailChol (fn () =>
        SD.solve SD.defaultOptions (symIndefPosDiag, b2Ind))

      (* 10. Invalid SparseLimits (zero bound) & Ldlt maxDim/maxNnz enforcement *)
      val zeroLim : SLIM.t = {
        maxDim = 100, maxNnz = 100, maxFactorNnz = 0,
        maxDenseBytes = IntInf.fromInt 1000, maxFormatBytes = IntInf.fromInt 1000,
        maxTensorRank = 8, maxBlockSize = 16
      }
      val tightDimLim : SLIM.t = {
        maxDim = 1, maxNnz = 100, maxFactorNnz = 100,
        maxDenseBytes = IntInf.fromInt 1000, maxFormatBytes = IntInf.fromInt 1000,
        maxTensorRank = 8, maxBlockSize = 16
      }
    in
      check ("0x0 and 1x1 solves across Chol, Ldlt, Lu, Qr, Direct",
        T.size xC0 = 0 andalso T.size xL0 = 0 andalso T.size xU0 = 0
        andalso T.size xQ0 = 0 andalso T.size xQm0 = 0 andalso T.size xD0 = 0
        andalso approx (1.0e~12, T.get (xC1, [0]), 2.0)
        andalso approx (1.0e~12, T.get (xL1, [0]), 2.0)
        andalso approx (1.0e~12, T.get (xU1, [0]), 2.0)
        andalso approx (1.0e~12, T.get (xQ1, [0]), 2.0)
        andalso approx (1.0e~12, T.get (xQm1, [0]), 2.0)
        andalso approx (1.0e~12, T.get (xD1, [0]), 2.0));
      check ("Supernodal 81x81 Chol cholUpdate & cholDowndate",
        resSupUp < 1.0e~11
        andalso relBackwardF64 (grid81, xSupDn, b81) < 1.0e~11);
      check ("Near-singular Chambers mixed cholDowndate accuracy",
        relBackwardF64 (aNearTarget, xNearDn, b3Near) < 1.0e~10);
      check ("Extreme-scale 1e154 / 1e-150 Chol update & downdate finite",
        Real.isFinite (SC.logdet facHiUp) andalso Real.isFinite (SC.logdet facHiDn)
        andalso Real.isFinite (SC.logdet facLoUp) andalso Real.isFinite (SC.logdet facLoDn));
      expectSparseErr ("Chol rejects small-scale non-symmetric matrix", E.NotSymmetric,
        fn () => SC.analyze SC.defaultOptions tinyUnsym);
      expectSparseErr ("Ldlt rejects small-scale non-symmetric matrix", E.NotSymmetric,
        fn () => SL.analyze SL.defaultOptions tinyUnsym);
      check ("Extreme-scale 1e200 / 1e-200 Ldlt Bunch-Kaufman inertia & solves",
        #pos inHi = 2 andalso #neg inHi = 1 andalso #zero inHi = 0
        andalso #pos inLo = 2 andalso #neg inLo = 1 andalso #zero inLo = 0
        andalso T.item (T.all {axes = NONE, keepdims = false} (T.isFinite xLdltHi))
        andalso T.item (T.all {axes = NONE, keepdims = false} (T.isFinite xLdltLo))
        andalso approx (1.0e~10, T.get (xLdltHi, [1]), 1.0)
        andalso approx (1.0e~10, T.get (xLdltLo, [1]), 1.0));
      check ("Extreme-scale LU equilibrated solve",
        approx (1.0e~11, T.get (xLuExt, [0]), 1.0)
        andalso approx (1.0e~11, T.get (xLuExt, [1]), 1.0));
      check ("QR solveMinNorm UserPerm, gap-pivot underdetermined solve, C128 min-norm",
        T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (xMinUser, refMin36)
        andalso relBackwardF64 (aGap, xGap, bGap) < 1.0e~12
        andalso T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (xcMin, refCMin));
      check ("SparseDirect Auto Chol->Ldlt fallback (pure & hook) + underdetermined",
        relBackwardF64 (symIndefPosDiag, xAutoFallback, b2Ind) < 1.0e~12
        andalso relBackwardF64 (symIndefPosDiag, xAutoHookFallback, b2Ind) < 1.0e~12
        andalso relBackwardF64 (aUnder36, xAutoUnder, bUnder3) < 1.0e~12);
      expectSparseErr ("Chol rejects invalid zero maxFactorNnz", E.InvalidOption,
        fn () => SC.analyze {ordering = SO.Amd, supernodal = true, relaxMerge = 4, refineSteps = 0, limits = zeroLim} s11);
      expectSparseErr ("Ldlt rejects invalid zero maxFactorNnz", E.InvalidOption,
        fn () => SL.analyze {mode = SL.LdltIndefinite, ordering = SO.Amd, pivTol = 0.5, refineSteps = 0, limits = zeroLim} s11);
      expectSparseErr ("Ldlt enforces maxDim LimitExceeded", E.LimitExceeded,
        fn () => SL.analyze {mode = SL.LdltIndefinite, ordering = SO.Amd, pivTol = 0.5, refineSteps = 0, limits = tightDimLim} symIndefPosDiag);
      expectSparseErr ("Lu rejects invalid zero maxFactorNnz", E.InvalidOption,
        fn () => SLU.analyze {ordering = SO.Colamd, btf = true, equilibrate = false, pivTol = 0.1, refineSteps = 0, limits = zeroLim} s11);
      expectSparseErr ("Qr rejects invalid zero maxFactorNnz", E.InvalidOption,
        fn () => SQR.analyze {ordering = SO.Colamd, rankTol = NONE, limits = zeroLim} s11);
      expectSparseErr ("Direct rejects invalid zero maxFactorNnz", E.InvalidOption,
        fn () => SD.factorize {method = SD.Auto, ordering = SO.Amd, btf = true, equilibrate = true, pivTol = 0.1, refineSteps = 0, limits = zeroLim} s11)
    end

  val tests =
    Test.describe "sparse/direct_solvers"
      [Test.it "sparse-chol" testSparseChol,
       Test.it "sparse-ldlt" testSparseLdlt,
       Test.it "sparse-lu" testSparseLu,
       Test.it "sparse-qr" testSparseQr,
       Test.it "sparse-direct-and-backend-hooks" testSparseDirectAndBackendHooks,
       Test.it "direct-edge-cases-and-regressions" testDirectEdgeCasesAndRegressions]
end

structure SparseDirectSolversTestsMain =
  Main (struct val name = "sparse/direct_solvers" val tests = SparseDirectSolversTests.tests end)
val () = SparseDirectSolversTestsMain.main ()
