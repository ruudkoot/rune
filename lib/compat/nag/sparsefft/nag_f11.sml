(* NAG Mark 31.1 Chapter F11 compatibility facade.

   Implements: NAG_F11 *)
structure NagF11 :> NAG_F11 =
struct
  type lu_options = SparseLu.options
  type 'a lu_factor = 'a SparseLu.factor
  type chol_options = SparseChol.options
  type 'a chol_factor = 'a SparseChol.factor
  type precond_spec = SparsePrecond.precond_spec
  type schwarz_options = SparsePrecond.schwarz_options
  type 'a schwarz_precond = 'a SparsePrecond.schwarz_precond
  type krylov_options = SparseKrylov.options
  type 'a solve_result = 'a SparseKrylov.solve_result
  type rev_method = SparseKrylovRev.method
  type rev_options = SparseKrylovRev.options
  type 'a rev_state = 'a SparseKrylovRev.state
  type 'a rev_action = 'a SparseKrylovRev.action
  type 'a rev_response = 'a SparseKrylovRev.response

  fun f11md opts a = SparseLu.factorize (SparseLu.analyze opts a, a)
  fun nag_sparse_lu_factor opts a = f11md opts a

  fun f11me opts ab = SparseLu.solve opts ab
  fun nag_sparse_lu_solve opts ab = SparseLu.solve opts ab

  fun f11mf fb = SparseLu.solveVec fb
  fun nag_sparse_lu_solve_with fb = SparseLu.solveVec fb

  fun f11mg a = SparseDirect.condest a
  fun nag_sparse_condest a = SparseDirect.condest a

  fun f11ja opts a = SparseChol.factorize (SparseChol.analyze opts a, a)
  fun nag_sparse_chol_factor opts a = f11ja opts a

  fun f11jb opts ab = SparseChol.solve opts ab
  fun nag_sparse_chol_solve opts ab = SparseChol.solve opts ab

  fun f11da spec a = SparsePrecond.build spec a
  fun nag_sparse_precond_build spec a = SparsePrecond.build spec a

  fun f11dd opts a = SparsePrecond.setupSchwarz opts a
  fun nag_sparse_schwarz_setup opts a = SparsePrecond.setupSchwarz opts a

  fun f11de sb = SparsePrecond.schwarzSolve sb
  fun nag_sparse_schwarz_solve sb = SparsePrecond.schwarzSolve sb

  fun f11db opts args = SparseKrylov.gmres opts args
  fun nag_sparse_gmres opts args = SparseKrylov.gmres opts args

  fun f11dc opts args = SparseKrylov.bicgstabL opts args
  fun nag_sparse_bicgstabl opts args = SparseKrylov.bicgstabL opts args

  fun f11jc opts args = SparseKrylov.cg opts args
  fun nag_sparse_cg opts args = SparseKrylov.cg opts args

  fun f11bd opts args = SparseKrylovRev.init opts args
  fun nag_sparse_nonsym_rev_init opts args = SparseKrylovRev.init opts args

  fun f11be st resp = SparseKrylovRev.step st resp
  fun nag_sparse_nonsym_rev_step st resp = SparseKrylovRev.step st resp

  fun f11bf st = {
    iteration = SparseKrylovRev.currentIteration st,
    residualNorm = SparseKrylovRev.currentResidualNorm st,
    solution = SparseKrylovRev.currentSolution st
  }
  fun nag_sparse_nonsym_rev_monitor st = f11bf st

  fun f11gd opts args = SparseKrylovRev.init opts args
  fun nag_sparse_sym_rev_init opts args = SparseKrylovRev.init opts args

  fun f11ge st resp = SparseKrylovRev.step st resp
  fun nag_sparse_sym_rev_step st resp = SparseKrylovRev.step st resp

  fun f11gf st = f11bf st
  fun nag_sparse_sym_rev_monitor st = f11bf st

  fun f11xa ax = SparseMat.matVec ax
  fun nag_sparse_matvec ax = SparseMat.matVec ax

  fun f11xb ay = SparseMat.matVecT ay
  fun nag_sparse_matvec_t ay = SparseMat.matVecT ay

  fun f11xe {uplo} (tri, x) =
    let
      val half =
        case uplo of
          Lapack.Lower => SparseMat.tril 0 tri
        | Lapack.Upper => SparseMat.triu 0 tri
      val strictOff =
        case uplo of
          Lapack.Lower => SparseMat.tril (~1) tri
        | Lapack.Upper => SparseMat.triu 1 tri
      val y1 = SparseMat.matVec (half, x)
      val y2 = SparseMat.matVecT (strictOff, x)
    in
      Tensor.add (y1, y2)
    end
  fun nag_sparse_sym_matvec opts ax = f11xe opts ax

  fun f11za a = SparseMat.canonicalize a
  fun nag_sparse_sort_canonical a = SparseMat.canonicalize a

  fun f11zb {uplo} a =
    let
      val tri =
        case uplo of
          Lapack.Lower => SparseMat.tril 0 a
        | Lapack.Upper => SparseMat.triu 0 a
    in
      SparseMat.canonicalize tri
    end
  fun nag_sparse_sym_sort opts a = f11zb opts a
end
