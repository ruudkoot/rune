# signature BAYESIAN

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **BAYESIAN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/stats/bayesian\_sig.sml](../../../../lib/stats/bayesian_sig.sml) |

## Synopsis

```sml
signature BAYESIAN
structure Bayesian :> BAYESIAN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bayesian`](../str/Bayesian.md) | Analytic conjugate Bayesian posterior families, MAP optimization, Laplace approximation, and Mean-Field / Full-Rank ADVI with PSIS-k diagnostics. | [lib/stats/bayesian.sml](../../../../lib/stats/bayesian.sml) |

Analytic conjugate Bayesian posterior families, MAP optimization, Laplace
approximation, and Mean-Field / Full-Rank ADVI with PSIS-k diagnostics.

## Contents

[Conjugate Posterior Result Types](#conjugate-posterior-result-types) &middot;
[MAP, Laplace &amp; ADVI Configuration and Result Types](#map-laplace--advi-configuration-and-result-types) &middot;
[Analytic Conjugate Families](#analytic-conjugate-families) &middot;
[MAP, Laplace Approximation &amp; ADVI](#map-laplace-approximation--advi)

## Interface

<pre>
signature BAYESIAN =
sig
  type <a href="#type-beta_binomial_result">beta_binomial_result</a> = {
    <a href="#fld-beta_binomial_result.alpha">alpha</a> : real,
    <a href="#fld-beta_binomial_result.beta">beta</a> : real,
    <a href="#fld-beta_binomial_result.mean">mean</a> : real,
    <a href="#fld-beta_binomial_result.variance">variance</a> : real,
    <a href="#fld-beta_binomial_result.mode">mode</a> : real option,
    <a href="#fld-beta_binomial_result.ci95">ci95</a> : real * real,
    <a href="#fld-beta_binomial_result.credibleinterval">credibleInterval</a> : real -&gt; real * real,
    <a href="#fld-beta_binomial_result.predictivepmf">predictivePmf</a> : {trials : int, successes : int} -&gt; real,
    <a href="#fld-beta_binomial_result.predictivemean">predictiveMean</a> : int -&gt; real,
    <a href="#fld-beta_binomial_result.predictivevar">predictiveVar</a> : int -&gt; real,
    <a href="#fld-beta_binomial_result.logmarginallik">logMarginalLik</a> : real
  }
  type <a href="#type-gamma_poisson_result">gamma_poisson_result</a> = {
    <a href="#fld-gamma_poisson_result.shape">shape</a> : real,
    <a href="#fld-gamma_poisson_result.rate">rate</a> : real,
    <a href="#fld-gamma_poisson_result.mean">mean</a> : real,
    <a href="#fld-gamma_poisson_result.variance">variance</a> : real,
    <a href="#fld-gamma_poisson_result.mode">mode</a> : real option,
    <a href="#fld-gamma_poisson_result.ci95">ci95</a> : real * real,
    <a href="#fld-gamma_poisson_result.credibleinterval">credibleInterval</a> : real -&gt; real * real,
    <a href="#fld-gamma_poisson_result.predictivedist">predictiveDist</a> : Dist.discrete_t,
    <a href="#fld-gamma_poisson_result.predictivepmf">predictivePmf</a> : int -&gt; real,
    <a href="#fld-gamma_poisson_result.predictivemean">predictiveMean</a> : real,
    <a href="#fld-gamma_poisson_result.predictivevar">predictiveVar</a> : real,
    <a href="#fld-gamma_poisson_result.logmarginallik">logMarginalLik</a> : real
  }
  type <a href="#type-normal_known_var_result">normal_known_var_result</a> = {
    <a href="#fld-normal_known_var_result.mu">mu</a> : real,
    <a href="#fld-normal_known_var_result.variance">variance</a> : real,
    <a href="#fld-normal_known_var_result.sd">sd</a> : real,
    <a href="#fld-normal_known_var_result.ci95">ci95</a> : real * real,
    <a href="#fld-normal_known_var_result.credibleinterval">credibleInterval</a> : real -&gt; real * real,
    <a href="#fld-normal_known_var_result.predictivedist">predictiveDist</a> : Dist.t,
    <a href="#fld-normal_known_var_result.predictivemean">predictiveMean</a> : real,
    <a href="#fld-normal_known_var_result.predictivevar">predictiveVar</a> : real,
    <a href="#fld-normal_known_var_result.predictivepdf">predictivePdf</a> : real -&gt; real,
    <a href="#fld-normal_known_var_result.predictivelogpdf">predictiveLogPdf</a> : real -&gt; real,
    <a href="#fld-normal_known_var_result.logmarginallik">logMarginalLik</a> : real
  }
  type <a href="#type-normal_inv_gamma_result">normal_inv_gamma_result</a> = {
    <a href="#fld-normal_inv_gamma_result.mu">mu</a> : real,
    <a href="#fld-normal_inv_gamma_result.kappa">kappa</a> : real,
    <a href="#fld-normal_inv_gamma_result.alpha">alpha</a> : real,
    <a href="#fld-normal_inv_gamma_result.beta">beta</a> : real,
    <a href="#fld-normal_inv_gamma_result.mumean">muMean</a> : real,
    <a href="#fld-normal_inv_gamma_result.muvar">muVar</a> : real option,
    <a href="#fld-normal_inv_gamma_result.muci95">muCi95</a> : real * real,
    <a href="#fld-normal_inv_gamma_result.mucredibleinterval">muCredibleInterval</a> : real -&gt; real * real,
    <a href="#fld-normal_inv_gamma_result.mumarginallogpdf">muMarginalLogPdf</a> : real -&gt; real,
    <a href="#fld-normal_inv_gamma_result.sigma2dist">sigma2Dist</a> : Dist.t,
    <a href="#fld-normal_inv_gamma_result.sigma2mean">sigma2Mean</a> : real option,
    <a href="#fld-normal_inv_gamma_result.sigma2var">sigma2Var</a> : real option,
    <a href="#fld-normal_inv_gamma_result.predictivedf">predictiveDf</a> : real,
    <a href="#fld-normal_inv_gamma_result.predictiveloc">predictiveLoc</a> : real,
    <a href="#fld-normal_inv_gamma_result.predictivescale">predictiveScale</a> : real,
    <a href="#fld-normal_inv_gamma_result.predictivemean">predictiveMean</a> : real,
    <a href="#fld-normal_inv_gamma_result.predictivevar">predictiveVar</a> : real option,
    <a href="#fld-normal_inv_gamma_result.predictivepdf">predictivePdf</a> : real -&gt; real,
    <a href="#fld-normal_inv_gamma_result.predictivelogpdf">predictiveLogPdf</a> : real -&gt; real,
    <a href="#fld-normal_inv_gamma_result.logmarginallik">logMarginalLik</a> : real
  }
  type <a href="#type-normal_inv_wishart_result">normal_inv_wishart_result</a> = {
    <a href="#fld-normal_inv_wishart_result.mu">mu</a> : Tensor.f64,
    <a href="#fld-normal_inv_wishart_result.kappa">kappa</a> : real,
    <a href="#fld-normal_inv_wishart_result.nu">nu</a> : real,
    <a href="#fld-normal_inv_wishart_result.psi">psi</a> : Tensor.f64,
    <a href="#fld-normal_inv_wishart_result.mumean">muMean</a> : Tensor.f64,
    <a href="#fld-normal_inv_wishart_result.sigmamean">sigmaMean</a> : Tensor.f64 option,
    <a href="#fld-normal_inv_wishart_result.predictivedf">predictiveDf</a> : real,
    <a href="#fld-normal_inv_wishart_result.predictivedist">predictiveDist</a> : StatsDist.mv_t,
    <a href="#fld-normal_inv_wishart_result.logmarginallik">logMarginalLik</a> : real
  }
  type <a href="#type-dirichlet_multinomial_result">dirichlet_multinomial_result</a> = {
    <a href="#fld-dirichlet_multinomial_result.alpha">alpha</a> : Tensor.f64,
    <a href="#fld-dirichlet_multinomial_result.mean">mean</a> : Tensor.f64,
    <a href="#fld-dirichlet_multinomial_result.cov">cov</a> : Tensor.f64,
    <a href="#fld-dirichlet_multinomial_result.predictivemean">predictiveMean</a> : Tensor.f64,
    <a href="#fld-dirichlet_multinomial_result.predictivecov">predictiveCov</a> : Tensor.f64,
    <a href="#fld-dirichlet_multinomial_result.predictivemeanfor">predictiveMeanFor</a> : int -&gt; Tensor.f64,
    <a href="#fld-dirichlet_multinomial_result.predictivecovfor">predictiveCovFor</a> : int -&gt; Tensor.f64,
    <a href="#fld-dirichlet_multinomial_result.predictivedist">predictiveDist</a> : int -&gt; StatsDist.mv_t,
    <a href="#fld-dirichlet_multinomial_result.logmarginallik">logMarginalLik</a> : real
  }
  type <a href="#type-map_config">map_config</a> = {
    <a href="#fld-map_config.init">init</a> : Tensor.f64 option,
    <a href="#fld-map_config.nstarts">nStarts</a> : int,
    <a href="#fld-map_config.maxiter">maxIter</a> : int,
    <a href="#fld-map_config.gradtol">gradTol</a> : real,
    <a href="#fld-map_config.steptol">stepTol</a> : real,
    <a href="#fld-map_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-map_result">map_result</a> = {
    <a href="#fld-map_result.params">params</a> : (string * Tensor.f64) list,
    <a href="#fld-map_result.mode">mode</a> : Tensor.f64,
    <a href="#fld-map_result.logposterior">logPosterior</a> : real,
    <a href="#fld-map_result.gradnorm">gradNorm</a> : real,
    <a href="#fld-map_result.iterations">iterations</a> : int,
    <a href="#fld-map_result.converged">converged</a> : bool
  }
  type <a href="#type-laplace_config">laplace_config</a> = {
    <a href="#fld-laplace_config.mapconfig">mapConfig</a> : map_config,
    <a href="#fld-laplace_config.ndraws">nDraws</a> : int,
    <a href="#fld-laplace_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-laplace_result">laplace_result</a> = {
    <a href="#fld-laplace_result.params">params</a> : (string * Tensor.f64) list,
    <a href="#fld-laplace_result.mode">mode</a> : Tensor.f64,
    <a href="#fld-laplace_result.cov">cov</a> : Tensor.f64,
    <a href="#fld-laplace_result.hessian">hessian</a> : Tensor.f64,
    <a href="#fld-laplace_result.logposterior">logPosterior</a> : real,
    <a href="#fld-laplace_result.logmarginalliklaplace">logMarginalLikLaplace</a> : real,
    <a href="#fld-laplace_result.idata">idata</a> : Mcmc.inference_data
  }
  datatype <a href="#type-advi_kind">advi_kind</a> =
      <a href="#con-advimeanfield">AdviMeanField</a>
    | <a href="#con-advifullrank">AdviFullRank</a>
  type <a href="#type-advi_config">advi_config</a> = {
    <a href="#fld-advi_config.kind">kind</a> : advi_kind,
    <a href="#fld-advi_config.init">init</a> : Tensor.f64 option,
    <a href="#fld-advi_config.ndraws">nDraws</a> : int,
    <a href="#fld-advi_config.maxiter">maxIter</a> : int,
    <a href="#fld-advi_config.mcsamples">mcSamples</a> : int,
    <a href="#fld-advi_config.learningrate">learningRate</a> : real,
    <a href="#fld-advi_config.tol">tol</a> : real,
    <a href="#fld-advi_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-advi_result">advi_result</a> = {
    <a href="#fld-advi_result.idata">idata</a> : Mcmc.inference_data,
    <a href="#fld-advi_result.mean">mean</a> : Tensor.f64,
    <a href="#fld-advi_result.cov">cov</a> : Tensor.f64,
    <a href="#fld-advi_result.elbo">elbo</a> : real,
    <a href="#fld-advi_result.elbohistory">elboHistory</a> : real vector,
    <a href="#fld-advi_result.paretok">paretoK</a> : real,
    <a href="#fld-advi_result.paretokpassed">paretoKPassed</a> : bool,
    <a href="#fld-advi_result.iterations">iterations</a> : int,
    <a href="#fld-advi_result.converged">converged</a> : bool
  }
  val <a href="#val-betabinomial">betaBinomial</a> : {
    <a href="#fld-betabinomial.prioralpha">priorAlpha</a> : real,
    <a href="#fld-betabinomial.priorbeta">priorBeta</a> : real,
    <a href="#fld-betabinomial.successes">successes</a> : int,
    <a href="#fld-betabinomial.trials">trials</a> : int
  } -&gt; beta_binomial_result
  val <a href="#val-gammapoisson">gammaPoisson</a> : {
    <a href="#fld-gammapoisson.priorshape">priorShape</a> : real,
    <a href="#fld-gammapoisson.priorrate">priorRate</a> : real,
    <a href="#fld-gammapoisson.sumy">sumY</a> : real,
    <a href="#fld-gammapoisson.n">n</a> : int
  } -&gt; gamma_poisson_result
  val <a href="#val-normalknownvar">normalKnownVar</a> : {
    <a href="#fld-normalknownvar.priormu">priorMu</a> : real,
    <a href="#fld-normalknownvar.priorvar">priorVar</a> : real,
    <a href="#fld-normalknownvar.obsvar">obsVar</a> : real,
    <a href="#fld-normalknownvar.y">y</a> : Tensor.f64
  } -&gt; normal_known_var_result
  val <a href="#val-normalinvgamma">normalInvGamma</a> : {
    <a href="#fld-normalinvgamma.mu0">mu0</a> : real,
    <a href="#fld-normalinvgamma.kappa0">kappa0</a> : real,
    <a href="#fld-normalinvgamma.alpha0">alpha0</a> : real,
    <a href="#fld-normalinvgamma.beta0">beta0</a> : real,
    <a href="#fld-normalinvgamma.y">y</a> : Tensor.f64
  } -&gt; normal_inv_gamma_result
  val <a href="#val-normalinvwishart">normalInvWishart</a> : {
    <a href="#fld-normalinvwishart.mu0">mu0</a> : Tensor.f64,
    <a href="#fld-normalinvwishart.kappa0">kappa0</a> : real,
    <a href="#fld-normalinvwishart.nu0">nu0</a> : real,
    <a href="#fld-normalinvwishart.psi0">psi0</a> : Tensor.f64,
    <a href="#fld-normalinvwishart.ymat">yMat</a> : Tensor.f64
  } -&gt; normal_inv_wishart_result
  val <a href="#val-dirichletmultinomial">dirichletMultinomial</a> : {
    <a href="#fld-dirichletmultinomial.alpha">alpha</a> : Tensor.f64,
    <a href="#fld-dirichletmultinomial.counts">counts</a> : Tensor.f64
  } -&gt; dirichlet_multinomial_result
  val <a href="#val-defaultmapconfig">defaultMapConfig</a> : map_config
  val <a href="#val-fitmap">fitMap</a> : map_config -&gt; BayesModel.t -&gt; map_result
  val <a href="#val-defaultlaplaceconfig">defaultLaplaceConfig</a> : laplace_config
  val <a href="#val-laplaceapprox">laplaceApprox</a> : laplace_config -&gt; BayesModel.t -&gt; laplace_result
  val <a href="#val-defaultadviconfig">defaultAdviConfig</a> : advi_config
  val <a href="#val-fitadvi">fitAdvi</a> : advi_config -&gt; BayesModel.t -&gt; advi_result
end
</pre>

## Conjugate Posterior Result Types

### <a name="type-beta_binomial_result"></a>`beta_binomial_result`

```sml
type beta_binomial_result = {
  alpha : real,
  beta : real,
  mean : real,
  variance : real,
  mode : real option,
  ci95 : real * real,
  credibleInterval : real -> real * real,
  predictivePmf : {trials : int, successes : int} -> real,
  predictiveMean : int -> real,
  predictiveVar : int -> real,
  logMarginalLik : real
}
```

Exact Beta-Binomial conjugate posterior, credible interval, and predictive summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-beta_binomial_result.alpha"></a>`alpha` | `real` |  |
| <a name="fld-beta_binomial_result.beta"></a>`beta` | `real` |  |
| <a name="fld-beta_binomial_result.mean"></a>`mean` | `real` |  |
| <a name="fld-beta_binomial_result.variance"></a>`variance` | `real` |  |
| <a name="fld-beta_binomial_result.mode"></a>`mode` | `real option` |  |
| <a name="fld-beta_binomial_result.ci95"></a>`ci95` | `real * real` |  |
| <a name="fld-beta_binomial_result.credibleinterval"></a>`credibleInterval` | `real -> real * real` |  |
| <a name="fld-beta_binomial_result.predictivepmf"></a>`predictivePmf` | `{trials : int, successes : int} -> real` |  |
| <a name="fld-beta_binomial_result.predictivemean"></a>`predictiveMean` | `int -> real` |  |
| <a name="fld-beta_binomial_result.predictivevar"></a>`predictiveVar` | `int -> real` |  |
| <a name="fld-beta_binomial_result.logmarginallik"></a>`logMarginalLik` | `real` |  |

### <a name="type-gamma_poisson_result"></a>`gamma_poisson_result`

```sml
type gamma_poisson_result = {
  shape : real,
  rate : real,
  mean : real,
  variance : real,
  mode : real option,
  ci95 : real * real,
  credibleInterval : real -> real * real,
  predictiveDist : Dist.discrete_t,
  predictivePmf : int -> real,
  predictiveMean : real,
  predictiveVar : real,
  logMarginalLik : real
}
```

Exact Gamma-Poisson conjugate posterior and Negative Binomial predictive summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gamma_poisson_result.shape"></a>`shape` | `real` |  |
| <a name="fld-gamma_poisson_result.rate"></a>`rate` | `real` |  |
| <a name="fld-gamma_poisson_result.mean"></a>`mean` | `real` |  |
| <a name="fld-gamma_poisson_result.variance"></a>`variance` | `real` |  |
| <a name="fld-gamma_poisson_result.mode"></a>`mode` | `real option` |  |
| <a name="fld-gamma_poisson_result.ci95"></a>`ci95` | `real * real` |  |
| <a name="fld-gamma_poisson_result.credibleinterval"></a>`credibleInterval` | `real -> real * real` |  |
| <a name="fld-gamma_poisson_result.predictivedist"></a>`predictiveDist` | `Dist.discrete_t` |  |
| <a name="fld-gamma_poisson_result.predictivepmf"></a>`predictivePmf` | `int -> real` |  |
| <a name="fld-gamma_poisson_result.predictivemean"></a>`predictiveMean` | `real` |  |
| <a name="fld-gamma_poisson_result.predictivevar"></a>`predictiveVar` | `real` |  |
| <a name="fld-gamma_poisson_result.logmarginallik"></a>`logMarginalLik` | `real` |  |

### <a name="type-normal_known_var_result"></a>`normal_known_var_result`

```sml
type normal_known_var_result = {
  mu : real,
  variance : real,
  sd : real,
  ci95 : real * real,
  credibleInterval : real -> real * real,
  predictiveDist : Dist.t,
  predictiveMean : real,
  predictiveVar : real,
  predictivePdf : real -> real,
  predictiveLogPdf : real -> real,
  logMarginalLik : real
}
```

Exact Normal-Normal (known variance) conjugate posterior and predictive summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normal_known_var_result.mu"></a>`mu` | `real` |  |
| <a name="fld-normal_known_var_result.variance"></a>`variance` | `real` |  |
| <a name="fld-normal_known_var_result.sd"></a>`sd` | `real` |  |
| <a name="fld-normal_known_var_result.ci95"></a>`ci95` | `real * real` |  |
| <a name="fld-normal_known_var_result.credibleinterval"></a>`credibleInterval` | `real -> real * real` |  |
| <a name="fld-normal_known_var_result.predictivedist"></a>`predictiveDist` | `Dist.t` |  |
| <a name="fld-normal_known_var_result.predictivemean"></a>`predictiveMean` | `real` |  |
| <a name="fld-normal_known_var_result.predictivevar"></a>`predictiveVar` | `real` |  |
| <a name="fld-normal_known_var_result.predictivepdf"></a>`predictivePdf` | `real -> real` |  |
| <a name="fld-normal_known_var_result.predictivelogpdf"></a>`predictiveLogPdf` | `real -> real` |  |
| <a name="fld-normal_known_var_result.logmarginallik"></a>`logMarginalLik` | `real` |  |

### <a name="type-normal_inv_gamma_result"></a>`normal_inv_gamma_result`

```sml
type normal_inv_gamma_result = {
  mu : real,
  kappa : real,
  alpha : real,
  beta : real,
  muMean : real,
  muVar : real option,
  muCi95 : real * real,
  muCredibleInterval : real -> real * real,
  muMarginalLogPdf : real -> real,
  sigma2Dist : Dist.t,
  sigma2Mean : real option,
  sigma2Var : real option,
  predictiveDf : real,
  predictiveLoc : real,
  predictiveScale : real,
  predictiveMean : real,
  predictiveVar : real option,
  predictivePdf : real -> real,
  predictiveLogPdf : real -> real,
  logMarginalLik : real
}
```

Exact Normal-Inverse-Gamma conjugate posterior, marginals, and Student-t predictive summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normal_inv_gamma_result.mu"></a>`mu` | `real` |  |
| <a name="fld-normal_inv_gamma_result.kappa"></a>`kappa` | `real` |  |
| <a name="fld-normal_inv_gamma_result.alpha"></a>`alpha` | `real` |  |
| <a name="fld-normal_inv_gamma_result.beta"></a>`beta` | `real` |  |
| <a name="fld-normal_inv_gamma_result.mumean"></a>`muMean` | `real` |  |
| <a name="fld-normal_inv_gamma_result.muvar"></a>`muVar` | `real option` |  |
| <a name="fld-normal_inv_gamma_result.muci95"></a>`muCi95` | `real * real` |  |
| <a name="fld-normal_inv_gamma_result.mucredibleinterval"></a>`muCredibleInterval` | `real -> real * real` |  |
| <a name="fld-normal_inv_gamma_result.mumarginallogpdf"></a>`muMarginalLogPdf` | `real -> real` |  |
| <a name="fld-normal_inv_gamma_result.sigma2dist"></a>`sigma2Dist` | `Dist.t` |  |
| <a name="fld-normal_inv_gamma_result.sigma2mean"></a>`sigma2Mean` | `real option` |  |
| <a name="fld-normal_inv_gamma_result.sigma2var"></a>`sigma2Var` | `real option` |  |
| <a name="fld-normal_inv_gamma_result.predictivedf"></a>`predictiveDf` | `real` |  |
| <a name="fld-normal_inv_gamma_result.predictiveloc"></a>`predictiveLoc` | `real` |  |
| <a name="fld-normal_inv_gamma_result.predictivescale"></a>`predictiveScale` | `real` |  |
| <a name="fld-normal_inv_gamma_result.predictivemean"></a>`predictiveMean` | `real` |  |
| <a name="fld-normal_inv_gamma_result.predictivevar"></a>`predictiveVar` | `real option` |  |
| <a name="fld-normal_inv_gamma_result.predictivepdf"></a>`predictivePdf` | `real -> real` |  |
| <a name="fld-normal_inv_gamma_result.predictivelogpdf"></a>`predictiveLogPdf` | `real -> real` |  |
| <a name="fld-normal_inv_gamma_result.logmarginallik"></a>`logMarginalLik` | `real` |  |

### <a name="type-normal_inv_wishart_result"></a>`normal_inv_wishart_result`

```sml
type normal_inv_wishart_result = {
  mu : Tensor.f64,
  kappa : real,
  nu : real,
  psi : Tensor.f64,
  muMean : Tensor.f64,
  sigmaMean : Tensor.f64 option,
  predictiveDf : real,
  predictiveDist : StatsDist.mv_t,
  logMarginalLik : real
}
```

Exact Normal-Inverse-Wishart conjugate posterior and multivariate Student-t predictive summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normal_inv_wishart_result.mu"></a>`mu` | `Tensor.f64` |  |
| <a name="fld-normal_inv_wishart_result.kappa"></a>`kappa` | `real` |  |
| <a name="fld-normal_inv_wishart_result.nu"></a>`nu` | `real` |  |
| <a name="fld-normal_inv_wishart_result.psi"></a>`psi` | `Tensor.f64` |  |
| <a name="fld-normal_inv_wishart_result.mumean"></a>`muMean` | `Tensor.f64` |  |
| <a name="fld-normal_inv_wishart_result.sigmamean"></a>`sigmaMean` | `Tensor.f64 option` |  |
| <a name="fld-normal_inv_wishart_result.predictivedf"></a>`predictiveDf` | `real` |  |
| <a name="fld-normal_inv_wishart_result.predictivedist"></a>`predictiveDist` | `StatsDist.mv_t` |  |
| <a name="fld-normal_inv_wishart_result.logmarginallik"></a>`logMarginalLik` | `real` |  |

### <a name="type-dirichlet_multinomial_result"></a>`dirichlet_multinomial_result`

```sml
type dirichlet_multinomial_result = {
  alpha : Tensor.f64,
  mean : Tensor.f64,
  cov : Tensor.f64,
  predictiveMean : Tensor.f64,
  predictiveCov : Tensor.f64,
  predictiveMeanFor : int -> Tensor.f64,
  predictiveCovFor : int -> Tensor.f64,
  predictiveDist : int -> StatsDist.mv_t,
  logMarginalLik : real
}
```

Exact Dirichlet-Multinomial conjugate posterior and predictive mean/covariance summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dirichlet_multinomial_result.alpha"></a>`alpha` | `Tensor.f64` |  |
| <a name="fld-dirichlet_multinomial_result.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-dirichlet_multinomial_result.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-dirichlet_multinomial_result.predictivemean"></a>`predictiveMean` | `Tensor.f64` |  |
| <a name="fld-dirichlet_multinomial_result.predictivecov"></a>`predictiveCov` | `Tensor.f64` |  |
| <a name="fld-dirichlet_multinomial_result.predictivemeanfor"></a>`predictiveMeanFor` | `int -> Tensor.f64` |  |
| <a name="fld-dirichlet_multinomial_result.predictivecovfor"></a>`predictiveCovFor` | `int -> Tensor.f64` |  |
| <a name="fld-dirichlet_multinomial_result.predictivedist"></a>`predictiveDist` | `int -> StatsDist.mv_t` |  |
| <a name="fld-dirichlet_multinomial_result.logmarginallik"></a>`logMarginalLik` | `real` |  |

## MAP, Laplace &amp; ADVI Configuration and Result Types

### <a name="type-map_config"></a>`map_config`

```sml
type map_config = {
  init : Tensor.f64 option,
  nStarts : int,
  maxIter : int,
  gradTol : real,
  stepTol : real,
  seed : Word64.word
}
```

Configuration for multi-start L-BFGS MAP estimation ([`fitMap`](#val-fitmap)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-map_config.init"></a>`init` | `Tensor.f64 option` |  |
| <a name="fld-map_config.nstarts"></a>`nStarts` | `int` |  |
| <a name="fld-map_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-map_config.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-map_config.steptol"></a>`stepTol` | `real` |  |
| <a name="fld-map_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-map_result"></a>`map_result`

```sml
type map_result = {
  params : (string * Tensor.f64) list,
  mode : Tensor.f64,
  logPosterior : real,
  gradNorm : real,
  iterations : int,
  converged : bool
}
```

Result of Maximum A Posteriori ([`fitMap`](#val-fitmap)) optimization in unconstrained and constrained space.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-map_result.params"></a>`params` | `(string * Tensor.f64) list` |  |
| <a name="fld-map_result.mode"></a>`mode` | `Tensor.f64` |  |
| <a name="fld-map_result.logposterior"></a>`logPosterior` | `real` |  |
| <a name="fld-map_result.gradnorm"></a>`gradNorm` | `real` |  |
| <a name="fld-map_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-map_result.converged"></a>`converged` | `bool` |  |

### <a name="type-laplace_config"></a>`laplace_config`

```sml
type laplace_config = {
  mapConfig : map_config,
  nDraws : int,
  seed : Word64.word
}
```

Configuration for Gaussian Laplace posterior approximation ([`laplaceApprox`](#val-laplaceapprox)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-laplace_config.mapconfig"></a>`mapConfig` | `map_config` |  |
| <a name="fld-laplace_config.ndraws"></a>`nDraws` | `int` |  |
| <a name="fld-laplace_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-laplace_result"></a>`laplace_result`

```sml
type laplace_result = {
  params : (string * Tensor.f64) list,
  mode : Tensor.f64,
  cov : Tensor.f64,
  hessian : Tensor.f64,
  logPosterior : real,
  logMarginalLikLaplace : real,
  idata : Mcmc.inference_data
}
```

Result of Laplace approximation including covariance, posterior draws, and log marginal likelihood.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-laplace_result.params"></a>`params` | `(string * Tensor.f64) list` |  |
| <a name="fld-laplace_result.mode"></a>`mode` | `Tensor.f64` |  |
| <a name="fld-laplace_result.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-laplace_result.hessian"></a>`hessian` | `Tensor.f64` |  |
| <a name="fld-laplace_result.logposterior"></a>`logPosterior` | `real` |  |
| <a name="fld-laplace_result.logmarginalliklaplace"></a>`logMarginalLikLaplace` | `real` |  |
| <a name="fld-laplace_result.idata"></a>`idata` | `Mcmc.inference_data` |  |

### <a name="type-advi_kind"></a>`advi_kind`

```sml
datatype advi_kind =
    AdviMeanField
  | AdviFullRank
```

Variational family covariance parameterization for Automatic Differentiation Variational Inference.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-advimeanfield"></a>`AdviMeanField` |  | Factorized diagonal Gaussian variational posterior `q(u) = N(mu, diag(sigma^2))`. |
| <a name="con-advifullrank"></a>`AdviFullRank` |  | Full-rank correlated Gaussian variational posterior `q(u) = N(mu, L L^T)`. |

### <a name="type-advi_config"></a>`advi_config`

```sml
type advi_config = {
  kind : advi_kind,
  init : Tensor.f64 option,
  nDraws : int,
  maxIter : int,
  mcSamples : int,
  learningRate : real,
  tol : real,
  seed : Word64.word
}
```

Configuration for stochastic reparameterization ADVI ([`fitAdvi`](#val-fitadvi)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-advi_config.kind"></a>`kind` | `advi_kind` |  |
| <a name="fld-advi_config.init"></a>`init` | `Tensor.f64 option` |  |
| <a name="fld-advi_config.ndraws"></a>`nDraws` | `int` |  |
| <a name="fld-advi_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-advi_config.mcsamples"></a>`mcSamples` | `int` |  |
| <a name="fld-advi_config.learningrate"></a>`learningRate` | `real` |  |
| <a name="fld-advi_config.tol"></a>`tol` | `real` |  |
| <a name="fld-advi_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-advi_result"></a>`advi_result`

```sml
type advi_result = {
  idata : Mcmc.inference_data,
  mean : Tensor.f64,
  cov : Tensor.f64,
  elbo : real,
  elboHistory : real vector,
  paretoK : real,
  paretoKPassed : bool,
  iterations : int,
  converged : bool
}
```

Result of ADVI optimization including variational moments, ELBO trace, PSIS-k, and draws.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-advi_result.idata"></a>`idata` | `Mcmc.inference_data` |  |
| <a name="fld-advi_result.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-advi_result.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-advi_result.elbo"></a>`elbo` | `real` |  |
| <a name="fld-advi_result.elbohistory"></a>`elboHistory` | `real vector` |  |
| <a name="fld-advi_result.paretok"></a>`paretoK` | `real` |  |
| <a name="fld-advi_result.paretokpassed"></a>`paretoKPassed` | `bool` |  |
| <a name="fld-advi_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-advi_result.converged"></a>`converged` | `bool` |  |

## Analytic Conjugate Families

### <a name="val-betabinomial"></a>`betaBinomial`

```sml
val betaBinomial : {
  priorAlpha : real,
  priorBeta : real,
  successes : int,
  trials : int
} -> beta_binomial_result
```

`betaBinomial spec` computes the exact Beta-Binomial conjugate posterior and predictive summary.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-positive/non-finite priors or invalid `successes`/`trials`.

**Example** `let val r = betaBinomial {priorAlpha = 2.0, priorBeta = 2.0, successes = 3, trials = 5} in Real.abs (#alpha r - 5.0) < 1.0e~12 andalso Real.abs (#beta r - 4.0) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-betabinomial.prioralpha"></a>`priorAlpha` | `real` |  |
| <a name="fld-betabinomial.priorbeta"></a>`priorBeta` | `real` |  |
| <a name="fld-betabinomial.successes"></a>`successes` | `int` |  |
| <a name="fld-betabinomial.trials"></a>`trials` | `int` |  |

### <a name="val-gammapoisson"></a>`gammaPoisson`

```sml
val gammaPoisson : {
  priorShape : real,
  priorRate : real,
  sumY : real,
  n : int
} -> gamma_poisson_result
```

`gammaPoisson spec` computes the exact Gamma-Poisson conjugate posterior and NegBin predictive.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-positive/non-finite priors, negative `sumY`, or invalid `n`.

**Example** `let val r = gammaPoisson {priorShape = 2.0, priorRate = 1.0, sumY = 8.0, n = 4} in Real.abs (#shape r - 10.0) < 1.0e~12 andalso Real.abs (#rate r - 5.0) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gammapoisson.priorshape"></a>`priorShape` | `real` |  |
| <a name="fld-gammapoisson.priorrate"></a>`priorRate` | `real` |  |
| <a name="fld-gammapoisson.sumy"></a>`sumY` | `real` |  |
| <a name="fld-gammapoisson.n"></a>`n` | `int` |  |

### <a name="val-normalknownvar"></a>`normalKnownVar`

```sml
val normalKnownVar : {
  priorMu : real,
  priorVar : real,
  obsVar : real,
  y : Tensor.f64
} -> normal_known_var_result
```

`normalKnownVar spec` computes the exact Normal conjugate posterior for known observation variance.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid variances, empty/non-finite `y`, or shape mismatch.

**Example** `let val y = Tensor.fromList TensorDtype.f64 ([2], [1.0, 3.0]) val r = normalKnownVar {priorMu = 0.0, priorVar = 1.0, obsVar = 2.0, y = y} in Real.abs (#mu r - 1.0) < 1.0e~12 andalso Real.abs (#variance r - 0.5) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalknownvar.priormu"></a>`priorMu` | `real` |  |
| <a name="fld-normalknownvar.priorvar"></a>`priorVar` | `real` |  |
| <a name="fld-normalknownvar.obsvar"></a>`obsVar` | `real` |  |
| <a name="fld-normalknownvar.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-normalinvgamma"></a>`normalInvGamma`

```sml
val normalInvGamma : {
  mu0 : real,
  kappa0 : real,
  alpha0 : real,
  beta0 : real,
  y : Tensor.f64
} -> normal_inv_gamma_result
```

`normalInvGamma spec` computes the exact Normal-Inverse-Gamma conjugate posterior and t-predictive.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid hyperparameters, empty/non-finite `y`, or shape mismatch.

**Example** `let val y = Tensor.fromList TensorDtype.f64 ([2], [1.0, 3.0]) val r = normalInvGamma {mu0 = 0.0, kappa0 = 1.0, alpha0 = 2.0, beta0 = 1.0, y = y} in Real.abs (#kappa r - 3.0) < 1.0e~12 andalso Real.abs (#alpha r - 3.0) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalinvgamma.mu0"></a>`mu0` | `real` |  |
| <a name="fld-normalinvgamma.kappa0"></a>`kappa0` | `real` |  |
| <a name="fld-normalinvgamma.alpha0"></a>`alpha0` | `real` |  |
| <a name="fld-normalinvgamma.beta0"></a>`beta0` | `real` |  |
| <a name="fld-normalinvgamma.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-normalinvwishart"></a>`normalInvWishart`

```sml
val normalInvWishart : {
  mu0 : Tensor.f64,
  kappa0 : real,
  nu0 : real,
  psi0 : Tensor.f64,
  yMat : Tensor.f64
} -> normal_inv_wishart_result
```

`normalInvWishart spec` computes the exact Normal-Inverse-Wishart conjugate posterior.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid hyperparameters, non-SPD `psi0`, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalinvwishart.mu0"></a>`mu0` | `Tensor.f64` |  |
| <a name="fld-normalinvwishart.kappa0"></a>`kappa0` | `real` |  |
| <a name="fld-normalinvwishart.nu0"></a>`nu0` | `real` |  |
| <a name="fld-normalinvwishart.psi0"></a>`psi0` | `Tensor.f64` |  |
| <a name="fld-normalinvwishart.ymat"></a>`yMat` | `Tensor.f64` |  |

### <a name="val-dirichletmultinomial"></a>`dirichletMultinomial`

```sml
val dirichletMultinomial : {
  alpha : Tensor.f64,
  counts : Tensor.f64
} -> dirichlet_multinomial_result
```

`dirichletMultinomial spec` computes the exact Dirichlet-Multinomial conjugate posterior.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-positive `alpha`, invalid `counts`, non-finite inputs, or shape mismatch.

**Example** `let val a = Tensor.fromList TensorDtype.f64 ([2], [1.0, 1.0]) val c = Tensor.fromList TensorDtype.f64 ([2], [3.0, 5.0]) val r = dirichletMultinomial {alpha = a, counts = c} in Real.abs (Tensor.get (#mean r, [0]) - 0.4) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dirichletmultinomial.alpha"></a>`alpha` | `Tensor.f64` |  |
| <a name="fld-dirichletmultinomial.counts"></a>`counts` | `Tensor.f64` |  |

## MAP, Laplace Approximation &amp; ADVI

### <a name="val-defaultmapconfig"></a>`defaultMapConfig`

```sml
val defaultMapConfig : map_config
```

Default MAP configuration: `nStarts = 3`, `maxIter = 500`, `gradTol = 1e~7`, `stepTol = 1e~10`.

### <a name="val-fitmap"></a>`fitMap`

```sml
val fitMap : map_config -> BayesModel.t -> map_result
```

`fitMap cfg model` maximizes the unconstrained log-posterior of `model` via multi-start L-BFGS.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid configuration, shape mismatch, resource limits, or optimization failure.

**Example** `let val m = BayesModel.build {params = [{name = "mu", bijector = Bijector.identity 1}], logProbVar = fn p => LogProb.normal {mu = Autograd.const (Tensor.scalar TensorDtype.f64 2.5), sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)} (p "mu"), pointwiseLogLik = NONE, generated = NONE} val r = fitMap defaultMapConfig m in #converged r andalso Real.abs (Tensor.item (#mode r) - 2.5) < 1.0e~6 end`

### <a name="val-defaultlaplaceconfig"></a>`defaultLaplaceConfig`

```sml
val defaultLaplaceConfig : laplace_config
```

Default Laplace configuration: [`defaultMapConfig`](#val-defaultmapconfig), `nDraws = 1000`, `seed = 0w42`.

### <a name="val-laplaceapprox"></a>`laplaceApprox`

```sml
val laplaceApprox : laplace_config -> BayesModel.t -> laplace_result
```

`laplaceApprox cfg model` fits a Gaussian approximation at the MAP mode and draws posterior samples.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid configuration, non-negative-definite Hessian, or optimization failure.

**Example** `let val m = BayesModel.build {params = [{name = "mu", bijector = Bijector.identity 1}], logProbVar = fn p => LogProb.normal {mu = Autograd.const (Tensor.scalar TensorDtype.f64 1.0), sigma = Autograd.const (Tensor.scalar TensorDtype.f64 0.5)} (p "mu"), pointwiseLogLik = NONE, generated = NONE} val r = laplaceApprox {mapConfig = defaultMapConfig, nDraws = 20, seed = 0w1} m in Real.abs (#logMarginalLikLaplace r) < 1.0e~8 andalso Real.abs (Tensor.get (#cov r, [0, 0]) - 0.25) < 1.0e~8 end`

### <a name="val-defaultadviconfig"></a>`defaultAdviConfig`

```sml
val defaultAdviConfig : advi_config
```

Default ADVI configuration: [`AdviMeanField`](#con-advimeanfield), `nDraws = 1000`, `maxIter = 2000`, `mcSamples = 8`.

### <a name="val-fitadvi"></a>`fitAdvi`

```sml
val fitAdvi : advi_config -> BayesModel.t -> advi_result
```

`fitAdvi cfg model` maximizes the stochastic ELBO via Adam and checks PSIS-k reliability.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid configuration, resource limits, non-finite gradients, or optimization failure.

---

<sub>Generated by runedoc from lib/stats/bayesian\_sig.sml; do not edit.</sub>
