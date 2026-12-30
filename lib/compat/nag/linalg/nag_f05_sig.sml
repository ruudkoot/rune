(* NAG Mark 31.1 Chapter `F05` vector and matrix orthogonalization facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F05` (`f05aa`, `f05ab`); `Lapack.orth`. *)
signature NAG_F05 =
sig
  (* `f05aa {tol} a` computes an orthonormal basis `{q, rank}` via reorthogonalized Modified Gram-Schmidt.

     Equivalents: NAG `f05aa` (`nag_gram_schmidt`); `Lapack.orth`. *)
  val f05aa : {tol : real option} -> 'a Tensor.t -> {q : 'a Tensor.t, rank : int}

  (* `nag_gram_schmidt {tol} a` orthogonalizes columns via MGS with reorthogonalization (`f05aa`). *)
  val nag_gram_schmidt : {tol : real option} -> 'a Tensor.t -> {q : 'a Tensor.t, rank : int}

  (* `f05ab {tol} a` computes an orthonormal basis `{q, rank}` via pivoted Householder QR.

     Equivalents: NAG `f05ab` (`nag_householder_orth`); `Lapack.orth`. *)
  val f05ab : {tol : real option} -> 'a Tensor.t -> {q : 'a Tensor.t, rank : int}

  (* `nag_householder_orth {tol} a` orthogonalizes columns via Householder QR (`f05ab`). *)
  val nag_householder_orth : {tol : real option} -> 'a Tensor.t -> {q : 'a Tensor.t, rank : int}
end
