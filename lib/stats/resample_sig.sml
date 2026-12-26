(* Non-parametric, block, and parametric bootstrap resampling, percentile/basic/
   normal/studentized/BCa confidence intervals, jackknife estimation, and exact
   or Monte Carlo permutation tests.

   Area: Numerical computing and statistics *)
signature RESAMPLE =
sig
  (* Confidence interval construction method for bootstrap replicates. *)
  datatype boot_ci_kind =
      CiPercentile  (* Empirical bootstrap percentile interval. *)
    | CiBasic       (* Pivotal basic (reverse-percentile) bootstrap interval. *)
    | CiNormal      (* Bias-corrected normal-approximation interval. *)
    | CiStudentized (* Studentized (bootstrap-t) pivotal interval. *)
    | CiBca         (* Bias-corrected and accelerated (BCa) interval matching R `boot::boot.ci`. *)

  (* Result record returned by bootstrap procedures. *)
  type boot_result = {
    estimate : real,
    replicates : RealVector.vector,
    bias : real,
    se : real
  }

  (* Result record returned by leave-one-out jackknife estimation. *)
  type jackknife_result = {
    estimate : real,
    leaveOneOut : RealVector.vector,
    bias : real,
    se : real,
    pseudoValues : RealVector.vector
  }

  (* `bootstrap opts stat data` draws `#nResamples opts` i.i.d. resamples with replacement and evaluates `stat`.

     Raises: `StatsError.Error` if `data` is empty, contains non-finite values, `#nResamples opts` is invalid, or `stat` returns non-finite values.

     Example: `RealVector.length (#replicates (bootstrap {nResamples = 20, seed = 0w1} (fn v => RealVector.sub (v, 0)) (RealVector.fromList [1.0, 2.0, 3.0]))) = 20` *)
  val bootstrap : {nResamples : int, seed : Word64.word} -> (RealVector.vector -> real) -> RealVector.vector -> boot_result

  (* `bootstrapCi opts stat data boot` computes a bootstrap confidence interval `(lo, hi)` of kind `#kind opts`.

     Raises: `StatsError.Error` if `confLevel` is outside `(0, 1)`, `data` is insufficient, or `boot` replicates are invalid. *)
  val bootstrapCi : {kind : boot_ci_kind, confLevel : real} -> (RealVector.vector -> real) -> RealVector.vector -> boot_result -> real * real

  (* `blockBootstrap opts stat data` performs circular or moving block bootstrap resampling for dependent series.

     Raises: `StatsError.Error` if `data` is empty, `blockLen` is outside `[1, n]`, or `nResamples` is invalid. *)
  val blockBootstrap : {blockLen : int, circular : bool, nResamples : int, seed : Word64.word} -> (RealVector.vector -> real) -> RealVector.vector -> boot_result

  (* `parametricBootstrap opts sampler stat data` simulates `#nResamples opts` datasets via `sampler` and evaluates `stat`.

     Raises: `StatsError.Error` if `data` is empty, `#nResamples opts` is invalid, or any evaluation is non-finite. *)
  val parametricBootstrap : {nResamples : int, seed : Word64.word} -> (Random.gen -> RealVector.vector * Random.gen) -> (RealVector.vector -> real) -> RealVector.vector -> boot_result

  (* `jackknife stat data` computes leave-one-out estimates, jackknife bias, standard error, and pseudo-values.

     Raises: `StatsError.Error` if `data` has fewer than 2 observations or contains non-finite values.

     Example: `Real.abs (#estimate (jackknife (fn v => RealVector.foldl (op +) 0.0 v / Real.fromInt (RealVector.length v)) (RealVector.fromList [1.0, 2.0, 3.0])) - 2.0) < 1.0e~14` *)
  val jackknife : (RealVector.vector -> real) -> RealVector.vector -> jackknife_result

  (* `permutationTest opts stat (xs, ys)` tests `stat (xs, ys)` via exact enumeration when small or Monte Carlo shuffles up to `StatsLimits.default`.

     Raises: `StatsError.Error` if either sample is empty, contains non-finite values, or `#nResamples opts` is invalid. *)
  val permutationTest : {nResamples : int, alternative : HypothesisTest.alternative, seed : Word64.word} -> (RealVector.vector * RealVector.vector -> real) -> RealVector.vector * RealVector.vector -> HypothesisTest.test_result

  (* `permutationTestWithLimits lim opts stat (xs, ys)` runs a two-sample permutation test for `stat` under state-budget limits `lim`.

     When `exactOnly = true` and combinations exceed `#maxExactStates lim`, it raises `StatsError.LimitExceeded` before allocation.

     Raises: `StatsError.Error` (`LimitExceeded`, `EmptyData`, `NonFiniteInput`, or `InvalidConfig`) on invalid inputs or exceeded state limits. *)
  val permutationTestWithLimits : StatsLimits.t -> {exactOnly : bool, nResamples : int, alternative : HypothesisTest.alternative, seed : Word64.word} -> (RealVector.vector * RealVector.vector -> real) -> RealVector.vector * RealVector.vector -> HypothesisTest.test_result
end
