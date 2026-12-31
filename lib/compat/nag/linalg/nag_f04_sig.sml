(* NAG Mark 31.1 Chapter `F04` simultaneous linear equations, Toeplitz
   Levinson-Durbin/Trench solvers, and expert iterative refinement facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F04` (`f04aa`, `f04ba`, `f04bc`, `f04bd`,
   `f04be`, `f04ea`, `f04eb`, `f04ec`, `f04ff`, `f04fg`, `f04fh`, `f04ja`);
   `Lapack`. *)
signature NAG_F04 =
sig
  (* Triangle selector (`Lapack.uplo`). *)
  type uplo = Lapack.uplo

  (* Expert solver result record (`Lapack.expert_solve_result`). *)
  type 'a expert_solve_result = 'a Lapack.expert_solve_result

  (* `f04aa a` computes the matrix inverse `A^-1`.

     Equivalents: NAG `f04aa` (`nag_real_mat_inv`); `Lapack.inv`. *)
  val f04aa : 'a Tensor.t -> 'a Tensor.t

  (* `nag_real_mat_inv a` computes `A^-1` (`f04aa`). *)
  val nag_real_mat_inv : 'a Tensor.t -> 'a Tensor.t

  (* `f04ba (a, b)` solves linear system `A X = B` via partial-pivoted LU.

     Equivalents: NAG `f04ba` (`nag_real_lin_eqn`); `Lapack.solve`. *)
  val f04ba : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_real_lin_eqn (a, b)` solves `A X = B` (`f04ba`). *)
  val nag_real_lin_eqn : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `f04bc {equilibrate} (a, b)` solves `A X = B` with iterative refinement and Skeel error bounds.

     Equivalents: NAG `f04bc` (`nag_real_lin_eqn_expert`); `Lapack.gesvx`. *)
  val f04bc : {equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `nag_real_lin_eqn_expert {equilibrate} (a, b)` solves `A X = B` with refinement (`f04bc`). *)
  val nag_real_lin_eqn_expert : {equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `f04bd {uplo, equilibrate} (a, b)` solves SPD/HPD `A X = B` with iterative refinement.

     Equivalents: NAG `f04bd` (`nag_real_posdef_lin_eqn_expert`); `Lapack.posvx`. *)
  val f04bd : {uplo : uplo, equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `nag_real_posdef_lin_eqn_expert opts (a, b)` solves SPD/HPD `A X = B` (`f04bd`). *)
  val nag_real_posdef_lin_eqn_expert : {uplo : uplo, equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `f04be {uplo} (a, b)` solves symmetric `A X = B` with Bunch-Kaufman and iterative refinement.

     Equivalents: NAG `f04be` (`nag_real_symm_lin_eqn_expert`); `Lapack.sysvx`. *)
  val f04be : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `nag_real_symm_lin_eqn_expert {uplo} (a, b)` solves symmetric `A X = B` (`f04be`). *)
  val nag_real_symm_lin_eqn_expert : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `f04ea args` solves a general tridiagonal system in O(n).

     Equivalents: NAG `f04ea` (`nag_real_tridiag_lin_eqn`); `Lapack.solveTridiagonal`. *)
  val f04ea : {lower : 'a Tensor.t, diag : 'a Tensor.t, upper : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `nag_real_tridiag_lin_eqn args` solves a general tridiagonal system (`f04ea`). *)
  val nag_real_tridiag_lin_eqn : {lower : 'a Tensor.t, diag : 'a Tensor.t, upper : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `f04eb args` solves an SPD/HPD tridiagonal system in O(n).

     Equivalents: NAG `f04eb` (`nag_real_spd_tridiag_lin_eqn`); `Lapack.solveSpdTridiagonal`. *)
  val f04eb : {diag : 'a Tensor.t, offDiag : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `nag_real_spd_tridiag_lin_eqn args` solves an SPD/HPD tridiagonal system (`f04eb`). *)
  val nag_real_spd_tridiag_lin_eqn : {diag : 'a Tensor.t, offDiag : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `f04ec args` solves a general banded system in `[kl + ku + 1, n]` band layout.

     Equivalents: NAG `f04ec` (`nag_real_banded_lin_eqn`); `Lapack.solveBanded`. *)
  val f04ec : {kl : int, ku : int, ab : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `nag_real_banded_lin_eqn args` solves a general banded system (`f04ec`). *)
  val nag_real_banded_lin_eqn : {kl : int, ku : int, ab : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `f04ff {firstCol, rhs}` solves a symmetric/Hermitian Toeplitz system via Levinson-Durbin.

     Equivalents: NAG `f04ff` (`nag_real_symm_toeplitz_solve`); `Lapack.solveToeplitz`. *)
  val f04ff : {firstCol : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `nag_real_symm_toeplitz_solve args` solves a symmetric Toeplitz system (`f04ff`). *)
  val nag_real_symm_toeplitz_solve : {firstCol : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `f04fg {firstCol, firstRow, rhs}` solves a general nonsymmetric Toeplitz system in O(n^2).

     Equivalents: NAG `f04fg` (`nag_real_gen_toeplitz_solve`); `Lapack.solveToeplitz`. *)
  val f04fg : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `nag_real_gen_toeplitz_solve args` solves a general Toeplitz system (`f04fg`). *)
  val nag_real_gen_toeplitz_solve : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `f04fh {firstCol, firstRow}` computes the explicit inverse of a Toeplitz matrix via Trench.

     Equivalents: NAG `f04fh` (`nag_real_toeplitz_inv`); `Lapack.invToeplitz`. *)
  val f04fh : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t option} -> 'a Tensor.t

  (* `nag_real_toeplitz_inv args` computes explicit Toeplitz inverse (`f04fh`). *)
  val nag_real_toeplitz_inv : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t option} -> 'a Tensor.t

  (* `f04ja {rcond} (a, b)` solves minimum-norm linear least squares `min ||A X - B||_2`.

     Equivalents: NAG `f04ja` (`nag_real_lin_lsq`); `Lapack.lstsq`. *)
  val f04ja : {rcond : real option} -> 'a Tensor.t * 'a Tensor.t -> {
    solution : 'a Tensor.t,
    residuals : Tensor.f64,
    rank : Tensor.i64,
    singularValues : Tensor.f64
  }

  (* `nag_real_lin_lsq {rcond} (a, b)` solves minimum-norm least squares (`f04ja`). *)
  val nag_real_lin_lsq : {rcond : real option} -> 'a Tensor.t * 'a Tensor.t -> {
    solution : 'a Tensor.t,
    residuals : Tensor.f64,
    rank : Tensor.i64,
    singularValues : Tensor.f64
  }
end
