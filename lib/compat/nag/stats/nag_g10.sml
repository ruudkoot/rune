(* NAG Mark 31.1 Chapter G10 compatibility facade.

   Implements: NAG_G10 *)
structure NagG10 :> NAG_G10 =
struct
  val g10ab = StatsSmooth.smoothSpline
  val nag_smooth_fit_spline = g10ab

  val g10ac = StatsSmooth.evalSmoothSpline
  val nag_smooth_eval_spline = g10ac

  val g10ad = StatsSmooth.derivSmoothSpline
  val nag_smooth_deriv_spline = g10ad

  val g10ba = Stats.kde1d
  val nag_smooth_kde_1d = g10ba

  val g10ca = StatsSmooth.runningMedian
  val nag_smooth_data_running_median = g10ca

  val g10za = StatsSmooth.isotonic
  val nag_smooth_isotonic = g10za
end
