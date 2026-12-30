(* NAG Mark 31.1 Chapter G07 compatibility facade.

   Implements: NAG_G07 *)
structure NagG07 :> NAG_G07 =
struct
  val g07bb = StatsRobust.fitCensoredNormal
  val nag_univar_normal_censored = g07bb

  val g07bc = StatsRobust.fitGroupedNormal
  val nag_univar_normal_grouped = g07bc

  val g07be = StatsRobust.fitCensoredWeibull
  val nag_univar_weibull_censored = g07be

  val g07bf = StatsRobust.fitCensoredGpd
  val nag_univar_gpd_censored = g07bf

  val g07da = StatsRobust.peirceOutlierTest
  val nag_outlier_peirce = g07da

  val g07db = StatsRobust.huberProposal2
  val nag_robust_1var_mestim = g07db

  val g07dd = StatsRobust.trimmedMean
  val nag_univar_trimmed_mean = g07dd

  val g07de = StatsRobust.winsorizedMean
  val nag_univar_winsorized_mean = g07de
end
