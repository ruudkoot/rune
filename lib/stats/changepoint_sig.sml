(* Changepoint detection (`G13NA`/`G13ND`): Killick-Fearnhead-Eckley `O(n)`
   exact Pruned Exact Linear Time (`PELT`), exact `O(n^2)` Optimal Partitioning,
   and Binary Segmentation across Gaussian mean, variance, mean+variance,
   Poisson, and Exponential cost models with BIC, AIC, MBIC, and custom
   penalties.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G13` (`g13na`, `g13nd`); R `changepoint`
   (`cpt.mean`, `cpt.var`, `cpt.meanvar`); Killick, Fearnhead & Eckley (2012). *)
signature CHANGEPOINT =
sig
  (* Segment cost function family for penalized changepoint detection. *)
  datatype cost_model =
      NormalMean of real option (* Gaussian mean change with known variance `SOME sigma2` or robust MAD estimate `NONE`. *)
    | NormalVar of real option  (* Gaussian variance change with known mean `SOME mu` or sample mean `NONE`. *)
    | NormalMeanVar             (* Joint Gaussian mean and variance change (requires `minSegLen >= 2`). *)
    | PoissonRate               (* Poisson rate change for non-negative count series (`y_i >= 0`). *)
    | ExponentialRate           (* Exponential rate change for strictly positive series (`y_i > 0`). *)

  (* Penalty rule controlling the number of detected changepoints. *)
  datatype penalty =
      Bic                   (* Schwarz BIC penalty `p_seg * ln(n)`. *)
    | Aic                   (* Akaike AIC penalty `2 * p_seg`. *)
    | Mbic                  (* Zhang-Siegmund Modified BIC penalty `3 * ln(n) + sum ln(segLen)`. *)
    | CustomPenalty of real (* Explicit non-negative per-changepoint penalty `beta >= 0`. *)

  (* Summary descriptor for one detected homogeneous segment `[startIdx, endIdx)`. *)
  type segment_info = {
    startIdx : int,
    endIdx : int,
    length : int,
    mean : real,
    variance : real,
    cost : real
  }

  (* Result of PELT, Optimal Partitioning, or Binary Segmentation changepoint detection. *)
  type changepoint_result = {
    changepoints : int vector,
    segments : segment_info vector,
    totalCost : real,
    penaltyValue : real,
    nChangepoints : int
  }

  (* `pelt spec y` computes the globally exact penalized changepoint segmentation of `y` in expected `O(n)` time via Killick-Fearnhead-Eckley PELT.

     Changepoints are returned as 0-based split indices `c in 1..n-1` starting each new segment.

     Raises: `StatsError.Error` on empty/non-finite `y`, invalid `minSegLen` or `penalty`, domain violation for `PoissonRate`/`ExponentialRate`, or limit violation.

     Equivalents: NAG `g13na` (`nag_tsa_cp_pelt`); Killick, Fearnhead & Eckley (2012). *)
  val pelt : {
    limits : StatsLimits.t,
    cost : cost_model,
    penalty : penalty,
    minSegLen : int
  } -> RealVector.vector -> changepoint_result

  (* `optimalPartitioning spec y` computes the globally exact penalized changepoint segmentation of `y` via unpruned `O(n^2)` Jackson-et-al. dynamic programming.

     Raises: `StatsError.Error` on invalid inputs or `n * n` exceeding `#maxExactStates limits`. *)
  val optimalPartitioning : {
    limits : StatsLimits.t,
    cost : cost_model,
    penalty : penalty,
    minSegLen : int
  } -> RealVector.vector -> changepoint_result

  (* `binSeg spec y` performs greedy recursive Binary Segmentation up to `maxChangepoints` splits.

     Raises: `StatsError.Error` on invalid inputs, `maxChangepoints < 0`, or limit violation.

     Equivalents: NAG `g13nd` (`nag_tsa_cp_binary`); Scott & Knott (1974). *)
  val binSeg : {
    limits : StatsLimits.t,
    cost : cost_model,
    penalty : penalty,
    minSegLen : int,
    maxChangepoints : int
  } -> RealVector.vector -> changepoint_result
end
