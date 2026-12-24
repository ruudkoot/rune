(* Sparse symmetric/Hermitian eigensolvers (`eigsh` Thick-Restart Lanczos and
   `lobpcg`), general non-symmetric Krylov-Schur eigensolver (`eigs`), and
   sparse SVD (`svds` Thick-Restart Golub-Kahan-Lanczos and `svdsRandomized`)
   across `F64`, `F32`, `C128`, and `C64`.

   External equivalents: SciPy scipy.sparse.linalg (`eigsh`, `eigs`, `lobpcg`,
   `svds`), ARPACK-NG, PROPACK, SLEPc, Julia Arpack.jl and KrylovKit.jl.

   Area: Mathematics, time, and finance *)
signature SPARSE_EIGEN =
sig
  (* Target spectrum region for symmetric/Hermitian eigensolvers (`eigsh`). *)
  datatype which_sym =
      LargestMag   (* Largest eigenvalues by magnitude `|lambda|` (or closest to `sigma` in shift-invert). *)
    | SmallestMag  (* Smallest eigenvalues by magnitude `|lambda|`. *)
    | LargestAlg   (* Largest algebraic eigenvalues `lambda`. *)
    | SmallestAlg  (* Smallest algebraic eigenvalues `lambda`. *)
    | BothEnds     (* Alternating largest and smallest algebraic eigenvalues. *)

  (* Target spectrum region for general non-symmetric eigensolvers (`eigs`). *)
  datatype which_gen =
      LM  (* Largest magnitude `|lambda|` (or closest to `sigma` when shift-inverted). *)
    | SM  (* Smallest magnitude `|lambda|`. *)
    | LR  (* Largest real part `Re(lambda)`. *)
    | SR  (* Smallest real part `Re(lambda)`. *)
    | LI  (* Largest imaginary part `Im(lambda)`. *)
    | SI  (* Smallest imaginary part `Im(lambda)`. *)

  (* Spectral transformation mode for generalized symmetric/Hermitian eigenproblems `A x = lambda B x`. *)
  datatype gen_mode =
      ModeRegular              (* Standard or generalized `B^-1 A` mode without spectral shift. *)
    | ModeShiftInvert of real  (* Shift-and-invert `(A - sigma B)^-1 B` targeting eigenvalues near `sigma`. *)
    | ModeBuckling of real     (* Buckling mode `(K - sigma K_G)^-1 K` for SPD `K`. *)
    | ModeCayley of real       (* Cayley spectral transformation `(A - sigma B)^-1 (A + sigma B)`. *)

  (* Configuration options for Thick-Restart Lanczos (`eigsh` and `eigshOp`). *)
  type eigsh_options = {
    k : int,             (* Number of desired eigenpairs (`>= 1`). *)
    which : which_sym,   (* Target spectrum selector. *)
    tol : real,          (* Relative convergence tolerance (`>= 0.0`). *)
    maxIter : int,       (* Maximum restart cycles (`>= 1`). *)
    ncv : int option,    (* Krylov subspace dimension (`k < ncv <= n` when `n > k`). *)
    mode : gen_mode,     (* Spectral transformation mode. *)
    seed : Word64.word   (* Deterministic SplitMix64 seed for starting vector and restarts. *)
  }

  (* Configuration options for preconditioned block `lobpcg`. *)
  type lobpcg_options = {
    k : int,             (* Number of desired eigenpairs (`>= 1`). *)
    largest : bool,      (* If `true`, compute largest eigenvalues; otherwise smallest algebraic eigenvalues. *)
    tol : real,          (* Residual convergence tolerance (`>= 0.0`). *)
    maxIter : int,       (* Maximum block gradient iterations (`>= 1`). *)
    seed : Word64.word   (* Deterministic SplitMix64 seed when `x0 = NONE`. *)
  }

  (* Configuration options for Krylov-Schur (`eigs` and `eigsOp`). *)
  type eigs_options = {
    k : int,                                (* Number of desired eigenpairs (`>= 1`). *)
    which : which_gen,                      (* Target spectrum selector (`LM`, `SM`, `LR`, `SR`, `LI`, `SI`). *)
    tol : real,                             (* Relative convergence tolerance (`>= 0.0`). *)
    maxIter : int,                          (* Maximum Krylov-Schur restart cycles (`>= 1`). *)
    ncv : int option,                       (* Krylov subspace dimension. *)
    sigma : TensorDtype.complex128 option,  (* Optional shift for shift-invert `(A - sigma B)^-1 B`. *)
    seed : Word64.word                      (* Deterministic SplitMix64 seed for starting vector and restarts. *)
  }

  (* Target singular value spectrum selector for `svds` and `svdsOp`. *)
  datatype svd_which =
      SvdLargest   (* Compute the `k` largest singular triplets sorted descending. *)
    | SvdSmallest  (* Compute the `k` smallest singular triplets sorted ascending. *)

  (* Configuration options for Thick-Restart Golub-Kahan-Lanczos SVD (`svds` and `svdsOp`). *)
  type svds_options = {
    k : int,             (* Number of desired singular triplets (`>= 1`). *)
    which : svd_which,   (* Largest or smallest singular triplets. *)
    tol : real,          (* Convergence tolerance (`>= 0.0`). *)
    maxIter : int,       (* Maximum restart cycles (`>= 1`). *)
    ncv : int option,    (* Bidiagonal Krylov subspace dimension. *)
    seed : Word64.word   (* Deterministic SplitMix64 seed. *)
  }

  (* Symmetric/Hermitian eigensolver result containing real eigenvalues and `[n, k]` eigenvectors. *)
  type 'a eigsh_result = {
    values : Tensor.f64,     (* Real eigenvalues `[k]`. *)
    vectors : 'a Tensor.t,   (* Column eigenvectors `[n, k]`. *)
    residuals : Tensor.f64,  (* True residual norms `||A v_i - lambda_i B v_i||_2` of shape `[k]`. *)
    iterations : int,        (* Number of restart cycles or iterations executed. *)
    nconv : int,             (* Number of eigenpairs satisfying tolerance `tol`. *)
    converged : bool         (* `true` iff `nconv >= k`. *)
  }

  (* General non-symmetric eigensolver result containing `c128` eigenvalues and `[n, k]` eigenvectors. *)
  type 'a eigs_result = {
    values : Tensor.c128,    (* Complex eigenvalues `[k]`. *)
    vectors : Tensor.c128,   (* Complex column eigenvectors `[n, k]`. *)
    residuals : Tensor.f64,  (* True residual norms `||A v_i - lambda_i B v_i||_2` of shape `[k]`. *)
    iterations : int,        (* Number of Krylov-Schur cycles executed. *)
    nconv : int,             (* Number of eigenpairs satisfying tolerance `tol`. *)
    converged : bool         (* `true` iff `nconv >= k`. *)
  }

  (* Sparse SVD result containing `u : [m, k]`, `s : [k]`, and `vh : [k, n]`. *)
  type 'a svds_result = {
    u : 'a Tensor.t,         (* Left singular vectors `[m, k]`. *)
    s : Tensor.f64,          (* Singular values `[k]`. *)
    vh : 'a Tensor.t,        (* Conjugate-transpose right singular vectors `[k, n]`. *)
    residuals : Tensor.f64,  (* Combined singular triplet residual norms `[k]`. *)
    iterations : int,        (* Number of bidiagonal restart cycles executed. *)
    nconv : int,             (* Number of singular triplets satisfying tolerance `tol`. *)
    converged : bool         (* `true` iff `nconv >= k`. *)
  }

  (* Default `eigsh` options (`k = 6`, `LargestMag`, `tol = 1e-8`, `maxIter = 1000`, `ModeRegular`). *)
  val defaultEigshOptions : eigsh_options

  (* Default `lobpcg` options (`k = 6`, `largest = true`, `tol = 1e-8`, `maxIter = 200`). *)
  val defaultLobpcgOptions : lobpcg_options

  (* Default `eigs` options (`k = 6`, `LM`, `tol = 1e-8`, `maxIter = 1000`, `sigma = NONE`). *)
  val defaultEigsOptions : eigs_options

  (* Default `svds` options (`k = 6`, `SvdLargest`, `tol = 1e-8`, `maxIter = 1000`). *)
  val defaultSvdsOptions : svds_options

  (* ---- Symmetric / Hermitian Eigensolvers ---- *)

  (* `eigsh opts {a, b}` computes `k` eigenpairs of symmetric/Hermitian `A x = lambda B x` via Thick-Restart Lanczos.

     Consults `SparseBackend.currentBackend().eigshF64` when `b = NONE`, `mode = ModeRegular`,
     and dtype is `F64`. In `ModeShiftInvert sigma`, `LargestMag` targets eigenvalues closest to `sigma`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, or `NotPositiveDefinite`). *)
  val eigsh : eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result

  (* `eigshOp opts {a, bOp}` computes `k` eigenpairs of matrix-free symmetric/Hermitian `a` via Thick-Restart Lanczos.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, or `Breakdown`). *)
  val eigshOp : eigsh_options -> {a : 'a LinearOp.t, bOp : 'a LinearOp.t option} -> 'a eigsh_result

  (* `lobpcg opts {a, b, precond, x0}` computes `k` extreme eigenpairs via preconditioned LOBPCG.

     Uses `B`-orthogonal Rayleigh-Ritz via `Lapack.eighGen` over `[X, W, P]` with soft locking.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val lobpcg : lobpcg_options -> {a : 'a LinearOp.t, b : 'a LinearOp.t option, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a eigsh_result

  (* ---- General Non-Symmetric Eigensolvers ---- *)

  (* `eigs opts {a, b}` computes `k` eigenpairs of general `A x = lambda B x` via Stewart Krylov-Schur.

     Consults `SparseBackend.currentBackend().eigsF64` when `b = NONE`, `sigma = NONE`, and dtype is `F64`.
     Lifts real inputs to `C128` automatically when `sigma` has non-zero imaginary part.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, or `SingularMatrix`). *)
  val eigs : eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigs_result

  (* `eigsOp opts {a}` computes `k` eigenpairs of matrix-free `a` via Stewart Krylov-Schur.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`). *)
  val eigsOp : eigs_options -> {a : 'a LinearOp.t} -> 'a eigs_result

  (* ---- Sparse SVD & Basic Spectral Iterations ---- *)

  (* `svds opts a` computes `k` singular triplets of sparse matrix `a` via Thick-Restart Golub-Kahan-Lanczos.

     Returns `u : [m, k]`, `s : [k]` (descending for `SvdLargest`, ascending for `SvdSmallest`), and `vh : [k, n]`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `InvalidOption`, or `NonFiniteInput`). *)
  val svds : svds_options -> 'a SparseMat.t -> 'a svds_result

  (* `svdsOp opts linOp` computes `k` singular triplets of matrix-free `linOp` via Thick-Restart Golub-Kahan-Lanczos.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `InvalidOption`, `NonFiniteInput`, or `UnsupportedOperation`). *)
  val svdsOp : svds_options -> 'a LinearOp.t -> 'a svds_result

  (* `svdsRandomized opts a` computes rank-`k` truncated SVD via Halko-Martinsson-Tropp QR-stabilized power iterations.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `InvalidOption`, or `NonFiniteInput`). *)
  val svdsRandomized : {k : int, oversampling : int, nPowerIter : int, seed : Word64.word} -> 'a SparseMat.t -> {
    u : 'a Tensor.t,
    s : Tensor.f64,
    vh : 'a Tensor.t
  }

  (* `powerIteration opts linOp` computes the dominant real eigenvalue and unit eigenvector of square `linOp`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`). *)
  val powerIteration : {tol : real, maxIter : int, seed : Word64.word} -> 'a LinearOp.t -> {
    value : real,
    vector : 'a Tensor.t,
    iterations : int,
    converged : bool
  }

  (* `inverseIteration opts a` computes the eigenvalue nearest `shift` and eigenvector of square `a`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `InvalidOption`, `NonFiniteInput`, or `SingularMatrix`). *)
  val inverseIteration : {shift : real, tol : real, maxIter : int, seed : Word64.word} -> 'a SparseMat.t -> {
    value : real,
    vector : 'a Tensor.t,
    iterations : int,
    converged : bool
  }

  (* `subspaceIteration opts linOp` computes `k` dominant eigenpairs via QR-stabilized orthogonal subspace iteration.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`). *)
  val subspaceIteration : {k : int, tol : real, maxIter : int, seed : Word64.word} -> 'a LinearOp.t -> 'a eigsh_result
end
