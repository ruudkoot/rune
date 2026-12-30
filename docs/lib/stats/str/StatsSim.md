# structure StatsSim

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **StatsSim**

|  |  |
| --- | --- |
| Signature | [`STATS_SIM`](../sig/STATS_SIM.md) |
| Status | required |
| Members | 23 |
| Tests | not listed |
| Source | [lib/stats/stats\_sim.sml](../../../../lib/stats/stats_sim.sml) |

## Synopsis

```sml
structure StatsSim :> STATS_SIM
```

Stochastic simulation (`G05`, docs/plans/math/nag/stats-g.md, P8.M4):
[`RandomEngine`](../../random/str/RandomEngine.md)\- and [`Qmc`](../../random/str/Qmc.md)\-backed samplers, dyadic Brownian bridge, correlated
GBM/OU/CIR SDEs, 1D/2D FFT circulant-embedding Gaussian random fields &amp; fBm,
and ARMA/VARMA/GARCH path simulators.

## Members

What each means is on [`STATS_SIM`](../sig/STATS_SIM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`cov_kernel`](../sig/STATS_SIM.md#type-cov_kernel) | `KernelSqExp` &#124; `KernelExp` &#124; `KernelMatern` &#124; `KernelPowerLaw` &#124; `KernelCustom` |
| type | [`grf_result`](../sig/STATS_SIM.md#type-grf_result) | `{embeddingSize : int list, engine : RandomEngine.state, exactEmbedding : bool, minEigenvalue : real, samples : real Tensor.t}` |
| val | [`brownianBridge`](../sig/STATS_SIM.md#val-brownianbridge) | `{endVal : real, sigma : real, startVal : real, times : RealVector.vector, zDraws : RealVector.vector} -> RealVector.vector` |
| val | [`brownianBridgePaths`](../sig/STATS_SIM.md#val-brownianbridgepaths) | `{endVal : real, engine : RandomEngine.state, nPaths : int, sigma : real, startVal : real, times : RealVector.vector} -> real Tensor.t * RandomEngine.state` |
| val | [`circulantEmbed1d`](../sig/STATS_SIM.md#val-circulantembed1d) | `{dx : real, engine : RandomEngine.state, kernel : cov_kernel, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxPadFactor : int, n : int, nSamples : int} -> grf_result` |
| val | [`circulantEmbed2d`](../sig/STATS_SIM.md#val-circulantembed2d) | `{dx : real, dy : real, engine : RandomEngine.state, kernel : cov_kernel, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxPadFactor : int, nSamples : int, nx : int, ny : int} -> grf_result` |
| val | [`sampleCopula`](../sig/STATS_SIM.md#val-samplecopula) | `{copula : StatsDist.copula_t, engine : RandomEngine.state, n : int} -> real Tensor.t * RandomEngine.state` |
| val | [`sampleCopulaQmc`](../sig/STATS_SIM.md#val-samplecopulaqmc) | `{copula : StatsDist.copula_t, n : int, qmc : Qmc.state} -> real Tensor.t * Qmc.state` |
| val | [`sampleDiscrete`](../sig/STATS_SIM.md#val-samplediscrete) | `Dist.discrete_t -> RandomEngine.state -> int * RandomEngine.state` |
| val | [`sampleDiscreteN`](../sig/STATS_SIM.md#val-samplediscreten) | `Dist.discrete_t -> int * RandomEngine.state -> int vector * RandomEngine.state` |
| val | [`sampleDist`](../sig/STATS_SIM.md#val-sampledist) | `Dist.t -> RandomEngine.state -> real * RandomEngine.state` |
| val | [`sampleDistN`](../sig/STATS_SIM.md#val-sampledistn) | `Dist.t -> int * RandomEngine.state -> RealVector.vector * RandomEngine.state` |
| val | [`sampleDistQmc`](../sig/STATS_SIM.md#val-sampledistqmc) | `Dist.t -> int * Qmc.state -> RealVector.vector * Qmc.state` |
| val | [`sampleMvNormal`](../sig/STATS_SIM.md#val-samplemvnormal) | `{cov : real Tensor.t, engine : RandomEngine.state, mean : real Tensor.t, n : int} -> real Tensor.t * RandomEngine.state` |
| val | [`sampleMvNormalQmc`](../sig/STATS_SIM.md#val-samplemvnormalqmc) | `{cov : real Tensor.t, mean : real Tensor.t, n : int, qmc : Qmc.state} -> real Tensor.t * Qmc.state` |
| val | [`sampleMvStudentT`](../sig/STATS_SIM.md#val-samplemvstudentt) | `{df : real, engine : RandomEngine.state, mean : real Tensor.t, n : int, scale : real Tensor.t} -> real Tensor.t * RandomEngine.state` |
| val | [`simulateArma`](../sig/STATS_SIM.md#val-simulatearma) | `{ar : RealVector.vector, burnIn : int, engine : RandomEngine.state, ma : RealVector.vector, mu : real, n : int, sigma : real} -> {engine : RandomEngine.state, innovations : real Tensor.t, y : real Tensor.t}` |
| val | [`simulateCir`](../sig/STATS_SIM.md#val-simulatecir) | `{dt : real, engine : RandomEngine.state, kappa : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nPaths : int, nSteps : int, sigma : real, theta : real, x0 : real} -> real Tensor.t * RandomEngine.state` |
| val | [`simulateFbm`](../sig/STATS_SIM.md#val-simulatefbm) | `{engine : RandomEngine.state, horizon : real, hurst : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, n : int, nPaths : int} -> real Tensor.t * RandomEngine.state` |
| val | [`simulateGarch`](../sig/STATS_SIM.md#val-simulategarch) | `{alpha : RealVector.vector, beta : RealVector.vector, burnIn : int, engine : RandomEngine.state, gamma : RealVector.vector option, mu : real, n : int, omega : real} -> {engine : RandomEngine.state, sigma : real Tensor.t, y : real Tensor.t}` |
| val | [`simulateGbm`](../sig/STATS_SIM.md#val-simulategbm) | `{corr : real Tensor.t, drift : RealVector.vector, dt : real, engine : RandomEngine.state, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nPaths : int, nSteps : int, s0 : RealVector.vector, vol : RealVector.vector} -> real Tensor.t * RandomEngine.state` |
| val | [`simulateOu`](../sig/STATS_SIM.md#val-simulateou) | `{dt : real, engine : RandomEngine.state, kappa : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nPaths : int, nSteps : int, sigma : real, theta : real, x0 : real} -> real Tensor.t * RandomEngine.state` |
| val | [`simulateVarma`](../sig/STATS_SIM.md#val-simulatevarma) | `{ar : real Tensor.t option, burnIn : int, cov : real Tensor.t, engine : RandomEngine.state, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, ma : real Tensor.t option, mu : RealVector.vector, n : int} -> {engine : RandomEngine.state, innovations : real Tensor.t, y : real Tensor.t}` |

---

<sub>Generated by runedoc from lib/stats/stats\_sim.sml; do not edit.</sub>
