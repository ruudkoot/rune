# signature MCMC

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **MCMC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/stats/mcmc\_sig.sml](../../../../lib/stats/mcmc_sig.sml) |

## Synopsis

```sml
signature MCMC
structure Mcmc :> MCMC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Mcmc`](../str/Mcmc.md) | Multi-chain Bayesian MCMC samplers: Stan-style windowed multinomial NUTS, fixed-step HMC, Haario-Saksman-Tamminen Adaptive MH, block/Metropolis-within- Gibbs, Neal Slice, Goodman-Weare Ensemble (`emcee`), and Tempered SMC. | [lib/stats/mcmc.sml](../../../../lib/stats/mcmc.sml) |

Multi-chain Bayesian MCMC samplers: Stan-style windowed multinomial NUTS,
fixed-step HMC, Haario-Saksman-Tamminen Adaptive MH, block/Metropolis-within-
Gibbs, Neal Slice, Goodman-Weare Ensemble (`emcee`), and Tempered SMC.

## Interface

<pre>
signature MCMC =
sig
  datatype <a href="#type-mass_matrix">mass_matrix</a> =
      <a href="#con-massidentity">MassIdentity</a>
    | <a href="#con-massdiagonal">MassDiagonal</a>
    | <a href="#con-massdense">MassDense</a>
  type <a href="#type-nuts_config">nuts_config</a> = {
    <a href="#fld-nuts_config.nchains">nChains</a> : int,
    <a href="#fld-nuts_config.nwarmup">nWarmup</a> : int,
    <a href="#fld-nuts_config.ndraws">nDraws</a> : int,
    <a href="#fld-nuts_config.thin">thin</a> : int,
    <a href="#fld-nuts_config.targetaccept">targetAccept</a> : real,
    <a href="#fld-nuts_config.maxtreedepth">maxTreeDepth</a> : int,
    <a href="#fld-nuts_config.initstepsize">initStepSize</a> : real option,
    <a href="#fld-nuts_config.massmatrix">massMatrix</a> : mass_matrix,
    <a href="#fld-nuts_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-sample_stats">sample_stats</a> = {
    <a href="#fld-sample_stats.lp">lp</a> : Tensor.f64,
    <a href="#fld-sample_stats.divergent">divergent</a> : Tensor.mask,
    <a href="#fld-sample_stats.energy">energy</a> : Tensor.f64,
    <a href="#fld-sample_stats.treedepth">treeDepth</a> : Tensor.i64,
    <a href="#fld-sample_stats.acceptstat">acceptStat</a> : Tensor.f64,
    <a href="#fld-sample_stats.stepsize">stepSize</a> : Tensor.f64
  }
  type <a href="#type-inference_data">inference_data</a> = {
    <a href="#fld-inference_data.nchains">nChains</a> : int,
    <a href="#fld-inference_data.ndraws">nDraws</a> : int,
    <a href="#fld-inference_data.posterior">posterior</a> : (string * Tensor.f64) list,
    <a href="#fld-inference_data.loglikelihood">logLikelihood</a> : Tensor.f64 option,
    <a href="#fld-inference_data.posteriorpredictive">posteriorPredictive</a> : (string * Tensor.f64) list,
    <a href="#fld-inference_data.samplestats">sampleStats</a> : sample_stats option
  }
  val <a href="#val-defaultnutsconfig">defaultNutsConfig</a> : nuts_config
  val <a href="#val-samplenuts">sampleNuts</a> : nuts_config -&gt; BayesModel.t -&gt; inference_data
  val <a href="#val-samplehmc">sampleHmc</a> : {
    <a href="#fld-samplehmc.nchains">nChains</a> : int,
    <a href="#fld-samplehmc.nwarmup">nWarmup</a> : int,
    <a href="#fld-samplehmc.ndraws">nDraws</a> : int,
    <a href="#fld-samplehmc.stepsize">stepSize</a> : real,
    <a href="#fld-samplehmc.nleapfrog">nLeapfrog</a> : int,
    <a href="#fld-samplehmc.massmatrix">massMatrix</a> : mass_matrix,
    <a href="#fld-samplehmc.seed">seed</a> : Word64.word
  } -&gt; BayesModel.t -&gt; inference_data
  val <a href="#val-sampleadaptivemh">sampleAdaptiveMh</a> : {
    <a href="#fld-sampleadaptivemh.nchains">nChains</a> : int,
    <a href="#fld-sampleadaptivemh.nwarmup">nWarmup</a> : int,
    <a href="#fld-sampleadaptivemh.ndraws">nDraws</a> : int,
    <a href="#fld-sampleadaptivemh.thin">thin</a> : int,
    <a href="#fld-sampleadaptivemh.initscale">initScale</a> : real,
    <a href="#fld-sampleadaptivemh.seed">seed</a> : Word64.word
  } -&gt; BayesModel.t -&gt; inference_data
  val <a href="#val-samplegibbs">sampleGibbs</a> : {
    <a href="#fld-samplegibbs.nchains">nChains</a> : int,
    <a href="#fld-samplegibbs.nwarmup">nWarmup</a> : int,
    <a href="#fld-samplegibbs.ndraws">nDraws</a> : int,
    <a href="#fld-samplegibbs.thin">thin</a> : int,
    <a href="#fld-samplegibbs.blocks">blocks</a> : (string * (Tensor.f64 * Random.gen -&gt; Tensor.f64 * Random.gen)) list,
    <a href="#fld-samplegibbs.init">init</a> : Tensor.f64,
    <a href="#fld-samplegibbs.seed">seed</a> : Word64.word
  } -&gt; inference_data
  val <a href="#val-sampleslice">sampleSlice</a> : {
    <a href="#fld-sampleslice.nchains">nChains</a> : int,
    <a href="#fld-sampleslice.nwarmup">nWarmup</a> : int,
    <a href="#fld-sampleslice.ndraws">nDraws</a> : int,
    <a href="#fld-sampleslice.width">width</a> : real,
    <a href="#fld-sampleslice.maxsteps">maxSteps</a> : int,
    <a href="#fld-sampleslice.seed">seed</a> : Word64.word
  } -&gt; BayesModel.t -&gt; inference_data
  val <a href="#val-sampleensemble">sampleEnsemble</a> : {
    <a href="#fld-sampleensemble.nwalkers">nWalkers</a> : int,
    <a href="#fld-sampleensemble.nwarmup">nWarmup</a> : int,
    <a href="#fld-sampleensemble.ndraws">nDraws</a> : int,
    <a href="#fld-sampleensemble.stretcha">stretchA</a> : real,
    <a href="#fld-sampleensemble.seed">seed</a> : Word64.word
  } -&gt; BayesModel.t -&gt; inference_data
  val <a href="#val-samplesmc">sampleSmc</a> : {
    <a href="#fld-samplesmc.nparticles">nParticles</a> : int,
    <a href="#fld-samplesmc.nmhsteps">nMhSteps</a> : int,
    <a href="#fld-samplesmc.essfraction">essFraction</a> : real,
    <a href="#fld-samplesmc.seed">seed</a> : Word64.word
  } -&gt; {
    priorSample : Random.gen -&gt; Tensor.f64 * Random.gen,
    priorLogProb : Tensor.f64 -&gt; real,
    logLik : Tensor.f64 -&gt; real,
    paramSpecs : BayesModel.param_spec list
  } -&gt; {
    idata : inference_data,
    logMarginalLik : real,
    temperatures : real vector
  }
end
</pre>

### <a name="type-mass_matrix"></a>`mass_matrix`

```sml
datatype mass_matrix =
    MassIdentity
  | MassDiagonal
  | MassDense
```

Mass matrix adaptation structure for Hamiltonian Monte Carlo samplers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-massidentity"></a>`MassIdentity` |  | Fixed identity mass matrix `M = I`. |
| <a name="con-massdiagonal"></a>`MassDiagonal` |  | Diagonal mass matrix estimated from warmup sample variances. |
| <a name="con-massdense"></a>`MassDense` |  | Full symmetric dense mass matrix estimated via Cholesky of sample covariance. |

### <a name="type-nuts_config"></a>`nuts_config`

```sml
type nuts_config = {
  nChains : int,
  nWarmup : int,
  nDraws : int,
  thin : int,
  targetAccept : real,
  maxTreeDepth : int,
  initStepSize : real option,
  massMatrix : mass_matrix,
  seed : Word64.word
}
```

Configuration for the Stan-style multinomial No-U-Turn Sampler ([`sampleNuts`](#val-samplenuts)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nuts_config.nchains"></a>`nChains` | `int` |  |
| <a name="fld-nuts_config.nwarmup"></a>`nWarmup` | `int` |  |
| <a name="fld-nuts_config.ndraws"></a>`nDraws` | `int` |  |
| <a name="fld-nuts_config.thin"></a>`thin` | `int` |  |
| <a name="fld-nuts_config.targetaccept"></a>`targetAccept` | `real` |  |
| <a name="fld-nuts_config.maxtreedepth"></a>`maxTreeDepth` | `int` |  |
| <a name="fld-nuts_config.initstepsize"></a>`initStepSize` | `real option` |  |
| <a name="fld-nuts_config.massmatrix"></a>`massMatrix` | `mass_matrix` |  |
| <a name="fld-nuts_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-sample_stats"></a>`sample_stats`

```sml
type sample_stats = {
  lp : Tensor.f64,
  divergent : Tensor.mask,
  energy : Tensor.f64,
  treeDepth : Tensor.i64,
  acceptStat : Tensor.f64,
  stepSize : Tensor.f64
}
```

Per-draw sampler diagnostics matching ArviZ and Stan conventions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sample_stats.lp"></a>`lp` | `Tensor.f64` |  |
| <a name="fld-sample_stats.divergent"></a>`divergent` | `Tensor.mask` |  |
| <a name="fld-sample_stats.energy"></a>`energy` | `Tensor.f64` |  |
| <a name="fld-sample_stats.treedepth"></a>`treeDepth` | `Tensor.i64` |  |
| <a name="fld-sample_stats.acceptstat"></a>`acceptStat` | `Tensor.f64` |  |
| <a name="fld-sample_stats.stepsize"></a>`stepSize` | `Tensor.f64` |  |

### <a name="type-inference_data"></a>`inference_data`

```sml
type inference_data = {
  nChains : int,
  nDraws : int,
  posterior : (string * Tensor.f64) list,
  logLikelihood : Tensor.f64 option,
  posteriorPredictive : (string * Tensor.f64) list,
  sampleStats : sample_stats option
}
```

Posterior draws, optional pointwise log-likelihood, posterior predictive, and diagnostics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inference_data.nchains"></a>`nChains` | `int` |  |
| <a name="fld-inference_data.ndraws"></a>`nDraws` | `int` |  |
| <a name="fld-inference_data.posterior"></a>`posterior` | `(string * Tensor.f64) list` |  |
| <a name="fld-inference_data.loglikelihood"></a>`logLikelihood` | `Tensor.f64 option` |  |
| <a name="fld-inference_data.posteriorpredictive"></a>`posteriorPredictive` | `(string * Tensor.f64) list` |  |
| <a name="fld-inference_data.samplestats"></a>`sampleStats` | `sample_stats option` |  |

### <a name="val-defaultnutsconfig"></a>`defaultNutsConfig`

```sml
val defaultNutsConfig : nuts_config
```

Default NUTS configuration: 4 chains, 1000 warmup, 1000 draws, targetAccept = 0.8, maxTreeDepth = 10, MassDiagonal.

### <a name="val-samplenuts"></a>`sampleNuts`

```sml
val sampleNuts : nuts_config -> BayesModel.t -> inference_data
```

`sampleNuts cfg model` runs Stan-style windowed dual-averaging multinomial NUTS across `nChains` chains.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid config, resource limit violation, or model evaluation failure.

**Example** `let val m = BayesModel.build {params = [{name = "mu", bijector = Bijector.identity 1}], logProbVar = fn p => LogProb.normal {mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0), sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)} (p "mu"), pointwiseLogLik = NONE, generated = NONE} val idata = sampleNuts {nChains = 1, nWarmup = 40, nDraws = 40, thin = 1, targetAccept = 0.8, maxTreeDepth = 8, initStepSize = NONE, massMatrix = MassIdentity, seed = 0w1} m in #nDraws idata = 40 end`

### <a name="val-samplehmc"></a>`sampleHmc`

```sml
val sampleHmc : {
  nChains : int,
  nWarmup : int,
  nDraws : int,
  stepSize : real,
  nLeapfrog : int,
  massMatrix : mass_matrix,
  seed : Word64.word
} -> BayesModel.t -> inference_data
```

`sampleHmc cfg model` runs fixed-step symplectic leapfrog HMC with optional warmup adaptation.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid config, resource limit violation, or model evaluation failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplehmc.nchains"></a>`nChains` | `int` |  |
| <a name="fld-samplehmc.nwarmup"></a>`nWarmup` | `int` |  |
| <a name="fld-samplehmc.ndraws"></a>`nDraws` | `int` |  |
| <a name="fld-samplehmc.stepsize"></a>`stepSize` | `real` |  |
| <a name="fld-samplehmc.nleapfrog"></a>`nLeapfrog` | `int` |  |
| <a name="fld-samplehmc.massmatrix"></a>`massMatrix` | `mass_matrix` |  |
| <a name="fld-samplehmc.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-sampleadaptivemh"></a>`sampleAdaptiveMh`

```sml
val sampleAdaptiveMh : {
  nChains : int,
  nWarmup : int,
  nDraws : int,
  thin : int,
  initScale : real,
  seed : Word64.word
} -> BayesModel.t -> inference_data
```

`sampleAdaptiveMh cfg model` runs Haario-Saksman-Tamminen adaptive covariance random-walk Metropolis-Hastings.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid config, resource limit violation, or model evaluation failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sampleadaptivemh.nchains"></a>`nChains` | `int` |  |
| <a name="fld-sampleadaptivemh.nwarmup"></a>`nWarmup` | `int` |  |
| <a name="fld-sampleadaptivemh.ndraws"></a>`nDraws` | `int` |  |
| <a name="fld-sampleadaptivemh.thin"></a>`thin` | `int` |  |
| <a name="fld-sampleadaptivemh.initscale"></a>`initScale` | `real` |  |
| <a name="fld-sampleadaptivemh.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-samplegibbs"></a>`sampleGibbs`

```sml
val sampleGibbs : {
  nChains : int,
  nWarmup : int,
  nDraws : int,
  thin : int,
  blocks : (string * (Tensor.f64 * Random.gen -> Tensor.f64 * Random.gen)) list,
  init : Tensor.f64,
  seed : Word64.word
} -> inference_data
```

`sampleGibbs cfg` runs multi-chain block Gibbs / Metropolis-within-Gibbs from `init`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid config, empty `blocks`, resource limit violation, or non-finite states.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplegibbs.nchains"></a>`nChains` | `int` |  |
| <a name="fld-samplegibbs.nwarmup"></a>`nWarmup` | `int` |  |
| <a name="fld-samplegibbs.ndraws"></a>`nDraws` | `int` |  |
| <a name="fld-samplegibbs.thin"></a>`thin` | `int` |  |
| <a name="fld-samplegibbs.blocks"></a>`blocks` | `(string * (Tensor.f64 * Random.gen -> Tensor.f64 * Random.gen)) list` |  |
| <a name="fld-samplegibbs.init"></a>`init` | `Tensor.f64` |  |
| <a name="fld-samplegibbs.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-sampleslice"></a>`sampleSlice`

```sml
val sampleSlice : {
  nChains : int,
  nWarmup : int,
  nDraws : int,
  width : real,
  maxSteps : int,
  seed : Word64.word
} -> BayesModel.t -> inference_data
```

`sampleSlice cfg model` runs Neal's stepping-out and shrinkage univariate slice sampler across parameters.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid config, resource limit violation, or model evaluation failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sampleslice.nchains"></a>`nChains` | `int` |  |
| <a name="fld-sampleslice.nwarmup"></a>`nWarmup` | `int` |  |
| <a name="fld-sampleslice.ndraws"></a>`nDraws` | `int` |  |
| <a name="fld-sampleslice.width"></a>`width` | `real` |  |
| <a name="fld-sampleslice.maxsteps"></a>`maxSteps` | `int` |  |
| <a name="fld-sampleslice.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-sampleensemble"></a>`sampleEnsemble`

```sml
val sampleEnsemble : {
  nWalkers : int,
  nWarmup : int,
  nDraws : int,
  stretchA : real,
  seed : Word64.word
} -> BayesModel.t -> inference_data
```

`sampleEnsemble cfg model` runs Goodman-Weare affine-invariant stretch-move ensemble sampling (`emcee`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid config (`stretchA <= 1`), resource limit violation, or initialization failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sampleensemble.nwalkers"></a>`nWalkers` | `int` |  |
| <a name="fld-sampleensemble.nwarmup"></a>`nWarmup` | `int` |  |
| <a name="fld-sampleensemble.ndraws"></a>`nDraws` | `int` |  |
| <a name="fld-sampleensemble.stretcha"></a>`stretchA` | `real` |  |
| <a name="fld-sampleensemble.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-samplesmc"></a>`sampleSmc`

```sml
val sampleSmc : {
  nParticles : int,
  nMhSteps : int,
  essFraction : real,
  seed : Word64.word
} -> {
  priorSample : Random.gen -> Tensor.f64 * Random.gen,
  priorLogProb : Tensor.f64 -> real,
  logLik : Tensor.f64 -> real,
  paramSpecs : BayesModel.param_spec list
} -> {
  idata : inference_data,
  logMarginalLik : real,
  temperatures : real vector
}
```

`sampleSmc cfg model` runs adaptive tempered Sequential Monte Carlo with systematic resampling and MH mutation.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid config, invalid `paramSpecs`, resource limit violation, or non-finite evaluations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplesmc.nparticles"></a>`nParticles` | `int` |  |
| <a name="fld-samplesmc.nmhsteps"></a>`nMhSteps` | `int` |  |
| <a name="fld-samplesmc.essfraction"></a>`essFraction` | `real` |  |
| <a name="fld-samplesmc.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/stats/mcmc\_sig.sml; do not edit.</sub>
