(* Fast Gauss Transform (`FGT`) and Improved Fast Gauss Transform (`IFGT`)
   evaluating `G(y_j) = sum_i q_i * exp(-||y_j - x_i||_2^2 / h^2)` in `O(N + M)`
   time within a requested error tolerance `eps`.

   Combines Greengard-Strain Hermite/Taylor box expansions for 1-D, 2-D, and
   3-D point clouds with Yang-Duraiswami-Gumerov `k`-center clustering and
   multivariate Taylor truncation for arbitrary dimension `d >= 1`, plus a
   `DotAcc`-compensated direct `O(N * M)` reference evaluator.

   Equivalents: NAG Mark 31.1 `C06` (`c06sa`), Greengard & Strain (1991),
   Yang, Duraiswami & Gumerov (2003, 2005), `figtree`.

   Area: Numerical computing and statistics *)
signature FGT =
sig
  (* Evaluation algorithm strategy for Fast Gauss Transform queries. *)
  datatype method =
      Auto        (* Automatically select `Direct` (tiny inputs), `BoxHermite` (`d <= 3`), or `ImprovedFgt` (`d >= 4`). *)
    | Direct      (* Exact `O(N * M)` evaluation using `DotAcc.sum2` compensated summation. *)
    | BoxHermite  (* Greengard-Strain Hermite/Taylor box expansion for `d in {1, 2, 3}`. *)
    | ImprovedFgt (* Yang-Duraiswami-Gumerov `k`-center clustering + multivariate Taylor expansion for any `d >= 1`. *)

  (* Configuration record controlling bandwidth `h`, accuracy `eps`, method, and resource limits. *)
  type options = {
    h : real,                (* Positive Gaussian bandwidth `h > 0.0` in `exp(-||y - x||^2 / h^2)`. *)
    eps : real,              (* Target error tolerance `eps > 0.0` bounding `|G_hat - G| <= eps * ||q||_1`. *)
    method : method,         (* Algorithm selector (`Auto`, `Direct`, `BoxHermite`, or `ImprovedFgt`). *)
    maxClusters : int option,(* Optional cap on `k`-center clusters used by `ImprovedFgt`. *)
    maxOrder : int option,   (* Optional cap on Hermite / Taylor truncation order `p >= 1`. *)
    limits : FftError.limits (* Resource limits guarding allocation size against memory bombs. *)
  }

  (* `defaultOptions {h, eps}` builds default `Auto` FGT options with `FftError.defaultLimits`.

     Example: `Real.== (#h (defaultOptions {h = 0.5, eps = 1.0e~6}), 0.5)` *)
  val defaultOptions : {h : real, eps : real} -> options

  (* `evaluate opts {sources, weights, targets}` evaluates the Gauss transform of `sources` at `targets`.

     Accepts 1-D `[N]` / `[M]` tensors for `d = 1` or 2-D `[N, d]` / `[M, d]`
     tensors for arbitrary `d >= 1`, returning a 1-D `[M]` `Tensor.f64`.

     Equivalents: NAG `c06sa` (`nag_fast_gauss_transform`).

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`,
     `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val evaluate : options -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64

  (* `evaluateSelf opts {points, weights}` evaluates the Gauss transform at the source locations themselves.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`,
     `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val evaluateSelf : options -> {points : Tensor.f64, weights : Tensor.f64} -> Tensor.f64

  (* `evaluate1d opts {sources, weights, targets}` evaluates the 1-D Fast Gauss Transform over 1-D `[N]` and `[M]` tensors.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`,
     `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val evaluate1d : options -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64

  (* `evaluateDirect {h, limits} {sources, weights, targets}` evaluates the exact `O(N * M)` Gauss transform via `DotAcc.sum2`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`,
     `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val evaluateDirect : {h : real, limits : FftError.limits} -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64
end
