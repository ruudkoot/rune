(* NAG Mark 31.1 Chapter `G10` compatibility facade: Reinsch cubic smoothing
   splines with GCV/df selection, 1D kernel density estimation, Tukey compound
   running medians, and weighted PAVA isotonic regression.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G10` (`g10ab`, `g10ac`, `g10ad`, `g10ba`,
   `g10ca`, `g10za`); `StatsSmooth`, `Stats`. *)
signature NAG_G10 =
sig
  (* `g10ab args` fits a Reinsch `O(n)` cubic smoothing spline (`StatsSmooth.smoothSpline`).

     Equivalents: NAG `g10ab` (`nag_smooth_fit_spline`). *)
  val g10ab : {
    limits : StatsLimits.t, x : RealVector.vector, y : RealVector.vector,
    weights : RealVector.vector option, criterion : StatsSmooth.smooth_criterion
  } -> StatsSmooth.smooth_spline_fit

  (* `nag_smooth_fit_spline args` fits a cubic smoothing spline (`g10ab`). *)
  val nag_smooth_fit_spline : {
    limits : StatsLimits.t, x : RealVector.vector, y : RealVector.vector,
    weights : RealVector.vector option, criterion : StatsSmooth.smooth_criterion
  } -> StatsSmooth.smooth_spline_fit

  (* `g10ac fit xNew` evaluates a fitted cubic smoothing spline (`StatsSmooth.evalSmoothSpline`).

     Equivalents: NAG `g10ac` (`nag_smooth_eval_spline`). *)
  val g10ac : StatsSmooth.smooth_spline_fit -> RealVector.vector -> RealVector.vector

  (* `nag_smooth_eval_spline fit xNew` evaluates a cubic smoothing spline (`g10ac`). *)
  val nag_smooth_eval_spline : StatsSmooth.smooth_spline_fit -> RealVector.vector -> RealVector.vector

  (* `g10ad fit args` evaluates derivatives of a cubic smoothing spline (`StatsSmooth.derivSmoothSpline`). *)
  val g10ad : StatsSmooth.smooth_spline_fit -> {xNew : RealVector.vector, order : int} -> RealVector.vector

  (* `nag_smooth_deriv_spline fit args` evaluates derivatives of a smoothing spline (`g10ad`). *)
  val nag_smooth_deriv_spline : StatsSmooth.smooth_spline_fit -> {xNew : RealVector.vector, order : int} -> RealVector.vector

  (* `g10ba cfg xs` computes 1D kernel density estimation (`Stats.kde1d`).

     Equivalents: NAG `g10ba` (`nag_smooth_kde_1d`). *)
  val g10ba : {
    kernel : Stats.kernel, bandwidth : Stats.bw_rule, gridSize : int, range : (real * real) option
  } -> real vector -> {xs : real vector, densities : real vector, bw : real}

  (* `nag_smooth_kde_1d cfg xs` computes 1D kernel density estimation (`g10ba`). *)
  val nag_smooth_kde_1d : {
    kernel : Stats.kernel, bandwidth : Stats.bw_rule, gridSize : int, range : (real * real) option
  } -> real vector -> {xs : real vector, densities : real vector, bw : real}

  (* `g10ca rule y` applies Tukey compound running-median smoothing (`StatsSmooth.runningMedian`).

     Equivalents: NAG `g10ca` (`nag_smooth_data_running_median`). *)
  val g10ca : StatsSmooth.median_rule -> RealVector.vector -> {smooth : RealVector.vector, rough : RealVector.vector}

  (* `nag_smooth_data_running_median rule y` applies running-median smoothing (`g10ca`). *)
  val nag_smooth_data_running_median : StatsSmooth.median_rule -> RealVector.vector -> {smooth : RealVector.vector, rough : RealVector.vector}

  (* `g10za args` performs weighted PAVA isotonic regression (`StatsSmooth.isotonic`).

     Equivalents: NAG `g10za` (`nag_smooth_isotonic`). *)
  val g10za : {
    x : RealVector.vector, y : RealVector.vector, weights : RealVector.vector option, increasing : bool
  } -> {xSorted : RealVector.vector, yFitted : RealVector.vector, yFittedOriginalOrder : RealVector.vector, rss : real}

  (* `nag_smooth_isotonic args` performs weighted PAVA isotonic regression (`g10za`). *)
  val nag_smooth_isotonic : {
    x : RealVector.vector, y : RealVector.vector, weights : RealVector.vector option, increasing : bool
  } -> {xSorted : RealVector.vector, yFitted : RealVector.vector, yFittedOriginalOrder : RealVector.vector, rss : real}
end
