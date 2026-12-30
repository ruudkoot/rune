(* NAG Mark 31.1 Chapter `F10` Randomized Numerical Linear Algebra facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F10` (`f10ca`, `f10da`); `RandLinAlg`. *)
signature NAG_F10 =
sig
  (* Sketch distribution selector (`RandLinAlg.sketch_kind`). *)
  type sketch_kind = RandLinAlg.sketch_kind

  (* `f10ca opts a gen` computes a deterministic truncated randomized SVD of `a`.

     Equivalents: NAG `f10ca` (`nag_rand_svd`); `RandLinAlg.rsvd`. *)
  val f10ca : {rank : int, oversample : int, powerIter : int, sketch : sketch_kind} ->
              Tensor.f64 -> Random.gen ->
              {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen

  (* `nag_rand_svd opts a gen` computes truncated randomized SVD (`f10ca`). *)
  val nag_rand_svd : {rank : int, oversample : int, powerIter : int, sketch : sketch_kind} ->
                     Tensor.f64 -> Random.gen ->
                     {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen

  (* `f10da {targetDim} a gen` computes fast `O(m n log n)` SRDCT random projection of `a`.

     Equivalents: NAG `f10da` (`nag_rand_dct_proj`); `RandLinAlg.dctProjection`. *)
  val f10da : {targetDim : int} -> Tensor.f64 -> Random.gen -> Tensor.f64 * Random.gen

  (* `nag_rand_dct_proj {targetDim} a gen` computes SRDCT random projection (`f10da`). *)
  val nag_rand_dct_proj : {targetDim : int} -> Tensor.f64 -> Random.gen -> Tensor.f64 * Random.gen

  (* `f10cb opts a gen` computes adaptive fixed-precision randomized QB factorization of `a`.

     Equivalents: `RandLinAlg.randQb`. *)
  val f10cb : {tol : real, maxRank : int, blockSize : int, powerIter : int} ->
              Tensor.f64 -> Random.gen ->
              {q : Tensor.f64, b : Tensor.f64, rank : int, residualNorm : real} * Random.gen

  (* `nag_rand_qb opts a gen` computes adaptive randomized QB factorization (`f10cb`). *)
  val nag_rand_qb : {tol : real, maxRank : int, blockSize : int, powerIter : int} ->
                    Tensor.f64 -> Random.gen ->
                    {q : Tensor.f64, b : Tensor.f64, rank : int, residualNorm : real} * Random.gen

  (* `f10cc opts a gen` computes stabilized SPSD Nystrom low-rank approximation of `a`.

     Equivalents: `RandLinAlg.nystrom`. *)
  val f10cc : {rank : int, oversample : int} -> Tensor.f64 -> Random.gen ->
              {u : Tensor.f64, values : Tensor.f64} * Random.gen

  (* `nag_rand_nystrom opts a gen` computes stabilized SPSD Nystrom approximation (`f10cc`). *)
  val nag_rand_nystrom : {rank : int, oversample : int} -> Tensor.f64 -> Random.gen ->
                         {u : Tensor.f64, values : Tensor.f64} * Random.gen
end
