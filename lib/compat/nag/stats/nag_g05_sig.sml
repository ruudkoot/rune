(* NAG Mark 31.1 Chapter `G05` compatibility facade with pure immutable PRNG
   and QMC handles (`RandomEngine.state`, `Qmc.state`), distribution and copula
   samplers, dyadic Brownian bridges, GBM/OU/CIR, 1D/2D circulant-embedding
   Gaussian random fields and fBm, and ARMA/VARMA/GARCH simulation.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G05` (`g05kf`, `g05kh`, `g05kj`, `g05pd`,
   `g05ph`, `g05pm`, `g05rc`, `g05ry`, `g05rz`, `g05sa`, `g05sk`, `g05xa`-`xe`,
   `g05yj`, `g05yl`, `g05ym`, `g05zm`, `g05zq`, `g05zt`); `RandomEngine`, `Qmc`,
   `StatsSim`. *)
signature NAG_G05 =
sig
  (* Immutable pseudo-random generator state handle (`RandomEngine.state`). *)
  type rng_state = RandomEngine.state

  (* Immutable quasi-Monte Carlo generator state handle (`Qmc.state`). *)
  type qmc_state = Qmc.state

  (* `g05kf (eng, seed)` initializes a repeatable PRNG state (`RandomEngine.init`).

     Equivalents: NAG `g05kf` (`nag_rand_init_repeat`). *)
  val g05kf : RandomEngine.engine * Word64.word -> rng_state

  (* `nag_rand_init_repeat (eng, seed)` initializes a repeatable PRNG state (`g05kf`). *)
  val nag_rand_init_repeat : RandomEngine.engine * Word64.word -> rng_state

  (* `g05kh opts s` configures leapfrog substream `index` of `streams` (`RandomEngine.leapfrog`).

     Equivalents: NAG `g05kh` (`nag_rand_leap_frog`). *)
  val g05kh : {streams : int, index : int} -> rng_state -> rng_state

  (* `nag_rand_leap_frog opts s` configures leapfrog substream (`g05kh`). *)
  val nag_rand_leap_frog : {streams : int, index : int} -> rng_state -> rng_state

  (* `g05kj (steps, s)` advances PRNG state by `steps` draws (`RandomEngine.skipAhead`).

     Equivalents: NAG `g05kj` (`nag_rand_skip_ahead`). *)
  val g05kj : IntInf.int * rng_state -> rng_state

  (* `nag_rand_skip_ahead (steps, s)` skips ahead `steps` draws (`g05kj`). *)
  val nag_rand_skip_ahead : IntInf.int * rng_state -> rng_state

  (* `g05sa (n, s)` generates `n` uniform `[0, 1)` variates (`RandomEngine.fillReal`).

     Equivalents: NAG `g05sa` (`nag_rand_basic`). *)
  val g05sa : int * rng_state -> RealVector.vector * rng_state

  (* `nag_rand_basic (n, s)` generates uniform `[0, 1)` variates (`g05sa`). *)
  val nag_rand_basic : int * rng_state -> RealVector.vector * rng_state

  (* `g05sk args` generates `n` Normal `(mu, sigma)` variates (`StatsSim.sampleDistN`).

     Equivalents: NAG `g05sk` (`nag_rand_normal`). *)
  val g05sk : {mu : real, sigma : real, n : int, engine : rng_state} -> RealVector.vector * rng_state

  (* `nag_rand_normal args` generates Normal variates (`g05sk`). *)
  val nag_rand_normal : {mu : real, sigma : real, n : int, engine : rng_state} -> RealVector.vector * rng_state

  (* `g05pd args` simulates a GARCH / GJR-GARCH path (`StatsSim.simulateGarch`).

     Equivalents: NAG `g05pd` (`nag_rand_garch`). *)
  val g05pd : {
    n : int, burnIn : int, mu : real, omega : real,
    alpha : RealVector.vector, beta : RealVector.vector,
    gamma : RealVector.vector option, engine : rng_state
  } -> {y : Tensor.f64, sigma : Tensor.f64, engine : rng_state}

  (* `nag_rand_garch args` simulates a GARCH path (`g05pd`). *)
  val nag_rand_garch : {
    n : int, burnIn : int, mu : real, omega : real,
    alpha : RealVector.vector, beta : RealVector.vector,
    gamma : RealVector.vector option, engine : rng_state
  } -> {y : Tensor.f64, sigma : Tensor.f64, engine : rng_state}

  (* `g05ph args` simulates an ARMA path (`StatsSim.simulateArma`).

     Equivalents: NAG `g05ph` (`nag_rand_arma`). *)
  val g05ph : {
    n : int, burnIn : int, mu : real, ar : RealVector.vector,
    ma : RealVector.vector, sigma : real, engine : rng_state
  } -> {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}

  (* `nag_rand_arma args` simulates an ARMA path (`g05ph`). *)
  val nag_rand_arma : {
    n : int, burnIn : int, mu : real, ar : RealVector.vector,
    ma : RealVector.vector, sigma : real, engine : rng_state
  } -> {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}

  (* `g05pm args` simulates a multivariate VARMA path (`StatsSim.simulateVarma`).

     Equivalents: NAG `g05pm` (`nag_rand_varma`). *)
  val g05pm : {
    limits : StatsLimits.t, n : int, burnIn : int, mu : RealVector.vector,
    ar : Tensor.f64 option, ma : Tensor.f64 option, cov : Tensor.f64, engine : rng_state
  } -> {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}

  (* `nag_rand_varma args` simulates a multivariate VARMA path (`g05pm`). *)
  val nag_rand_varma : {
    limits : StatsLimits.t, n : int, burnIn : int, mu : RealVector.vector,
    ar : Tensor.f64 option, ma : Tensor.f64 option, cov : Tensor.f64, engine : rng_state
  } -> {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}

  (* `g05rc args` draws samples from a parametric copula (`StatsSim.sampleCopula`).

     Equivalents: NAG `g05rc` (`nag_rand_copula`). *)
  val g05rc : {copula : StatsDist.copula_t, n : int, engine : rng_state} -> Tensor.f64 * rng_state

  (* `nag_rand_copula args` draws copula samples (`g05rc`). *)
  val nag_rand_copula : {copula : StatsDist.copula_t, n : int, engine : rng_state} -> Tensor.f64 * rng_state

  (* `g05ry args` draws multivariate Student-t vectors (`StatsSim.sampleMvStudentT`).

     Equivalents: NAG `g05ry` (`nag_rand_multi_students_t`). *)
  val g05ry : {df : real, mean : Tensor.f64, scale : Tensor.f64, n : int, engine : rng_state} -> Tensor.f64 * rng_state

  (* `nag_rand_multi_students_t args` draws multivariate Student-t vectors (`g05ry`). *)
  val nag_rand_multi_students_t : {df : real, mean : Tensor.f64, scale : Tensor.f64, n : int, engine : rng_state} -> Tensor.f64 * rng_state

  (* `g05rz args` draws multivariate Normal vectors (`StatsSim.sampleMvNormal`).

     Equivalents: NAG `g05rz` (`nag_rand_multi_normal`). *)
  val g05rz : {mean : Tensor.f64, cov : Tensor.f64, n : int, engine : rng_state} -> Tensor.f64 * rng_state

  (* `nag_rand_multi_normal args` draws multivariate Normal vectors (`g05rz`). *)
  val nag_rand_multi_normal : {mean : Tensor.f64, cov : Tensor.f64, n : int, engine : rng_state} -> Tensor.f64 * rng_state

  (* `g05xa args` constructs an exact dyadic Brownian bridge path (`StatsSim.brownianBridge`).

     Equivalents: NAG `g05xa` (`nag_rand_bb_make_bridge`). *)
  val g05xa : {
    times : RealVector.vector, startVal : real, endVal : real, sigma : real, zDraws : RealVector.vector
  } -> RealVector.vector

  (* `nag_rand_bb_make_bridge args` constructs a dyadic Brownian bridge path (`g05xa`). *)
  val nag_rand_bb_make_bridge : {
    times : RealVector.vector, startVal : real, endVal : real, sigma : real, zDraws : RealVector.vector
  } -> RealVector.vector

  (* `g05xb args` simulates Brownian bridge paths (`StatsSim.brownianBridgePaths`). *)
  val g05xb : {
    times : RealVector.vector, startVal : real, endVal : real, sigma : real, nPaths : int, engine : rng_state
  } -> Tensor.f64 * rng_state

  (* `nag_rand_bb_paths args` simulates Brownian bridge paths (`g05xb`). *)
  val nag_rand_bb_paths : {
    times : RealVector.vector, startVal : real, endVal : real, sigma : real, nPaths : int, engine : rng_state
  } -> Tensor.f64 * rng_state

  (* `g05xc args` simulates correlated multi-asset GBM paths (`StatsSim.simulateGbm`). *)
  val g05xc : {
    limits : StatsLimits.t, s0 : RealVector.vector, drift : RealVector.vector, vol : RealVector.vector,
    corr : Tensor.f64, dt : real, nSteps : int, nPaths : int, engine : rng_state
  } -> Tensor.f64 * rng_state

  (* `nag_rand_gbm args` simulates correlated GBM paths (`g05xc`). *)
  val nag_rand_gbm : {
    limits : StatsLimits.t, s0 : RealVector.vector, drift : RealVector.vector, vol : RealVector.vector,
    corr : Tensor.f64, dt : real, nSteps : int, nPaths : int, engine : rng_state
  } -> Tensor.f64 * rng_state

  (* `g05xd args` simulates exact Ornstein-Uhlenbeck paths (`StatsSim.simulateOu`). *)
  val g05xd : {
    limits : StatsLimits.t, x0 : real, theta : real, kappa : real, sigma : real,
    dt : real, nSteps : int, nPaths : int, engine : rng_state
  } -> Tensor.f64 * rng_state

  (* `nag_rand_ou args` simulates Ornstein-Uhlenbeck paths (`g05xd`). *)
  val nag_rand_ou : {
    limits : StatsLimits.t, x0 : real, theta : real, kappa : real, sigma : real,
    dt : real, nSteps : int, nPaths : int, engine : rng_state
  } -> Tensor.f64 * rng_state

  (* `g05xe args` simulates exact Cox-Ingersoll-Ross paths (`StatsSim.simulateCir`). *)
  val g05xe : {
    limits : StatsLimits.t, x0 : real, theta : real, kappa : real, sigma : real,
    dt : real, nSteps : int, nPaths : int, engine : rng_state
  } -> Tensor.f64 * rng_state

  (* `nag_rand_cir args` simulates Cox-Ingersoll-Ross paths (`g05xe`). *)
  val nag_rand_cir : {
    limits : StatsLimits.t, x0 : real, theta : real, kappa : real, sigma : real,
    dt : real, nSteps : int, nPaths : int, engine : rng_state
  } -> Tensor.f64 * rng_state

  (* `g05yl args` initializes an immutable quasi-random sequence handle (`Qmc.init`).

     Equivalents: NAG `g05yl` (`nag_rand_quasi_init`). *)
  val g05yl : {sequence : Qmc.sequence, dim : int, scrambling : Qmc.scrambling, skip : int} -> qmc_state

  (* `nag_rand_quasi_init args` initializes a QMC sequence handle (`g05yl`). *)
  val nag_rand_quasi_init : {sequence : Qmc.sequence, dim : int, scrambling : Qmc.scrambling, skip : int} -> qmc_state

  (* `g05ym (n, q)` draws `n` quasi-random uniform points (`Qmc.take`).

     Equivalents: NAG `g05ym` (`nag_rand_quasi_uniform`). *)
  val g05ym : int * qmc_state -> RealVector.vector vector * qmc_state

  (* `nag_rand_quasi_uniform (n, q)` draws quasi-random uniform points (`g05ym`). *)
  val nag_rand_quasi_uniform : int * qmc_state -> RealVector.vector vector * qmc_state

  (* `g05yj args` draws quasi-random multivariate Normal vectors (`StatsSim.sampleMvNormalQmc`).

     Equivalents: NAG `g05yj` (`nag_rand_quasi_normal`). *)
  val g05yj : {mean : Tensor.f64, cov : Tensor.f64, n : int, qmc : qmc_state} -> Tensor.f64 * qmc_state

  (* `nag_rand_quasi_normal args` draws quasi-random multivariate Normal vectors (`g05yj`). *)
  val nag_rand_quasi_normal : {mean : Tensor.f64, cov : Tensor.f64, n : int, qmc : qmc_state} -> Tensor.f64 * qmc_state

  (* `g05zm args` simulates 1D stationary Gaussian random fields via circulant embedding (`StatsSim.circulantEmbed1d`).

     Equivalents: NAG `g05zm` (`nag_rand_field_1d`). *)
  val g05zm : {
    limits : StatsLimits.t, n : int, dx : real, kernel : StatsSim.cov_kernel,
    nSamples : int, maxPadFactor : int, engine : rng_state
  } -> StatsSim.grf_result

  (* `nag_rand_field_1d args` simulates 1D stationary Gaussian random fields (`g05zm`). *)
  val nag_rand_field_1d : {
    limits : StatsLimits.t, n : int, dx : real, kernel : StatsSim.cov_kernel,
    nSamples : int, maxPadFactor : int, engine : rng_state
  } -> StatsSim.grf_result

  (* `g05zq args` simulates 2D stationary Gaussian random fields via 2D circulant embedding (`StatsSim.circulantEmbed2d`).

     Equivalents: NAG `g05zq` (`nag_rand_field_2d`). *)
  val g05zq : {
    limits : StatsLimits.t, nx : int, ny : int, dx : real, dy : real, kernel : StatsSim.cov_kernel,
    nSamples : int, maxPadFactor : int, engine : rng_state
  } -> StatsSim.grf_result

  (* `nag_rand_field_2d args` simulates 2D stationary Gaussian random fields (`g05zq`). *)
  val nag_rand_field_2d : {
    limits : StatsLimits.t, nx : int, ny : int, dx : real, dy : real, kernel : StatsSim.cov_kernel,
    nSamples : int, maxPadFactor : int, engine : rng_state
  } -> StatsSim.grf_result

  (* `g05zt args` simulates exact fractional Brownian motion paths (`StatsSim.simulateFbm`).

     Equivalents: NAG `g05zt` (`nag_rand_fbm`). *)
  val g05zt : {
    limits : StatsLimits.t, n : int, hurst : real, horizon : real, nPaths : int, engine : rng_state
  } -> Tensor.f64 * rng_state

  (* `nag_rand_fbm args` simulates fractional Brownian motion paths (`g05zt`). *)
  val nag_rand_fbm : {
    limits : StatsLimits.t, n : int, hurst : real, horizon : real, nPaths : int, engine : rng_state
  } -> Tensor.f64 * rng_state
end
