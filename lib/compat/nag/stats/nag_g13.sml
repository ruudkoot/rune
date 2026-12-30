(* NAG Mark 31.1 Chapter G13 compatibility facade.

   Implements: NAG_G13 *)
structure NagG13 :> NAG_G13 =
struct
  val g13ab = TimeSeries.acf
  val nag_tsa_auto_corr = g13ab

  val g13ac = TimeSeries.pacf
  val nag_tsa_auto_corr_part = g13ac

  val g13af = TimeSeries.fitArima
  val nag_tsa_uni_arima_fit = g13af

  val g13aj = TimeSeries.forecastArima
  val nag_tsa_uni_arima_forecast = g13aj

  val g13ba = TimeSeries.prewhiten
  val nag_tsa_prewhiten = g13ba

  val g13be = TimeSeries.fitTransferFunction
  val nag_tsa_transfer_fit = g13be

  val g13ca = TimeSeries.periodogram
  val nag_tsa_spectrum_univar = g13ca

  val g13dd = TimeSeries.fitVarma
  val nag_tsa_multi_varma_fit = g13dd

  val g13dj = TimeSeries.forecastVarma
  val nag_tsa_multi_varma_forecast = g13dj

  val g13ea = StateSpace.kalmanFilterSqrt
  val nag_tsa_kalman_sqrt = g13ea

  val g13eb = StateSpace.ekfFilter
  val nag_tsa_ekf = g13eb

  val g13ec = StateSpace.ukfFilter
  val nag_tsa_ukf = g13ec

  val g13ed = StateSpace.particleFilter
  val nag_tsa_particle_filter = g13ed

  val g13fa = TimeSeries.fitGarch
  val nag_tsa_garch_fit = g13fa

  val g13fb = TimeSeries.fitCccGarch
  val nag_tsa_ccc_garch = g13fb

  val g13fc = TimeSeries.fitBekkGarch
  val nag_tsa_bekk_garch = g13fc

  val g13me = TimeSeries.inhomogeneousEma
  val nag_tsa_inhomogeneous_ema = g13me

  val g13na = Changepoint.pelt
  val nag_tsa_cp_pelt = g13na

  val g13nd = Changepoint.binSeg
  val nag_tsa_cp_binary = g13nd
end
