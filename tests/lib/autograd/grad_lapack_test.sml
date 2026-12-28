(* libraries: test/unit random math/float tensor autograd *)
(* Black-box acceptance & GradCheck tests for GradLapack: solve (2D/1D/3D),
   inv, slogdet, det (invertible & singular rank-(n-1)), cholesky (Lower & Upper),
   solveTriangular (uplo x trans x unitDiag combinations), eigh (distinct & broadened),
   svd (square/tall/wide, SvdFull/SvdReduced, broadened), 2nd-order
   gradWithGraph over solve/inv/cholesky, F32 checks, and error codes. *)
structure AutogradLapackTests =
struct
  structure E = AutogradError
  structure A = Autograd
  structure GL = GradLapack
  structure GC = GradCheck
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun isErr (expected : E.error_code) (E.AutogradError {code, ...}) = code = expected
    | isErr _ _ = false

  fun checkGrad64 (name : string, maxAbs : real, f : A.f64 list -> A.f64, xs : T.f64 list) : unit =
    let
      val res = GC.check GC.defaultOpts f xs
    in
      check (name ^ " GradCheck",
        #ok res andalso #maxAbsErr res <= maxAbs)
    end

  fun testSolveAndInv () =
    let
      val a2 = T.fromList D.f64 ([3, 3], [
        3.2, 0.4, ~0.3,
        0.5, 2.8, 0.6,
        ~0.2, 0.3, 3.5
      ])
      val b2 = T.fromList D.f64 ([3, 2], [1.0, ~0.5, 0.7, 1.2, ~0.4, 0.9])
      val b1 = T.fromList D.f64 ([3], [1.1, ~0.8, 0.6])
      val w32 = T.fromList D.f64 ([3, 2], [0.4, ~0.7, 0.9, 0.2, ~0.5, 1.1])
      val w3 = T.fromList D.f64 ([3], [0.6, ~0.9, 1.3])
      val w33 = T.fromList D.f64 ([3, 3], [
        0.3, ~0.5, 0.7,
        0.9, 0.1, ~0.4,
        ~0.2, 0.8, 0.6
      ])

      (* Batched 3D [2, 3, 3] *)
      val a3 = T.stack {axis = 0} [a2, T.transpose a2]
      val b3 = T.stack {axis = 0} [b2, T.mul (T.scalar D.f64 0.5, b2)]
      val wb3 = T.stack {axis = 0} [w32, w32]
      val wi3 = T.stack {axis = 0} [w33, w33]

      (* F32 solve & inv *)
      val a32 = T.cast D.f32 a2
      val b32 = T.cast D.f32 b2
      val opts32 : GC.opts = {eps = 1.0e~3, rtol = 5.0e~3, atol = 5.0e~3, nondetTol = 1.0e~6}
      val rSolve32 = GC.check opts32 (fn [va, vb] =>
        A.sum {axes = NONE, keepdims = false} (A.mul (GL.solve (va, vb), A.const (T.cast D.f32 w32)))
        | _ => raise Fail "arity") [a32, b32]
      val rInv32 = GC.check opts32 (fn [va] =>
        A.sum {axes = NONE, keepdims = false} (A.mul (GL.inv va, A.const (T.cast D.f32 w33)))
        | _ => raise Fail "arity") [a32]
    in
      checkGrad64 ("solve 2D matrix RHS", 1.0e~7,
        fn [va, vb] => A.sum {axes = NONE, keepdims = false} (A.mul (GL.solve (va, vb), A.const w32))
         | _ => raise Fail "arity",
        [a2, b2]);
      checkGrad64 ("solve 1D vector RHS", 1.0e~7,
        fn [va, vb] => A.sum {axes = NONE, keepdims = false} (A.mul (GL.solve (va, vb), A.const w3))
         | _ => raise Fail "arity",
        [a2, b1]);
      checkGrad64 ("solve batched 3D", 1.0e~7,
        fn [va, vb] => A.sum {axes = NONE, keepdims = false} (A.mul (GL.solve (va, vb), A.const wb3))
         | _ => raise Fail "arity",
        [a3, b3]);
      checkGrad64 ("inv 2D", 1.0e~7,
        fn [va] => A.sum {axes = NONE, keepdims = false} (A.mul (GL.inv va, A.const w33))
         | _ => raise Fail "arity",
        [a2]);
      checkGrad64 ("inv batched 3D", 1.0e~7,
        fn [va] => A.sum {axes = NONE, keepdims = false} (A.mul (GL.inv va, A.const wi3))
         | _ => raise Fail "arity",
        [a3]);
      check ("F32 solve & inv GradCheck",
        #ok rSolve32 andalso #ok rInv32)
    end

  fun testSlogdetAndDet () =
    let
      val aPos = T.fromList D.f64 ([3, 3], [
        2.5, 0.3, ~0.4,
        0.2, 3.1, 0.5,
        ~0.1, 0.4, 2.2
      ])
      val aNeg = T.fromList D.f64 ([3, 3], [
        0.2, 3.1, 0.5,
        2.5, 0.3, ~0.4,
        ~0.1, 0.4, 2.2
      ])
      (* Singular rank-(n-1) = rank-2 3x3 matrix: row 2 = row 0 + row 1; non-zero cofactors! *)
      val aSing = T.fromList D.f64 ([3, 3], [
        1.0, 0.5, 2.0,
        ~0.5, 1.5, 1.0,
        0.5, 2.0, 3.0
      ])
      val aBatch = T.stack {axis = 0} [aPos, aNeg]
      val sgnPos = #sign (GL.slogdet (A.const aPos))
      val sgnNeg = #sign (GL.slogdet (A.const aNeg))
    in
      check ("slogdet sign positive & negative",
        Real.== (T.item sgnPos, 1.0) andalso Real.== (T.item sgnNeg, ~1.0));
      checkGrad64 ("slogdet 2D pos", 1.0e~7,
        fn [va] => #logabsdet (GL.slogdet va) | _ => raise Fail "arity",
        [aPos]);
      checkGrad64 ("slogdet 2D neg", 1.0e~7,
        fn [va] => #logabsdet (GL.slogdet va) | _ => raise Fail "arity",
        [aNeg]);
      checkGrad64 ("slogdet batched 3D", 1.0e~7,
        fn [va] => A.sum {axes = NONE, keepdims = false} (#logabsdet (GL.slogdet va))
         | _ => raise Fail "arity",
        [aBatch]);
      checkGrad64 ("det invertible 2D", 1.0e~7,
        fn [va] => GL.det va | _ => raise Fail "arity",
        [aPos]);
      checkGrad64 ("det batched 3D", 1.0e~7,
        fn [va] => A.sum {axes = NONE, keepdims = false} (GL.det va) | _ => raise Fail "arity",
        [aBatch]);
      checkGrad64 ("det singular rank-(n-1) cofactor gradient", 1.0e~7,
        fn [va] => GL.det va | _ => raise Fail "arity",
        [aSing])
    end

  fun testCholeskyAndSolveTriangular () =
    let
      val m1 = T.fromList D.f64 ([3, 3], [
        1.5, 0.3, ~0.2,
        0.3, 2.2, 0.4,
        ~0.2, 0.4, 1.8
      ])
      val m2 = T.fromList D.f64 ([3, 3], [
        2.1, ~0.4, 0.1,
        ~0.4, 1.7, 0.5,
        0.1, 0.5, 2.4
      ])
      val spdBatch = T.stack {axis = 0} [m1, m2]
      val w33 = T.fromList D.f64 ([3, 3], [
        0.5, ~0.3, 0.8,
        0.2, 0.9, ~0.4,
        ~0.6, 0.7, 1.1
      ])
      val wBatch = T.stack {axis = 0} [w33, T.transpose w33]

      (* solveTriangular over all 8 combinations of (upper, trans, unitDiag) *)
      val triA = T.fromList D.f64 ([3, 3], [
        2.0, 0.5, ~0.3,
        0.4, 1.8, 0.7,
        ~0.2, 0.6, 2.5
      ])
      val triB = T.fromList D.f64 ([3, 2], [0.9, ~0.4, 1.2, 0.5, ~0.7, 0.8])
      val w32 = T.fromList D.f64 ([3, 2], [0.4, 0.8, ~0.5, 0.3, 1.1, ~0.6])
      val uplos = [(Lapack.Lower, "Lower"), (Lapack.Upper, "Upper")]
      val transes = [(Blas.NoTrans, "NoTrans"), (Blas.Trans, "Trans"), (Blas.ConjTrans, "ConjTrans")]
      val bools = [false, true]
    in
      checkGrad64 ("cholesky Lower 2D", 1.0e~7,
        fn [va] => A.sum {axes = NONE, keepdims = false} (A.mul (GL.cholesky {uplo = Lapack.Lower} va, A.const w33))
         | _ => raise Fail "arity",
        [m1]);
      checkGrad64 ("cholesky Upper 2D", 1.0e~7,
        fn [va] => A.sum {axes = NONE, keepdims = false} (A.mul (GL.cholesky {uplo = Lapack.Upper} va, A.const w33))
         | _ => raise Fail "arity",
        [m1]);
      checkGrad64 ("cholesky Lower batched 3D", 1.0e~7,
        fn [va] => A.sum {axes = NONE, keepdims = false} (A.mul (GL.cholesky {uplo = Lapack.Lower} va, A.const wBatch))
         | _ => raise Fail "arity",
        [spdBatch]);
      checkGrad64 ("cholesky Upper batched 3D", 1.0e~7,
        fn [va] => A.sum {axes = NONE, keepdims = false} (A.mul (GL.cholesky {uplo = Lapack.Upper} va, A.const wBatch))
         | _ => raise Fail "arity",
        [spdBatch]);
      List.app (fn (u, uName) =>
        List.app (fn (tr, trName) =>
          List.app (fn ud =>
            let
              val tag =
                "solveTriangular uplo=" ^ uName
                ^ " trans=" ^ trName ^ " ud=" ^ Bool.toString ud
            in
              checkGrad64 (tag, 1.0e~7,
                fn [va, vb] =>
                  A.sum {axes = NONE, keepdims = false}
                    (A.mul (GL.solveTriangular {uplo = u, trans = tr, unitDiag = ud} (va, vb),
                            A.const w32))
                 | _ => raise Fail "arity",
                [triA, triB])
            end) bools) transes) uplos
    end

  fun testEighAndSvd () =
    let
      (* Distinct symmetric matrix *)
      val symDistinct = T.fromList D.f64 ([3, 3], [
        3.2, 0.5, ~0.4,
        0.5, 1.9, 0.7,
        ~0.4, 0.7, 4.5
      ])
      val cVec = T.fromList D.f64 ([3], [1.0, 2.5, 4.0])
      fun diagVar (v : A.f64) : A.f64 =
        let val eye3 = A.const (T.identity D.f64 3)
        in A.mul (A.unsqueeze (v, 1), eye3) end

      fun eighLoss (broad : real option) ([va] : A.f64 list) : A.f64 =
        let
          val (w, vecs) = GL.eigh {broadening = broad} va
          (* Sign-flip-invariant eigenvector loss: V @ diag(c) @ V^T *)
          val proj = A.matmul (vecs, A.matmul (diagVar (A.const cVec), A.transpose2d vecs))
          val wMat = A.const (T.fromList D.f64 ([3, 3], [
            0.3, ~0.5, 0.7,
            0.8, 0.1, ~0.4,
            ~0.2, 0.6, 0.9
          ]))
        in
          A.add (A.sum {axes = NONE, keepdims = false} (A.mul (w, w)),
                 A.sum {axes = NONE, keepdims = false} (A.mul (proj, wMat)))
        end
        | eighLoss _ _ = raise Fail "arity"

      (* Exact degenerate & moderately close symmetric matrices *)
      val symExactDeg = T.fromList D.f64 ([3, 3], [
        2.0, 0.0, 0.0,
        0.0, 2.0, 0.0,
        0.0, 0.0, 4.5
      ])
      val symClose = T.fromList D.f64 ([3, 3], [
        2.02, 0.02, 0.0,
        0.02, 2.05, 0.0,
        0.0,  0.0,  4.5
      ])
      val optsBroad : GC.opts = {eps = 1.0e~6, rtol = 1.0e~3, atol = 1.0e~4, nondetTol = 1.0e~12}
      val degEighGrad = A.grad (fn va => eighLoss (SOME 1.0e~4) [va]) symExactDeg

      (* SVD square [3,3], tall [4,2], wide [2,4] *)
      val mSq = T.fromList D.f64 ([3, 3], [
        1.5, ~0.4, 0.7,
        0.3, 2.1, ~0.5,
        ~0.6, 0.2, 1.8
      ])
      val mTall = T.fromList D.f64 ([4, 2], [
        1.2, ~0.3,
        0.5, 1.7,
        ~0.4, 0.8,
        0.9, ~0.6
      ])
      val mWide = T.transpose mTall

      fun svdLoss (mode : Lapack.svd_mode, broad : real option, k : int, m : int, n : int) ([va] : A.f64 list) : A.f64 =
        let
          val (u, s, vh) = GL.svd {mode = mode, broadening = broad} va
          val uk = A.slice (u, [T.All, T.Range {start = SOME 0, stop = SOME k, step = NONE}])
          val vhk = A.slice (vh, [T.Range {start = SOME 0, stop = SOME k, step = NONE}, T.All])
          val cK = A.const (T.tabulate D.f64 ([k, k], fn [i, j] =>
            if i = j then Real.fromInt (i + 1) * 1.3 else 0.0 | _ => 0.0))
          (* Jointly sign-flip-invariant reconstruction term: U_k @ diag(c) @ Vh_k *)
          val recM = A.matmul (uk, A.matmul (cK, vhk))
          val wMN = A.const (T.tabulate D.f64 ([m, n], fn [i, j] =>
            Real.fromInt (i * 3 - j + 1) * 0.25 | _ => 0.0))
        in
          A.add (A.sum {axes = NONE, keepdims = false} (A.mul (s, s)),
                 A.sum {axes = NONE, keepdims = false} (A.mul (recM, wMN)))
        end
        | svdLoss _ _ = raise Fail "arity"

      val mExactDeg = T.fromList D.f64 ([3, 3], [
        2.0, 0.0, 0.0,
        0.0, 2.0, 0.0,
        0.0, 0.0, 3.4
      ])
      val mClose = T.fromList D.f64 ([3, 3], [
        2.02, 0.01, 0.0,
        0.01, 2.06, 0.0,
        0.0,  0.0,  3.4
      ])
      val degSvdGrad = A.grad (fn va => svdLoss (Lapack.SvdReduced, SOME 1.0e~4, 3, 3, 3) [va]) mExactDeg
    in
      checkGrad64 ("eigh distinct (broadening=NONE)", 1.0e~7, eighLoss NONE, [symDistinct]);
      check ("eigh close eigenvalues (broadening=SOME 1e-5) GradCheck",
        #ok (GC.check optsBroad (eighLoss (SOME 1.0e~5)) [symClose]));
      check ("eigh exact degenerate (broadening=SOME 1e-4) finite gradient",
        List.all Real.isFinite (T.toList degEighGrad));
      checkGrad64 ("svd square SvdReduced", 1.0e~7, svdLoss (Lapack.SvdReduced, NONE, 3, 3, 3), [mSq]);
      checkGrad64 ("svd square SvdFull", 1.0e~7, svdLoss (Lapack.SvdFull, NONE, 3, 3, 3), [mSq]);
      checkGrad64 ("svd tall [4,2] SvdReduced", 1.0e~7, svdLoss (Lapack.SvdReduced, NONE, 2, 4, 2), [mTall]);
      checkGrad64 ("svd tall [4,2] SvdFull", 1.0e~7, svdLoss (Lapack.SvdFull, NONE, 2, 4, 2), [mTall]);
      checkGrad64 ("svd wide [2,4] SvdReduced", 1.0e~7, svdLoss (Lapack.SvdReduced, NONE, 2, 2, 4), [mWide]);
      checkGrad64 ("svd wide [2,4] SvdFull", 1.0e~7, svdLoss (Lapack.SvdFull, NONE, 2, 2, 4), [mWide]);
      check ("svd close singular values (broadening=SOME 1e-5) GradCheck",
        #ok (GC.check optsBroad (svdLoss (Lapack.SvdReduced, SOME 1.0e~5, 3, 3, 3)) [mClose]));
      check ("svd exact degenerate (broadening=SOME 1e-4) finite gradient",
        List.all Real.isFinite (T.toList degSvdGrad))
    end

  fun testSecondOrderLapackAndErrors () =
    let
      val aInv = T.fromList D.f64 ([2, 2], [2.5, 0.4, ~0.3, 2.1])
      val bVec = T.fromList D.f64 ([2, 1], [1.2, ~0.7])
      val aSpd = T.fromList D.f64 ([2, 2], [2.4, 0.5, 0.5, 1.9])
      val w22 = T.fromList D.f64 ([2, 2], [0.6, ~0.4, 0.8, 1.1])
      val w21 = T.fromList D.f64 ([2, 1], [0.9, ~0.5])

      val rInv2 = GC.checkSecondOrder GC.defaultSecondOrderOpts (fn va =>
        A.sum {axes = NONE, keepdims = false} (A.mul (GL.inv va, A.const w22))) aInv
      val rSolve2 = GC.checkSecondOrder GC.defaultSecondOrderOpts (fn va =>
        A.sum {axes = NONE, keepdims = false} (A.mul (GL.solve (va, A.const bVec), A.const w21))) aInv
      val rCholLower2 = GC.checkSecondOrder GC.defaultSecondOrderOpts (fn va =>
        A.sum {axes = NONE, keepdims = false} (A.mul (GL.cholesky {uplo = Lapack.Lower} va, A.const w22))) aSpd
      val rCholUpper2 = GC.checkSecondOrder GC.defaultSecondOrderOpts (fn va =>
        A.sum {axes = NONE, keepdims = false} (A.mul (GL.cholesky {uplo = Lapack.Upper} va, A.const w22))) aSpd
    in
      check ("2nd-order gradWithGraph over inv/solve/cholesky",
        #ok rInv2 andalso #maxAbsErr rInv2 < 1.0e~4
        andalso #ok rSolve2 andalso #maxAbsErr rSolve2 < 1.0e~4
        andalso #ok rCholLower2 andalso #maxAbsErr rCholLower2 < 1.0e~4
        andalso #ok rCholUpper2 andalso #maxAbsErr rCholUpper2 < 1.0e~4);
      Expect.raises ("GradLapack.inv rejects non-square", isErr E.ShapeMismatch,
        fn () => ignore (GL.inv (A.const (T.ones D.f64 [2, 3]))));
      Expect.raises ("GradLapack.det rejects rank < 2 (1D)", isErr E.ShapeMismatch,
        fn () => ignore (GL.det (A.const (T.ones D.f64 [2]))));
      Expect.raises ("GradLapack.det rejects rank < 2 (0D)", isErr E.ShapeMismatch,
        fn () => ignore (GL.det (A.const (T.scalar D.f64 1.0))));
      Expect.raises ("GradLapack.svd rejects rank < 2 (1D)", isErr E.ShapeMismatch,
        fn () => ignore (GL.svd {mode = Lapack.SvdReduced, broadening = NONE} (A.const (T.ones D.f64 [2]))));
      Expect.raises ("GradLapack.svd rejects rank < 2 (0D)", isErr E.ShapeMismatch,
        fn () => ignore (GL.svd {mode = Lapack.SvdFull, broadening = NONE} (A.const (T.scalar D.f64 1.0))));
      Expect.raises ("GradLapack.solve rejects shape mismatch", isErr E.ShapeMismatch,
        fn () => ignore (GL.solve (A.const (T.identity D.f64 2), A.const (T.ones D.f64 [3, 2]))));
      Expect.raises ("GradLapack.cholesky rejects non-SPD", isErr E.InvalidArgument,
        fn () => ignore (GL.cholesky {uplo = Lapack.Lower} (A.const (T.fromList D.f64 ([2, 2], [1.0, 2.0, 2.0, 1.0])))));
      Expect.raises ("GradLapack.inv rejects f16", isErr E.UnsupportedDtype,
        fn () => ignore (GL.inv (A.const (T.ones D.f16 [2, 2]))))
    end

  fun testAuditLapackRegressions () =
    let
      (* 1. 2nd-order eigh verifying fMat is differentiated w.r.t. eigenvalues *)
      val sym3 = T.fromList D.f64 ([3, 3], [
        3.2, 0.5, ~0.4,
        0.5, 1.9, 0.7,
        ~0.4, 0.7, 4.5
      ])
      val cVec = T.fromList D.f64 ([3], [1.0, 2.5, 4.0])
      val w33 = T.fromList D.f64 ([3, 3], [
        0.3, ~0.5, 0.7,
        0.8, 0.1, ~0.4,
        ~0.2, 0.6, 0.9
      ])
      fun eigh2Loss (va : A.f64) : A.f64 =
        let
          val (w, vecs) = GL.eigh {broadening = NONE} va
          val eye3 = A.const (T.identity D.f64 3)
          val diagC = A.mul (A.unsqueeze (A.const cVec, 1), eye3)
          val proj = A.matmul (vecs, A.matmul (diagC, A.transpose2d vecs))
        in
          A.add (A.sum {axes = NONE, keepdims = false} (A.mul (w, w)),
                 A.sum {axes = NONE, keepdims = false} (A.mul (proj, A.const w33)))
        end
      val rEigh2 = GC.checkSecondOrder GC.defaultSecondOrderOpts eigh2Loss sym3

      (* 2. 2nd-order svd (square & rectangular) verifying fMat & sInvDiag differentiation *)
      val mSq2 = T.fromList D.f64 ([2, 2], [1.8, ~0.5, 0.4, 2.7])
      val mTall32 = T.fromList D.f64 ([3, 2], [1.2, ~0.3, 0.5, 1.9, ~0.4, 0.8])
      val mWide23 = T.transpose mTall32
      fun svd2Loss (m : int, n : int, k : int) (va : A.f64) : A.f64 =
        let
          val (u, s, vh) = GL.svd {mode = Lapack.SvdReduced, broadening = NONE} va
          val cK = A.const (T.tabulate D.f64 ([k, k], fn [i, j] =>
            if i = j then Real.fromInt (i + 1) * 1.4 else 0.0 | _ => 0.0))
          val recM = A.matmul (u, A.matmul (cK, vh))
          val wMN = A.const (T.tabulate D.f64 ([m, n], fn [i, j] =>
            Real.fromInt (i * 3 - j + 1) * 0.25 | _ => 0.0))
        in
          A.add (A.sum {axes = NONE, keepdims = false} (A.mul (s, s)),
                 A.sum {axes = NONE, keepdims = false} (A.mul (recM, wMN)))
        end
      val rSvdSq2 = GC.checkSecondOrder GC.defaultSecondOrderOpts (svd2Loss (2, 2, 2)) mSq2
      val rSvdTall2 = GC.checkSecondOrder GC.defaultSecondOrderOpts (svd2Loss (3, 2, 2)) mTall32
      val rSvdWide2 = GC.checkSecondOrder GC.defaultSecondOrderOpts (svd2Loss (2, 3, 2)) mWide23

      (* 3. SvdFull nullspace projection losses U_perp @ U_perp^T (tall) and Vh_perp^T @ Vh_perp (wide) *)
      val mTall42 = T.fromList D.f64 ([4, 2], [1.2, ~0.3, 0.5, 1.7, ~0.4, 0.8, 0.9, ~0.6])
      val mWide24 = T.transpose mTall42
      val w44 = T.tabulate D.f64 ([4, 4], fn [i, j] => Real.fromInt ((i + 1) * (j + 2)) * 0.15 | _ => 0.0)
      val w44Sym = T.mul (T.scalar D.f64 0.5, T.add (w44, T.transpose w44))
      fun svdFullTallNull ([va] : A.f64 list) : A.f64 =
        let
          val (u, _, _) = GL.svd {mode = Lapack.SvdFull, broadening = NONE} va
          val up = A.slice (u, [T.All, T.Range {start = SOME 2, stop = SOME 4, step = NONE}])
          val pNull = A.matmul (up, A.transpose2d up)
        in
          A.sum {axes = NONE, keepdims = false} (A.mul (pNull, A.const w44Sym))
        end
        | svdFullTallNull _ = raise Fail "arity"
      fun svdFullWideNull ([va] : A.f64 list) : A.f64 =
        let
          val (_, _, vh) = GL.svd {mode = Lapack.SvdFull, broadening = NONE} va
          val vhp = A.slice (vh, [T.Range {start = SOME 2, stop = SOME 4, step = NONE}, T.All])
          val pNull = A.matmul (A.transpose2d vhp, vhp)
        in
          A.sum {axes = NONE, keepdims = false} (A.mul (pNull, A.const w44Sym))
        end
        | svdFullWideNull _ = raise Fail "arity"

      (* 4. broadening = SOME 0.0 must not produce 0 * NaN = NaN *)
      val gEighZeroBroad = A.grad (fn va =>
        let val (w, vecs) = GL.eigh {broadening = SOME 0.0} va
        in A.add (A.sum {axes = NONE, keepdims = false} (A.mul (w, w)),
                  A.sum {axes = NONE, keepdims = false}
                    (A.mul (A.matmul (vecs, A.transpose2d vecs), A.const w33))) end) sym3
      val gSvdZeroBroad = A.grad (fn va =>
        let val (u, s, vh) = GL.svd {mode = Lapack.SvdReduced, broadening = SOME 0.0} va
        in A.add (A.sum {axes = NONE, keepdims = false} (A.mul (s, s)),
                  A.sum {axes = NONE, keepdims = false} (A.matmul (u, vh))) end) mSq2
    in
      check ("2nd-order GradLapack.eigh (differentiating F matrix)",
        #ok rEigh2 andalso #maxAbsErr rEigh2 < 1.0e~3);
      check ("2nd-order GradLapack.svd square/tall/wide (differentiating F & S^-1)",
        #ok rSvdSq2 andalso #maxAbsErr rSvdSq2 < 1.0e~3
        andalso #ok rSvdTall2 andalso #maxAbsErr rSvdTall2 < 1.0e~3
        andalso #ok rSvdWide2 andalso #maxAbsErr rSvdWide2 < 1.0e~3);
      checkGrad64 ("svd SvdFull tall nullspace U_perp projection", 1.0e~7, svdFullTallNull, [mTall42]);
      checkGrad64 ("svd SvdFull wide nullspace Vh_perp projection", 1.0e~7, svdFullWideNull, [mWide24]);
      check ("broadening = SOME 0.0 yields finite gradients for eigh & svd",
        List.all Real.isFinite (T.toList gEighZeroBroad)
        andalso List.all Real.isFinite (T.toList gSvdZeroBroad));
      Expect.raises ("eigh rejects negative broadening", isErr E.InvalidArgument,
        fn () => ignore (GL.eigh {broadening = SOME (~1.0e~4)} (A.const sym3)));
      Expect.raises ("svd rejects negative broadening", isErr E.InvalidArgument,
        fn () => ignore (GL.svd {mode = Lapack.SvdReduced, broadening = SOME (~1.0e~4)} (A.const mSq2)));
      Expect.raises ("eigh rejects NaN broadening", isErr E.InvalidArgument,
        fn () => ignore (GL.eigh {broadening = SOME (Real.posInf - Real.posInf)} (A.const sym3)))
    end

  val tests =
    Test.describe "autograd/grad-lapack"
      [Test.it "solve-and-inv" testSolveAndInv,
       Test.it "slogdet-and-det" testSlogdetAndDet,
       Test.it "cholesky-and-solveTriangular" testCholeskyAndSolveTriangular,
       Test.it "eigh-and-svd" testEighAndSvd,
       Test.it "second-order-and-errors" testSecondOrderLapackAndErrors,
       Test.it "audit-lapack-regressions" testAuditLapackRegressions]
end

structure AutogradLapackTestsMain =
  Main (struct val name = "autograd/grad-lapack" val tests = AutogradLapackTests.tests end)
val () = AutogradLapackTestsMain.main ()
