(* NAG Mark 31.1 Chapter F05 compatibility facade.

   Implements: NAG_F05 *)
structure NagF05 :> NAG_F05 =
struct
  fun f05aa {tol} a = Lapack.orth {method = Lapack.OrthMgsReorth, tol = tol} a
  fun nag_gram_schmidt {tol} a = Lapack.orth {method = Lapack.OrthMgsReorth, tol = tol} a
  fun f05ab {tol} a = Lapack.orth {method = Lapack.OrthHouseholder, tol = tol} a
  fun nag_householder_orth {tol} a = Lapack.orth {method = Lapack.OrthHouseholder, tol = tol} a
end
