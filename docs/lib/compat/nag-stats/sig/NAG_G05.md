# signature NAG_G05

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G05**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g05\_sig.sml](../../../../../lib/compat/nag/stats/nag_g05_sig.sml) |

## Synopsis

```sml
signature NAG_G05
structure NagG05 :> NAG_G05
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG05`](../str/NagG05.md) | NAG Mark 31.1 Chapter G05 compatibility facade with immutable PRNG and QMC handles. | [lib/compat/nag/stats/nag\_g05.sml](../../../../../lib/compat/nag/stats/nag_g05.sml) |

NAG Mark 31.1 Chapter `G05` compatibility facade with pure immutable PRNG
and QMC handles ([`RandomEngine.state`](../../../random/sig/RANDOM_ENGINE.md#type-state), [`Qmc.state`](../../../random/sig/QMC.md#type-state)), distribution and copula
samplers, dyadic Brownian bridges, GBM/OU/CIR, 1D/2D circulant-embedding
Gaussian random fields and fBm, and ARMA/VARMA/GARCH simulation.

**Equivalents** NAG Mark 31.1 `G05` ([`g05kf`](#val-g05kf), [`g05kh`](#val-g05kh), [`g05kj`](#val-g05kj), [`g05pd`](#val-g05pd),
[`g05ph`](#val-g05ph), [`g05pm`](#val-g05pm), [`g05rc`](#val-g05rc), [`g05ry`](#val-g05ry), [`g05rz`](#val-g05rz), [`g05sa`](#val-g05sa), [`g05sk`](#val-g05sk), [`g05xa`](#val-g05xa)\-`xe`,
[`g05yj`](#val-g05yj), [`g05yl`](#val-g05yl), [`g05ym`](#val-g05ym), [`g05zm`](#val-g05zm), [`g05zq`](#val-g05zq), [`g05zt`](#val-g05zt)); [`RandomEngine`](../../../random/str/RandomEngine.md), [`Qmc`](../../../random/str/Qmc.md),
[`StatsSim`](../../../stats/str/StatsSim.md).

## Interface

<pre>
signature NAG_G05 =
sig
  type <a href="#type-rng_state">rng_state</a> = RandomEngine.state
  type <a href="#type-qmc_state">qmc_state</a> = Qmc.state
  val <a href="#val-g05kf">g05kf</a> : RandomEngine.engine * Word64.word -&gt; rng_state
  val <a href="#val-nag_rand_init_repeat">nag_rand_init_repeat</a> : RandomEngine.engine * Word64.word -&gt; rng_state
  val <a href="#val-g05kh">g05kh</a> : {<a href="#fld-g05kh.streams">streams</a> : int, <a href="#fld-g05kh.index">index</a> : int} -&gt; rng_state -&gt; rng_state
  val <a href="#val-nag_rand_leap_frog">nag_rand_leap_frog</a> : {<a href="#fld-nag_rand_leap_frog.streams">streams</a> : int, <a href="#fld-nag_rand_leap_frog.index">index</a> : int} -&gt; rng_state -&gt; rng_state
  val <a href="#val-g05kj">g05kj</a> : IntInf.int * rng_state -&gt; rng_state
  val <a href="#val-nag_rand_skip_ahead">nag_rand_skip_ahead</a> : IntInf.int * rng_state -&gt; rng_state
  val <a href="#val-g05sa">g05sa</a> : int * rng_state -&gt; RealVector.vector * rng_state
  val <a href="#val-nag_rand_basic">nag_rand_basic</a> : int * rng_state -&gt; RealVector.vector * rng_state
  val <a href="#val-g05sk">g05sk</a> : {<a href="#fld-g05sk.mu">mu</a> : real, <a href="#fld-g05sk.sigma">sigma</a> : real, <a href="#fld-g05sk.n">n</a> : int, <a href="#fld-g05sk.engine">engine</a> : rng_state} -&gt; RealVector.vector * rng_state
  val <a href="#val-nag_rand_normal">nag_rand_normal</a> : {<a href="#fld-nag_rand_normal.mu">mu</a> : real, <a href="#fld-nag_rand_normal.sigma">sigma</a> : real, <a href="#fld-nag_rand_normal.n">n</a> : int, <a href="#fld-nag_rand_normal.engine">engine</a> : rng_state} -&gt; RealVector.vector * rng_state
  val <a href="#val-g05pd">g05pd</a> : {
    <a href="#fld-g05pd.n">n</a> : int, <a href="#fld-g05pd.burnin">burnIn</a> : int, <a href="#fld-g05pd.mu">mu</a> : real, <a href="#fld-g05pd.omega">omega</a> : real,
    <a href="#fld-g05pd.alpha">alpha</a> : RealVector.vector, <a href="#fld-g05pd.beta">beta</a> : RealVector.vector,
    <a href="#fld-g05pd.gamma">gamma</a> : RealVector.vector option, <a href="#fld-g05pd.engine">engine</a> : rng_state
  } -&gt; {y : Tensor.f64, sigma : Tensor.f64, engine : rng_state}
  val <a href="#val-nag_rand_garch">nag_rand_garch</a> : {
    <a href="#fld-nag_rand_garch.n">n</a> : int, <a href="#fld-nag_rand_garch.burnin">burnIn</a> : int, <a href="#fld-nag_rand_garch.mu">mu</a> : real, <a href="#fld-nag_rand_garch.omega">omega</a> : real,
    <a href="#fld-nag_rand_garch.alpha">alpha</a> : RealVector.vector, <a href="#fld-nag_rand_garch.beta">beta</a> : RealVector.vector,
    <a href="#fld-nag_rand_garch.gamma">gamma</a> : RealVector.vector option, <a href="#fld-nag_rand_garch.engine">engine</a> : rng_state
  } -&gt; {y : Tensor.f64, sigma : Tensor.f64, engine : rng_state}
  val <a href="#val-g05ph">g05ph</a> : {
    <a href="#fld-g05ph.n">n</a> : int, <a href="#fld-g05ph.burnin">burnIn</a> : int, <a href="#fld-g05ph.mu">mu</a> : real, <a href="#fld-g05ph.ar">ar</a> : RealVector.vector,
    <a href="#fld-g05ph.ma">ma</a> : RealVector.vector, <a href="#fld-g05ph.sigma">sigma</a> : real, <a href="#fld-g05ph.engine">engine</a> : rng_state
  } -&gt; {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}
  val <a href="#val-nag_rand_arma">nag_rand_arma</a> : {
    <a href="#fld-nag_rand_arma.n">n</a> : int, <a href="#fld-nag_rand_arma.burnin">burnIn</a> : int, <a href="#fld-nag_rand_arma.mu">mu</a> : real, <a href="#fld-nag_rand_arma.ar">ar</a> : RealVector.vector,
    <a href="#fld-nag_rand_arma.ma">ma</a> : RealVector.vector, <a href="#fld-nag_rand_arma.sigma">sigma</a> : real, <a href="#fld-nag_rand_arma.engine">engine</a> : rng_state
  } -&gt; {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}
  val <a href="#val-g05pm">g05pm</a> : {
    <a href="#fld-g05pm.limits">limits</a> : StatsLimits.t, <a href="#fld-g05pm.n">n</a> : int, <a href="#fld-g05pm.burnin">burnIn</a> : int, <a href="#fld-g05pm.mu">mu</a> : RealVector.vector,
    <a href="#fld-g05pm.ar">ar</a> : Tensor.f64 option, <a href="#fld-g05pm.ma">ma</a> : Tensor.f64 option, <a href="#fld-g05pm.cov">cov</a> : Tensor.f64, <a href="#fld-g05pm.engine">engine</a> : rng_state
  } -&gt; {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}
  val <a href="#val-nag_rand_varma">nag_rand_varma</a> : {
    <a href="#fld-nag_rand_varma.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_rand_varma.n">n</a> : int, <a href="#fld-nag_rand_varma.burnin">burnIn</a> : int, <a href="#fld-nag_rand_varma.mu">mu</a> : RealVector.vector,
    <a href="#fld-nag_rand_varma.ar">ar</a> : Tensor.f64 option, <a href="#fld-nag_rand_varma.ma">ma</a> : Tensor.f64 option, <a href="#fld-nag_rand_varma.cov">cov</a> : Tensor.f64, <a href="#fld-nag_rand_varma.engine">engine</a> : rng_state
  } -&gt; {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}
  val <a href="#val-g05rc">g05rc</a> : {<a href="#fld-g05rc.copula">copula</a> : StatsDist.copula_t, <a href="#fld-g05rc.n">n</a> : int, <a href="#fld-g05rc.engine">engine</a> : rng_state} -&gt; Tensor.f64 * rng_state
  val <a href="#val-nag_rand_copula">nag_rand_copula</a> : {<a href="#fld-nag_rand_copula.copula">copula</a> : StatsDist.copula_t, <a href="#fld-nag_rand_copula.n">n</a> : int, <a href="#fld-nag_rand_copula.engine">engine</a> : rng_state} -&gt; Tensor.f64 * rng_state
  val <a href="#val-g05ry">g05ry</a> : {<a href="#fld-g05ry.df">df</a> : real, <a href="#fld-g05ry.mean">mean</a> : Tensor.f64, <a href="#fld-g05ry.scale">scale</a> : Tensor.f64, <a href="#fld-g05ry.n">n</a> : int, <a href="#fld-g05ry.engine">engine</a> : rng_state} -&gt; Tensor.f64 * rng_state
  val <a href="#val-nag_rand_multi_students_t">nag_rand_multi_students_t</a> : {<a href="#fld-nag_rand_multi_students_t.df">df</a> : real, <a href="#fld-nag_rand_multi_students_t.mean">mean</a> : Tensor.f64, <a href="#fld-nag_rand_multi_students_t.scale">scale</a> : Tensor.f64, <a href="#fld-nag_rand_multi_students_t.n">n</a> : int, <a href="#fld-nag_rand_multi_students_t.engine">engine</a> : rng_state} -&gt; Tensor.f64 * rng_state
  val <a href="#val-g05rz">g05rz</a> : {<a href="#fld-g05rz.mean">mean</a> : Tensor.f64, <a href="#fld-g05rz.cov">cov</a> : Tensor.f64, <a href="#fld-g05rz.n">n</a> : int, <a href="#fld-g05rz.engine">engine</a> : rng_state} -&gt; Tensor.f64 * rng_state
  val <a href="#val-nag_rand_multi_normal">nag_rand_multi_normal</a> : {<a href="#fld-nag_rand_multi_normal.mean">mean</a> : Tensor.f64, <a href="#fld-nag_rand_multi_normal.cov">cov</a> : Tensor.f64, <a href="#fld-nag_rand_multi_normal.n">n</a> : int, <a href="#fld-nag_rand_multi_normal.engine">engine</a> : rng_state} -&gt; Tensor.f64 * rng_state
  val <a href="#val-g05xa">g05xa</a> : {
    <a href="#fld-g05xa.times">times</a> : RealVector.vector, <a href="#fld-g05xa.startval">startVal</a> : real, <a href="#fld-g05xa.endval">endVal</a> : real, <a href="#fld-g05xa.sigma">sigma</a> : real, <a href="#fld-g05xa.zdraws">zDraws</a> : RealVector.vector
  } -&gt; RealVector.vector
  val <a href="#val-nag_rand_bb_make_bridge">nag_rand_bb_make_bridge</a> : {
    <a href="#fld-nag_rand_bb_make_bridge.times">times</a> : RealVector.vector, <a href="#fld-nag_rand_bb_make_bridge.startval">startVal</a> : real, <a href="#fld-nag_rand_bb_make_bridge.endval">endVal</a> : real, <a href="#fld-nag_rand_bb_make_bridge.sigma">sigma</a> : real, <a href="#fld-nag_rand_bb_make_bridge.zdraws">zDraws</a> : RealVector.vector
  } -&gt; RealVector.vector
  val <a href="#val-g05xb">g05xb</a> : {
    <a href="#fld-g05xb.times">times</a> : RealVector.vector, <a href="#fld-g05xb.startval">startVal</a> : real, <a href="#fld-g05xb.endval">endVal</a> : real, <a href="#fld-g05xb.sigma">sigma</a> : real, <a href="#fld-g05xb.npaths">nPaths</a> : int, <a href="#fld-g05xb.engine">engine</a> : rng_state
  } -&gt; Tensor.f64 * rng_state
  val <a href="#val-nag_rand_bb_paths">nag_rand_bb_paths</a> : {
    <a href="#fld-nag_rand_bb_paths.times">times</a> : RealVector.vector, <a href="#fld-nag_rand_bb_paths.startval">startVal</a> : real, <a href="#fld-nag_rand_bb_paths.endval">endVal</a> : real, <a href="#fld-nag_rand_bb_paths.sigma">sigma</a> : real, <a href="#fld-nag_rand_bb_paths.npaths">nPaths</a> : int, <a href="#fld-nag_rand_bb_paths.engine">engine</a> : rng_state
  } -&gt; Tensor.f64 * rng_state
  val <a href="#val-g05xc">g05xc</a> : {
    <a href="#fld-g05xc.limits">limits</a> : StatsLimits.t, <a href="#fld-g05xc.s0">s0</a> : RealVector.vector, <a href="#fld-g05xc.drift">drift</a> : RealVector.vector, <a href="#fld-g05xc.vol">vol</a> : RealVector.vector,
    <a href="#fld-g05xc.corr">corr</a> : Tensor.f64, <a href="#fld-g05xc.dt">dt</a> : real, <a href="#fld-g05xc.nsteps">nSteps</a> : int, <a href="#fld-g05xc.npaths">nPaths</a> : int, <a href="#fld-g05xc.engine">engine</a> : rng_state
  } -&gt; Tensor.f64 * rng_state
  val <a href="#val-nag_rand_gbm">nag_rand_gbm</a> : {
    <a href="#fld-nag_rand_gbm.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_rand_gbm.s0">s0</a> : RealVector.vector, <a href="#fld-nag_rand_gbm.drift">drift</a> : RealVector.vector, <a href="#fld-nag_rand_gbm.vol">vol</a> : RealVector.vector,
    <a href="#fld-nag_rand_gbm.corr">corr</a> : Tensor.f64, <a href="#fld-nag_rand_gbm.dt">dt</a> : real, <a href="#fld-nag_rand_gbm.nsteps">nSteps</a> : int, <a href="#fld-nag_rand_gbm.npaths">nPaths</a> : int, <a href="#fld-nag_rand_gbm.engine">engine</a> : rng_state
  } -&gt; Tensor.f64 * rng_state
  val <a href="#val-g05xd">g05xd</a> : {
    <a href="#fld-g05xd.limits">limits</a> : StatsLimits.t, <a href="#fld-g05xd.x0">x0</a> : real, <a href="#fld-g05xd.theta">theta</a> : real, <a href="#fld-g05xd.kappa">kappa</a> : real, <a href="#fld-g05xd.sigma">sigma</a> : real,
    <a href="#fld-g05xd.dt">dt</a> : real, <a href="#fld-g05xd.nsteps">nSteps</a> : int, <a href="#fld-g05xd.npaths">nPaths</a> : int, <a href="#fld-g05xd.engine">engine</a> : rng_state
  } -&gt; Tensor.f64 * rng_state
  val <a href="#val-nag_rand_ou">nag_rand_ou</a> : {
    <a href="#fld-nag_rand_ou.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_rand_ou.x0">x0</a> : real, <a href="#fld-nag_rand_ou.theta">theta</a> : real, <a href="#fld-nag_rand_ou.kappa">kappa</a> : real, <a href="#fld-nag_rand_ou.sigma">sigma</a> : real,
    <a href="#fld-nag_rand_ou.dt">dt</a> : real, <a href="#fld-nag_rand_ou.nsteps">nSteps</a> : int, <a href="#fld-nag_rand_ou.npaths">nPaths</a> : int, <a href="#fld-nag_rand_ou.engine">engine</a> : rng_state
  } -&gt; Tensor.f64 * rng_state
  val <a href="#val-g05xe">g05xe</a> : {
    <a href="#fld-g05xe.limits">limits</a> : StatsLimits.t, <a href="#fld-g05xe.x0">x0</a> : real, <a href="#fld-g05xe.theta">theta</a> : real, <a href="#fld-g05xe.kappa">kappa</a> : real, <a href="#fld-g05xe.sigma">sigma</a> : real,
    <a href="#fld-g05xe.dt">dt</a> : real, <a href="#fld-g05xe.nsteps">nSteps</a> : int, <a href="#fld-g05xe.npaths">nPaths</a> : int, <a href="#fld-g05xe.engine">engine</a> : rng_state
  } -&gt; Tensor.f64 * rng_state
  val <a href="#val-nag_rand_cir">nag_rand_cir</a> : {
    <a href="#fld-nag_rand_cir.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_rand_cir.x0">x0</a> : real, <a href="#fld-nag_rand_cir.theta">theta</a> : real, <a href="#fld-nag_rand_cir.kappa">kappa</a> : real, <a href="#fld-nag_rand_cir.sigma">sigma</a> : real,
    <a href="#fld-nag_rand_cir.dt">dt</a> : real, <a href="#fld-nag_rand_cir.nsteps">nSteps</a> : int, <a href="#fld-nag_rand_cir.npaths">nPaths</a> : int, <a href="#fld-nag_rand_cir.engine">engine</a> : rng_state
  } -&gt; Tensor.f64 * rng_state
  val <a href="#val-g05yl">g05yl</a> : {<a href="#fld-g05yl.sequence">sequence</a> : Qmc.sequence, <a href="#fld-g05yl.dim">dim</a> : int, <a href="#fld-g05yl.scrambling">scrambling</a> : Qmc.scrambling, <a href="#fld-g05yl.skip">skip</a> : int} -&gt; qmc_state
  val <a href="#val-nag_rand_quasi_init">nag_rand_quasi_init</a> : {<a href="#fld-nag_rand_quasi_init.sequence">sequence</a> : Qmc.sequence, <a href="#fld-nag_rand_quasi_init.dim">dim</a> : int, <a href="#fld-nag_rand_quasi_init.scrambling">scrambling</a> : Qmc.scrambling, <a href="#fld-nag_rand_quasi_init.skip">skip</a> : int} -&gt; qmc_state
  val <a href="#val-g05ym">g05ym</a> : int * qmc_state -&gt; RealVector.vector vector * qmc_state
  val <a href="#val-nag_rand_quasi_uniform">nag_rand_quasi_uniform</a> : int * qmc_state -&gt; RealVector.vector vector * qmc_state
  val <a href="#val-g05yj">g05yj</a> : {<a href="#fld-g05yj.mean">mean</a> : Tensor.f64, <a href="#fld-g05yj.cov">cov</a> : Tensor.f64, <a href="#fld-g05yj.n">n</a> : int, <a href="#fld-g05yj.qmc">qmc</a> : qmc_state} -&gt; Tensor.f64 * qmc_state
  val <a href="#val-nag_rand_quasi_normal">nag_rand_quasi_normal</a> : {<a href="#fld-nag_rand_quasi_normal.mean">mean</a> : Tensor.f64, <a href="#fld-nag_rand_quasi_normal.cov">cov</a> : Tensor.f64, <a href="#fld-nag_rand_quasi_normal.n">n</a> : int, <a href="#fld-nag_rand_quasi_normal.qmc">qmc</a> : qmc_state} -&gt; Tensor.f64 * qmc_state
  val <a href="#val-g05zm">g05zm</a> : {
    <a href="#fld-g05zm.limits">limits</a> : StatsLimits.t, <a href="#fld-g05zm.n">n</a> : int, <a href="#fld-g05zm.dx">dx</a> : real, <a href="#fld-g05zm.kernel">kernel</a> : StatsSim.cov_kernel,
    <a href="#fld-g05zm.nsamples">nSamples</a> : int, <a href="#fld-g05zm.maxpadfactor">maxPadFactor</a> : int, <a href="#fld-g05zm.engine">engine</a> : rng_state
  } -&gt; StatsSim.grf_result
  val <a href="#val-nag_rand_field_1d">nag_rand_field_1d</a> : {
    <a href="#fld-nag_rand_field_1d.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_rand_field_1d.n">n</a> : int, <a href="#fld-nag_rand_field_1d.dx">dx</a> : real, <a href="#fld-nag_rand_field_1d.kernel">kernel</a> : StatsSim.cov_kernel,
    <a href="#fld-nag_rand_field_1d.nsamples">nSamples</a> : int, <a href="#fld-nag_rand_field_1d.maxpadfactor">maxPadFactor</a> : int, <a href="#fld-nag_rand_field_1d.engine">engine</a> : rng_state
  } -&gt; StatsSim.grf_result
  val <a href="#val-g05zq">g05zq</a> : {
    <a href="#fld-g05zq.limits">limits</a> : StatsLimits.t, <a href="#fld-g05zq.nx">nx</a> : int, <a href="#fld-g05zq.ny">ny</a> : int, <a href="#fld-g05zq.dx">dx</a> : real, <a href="#fld-g05zq.dy">dy</a> : real, <a href="#fld-g05zq.kernel">kernel</a> : StatsSim.cov_kernel,
    <a href="#fld-g05zq.nsamples">nSamples</a> : int, <a href="#fld-g05zq.maxpadfactor">maxPadFactor</a> : int, <a href="#fld-g05zq.engine">engine</a> : rng_state
  } -&gt; StatsSim.grf_result
  val <a href="#val-nag_rand_field_2d">nag_rand_field_2d</a> : {
    <a href="#fld-nag_rand_field_2d.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_rand_field_2d.nx">nx</a> : int, <a href="#fld-nag_rand_field_2d.ny">ny</a> : int, <a href="#fld-nag_rand_field_2d.dx">dx</a> : real, <a href="#fld-nag_rand_field_2d.dy">dy</a> : real, <a href="#fld-nag_rand_field_2d.kernel">kernel</a> : StatsSim.cov_kernel,
    <a href="#fld-nag_rand_field_2d.nsamples">nSamples</a> : int, <a href="#fld-nag_rand_field_2d.maxpadfactor">maxPadFactor</a> : int, <a href="#fld-nag_rand_field_2d.engine">engine</a> : rng_state
  } -&gt; StatsSim.grf_result
  val <a href="#val-g05zt">g05zt</a> : {
    <a href="#fld-g05zt.limits">limits</a> : StatsLimits.t, <a href="#fld-g05zt.n">n</a> : int, <a href="#fld-g05zt.hurst">hurst</a> : real, <a href="#fld-g05zt.horizon">horizon</a> : real, <a href="#fld-g05zt.npaths">nPaths</a> : int, <a href="#fld-g05zt.engine">engine</a> : rng_state
  } -&gt; Tensor.f64 * rng_state
  val <a href="#val-nag_rand_fbm">nag_rand_fbm</a> : {
    <a href="#fld-nag_rand_fbm.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_rand_fbm.n">n</a> : int, <a href="#fld-nag_rand_fbm.hurst">hurst</a> : real, <a href="#fld-nag_rand_fbm.horizon">horizon</a> : real, <a href="#fld-nag_rand_fbm.npaths">nPaths</a> : int, <a href="#fld-nag_rand_fbm.engine">engine</a> : rng_state
  } -&gt; Tensor.f64 * rng_state
end
</pre>

### <a name="type-rng_state"></a>`rng_state`

```sml
type rng_state = RandomEngine.state
```

Immutable pseudo-random generator state handle ([`RandomEngine.state`](../../../random/sig/RANDOM_ENGINE.md#type-state)).

### <a name="type-qmc_state"></a>`qmc_state`

```sml
type qmc_state = Qmc.state
```

Immutable quasi-Monte Carlo generator state handle ([`Qmc.state`](../../../random/sig/QMC.md#type-state)).

### <a name="val-g05kf"></a>`g05kf`

```sml
val g05kf : RandomEngine.engine * Word64.word -> rng_state
```

`g05kf (eng, seed)` initializes a repeatable PRNG state ([`RandomEngine.init`](../../../random/sig/RANDOM_ENGINE.md#val-init)).

**Equivalents** NAG [`g05kf`](#val-g05kf) ([`nag_rand_init_repeat`](#val-nag_rand_init_repeat)).

### <a name="val-nag_rand_init_repeat"></a>`nag_rand_init_repeat`

```sml
val nag_rand_init_repeat : RandomEngine.engine * Word64.word -> rng_state
```

`nag_rand_init_repeat (eng, seed)` initializes a repeatable PRNG state ([`g05kf`](#val-g05kf)).

### <a name="val-g05kh"></a>`g05kh`

```sml
val g05kh : {streams : int, index : int} -> rng_state -> rng_state
```

`g05kh opts s` configures leapfrog substream `index` of `streams` ([`RandomEngine.leapfrog`](../../../random/sig/RANDOM_ENGINE.md#val-leapfrog)).

**Equivalents** NAG [`g05kh`](#val-g05kh) ([`nag_rand_leap_frog`](#val-nag_rand_leap_frog)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05kh.streams"></a>`streams` | `int` |  |
| <a name="fld-g05kh.index"></a>`index` | `int` |  |

### <a name="val-nag_rand_leap_frog"></a>`nag_rand_leap_frog`

```sml
val nag_rand_leap_frog : {streams : int, index : int} -> rng_state -> rng_state
```

`nag_rand_leap_frog opts s` configures leapfrog substream ([`g05kh`](#val-g05kh)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_leap_frog.streams"></a>`streams` | `int` |  |
| <a name="fld-nag_rand_leap_frog.index"></a>`index` | `int` |  |

### <a name="val-g05kj"></a>`g05kj`

```sml
val g05kj : IntInf.int * rng_state -> rng_state
```

`g05kj (steps, s)` advances PRNG state by `steps` draws ([`RandomEngine.skipAhead`](../../../random/sig/RANDOM_ENGINE.md#val-skipahead)).

**Equivalents** NAG [`g05kj`](#val-g05kj) ([`nag_rand_skip_ahead`](#val-nag_rand_skip_ahead)).

### <a name="val-nag_rand_skip_ahead"></a>`nag_rand_skip_ahead`

```sml
val nag_rand_skip_ahead : IntInf.int * rng_state -> rng_state
```

`nag_rand_skip_ahead (steps, s)` skips ahead `steps` draws ([`g05kj`](#val-g05kj)).

### <a name="val-g05sa"></a>`g05sa`

```sml
val g05sa : int * rng_state -> RealVector.vector * rng_state
```

`g05sa (n, s)` generates `n` uniform `[0, 1)` variates ([`RandomEngine.fillReal`](../../../random/sig/RANDOM_ENGINE.md#val-fillreal)).

**Equivalents** NAG [`g05sa`](#val-g05sa) ([`nag_rand_basic`](#val-nag_rand_basic)).

### <a name="val-nag_rand_basic"></a>`nag_rand_basic`

```sml
val nag_rand_basic : int * rng_state -> RealVector.vector * rng_state
```

`nag_rand_basic (n, s)` generates uniform `[0, 1)` variates ([`g05sa`](#val-g05sa)).

### <a name="val-g05sk"></a>`g05sk`

```sml
val g05sk : {mu : real, sigma : real, n : int, engine : rng_state} -> RealVector.vector * rng_state
```

`g05sk args` generates `n` Normal `(mu, sigma)` variates ([`StatsSim.sampleDistN`](../../../stats/sig/STATS_SIM.md#val-sampledistn)).

**Equivalents** NAG [`g05sk`](#val-g05sk) ([`nag_rand_normal`](#val-nag_rand_normal)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05sk.mu"></a>`mu` | `real` |  |
| <a name="fld-g05sk.sigma"></a>`sigma` | `real` |  |
| <a name="fld-g05sk.n"></a>`n` | `int` |  |
| <a name="fld-g05sk.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_normal"></a>`nag_rand_normal`

```sml
val nag_rand_normal : {mu : real, sigma : real, n : int, engine : rng_state} -> RealVector.vector * rng_state
```

`nag_rand_normal args` generates Normal variates ([`g05sk`](#val-g05sk)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_normal.mu"></a>`mu` | `real` |  |
| <a name="fld-nag_rand_normal.sigma"></a>`sigma` | `real` |  |
| <a name="fld-nag_rand_normal.n"></a>`n` | `int` |  |
| <a name="fld-nag_rand_normal.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05pd"></a>`g05pd`

```sml
val g05pd : {
  n : int, burnIn : int, mu : real, omega : real,
  alpha : RealVector.vector, beta : RealVector.vector,
  gamma : RealVector.vector option, engine : rng_state
} -> {y : Tensor.f64, sigma : Tensor.f64, engine : rng_state}
```

`g05pd args` simulates a GARCH / GJR-GARCH path ([`StatsSim.simulateGarch`](../../../stats/sig/STATS_SIM.md#val-simulategarch)).

**Equivalents** NAG [`g05pd`](#val-g05pd) ([`nag_rand_garch`](#val-nag_rand_garch)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05pd.n"></a>`n` | `int` |  |
| <a name="fld-g05pd.burnin"></a>`burnIn` | `int` |  |
| <a name="fld-g05pd.mu"></a>`mu` | `real` |  |
| <a name="fld-g05pd.omega"></a>`omega` | `real` |  |
| <a name="fld-g05pd.alpha"></a>`alpha` | `RealVector.vector` |  |
| <a name="fld-g05pd.beta"></a>`beta` | `RealVector.vector` |  |
| <a name="fld-g05pd.gamma"></a>`gamma` | `RealVector.vector option` |  |
| <a name="fld-g05pd.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_garch"></a>`nag_rand_garch`

```sml
val nag_rand_garch : {
  n : int, burnIn : int, mu : real, omega : real,
  alpha : RealVector.vector, beta : RealVector.vector,
  gamma : RealVector.vector option, engine : rng_state
} -> {y : Tensor.f64, sigma : Tensor.f64, engine : rng_state}
```

`nag_rand_garch args` simulates a GARCH path ([`g05pd`](#val-g05pd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_garch.n"></a>`n` | `int` |  |
| <a name="fld-nag_rand_garch.burnin"></a>`burnIn` | `int` |  |
| <a name="fld-nag_rand_garch.mu"></a>`mu` | `real` |  |
| <a name="fld-nag_rand_garch.omega"></a>`omega` | `real` |  |
| <a name="fld-nag_rand_garch.alpha"></a>`alpha` | `RealVector.vector` |  |
| <a name="fld-nag_rand_garch.beta"></a>`beta` | `RealVector.vector` |  |
| <a name="fld-nag_rand_garch.gamma"></a>`gamma` | `RealVector.vector option` |  |
| <a name="fld-nag_rand_garch.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05ph"></a>`g05ph`

```sml
val g05ph : {
  n : int, burnIn : int, mu : real, ar : RealVector.vector,
  ma : RealVector.vector, sigma : real, engine : rng_state
} -> {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}
```

`g05ph args` simulates an ARMA path ([`StatsSim.simulateArma`](../../../stats/sig/STATS_SIM.md#val-simulatearma)).

**Equivalents** NAG [`g05ph`](#val-g05ph) ([`nag_rand_arma`](#val-nag_rand_arma)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05ph.n"></a>`n` | `int` |  |
| <a name="fld-g05ph.burnin"></a>`burnIn` | `int` |  |
| <a name="fld-g05ph.mu"></a>`mu` | `real` |  |
| <a name="fld-g05ph.ar"></a>`ar` | `RealVector.vector` |  |
| <a name="fld-g05ph.ma"></a>`ma` | `RealVector.vector` |  |
| <a name="fld-g05ph.sigma"></a>`sigma` | `real` |  |
| <a name="fld-g05ph.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_arma"></a>`nag_rand_arma`

```sml
val nag_rand_arma : {
  n : int, burnIn : int, mu : real, ar : RealVector.vector,
  ma : RealVector.vector, sigma : real, engine : rng_state
} -> {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}
```

`nag_rand_arma args` simulates an ARMA path ([`g05ph`](#val-g05ph)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_arma.n"></a>`n` | `int` |  |
| <a name="fld-nag_rand_arma.burnin"></a>`burnIn` | `int` |  |
| <a name="fld-nag_rand_arma.mu"></a>`mu` | `real` |  |
| <a name="fld-nag_rand_arma.ar"></a>`ar` | `RealVector.vector` |  |
| <a name="fld-nag_rand_arma.ma"></a>`ma` | `RealVector.vector` |  |
| <a name="fld-nag_rand_arma.sigma"></a>`sigma` | `real` |  |
| <a name="fld-nag_rand_arma.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05pm"></a>`g05pm`

```sml
val g05pm : {
  limits : StatsLimits.t, n : int, burnIn : int, mu : RealVector.vector,
  ar : Tensor.f64 option, ma : Tensor.f64 option, cov : Tensor.f64, engine : rng_state
} -> {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}
```

`g05pm args` simulates a multivariate VARMA path ([`StatsSim.simulateVarma`](../../../stats/sig/STATS_SIM.md#val-simulatevarma)).

**Equivalents** NAG [`g05pm`](#val-g05pm) ([`nag_rand_varma`](#val-nag_rand_varma)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05pm.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g05pm.n"></a>`n` | `int` |  |
| <a name="fld-g05pm.burnin"></a>`burnIn` | `int` |  |
| <a name="fld-g05pm.mu"></a>`mu` | `RealVector.vector` |  |
| <a name="fld-g05pm.ar"></a>`ar` | `Tensor.f64 option` |  |
| <a name="fld-g05pm.ma"></a>`ma` | `Tensor.f64 option` |  |
| <a name="fld-g05pm.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-g05pm.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_varma"></a>`nag_rand_varma`

```sml
val nag_rand_varma : {
  limits : StatsLimits.t, n : int, burnIn : int, mu : RealVector.vector,
  ar : Tensor.f64 option, ma : Tensor.f64 option, cov : Tensor.f64, engine : rng_state
} -> {y : Tensor.f64, innovations : Tensor.f64, engine : rng_state}
```

`nag_rand_varma args` simulates a multivariate VARMA path ([`g05pm`](#val-g05pm)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_varma.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_rand_varma.n"></a>`n` | `int` |  |
| <a name="fld-nag_rand_varma.burnin"></a>`burnIn` | `int` |  |
| <a name="fld-nag_rand_varma.mu"></a>`mu` | `RealVector.vector` |  |
| <a name="fld-nag_rand_varma.ar"></a>`ar` | `Tensor.f64 option` |  |
| <a name="fld-nag_rand_varma.ma"></a>`ma` | `Tensor.f64 option` |  |
| <a name="fld-nag_rand_varma.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-nag_rand_varma.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05rc"></a>`g05rc`

```sml
val g05rc : {copula : StatsDist.copula_t, n : int, engine : rng_state} -> Tensor.f64 * rng_state
```

`g05rc args` draws samples from a parametric copula ([`StatsSim.sampleCopula`](../../../stats/sig/STATS_SIM.md#val-samplecopula)).

**Equivalents** NAG [`g05rc`](#val-g05rc) ([`nag_rand_copula`](#val-nag_rand_copula)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05rc.copula"></a>`copula` | `StatsDist.copula_t` |  |
| <a name="fld-g05rc.n"></a>`n` | `int` |  |
| <a name="fld-g05rc.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_copula"></a>`nag_rand_copula`

```sml
val nag_rand_copula : {copula : StatsDist.copula_t, n : int, engine : rng_state} -> Tensor.f64 * rng_state
```

`nag_rand_copula args` draws copula samples ([`g05rc`](#val-g05rc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_copula.copula"></a>`copula` | `StatsDist.copula_t` |  |
| <a name="fld-nag_rand_copula.n"></a>`n` | `int` |  |
| <a name="fld-nag_rand_copula.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05ry"></a>`g05ry`

```sml
val g05ry : {df : real, mean : Tensor.f64, scale : Tensor.f64, n : int, engine : rng_state} -> Tensor.f64 * rng_state
```

`g05ry args` draws multivariate Student-t vectors ([`StatsSim.sampleMvStudentT`](../../../stats/sig/STATS_SIM.md#val-samplemvstudentt)).

**Equivalents** NAG [`g05ry`](#val-g05ry) ([`nag_rand_multi_students_t`](#val-nag_rand_multi_students_t)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05ry.df"></a>`df` | `real` |  |
| <a name="fld-g05ry.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-g05ry.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-g05ry.n"></a>`n` | `int` |  |
| <a name="fld-g05ry.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_multi_students_t"></a>`nag_rand_multi_students_t`

```sml
val nag_rand_multi_students_t : {df : real, mean : Tensor.f64, scale : Tensor.f64, n : int, engine : rng_state} -> Tensor.f64 * rng_state
```

`nag_rand_multi_students_t args` draws multivariate Student-t vectors ([`g05ry`](#val-g05ry)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_multi_students_t.df"></a>`df` | `real` |  |
| <a name="fld-nag_rand_multi_students_t.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-nag_rand_multi_students_t.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-nag_rand_multi_students_t.n"></a>`n` | `int` |  |
| <a name="fld-nag_rand_multi_students_t.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05rz"></a>`g05rz`

```sml
val g05rz : {mean : Tensor.f64, cov : Tensor.f64, n : int, engine : rng_state} -> Tensor.f64 * rng_state
```

`g05rz args` draws multivariate Normal vectors ([`StatsSim.sampleMvNormal`](../../../stats/sig/STATS_SIM.md#val-samplemvnormal)).

**Equivalents** NAG [`g05rz`](#val-g05rz) ([`nag_rand_multi_normal`](#val-nag_rand_multi_normal)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05rz.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-g05rz.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-g05rz.n"></a>`n` | `int` |  |
| <a name="fld-g05rz.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_multi_normal"></a>`nag_rand_multi_normal`

```sml
val nag_rand_multi_normal : {mean : Tensor.f64, cov : Tensor.f64, n : int, engine : rng_state} -> Tensor.f64 * rng_state
```

`nag_rand_multi_normal args` draws multivariate Normal vectors ([`g05rz`](#val-g05rz)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_multi_normal.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-nag_rand_multi_normal.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-nag_rand_multi_normal.n"></a>`n` | `int` |  |
| <a name="fld-nag_rand_multi_normal.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05xa"></a>`g05xa`

```sml
val g05xa : {
  times : RealVector.vector, startVal : real, endVal : real, sigma : real, zDraws : RealVector.vector
} -> RealVector.vector
```

`g05xa args` constructs an exact dyadic Brownian bridge path ([`StatsSim.brownianBridge`](../../../stats/sig/STATS_SIM.md#val-brownianbridge)).

**Equivalents** NAG [`g05xa`](#val-g05xa) ([`nag_rand_bb_make_bridge`](#val-nag_rand_bb_make_bridge)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05xa.times"></a>`times` | `RealVector.vector` |  |
| <a name="fld-g05xa.startval"></a>`startVal` | `real` |  |
| <a name="fld-g05xa.endval"></a>`endVal` | `real` |  |
| <a name="fld-g05xa.sigma"></a>`sigma` | `real` |  |
| <a name="fld-g05xa.zdraws"></a>`zDraws` | `RealVector.vector` |  |

### <a name="val-nag_rand_bb_make_bridge"></a>`nag_rand_bb_make_bridge`

```sml
val nag_rand_bb_make_bridge : {
  times : RealVector.vector, startVal : real, endVal : real, sigma : real, zDraws : RealVector.vector
} -> RealVector.vector
```

`nag_rand_bb_make_bridge args` constructs a dyadic Brownian bridge path ([`g05xa`](#val-g05xa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_bb_make_bridge.times"></a>`times` | `RealVector.vector` |  |
| <a name="fld-nag_rand_bb_make_bridge.startval"></a>`startVal` | `real` |  |
| <a name="fld-nag_rand_bb_make_bridge.endval"></a>`endVal` | `real` |  |
| <a name="fld-nag_rand_bb_make_bridge.sigma"></a>`sigma` | `real` |  |
| <a name="fld-nag_rand_bb_make_bridge.zdraws"></a>`zDraws` | `RealVector.vector` |  |

### <a name="val-g05xb"></a>`g05xb`

```sml
val g05xb : {
  times : RealVector.vector, startVal : real, endVal : real, sigma : real, nPaths : int, engine : rng_state
} -> Tensor.f64 * rng_state
```

`g05xb args` simulates Brownian bridge paths ([`StatsSim.brownianBridgePaths`](../../../stats/sig/STATS_SIM.md#val-brownianbridgepaths)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05xb.times"></a>`times` | `RealVector.vector` |  |
| <a name="fld-g05xb.startval"></a>`startVal` | `real` |  |
| <a name="fld-g05xb.endval"></a>`endVal` | `real` |  |
| <a name="fld-g05xb.sigma"></a>`sigma` | `real` |  |
| <a name="fld-g05xb.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-g05xb.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_bb_paths"></a>`nag_rand_bb_paths`

```sml
val nag_rand_bb_paths : {
  times : RealVector.vector, startVal : real, endVal : real, sigma : real, nPaths : int, engine : rng_state
} -> Tensor.f64 * rng_state
```

`nag_rand_bb_paths args` simulates Brownian bridge paths ([`g05xb`](#val-g05xb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_bb_paths.times"></a>`times` | `RealVector.vector` |  |
| <a name="fld-nag_rand_bb_paths.startval"></a>`startVal` | `real` |  |
| <a name="fld-nag_rand_bb_paths.endval"></a>`endVal` | `real` |  |
| <a name="fld-nag_rand_bb_paths.sigma"></a>`sigma` | `real` |  |
| <a name="fld-nag_rand_bb_paths.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-nag_rand_bb_paths.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05xc"></a>`g05xc`

```sml
val g05xc : {
  limits : StatsLimits.t, s0 : RealVector.vector, drift : RealVector.vector, vol : RealVector.vector,
  corr : Tensor.f64, dt : real, nSteps : int, nPaths : int, engine : rng_state
} -> Tensor.f64 * rng_state
```

`g05xc args` simulates correlated multi-asset GBM paths ([`StatsSim.simulateGbm`](../../../stats/sig/STATS_SIM.md#val-simulategbm)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05xc.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g05xc.s0"></a>`s0` | `RealVector.vector` |  |
| <a name="fld-g05xc.drift"></a>`drift` | `RealVector.vector` |  |
| <a name="fld-g05xc.vol"></a>`vol` | `RealVector.vector` |  |
| <a name="fld-g05xc.corr"></a>`corr` | `Tensor.f64` |  |
| <a name="fld-g05xc.dt"></a>`dt` | `real` |  |
| <a name="fld-g05xc.nsteps"></a>`nSteps` | `int` |  |
| <a name="fld-g05xc.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-g05xc.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_gbm"></a>`nag_rand_gbm`

```sml
val nag_rand_gbm : {
  limits : StatsLimits.t, s0 : RealVector.vector, drift : RealVector.vector, vol : RealVector.vector,
  corr : Tensor.f64, dt : real, nSteps : int, nPaths : int, engine : rng_state
} -> Tensor.f64 * rng_state
```

`nag_rand_gbm args` simulates correlated GBM paths ([`g05xc`](#val-g05xc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_gbm.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_rand_gbm.s0"></a>`s0` | `RealVector.vector` |  |
| <a name="fld-nag_rand_gbm.drift"></a>`drift` | `RealVector.vector` |  |
| <a name="fld-nag_rand_gbm.vol"></a>`vol` | `RealVector.vector` |  |
| <a name="fld-nag_rand_gbm.corr"></a>`corr` | `Tensor.f64` |  |
| <a name="fld-nag_rand_gbm.dt"></a>`dt` | `real` |  |
| <a name="fld-nag_rand_gbm.nsteps"></a>`nSteps` | `int` |  |
| <a name="fld-nag_rand_gbm.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-nag_rand_gbm.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05xd"></a>`g05xd`

```sml
val g05xd : {
  limits : StatsLimits.t, x0 : real, theta : real, kappa : real, sigma : real,
  dt : real, nSteps : int, nPaths : int, engine : rng_state
} -> Tensor.f64 * rng_state
```

`g05xd args` simulates exact Ornstein-Uhlenbeck paths ([`StatsSim.simulateOu`](../../../stats/sig/STATS_SIM.md#val-simulateou)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05xd.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g05xd.x0"></a>`x0` | `real` |  |
| <a name="fld-g05xd.theta"></a>`theta` | `real` |  |
| <a name="fld-g05xd.kappa"></a>`kappa` | `real` |  |
| <a name="fld-g05xd.sigma"></a>`sigma` | `real` |  |
| <a name="fld-g05xd.dt"></a>`dt` | `real` |  |
| <a name="fld-g05xd.nsteps"></a>`nSteps` | `int` |  |
| <a name="fld-g05xd.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-g05xd.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_ou"></a>`nag_rand_ou`

```sml
val nag_rand_ou : {
  limits : StatsLimits.t, x0 : real, theta : real, kappa : real, sigma : real,
  dt : real, nSteps : int, nPaths : int, engine : rng_state
} -> Tensor.f64 * rng_state
```

`nag_rand_ou args` simulates Ornstein-Uhlenbeck paths ([`g05xd`](#val-g05xd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_ou.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_rand_ou.x0"></a>`x0` | `real` |  |
| <a name="fld-nag_rand_ou.theta"></a>`theta` | `real` |  |
| <a name="fld-nag_rand_ou.kappa"></a>`kappa` | `real` |  |
| <a name="fld-nag_rand_ou.sigma"></a>`sigma` | `real` |  |
| <a name="fld-nag_rand_ou.dt"></a>`dt` | `real` |  |
| <a name="fld-nag_rand_ou.nsteps"></a>`nSteps` | `int` |  |
| <a name="fld-nag_rand_ou.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-nag_rand_ou.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05xe"></a>`g05xe`

```sml
val g05xe : {
  limits : StatsLimits.t, x0 : real, theta : real, kappa : real, sigma : real,
  dt : real, nSteps : int, nPaths : int, engine : rng_state
} -> Tensor.f64 * rng_state
```

`g05xe args` simulates exact Cox-Ingersoll-Ross paths ([`StatsSim.simulateCir`](../../../stats/sig/STATS_SIM.md#val-simulatecir)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05xe.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g05xe.x0"></a>`x0` | `real` |  |
| <a name="fld-g05xe.theta"></a>`theta` | `real` |  |
| <a name="fld-g05xe.kappa"></a>`kappa` | `real` |  |
| <a name="fld-g05xe.sigma"></a>`sigma` | `real` |  |
| <a name="fld-g05xe.dt"></a>`dt` | `real` |  |
| <a name="fld-g05xe.nsteps"></a>`nSteps` | `int` |  |
| <a name="fld-g05xe.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-g05xe.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_cir"></a>`nag_rand_cir`

```sml
val nag_rand_cir : {
  limits : StatsLimits.t, x0 : real, theta : real, kappa : real, sigma : real,
  dt : real, nSteps : int, nPaths : int, engine : rng_state
} -> Tensor.f64 * rng_state
```

`nag_rand_cir args` simulates Cox-Ingersoll-Ross paths ([`g05xe`](#val-g05xe)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_cir.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_rand_cir.x0"></a>`x0` | `real` |  |
| <a name="fld-nag_rand_cir.theta"></a>`theta` | `real` |  |
| <a name="fld-nag_rand_cir.kappa"></a>`kappa` | `real` |  |
| <a name="fld-nag_rand_cir.sigma"></a>`sigma` | `real` |  |
| <a name="fld-nag_rand_cir.dt"></a>`dt` | `real` |  |
| <a name="fld-nag_rand_cir.nsteps"></a>`nSteps` | `int` |  |
| <a name="fld-nag_rand_cir.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-nag_rand_cir.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05yl"></a>`g05yl`

```sml
val g05yl : {sequence : Qmc.sequence, dim : int, scrambling : Qmc.scrambling, skip : int} -> qmc_state
```

`g05yl args` initializes an immutable quasi-random sequence handle ([`Qmc.init`](../../../random/sig/QMC.md#val-init)).

**Equivalents** NAG [`g05yl`](#val-g05yl) ([`nag_rand_quasi_init`](#val-nag_rand_quasi_init)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05yl.sequence"></a>`sequence` | `Qmc.sequence` |  |
| <a name="fld-g05yl.dim"></a>`dim` | `int` |  |
| <a name="fld-g05yl.scrambling"></a>`scrambling` | `Qmc.scrambling` |  |
| <a name="fld-g05yl.skip"></a>`skip` | `int` |  |

### <a name="val-nag_rand_quasi_init"></a>`nag_rand_quasi_init`

```sml
val nag_rand_quasi_init : {sequence : Qmc.sequence, dim : int, scrambling : Qmc.scrambling, skip : int} -> qmc_state
```

`nag_rand_quasi_init args` initializes a QMC sequence handle ([`g05yl`](#val-g05yl)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_quasi_init.sequence"></a>`sequence` | `Qmc.sequence` |  |
| <a name="fld-nag_rand_quasi_init.dim"></a>`dim` | `int` |  |
| <a name="fld-nag_rand_quasi_init.scrambling"></a>`scrambling` | `Qmc.scrambling` |  |
| <a name="fld-nag_rand_quasi_init.skip"></a>`skip` | `int` |  |

### <a name="val-g05ym"></a>`g05ym`

```sml
val g05ym : int * qmc_state -> RealVector.vector vector * qmc_state
```

`g05ym (n, q)` draws `n` quasi-random uniform points ([`Qmc.take`](../../../random/sig/QMC.md#val-take)).

**Equivalents** NAG [`g05ym`](#val-g05ym) ([`nag_rand_quasi_uniform`](#val-nag_rand_quasi_uniform)).

### <a name="val-nag_rand_quasi_uniform"></a>`nag_rand_quasi_uniform`

```sml
val nag_rand_quasi_uniform : int * qmc_state -> RealVector.vector vector * qmc_state
```

`nag_rand_quasi_uniform (n, q)` draws quasi-random uniform points ([`g05ym`](#val-g05ym)).

### <a name="val-g05yj"></a>`g05yj`

```sml
val g05yj : {mean : Tensor.f64, cov : Tensor.f64, n : int, qmc : qmc_state} -> Tensor.f64 * qmc_state
```

`g05yj args` draws quasi-random multivariate Normal vectors ([`StatsSim.sampleMvNormalQmc`](../../../stats/sig/STATS_SIM.md#val-samplemvnormalqmc)).

**Equivalents** NAG [`g05yj`](#val-g05yj) ([`nag_rand_quasi_normal`](#val-nag_rand_quasi_normal)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05yj.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-g05yj.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-g05yj.n"></a>`n` | `int` |  |
| <a name="fld-g05yj.qmc"></a>`qmc` | `qmc_state` |  |

### <a name="val-nag_rand_quasi_normal"></a>`nag_rand_quasi_normal`

```sml
val nag_rand_quasi_normal : {mean : Tensor.f64, cov : Tensor.f64, n : int, qmc : qmc_state} -> Tensor.f64 * qmc_state
```

`nag_rand_quasi_normal args` draws quasi-random multivariate Normal vectors ([`g05yj`](#val-g05yj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_quasi_normal.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-nag_rand_quasi_normal.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-nag_rand_quasi_normal.n"></a>`n` | `int` |  |
| <a name="fld-nag_rand_quasi_normal.qmc"></a>`qmc` | `qmc_state` |  |

### <a name="val-g05zm"></a>`g05zm`

```sml
val g05zm : {
  limits : StatsLimits.t, n : int, dx : real, kernel : StatsSim.cov_kernel,
  nSamples : int, maxPadFactor : int, engine : rng_state
} -> StatsSim.grf_result
```

`g05zm args` simulates 1D stationary Gaussian random fields via circulant embedding ([`StatsSim.circulantEmbed1d`](../../../stats/sig/STATS_SIM.md#val-circulantembed1d)).

**Equivalents** NAG [`g05zm`](#val-g05zm) ([`nag_rand_field_1d`](#val-nag_rand_field_1d)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05zm.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g05zm.n"></a>`n` | `int` |  |
| <a name="fld-g05zm.dx"></a>`dx` | `real` |  |
| <a name="fld-g05zm.kernel"></a>`kernel` | `StatsSim.cov_kernel` |  |
| <a name="fld-g05zm.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-g05zm.maxpadfactor"></a>`maxPadFactor` | `int` |  |
| <a name="fld-g05zm.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_field_1d"></a>`nag_rand_field_1d`

```sml
val nag_rand_field_1d : {
  limits : StatsLimits.t, n : int, dx : real, kernel : StatsSim.cov_kernel,
  nSamples : int, maxPadFactor : int, engine : rng_state
} -> StatsSim.grf_result
```

`nag_rand_field_1d args` simulates 1D stationary Gaussian random fields ([`g05zm`](#val-g05zm)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_field_1d.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_rand_field_1d.n"></a>`n` | `int` |  |
| <a name="fld-nag_rand_field_1d.dx"></a>`dx` | `real` |  |
| <a name="fld-nag_rand_field_1d.kernel"></a>`kernel` | `StatsSim.cov_kernel` |  |
| <a name="fld-nag_rand_field_1d.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-nag_rand_field_1d.maxpadfactor"></a>`maxPadFactor` | `int` |  |
| <a name="fld-nag_rand_field_1d.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05zq"></a>`g05zq`

```sml
val g05zq : {
  limits : StatsLimits.t, nx : int, ny : int, dx : real, dy : real, kernel : StatsSim.cov_kernel,
  nSamples : int, maxPadFactor : int, engine : rng_state
} -> StatsSim.grf_result
```

`g05zq args` simulates 2D stationary Gaussian random fields via 2D circulant embedding ([`StatsSim.circulantEmbed2d`](../../../stats/sig/STATS_SIM.md#val-circulantembed2d)).

**Equivalents** NAG [`g05zq`](#val-g05zq) ([`nag_rand_field_2d`](#val-nag_rand_field_2d)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05zq.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g05zq.nx"></a>`nx` | `int` |  |
| <a name="fld-g05zq.ny"></a>`ny` | `int` |  |
| <a name="fld-g05zq.dx"></a>`dx` | `real` |  |
| <a name="fld-g05zq.dy"></a>`dy` | `real` |  |
| <a name="fld-g05zq.kernel"></a>`kernel` | `StatsSim.cov_kernel` |  |
| <a name="fld-g05zq.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-g05zq.maxpadfactor"></a>`maxPadFactor` | `int` |  |
| <a name="fld-g05zq.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_field_2d"></a>`nag_rand_field_2d`

```sml
val nag_rand_field_2d : {
  limits : StatsLimits.t, nx : int, ny : int, dx : real, dy : real, kernel : StatsSim.cov_kernel,
  nSamples : int, maxPadFactor : int, engine : rng_state
} -> StatsSim.grf_result
```

`nag_rand_field_2d args` simulates 2D stationary Gaussian random fields ([`g05zq`](#val-g05zq)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_field_2d.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_rand_field_2d.nx"></a>`nx` | `int` |  |
| <a name="fld-nag_rand_field_2d.ny"></a>`ny` | `int` |  |
| <a name="fld-nag_rand_field_2d.dx"></a>`dx` | `real` |  |
| <a name="fld-nag_rand_field_2d.dy"></a>`dy` | `real` |  |
| <a name="fld-nag_rand_field_2d.kernel"></a>`kernel` | `StatsSim.cov_kernel` |  |
| <a name="fld-nag_rand_field_2d.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-nag_rand_field_2d.maxpadfactor"></a>`maxPadFactor` | `int` |  |
| <a name="fld-nag_rand_field_2d.engine"></a>`engine` | `rng_state` |  |

### <a name="val-g05zt"></a>`g05zt`

```sml
val g05zt : {
  limits : StatsLimits.t, n : int, hurst : real, horizon : real, nPaths : int, engine : rng_state
} -> Tensor.f64 * rng_state
```

`g05zt args` simulates exact fractional Brownian motion paths ([`StatsSim.simulateFbm`](../../../stats/sig/STATS_SIM.md#val-simulatefbm)).

**Equivalents** NAG [`g05zt`](#val-g05zt) ([`nag_rand_fbm`](#val-nag_rand_fbm)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g05zt.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g05zt.n"></a>`n` | `int` |  |
| <a name="fld-g05zt.hurst"></a>`hurst` | `real` |  |
| <a name="fld-g05zt.horizon"></a>`horizon` | `real` |  |
| <a name="fld-g05zt.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-g05zt.engine"></a>`engine` | `rng_state` |  |

### <a name="val-nag_rand_fbm"></a>`nag_rand_fbm`

```sml
val nag_rand_fbm : {
  limits : StatsLimits.t, n : int, hurst : real, horizon : real, nPaths : int, engine : rng_state
} -> Tensor.f64 * rng_state
```

`nag_rand_fbm args` simulates fractional Brownian motion paths ([`g05zt`](#val-g05zt)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_fbm.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_rand_fbm.n"></a>`n` | `int` |  |
| <a name="fld-nag_rand_fbm.hurst"></a>`hurst` | `real` |  |
| <a name="fld-nag_rand_fbm.horizon"></a>`horizon` | `real` |  |
| <a name="fld-nag_rand_fbm.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-nag_rand_fbm.engine"></a>`engine` | `rng_state` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g05\_sig.sml; do not edit.</sub>
