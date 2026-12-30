(* NAG Mark 31.1 Chapter `F12` large-scale sparse eigenvalue problems
   compatibility facade covering ARPACK-style Thick-Restart Lanczos /
   Krylov-Schur, pure reverse-communication Arnoldi/FEAST drivers, FEAST
   contour integration, sparse QEP/PEP, and sparse SVD.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F12` (`f12aa`, `f12ab`, `f12ac`, `f12ad`,
   `f12fa`, `f12fb`, `f12fc`, `f12fd`, `f12fe`, `f12ja`, `f12jb`, `f12jc`,
   `f12jd`, `f12je`, `f12jf`, `f12jg`, `f12ka`, `f12kb`); `SparseEigen`. *)
signature NAG_F12 =
sig
  (* Symmetric/Hermitian eigensolver options (`SparseEigen.eigsh_options`). *)
  type eigsh_options = SparseEigen.eigsh_options

  (* General non-symmetric eigensolver options (`SparseEigen.eigs_options`). *)
  type eigs_options = SparseEigen.eigs_options

  (* Sparse SVD options (`SparseEigen.svds_options`). *)
  type svds_options = SparseEigen.svds_options

  (* Symmetric/Hermitian eigenpair result (`'a SparseEigen.eigsh_result`). *)
  type 'a eigsh_result = 'a SparseEigen.eigsh_result

  (* General non-symmetric eigenpair result (`'a SparseEigen.eigs_result`). *)
  type 'a eigs_result = 'a SparseEigen.eigs_result

  (* Sparse SVD result (`'a SparseEigen.svds_result`). *)
  type 'a svds_result = 'a SparseEigen.svds_result

  (* Reverse-communication Arnoldi options (`SparseEigen.arnoldi_options`). *)
  type arnoldi_options = SparseEigen.arnoldi_options

  (* Pure immutable reverse-communication Arnoldi state (`'a SparseEigen.arnoldi_state`). *)
  type 'a arnoldi_state = 'a SparseEigen.arnoldi_state

  (* Reverse-communication Arnoldi action (`'a SparseEigen.arnoldi_action`). *)
  type 'a arnoldi_action = 'a SparseEigen.arnoldi_action

  (* Reverse-communication Arnoldi response (`'a SparseEigen.arnoldi_response`). *)
  type 'a arnoldi_response = 'a SparseEigen.arnoldi_response

  (* FEAST contour specification (`SparseEigen.feast_contour`). *)
  type feast_contour = SparseEigen.feast_contour

  (* FEAST options (`SparseEigen.feast_options`). *)
  type feast_options = SparseEigen.feast_options

  (* Hermitian FEAST result (`'a SparseEigen.feast_hermitian_result`). *)
  type 'a feast_hermitian_result = 'a SparseEigen.feast_hermitian_result

  (* General FEAST result (`SparseEigen.feast_general_result`). *)
  type feast_general_result = SparseEigen.feast_general_result

  (* Pure immutable reverse-communication FEAST state (`SparseEigen.feast_state`). *)
  type feast_state = SparseEigen.feast_state

  (* Reverse-communication FEAST action (`SparseEigen.feast_action`). *)
  type feast_action = SparseEigen.feast_action

  (* Reverse-communication FEAST response (`SparseEigen.feast_response`). *)
  type feast_response = SparseEigen.feast_response

  (* Sparse QEP/PEP options (`SparseEigen.pep_options`). *)
  type pep_options = SparseEigen.pep_options

  (* Sparse QEP/PEP result (`SparseEigen.pep_result`). *)
  type pep_result = SparseEigen.pep_result

  (* ---- ARPACK-Style Symmetric & General Sparse Eigensolvers (`f12a*`-`f12f*`) ---- *)

  (* Default options for symmetric/Hermitian sparse eigensolvers (`f12aa`). *)
  val f12aa : eigsh_options

  (* Default symmetric/Hermitian sparse eigensolver options (`f12aa`). *)
  val nag_sparse_sym_eig_opts : eigsh_options

  (* `f12ab opts {a, b}` computes `k` eigenpairs of symmetric/Hermitian `A x = lambda B x`.

     Equivalents: NAG `f12ab` (`nag_sparse_sym_eig_solve`); `SparseEigen.eigsh`. *)
  val f12ab : eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result

  (* `nag_sparse_sym_eig_solve opts args` solves symmetric sparse eigenproblem (`f12ab`). *)
  val nag_sparse_sym_eig_solve : eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result

  (* `f12ac opts dt` starts pure reverse-communication symmetric Lanczos/Arnoldi (`f12ac`).

     Equivalents: NAG `f12ac` (`nag_sparse_sym_arnoldi_init`); `SparseEigen.arnoldiInit`. *)
  val f12ac : arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action

  (* `nag_sparse_sym_arnoldi_init opts dt` initializes symmetric reverse-comm Arnoldi (`f12ac`). *)
  val nag_sparse_sym_arnoldi_init : arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action

  (* `f12ad st resp` advances pure reverse-communication symmetric Lanczos/Arnoldi state.

     Equivalents: NAG `f12ad` (`nag_sparse_sym_arnoldi_step`); `SparseEigen.arnoldiStep`. *)
  val f12ad : 'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action

  (* `nag_sparse_sym_arnoldi_step st resp` advances symmetric reverse-comm Arnoldi (`f12ad`). *)
  val nag_sparse_sym_arnoldi_step : 'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action

  (* Default options for general non-symmetric sparse eigensolvers (`f12fa`). *)
  val f12fa : eigs_options

  (* Default general sparse eigensolver options (`f12fa`). *)
  val nag_sparse_gen_eig_opts : eigs_options

  (* `f12fb opts {a, b}` computes `k` eigenpairs of general sparse `A x = lambda B x`.

     Equivalents: NAG `f12fb` (`nag_sparse_gen_eig_solve`); `SparseEigen.eigs`. *)
  val f12fb : eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigs_result

  (* `nag_sparse_gen_eig_solve opts args` solves general sparse eigenproblem (`f12fb`). *)
  val nag_sparse_gen_eig_solve : eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigs_result

  (* `f12fc opts dt` starts pure reverse-communication general Krylov-Schur / Arnoldi.

     Equivalents: NAG `f12fc` (`nag_sparse_gen_arnoldi_init`); `SparseEigen.arnoldiInit`. *)
  val f12fc : arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action

  (* `nag_sparse_gen_arnoldi_init opts dt` starts general reverse-comm Arnoldi (`f12fc`). *)
  val nag_sparse_gen_arnoldi_init : arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action

  (* `f12fd st resp` advances pure reverse-communication general Arnoldi state.

     Equivalents: NAG `f12fd` (`nag_sparse_gen_arnoldi_step`); `SparseEigen.arnoldiStep`. *)
  val f12fd : 'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action

  (* `nag_sparse_gen_arnoldi_step st resp` advances general reverse-comm Arnoldi (`f12fd`). *)
  val nag_sparse_gen_arnoldi_step : 'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action

  (* `f12fe opts a` computes `k` singular triplets of sparse matrix `a`.

     Equivalents: NAG `f12fe` (`nag_sparse_svd`); `SparseEigen.svds`. *)
  val f12fe : svds_options -> 'a SparseMat.t -> 'a svds_result

  (* `nag_sparse_svd opts a` computes sparse SVD (`f12fe`). *)
  val nag_sparse_svd : svds_options -> 'a SparseMat.t -> 'a svds_result

  (* ---- FEAST Contour-Integration Subspace Eigensolver (`f12j*`) ---- *)

  (* Default FEAST contour-integration options (`f12ja`). *)
  val f12ja : feast_options

  (* Default FEAST options (`f12ja`). *)
  val nag_feast_default_opts : feast_options

  (* `f12jb opts {a, emin, emax}` computes all eigenvalues of Hermitian `a` in `[emin, emax]` via FEAST.

     Equivalents: NAG `f12jb` (`nag_feast_hermitian`); `SparseEigen.feastHermitian`. *)
  val f12jb : feast_options -> {a : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result

  (* `nag_feast_hermitian opts args` solves standard Hermitian FEAST (`f12jb`). *)
  val nag_feast_hermitian : feast_options -> {a : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result

  (* `f12jc opts spec` starts pure reverse-communication FEAST contour eigensolver.

     Equivalents: NAG `f12jc` (`nag_feast_rev_init`); `SparseEigen.feastInit`. *)
  val f12jc : feast_options -> {n : int, hermitian : bool, generalized : bool, contour : feast_contour} -> feast_action

  (* `nag_feast_rev_init opts spec` initializes reverse-comm FEAST (`f12jc`). *)
  val nag_feast_rev_init : feast_options -> {n : int, hermitian : bool, generalized : bool, contour : feast_contour} -> feast_action

  (* `f12jd st resp` advances pure reverse-communication FEAST state `st`.

     Equivalents: NAG `f12jd` (`nag_feast_rev_step`); `SparseEigen.feastStep`. *)
  val f12jd : feast_state -> feast_response -> feast_action

  (* `nag_feast_rev_step st resp` advances reverse-comm FEAST (`f12jd`). *)
  val nag_feast_rev_step : feast_state -> feast_response -> feast_action

  (* `f12je opts {a, b, emin, emax}` computes all eigenvalues of Hermitian pencil `(a, b)` in `[emin, emax]` via FEAST.

     Equivalents: NAG `f12je` (`nag_feast_gen_hermitian`); `SparseEigen.feastGenHermitian`. *)
  val f12je : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result

  (* `nag_feast_gen_hermitian opts args` solves generalized Hermitian FEAST (`f12je`). *)
  val nag_feast_gen_hermitian : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result

  (* `f12jf opts {a, contour}` computes all eigenvalues of general sparse `a` inside `contour` via FEAST.

     Equivalents: NAG `f12jf` (`nag_feast_general`); `SparseEigen.feastGeneral`. *)
  val f12jf : feast_options -> {a : 'a SparseMat.t, contour : feast_contour} -> feast_general_result

  (* `nag_feast_general opts args` solves general non-Hermitian FEAST (`f12jf`). *)
  val nag_feast_general : feast_options -> {a : 'a SparseMat.t, contour : feast_contour} -> feast_general_result

  (* `f12jg opts {a, b, contour}` computes all eigenvalues of general pencil `(a, b)` inside `contour` via FEAST.

     Equivalents: NAG `f12jg` (`nag_feast_gen_general`); `SparseEigen.feastGenGeneral`. *)
  val f12jg : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, contour : feast_contour} -> feast_general_result

  (* `nag_feast_gen_general opts args` solves generalized non-Hermitian FEAST (`f12jg`). *)
  val nag_feast_gen_general : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, contour : feast_contour} -> feast_general_result

  (* ---- Sparse Quadratic & Polynomial Eigenproblems (`f12k*`) ---- *)

  (* `f12ka opts {m, c, k}` solves sparse quadratic eigenproblem `(lambda^2 M + lambda C + K) x = 0`.

     Equivalents: `SparseEigen.sparseQep`. *)
  val f12ka : pep_options -> {m : 'a SparseMat.t, c : 'a SparseMat.t, k : 'a SparseMat.t} -> pep_result

  (* `nag_sparse_qep opts args` solves sparse QEP (`f12ka`). *)
  val nag_sparse_qep : pep_options -> {m : 'a SparseMat.t, c : 'a SparseMat.t, k : 'a SparseMat.t} -> pep_result

  (* `f12kb opts coeffs` solves sparse polynomial eigenproblem `(sum_j lambda^j A_j) x = 0`.

     Equivalents: `SparseEigen.sparsePep`. *)
  val f12kb : pep_options -> 'a SparseMat.t list -> pep_result

  (* `nag_sparse_pep opts coeffs` solves sparse PEP (`f12kb`). *)
  val nag_sparse_pep : pep_options -> 'a SparseMat.t list -> pep_result
end
