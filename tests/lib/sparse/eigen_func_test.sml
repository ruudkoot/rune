(* libraries: test/unit random rational tensor sparse *)
(* Black-box acceptance tests for SparseEigen (eigsh TRLan across all 5 which_sym
   & 4 gen_mode variants, lobpcg with AMG preconditioner, eigs Stewart Krylov-Schur
   across all 6 which_gen + real/complex shift-invert, svds/svdsRandomized,
   power/inverse/subspaceIteration, SparseBackend hooks) and SparseFunc (expmv,
   expmvOp, expmvMulti, expmvGrid, and Krylov action Exp/Phi/Sqrt/CosSqrt/
   SincSqrt/Custom). *)
structure SparseEigenFuncTests =
struct
  structure E = SparseError
  structure SBK = SparseBackend
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure L = Lapack
  structure SM = SparseMat
  structure LO = LinearOp
  structure SP = SparsePrecond
  structure SE = SparseEigen
  structure SF = SparseFunc

  val check = Expect.that

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.Error {code, ...} => code = expected | _ => false,
      f)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun c128Approx (eps : real, a : D.complex128, b : D.complex128) : bool =
    approx (eps, #re a, #re b) andalso approx (eps, #im a, #im b)

  fun sortAsc (xs : real list) : real list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun sortDesc (xs : real list) : real list = List.rev (sortAsc xs)

  fun setContainsApprox (eps : real, target : real list, actual : real list) : bool =
    List.all (fn x => List.exists (fn y => approx (eps, x, y)) target) actual

  fun c128SetContainsApprox (eps : real, target : D.complex128 list, actual : D.complex128 list) : bool =
    List.all (fn x => List.exists (fn y => c128Approx (eps, x, y)) target) actual

  fun maxReal (xs : real list) : real =
    List.foldl Real.max 0.0 xs

  (* Symmetric 16x16 tridiagonal + next-nearest-neighbor matrix *)
  fun makeSymMat (n : int) : SM.f64 =
    let
      val entries = ref ([] : (int * int * real) list)
      fun lp i =
        if i >= n then ()
        else
          (entries := (i, i, 4.0 + 0.3 * Real.fromInt i) :: !entries;
           if i + 1 < n then
             entries := (i, i + 1, ~1.0) :: (i + 1, i, ~1.0) :: !entries
           else ();
           if i + 2 < n then
             entries := (i, i + 2, 0.25) :: (i + 2, i, 0.25) :: !entries
           else ();
           lp (i + 1))
    in
      lp 0;
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  fun makeSpdMass (n : int) : SM.f64 =
    let
      val entries = ref ([] : (int * int * real) list)
      fun lp i =
        if i >= n then ()
        else
          (entries := (i, i, 2.5) :: !entries;
           if i + 1 < n then
             entries := (i, i + 1, 0.4) :: (i + 1, i, 0.4) :: !entries
           else ();
           lp (i + 1))
    in
      lp 0;
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  fun makeHpdC128 (n : int) : SM.c128 =
    let
      val entries = ref ([] : (int * int * D.complex128) list)
      fun lp i =
        if i >= n then ()
        else
          (entries := (i, i, {re = 5.0 + 0.2 * Real.fromInt i, im = 0.0}) :: !entries;
           if i + 1 < n then
             entries := (i, i + 1, {re = ~0.6, im = 0.8}) :: (i + 1, i, {re = ~0.6, im = ~0.8}) :: !entries
           else ();
           lp (i + 1))
    in
      lp 0;
      SM.fromTriplets D.c128 {rows = n, cols = n, entries = !entries}
    end

  fun makeNonsymReal (n : int) : SM.f64 =
    let
      val entries = ref ([] : (int * int * real) list)
      fun lp i =
        if i >= n then ()
        else
          (entries := (i, i, 3.0 + 0.25 * Real.fromInt i) :: !entries;
           if i + 1 < n then
             entries := (i, i + 1, 1.8) :: (i + 1, i, ~1.4) :: !entries
           else ();
           if i + 3 < n then
             entries := (i, i + 3, 0.5) :: !entries
           else ();
           lp (i + 1))
    in
      lp 0;
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  fun checkSymResidualsF64 (a : SM.f64, bOpt : SM.f64 option, res : real SE.eigsh_result, tol : real) : bool =
    let
      val k = T.dim (#values res, 0)
      val vecs = #vectors res
      val bMat = case bOpt of NONE => SM.eye D.f64 (SM.rows a) | SOME b => b
      fun checkCol j =
        let
          val lam = T.get (#values res, [j])
          val v = T.slice (vecs, [T.All, T.Idx j])
          val av = SM.matVec (a, v)
          val bv = SM.matVec (bMat, v)
          val diff = T.map2 D.f64 (fn (u, w) => u - lam * w) (av, bv)
        in
          B.nrm2 diff <= tol * (1.0 + Real.abs lam)
          andalso approx (1.0e~10, B.nrm2 v, 1.0)
        end
      val vtBv = B.matmul (T.transpose vecs, SM.matMulDense (bMat, vecs))
      val bOrthoOk =
        List.all (fn x => x) (List.tabulate (k, fn i =>
          List.all (fn x => x) (List.tabulate (k, fn j =>
            if i = j then T.get (vtBv, [i, j]) > 0.0
            else Real.abs (T.get (vtBv, [i, j])) < 1.0e~6))))
    in
      #converged res
      andalso #nconv res >= k
      andalso List.all (fn x => x) (List.tabulate (k, checkCol))
      andalso bOrthoOk
    end

  fun testEigshAndLobpcg () =
    let
      val a = makeSymMat 16
      val b = makeSpdMass 16
      val refVals = T.toList (L.eigvalsh {uplo = L.Lower} (SM.toTensor a))
      val refGenVals = T.toList (#values (L.eighGen {uplo = L.Lower, itype = L.AxEqLambdaBx} (SM.toTensor a, SM.toTensor b)))
      val k = 3

      fun mkOpts (w, m) : SE.eigsh_options = {
        k = k, which = w, tol = 1.0e~9, maxIter = 300,
        ncv = SOME 10, mode = m, seed = 0w123
      }
      val rLm = SE.eigsh (mkOpts (SE.LargestMag, SE.ModeRegular)) {a = a, b = NONE}
      val rSm = SE.eigsh (mkOpts (SE.SmallestMag, SE.ModeRegular)) {a = a, b = NONE}
      val rLa = SE.eigsh (mkOpts (SE.LargestAlg, SE.ModeRegular)) {a = a, b = NONE}
      val rSa = SE.eigsh (mkOpts (SE.SmallestAlg, SE.ModeRegular)) {a = a, b = NONE}
      val rBe = SE.eigsh (mkOpts (SE.BothEnds, SE.ModeRegular)) {a = a, b = NONE}
      val rOp = SE.eigshOp (mkOpts (SE.LargestAlg, SE.ModeRegular)) {a = LO.fromSparse a, bOp = NONE}

      (* Generalized modes *)
      val rGenReg = SE.eigsh (mkOpts (SE.LargestAlg, SE.ModeRegular)) {a = a, b = SOME b}
      val sigma = 2.0
      val rGenSi = SE.eigsh (mkOpts (SE.LargestMag, SE.ModeShiftInvert sigma)) {a = a, b = SOME b}
      val rGenBuck = SE.eigsh (mkOpts (SE.LargestMag, SE.ModeBuckling sigma)) {a = a, b = SOME b}
      val rGenCay = SE.eigsh (mkOpts (SE.LargestMag, SE.ModeCayley sigma)) {a = a, b = SOME b}

      (* Complex HPD eigsh *)
      val hc = makeHpdC128 10
      val refC = T.toList (L.eigvalsh {uplo = L.Lower} (SM.toTensor hc))
      val rC = SE.eigsh {
        k = 2, which = SE.SmallestAlg, tol = 1.0e~8, maxIter = 200,
        ncv = SOME 7, mode = SE.ModeRegular, seed = 0w456
      } {a = hc, b = NONE}

      (* LOBPCG with AMG preconditioner *)
      val pc = SP.build (SP.PrecondAmg SP.defaultAmgOptions) a
      val lobSm = SE.lobpcg {k = 3, largest = false, tol = 1.0e~7, maxIter = 150, seed = 0w77}
        {a = LO.fromSparse a, b = SOME (LO.fromSparse b), precond = SOME pc, x0 = NONE}
      val lobLg = SE.lobpcg {k = 3, largest = true, tol = 1.0e~7, maxIter = 150, seed = 0w88}
        {a = LO.fromSparse a, b = NONE, precond = NONE, x0 = NONE}

      val sortedRefAsc = sortAsc refVals
      val top3 = List.take (List.rev sortedRefAsc, 3)
      val bot3 = List.take (sortedRefAsc, 3)
      val genTop3 = List.take (List.rev (sortAsc refGenVals), 3)
      val closestToSigma =
        let
          fun cmp ((d1, _), (d2, _)) = d1 <= d2
          fun ins (p, []) = [p]
            | ins (p, q :: qs) = if cmp (p, q) then p :: q :: qs else q :: ins (p, qs)
          val paired = List.map (fn v => (Real.abs (v - sigma), v)) refGenVals
          val sorted = List.foldl ins [] paired
        in
          List.map #2 (List.take (sorted, 3))
        end
    in
      check ("eigsh LargestMag/LargestAlg match top3",
        checkSymResidualsF64 (a, NONE, rLm, 1.0e~7)
        andalso checkSymResidualsF64 (a, NONE, rLa, 1.0e~7)
        andalso setContainsApprox (1.0e~6, top3, T.toList (#values rLa)));
      check ("eigsh SmallestMag/SmallestAlg match bot3",
        checkSymResidualsF64 (a, NONE, rSm, 1.0e~7)
        andalso checkSymResidualsF64 (a, NONE, rSa, 1.0e~7)
        andalso setContainsApprox (1.0e~6, bot3, T.toList (#values rSa)));
      check ("eigsh BothEnds & eigshOp",
        checkSymResidualsF64 (a, NONE, rBe, 1.0e~7)
        andalso checkSymResidualsF64 (a, NONE, rOp, 1.0e~7)
        andalso setContainsApprox (1.0e~6, refVals, T.toList (#values rBe)));
      check ("eigsh generalized ModeRegular",
        checkSymResidualsF64 (a, SOME b, rGenReg, 1.0e~6)
        andalso setContainsApprox (1.0e~5, genTop3, T.toList (#values rGenReg)));
      check ("eigsh generalized ModeShiftInvert",
        checkSymResidualsF64 (a, SOME b, rGenSi, 1.0e~6)
        andalso setContainsApprox (1.0e~5, closestToSigma, T.toList (#values rGenSi)));
      check ("eigsh generalized ModeBuckling",
        checkSymResidualsF64 (a, SOME b, rGenBuck, 1.0e~5)
        andalso setContainsApprox (1.0e~4, refGenVals, T.toList (#values rGenBuck)));
      check ("eigsh generalized ModeCayley",
        checkSymResidualsF64 (a, SOME b, rGenCay, 1.0e~5)
        andalso setContainsApprox (1.0e~4, refGenVals, T.toList (#values rGenCay)));
      check ("eigsh C128 HPD matches Lapack.eigvalsh",
        #converged rC
        andalso setContainsApprox (1.0e~5, List.take (sortAsc refC, 2), T.toList (#values rC)));
      check ("lobpcg generalized (AMG precond)",
        checkSymResidualsF64 (a, SOME b, lobSm, 1.0e~5)
        andalso setContainsApprox (1.0e~4, List.take (sortAsc refGenVals, 3), T.toList (#values lobSm)));
      check ("lobpcg standard largest",
        checkSymResidualsF64 (a, NONE, lobLg, 1.0e~5)
        andalso setContainsApprox (1.0e~4, top3, T.toList (#values lobLg)))
    end

  fun testEigsKrylovSchur () =
    let
      val a = makeNonsymReal 14
      val refVals = T.toList (L.eigvals (SM.toTensor a))
      val aC = SM.cast D.c128 a
      fun mkOpts (w, sigOpt) : SE.eigs_options = {
        k = 3, which = w, tol = 1.0e~8, maxIter = 400,
        ncv = SOME 10, sigma = sigOpt, seed = 0w321
      }
      fun checkEigsRes (mat : SM.c128, res : 'a SE.eigs_result, expectedPool : D.complex128 list) : bool =
        let
          val k = T.dim (#values res, 0)
          fun resOk j =
            let
              val lam = T.get (#values res, [j])
              val v = T.slice (#vectors res, [T.All, T.Idx j])
              val av = SM.matVec (mat, v)
              val lv = T.map D.c128 (fn x => {
                re = #re lam * #re x - #im lam * #im x,
                im = #re lam * #im x + #im lam * #re x
              }) v
              val diff = T.map2 D.c128 (fn (u, w) => {re = #re u - #re w, im = #im u - #im w}) (av, lv)
            in
              B.nrm2 diff <= 1.0e~6 * (1.0 + Math.sqrt (#re lam * #re lam + #im lam * #im lam))
            end
        in
          #converged res
          andalso List.all (fn x => x) (List.tabulate (k, resOk))
          andalso c128SetContainsApprox (1.0e~5, expectedPool, T.toList (#values res))
        end

      val rLM = SE.eigs (mkOpts (SE.LM, NONE)) {a = a, b = NONE}
      val rSM = SE.eigs (mkOpts (SE.SM, NONE)) {a = a, b = NONE}
      val rLR = SE.eigs (mkOpts (SE.LR, NONE)) {a = a, b = NONE}
      val rSR = SE.eigs (mkOpts (SE.SR, NONE)) {a = a, b = NONE}
      val rLI = SE.eigs (mkOpts (SE.LI, NONE)) {a = a, b = NONE}
      val rSI = SE.eigs (mkOpts (SE.SI, NONE)) {a = a, b = NONE}
      val rComplexShift = SE.eigs (mkOpts (SE.LM, SOME {re = 4.5, im = 1.2})) {a = a, b = NONE}
      val rOp = SE.eigsOp (mkOpts (SE.LM, NONE)) {a = LO.fromSparse a}

      (* General C128 *)
      val cGen = SM.fromTriplets D.c128 {
        rows = 8, cols = 8,
        entries = List.concat (List.tabulate (8, fn i =>
          let
            val d = (i, i, {re = 2.0 + Real.fromInt i, im = 0.5 * Real.fromInt i})
            val sup = if i + 1 < 8 then [(i, i + 1, {re = 1.0, im = ~0.5})] else []
            val sub = if i + 1 < 8 then [(i + 1, i, {re = ~0.7, im = 0.3})] else []
          in
            d :: (sup @ sub)
          end))
      }
      val refCVals = T.toList (L.eigvalsComplex (SM.toTensor cGen))
      val rC = SE.eigs {
        k = 2, which = SE.LM, tol = 1.0e~8, maxIter = 300,
        ncv = SOME 6, sigma = NONE, seed = 0w654
      } {a = cGen, b = NONE}

      (* Gate 2 regressions:
         (a) eigsOp with complex sigma on F64 & C128
         (b) 24x24 real matrix with conjugate pairs and tight ncv = SOME 6 (k = 5) *)
      val rOpCShift = SE.eigsOp (mkOpts (SE.LM, SOME {re = 4.5, im = 1.2})) {a = LO.fromSparse a}
      val rCOpCShift = SE.eigsOp {
        k = 2, which = SE.LM, tol = 1.0e~8, maxIter = 300,
        ncv = SOME 6, sigma = SOME {re = 4.0, im = 1.0}, seed = 0w654
      } {a = LO.fromSparse cGen}

      (* 24x24 real matrix with genuine conjugate pairs and spectral gap after top 5 eigenvalues *)
      val a24 = SM.fromTriplets D.f64 {
        rows = 24, cols = 24,
        entries =
          [(0, 0, 25.0), (0, 1, 3.0), (1, 0, ~3.0), (1, 1, 25.0),
           (2, 2, 18.0), (2, 3, 2.0), (3, 2, ~2.0), (3, 3, 18.0),
           (4, 4, 12.0), (4, 5, 0.5)]
          @ List.concat (List.tabulate (19, fn k =>
              let val i = k + 5
              in
                (i, i, 1.0 + 0.1 * Real.fromInt k)
                :: (if i + 1 < 24 then [(i, i + 1, 0.3), (i + 1, i, ~0.3)] else [])
              end))
      }
      val ref24 = T.toList (L.eigvals (SM.toTensor a24))
      val rTight24 = SE.eigs {
        k = 5, which = SE.LM, tol = 1.0e~7, maxIter = 500,
        ncv = SOME 6, sigma = NONE, seed = 0w987
      } {a = a24, b = NONE}
      val rConv24 = SE.eigs {
        k = 5, which = SE.LM, tol = 1.0e~7, maxIter = 500,
        ncv = SOME 8, sigma = NONE, seed = 0w987
      } {a = a24, b = NONE}
      val tightVals = T.toList (#values rTight24)
      val tightRes = T.toList (#residuals rTight24)
    in
      check ("eigs LM/SM/LR/SR/LI/SI vs Lapack.eigvals",
        checkEigsRes (aC, rLM, refVals)
        andalso checkEigsRes (aC, rSM, refVals)
        andalso checkEigsRes (aC, rLR, refVals)
        andalso checkEigsRes (aC, rSR, refVals)
        andalso checkEigsRes (aC, rLI, refVals)
        andalso checkEigsRes (aC, rSI, refVals));
      check ("eigs real matrix with complex shift sigma",
        checkEigsRes (aC, rComplexShift, refVals));
      check ("eigsOp matrix-free",
        checkEigsRes (aC, rOp, refVals));
      check ("eigs C128 vs Lapack.eigvalsComplex",
        checkEigsRes (cGen, rC, refCVals));
      check ("Gate 2: eigsOp with complex sigma on F64 & C128",
        checkEigsRes (aC, rOpCShift, refVals)
        andalso checkEigsRes (cGen, rCOpCShift, refCVals));
      check ("Gate 2: eigs 24x24 real matrix conjugate pairs with tight ncv=6, k=5",
        T.shape (#values rTight24) = [5]
        andalso T.shape (#vectors rTight24) = [24, 5]
        andalso #nconv rTight24 >= 4
        andalso List.all (fn {re, im} => Real.isFinite re andalso Real.isFinite im) tightVals
        andalso List.all Real.isFinite tightRes
        andalso c128SetContainsApprox (1.0e~5, ref24, List.take (tightVals, 4))
        andalso checkEigsRes (SM.cast D.c128 a24, rConv24, ref24))
    end

  fun testSvdsBasicSpectralAndHooks () =
    let
      val rect = SM.fromTriplets D.f64 {
        rows = 10, cols = 7,
        entries = List.concat (List.tabulate (7, fn j =>
          [(j, j, 2.0 + Real.fromInt j),
           (j + 1, j, ~0.75),
           (j + 2, j, 0.4)]))
      }
      val refS = T.toList (L.svdvals (SM.toTensor rect)) (* descending *)
      val rLg = SE.svds {k = 3, which = SE.SvdLargest, tol = 1.0e~9, maxIter = 300, ncv = SOME 6, seed = 0w11} rect
      val rSm = SE.svds {k = 3, which = SE.SvdSmallest, tol = 1.0e~8, maxIter = 300, ncv = SOME 6, seed = 0w22} rect
      val rOp = SE.svdsOp {k = 3, which = SE.SvdLargest, tol = 1.0e~9, maxIter = 300, ncv = SOME 6, seed = 0w11}
        (LO.fromSparse rect)
      val rRand = SE.svdsRandomized {k = 3, oversampling = 4, nPowerIter = 3, seed = 0w33} rect

      val sym = makeSymMat 10
      val refSym = sortDesc (T.toList (L.eigvalsh {uplo = L.Lower} (SM.toTensor sym)))
      val pwr = SE.powerIteration {tol = 1.0e~9, maxIter = 300, seed = 0w44} (LO.fromSparse sym)
      val invI = SE.inverseIteration {shift = 5.0, tol = 1.0e~9, maxIter = 100, seed = 0w55} sym
      val subI = SE.subspaceIteration {k = 3, tol = 1.0e~7, maxIter = 200, seed = 0w66} (LO.fromSparse sym)

      (* SparseBackend eigshF64 / eigsF64 hooks *)
      val eigshCalls = ref 0
      val eigsCalls = ref 0
      val mock : SBK.backend = {
        name = "mock-eigen",
        minNnz = 5,
        minFlops = IntInf.fromInt 1,
        spmvF64 = fn _ => NONE, spmmF64 = fn _ => NONE, spgemmF64 = fn _ => NONE,
        cholSolveF64 = fn _ => NONE, luSolveF64 = fn _ => NONE, qrSolveF64 = fn _ => NONE,
        eigshF64 = fn {mat, k, ...} =>
          (eigshCalls := !eigshCalls + 1;
           SOME {
             values = RealVector.tabulate (k, fn _ => 77.0),
             vectors = T.zeros D.f64 [#nrows mat, k]
           }),
        eigsF64 = fn {mat, k, ...} =>
          (eigsCalls := !eigsCalls + 1;
           SOME {
             values = T.full D.c128 ([k], {re = 88.0, im = 0.0}),
             vectors = T.zeros D.c128 [#nrows mat, k]
           })
      }
    in
      check ("svds SvdLargest & svdsOp match top-3 Lapack.svdvals",
        #converged rLg
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false}
          (#s rLg, T.fromList D.f64 ([3], List.take (refS, 3)))
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#s rOp, #s rLg)
        andalso T.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false}
          (B.matmul (T.transpose (#u rLg), #u rLg), T.identity D.f64 3)
        andalso T.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false}
          (B.matmul (#vh rLg, T.transpose (#vh rLg)), T.identity D.f64 3));
      check ("svds SvdSmallest matches bottom-3 Lapack.svdvals ascending",
        #converged rSm
        andalso T.allClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false}
          (#s rSm, T.fromList D.f64 ([3], List.take (List.rev refS, 3))));
      check ("svdsRandomized approximates top-3 singular values",
        T.allClose {rtol = 1.0e~2, atol = 1.0e~2, equalNan = false}
          (#s rRand, T.fromList D.f64 ([3], List.take (refS, 3))));
      check ("powerIteration, inverseIteration, subspaceIteration",
        #converged pwr andalso approx (1.0e~7, #value pwr, List.hd refSym)
        andalso #converged invI andalso setContainsApprox (1.0e~6, refSym, [#value invI])
        andalso #converged subI andalso setContainsApprox (1.0e~5, List.take (refSym, 3), T.toList (#values subI)));
      SBK.withBackend mock (fn () =>
        let
          val eh = SE.eigsh {
            k = 2, which = SE.LargestMag, tol = 1.0e~6, maxIter = 50,
            ncv = NONE, mode = SE.ModeRegular, seed = 0w1
          } {a = sym, b = NONE}
          val eg = SE.eigs {
            k = 2, which = SE.LM, tol = 1.0e~6, maxIter = 50,
            ncv = NONE, sigma = NONE, seed = 0w1
          } {a = sym, b = NONE}
        in
          check ("SparseBackend eigshF64 & eigsF64 hooks invoked",
            !eigshCalls = 1 andalso Real.== (T.get (#values eh, [0]), 77.0)
            andalso !eigsCalls = 1 andalso approx (1.0e~12, #re (T.get (#values eg, [0])), 88.0))
        end);
      check ("SparseBackend restored after eigen hooks",
        #name (SBK.currentBackend ()) = #name SBK.pureBackend)
    end

  fun testSparseFuncExpmvAndAction () =
    let
      val a = makeNonsymReal 8
      val dA = SM.toTensor a
      val v = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [8] (Random.fromSeed 0w901))
      val B = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [8, 3] (Random.fromSeed 0w902))
      val t = 0.75

      val refExpmV = B.gemv {
        trans = B.NoTrans, alpha = 1.0,
        a = L.expm (T.map D.f64 (fn x => t * x) dA),
        x = v, beta = 0.0, y = NONE
      }
      val refExpmB = B.matmul (L.expm (T.map D.f64 (fn x => t * x) dA), B)

      val yShift = SF.expmv SF.defaultExpmvOptions {a = a, t = t, v = v}
      val yNoShift = SF.expmv {tol = 1.0e~12, traceShift = false, seed = 0w1} {a = a, t = t, v = v}
      val yOp = SF.expmvOp SF.defaultExpmvOptions {a = LO.fromSparse a, trace = SOME (SM.trace a), t = t, v = v}
      val yMulti = SF.expmvMulti SF.defaultExpmvOptions {a = a, t = t, b = B}
      val yGrid = SF.expmvGrid SF.defaultExpmvOptions {a = a, t0 = 0.0, t1 = t, numSteps = 4, v = v}

      (* Skew-Hermitian -i * H unitarity preservation *)
      val h = makeHpdC128 8
      val negIH = SM.scale ({re = 0.0, im = ~1.0}, h)
      val vc = T.tabulate D.c128 ([8], fn [i] =>
        {re = Real.fromInt (i + 1), im = ~0.5 * Real.fromInt i} | _ => {re = 0.0, im = 0.0})
      val ySkew = SF.expmv SF.defaultExpmvOptions {a = negIH, t = 1.2, v = vc}
      val normIn = B.nrm2 vc
      val normOut = B.nrm2 ySkew

      (* Krylov action: Exp, Phi 1, Sqrt, CosSqrt, SincSqrt, Custom on SPD matrix *)
      val spd = makeSymMat 8
      val dSpd = SM.toTensor spd
      val {values = eigV, vectors = eigQ} = L.eigh {uplo = L.Lower} dSpd
      val qTv = B.gemv {trans = B.Trans, alpha = 1.0, a = eigQ, x = v, beta = 0.0, y = NONE}
      fun spectralRef (fnScalar : real -> real) : T.f64 =
        let
          val scaled = T.tabulate D.f64 ([8], fn [i] =>
            fnScalar (T.get (eigV, [i])) * T.get (qTv, [i]) | _ => 0.0)
        in
          B.gemv {trans = B.NoTrans, alpha = 1.0, a = eigQ, x = scaled, beta = 0.0, y = NONE}
        end

      val actExp = SF.action SF.defaultActionOptions {a = LO.fromSparse a, func = SF.Exp, t = t, v = v}
      val actPhi1 = SF.action SF.defaultActionOptions {a = LO.fromSparse spd, func = SF.Phi 1, t = t, v = v}
      val actSqrt = SF.action SF.defaultActionOptions {a = LO.fromSparse spd, func = SF.Sqrt, t = t, v = v}
      val actCos = SF.action SF.defaultActionOptions {a = LO.fromSparse spd, func = SF.CosSqrt, t = t, v = v}
      val actSinc = SF.action SF.defaultActionOptions {a = LO.fromSparse spd, func = SF.SincSqrt, t = t, v = v}
      val actCustom = SF.action SF.defaultActionOptions {
        a = LO.fromSparse a, func = SF.Custom L.expm, t = t, v = v
      }

      val refPhi1 = spectralRef (fn lam => (Math.exp (t * lam) - 1.0) / (t * lam))
      val refSqrt = spectralRef (fn lam => Math.sqrt (t * lam))
      val refCos = spectralRef (fn lam => Math.cos (t * Math.sqrt lam))
      val refSinc = spectralRef (fn lam => let val x = t * Math.sqrt lam in Math.sin x / x end)

      (* F32 & C64 spot checks *)
      val yF32 = SF.expmv {tol = 1.0e~5, traceShift = true, seed = 0w2}
        {a = SM.cast D.f32 a, t = t, v = T.cast D.f32 v}
      val yC64 = SF.expmv {tol = 1.0e~5, traceShift = true, seed = 0w3}
        {a = SM.cast D.c64 negIH, t = 1.2, v = T.cast D.c64 vc}
    in
      check ("expmv (traceShift true/false), expmvOp, expmvMulti, expmvGrid vs Lapack.expm",
        T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (yShift, refExpmV)
        andalso T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (yNoShift, refExpmV)
        andalso T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (yOp, refExpmV)
        andalso T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (yMulti, refExpmB)
        andalso List.length yGrid = 4
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (List.hd yGrid, v)
        andalso T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (List.last yGrid, refExpmV));
      check ("skew-Hermitian -iH preserves L2 norm",
        approx (1.0e~10, normOut, normIn));
      check ("action Exp, Phi 1, Sqrt, CosSqrt, SincSqrt, Custom",
        #converged actExp andalso T.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (#result actExp, refExpmV)
        andalso #converged actPhi1 andalso T.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (#result actPhi1, refPhi1)
        andalso #converged actSqrt andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#result actSqrt, refSqrt)
        andalso #converged actCos andalso T.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (#result actCos, refCos)
        andalso #converged actSinc andalso T.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (#result actSinc, refSinc)
        andalso #converged actCustom andalso T.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (#result actCustom, refExpmV));
      check ("F32 & C64 expmv",
        T.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (T.cast D.f64 yF32, refExpmV)
        andalso approx (1.0e~4, B.nrm2 (T.cast D.c128 yC64), normIn))
    end

  fun testEigenFuncErrorGuards () =
    let
      val nanMat = SM.fromTriplets D.f64 {rows = 3, cols = 3, entries = [(0, 0, 0.0 / 0.0), (1, 1, 1.0), (2, 2, 1.0)]}
      val rect = SM.fromTriplets D.f64 {rows = 3, cols = 4, entries = [(0, 0, 1.0)]}
      val unsym = makeNonsymReal 4
      val mI64 = SM.fromTriplets D.i64 {rows = 3, cols = 3, entries = [(0, 0, Int64.fromInt 1)]}
      val sym = makeSymMat 4
    in
      expectSparseErr ("eigsh rejects NaN matrix", E.NonFiniteInput,
        fn () => SE.eigsh {
          k = 1, which = SE.LargestMag, tol = 1.0e~6, maxIter = 50,
          ncv = NONE, mode = SE.ModeRegular, seed = 0w1
        } {a = nanMat, b = NONE});
      expectSparseErr ("eigsh rejects unsymmetric matrix", E.NotSymmetric,
        fn () => SE.eigsh {
          k = 1, which = SE.LargestMag, tol = 1.0e~6, maxIter = 50,
          ncv = NONE, mode = SE.ModeRegular, seed = 0w1
        } {a = unsym, b = NONE});
      expectSparseErr ("eigsh rejects rectangular", E.NotSquare,
        fn () => SE.eigsh {
          k = 1, which = SE.LargestMag, tol = 1.0e~6, maxIter = 50,
          ncv = NONE, mode = SE.ModeRegular, seed = 0w1
        } {a = rect, b = NONE});
      expectSparseErr ("svds rejects I64 dtype", E.InvalidDtype,
        fn () => SE.svds {
          k = 1, which = SE.SvdLargest, tol = 1.0e~6, maxIter = 50, ncv = NONE, seed = 0w1
        } mI64);
      expectSparseErr ("expmv rejects DimensionMismatch", E.DimensionMismatch,
        fn () => SF.expmv SF.defaultExpmvOptions {a = sym, t = 1.0, v = T.ones D.f64 [3]});
      expectSparseErr ("expmv rejects NaN v", E.NonFiniteInput,
        fn () => SF.expmv SF.defaultExpmvOptions {a = sym, t = 1.0, v = T.fromList D.f64 ([4], [0.0 / 0.0, 1.0, 1.0, 1.0])})
    end

  fun testAuditRegressions () =
    let
      val sym8 = makeSymMat 8
      val refSym8 = sortAsc (T.toList (L.eigvalsh {uplo = L.Lower} (SM.toTensor sym8)))

      (* 1. LOBPCG on F32 (regression for DT.unpackExn crash) *)
      val sym8F32 = SM.cast D.f32 sym8
      val lobF32 = SE.lobpcg {k = 2, largest = false, tol = 1.0e~4, maxIter = 150, seed = 0w19}
        {a = LO.fromSparse sym8F32, b = NONE, precond = NONE, x0 = NONE}

      (* 2. Generalized LOBPCG residual normalization with B = 100 * I *)
      val bScale100 = SM.scale (100.0, SM.eye D.f64 8)
      val lobB100 = SE.lobpcg {k = 2, largest = false, tol = 1.0e~8, maxIter = 200, seed = 0w23}
        {a = LO.fromSparse sym8, b = SOME (LO.fromSparse bScale100), precond = NONE, x0 = NONE}
      val lobB100ResMatch =
        List.all (fn x => x) (List.tabulate (2, fn j =>
          let
            val lam = T.get (#values lobB100, [j])
            val reported = T.get (#residuals lobB100, [j])
            val v = T.slice (#vectors lobB100, [T.All, T.Idx j])
            val av = SM.matVec (sym8, v)
            val bv = SM.matVec (bScale100, v)
            val trueRes = B.nrm2 (T.map2 D.f64 (fn (u, w) => u - lam * w) (av, bv))
          in
            approx (1.0e~9 * Real.max (1.0, trueRes) + 1.0e~12, reported, trueRes)
          end))

      (* 3. Indefinite & singular B guards in lobpcg / eigshOp *)
      val indefB4 = SM.fromTriplets D.f64 {
        rows = 4, cols = 4,
        entries = [(0, 0, 1.0), (1, 1, ~1.0), (2, 2, 1.0), (3, 3, 1.0)]
      }
      val singB4 = SM.fromTriplets D.f64 {
        rows = 4, cols = 4,
        entries = [(0, 0, 1.0)]
      }
      val sym4 = makeSymMat 4

      (* 4. eigs on defective Jordan blocks (tests swapRealBlocks Jordan safety & m=k+1 pTarget) *)
      val jordan5 = SM.fromTriplets D.f64 {
        rows = 5, cols = 5,
        entries = [(0, 0, 2.0), (0, 1, 1.0), (1, 1, 2.0), (2, 2, 5.0), (3, 3, 1.0), (4, 4, 0.3)]
      }
      val jordan4 = SM.fromTriplets D.f64 {
        rows = 4, cols = 4,
        entries = [(0, 0, 2.0), (0, 1, 1.0), (1, 1, 2.0), (2, 2, 5.0), (3, 3, 1.0)]
      }
      val rJordan5LM = SE.eigs {
        k = 3, which = SE.LM, tol = 1.0e~10, maxIter = 200, ncv = SOME 4, sigma = NONE, seed = 0w31
      } {a = jordan5, b = NONE}
      val rJordan4SM = SE.eigs {
        k = 3, which = SE.SM, tol = 1.0e~10, maxIter = 50, ncv = SOME 4, sigma = NONE, seed = 0w31
      } {a = jordan4, b = NONE}
      val rJordanSplitLM = SE.eigs {
        k = 2, which = SE.LM, tol = 1.0e~12, maxIter = 200, ncv = SOME 3, sigma = NONE, seed = 0w31
      } {a = jordan4, b = NONE}
      val jordanPool = [
        {re = 1.0, im = 0.0}, {re = 2.0, im = 0.0}, {re = 5.0, im = 0.0}
      ]

      (* 5. eigs on tiny-scale 1e-15 2x2 rotation block (scale-relative subdiag check) *)
      val tinyRot = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 1, 1.0e~15), (1, 0, ~1.0e~15), (2, 2, 2.0e~15)]
      }
      val rTinyRot = SE.eigs {
        k = 3, which = SE.LM, tol = 1.0e~8, maxIter = 50, ncv = SOME 3, sigma = NONE, seed = 0w37
      } {a = tinyRot, b = NONE}
      val tinyVals = T.toList (#values rTinyRot)
      val tinyHasImag = List.exists (fn {im, ...} => Real.abs (Real.abs im - 1.0e~15) <= 1.0e~18) tinyVals

      (* 6. powerIteration zero matrix unit vector & small-norm convergence; inverseIteration scale *)
      val zeroOp4 = LO.fromFn D.f64 {
        shape = (4, 4),
        matvec = fn _ => T.zeros D.f64 [4],
        rmatvec = SOME (fn _ => T.zeros D.f64 [4]),
        matmat = NONE, rmatmat = NONE
      }
      val pwrZero = SE.powerIteration {tol = 1.0e~8, maxIter = 20, seed = 0w41} zeroOp4
      val smallDiag3 = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 1.0e~9), (1, 1, 2.0e~9), (2, 2, 3.0e~9)]
      }
      val largeDiag3 = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 1.0e6), (1, 1, 2.0e6), (2, 2, 3.0e6)]
      }
      val pwrSmall = SE.powerIteration {tol = 1.0e~8, maxIter = 200, seed = 0w43} (LO.fromSparse smallDiag3)
      val invSmall = SE.inverseIteration {shift = 0.0, tol = 1.0e~8, maxIter = 100, seed = 0w47} smallDiag3
      val invLarge = SE.inverseIteration {shift = 0.0, tol = 1.0e~8, maxIter = 100, seed = 0w53} largeDiag3

      (* 7. SparseFunc.expmvOp forward-only LinearOp (rmatvec = NONE) with large ||t A|| *)
      val aBig = SM.scale (2.5, makeNonsymReal 8)
      val fwdBigOp = LO.fromFn D.f64 {
        shape = (8, 8),
        matvec = fn x => SM.matVec (aBig, x),
        rmatvec = NONE, matmat = NONE, rmatmat = NONE
      }
      val v8 = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [8] (Random.fromSeed 0w61))
      val tBig = 1.0
      val refExpBig = B.gemv {
        trans = B.NoTrans, alpha = 1.0,
        a = L.expm (SM.toTensor aBig), x = v8, beta = 0.0, y = NONE
      }
      val yFwdBig = SF.expmvOp SF.defaultExpmvOptions {
        a = fwdBigOp, trace = SOME (SM.trace aBig), t = tBig, v = v8
      }

      (* 8. SparseFunc.expmv: t = 0, v = 0, and traceShift stepScale overflow guard (800 * I) *)
      val yT0 = SF.expmv SF.defaultExpmvOptions {a = sym8, t = 0.0, v = v8}
      val yV0 = SF.expmv SF.defaultExpmvOptions {a = sym8, t = 1.5, v = T.zeros D.f64 [8]}
      val bigShiftMat = SM.scale (800.0, SM.eye D.f64 3)
      val vSub = T.fromList D.f64 ([3], [0.0, 1.0e~200, 2.0e~200])
      val yBigShift = SF.expmv SF.defaultExpmvOptions {a = bigShiftMat, t = 1.0, v = vSub}
      val exp800Scaled = Math.exp (800.0 - 200.0 * Math.ln 10.0)

      (* 9. SparseFunc.action: t = 0 fast-paths, subnormal v no Subscript crash, adaptive Exp & incremental Phi *)
      val actT0Exp = SF.action SF.defaultActionOptions {a = LO.fromSparse sym8, func = SF.Exp, t = 0.0, v = v8}
      val actT0Phi2 = SF.action SF.defaultActionOptions {a = LO.fromSparse sym8, func = SF.Phi 2, t = 0.0, v = v8}
      val actT0Sqrt = SF.action SF.defaultActionOptions {a = LO.fromSparse sym8, func = SF.Sqrt, t = 0.0, v = v8}
      val actT0Cos = SF.action SF.defaultActionOptions {a = LO.fromSparse sym8, func = SF.CosSqrt, t = 0.0, v = v8}
      val actT0Sinc = SF.action SF.defaultActionOptions {a = LO.fromSparse sym8, func = SF.SincSqrt, t = 0.0, v = v8}
      val vSubnormal = T.fromList D.f64 ([4], [1.0e~310, 0.0, 0.0, 0.0])
      val actSubPhi = SF.action SF.defaultActionOptions {a = LO.fromSparse sym4, func = SF.Phi 1, t = 1.0, v = vSubnormal}

      val sym16 = makeSymMat 16
      val v16 = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [16] (Random.fromSeed 0w71))
      val tStep = 1.5
      val {values = ev16, vectors = eq16} = L.eigh {uplo = L.Lower} (SM.toTensor sym16)
      val qTv16 = B.gemv {trans = B.Trans, alpha = 1.0, a = eq16, x = v16, beta = 0.0, y = NONE}
      fun specRef16 f =
        B.gemv {
          trans = B.NoTrans, alpha = 1.0, a = eq16,
          x = T.tabulate D.f64 ([16], fn [i] => f (T.get (ev16, [i])) * T.get (qTv16, [i]) | _ => 0.0),
          beta = 0.0, y = NONE
        }
      val refExp16 = specRef16 (fn lam => Math.exp (tStep * lam))
      val refPhi1_16 = specRef16 (fn lam => (Math.exp (tStep * lam) - 1.0) / (tStep * lam))
      val actExpSmallK = SF.action {tol = 1.0e~9, krylovDim = 8, maxRestarts = 40, seed = 0w73}
        {a = LO.fromSparse sym16, func = SF.Exp, t = tStep, v = v16}
      val actPhiSmallK = SF.action {tol = 1.0e~9, krylovDim = 4, maxRestarts = 10, seed = 0w79}
        {a = LO.fromSparse sym16, func = SF.Phi 1, t = tStep, v = v16}
    in
      check ("LOBPCG F32 converges and matches reference",
        #converged lobF32
        andalso setContainsApprox (1.0e~3, List.take (refSym8, 2), T.toList (#values lobF32)));
      check ("Generalized LOBPCG reports exact Euclidean-normalized residuals for B = 100*I",
        #converged lobB100 andalso lobB100ResMatch);
      expectSparseErr ("LOBPCG rejects indefinite B", E.NotPositiveDefinite,
        fn () => SE.lobpcg {k = 2, largest = false, tol = 1.0e~6, maxIter = 50, seed = 0w1}
          {a = LO.fromSparse sym4, b = SOME (LO.fromSparse indefB4), precond = NONE, x0 = NONE});
      expectSparseErr ("LOBPCG rejects singular rank-1 B without hanging", E.NotPositiveDefinite,
        fn () => SE.lobpcg {k = 2, largest = false, tol = 1.0e~6, maxIter = 50, seed = 0w1}
          {a = LO.fromSparse sym4, b = SOME (LO.fromSparse singB4), precond = NONE, x0 = NONE});
      expectSparseErr ("eigshOp rejects indefinite bOp", E.NotPositiveDefinite,
        fn () => SE.eigshOp {
          k = 1, which = SE.LargestAlg, tol = 1.0e~6, maxIter = 50,
          ncv = SOME 3, mode = SE.ModeRegular, seed = 0w1
        } {a = LO.fromSparse sym4, bOp = SOME (LO.fromSparse indefB4)});
      expectSparseErr ("eigsh rejects ncv = k when k < n", E.InvalidOption,
        fn () => SE.eigsh {
          k = 2, which = SE.LargestMag, tol = 1.0e~6, maxIter = 50,
          ncv = SOME 2, mode = SE.ModeRegular, seed = 0w1
        } {a = sym8, b = NONE});
      expectSparseErr ("eigs rejects ncv = k when k < n", E.InvalidOption,
        fn () => SE.eigs {
          k = 2, which = SE.LM, tol = 1.0e~6, maxIter = 50,
          ncv = SOME 2, sigma = NONE, seed = 0w1
        } {a = sym8, b = NONE});
      expectSparseErr ("svds rejects ncv = k when k < min(m, n)", E.InvalidOption,
        fn () => SE.svds {
          k = 2, which = SE.SvdLargest, tol = 1.0e~6, maxIter = 50,
          ncv = SOME 2, seed = 0w1
        } sym8);
      check ("eigs handles defective Jordan block safely without Schur corruption",
        #converged rJordan5LM
        andalso c128SetContainsApprox (1.0e~5, jordanPool, T.toList (#values rJordan5LM))
        andalso List.all (fn r => Real.isFinite r andalso r <= 1.0e~8) (T.toList (#residuals rJordan5LM))
        andalso #converged rJordan4SM
        andalso c128SetContainsApprox (1.0e~6, jordanPool, T.toList (#values rJordan4SM))
        andalso List.all (fn r => Real.isFinite r andalso r <= 1.0e~10) (T.toList (#residuals rJordan4SM))
        andalso c128SetContainsApprox (1.0e~2, jordanPool, T.toList (#values rJordanSplitLM))
        andalso List.all Real.isFinite (T.toList (#residuals rJordanSplitLM)));
      check ("eigs preserves tiny-scale 1e-15 2x2 real Schur rotation block",
        tinyHasImag);
      check ("powerIteration zero matrix returns unit eigenvector, small-norm converges accurately",
        #converged pwrZero
        andalso approx (1.0e~12, #value pwrZero, 0.0)
        andalso approx (1.0e~12, B.nrm2 (#vector pwrZero), 1.0)
        andalso #converged pwrSmall
        andalso approx (1.0e~15, #value pwrSmall, 3.0e~9));
      check ("inverseIteration accurate on both 1e-9 and 1e6 scale matrices",
        #converged invSmall andalso approx (1.0e~15, #value invSmall, 1.0e~9)
        andalso #converged invLarge andalso approx (1.0e~1, #value invLarge, 1.0e6));
      check ("expmvOp accurate on forward-only LinearOp (rmatvec = NONE) with large ||t A||",
        T.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (yFwdBig, refExpBig));
      check ("expmv handles t=0, v=0, and 800*I traceShift without Inf/NaN overflow",
        T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (yT0, v8)
        andalso Real.== (B.nrm2 yV0, 0.0)
        andalso Real.== (T.get (yBigShift, [0]), 0.0)
        andalso approx (1.0e~11 * exp800Scaled, T.get (yBigShift, [1]), exp800Scaled)
        andalso approx (2.0e~11 * exp800Scaled, T.get (yBigShift, [2]), 2.0 * exp800Scaled));
      expectSparseErr ("expmv rejects absurdly large ||t A|| with LimitExceeded", E.LimitExceeded,
        fn () => SF.expmv SF.defaultExpmvOptions {a = sym4, t = 1.0e20, v = T.ones D.f64 [4]});
      check ("action t=0 fast paths & subnormal v guard",
        #matvecs actT0Exp = 0 andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (#result actT0Exp, v8)
        andalso #matvecs actT0Phi2 = 0
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (#result actT0Phi2, T.map D.f64 (fn x => 0.5 * x) v8)
        andalso #matvecs actT0Sqrt = 0 andalso Real.== (B.nrm2 (#result actT0Sqrt), 0.0)
        andalso #matvecs actT0Cos = 0 andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (#result actT0Cos, v8)
        andalso #matvecs actT0Sinc = 0 andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (#result actT0Sinc, v8)
        andalso #converged actSubPhi andalso Real.== (B.nrm2 (#result actSubPhi), 0.0));
      check ("action adaptive Exp time-stepping & incremental non-Exp Krylov extension",
        #converged actExpSmallK
        andalso #matvecs actExpSmallK > 8
        andalso B.nrm2 (T.sub (#result actExpSmallK, refExp16)) <= 1.0e~7 * B.nrm2 refExp16
        andalso #converged actPhiSmallK
        andalso #matvecs actPhiSmallK <= 16
        andalso B.nrm2 (T.sub (#result actPhiSmallK, refPhi1_16)) <= 1.0e~7 * B.nrm2 refPhi1_16)
    end

  val tests =
    Test.describe "sparse/eigen_func"
      [Test.it "eigsh-and-lobpcg" testEigshAndLobpcg,
       Test.it "eigs-krylov-schur" testEigsKrylovSchur,
       Test.it "svds-basic-spectral-and-hooks" testSvdsBasicSpectralAndHooks,
       Test.it "sparse-func-expmv-and-action" testSparseFuncExpmvAndAction,
       Test.it "eigen-func-error-guards" testEigenFuncErrorGuards,
       Test.it "audit-regressions" testAuditRegressions]
end

structure SparseEigenFuncTestsMain =
  Main (struct val name = "sparse/eigen_func" val tests = SparseEigenFuncTests.tests end)
val () = SparseEigenFuncTestsMain.main ()
