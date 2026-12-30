(* NAG Mark 31.1 Chapter F04 compatibility facade.

   Implements: NAG_F04 *)
structure NagF04 :> NAG_F04 =
struct
  type uplo = Lapack.uplo
  type 'a expert_solve_result = 'a Lapack.expert_solve_result

  fun f04aa a = Lapack.inv a
  fun nag_real_mat_inv a = Lapack.inv a
  fun f04ba ab = Lapack.solve ab
  fun nag_real_lin_eqn ab = Lapack.solve ab
  fun f04bc opts ab = Lapack.gesvx opts ab
  fun nag_real_lin_eqn_expert opts ab = Lapack.gesvx opts ab
  fun f04bd opts ab = Lapack.posvx opts ab
  fun nag_real_posdef_lin_eqn_expert opts ab = Lapack.posvx opts ab
  fun f04be opts ab = Lapack.sysvx opts ab
  fun nag_real_symm_lin_eqn_expert opts ab = Lapack.sysvx opts ab
  fun f04ea args = Lapack.solveTridiagonal args
  fun nag_real_tridiag_lin_eqn args = Lapack.solveTridiagonal args
  fun f04eb args = Lapack.solveSpdTridiagonal args
  fun nag_real_spd_tridiag_lin_eqn args = Lapack.solveSpdTridiagonal args
  fun f04ec args = Lapack.solveBanded args
  fun nag_real_banded_lin_eqn args = Lapack.solveBanded args
  fun f04ff {firstCol, rhs} = Lapack.solveToeplitz {firstCol = firstCol, firstRow = NONE, rhs = rhs}
  fun nag_real_symm_toeplitz_solve args = f04ff args
  fun f04fg {firstCol, firstRow, rhs} = Lapack.solveToeplitz {firstCol = firstCol, firstRow = SOME firstRow, rhs = rhs}
  fun nag_real_gen_toeplitz_solve args = f04fg args
  fun f04fh args = Lapack.invToeplitz args
  fun nag_real_toeplitz_inv args = Lapack.invToeplitz args
  fun f04ja opts ab = Lapack.lstsq opts ab
  fun nag_real_lin_lsq opts ab = Lapack.lstsq opts ab
end
