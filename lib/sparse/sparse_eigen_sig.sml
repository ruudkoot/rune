(* Sparse symmetric/Hermitian eigensolvers (`eigsh` Thick-Restart Lanczos and
   `lobpcg`), general non-symmetric Krylov-Schur eigensolver (`eigs`), FEAST
   contour-integration eigensolvers (`feastHermitian`, `feastGeneral`,
   `feastGenHermitian`, `feastGenGeneral`), sparse quadratic and polynomial
   eigensolvers (`sparseQep`, `sparsePep`), pure step-state reverse-communication
   ARPACK and FEAST drivers, and sparse SVD (`svds`, `svdsRandomized`).

   Equivalents: NAG Mark 31.1 `F12` (`f12ac`, `f12ad`, `f12fc`, `f12j*`),
   SciPy `scipy.sparse.linalg` (`eigsh`, `eigs`, `lobpcg`, `svds`), `ARPACK-NG`,
   `FEAST`, `PROPACK`, `SLEPc`, Julia `Arpack.jl` and `KrylovKit.jl`.

   Area: Numerical computing and statistics *)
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

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, or `NotPositiveDefinite`). *)
  val eigsh : eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result

  (* `eigshOp opts {a, bOp}` computes `k` eigenpairs of matrix-free symmetric/Hermitian `a` via Thick-Restart Lanczos.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, or `Breakdown`). *)
  val eigshOp : eigsh_options -> {a : 'a LinearOp.t, bOp : 'a LinearOp.t option} -> 'a eigsh_result

  (* `lobpcg opts {a, b, precond, x0}` computes `k` extreme eigenpairs via preconditioned LOBPCG.

     Uses `B`-orthogonal Rayleigh-Ritz via `Lapack.eighGen` over `[X, W, P]` with soft locking.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val lobpcg : lobpcg_options -> {a : 'a LinearOp.t, b : 'a LinearOp.t option, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a eigsh_result

  (* ---- General Non-Symmetric Eigensolvers ---- *)

  (* `eigs opts {a, b}` computes `k` eigenpairs of general `A x = lambda B x` via Stewart Krylov-Schur.

     Consults `SparseBackend.currentBackend().eigsF64` when `b = NONE`, `sigma = NONE`, and dtype is `F64`.
     Lifts real inputs to `C128` automatically when `sigma` has non-zero imaginary part.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, or `SingularMatrix`). *)
  val eigs : eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigs_result

  (* `eigsOp opts {a}` computes `k` eigenpairs of matrix-free `a` via Stewart Krylov-Schur.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`). *)
  val eigsOp : eigs_options -> {a : 'a LinearOp.t} -> 'a eigs_result

  (* ---- Sparse SVD & Basic Spectral Iterations ---- *)

  (* `svds opts a` computes `k` singular triplets of sparse matrix `a` via Thick-Restart Golub-Kahan-Lanczos.

     Returns `u : [m, k]`, `s : [k]` (descending for `SvdLargest`, ascending for `SvdSmallest`), and `vh : [k, n]`.

     Raises: `SparseError.Error` (`InvalidDtype`, `InvalidOption`, or `NonFiniteInput`). *)
  val svds : svds_options -> 'a SparseMat.t -> 'a svds_result

  (* `svdsOp opts linOp` computes `k` singular triplets of matrix-free `linOp` via Thick-Restart Golub-Kahan-Lanczos.

     Raises: `SparseError.Error` (`InvalidDtype`, `InvalidOption`, `NonFiniteInput`, or `UnsupportedOperation`). *)
  val svdsOp : svds_options -> 'a LinearOp.t -> 'a svds_result

  (* `svdsRandomized opts a` computes rank-`k` truncated SVD via Halko-Martinsson-Tropp QR-stabilized power iterations.

     Raises: `SparseError.Error` (`InvalidDtype`, `InvalidOption`, or `NonFiniteInput`). *)
  val svdsRandomized : {k : int, oversampling : int, nPowerIter : int, seed : Word64.word} -> 'a SparseMat.t -> {
    u : 'a Tensor.t,
    s : Tensor.f64,
    vh : 'a Tensor.t
  }

  (* `powerIteration opts linOp` computes the dominant real eigenvalue and unit eigenvector of square `linOp`.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`). *)
  val powerIteration : {tol : real, maxIter : int, seed : Word64.word} -> 'a LinearOp.t -> {
    value : real,
    vector : 'a Tensor.t,
    iterations : int,
    converged : bool
  }

  (* `inverseIteration opts a` computes the eigenvalue nearest `shift` and eigenvector of square `a`.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `InvalidOption`, `NonFiniteInput`, or `SingularMatrix`). *)
  val inverseIteration : {shift : real, tol : real, maxIter : int, seed : Word64.word} -> 'a SparseMat.t -> {
    value : real,
    vector : 'a Tensor.t,
    iterations : int,
    converged : bool
  }

  (* `subspaceIteration opts linOp` computes `k` dominant eigenpairs via QR-stabilized orthogonal subspace iteration.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`). *)
  val subspaceIteration : {k : int, tol : real, maxIter : int, seed : Word64.word} -> 'a LinearOp.t -> 'a eigsh_result

  (* ---- FEAST Contour-Integration Subspace Eigensolver (`F12` `f12j*`) ---- *)

  (* Contour quadrature rule used to integrate the FEAST spectral projector. *)
  datatype feast_quadrature =
      FeastGaussLegendre  (* Polizzi Gauss-Legendre contour nodes on semicircular/elliptic arcs. *)
    | FeastTrapezoidal    (* Midpoint trapezoidal rule achieving exponential convergence on ellipses. *)
    | FeastZolotarev      (* Optimal Zolotarev rational filter via Jacobi elliptic functions on real intervals. *)

  (* Closed spectral search region in the complex plane for FEAST eigensolvers. *)
  datatype feast_contour =
      FeastInterval of {emin : real, emax : real}                                           (* Real interval `[emin, emax]` enclosed by a circle. *)
    | FeastEllipse of {center : TensorDtype.complex128, rx : real, ry : real, angle : real} (* Rotated ellipse centered at `center` with semi-axes `rx`, `ry`. *)
    | FeastPolygon of TensorDtype.complex128 list                                           (* Counterclockwise simple closed polygon (`>= 3` vertices). *)

  (* Linear solver backend used for shifted systems `(z_k B - A) X = B Y` in FEAST. *)
  datatype feast_linear_solver =
      FeastDirectLu                                              (* Direct shifted `SparseLu` factorized once and reused across iterations. *)
    | FeastDirectLdlt                                            (* Shifted `SparseLdlt` for real Hermitian shifts, falling back to `SparseLu`. *)
    | FeastIterative of {tol : real, maxIter : int, restart : int} (* Matrix-free shifted GMRES via `SparseKrylov.gmres`. *)

  (* Configuration options for FEAST contour-integration eigensolvers. *)
  type feast_options = {
    m0 : int,                           (* Initial subspace dimension guess `>= 1` (should exceed expected eigenvalue count). *)
    numNodes : int,                     (* Quadrature nodes per half-contour (Hermitian) or full contour/edge. *)
    quadrature : feast_quadrature,      (* Contour quadrature rule (`FeastGaussLegendre`, `FeastTrapezoidal`, or `FeastZolotarev`). *)
    linearSolver : feast_linear_solver, (* Shifted linear system solver (`FeastDirectLu`, `FeastDirectLdlt`, or `FeastIterative`). *)
    tol : real,                         (* Relative eigenpair residual convergence tolerance `>= 0.0`. *)
    maxIter : int,                      (* Maximum FEAST subspace refinement iterations `>= 1`. *)
    adaptive : bool,                    (* Automatically enlarge subspace `m0` if eigenvalue count fills subspace. *)
    seed : Word64.word,                 (* Deterministic SplitMix64 seed for initial trial subspace `Y`. *)
    limits : SparseLimits.t             (* Resource limits guarding dense subspace size and shifted factor fill. *)
  }

  (* Default FEAST options (`m0 = 12`, `numNodes = 8`, `FeastGaussLegendre`, `FeastDirectLu`, `tol = 1e-10`, `maxIter = 20`, `adaptive = true`). *)
  val defaultFeastOptions : feast_options

  (* Result record returned by Hermitian FEAST eigensolvers (`feastHermitian`, `feastGenHermitian`). *)
  type 'a feast_hermitian_result = {
    values : Tensor.f64,     (* Real eigenvalues `[count]` inside `[emin, emax]` sorted ascending. *)
    vectors : 'a Tensor.t,   (* Column eigenvectors `[n, count]` matching `a`'s dtype. *)
    residuals : Tensor.f64,  (* True residual norms `||A v_i - lambda_i B v_i||_2` of shape `[count]`. *)
    count : int,             (* Number of eigenvalues found inside `[emin, emax]` (including multiplicities). *)
    subspaceDim : int,       (* Final subspace dimension used (may exceed initial `m0` when `adaptive = true`). *)
    iterations : int,        (* Number of FEAST subspace iterations executed. *)
    converged : bool         (* `true` iff all eigenvalues inside the interval reached `tol`. *)
  }

  (* Result record returned by general non-Hermitian and reverse-communication FEAST eigensolvers. *)
  type feast_general_result = {
    values : Tensor.c128,    (* Complex eigenvalues `[count]` inside the search contour. *)
    vectors : Tensor.c128,   (* Complex column eigenvectors `[n, count]`. *)
    residuals : Tensor.f64,  (* True residual norms `||A v_i - lambda_i B v_i||_2` of shape `[count]`. *)
    count : int,             (* Number of eigenvalues found inside the contour. *)
    subspaceDim : int,       (* Final subspace dimension used. *)
    iterations : int,        (* Number of FEAST subspace iterations executed. *)
    converged : bool         (* `true` iff all eigenvalues inside the contour reached `tol`. *)
  }

  (* `feastHermitian opts {a, emin, emax}` computes all eigenvalues of symmetric/Hermitian `a` in `[emin, emax]` via FEAST.

     Uses conjugate-pair halving for real symmetric matrices and `SparseLu.solveH`
     reuse for complex Hermitian matrices.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `InvalidOption`,
     `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `LimitExceeded`, or `SingularMatrix`). *)
  val feastHermitian : feast_options -> {a : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result

  (* `feastGenHermitian opts {a, b, emin, emax}` computes all eigenvalues of `A x = lambda B x` in `[emin, emax]` via FEAST.

     Requires symmetric/Hermitian `a` and SPD/HPD `b`.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `LimitExceeded`, or `SingularMatrix`). *)
  val feastGenHermitian : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result

  (* `feastGeneral opts {a, contour}` computes all eigenvalues of general sparse `a` inside `contour` via FEAST.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `InvalidOption`,
     `NonFiniteInput`, `LimitExceeded`, or `SingularMatrix`). *)
  val feastGeneral : feast_options -> {a : 'a SparseMat.t, contour : feast_contour} -> feast_general_result

  (* `feastGenGeneral opts {a, b, contour}` computes all eigenvalues of general pencil `(a, b)` inside `contour` via FEAST.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, `LimitExceeded`, or `SingularMatrix`). *)
  val feastGenGeneral : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, contour : feast_contour} -> feast_general_result

  (* Opaque pure immutable step-state handle for reverse-communication FEAST (`f12jc`/`f12jd`). *)
  type feast_state

  (* Caller action requested by pure reverse-communication `feastInit` and `feastStep`. *)
  datatype feast_action =
      FeastNeedFactorize of {
        state : feast_state,           (* Next immutable FEAST state awaiting `FeastFactorized`. *)
        nodeIndex : int,               (* Quadrature node index `0 .. numFactorNodes - 1`. *)
        shift : TensorDtype.complex128 (* Complex shift `z_k` for `(z_k B - A)`. *)
      }
    | FeastNeedSolve of {
        state : feast_state,           (* Next immutable FEAST state awaiting `FeastSolved`. *)
        nodeIndex : int,               (* Quadrature node index identifying the shifted factor. *)
        shift : TensorDtype.complex128,(* Complex shift `z_k`. *)
        adjoint : bool,                (* If `true`, solve `(z_k B - A)^H X = rhs`; else `(z_k B - A) X = rhs`. *)
        rhs : Tensor.c128              (* Dense complex right-hand side matrix `[n, m0]`. *)
      }
    | FeastNeedMatMulA of {
        state : feast_state,           (* Next immutable FEAST state awaiting `FeastMatMulResult`. *)
        vectors : Tensor.c128          (* Dense complex block `[n, r]` for which caller computes `A * vectors`. *)
      }
    | FeastNeedMatMulB of {
        state : feast_state,           (* Next immutable FEAST state awaiting `FeastMatMulResult`. *)
        vectors : Tensor.c128          (* Dense complex block `[n, r]` for which caller computes `B * vectors`. *)
      }
    | FeastDone of feast_general_result (* Final converged or terminated FEAST result. *)

  (* Caller response answering the previous `feast_action`. *)
  datatype feast_response =
      FeastFactorized                 (* Confirms `(z_k B - A)` was factorized for `FeastNeedFactorize`. *)
    | FeastSolved of Tensor.c128      (* Solution matrix `X : [n, m0]` answering `FeastNeedSolve`. *)
    | FeastMatMulResult of Tensor.c128 (* Matrix product `A * V` or `B * V` answering `FeastNeedMatMulA`/`B`. *)

  (* `feastInit opts spec` initializes a pure immutable reverse-communication FEAST driver (`f12jc`).

     Raises: `SparseError.Error` (`InvalidOption` or `LimitExceeded`). *)
  val feastInit : feast_options -> {n : int, hermitian : bool, generalized : bool, contour : feast_contour} -> feast_action

  (* `feastStep st resp` advances immutable FEAST state `st` with caller response `resp` (`f12jd`).

     Raises: `SparseError.Error` (`InvalidOption` or `DimensionMismatch`). *)
  val feastStep : feast_state -> feast_response -> feast_action

  (* ---- Sparse Quadratic & Polynomial Eigenproblems (`F12`) ---- *)

  (* Linearization backend for `sparseQep` and `sparsePep`. *)
  datatype pep_solver =
      PepShiftInvert of TensorDtype.complex128                         (* Companion Schur-complement shift-invert `eigsOp` around `sigma`. *)
    | PepFeast of {contour : feast_contour, feastOpts : feast_options} (* Contour-integration FEAST on companion pencil. *)

  (* Configuration options for sparse quadratic and polynomial eigensolvers. *)
  type pep_options = {
    k : int,                 (* Number of desired eigenpairs (`>= 1`) for `PepShiftInvert`. *)
    which : which_gen,       (* Spectrum ordering selector (`LM`, `SM`, `LR`, `SR`, `LI`, `SI`). *)
    tol : real,              (* Residual convergence tolerance `>= 0.0`. *)
    maxIter : int,           (* Maximum solver cycles `>= 1`. *)
    ncv : int option,        (* Optional Krylov subspace dimension for `PepShiftInvert`. *)
    solver : pep_solver,     (* Companion solver strategy (`PepShiftInvert` or `PepFeast`). *)
    seed : Word64.word,      (* Deterministic SplitMix64 seed. *)
    limits : SparseLimits.t  (* Resource limits guarding companion matrix and factorization size. *)
  }

  (* Default sparse QEP/PEP options (`k = 6`, `LM`, `tol = 1e-8`, `maxIter = 500`, `PepShiftInvert (0 + 0i)`). *)
  val defaultPepOptions : pep_options

  (* Result record returned by `sparseQep` and `sparsePep`. *)
  type pep_result = {
    values : Tensor.c128,         (* Computed eigenvalues `[m]`. *)
    vectors : Tensor.c128,        (* Unit right eigenvectors `[n, m]` of the original polynomial problem. *)
    residuals : Tensor.f64,       (* Polynomial residual norms `||P(lambda_i) x_i||_2` of shape `[m]`. *)
    backwardErrors : Tensor.f64,  (* Tisseur normalized backward errors `[m]`. *)
    iterations : int,             (* Total outer iterations executed. *)
    nconv : int,                  (* Number of eigenpairs meeting tolerance `tol`. *)
    converged : bool              (* `true` iff target eigenpairs converged. *)
  }

  (* `sparseQep opts {m, c, k}` solves sparse quadratic eigenproblem `(lambda^2 M + lambda C + K) x = 0`.

     Uses companion linearization with `n x n` Schur-complement shift-invert `eigsOp`
     or companion FEAST contour integration.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, `LimitExceeded`, or `SingularMatrix`). *)
  val sparseQep : pep_options -> {m : 'a SparseMat.t, c : 'a SparseMat.t, k : 'a SparseMat.t} -> pep_result

  (* `sparsePep opts coeffs` solves sparse polynomial eigenproblem `(sum_j lambda^j A_j) x = 0` for `[A_0, ..., A_d]`.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, `LimitExceeded`, or `SingularMatrix`). *)
  val sparsePep : pep_options -> 'a SparseMat.t list -> pep_result

  (* ---- Pure Step-State Reverse-Communication ARPACK-Style Driver (`f12ac`/`f12ad`/`f12fc`) ---- *)

  (* Configuration options for pure step-state reverse-communication Arnoldi / Lanczos. *)
  type arnoldi_options = {
    n : int,                                (* Problem dimension `n >= 1`. *)
    k : int,                                (* Desired number of eigenpairs `1 <= k < n` (or `k = n`). *)
    which : which_gen,                      (* Target spectrum selector (`LM`, `SM`, `LR`, `SR`, `LI`, `SI`). *)
    symmetric : bool,                       (* If `true`, run symmetric/Hermitian Lanczos; else general Krylov-Schur. *)
    generalized : bool,                     (* If `true`, request `ArnoldiNeedB` for `B`-inner-product orthogonalization. *)
    tol : real,                             (* Relative Ritz residual tolerance `>= 0.0`. *)
    maxIter : int,                          (* Maximum restart cycles `>= 1`. *)
    ncv : int option,                       (* Krylov subspace dimension (`k < ncv <= n` when `n > k`). *)
    sigma : TensorDtype.complex128 option,  (* Optional shift-invert shift `sigma` back-transforming `lambda = sigma + 1/mu`. *)
    seed : Word64.word,                     (* Deterministic SplitMix64 seed for starting vector and breakdown restarts. *)
    limits : SparseLimits.t                 (* Resource limits guarding basis size. *)
  }

  (* `defaultArnoldiOptions n` returns default reverse-communication Arnoldi options for dimension `n`. *)
  val defaultArnoldiOptions : int -> arnoldi_options

  (* Opaque pure immutable reverse-communication Arnoldi / Lanczos state (zero `ref`s). *)
  type 'a arnoldi_state

  (* Caller action requested by `arnoldiInit` and `arnoldiStep` (maps to NAG `f12ac`/`f12fc` `irevcm`). *)
  datatype 'a arnoldi_action =
      ArnoldiNeedOp of {
        state : 'a arnoldi_state,  (* Next immutable state awaiting `ArnoldiOpResult`. *)
        input : 'a Tensor.t        (* Vector `x` for which caller computes `y = OP * x`. *)
      }
    | ArnoldiNeedB of {
        state : 'a arnoldi_state,  (* Next immutable state awaiting `ArnoldiBResult`. *)
        input : 'a Tensor.t        (* Vector `x` for which caller computes `y = B * x`. *)
      }
    | ArnoldiDone of 'a eigs_result (* Final eigenpair result record. *)

  (* Caller response fulfilling `ArnoldiNeedOp` or `ArnoldiNeedB`. *)
  datatype 'a arnoldi_response =
      ArnoldiOpResult of 'a Tensor.t  (* Vector `y = OP * x` answering `ArnoldiNeedOp`. *)
    | ArnoldiBResult of 'a Tensor.t   (* Vector `y = B * x` answering `ArnoldiNeedB`. *)

  (* `arnoldiInit opts dt` starts a pure immutable reverse-communication Arnoldi/Lanczos driver (`f12ac`/`f12fc`).

     Raises: `SparseError.Error` (`InvalidDtype`, `InvalidOption`, or `LimitExceeded`). *)
  val arnoldiInit : arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action

  (* `arnoldiStep st resp` advances immutable Arnoldi state `st` with caller response `resp` (`f12ad`).

     Raises: `SparseError.Error` (`InvalidOption`, `InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val arnoldiStep : 'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action
end
