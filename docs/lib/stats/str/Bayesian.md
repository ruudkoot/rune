# structure Bayesian

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Bayesian**

|  |  |
| --- | --- |
| Signature | [`BAYESIAN`](../sig/BAYESIAN.md) |
| Status | required |
| Members | 25 |
| Tests | not listed |
| Source | [lib/stats/bayesian.sml](../../../../lib/stats/bayesian.sml) |

## Synopsis

```sml
structure Bayesian :> BAYESIAN
```

Analytic conjugate Bayesian posterior families, MAP optimization, Laplace
approximation, and Mean-Field / Full-Rank ADVI with PSIS-k diagnostics.

## Members

What each means is on [`BAYESIAN`](../sig/BAYESIAN.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`advi_config`](../sig/BAYESIAN.md#type-advi_config) | `{init : real Tensor.t option, kind : advi_kind, learningRate : real, maxIter : int, mcSamples : int, nDraws : int, seed : Word64.word, tol : real}` |
| datatype | [`advi_kind`](../sig/BAYESIAN.md#type-advi_kind) | `AdviMeanField` &#124; `AdviFullRank` |
| type | [`advi_result`](../sig/BAYESIAN.md#type-advi_result) | `{converged : bool, cov : real Tensor.t, elbo : real, elboHistory : real vector, idata : {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}, iterations : int, mean : real Tensor.t, paretoK : real, paretoKPassed : bool}` |
| type | [`beta_binomial_result`](../sig/BAYESIAN.md#type-beta_binomial_result) | `{alpha : real, beta : real, ci95 : real * real, credibleInterval : real -> real * real, logMarginalLik : real, mean : real, mode : real option, predictiveMean : int -> real, predictivePmf : {successes : int, trials : int} -> real, predictiveVar : int -> real, variance : real}` |
| type | [`dirichlet_multinomial_result`](../sig/BAYESIAN.md#type-dirichlet_multinomial_result) | `{alpha : real Tensor.t, cov : real Tensor.t, logMarginalLik : real, mean : real Tensor.t, predictiveCov : real Tensor.t, predictiveCovFor : int -> real Tensor.t, predictiveDist : int -> StatsDist.mv_t, predictiveMean : real Tensor.t, predictiveMeanFor : int -> real Tensor.t}` |
| type | [`gamma_poisson_result`](../sig/BAYESIAN.md#type-gamma_poisson_result) | `{ci95 : real * real, credibleInterval : real -> real * real, logMarginalLik : real, mean : real, mode : real option, predictiveDist : Dist.discrete_t, predictiveMean : real, predictivePmf : int -> real, predictiveVar : real, rate : real, shape : real, variance : real}` |
| type | [`laplace_config`](../sig/BAYESIAN.md#type-laplace_config) | `{mapConfig : map_config, nDraws : int, seed : Word64.word}` |
| type | [`laplace_result`](../sig/BAYESIAN.md#type-laplace_result) | `{cov : real Tensor.t, hessian : real Tensor.t, idata : {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}, logMarginalLikLaplace : real, logPosterior : real, mode : real Tensor.t, params : (string * real Tensor.t) list}` |
| type | [`map_config`](../sig/BAYESIAN.md#type-map_config) | `{gradTol : real, init : real Tensor.t option, maxIter : int, nStarts : int, seed : Word64.word, stepTol : real}` |
| type | [`map_result`](../sig/BAYESIAN.md#type-map_result) | `{converged : bool, gradNorm : real, iterations : int, logPosterior : real, mode : real Tensor.t, params : (string * real Tensor.t) list}` |
| type | [`normal_inv_gamma_result`](../sig/BAYESIAN.md#type-normal_inv_gamma_result) | `{alpha : real, beta : real, kappa : real, logMarginalLik : real, mu : real, muCi95 : real * real, muCredibleInterval : real -> real * real, muMarginalLogPdf : real -> real, muMean : real, muVar : real option, predictiveDf : real, predictiveLoc : real, predictiveLogPdf : real -> real, predictiveMean : real, predictivePdf : real -> real, predictiveScale : real, predictiveVar : real option, sigma2Dist : Dist.t, sigma2Mean : real option, sigma2Var : real option}` |
| type | [`normal_inv_wishart_result`](../sig/BAYESIAN.md#type-normal_inv_wishart_result) | `{kappa : real, logMarginalLik : real, mu : real Tensor.t, muMean : real Tensor.t, nu : real, predictiveDf : real, predictiveDist : StatsDist.mv_t, psi : real Tensor.t, sigmaMean : real Tensor.t option}` |
| type | [`normal_known_var_result`](../sig/BAYESIAN.md#type-normal_known_var_result) | `{ci95 : real * real, credibleInterval : real -> real * real, logMarginalLik : real, mu : real, predictiveDist : Dist.t, predictiveLogPdf : real -> real, predictiveMean : real, predictivePdf : real -> real, predictiveVar : real, sd : real, variance : real}` |
| val | [`betaBinomial`](../sig/BAYESIAN.md#val-betabinomial) | `{priorAlpha : real, priorBeta : real, successes : int, trials : int} -> beta_binomial_result` |
| val | [`defaultAdviConfig`](../sig/BAYESIAN.md#val-defaultadviconfig) | `advi_config` |
| val | [`defaultLaplaceConfig`](../sig/BAYESIAN.md#val-defaultlaplaceconfig) | `laplace_config` |
| val | [`defaultMapConfig`](../sig/BAYESIAN.md#val-defaultmapconfig) | `map_config` |
| val | [`dirichletMultinomial`](../sig/BAYESIAN.md#val-dirichletmultinomial) | `{alpha : real Tensor.t, counts : real Tensor.t} -> dirichlet_multinomial_result` |
| val | [`fitAdvi`](../sig/BAYESIAN.md#val-fitadvi) | `advi_config -> BayesModel.t -> advi_result` |
| val | [`fitMap`](../sig/BAYESIAN.md#val-fitmap) | `map_config -> BayesModel.t -> map_result` |
| val | [`gammaPoisson`](../sig/BAYESIAN.md#val-gammapoisson) | `{n : int, priorRate : real, priorShape : real, sumY : real} -> gamma_poisson_result` |
| val | [`laplaceApprox`](../sig/BAYESIAN.md#val-laplaceapprox) | `laplace_config -> BayesModel.t -> laplace_result` |
| val | [`normalInvGamma`](../sig/BAYESIAN.md#val-normalinvgamma) | `{alpha0 : real, beta0 : real, kappa0 : real, mu0 : real, y : real Tensor.t} -> normal_inv_gamma_result` |
| val | [`normalInvWishart`](../sig/BAYESIAN.md#val-normalinvwishart) | `{kappa0 : real, mu0 : real Tensor.t, nu0 : real, psi0 : real Tensor.t, yMat : real Tensor.t} -> normal_inv_wishart_result` |
| val | [`normalKnownVar`](../sig/BAYESIAN.md#val-normalknownvar) | `{obsVar : real, priorMu : real, priorVar : real, y : real Tensor.t} -> normal_known_var_result` |

---

<sub>Generated by runedoc from lib/stats/bayesian.sml; do not edit.</sub>
