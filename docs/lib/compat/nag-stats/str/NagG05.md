# structure NagG05

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagG05**

|  |  |
| --- | --- |
| Signature | [`NAG_G05`](../sig/NAG_G05.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g05.sml](../../../../../lib/compat/nag/stats/nag_g05.sml) |

## Synopsis

```sml
structure NagG05 :> NAG_G05
```

NAG Mark 31.1 Chapter G05 compatibility facade with immutable PRNG and QMC handles.

## Members

What each means is on [`NAG_G05`](../sig/NAG_G05.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`qmc_state`](../sig/NAG_G05.md#type-qmc_state) | `Qmc.state` |
| type | [`rng_state`](../sig/NAG_G05.md#type-rng_state) | `RandomEngine.state` |
| val | [`g05kf`](../sig/NAG_G05.md#val-g05kf) | `RandomEngine.engine * Word64.word -> RandomEngine.state` |
| val | [`g05kh`](../sig/NAG_G05.md#val-g05kh) | `{index : int, streams : int} -> RandomEngine.state -> RandomEngine.state` |
| val | [`g05kj`](../sig/NAG_G05.md#val-g05kj) | `IntInf.int * RandomEngine.state -> RandomEngine.state` |
| val | [`g05pd`](../sig/NAG_G05.md#val-g05pd) | `{alpha : RealVector.vector, beta : RealVector.vector, burnIn : int, engine : RandomEngine.state, gamma : RealVector.vector option, mu : real, n : int, omega : real} -> {engine : RandomEngine.state, sigma : real Tensor.t, y : real Tensor.t}` |
| val | [`g05ph`](../sig/NAG_G05.md#val-g05ph) | `{ar : RealVector.vector, burnIn : int, engine : RandomEngine.state, ma : RealVector.vector, mu : real, n : int, sigma : real} -> {engine : RandomEngine.state, innovations : real Tensor.t, y : real Tensor.t}` |
| val | [`g05pm`](../sig/NAG_G05.md#val-g05pm) | `{ar : real Tensor.t option, burnIn : int, cov : real Tensor.t, engine : RandomEngine.state, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, ma : real Tensor.t option, mu : RealVector.vector, n : int} -> {engine : RandomEngine.state, innovations : real Tensor.t, y : real Tensor.t}` |
| val | [`g05rc`](../sig/NAG_G05.md#val-g05rc) | `{copula : StatsDist.copula_t, engine : RandomEngine.state, n : int} -> real Tensor.t * RandomEngine.state` |
| val | [`g05ry`](../sig/NAG_G05.md#val-g05ry) | `{df : real, engine : RandomEngine.state, mean : real Tensor.t, n : int, scale : real Tensor.t} -> real Tensor.t * RandomEngine.state` |
| val | [`g05rz`](../sig/NAG_G05.md#val-g05rz) | `{cov : real Tensor.t, engine : RandomEngine.state, mean : real Tensor.t, n : int} -> real Tensor.t * RandomEngine.state` |
| val | [`g05sa`](../sig/NAG_G05.md#val-g05sa) | `int * RandomEngine.state -> RealVector.vector * RandomEngine.state` |
| val | [`g05sk`](../sig/NAG_G05.md#val-g05sk) | `{engine : RandomEngine.state, mu : real, n : int, sigma : real} -> RealVector.vector * RandomEngine.state` |
| val | [`g05xa`](../sig/NAG_G05.md#val-g05xa) | `{endVal : real, sigma : real, startVal : real, times : RealVector.vector, zDraws : RealVector.vector} -> RealVector.vector` |
| val | [`g05xb`](../sig/NAG_G05.md#val-g05xb) | `{endVal : real, engine : RandomEngine.state, nPaths : int, sigma : real, startVal : real, times : RealVector.vector} -> real Tensor.t * RandomEngine.state` |
| val | [`g05xc`](../sig/NAG_G05.md#val-g05xc) | `{corr : real Tensor.t, drift : RealVector.vector, dt : real, engine : RandomEngine.state, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nPaths : int, nSteps : int, s0 : RealVector.vector, vol : RealVector.vector} -> real Tensor.t * RandomEngine.state` |
| val | [`g05xd`](../sig/NAG_G05.md#val-g05xd) | `{dt : real, engine : RandomEngine.state, kappa : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nPaths : int, nSteps : int, sigma : real, theta : real, x0 : real} -> real Tensor.t * RandomEngine.state` |
| val | [`g05xe`](../sig/NAG_G05.md#val-g05xe) | `{dt : real, engine : RandomEngine.state, kappa : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nPaths : int, nSteps : int, sigma : real, theta : real, x0 : real} -> real Tensor.t * RandomEngine.state` |
| val | [`g05yj`](../sig/NAG_G05.md#val-g05yj) | `{cov : real Tensor.t, mean : real Tensor.t, n : int, qmc : Qmc.state} -> real Tensor.t * Qmc.state` |
| val | [`g05yl`](../sig/NAG_G05.md#val-g05yl) | `{dim : int, scrambling : Qmc.scrambling, sequence : Qmc.sequence, skip : int} -> Qmc.state` |
| val | [`g05ym`](../sig/NAG_G05.md#val-g05ym) | `int * Qmc.state -> RealVector.vector vector * Qmc.state` |
| val | [`g05zm`](../sig/NAG_G05.md#val-g05zm) | `{dx : real, engine : RandomEngine.state, kernel : StatsSim.cov_kernel, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxPadFactor : int, n : int, nSamples : int} -> {embeddingSize : int list, engine : RandomEngine.state, exactEmbedding : bool, minEigenvalue : real, samples : real Tensor.t}` |
| val | [`g05zq`](../sig/NAG_G05.md#val-g05zq) | `{dx : real, dy : real, engine : RandomEngine.state, kernel : StatsSim.cov_kernel, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxPadFactor : int, nSamples : int, nx : int, ny : int} -> {embeddingSize : int list, engine : RandomEngine.state, exactEmbedding : bool, minEigenvalue : real, samples : real Tensor.t}` |
| val | [`g05zt`](../sig/NAG_G05.md#val-g05zt) | `{engine : RandomEngine.state, horizon : real, hurst : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, n : int, nPaths : int} -> real Tensor.t * RandomEngine.state` |
| val | [`nag_rand_arma`](../sig/NAG_G05.md#val-nag_rand_arma) | `{ar : RealVector.vector, burnIn : int, engine : RandomEngine.state, ma : RealVector.vector, mu : real, n : int, sigma : real} -> {engine : RandomEngine.state, innovations : real Tensor.t, y : real Tensor.t}` |
| val | [`nag_rand_basic`](../sig/NAG_G05.md#val-nag_rand_basic) | `int * RandomEngine.state -> RealVector.vector * RandomEngine.state` |
| val | [`nag_rand_bb_make_bridge`](../sig/NAG_G05.md#val-nag_rand_bb_make_bridge) | `{endVal : real, sigma : real, startVal : real, times : RealVector.vector, zDraws : RealVector.vector} -> RealVector.vector` |
| val | [`nag_rand_bb_paths`](../sig/NAG_G05.md#val-nag_rand_bb_paths) | `{endVal : real, engine : RandomEngine.state, nPaths : int, sigma : real, startVal : real, times : RealVector.vector} -> real Tensor.t * RandomEngine.state` |
| val | [`nag_rand_cir`](../sig/NAG_G05.md#val-nag_rand_cir) | `{dt : real, engine : RandomEngine.state, kappa : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nPaths : int, nSteps : int, sigma : real, theta : real, x0 : real} -> real Tensor.t * RandomEngine.state` |
| val | [`nag_rand_copula`](../sig/NAG_G05.md#val-nag_rand_copula) | `{copula : StatsDist.copula_t, engine : RandomEngine.state, n : int} -> real Tensor.t * RandomEngine.state` |
| val | [`nag_rand_fbm`](../sig/NAG_G05.md#val-nag_rand_fbm) | `{engine : RandomEngine.state, horizon : real, hurst : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, n : int, nPaths : int} -> real Tensor.t * RandomEngine.state` |
| val | [`nag_rand_field_1d`](../sig/NAG_G05.md#val-nag_rand_field_1d) | `{dx : real, engine : RandomEngine.state, kernel : StatsSim.cov_kernel, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxPadFactor : int, n : int, nSamples : int} -> {embeddingSize : int list, engine : RandomEngine.state, exactEmbedding : bool, minEigenvalue : real, samples : real Tensor.t}` |
| val | [`nag_rand_field_2d`](../sig/NAG_G05.md#val-nag_rand_field_2d) | `{dx : real, dy : real, engine : RandomEngine.state, kernel : StatsSim.cov_kernel, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxPadFactor : int, nSamples : int, nx : int, ny : int} -> {embeddingSize : int list, engine : RandomEngine.state, exactEmbedding : bool, minEigenvalue : real, samples : real Tensor.t}` |
| val | [`nag_rand_garch`](../sig/NAG_G05.md#val-nag_rand_garch) | `{alpha : RealVector.vector, beta : RealVector.vector, burnIn : int, engine : RandomEngine.state, gamma : RealVector.vector option, mu : real, n : int, omega : real} -> {engine : RandomEngine.state, sigma : real Tensor.t, y : real Tensor.t}` |
| val | [`nag_rand_gbm`](../sig/NAG_G05.md#val-nag_rand_gbm) | `{corr : real Tensor.t, drift : RealVector.vector, dt : real, engine : RandomEngine.state, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nPaths : int, nSteps : int, s0 : RealVector.vector, vol : RealVector.vector} -> real Tensor.t * RandomEngine.state` |
| val | [`nag_rand_init_repeat`](../sig/NAG_G05.md#val-nag_rand_init_repeat) | `RandomEngine.engine * Word64.word -> RandomEngine.state` |
| val | [`nag_rand_leap_frog`](../sig/NAG_G05.md#val-nag_rand_leap_frog) | `{index : int, streams : int} -> RandomEngine.state -> RandomEngine.state` |
| val | [`nag_rand_multi_normal`](../sig/NAG_G05.md#val-nag_rand_multi_normal) | `{cov : real Tensor.t, engine : RandomEngine.state, mean : real Tensor.t, n : int} -> real Tensor.t * RandomEngine.state` |
| val | [`nag_rand_multi_students_t`](../sig/NAG_G05.md#val-nag_rand_multi_students_t) | `{df : real, engine : RandomEngine.state, mean : real Tensor.t, n : int, scale : real Tensor.t} -> real Tensor.t * RandomEngine.state` |
| val | [`nag_rand_normal`](../sig/NAG_G05.md#val-nag_rand_normal) | `{engine : RandomEngine.state, mu : real, n : int, sigma : real} -> RealVector.vector * RandomEngine.state` |
| val | [`nag_rand_ou`](../sig/NAG_G05.md#val-nag_rand_ou) | `{dt : real, engine : RandomEngine.state, kappa : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nPaths : int, nSteps : int, sigma : real, theta : real, x0 : real} -> real Tensor.t * RandomEngine.state` |
| val | [`nag_rand_quasi_init`](../sig/NAG_G05.md#val-nag_rand_quasi_init) | `{dim : int, scrambling : Qmc.scrambling, sequence : Qmc.sequence, skip : int} -> Qmc.state` |
| val | [`nag_rand_quasi_normal`](../sig/NAG_G05.md#val-nag_rand_quasi_normal) | `{cov : real Tensor.t, mean : real Tensor.t, n : int, qmc : Qmc.state} -> real Tensor.t * Qmc.state` |
| val | [`nag_rand_quasi_uniform`](../sig/NAG_G05.md#val-nag_rand_quasi_uniform) | `int * Qmc.state -> RealVector.vector vector * Qmc.state` |
| val | [`nag_rand_skip_ahead`](../sig/NAG_G05.md#val-nag_rand_skip_ahead) | `IntInf.int * RandomEngine.state -> RandomEngine.state` |
| val | [`nag_rand_varma`](../sig/NAG_G05.md#val-nag_rand_varma) | `{ar : real Tensor.t option, burnIn : int, cov : real Tensor.t, engine : RandomEngine.state, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, ma : real Tensor.t option, mu : RealVector.vector, n : int} -> {engine : RandomEngine.state, innovations : real Tensor.t, y : real Tensor.t}` |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g05.sml; do not edit.</sub>
