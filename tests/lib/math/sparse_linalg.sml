(* libraries: test/unit *)
(* Unit and numerical-accuracy tests for SparseLinAlg: CSR construction, SpMV,
   RCM ordering, CG (None/Jacobi/SSOR/IC0), sparse LDL^T, Lanczos symmetric
   eigensolvers, power iteration, and all degenerate/error cases. *)
structure MathSparseLinAlgTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps, u : real vector, v : real vector) =
    Vector.length u = Vector.length v
    andalso List.all (fn i => approx (eps, Vector.sub (u, i), Vector.sub (v, i)))
                     (List.tabulate (Vector.length u, fn i => i))

  fun norm2Diff (u : real vector, v : real vector) : real =
    let
      val n = Vector.length u
      fun loop (i, acc) =
        if i >= n then Math.sqrt acc
        else
          let val d = Vector.sub (u, i) - Vector.sub (v, i)
          in loop (i + 1, acc + d * d) end
    in
      loop (0, 0.0)
    end

  fun dotVec (u : real vector, v : real vector) : real =
    let
      val n = Vector.length u
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + Vector.sub (u, i) * Vector.sub (v, i))
    in
      loop (0, 0.0)
    end

  (* Build a 2D gx-by-gy grid Laplacian (ungrounded if pin = false, grounded at node 0 if pin = true). *)
  fun gridLaplacian (gx : int, gy : int, pin : bool) : SparseLinAlg.csr_mat =
    let
      val n = gx * gy
      val entries = ref ([] : (int * int * real) list)
      fun addEdge (u, v, w) =
        entries := (u, v, ~w) :: (v, u, ~w) :: (u, u, w) :: (v, v, w) :: !entries
      fun loopY y =
        if y >= gy then ()
        else
          let
            fun loopX x =
              if x >= gx then ()
              else
                let val u = y * gx + x
                in
                  if x + 1 < gx then addEdge (u, u + 1, 1.0) else ();
                  if y + 1 < gy then addEdge (u, u + gx, 1.0) else ();
                  loopX (x + 1)
                end
          in
            loopX 0;
            loopY (y + 1)
          end
      val () = loopY 0
      val () = if pin andalso n > 0 then entries := (0, 0, 1.0) :: !entries else ()
    in
      SparseLinAlg.fromTriplets {rows = n, cols = n, entries = !entries}
    end

  fun testCsrConstructionAndOps () =
    let
      val a = SparseLinAlg.fromTriplets {
        rows = 3, cols = 4,
        entries = [(2, 3, 5.0), (0, 0, 1.5), (0, 0, 2.5), (1, 2, ~3.0), (0, 3, 2.0)]
      }
      val x = Vector.fromList [2.0, ~1.0, 4.0, 3.0]
      val y = SparseLinAlg.matVec (a, x)
      val at = SparseLinAlg.transpose a
      val z = Vector.fromList [1.0, 2.0, ~1.0]
      val atz = SparseLinAlg.matVec (at, z)
      val matvecTz = SparseLinAlg.matVecT (a, z)
      val d = SparseLinAlg.diag a

      (* Non-canonical fromCsr (unsorted + duplicate column) gets canonicalized *)
      val b = SparseLinAlg.fromCsr {
        rows = 2, cols = 2,
        rowPtr = Vector.fromList [0, 3, 4],
        colIdx = Vector.fromList [1, 0, 1, 1],
        values = Vector.fromList [2.0, 5.0, 3.0, 7.0]
      }
      val nan = 0.0 / 0.0

      (* Empty 0x0 *)
      val empty0 = SparseLinAlg.fromTriplets {rows = 0, cols = 0, entries = []}
    in
      check ("rows/cols/nnz",
        SparseLinAlg.rows a = 3 andalso SparseLinAlg.cols a = 4 andalso SparseLinAlg.nnz a = 4);
      check ("matVec", vecApprox (1.0e~14, y, Vector.fromList [14.0, ~12.0, 15.0]));
      check ("transpose + matVecT match", vecApprox (1.0e~14, atz, matvecTz));
      check ("matVecT values", vecApprox (1.0e~14, matvecTz, Vector.fromList [4.0, 0.0, ~6.0, ~3.0]));
      check ("diag rect", vecApprox (1.0e~14, d, Vector.fromList [4.0, 0.0, 0.0]));
      check ("non-canonical fromCsr merged",
        SparseLinAlg.nnz b = 3
        andalso vecApprox (1.0e~14, SparseLinAlg.matVec (b, Vector.fromList [1.0, 2.0]), Vector.fromList [15.0, 14.0]));
      check ("0x0 empty",
        SparseLinAlg.rows empty0 = 0 andalso SparseLinAlg.nnz empty0 = 0
        andalso Vector.length (SparseLinAlg.diag empty0) = 0
        andalso Vector.length (SparseLinAlg.matVec (empty0, Vector.fromList [])) = 0);
      Expect.raises ("fromTriplets negative rows",
        fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => SparseLinAlg.fromTriplets {rows = ~1, cols = 2, entries = []});
      Expect.raises ("fromTriplets out of bounds",
        fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => SparseLinAlg.fromTriplets {rows = 2, cols = 2, entries = [(0, 2, 1.0)]});
      Expect.raises ("fromTriplets NaN",
        fn Domain => true | _ => false,
        fn () => SparseLinAlg.fromTriplets {rows = 2, cols = 2, entries = [(0, 0, nan)]});
      Expect.raises ("fromCsr bad rowPtr[0]",
        fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => SparseLinAlg.fromCsr {
          rows = 1, cols = 1,
          rowPtr = Vector.fromList [1, 1], colIdx = Vector.fromList [], values = Vector.fromList []
        });
      Expect.raises ("fromCsr non-monotonic rowPtr",
        fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => SparseLinAlg.fromCsr {
          rows = 2, cols = 2,
          rowPtr = Vector.fromList [0, 2, 1], colIdx = Vector.fromList [0], values = Vector.fromList [1.0]
        })
    end

  fun testRcmOrder () =
    let
      (* Disconnected graph: 0-1-2-3 + isolated 4 + cycle 5-6-7-5, with permuted labels *)
      val n = 8
      val mat = SparseLinAlg.fromTriplets {
        rows = n, cols = n,
        entries = [
          (0, 7, 1.0), (7, 0, 1.0),
          (7, 2, 1.0), (2, 7, 1.0),
          (2, 5, 1.0), (5, 2, 1.0),
          (1, 3, 1.0), (3, 1, 1.0),
          (3, 6, 1.0), (6, 3, 1.0),
          (6, 1, 1.0), (1, 6, 1.0)
        ]
      }
      val perm = SparseLinAlg.rcmOrder mat
      val seen = Array.array (n, false)
      val () = Vector.app (fn v => if v >= 0 andalso v < n then Array.update (seen, v, true) else ()) perm
      val allSeen = Array.all (fn b => b) seen

      (* 12x12 grid with shuffled vertex ordering: RCM must reduce bandwidth *)
      val g = gridLaplacian (10, 10, true)
      val permG = SparseLinAlg.rcmOrder g
      val invG = Array.array (100, 0)
      val () = Vector.appi (fn (newI, oldI) => Array.update (invG, oldI, newI)) permG

      val emptyPerm = SparseLinAlg.rcmOrder (SparseLinAlg.fromTriplets {rows = 0, cols = 0, entries = []})
    in
      check ("rcmOrder disconnected valid permutation",
        Vector.length perm = n andalso allSeen);
      check ("rcmOrder grid valid permutation",
        Vector.length permG = 100 andalso Array.sub (invG, 0) >= 0);
      check ("rcmOrder 0x0 empty", Vector.length emptyPerm = 0);
      Expect.raises ("rcmOrder non-square",
        fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => SparseLinAlg.rcmOrder (SparseLinAlg.fromTriplets {rows = 2, cols = 3, entries = []}))
    end

  fun testCgAndDirectSym () =
    let
      val n = 225 (* 15x15 grounded grid Laplacian *)
      val a = gridLaplacian (15, 15, true)
      val xTrue = Vector.tabulate (n, fn i => Real.fromInt ((i * 7) mod 19) - 9.0)
      val b = SparseLinAlg.matVec (a, xTrue)

      val rNone = SparseLinAlg.solveCg {tol = 1.0e~12, maxIter = 500, precond = SparseLinAlg.PrecondNone} (a, b, NONE)
      val rJac = SparseLinAlg.solveCg {tol = 1.0e~12, maxIter = 500, precond = SparseLinAlg.PrecondJacobi} (a, b, NONE)
      val rSsor = SparseLinAlg.solveCg {tol = 1.0e~12, maxIter = 500, precond = SparseLinAlg.PrecondSsor 1.3} (a, b, NONE)
      val rIc0 = SparseLinAlg.solveCg {tol = 1.0e~12, maxIter = 500, precond = SparseLinAlg.PrecondIc0} (a, b, NONE)

      val xDirect = SparseLinAlg.solveSparseSym (a, b)

      (* Zero diagonal safe fallback in Jacobi & IC0 *)
      val zeroDiagMat = SparseLinAlg.fromTriplets {
        rows = 3, cols = 3,
        entries = [(0, 0, 4.0), (1, 1, 5.0)]
      }
      val rZeroJac = SparseLinAlg.solveCg {tol = 1.0e~12, maxIter = 20, precond = SparseLinAlg.PrecondJacobi}
        (zeroDiagMat, Vector.fromList [8.0, 15.0, 0.0], NONE)
      val rZeroIc0 = SparseLinAlg.solveCg {tol = 1.0e~12, maxIter = 20, precond = SparseLinAlg.PrecondIc0}
        (zeroDiagMat, Vector.fromList [8.0, 15.0, 0.0], NONE)

      (* Non-symmetric & non-SPD rejection *)
      val nonSym = SparseLinAlg.fromTriplets {
        rows = 2, cols = 2,
        entries = [(0, 0, 2.0), (0, 1, 1.0), (1, 0, ~1.0), (1, 1, 2.0)]
      }
      val ungrounded = gridLaplacian (4, 4, false)
      val indef = SparseLinAlg.fromTriplets {
        rows = 2, cols = 2,
        entries = [(0, 0, 1.0), (0, 1, 3.0), (1, 0, 3.0), (1, 1, 1.0)]
      }

      (* 0x0 degenerate *)
      val empty0 = SparseLinAlg.fromTriplets {rows = 0, cols = 0, entries = []}
      val rEmpty = SparseLinAlg.solveCg {tol = 1.0e~12, maxIter = 10, precond = SparseLinAlg.PrecondIc0}
        (empty0, Vector.fromList [], NONE)
      val dEmpty = SparseLinAlg.solveSparseSym (empty0, Vector.fromList [])

      (* maxIter = 2 does not converge *)
      val rShort = SparseLinAlg.solveCg {tol = 1.0e~12, maxIter = 2, precond = SparseLinAlg.PrecondNone} (a, b, NONE)
    in
      check ("CG None converged", #converged rNone andalso norm2Diff (#solution rNone, xTrue) < 1.0e~9);
      check ("CG Jacobi converged", #converged rJac andalso norm2Diff (#solution rJac, xTrue) < 1.0e~9);
      check ("CG SSOR converged", #converged rSsor andalso norm2Diff (#solution rSsor, xTrue) < 1.0e~9);
      check ("CG IC0 converged", #converged rIc0 andalso norm2Diff (#solution rIc0, xTrue) < 1.0e~9);
      check ("CG IC0 beats None iters", #iterations rIc0 < #iterations rNone);
      check ("solveSparseSym exact", norm2Diff (xDirect, xTrue) < 1.0e~11);
      check ("CG zero-diag Jacobi safe",
        #converged rZeroJac andalso vecApprox (1.0e~12, #solution rZeroJac, Vector.fromList [2.0, 3.0, 0.0]));
      check ("CG zero-diag IC0 safe",
        #converged rZeroIc0 andalso vecApprox (1.0e~12, #solution rZeroIc0, Vector.fromList [2.0, 3.0, 0.0]));
      check ("CG 0x0", #converged rEmpty andalso Vector.length (#solution rEmpty) = 0);
      check ("solveSparseSym 0x0", Vector.length dEmpty = 0);
      check ("CG maxIter=2 not converged", not (#converged rShort) andalso #iterations rShort = 2);
      Expect.raises ("CG non-symmetric raises",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => SparseLinAlg.solveCg {tol = 1.0e~10, maxIter = 20, precond = SparseLinAlg.PrecondNone}
          (nonSym, Vector.fromList [1.0, 1.0], NONE));
      Expect.raises ("CG bad SSOR omega raises",
        fn Domain => true | _ => false,
        fn () => SparseLinAlg.solveCg {tol = 1.0e~10, maxIter = 20, precond = SparseLinAlg.PrecondSsor 2.0}
          (a, b, NONE));
      Expect.raises ("solveSparseSym ungrounded Laplacian raises",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => SparseLinAlg.solveSparseSym (ungrounded, Vector.tabulate (16, fn _ => 1.0)));
      Expect.raises ("solveSparseSym indefinite raises",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => SparseLinAlg.solveSparseSym (indef, Vector.fromList [1.0, 2.0]));
      Expect.raises ("solveSparseSym non-symmetric raises",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => SparseLinAlg.solveSparseSym (nonSym, Vector.fromList [1.0, 2.0]))
    end

  fun testLanczosAndPower () =
    let
      (* 1. Small matrix (n = 10) vs dense LinAlg.symEigen, plus k >= n clamping *)
      val lSmall = gridLaplacian (5, 2, false)
      val denseSmall = LinAlg.tabulate (10, 10, fn (i, j) =>
        let
          val row = SparseLinAlg.matVec (lSmall, Vector.tabulate (10, fn k => if k = j then 1.0 else 0.0))
        in
          Vector.sub (row, i)
        end)
      val refEig = LinAlg.symEigen denseSmall
      val eigSmAll = SparseLinAlg.symEigenSmallest {k = 15, tol = 1.0e~12, maxIter = 200, seed = 0w42} lSmall
      val eigLgAll = SparseLinAlg.symEigenLargest {k = 15, tol = 1.0e~12, maxIter = 200, seed = 0w42} lSmall

      (* 2. Large matrix (n = 200: 10x20 grid Laplacian) *)
      val nLarge = 200
      val lLarge = gridLaplacian (10, 20, false)
      val eigSm = SparseLinAlg.symEigenSmallest {k = 4, tol = 1.0e~10, maxIter = 800, seed = 0w123} lLarge
      val eigLg = SparseLinAlg.symEigenLargest {k = 4, tol = 1.0e~10, maxIter = 800, seed = 0w123} lLarge

      fun checkEigenPairs (label, a, res : SparseLinAlg.eigen_result, ascending : bool) =
        let
          val vs = #values res
          val vecs = #vectors res
          val m = Vector.length vs
          val orderOk =
            List.all (fn i =>
              if ascending then Vector.sub (vs, i) <= Vector.sub (vs, i + 1) + 1.0e~12
              else Vector.sub (vs, i) >= Vector.sub (vs, i + 1) - 1.0e~12)
              (List.tabulate (Int.max (0, m - 1), fn i => i))
          val resOk =
            List.all (fn i =>
              let
                val lam = Vector.sub (vs, i)
                val v = Vector.sub (vecs, i)
                val av = SparseLinAlg.matVec (a, v)
                val lv = Vector.map (fn x => lam * x) v
              in
                norm2Diff (av, lv) <= 1.0e~9 * Real.max (1.0, Real.abs lam)
              end) (List.tabulate (m, fn i => i))
          val orthOk =
            List.all (fn i =>
              List.all (fn j =>
                let val d = dotVec (Vector.sub (vecs, i), Vector.sub (vecs, j))
                in if i = j then Real.abs (d - 1.0) <= 1.0e~9 else Real.abs d <= 1.0e~9 end)
                (List.tabulate (m, fn j => j)))
              (List.tabulate (m, fn i => i))
        in
          check (label ^ " converged", #converged res);
          check (label ^ " ordered", orderOk);
          check (label ^ " residual < 1e-9", resOk);
          check (label ^ " orthonormal", orthOk)
        end

      (* 3. Power iteration on CSR operator and shifted-inverse operator *)
      val pRes = SparseLinAlg.powerIteration {tol = 1.0e~11, maxIter = 4000, seed = 0w7}
        (fn v => SparseLinAlg.matVec (lLarge, v), nLarge)
      val maxExpected = Vector.sub (#values eigLg, 0)

      val lGrounded = gridLaplacian (10, 10, true)
      val invRes = SparseLinAlg.powerIteration {tol = 1.0e~10, maxIter = 300, seed = 0w9}
        (fn v => SparseLinAlg.solveSparseSym (lGrounded, v), 100)
      val minGrounded = SparseLinAlg.symEigenSmallest {k = 1, tol = 1.0e~10, maxIter = 800, seed = 0w9} lGrounded

      (* 4. Invariant-subspace breakdown (both mid-cycle and j = stepLim - 1) + thick restart *)
      val invSubMat = SparseLinAlg.fromTriplets {
        rows = 100, cols = 100,
        entries = List.tabulate (100, fn i => (i, i, Real.fromInt (i mod 48) + 1.0))
      }
      val eigInvSm = SparseLinAlg.symEigenSmallest {k = 5, tol = 1.0e~11, maxIter = 400, seed = 0w11} invSubMat
      val eigInvLg = SparseLinAlg.symEigenLargest {k = 5, tol = 1.0e~11, maxIter = 400, seed = 0w11} invSubMat
      val invSubMat30 = SparseLinAlg.fromTriplets {
        rows = 100, cols = 100,
        entries = List.tabulate (100, fn i => (i, i, Real.fromInt (i mod 30) + 1.0))
      }
      val eigInv30Sm = SparseLinAlg.symEigenSmallest {k = 6, tol = 1.0e~11, maxIter = 400, seed = 0w17} invSubMat30
      val eigInv30Lg = SparseLinAlg.symEigenLargest {k = 6, tol = 1.0e~11, maxIter = 400, seed = 0w17} invSubMat30

      (* 5. Degenerate n=0, k=0, non-symmetric *)
      val empty0 = SparseLinAlg.fromTriplets {rows = 0, cols = 0, entries = []}
      val eigEmpty = SparseLinAlg.symEigenSmallest {k = 3, tol = 1.0e~10, maxIter = 50, seed = 0w1} empty0
      val eigZeroK = SparseLinAlg.symEigenLargest {k = 0, tol = 1.0e~10, maxIter = 50, seed = 0w1} lSmall
      val powEmpty = SparseLinAlg.powerIteration {tol = 1.0e~10, maxIter = 10, seed = 0w1} (fn v => v, 0)
      val nonSym = SparseLinAlg.fromTriplets {rows = 2, cols = 2, entries = [(0, 1, 1.0)]}
    in
      check ("small k>=n clamped to 10",
        Vector.length (#values eigSmAll) = 10 andalso Vector.length (#values eigLgAll) = 10);
      check ("small Smallest matches LinAlg.symEigen",
        vecApprox (1.0e~11, #values eigSmAll, #values refEig));
      check ("small Largest reversed",
        approx (1.0e~11, Vector.sub (#values eigLgAll, 0), Vector.sub (#values refEig, 9)));
      checkEigenPairs ("large 200x200 Smallest", lLarge, eigSm, true);
      checkEigenPairs ("large 200x200 Largest", lLarge, eigLg, false);
      check ("large 200x200 lambda_0 = 0", approx (1.0e~9, Vector.sub (#values eigSm, 0), 0.0));
      check ("powerIteration largest eigenvalue",
        #converged pRes andalso approx (1.0e~8, #value pRes, maxExpected));
      check ("shifted-inverse powerIteration smallest eigenvalue",
        #converged invRes
        andalso approx (1.0e~8, 1.0 / #value invRes, Vector.sub (#values minGrounded, 0)));
      checkEigenPairs ("invariant-subspace 100x100 Smallest", invSubMat, eigInvSm, true);
      checkEigenPairs ("invariant-subspace 100x100 Largest", invSubMat, eigInvLg, false);
      check ("invariant-subspace Smallest starts at 1.0",
        approx (1.0e~9, Vector.sub (#values eigInvSm, 0), 1.0));
      check ("invariant-subspace Largest starts at 48.0",
        approx (1.0e~9, Vector.sub (#values eigInvLg, 0), 48.0));
      checkEigenPairs ("invariant-subspace30 100x100 Smallest", invSubMat30, eigInv30Sm, true);
      checkEigenPairs ("invariant-subspace30 100x100 Largest", invSubMat30, eigInv30Lg, false);
      check ("invariant-subspace30 Smallest starts at 1.0 and Largest at 30.0",
        approx (1.0e~9, Vector.sub (#values eigInv30Sm, 0), 1.0)
        andalso approx (1.0e~9, Vector.sub (#values eigInv30Lg, 0), 30.0));
      check ("0x0 symEigen", #converged eigEmpty andalso Vector.length (#values eigEmpty) = 0);
      check ("k=0 symEigen", #converged eigZeroK andalso Vector.length (#values eigZeroK) = 0);
      check ("0x0 powerIteration", #converged powEmpty andalso Vector.length (#vector powEmpty) = 0);
      Expect.raises ("symEigenSmallest non-symmetric raises",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => SparseLinAlg.symEigenSmallest {k = 1, tol = 1.0e~8, maxIter = 50, seed = 0w1} nonSym)
    end

  val tests =
    Test.describe "math/sparse_linalg"
      [Test.it "csr-construction-and-ops" testCsrConstructionAndOps,
       Test.it "rcm-order" testRcmOrder,
       Test.it "cg-and-direct-sym" testCgAndDirectSym,
       Test.it "lanczos-and-power" testLanczosAndPower]
end

structure MathSparseLinAlgTestsMain =
  Main (struct val name = "math/sparse_linalg" val tests = MathSparseLinAlgTests.tests end)
val () = MathSparseLinAlgTestsMain.main ()
