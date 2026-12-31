(* NAG Mark 31.1 Chapter `F11` large-scale sparse linear systems compatibility
   facade covering direct sparse LU/Cholesky, ILU/IC/AMG/Additive Schwarz
   preconditioners, Krylov iterative solvers, pure reverse-communication
   drivers, and CS/SCS matrix-vector utilities.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F11` (`f11bd`, `f11be`, `f11bf`, `f11da`,
   `f11db`, `f11dc`, `f11dd`, `f11de`, `f11gd`, `f11ge`, `f11gf`, `f11ja`,
   `f11jb`, `f11jc`, `f11md`, `f11me`, `f11mf`, `f11mg`, `f11xa`, `f11xb`,
   `f11xe`, `f11za`, `f11zb`); `SparseLu`, `SparseChol`, `SparseDirect`,
   `SparsePrecond`, `SparseKrylov`, `SparseKrylovRev`. *)
signature NAG_F11 =
sig
  (* Sparse LU options (`SparseLu.options`). *)
  type lu_options = SparseLu.options

  (* Sparse LU numeric factor (`'a SparseLu.factor`). *)
  type 'a lu_factor = 'a SparseLu.factor

  (* Sparse Cholesky options (`SparseChol.options`). *)
  type chol_options = SparseChol.options

  (* Sparse Cholesky numeric factor (`'a SparseChol.factor`). *)
  type 'a chol_factor = 'a SparseChol.factor

  (* Preconditioner specification (`SparsePrecond.precond_spec`). *)
  type precond_spec = SparsePrecond.precond_spec

  (* Additive / Restricted Schwarz options (`SparsePrecond.schwarz_options`). *)
  type schwarz_options = SparsePrecond.schwarz_options

  (* Opaque Schwarz preconditioner handle (`'a SparsePrecond.schwarz_precond`). *)
  type 'a schwarz_precond = 'a SparsePrecond.schwarz_precond

  (* Krylov solver options (`SparseKrylov.options`). *)
  type krylov_options = SparseKrylov.options

  (* Krylov solve result (`'a SparseKrylov.solve_result`). *)
  type 'a solve_result = 'a SparseKrylov.solve_result

  (* Reverse-communication Krylov method (`SparseKrylovRev.method`). *)
  type rev_method = SparseKrylovRev.method

  (* Reverse-communication options (`SparseKrylovRev.options`). *)
  type rev_options = SparseKrylovRev.options

  (* Pure immutable reverse-communication state (`'a SparseKrylovRev.state`). *)
  type 'a rev_state = 'a SparseKrylovRev.state

  (* Reverse-communication requested action (`'a SparseKrylovRev.action`). *)
  type 'a rev_action = 'a SparseKrylovRev.action

  (* Reverse-communication caller response (`'a SparseKrylovRev.response`). *)
  type 'a rev_response = 'a SparseKrylovRev.response

  (* ---- Direct Sparse Solvers & Condition Estimation (`f11m*`, `f11j*`) ---- *)

  (* `f11md opts a` computes symbolic and numeric sparse LU factorization of `a`.

     Equivalents: NAG `f11md` (`nag_sparse_lu_factor`); `SparseLu.analyze` / `SparseLu.factorize`. *)
  val f11md : lu_options -> 'a SparseMat.t -> 'a lu_factor

  (* `nag_sparse_lu_factor opts a` computes sparse LU factorization (`f11md`). *)
  val nag_sparse_lu_factor : lu_options -> 'a SparseMat.t -> 'a lu_factor

  (* `f11me opts (a, b)` factorizes `a` via sparse LU and solves `A x = b`.

     Equivalents: NAG `f11me` (`nag_sparse_lu_solve`); `SparseLu.solve`. *)
  val f11me : lu_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_sparse_lu_solve opts (a, b)` solves `A x = b` via sparse LU (`f11me`). *)
  val nag_sparse_lu_solve : lu_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `f11mf (fac, b)` solves `A x = b` using an existing sparse LU factor `fac`.

     Equivalents: NAG `f11mf` (`nag_sparse_lu_solve_with`); `SparseLu.solveVec`. *)
  val f11mf : 'a lu_factor * 'a Tensor.t -> 'a Tensor.t

  (* `nag_sparse_lu_solve_with (fac, b)` solves with sparse LU factor (`f11mf`). *)
  val nag_sparse_lu_solve_with : 'a lu_factor * 'a Tensor.t -> 'a Tensor.t

  (* `f11mg a` estimates the 1-norm condition number `kappa_1(A)` of sparse square `a`.

     Equivalents: NAG `f11mg` (`nag_sparse_condest`); `SparseDirect.condest`. *)
  val f11mg : 'a SparseMat.t -> real

  (* `nag_sparse_condest a` estimates sparse 1-norm condition number (`f11mg`). *)
  val nag_sparse_condest : 'a SparseMat.t -> real

  (* `f11ja opts a` computes sparse Cholesky factorization of SPD/HPD `a`.

     Equivalents: NAG `f11ja` (`nag_sparse_chol_factor`); `SparseChol.analyze` / `SparseChol.factorize`. *)
  val f11ja : chol_options -> 'a SparseMat.t -> 'a chol_factor

  (* `nag_sparse_chol_factor opts a` computes sparse Cholesky factorization (`f11ja`). *)
  val nag_sparse_chol_factor : chol_options -> 'a SparseMat.t -> 'a chol_factor

  (* `f11jb opts (a, b)` solves SPD/HPD sparse system `A x = b` via Cholesky.

     Equivalents: NAG `f11jb` (`nag_sparse_chol_solve`); `SparseChol.solve`. *)
  val f11jb : chol_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_sparse_chol_solve opts (a, b)` solves SPD/HPD system via Cholesky (`f11jb`). *)
  val nag_sparse_chol_solve : chol_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* ---- Preconditioners (ILU, IC, AMG, Additive / Restricted Schwarz) ---- *)

  (* `f11da spec a` builds preconditioner `M^-1` specified by `spec` for square `a`.

     Equivalents: NAG `f11da` (`nag_sparse_precond_build`); `SparsePrecond.build`. *)
  val f11da : precond_spec -> 'a SparseMat.t -> 'a LinearOp.t

  (* `nag_sparse_precond_build spec a` builds sparse preconditioner (`f11da`). *)
  val nag_sparse_precond_build : precond_spec -> 'a SparseMat.t -> 'a LinearOp.t

  (* `f11dd opts a` constructs an overlapping Additive/Restricted Schwarz preconditioner for `a`.

     Equivalents: NAG `f11dd` (`nag_sparse_schwarz_setup`); `SparsePrecond.setupSchwarz`. *)
  val f11dd : schwarz_options -> 'a SparseMat.t -> 'a schwarz_precond

  (* `nag_sparse_schwarz_setup opts a` builds Additive/Restricted Schwarz preconditioner (`f11dd`). *)
  val nag_sparse_schwarz_setup : schwarz_options -> 'a SparseMat.t -> 'a schwarz_precond

  (* `f11de (sp, b)` applies Schwarz preconditioner `sp` to vector `b`.

     Equivalents: NAG `f11de` (`nag_sparse_schwarz_solve`); `SparsePrecond.schwarzSolve`. *)
  val f11de : 'a schwarz_precond * 'a Tensor.t -> 'a Tensor.t

  (* `nag_sparse_schwarz_solve (sp, b)` applies Schwarz preconditioner (`f11de`). *)
  val nag_sparse_schwarz_solve : 'a schwarz_precond * 'a Tensor.t -> 'a Tensor.t

  (* ---- Black-Box & Reverse-Communication Krylov Solvers (`f11b*`, `f11g*`, `f11d*`) ---- *)

  (* `f11db opts args` solves general sparse system `A x = b` via restarted GMRES.

     Equivalents: NAG `f11db` (`nag_sparse_gmres`); `SparseKrylov.gmres`. *)
  val f11db : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `nag_sparse_gmres opts args` solves general system via GMRES (`f11db`). *)
  val nag_sparse_gmres : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `f11dc opts args` solves general sparse system `A x = b` via Bi-CGSTAB(`ell`).

     Equivalents: NAG `f11dc` (`nag_sparse_bicgstabl`); `SparseKrylov.bicgstabL`. *)
  val f11dc : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `nag_sparse_bicgstabl opts args` solves general system via Bi-CGSTAB(`ell`) (`f11dc`). *)
  val nag_sparse_bicgstabl : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `f11jc opts args` solves symmetric/Hermitian SPD system `A x = b` via Preconditioned CG.

     Equivalents: NAG `f11jc` (`nag_sparse_cg`); `SparseKrylov.cg`. *)
  val f11jc : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `nag_sparse_cg opts args` solves SPD/HPD system via CG (`f11jc`). *)
  val nag_sparse_cg : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `f11bd opts {b, x0}` initializes pure reverse-communication non-symmetric Krylov solver (`Rgmres`/`Cgs`/`BiCgStabL`/`Tfqmr`).

     Equivalents: NAG `f11bd` (`nag_sparse_nonsym_rev_init`); `SparseKrylovRev.init`. *)
  val f11bd : rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a rev_action

  (* `nag_sparse_nonsym_rev_init opts args` starts non-symmetric reverse-comm solver (`f11bd`). *)
  val nag_sparse_nonsym_rev_init : rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a rev_action

  (* `f11be st resp` advances non-symmetric reverse-communication Krylov state `st`.

     Equivalents: NAG `f11be` (`nag_sparse_nonsym_rev_step`); `SparseKrylovRev.step`. *)
  val f11be : 'a rev_state -> 'a rev_response -> 'a rev_action

  (* `nag_sparse_nonsym_rev_step st resp` steps non-symmetric reverse-comm solver (`f11be`). *)
  val nag_sparse_nonsym_rev_step : 'a rev_state -> 'a rev_response -> 'a rev_action

  (* `f11bf st` inspects `{iteration, residualNorm, solution}` of a reverse-communication Krylov state.

     Equivalents: NAG `f11bf` (`nag_sparse_nonsym_rev_monitor`). *)
  val f11bf : 'a rev_state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}

  (* `nag_sparse_nonsym_rev_monitor st` inspects non-symmetric reverse-comm state (`f11bf`). *)
  val nag_sparse_nonsym_rev_monitor : 'a rev_state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}

  (* `f11gd opts {b, x0}` initializes pure reverse-communication symmetric/Hermitian Krylov solver (`Cg`/`Symmlq`/`Minres`).

     Equivalents: NAG `f11gd` (`nag_sparse_sym_rev_init`); `SparseKrylovRev.init`. *)
  val f11gd : rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a rev_action

  (* `nag_sparse_sym_rev_init opts args` starts symmetric reverse-comm solver (`f11gd`). *)
  val nag_sparse_sym_rev_init : rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a rev_action

  (* `f11ge st resp` advances symmetric reverse-communication Krylov state `st`.

     Equivalents: NAG `f11ge` (`nag_sparse_sym_rev_step`); `SparseKrylovRev.step`. *)
  val f11ge : 'a rev_state -> 'a rev_response -> 'a rev_action

  (* `nag_sparse_sym_rev_step st resp` steps symmetric reverse-comm solver (`f11ge`). *)
  val nag_sparse_sym_rev_step : 'a rev_state -> 'a rev_response -> 'a rev_action

  (* `f11gf st` inspects `{iteration, residualNorm, solution}` of symmetric reverse-comm state `st`.

     Equivalents: NAG `f11gf` (`nag_sparse_sym_rev_monitor`). *)
  val f11gf : 'a rev_state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}

  (* `nag_sparse_sym_rev_monitor st` inspects symmetric reverse-comm state (`f11gf`). *)
  val nag_sparse_sym_rev_monitor : 'a rev_state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}

  (* ---- CS / Symmetric-Storage SCS Matvec & Canonical Sort (`f11x*`, `f11z*`) ---- *)

  (* `f11xa (a, x)` computes sparse matrix-vector product `A * x`.

     Equivalents: NAG `f11xa` (`nag_sparse_matvec`); `SparseMat.matVec`. *)
  val f11xa : 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_sparse_matvec (a, x)` computes sparse matrix-vector product (`f11xa`). *)
  val nag_sparse_matvec : 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `f11xb (a, y)` computes transposed sparse matrix-vector product `A^T * y`.

     Equivalents: NAG `f11xb` (`nag_sparse_matvec_t`); `SparseMat.matVecT`. *)
  val f11xb : 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_sparse_matvec_t (a, y)` computes transposed sparse matvec (`f11xb`). *)
  val nag_sparse_matvec_t : 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `f11xe {uplo} (tri, x)` computes full symmetric `A * x` from triangular SCS matrix `tri`.

     Equivalents: NAG `f11xe` (`nag_sparse_sym_matvec`). *)
  val f11xe : {uplo : Lapack.uplo} -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_sparse_sym_matvec {uplo} (tri, x)` computes symmetric SCS matvec (`f11xe`). *)
  val nag_sparse_sym_matvec : {uplo : Lapack.uplo} -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `f11za a` sorts indices and sums duplicate entries into canonical sparse representation.

     Equivalents: NAG `f11za` (`nag_sparse_sort_canonical`); `SparseMat.canonicalize`. *)
  val f11za : 'a SparseMat.t -> 'a SparseMat.t

  (* `nag_sparse_sort_canonical a` canonicalizes sparse matrix (`f11za`). *)
  val nag_sparse_sort_canonical : 'a SparseMat.t -> 'a SparseMat.t

  (* `f11zb {uplo} a` restricts `a` to triangle `uplo` and sorts into canonical SCS storage.

     Equivalents: NAG `f11zb` (`nag_sparse_sym_sort`). *)
  val f11zb : {uplo : Lapack.uplo} -> 'a SparseMat.t -> 'a SparseMat.t

  (* `nag_sparse_sym_sort {uplo} a` canonicalizes symmetric-storage triangle (`f11zb`). *)
  val nag_sparse_sym_sort : {uplo : Lapack.uplo} -> 'a SparseMat.t -> 'a SparseMat.t
end
