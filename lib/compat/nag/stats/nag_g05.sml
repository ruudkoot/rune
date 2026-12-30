(* NAG Mark 31.1 Chapter G05 compatibility facade with immutable PRNG and QMC handles.

   Implements: NAG_G05 *)
structure NagG05 :> NAG_G05 =
struct
  type rng_state = RandomEngine.state
  type qmc_state = Qmc.state

  val g05kf = RandomEngine.init
  val nag_rand_init_repeat = g05kf

  val g05kh = RandomEngine.leapfrog
  val nag_rand_leap_frog = g05kh

  val g05kj = RandomEngine.skipAhead
  val nag_rand_skip_ahead = g05kj

  val g05sa = RandomEngine.fillReal
  val nag_rand_basic = g05sa

  fun g05sk {mu, sigma, n, engine} = StatsSim.sampleDistN (Dist.Normal {mu = mu, sigma = sigma}) (n, engine)
  val nag_rand_normal = g05sk

  val g05pd = StatsSim.simulateGarch
  val nag_rand_garch = g05pd

  val g05ph = StatsSim.simulateArma
  val nag_rand_arma = g05ph

  val g05pm = StatsSim.simulateVarma
  val nag_rand_varma = g05pm

  val g05rc = StatsSim.sampleCopula
  val nag_rand_copula = g05rc

  val g05ry = StatsSim.sampleMvStudentT
  val nag_rand_multi_students_t = g05ry

  val g05rz = StatsSim.sampleMvNormal
  val nag_rand_multi_normal = g05rz

  val g05xa = StatsSim.brownianBridge
  val nag_rand_bb_make_bridge = g05xa

  val g05xb = StatsSim.brownianBridgePaths
  val nag_rand_bb_paths = g05xb

  val g05xc = StatsSim.simulateGbm
  val nag_rand_gbm = g05xc

  val g05xd = StatsSim.simulateOu
  val nag_rand_ou = g05xd

  val g05xe = StatsSim.simulateCir
  val nag_rand_cir = g05xe

  val g05yl = Qmc.init
  val nag_rand_quasi_init = g05yl

  val g05ym = Qmc.take
  val nag_rand_quasi_uniform = g05ym

  val g05yj = StatsSim.sampleMvNormalQmc
  val nag_rand_quasi_normal = g05yj

  val g05zm = StatsSim.circulantEmbed1d
  val nag_rand_field_1d = g05zm

  val g05zq = StatsSim.circulantEmbed2d
  val nag_rand_field_2d = g05zq

  val g05zt = StatsSim.simulateFbm
  val nag_rand_fbm = g05zt
end
