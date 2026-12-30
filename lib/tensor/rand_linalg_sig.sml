(* Randomized Numerical Linear Algebra (`F10`, NAG Mark 31.1): randomized SVD
   with subspace power iterations (`rsvd`), Subsampled Randomized Discrete
   Cosine Transform random projections (`dctProjection`), adaptive fixed-
   precision randomized QB (`randQb`), and stabilized SPSD Nystrom low-rank
   approximation (`nystrom`).

   Every randomized algorithm accepts an explicit pure `Random.gen` and returns
   the updated generator alongside the decomposition, with zero mutable handles
   and zero dependency on `lib/fft`.

   Equivalents: NAG Mark 31.1 `F10` (`f10ca`, `f10da`); Halko-Martinsson-Tropp
   (2011); Martinsson-Voronin (2016); Tropp-Yurtsever-Udell-Cevher (2017);
   scikit-learn `randomized_svd`.

   Area: Numerical computing and statistics *)
signature RAND_LINALG =
sig
  (* Sketch distribution selector for `rsvd`. *)
  datatype sketch_kind =
      SketchGaussian   (* Dense i.i.d. standard normal Gaussian sketch matrix. *)
    | SketchRademacher (* Dense i.i.d. symmetric Rademacher (`+1` / `~1`) sketch matrix. *)
    | SketchSrdct      (* Fast `O(m n log n)` Subsampled Randomized DCT (`dctProjection`) sketch. *)

  (* `rsvd {rank, oversample, powerIter, sketch} a gen` computes a truncated rank-`rank` randomized SVD of `a`.

     Implements Halko-Martinsson-Tropp range finding with `powerIter` QR-
     reorthogonalized subspace iterations followed by exact small SVD. Returns
     `({u, s, vt}, gen')` with descending singular values `s` of length
     `min(rank, min(m, n))`.

     Raises: `TensorError.Error` if `a` is not 2-D, contains non-finite entries,
     or `rank <= 0`, `oversample < 0`, or `powerIter < 0`.

     Equivalents: NAG `f10ca` (`nag_rand_svd`). *)
  val rsvd : {rank : int, oversample : int, powerIter : int, sketch : sketch_kind} ->
             Tensor.f64 -> Random.gen ->
             {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen

  (* `dctProjection {targetDim} a gen` applies a fast `O(m n log n)` SRDCT random projection to rows of `a`.

     Projects `[m, n]` matrix `a` to `[m, targetDim]` via random sign flips,
     an internal radix-2 orthonormal Type-II DCT (zero `lib/fft` dependency),
     uniform subsampling without replacement, and Johnson-Lindenstrauss norm
     rescaling.

     Raises: `TensorError.Error` if `a` is not 2-D, is non-finite, or
     `targetDim <= 0` or `targetDim > n`.

     Equivalents: NAG `f10da` (`nag_rand_dct_proj`). *)
  val dctProjection : {targetDim : int} -> Tensor.f64 -> Random.gen -> Tensor.f64 * Random.gen

  (* `randQb {tol, maxRank, blockSize, powerIter} a gen` computes an adaptive fixed-precision QB factorization of `a`.

     Builds orthonormal `Q` `[m, k]` and `B = Q^T A` `[k, n]` in blocks of
     `blockSize` until `||A - Q B||_F <= tol * max(1, ||A||_F)` or
     `k >= min(maxRank, min(m, n))`.

     Raises: `TensorError.Error` if `a` is not 2-D, is non-finite, or parameters
     are out of range (`tol < 0`, `maxRank <= 0`, `blockSize <= 0`,
     `powerIter < 0`).

     Equivalents: Martinsson-Voronin (2016) Algorithm 2 (`randQB_b`). *)
  val randQb : {tol : real, maxRank : int, blockSize : int, powerIter : int} ->
               Tensor.f64 -> Random.gen ->
               {q : Tensor.f64, b : Tensor.f64, rank : int, residualNorm : real} * Random.gen

  (* `nystrom {rank, oversample} a gen` computes a stabilized SPSD Nystrom low-rank approximation `A ~ U diag(values) U^T`.

     Returns orthonormal `u` `[n, k]` and descending non-negative eigenvalues
     `values` `[k]` (`k = min(rank, n)`) using Tropp et al. (2017) diagonal
     shift stabilization.

     Raises: `TensorError.Error` if `a` is not 2-D square, is non-finite, or
     `rank <= 0` or `oversample < 0`. *)
  val nystrom : {rank : int, oversample : int} -> Tensor.f64 -> Random.gen ->
                {u : Tensor.f64, values : Tensor.f64} * Random.gen
end
