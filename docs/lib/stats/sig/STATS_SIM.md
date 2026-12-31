# signature STATS_SIM

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_SIM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/stats/stats\_sim\_sig.sml](../../../../lib/stats/stats_sim_sig.sml) |

## Synopsis

```sml
signature STATS_SIM
structure StatsSim :> STATS_SIM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsSim`](../str/StatsSim.md) | Stochastic simulation (`G05`, docs/plans/math/nag/stats-g.md, P8.M4): `RandomEngine`\- and `Qmc`\-backed samplers, dyadic Brownian bridge, correlated GBM/OU/CIR SDEs, 1D/2D FFT circulant-embedding Gaussian random fields &amp; fBm, and ARMA/VARMA/GARCH path simulators. | [lib/stats/stats\_sim.sml](../../../../lib/stats/stats_sim.sml) |

Stochastic simulation (`G05`): [`RandomEngine`](../../random/str/RandomEngine.md)\- and [`Qmc`](../../random/str/Qmc.md)\-backed univariate,
multivariate, and copula samplers; exact dyadic Brownian bridge and
correlated GBM/OU/CIR SDE simulators; Dietrich-Newsam / Wood-Chan 1D &amp; 2D
circulant-embedding stationary Gaussian random fields and fractional Brownian
motion over [`Fft`](../../fft/str/Fft.md); and ARMA/VARMA/GARCH path generators.

**Equivalents** NAG Mark 31.1 `G05` (`g05k*`, `g05p*`, `g05q*`, `g05r*`\-`t*`,
`g05xa`\-`xe`, `g05y*`, `g05zm`\-`zt`); Dietrich &amp; Newsam (1997); Wood &amp; Chan
(1994); Glasserman (2004).

## Contents

[\`RandomEngine\` &amp; \`Qmc\` Distribution and Copula Samplers (\`G05Q\*\`, \`G05R\*\`-\`T\*\`)](#randomengine--qmc-distribution-and-copula-samplers-g05q-g05r-t) &middot;
[Dyadic Brownian Bridge &amp; Correlated SDEs (\`G05XA\`-\`G05XE\`)](#dyadic-brownian-bridge--correlated-sdes-g05xa-g05xe) &middot;
[Circulant-Embedding 1D/2D Gaussian Random Fields &amp; fBm (\`G05ZM\`-\`G05ZT\`)](#circulant-embedding-1d2d-gaussian-random-fields--fbm-g05zm-g05zt) &middot;
[ARMA, VARMA &amp; GARCH Path Simulators (\`G05P\*\`)](#arma-varma--garch-path-simulators-g05p)

## Interface

<pre>
signature STATS_SIM =
sig
  datatype <a href="#type-cov_kernel">cov_kernel</a> =
      <a href="#con-kernelsqexp">KernelSqExp</a> of {<a href="#fld-kernelsqexp.lengthscale">lengthScale</a> : real, <a href="#fld-kernelsqexp.variance">variance</a> : real}
    | <a href="#con-kernelexp">KernelExp</a> of {<a href="#fld-kernelexp.lengthscale">lengthScale</a> : real, <a href="#fld-kernelexp.variance">variance</a> : real}
    | <a href="#con-kernelmatern">KernelMatern</a> of {<a href="#fld-kernelmatern.nu">nu</a> : real, <a href="#fld-kernelmatern.lengthscale">lengthScale</a> : real, <a href="#fld-kernelmatern.variance">variance</a> : real}
    | <a href="#con-kernelpowerlaw">KernelPowerLaw</a> of {<a href="#fld-kernelpowerlaw.alpha">alpha</a> : real, <a href="#fld-kernelpowerlaw.scale">scale</a> : real, <a href="#fld-kernelpowerlaw.variance">variance</a> : real}
    | <a href="#con-kernelcustom">KernelCustom</a> of real -&gt; real
  type <a href="#type-grf_result">grf_result</a> = {
    <a href="#fld-grf_result.samples">samples</a> : Tensor.f64,
    <a href="#fld-grf_result.embeddingsize">embeddingSize</a> : int list,
    <a href="#fld-grf_result.mineigenvalue">minEigenvalue</a> : real,
    <a href="#fld-grf_result.exactembedding">exactEmbedding</a> : bool,
    <a href="#fld-grf_result.engine">engine</a> : RandomEngine.state
  }
  val <a href="#val-sampledist">sampleDist</a> : Dist.t -&gt; RandomEngine.state -&gt; real * RandomEngine.state
  val <a href="#val-sampledistn">sampleDistN</a> : Dist.t -&gt; int * RandomEngine.state -&gt; RealVector.vector * RandomEngine.state
  val <a href="#val-sampledistqmc">sampleDistQmc</a> : Dist.t -&gt; int * Qmc.state -&gt; RealVector.vector * Qmc.state
  val <a href="#val-samplediscrete">sampleDiscrete</a> : Dist.discrete_t -&gt; RandomEngine.state -&gt; int * RandomEngine.state
  val <a href="#val-samplediscreten">sampleDiscreteN</a> : Dist.discrete_t -&gt; int * RandomEngine.state -&gt; int vector * RandomEngine.state
  val <a href="#val-samplemvnormal">sampleMvNormal</a> : {
    <a href="#fld-samplemvnormal.mean">mean</a> : Tensor.f64,
    <a href="#fld-samplemvnormal.cov">cov</a> : Tensor.f64,
    <a href="#fld-samplemvnormal.n">n</a> : int,
    <a href="#fld-samplemvnormal.engine">engine</a> : RandomEngine.state
  } -&gt; Tensor.f64 * RandomEngine.state
  val <a href="#val-samplemvnormalqmc">sampleMvNormalQmc</a> : {
    <a href="#fld-samplemvnormalqmc.mean">mean</a> : Tensor.f64,
    <a href="#fld-samplemvnormalqmc.cov">cov</a> : Tensor.f64,
    <a href="#fld-samplemvnormalqmc.n">n</a> : int,
    <a href="#fld-samplemvnormalqmc.qmc">qmc</a> : Qmc.state
  } -&gt; Tensor.f64 * Qmc.state
  val <a href="#val-samplemvstudentt">sampleMvStudentT</a> : {
    <a href="#fld-samplemvstudentt.df">df</a> : real,
    <a href="#fld-samplemvstudentt.mean">mean</a> : Tensor.f64,
    <a href="#fld-samplemvstudentt.scale">scale</a> : Tensor.f64,
    <a href="#fld-samplemvstudentt.n">n</a> : int,
    <a href="#fld-samplemvstudentt.engine">engine</a> : RandomEngine.state
  } -&gt; Tensor.f64 * RandomEngine.state
  val <a href="#val-samplecopula">sampleCopula</a> : {
    <a href="#fld-samplecopula.copula">copula</a> : StatsDist.copula_t,
    <a href="#fld-samplecopula.n">n</a> : int,
    <a href="#fld-samplecopula.engine">engine</a> : RandomEngine.state
  } -&gt; Tensor.f64 * RandomEngine.state
  val <a href="#val-samplecopulaqmc">sampleCopulaQmc</a> : {
    <a href="#fld-samplecopulaqmc.copula">copula</a> : StatsDist.copula_t,
    <a href="#fld-samplecopulaqmc.n">n</a> : int,
    <a href="#fld-samplecopulaqmc.qmc">qmc</a> : Qmc.state
  } -&gt; Tensor.f64 * Qmc.state
  val <a href="#val-brownianbridge">brownianBridge</a> : {
    <a href="#fld-brownianbridge.times">times</a> : RealVector.vector,
    <a href="#fld-brownianbridge.startval">startVal</a> : real,
    <a href="#fld-brownianbridge.endval">endVal</a> : real,
    <a href="#fld-brownianbridge.sigma">sigma</a> : real,
    <a href="#fld-brownianbridge.zdraws">zDraws</a> : RealVector.vector
  } -&gt; RealVector.vector
  val <a href="#val-brownianbridgepaths">brownianBridgePaths</a> : {
    <a href="#fld-brownianbridgepaths.times">times</a> : RealVector.vector,
    <a href="#fld-brownianbridgepaths.startval">startVal</a> : real,
    <a href="#fld-brownianbridgepaths.endval">endVal</a> : real,
    <a href="#fld-brownianbridgepaths.sigma">sigma</a> : real,
    <a href="#fld-brownianbridgepaths.npaths">nPaths</a> : int,
    <a href="#fld-brownianbridgepaths.engine">engine</a> : RandomEngine.state
  } -&gt; Tensor.f64 * RandomEngine.state
  val <a href="#val-simulategbm">simulateGbm</a> : {
    <a href="#fld-simulategbm.limits">limits</a> : StatsLimits.t,
    <a href="#fld-simulategbm.s0">s0</a> : RealVector.vector,
    <a href="#fld-simulategbm.drift">drift</a> : RealVector.vector,
    <a href="#fld-simulategbm.vol">vol</a> : RealVector.vector,
    <a href="#fld-simulategbm.corr">corr</a> : Tensor.f64,
    <a href="#fld-simulategbm.dt">dt</a> : real,
    <a href="#fld-simulategbm.nsteps">nSteps</a> : int,
    <a href="#fld-simulategbm.npaths">nPaths</a> : int,
    <a href="#fld-simulategbm.engine">engine</a> : RandomEngine.state
  } -&gt; Tensor.f64 * RandomEngine.state
  val <a href="#val-simulateou">simulateOu</a> : {
    <a href="#fld-simulateou.limits">limits</a> : StatsLimits.t,
    <a href="#fld-simulateou.x0">x0</a> : real,
    <a href="#fld-simulateou.theta">theta</a> : real,
    <a href="#fld-simulateou.kappa">kappa</a> : real,
    <a href="#fld-simulateou.sigma">sigma</a> : real,
    <a href="#fld-simulateou.dt">dt</a> : real,
    <a href="#fld-simulateou.nsteps">nSteps</a> : int,
    <a href="#fld-simulateou.npaths">nPaths</a> : int,
    <a href="#fld-simulateou.engine">engine</a> : RandomEngine.state
  } -&gt; Tensor.f64 * RandomEngine.state
  val <a href="#val-simulatecir">simulateCir</a> : {
    <a href="#fld-simulatecir.limits">limits</a> : StatsLimits.t,
    <a href="#fld-simulatecir.x0">x0</a> : real,
    <a href="#fld-simulatecir.theta">theta</a> : real,
    <a href="#fld-simulatecir.kappa">kappa</a> : real,
    <a href="#fld-simulatecir.sigma">sigma</a> : real,
    <a href="#fld-simulatecir.dt">dt</a> : real,
    <a href="#fld-simulatecir.nsteps">nSteps</a> : int,
    <a href="#fld-simulatecir.npaths">nPaths</a> : int,
    <a href="#fld-simulatecir.engine">engine</a> : RandomEngine.state
  } -&gt; Tensor.f64 * RandomEngine.state
  val <a href="#val-circulantembed1d">circulantEmbed1d</a> : {
    <a href="#fld-circulantembed1d.limits">limits</a> : StatsLimits.t,
    <a href="#fld-circulantembed1d.n">n</a> : int,
    <a href="#fld-circulantembed1d.dx">dx</a> : real,
    <a href="#fld-circulantembed1d.kernel">kernel</a> : cov_kernel,
    <a href="#fld-circulantembed1d.nsamples">nSamples</a> : int,
    <a href="#fld-circulantembed1d.maxpadfactor">maxPadFactor</a> : int,
    <a href="#fld-circulantembed1d.engine">engine</a> : RandomEngine.state
  } -&gt; grf_result
  val <a href="#val-circulantembed2d">circulantEmbed2d</a> : {
    <a href="#fld-circulantembed2d.limits">limits</a> : StatsLimits.t,
    <a href="#fld-circulantembed2d.nx">nx</a> : int,
    <a href="#fld-circulantembed2d.ny">ny</a> : int,
    <a href="#fld-circulantembed2d.dx">dx</a> : real,
    <a href="#fld-circulantembed2d.dy">dy</a> : real,
    <a href="#fld-circulantembed2d.kernel">kernel</a> : cov_kernel,
    <a href="#fld-circulantembed2d.nsamples">nSamples</a> : int,
    <a href="#fld-circulantembed2d.maxpadfactor">maxPadFactor</a> : int,
    <a href="#fld-circulantembed2d.engine">engine</a> : RandomEngine.state
  } -&gt; grf_result
  val <a href="#val-simulatefbm">simulateFbm</a> : {
    <a href="#fld-simulatefbm.limits">limits</a> : StatsLimits.t,
    <a href="#fld-simulatefbm.n">n</a> : int,
    <a href="#fld-simulatefbm.hurst">hurst</a> : real,
    <a href="#fld-simulatefbm.horizon">horizon</a> : real,
    <a href="#fld-simulatefbm.npaths">nPaths</a> : int,
    <a href="#fld-simulatefbm.engine">engine</a> : RandomEngine.state
  } -&gt; Tensor.f64 * RandomEngine.state
  val <a href="#val-simulatearma">simulateArma</a> : {
    <a href="#fld-simulatearma.n">n</a> : int,
    <a href="#fld-simulatearma.burnin">burnIn</a> : int,
    <a href="#fld-simulatearma.mu">mu</a> : real,
    <a href="#fld-simulatearma.ar">ar</a> : RealVector.vector,
    <a href="#fld-simulatearma.ma">ma</a> : RealVector.vector,
    <a href="#fld-simulatearma.sigma">sigma</a> : real,
    <a href="#fld-simulatearma.engine">engine</a> : RandomEngine.state
  } -&gt; {y : Tensor.f64, innovations : Tensor.f64, engine : RandomEngine.state}
  val <a href="#val-simulatevarma">simulateVarma</a> : {
    <a href="#fld-simulatevarma.limits">limits</a> : StatsLimits.t,
    <a href="#fld-simulatevarma.n">n</a> : int,
    <a href="#fld-simulatevarma.burnin">burnIn</a> : int,
    <a href="#fld-simulatevarma.mu">mu</a> : RealVector.vector,
    <a href="#fld-simulatevarma.ar">ar</a> : Tensor.f64 option,
    <a href="#fld-simulatevarma.ma">ma</a> : Tensor.f64 option,
    <a href="#fld-simulatevarma.cov">cov</a> : Tensor.f64,
    <a href="#fld-simulatevarma.engine">engine</a> : RandomEngine.state
  } -&gt; {y : Tensor.f64, innovations : Tensor.f64, engine : RandomEngine.state}
  val <a href="#val-simulategarch">simulateGarch</a> : {
    <a href="#fld-simulategarch.n">n</a> : int,
    <a href="#fld-simulategarch.burnin">burnIn</a> : int,
    <a href="#fld-simulategarch.mu">mu</a> : real,
    <a href="#fld-simulategarch.omega">omega</a> : real,
    <a href="#fld-simulategarch.alpha">alpha</a> : RealVector.vector,
    <a href="#fld-simulategarch.beta">beta</a> : RealVector.vector,
    <a href="#fld-simulategarch.gamma">gamma</a> : RealVector.vector option,
    <a href="#fld-simulategarch.engine">engine</a> : RandomEngine.state
  } -&gt; {y : Tensor.f64, sigma : Tensor.f64, engine : RandomEngine.state}
end
</pre>

### <a name="type-cov_kernel"></a>`cov_kernel`

```sml
datatype cov_kernel =
    KernelSqExp of {lengthScale : real, variance : real}
  | KernelExp of {lengthScale : real, variance : real}
  | KernelMatern of {nu : real, lengthScale : real, variance : real}
  | KernelPowerLaw of {alpha : real, scale : real, variance : real}
  | KernelCustom of real -> real
```

Stationary isotropic covariance kernel for 1D and 2D Gaussian random fields.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kernelsqexp"></a>`KernelSqExp` | `{lengthScale : real, variance : real}` | Squared-exponential (Gaussian) kernel `variance * exp(-r^2 / (2 * l^2))`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kernelsqexp.lengthscale"></a>`lengthScale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kernelsqexp.variance"></a>`variance` | `real` |  |
| <a name="con-kernelexp"></a>`KernelExp` | `{lengthScale : real, variance : real}` | Exponential (Ornstein-Uhlenbeck) kernel `variance * exp(-r / l)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kernelexp.lengthscale"></a>`lengthScale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kernelexp.variance"></a>`variance` | `real` |  |
| <a name="con-kernelmatern"></a>`KernelMatern` | `{nu : real, lengthScale : real, variance : real}` | Matern kernel of smoothness `nu > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kernelmatern.nu"></a>`nu` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kernelmatern.lengthscale"></a>`lengthScale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kernelmatern.variance"></a>`variance` | `real` |  |
| <a name="con-kernelpowerlaw"></a>`KernelPowerLaw` | `{alpha : real, scale : real, variance : real}` | Generalized Cauchy / power-law kernel `variance * (1 + (r / s)^2)^(-alpha / 2)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kernelpowerlaw.alpha"></a>`alpha` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kernelpowerlaw.scale"></a>`scale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kernelpowerlaw.variance"></a>`variance` | `real` |  |
| <a name="con-kernelcustom"></a>`KernelCustom` | `real -> real` | User-supplied positive-definite stationary covariance function `gamma(r)` for `r >= 0`. |

### <a name="type-grf_result"></a>`grf_result`

```sml
type grf_result = {
  samples : Tensor.f64,
  embeddingSize : int list,
  minEigenvalue : real,
  exactEmbedding : bool,
  engine : RandomEngine.state
}
```

Output of 1D or 2D circulant-embedding Gaussian random field simulation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grf_result.samples"></a>`samples` | `Tensor.f64` |  |
| <a name="fld-grf_result.embeddingsize"></a>`embeddingSize` | `int list` |  |
| <a name="fld-grf_result.mineigenvalue"></a>`minEigenvalue` | `real` |  |
| <a name="fld-grf_result.exactembedding"></a>`exactEmbedding` | `bool` |  |
| <a name="fld-grf_result.engine"></a>`engine` | `RandomEngine.state` |  |

## \`RandomEngine\` &amp; \`Qmc\` Distribution and Copula Samplers (\`G05Q\*\`, \`G05R\*\`-\`T\*\`)

### <a name="val-sampledist"></a>`sampleDist`

```sml
val sampleDist : Dist.t -> RandomEngine.state -> real * RandomEngine.state
```

`sampleDist d eng` draws one variate from continuous distribution `d` using immutable [`RandomEngine.state`](../../random/sig/RANDOM_ENGINE.md#type-state).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid distribution parameters.

### <a name="val-sampledistn"></a>`sampleDistN`

```sml
val sampleDistN : Dist.t -> int * RandomEngine.state -> RealVector.vector * RandomEngine.state
```

`sampleDistN d (n, eng)` draws `n` variates from `d` using `eng`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `d`, `n < 0`, or `n` exceeding limits.

### <a name="val-sampledistqmc"></a>`sampleDistQmc`

```sml
val sampleDistQmc : Dist.t -> int * Qmc.state -> RealVector.vector * Qmc.state
```

`sampleDistQmc d (n, qmc)` draws `n` quasi-random variates from `d` via inverse CDF over the first coordinate of `qmc`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `d`, `n < 0`, or `n` exceeding limits.

### <a name="val-samplediscrete"></a>`sampleDiscrete`

```sml
val sampleDiscrete : Dist.discrete_t -> RandomEngine.state -> int * RandomEngine.state
```

`sampleDiscrete d eng` draws one variate from discrete distribution `d` using `eng`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid distribution parameters.

### <a name="val-samplediscreten"></a>`sampleDiscreteN`

```sml
val sampleDiscreteN : Dist.discrete_t -> int * RandomEngine.state -> int vector * RandomEngine.state
```

`sampleDiscreteN d (n, eng)` draws `n` variates from discrete distribution `d` using `eng`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `d`, `n < 0`, or `n` exceeding limits.

### <a name="val-samplemvnormal"></a>`sampleMvNormal`

```sml
val sampleMvNormal : {
  mean : Tensor.f64,
  cov : Tensor.f64,
  n : int,
  engine : RandomEngine.state
} -> Tensor.f64 * RandomEngine.state
```

`sampleMvNormal {mean, cov, n, engine}` draws `[n, d]` samples from `N(mean, cov)` using `engine`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-SPD `cov`, invalid `n`, or limit violation.

**Equivalents** NAG `g05rz`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplemvnormal.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-samplemvnormal.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-samplemvnormal.n"></a>`n` | `int` |  |
| <a name="fld-samplemvnormal.engine"></a>`engine` | `RandomEngine.state` |  |

### <a name="val-samplemvnormalqmc"></a>`sampleMvNormalQmc`

```sml
val sampleMvNormalQmc : {
  mean : Tensor.f64,
  cov : Tensor.f64,
  n : int,
  qmc : Qmc.state
} -> Tensor.f64 * Qmc.state
```

`sampleMvNormalQmc {mean, cov, n, qmc}` draws `[n, d]` quasi-random normal vectors from `N(mean, cov)` using `qmc` (dim `d`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on dimension mismatch, non-SPD `cov`, invalid `n`, or limit violation.

**Equivalents** NAG `g05yj`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplemvnormalqmc.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-samplemvnormalqmc.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-samplemvnormalqmc.n"></a>`n` | `int` |  |
| <a name="fld-samplemvnormalqmc.qmc"></a>`qmc` | `Qmc.state` |  |

### <a name="val-samplemvstudentt"></a>`sampleMvStudentT`

```sml
val sampleMvStudentT : {
  df : real,
  mean : Tensor.f64,
  scale : Tensor.f64,
  n : int,
  engine : RandomEngine.state
} -> Tensor.f64 * RandomEngine.state
```

`sampleMvStudentT {df, mean, scale, n, engine}` draws `[n, d]` samples from multivariate Student-t `(df, mean, scale)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `df <= 0`, shape mismatch, non-SPD `scale`, or invalid `n`.

**Equivalents** NAG `g05ry`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplemvstudentt.df"></a>`df` | `real` |  |
| <a name="fld-samplemvstudentt.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-samplemvstudentt.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-samplemvstudentt.n"></a>`n` | `int` |  |
| <a name="fld-samplemvstudentt.engine"></a>`engine` | `RandomEngine.state` |  |

### <a name="val-samplecopula"></a>`sampleCopula`

```sml
val sampleCopula : {
  copula : StatsDist.copula_t,
  n : int,
  engine : RandomEngine.state
} -> Tensor.f64 * RandomEngine.state
```

`sampleCopula {copula, n, engine}` draws `[n, d]` uniform-marginal vectors from parametric `copula` using `engine`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `copula`, `n < 0`, or limit violation.

**Equivalents** NAG `g05rc`, `g05rd`, `g05q*`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplecopula.copula"></a>`copula` | `StatsDist.copula_t` |  |
| <a name="fld-samplecopula.n"></a>`n` | `int` |  |
| <a name="fld-samplecopula.engine"></a>`engine` | `RandomEngine.state` |  |

### <a name="val-samplecopulaqmc"></a>`sampleCopulaQmc`

```sml
val sampleCopulaQmc : {
  copula : StatsDist.copula_t,
  n : int,
  qmc : Qmc.state
} -> Tensor.f64 * Qmc.state
```

`sampleCopulaQmc {copula, n, qmc}` draws `[n, d]` quasi-random vectors from `copula` using `qmc` (dim `d`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `copula`, dimension mismatch, `n < 0`, or limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplecopulaqmc.copula"></a>`copula` | `StatsDist.copula_t` |  |
| <a name="fld-samplecopulaqmc.n"></a>`n` | `int` |  |
| <a name="fld-samplecopulaqmc.qmc"></a>`qmc` | `Qmc.state` |  |

## Dyadic Brownian Bridge &amp; Correlated SDEs (\`G05XA\`-\`G05XE\`)

### <a name="val-brownianbridge"></a>`brownianBridge`

```sml
val brownianBridge : {
  times : RealVector.vector,
  startVal : real,
  endVal : real,
  sigma : real,
  zDraws : RealVector.vector
} -> RealVector.vector
```

`brownianBridge {times, startVal, endVal, sigma, zDraws}` constructs an exact dyadic-bisection Brownian bridge path on `times`.

Requires `length zDraws = length times - 2` standard normals ordered by BFS dyadic bisection for QMC variance reduction.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-increasing `times`, length mismatch, `sigma < 0`, or non-finite inputs.

**Equivalents** NAG `g05xa`, `g05xb`, `g05xc`, `g05xd`, `g05xe`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-brownianbridge.times"></a>`times` | `RealVector.vector` |  |
| <a name="fld-brownianbridge.startval"></a>`startVal` | `real` |  |
| <a name="fld-brownianbridge.endval"></a>`endVal` | `real` |  |
| <a name="fld-brownianbridge.sigma"></a>`sigma` | `real` |  |
| <a name="fld-brownianbridge.zdraws"></a>`zDraws` | `RealVector.vector` |  |

### <a name="val-brownianbridgepaths"></a>`brownianBridgePaths`

```sml
val brownianBridgePaths : {
  times : RealVector.vector,
  startVal : real,
  endVal : real,
  sigma : real,
  nPaths : int,
  engine : RandomEngine.state
} -> Tensor.f64 * RandomEngine.state
```

`brownianBridgePaths {times, startVal, endVal, sigma, nPaths, engine}` simulates `[nPaths, m]` exact Brownian bridge paths using `engine`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `times`, `sigma < 0`, or invalid `nPaths`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-brownianbridgepaths.times"></a>`times` | `RealVector.vector` |  |
| <a name="fld-brownianbridgepaths.startval"></a>`startVal` | `real` |  |
| <a name="fld-brownianbridgepaths.endval"></a>`endVal` | `real` |  |
| <a name="fld-brownianbridgepaths.sigma"></a>`sigma` | `real` |  |
| <a name="fld-brownianbridgepaths.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-brownianbridgepaths.engine"></a>`engine` | `RandomEngine.state` |  |

### <a name="val-simulategbm"></a>`simulateGbm`

```sml
val simulateGbm : {
  limits : StatsLimits.t,
  s0 : RealVector.vector,
  drift : RealVector.vector,
  vol : RealVector.vector,
  corr : Tensor.f64,
  dt : real,
  nSteps : int,
  nPaths : int,
  engine : RandomEngine.state
} -> Tensor.f64 * RandomEngine.state
```

`simulateGbm spec` simulates `[nPaths, nSteps + 1, d]` exact correlated Geometric Brownian Motion paths.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-PSD `corr`, non-positive `s0`/`dt`, negative `vol`, or limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simulategbm.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-simulategbm.s0"></a>`s0` | `RealVector.vector` |  |
| <a name="fld-simulategbm.drift"></a>`drift` | `RealVector.vector` |  |
| <a name="fld-simulategbm.vol"></a>`vol` | `RealVector.vector` |  |
| <a name="fld-simulategbm.corr"></a>`corr` | `Tensor.f64` |  |
| <a name="fld-simulategbm.dt"></a>`dt` | `real` |  |
| <a name="fld-simulategbm.nsteps"></a>`nSteps` | `int` |  |
| <a name="fld-simulategbm.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-simulategbm.engine"></a>`engine` | `RandomEngine.state` |  |

### <a name="val-simulateou"></a>`simulateOu`

```sml
val simulateOu : {
  limits : StatsLimits.t,
  x0 : real,
  theta : real,
  kappa : real,
  sigma : real,
  dt : real,
  nSteps : int,
  nPaths : int,
  engine : RandomEngine.state
} -> Tensor.f64 * RandomEngine.state
```

`simulateOu spec` simulates `[nPaths, nSteps + 1]` exact discrete-time Ornstein-Uhlenbeck paths `dX = kappa * (theta - X) dt + sigma dW`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `kappa <= 0`, `sigma < 0`, `dt <= 0`, invalid dimensions, or limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simulateou.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-simulateou.x0"></a>`x0` | `real` |  |
| <a name="fld-simulateou.theta"></a>`theta` | `real` |  |
| <a name="fld-simulateou.kappa"></a>`kappa` | `real` |  |
| <a name="fld-simulateou.sigma"></a>`sigma` | `real` |  |
| <a name="fld-simulateou.dt"></a>`dt` | `real` |  |
| <a name="fld-simulateou.nsteps"></a>`nSteps` | `int` |  |
| <a name="fld-simulateou.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-simulateou.engine"></a>`engine` | `RandomEngine.state` |  |

### <a name="val-simulatecir"></a>`simulateCir`

```sml
val simulateCir : {
  limits : StatsLimits.t,
  x0 : real,
  theta : real,
  kappa : real,
  sigma : real,
  dt : real,
  nSteps : int,
  nPaths : int,
  engine : RandomEngine.state
} -> Tensor.f64 * RandomEngine.state
```

`simulateCir spec` simulates `[nPaths, nSteps + 1]` exact noncentral-chi-square Cox-Ingersoll-Ross paths `dX = kappa * (theta - X) dt + sigma sqrt(X) dW`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on negative `x0`/`theta`, `kappa <= 0`, `sigma < 0`, `dt <= 0`, or limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simulatecir.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-simulatecir.x0"></a>`x0` | `real` |  |
| <a name="fld-simulatecir.theta"></a>`theta` | `real` |  |
| <a name="fld-simulatecir.kappa"></a>`kappa` | `real` |  |
| <a name="fld-simulatecir.sigma"></a>`sigma` | `real` |  |
| <a name="fld-simulatecir.dt"></a>`dt` | `real` |  |
| <a name="fld-simulatecir.nsteps"></a>`nSteps` | `int` |  |
| <a name="fld-simulatecir.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-simulatecir.engine"></a>`engine` | `RandomEngine.state` |  |

## Circulant-Embedding 1D/2D Gaussian Random Fields &amp; fBm (\`G05ZM\`-\`G05ZT\`)

### <a name="val-circulantembed1d"></a>`circulantEmbed1d`

```sml
val circulantEmbed1d : {
  limits : StatsLimits.t,
  n : int,
  dx : real,
  kernel : cov_kernel,
  nSamples : int,
  maxPadFactor : int,
  engine : RandomEngine.state
} -> grf_result
```

`circulantEmbed1d spec` generates `[nSamples, n]` exact stationary 1D Gaussian random fields via Dietrich-Newsam / Wood-Chan FFT circulant embedding.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid grid/kernel parameters or limit violation.

**Equivalents** NAG `g05zm`, `g05zn`, `g05zp`; Dietrich &amp; Newsam (1997).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-circulantembed1d.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-circulantembed1d.n"></a>`n` | `int` |  |
| <a name="fld-circulantembed1d.dx"></a>`dx` | `real` |  |
| <a name="fld-circulantembed1d.kernel"></a>`kernel` | `cov_kernel` |  |
| <a name="fld-circulantembed1d.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-circulantembed1d.maxpadfactor"></a>`maxPadFactor` | `int` |  |
| <a name="fld-circulantembed1d.engine"></a>`engine` | `RandomEngine.state` |  |

### <a name="val-circulantembed2d"></a>`circulantEmbed2d`

```sml
val circulantEmbed2d : {
  limits : StatsLimits.t,
  nx : int,
  ny : int,
  dx : real,
  dy : real,
  kernel : cov_kernel,
  nSamples : int,
  maxPadFactor : int,
  engine : RandomEngine.state
} -> grf_result
```

`circulantEmbed2d spec` generates `[nSamples, nx, ny]` exact stationary 2D Gaussian random fields via 2D BCCB FFT circulant embedding.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid grid/kernel parameters or limit violation.

**Equivalents** NAG `g05zq`, `g05zr`, `g05zs`; Wood &amp; Chan (1994).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-circulantembed2d.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-circulantembed2d.nx"></a>`nx` | `int` |  |
| <a name="fld-circulantembed2d.ny"></a>`ny` | `int` |  |
| <a name="fld-circulantembed2d.dx"></a>`dx` | `real` |  |
| <a name="fld-circulantembed2d.dy"></a>`dy` | `real` |  |
| <a name="fld-circulantembed2d.kernel"></a>`kernel` | `cov_kernel` |  |
| <a name="fld-circulantembed2d.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-circulantembed2d.maxpadfactor"></a>`maxPadFactor` | `int` |  |
| <a name="fld-circulantembed2d.engine"></a>`engine` | `RandomEngine.state` |  |

### <a name="val-simulatefbm"></a>`simulateFbm`

```sml
val simulateFbm : {
  limits : StatsLimits.t,
  n : int,
  hurst : real,
  horizon : real,
  nPaths : int,
  engine : RandomEngine.state
} -> Tensor.f64 * RandomEngine.state
```

`simulateFbm spec` generates `[nPaths, n + 1]` exact fractional Brownian motion paths with Hurst exponent `hurst in (0, 1)` via Davies-Harte circulant embedding.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `hurst` outside `(0, 1)`, `horizon <= 0`, invalid `n`/`nPaths`, or limit violation.

**Equivalents** NAG `g05zm`/`g05zn` (fBm); Davies &amp; Harte (1987).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simulatefbm.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-simulatefbm.n"></a>`n` | `int` |  |
| <a name="fld-simulatefbm.hurst"></a>`hurst` | `real` |  |
| <a name="fld-simulatefbm.horizon"></a>`horizon` | `real` |  |
| <a name="fld-simulatefbm.npaths"></a>`nPaths` | `int` |  |
| <a name="fld-simulatefbm.engine"></a>`engine` | `RandomEngine.state` |  |

## ARMA, VARMA &amp; GARCH Path Simulators (\`G05P\*\`)

### <a name="val-simulatearma"></a>`simulateArma`

```sml
val simulateArma : {
  n : int,
  burnIn : int,
  mu : real,
  ar : RealVector.vector,
  ma : RealVector.vector,
  sigma : real,
  engine : RandomEngine.state
} -> {y : Tensor.f64, innovations : Tensor.f64, engine : RandomEngine.state}
```

`simulateArma spec` simulates a length-`n` stationary `ARMA(p, q)` series after `burnIn` steps using `engine`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `n`/`burnIn`/`sigma` or non-finite parameters.

**Equivalents** NAG `g05ph`, `g05pj`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simulatearma.n"></a>`n` | `int` |  |
| <a name="fld-simulatearma.burnin"></a>`burnIn` | `int` |  |
| <a name="fld-simulatearma.mu"></a>`mu` | `real` |  |
| <a name="fld-simulatearma.ar"></a>`ar` | `RealVector.vector` |  |
| <a name="fld-simulatearma.ma"></a>`ma` | `RealVector.vector` |  |
| <a name="fld-simulatearma.sigma"></a>`sigma` | `real` |  |
| <a name="fld-simulatearma.engine"></a>`engine` | `RandomEngine.state` |  |

### <a name="val-simulatevarma"></a>`simulateVarma`

```sml
val simulateVarma : {
  limits : StatsLimits.t,
  n : int,
  burnIn : int,
  mu : RealVector.vector,
  ar : Tensor.f64 option,
  ma : Tensor.f64 option,
  cov : Tensor.f64,
  engine : RandomEngine.state
} -> {y : Tensor.f64, innovations : Tensor.f64, engine : RandomEngine.state}
```

`simulateVarma spec` simulates an `[n, k]` multivariate `VARMA(p, q)` trajectory with AR tensor `[p, k, k]`, MA tensor `[q, k, k]`, and SPD `cov [k, k]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-SPD `cov`, invalid `n`/`burnIn`, or non-finite inputs.

**Equivalents** NAG `g05pm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simulatevarma.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-simulatevarma.n"></a>`n` | `int` |  |
| <a name="fld-simulatevarma.burnin"></a>`burnIn` | `int` |  |
| <a name="fld-simulatevarma.mu"></a>`mu` | `RealVector.vector` |  |
| <a name="fld-simulatevarma.ar"></a>`ar` | `Tensor.f64 option` |  |
| <a name="fld-simulatevarma.ma"></a>`ma` | `Tensor.f64 option` |  |
| <a name="fld-simulatevarma.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-simulatevarma.engine"></a>`engine` | `RandomEngine.state` |  |

### <a name="val-simulategarch"></a>`simulateGarch`

```sml
val simulateGarch : {
  n : int,
  burnIn : int,
  mu : real,
  omega : real,
  alpha : RealVector.vector,
  beta : RealVector.vector,
  gamma : RealVector.vector option,
  engine : RandomEngine.state
} -> {y : Tensor.f64, sigma : Tensor.f64, engine : RandomEngine.state}
```

`simulateGarch spec` simulates a length-`n` GARCH / GJR-GARCH return series and conditional volatilities `sigma_t`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `n`/`burnIn`/`omega`, negative weights, or non-stationary persistence `>= 1`.

**Equivalents** NAG `g05pd`, `g05pe`, `g05pf`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simulategarch.n"></a>`n` | `int` |  |
| <a name="fld-simulategarch.burnin"></a>`burnIn` | `int` |  |
| <a name="fld-simulategarch.mu"></a>`mu` | `real` |  |
| <a name="fld-simulategarch.omega"></a>`omega` | `real` |  |
| <a name="fld-simulategarch.alpha"></a>`alpha` | `RealVector.vector` |  |
| <a name="fld-simulategarch.beta"></a>`beta` | `RealVector.vector` |  |
| <a name="fld-simulategarch.gamma"></a>`gamma` | `RealVector.vector option` |  |
| <a name="fld-simulategarch.engine"></a>`engine` | `RandomEngine.state` |  |

---

<sub>Generated by runedoc from lib/stats/stats\_sim\_sig.sml; do not edit.</sub>
