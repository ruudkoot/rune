# structure StatsDist

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **StatsDist**

|  |  |
| --- | --- |
| Signature | [`STATS_DIST`](../sig/STATS_DIST.md) |
| Status | required |
| Members | 74 |
| Tests | not listed |
| Source | [lib/stats/stats\_dist.sml](../../../../lib/stats/stats_dist.sml) |

## Synopsis

```sml
structure StatsDist :> STATS_DIST
```

Extended and noncentral univariate distributions, distribution combinators
([`Truncated`](../sig/STATS_DIST.md#con-truncated), [`Censored`](../sig/STATS_DIST.md#con-censored), [`Mixture`](../sig/STATS_DIST.md#con-mixture)), information theory and MLE/MoM fitting,
multivariate distributions, and parametric copulas.

## Members

What each means is on [`STATS_DIST`](../sig/STATS_DIST.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`comb_t`](../sig/STATS_DIST.md#type-comb_t) | `Truncated` &#124; `Censored` &#124; `Mixture` |
| datatype | [`copula_family`](../sig/STATS_DIST.md#type-copula_family) | `CopulaGaussian` &#124; `CopulaStudentT` &#124; `CopulaClayton` &#124; `CopulaGumbel` &#124; `CopulaFrank` |
| datatype | [`copula_t`](../sig/STATS_DIST.md#type-copula_t) | `GaussianCopula` &#124; `TCopula` &#124; `Clayton` &#124; `Gumbel` &#124; `Frank` |
| datatype | [`ext_t`](../sig/STATS_DIST.md#type-ext_t) | `NoncentralChiSquare` &#124; `NoncentralT` &#124; `NoncentralF` &#124; `BetaBinomial` &#124; `ZeroInflatedPoisson` &#124; `ZeroInflatedNegBin` &#124; `GEV` &#124; `GPD` &#124; `SkewNormal` &#124; `VonMises` &#124; `LogLogistic` &#124; `BetaPrime` |
| datatype | [`mv_t`](../sig/STATS_DIST.md#type-mv_t) | `MvNormal` &#124; `MvStudentT` &#124; `Dirichlet` &#124; `Multinomial` &#124; `DirichletMultinomial` &#124; `Wishart` &#124; `InvWishart` &#124; `LkjCholesky` &#124; `MatrixNormal` |
| datatype | [`uni_t`](../sig/STATS_DIST.md#type-uni_t) | `BaseContinuous` &#124; `BaseDiscrete` &#124; `ExtDist` |
| val | [`andersonDarlingCdf`](../sig/STATS_DIST.md#val-andersondarlingcdf) | `{a2 : real, n : int option} -> real` |
| val | [`andersonDarlingSf`](../sig/STATS_DIST.md#val-andersondarlingsf) | `{a2 : real, n : int option} -> real` |
| val | [`bivNormalCdf`](../sig/STATS_DIST.md#val-bivnormalcdf) | `{rho : real, x : real, y : real} -> real` |
| val | [`censorCdf`](../sig/STATS_DIST.md#val-censorcdf) | `{dist : uni_t, lower : real option, upper : real option} -> real -> real` |
| val | [`censorLogPdf`](../sig/STATS_DIST.md#val-censorlogpdf) | `{dist : uni_t, lower : real option, upper : real option} -> real -> real` |
| val | [`censorPdf`](../sig/STATS_DIST.md#val-censorpdf) | `{dist : uni_t, lower : real option, upper : real option} -> real -> real` |
| val | [`censorSample`](../sig/STATS_DIST.md#val-censorsample) | `{dist : uni_t, lower : real option, upper : real option} -> Random.gen -> real * Random.gen` |
| val | [`censorSampleN`](../sig/STATS_DIST.md#val-censorsamplen) | `{dist : uni_t, lower : real option, upper : real option} -> int * Random.gen -> RealVector.vector * Random.gen` |
| val | [`censorSf`](../sig/STATS_DIST.md#val-censorsf) | `{dist : uni_t, lower : real option, upper : real option} -> real -> real` |
| val | [`combCdf`](../sig/STATS_DIST.md#val-combcdf) | `comb_t -> real -> real` |
| val | [`combLogPdf`](../sig/STATS_DIST.md#val-comblogpdf) | `comb_t -> real -> real` |
| val | [`combMean`](../sig/STATS_DIST.md#val-combmean) | `comb_t -> real option` |
| val | [`combPdf`](../sig/STATS_DIST.md#val-combpdf) | `comb_t -> real -> real` |
| val | [`combQuantile`](../sig/STATS_DIST.md#val-combquantile) | `comb_t -> real -> real` |
| val | [`combSample`](../sig/STATS_DIST.md#val-combsample) | `comb_t -> Random.gen -> real * Random.gen` |
| val | [`combSampleN`](../sig/STATS_DIST.md#val-combsamplen) | `comb_t -> int * Random.gen -> RealVector.vector * Random.gen` |
| val | [`combSf`](../sig/STATS_DIST.md#val-combsf) | `comb_t -> real -> real` |
| val | [`combVariance`](../sig/STATS_DIST.md#val-combvariance) | `comb_t -> real option` |
| val | [`copulaCdf`](../sig/STATS_DIST.md#val-copulacdf) | `copula_t -> real Tensor.t -> real` |
| val | [`copulaLogPdf`](../sig/STATS_DIST.md#val-copulalogpdf) | `copula_t -> real Tensor.t -> real` |
| val | [`copulaPdf`](../sig/STATS_DIST.md#val-copulapdf) | `copula_t -> real Tensor.t -> real` |
| val | [`entropy`](../sig/STATS_DIST.md#val-entropy) | `uni_t -> real` |
| val | [`extCdf`](../sig/STATS_DIST.md#val-extcdf) | `ext_t -> real -> real` |
| val | [`extLogPdf`](../sig/STATS_DIST.md#val-extlogpdf) | `ext_t -> real -> real` |
| val | [`extLogPmf`](../sig/STATS_DIST.md#val-extlogpmf) | `ext_t -> int -> real` |
| val | [`extMean`](../sig/STATS_DIST.md#val-extmean) | `ext_t -> real option` |
| val | [`extPdf`](../sig/STATS_DIST.md#val-extpdf) | `ext_t -> real -> real` |
| val | [`extPmf`](../sig/STATS_DIST.md#val-extpmf) | `ext_t -> int -> real` |
| val | [`extQuantile`](../sig/STATS_DIST.md#val-extquantile) | `ext_t -> real -> real` |
| val | [`extSample`](../sig/STATS_DIST.md#val-extsample) | `ext_t -> Random.gen -> real * Random.gen` |
| val | [`extSampleN`](../sig/STATS_DIST.md#val-extsamplen) | `ext_t -> int * Random.gen -> RealVector.vector * Random.gen` |
| val | [`extSf`](../sig/STATS_DIST.md#val-extsf) | `ext_t -> real -> real` |
| val | [`extVariance`](../sig/STATS_DIST.md#val-extvariance) | `ext_t -> real option` |
| val | [`fitCopula`](../sig/STATS_DIST.md#val-fitcopula) | `copula_family -> real Tensor.t -> copula_t` |
| val | [`klDivergence`](../sig/STATS_DIST.md#val-kldivergence) | `uni_t * uni_t -> real` |
| val | [`ksDistCdf`](../sig/STATS_DIST.md#val-ksdistcdf) | `{d : real, n : int} -> real` |
| val | [`ksDistSf`](../sig/STATS_DIST.md#val-ksdistsf) | `{d : real, n : int} -> real` |
| val | [`mixtureCdf`](../sig/STATS_DIST.md#val-mixturecdf) | `{components : uni_t vector, weights : real vector} -> real -> real` |
| val | [`mixtureLogPdf`](../sig/STATS_DIST.md#val-mixturelogpdf) | `{components : uni_t vector, weights : real vector} -> real -> real` |
| val | [`mixtureMean`](../sig/STATS_DIST.md#val-mixturemean) | `{components : uni_t vector, weights : real vector} -> real option` |
| val | [`mixturePdf`](../sig/STATS_DIST.md#val-mixturepdf) | `{components : uni_t vector, weights : real vector} -> real -> real` |
| val | [`mixtureQuantile`](../sig/STATS_DIST.md#val-mixturequantile) | `{components : uni_t vector, weights : real vector} -> real -> real` |
| val | [`mixtureSample`](../sig/STATS_DIST.md#val-mixturesample) | `{components : uni_t vector, weights : real vector} -> Random.gen -> real * Random.gen` |
| val | [`mixtureSampleN`](../sig/STATS_DIST.md#val-mixturesamplen) | `{components : uni_t vector, weights : real vector} -> int * Random.gen -> RealVector.vector * Random.gen` |
| val | [`mixtureSf`](../sig/STATS_DIST.md#val-mixturesf) | `{components : uni_t vector, weights : real vector} -> real -> real` |
| val | [`mixtureVariance`](../sig/STATS_DIST.md#val-mixturevariance) | `{components : uni_t vector, weights : real vector} -> real option` |
| val | [`mleFit`](../sig/STATS_DIST.md#val-mlefit) | `string -> RealVector.vector -> {aic : real, bic : real, converged : bool, dist : Dist.t, logLik : real, params : real vector, se : real vector}` |
| val | [`momFit`](../sig/STATS_DIST.md#val-momfit) | `string -> RealVector.vector -> {dist : Dist.t, params : real vector}` |
| val | [`mvCov`](../sig/STATS_DIST.md#val-mvcov) | `mv_t -> real Tensor.t option` |
| val | [`mvLogPdf`](../sig/STATS_DIST.md#val-mvlogpdf) | `mv_t -> real Tensor.t -> real` |
| val | [`mvMean`](../sig/STATS_DIST.md#val-mvmean) | `mv_t -> real Tensor.t option` |
| val | [`mvNormalCdf`](../sig/STATS_DIST.md#val-mvnormalcdf) | `{cov : real Tensor.t, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, lower : RealVector.vector, mean : RealVector.vector, nSamples : int, nShifts : int, rng : Random.gen, upper : RealVector.vector} -> {evaluations : int, probability : real, rng : Random.gen, stdError : real}` |
| val | [`mvPdf`](../sig/STATS_DIST.md#val-mvpdf) | `mv_t -> real Tensor.t -> real` |
| val | [`mvSample`](../sig/STATS_DIST.md#val-mvsample) | `mv_t -> Random.gen -> real Tensor.t * Random.gen` |
| val | [`mvSampleN`](../sig/STATS_DIST.md#val-mvsamplen) | `mv_t -> int * Random.gen -> real Tensor.t * Random.gen` |
| val | [`mvStudentTCdf`](../sig/STATS_DIST.md#val-mvstudenttcdf) | `{df : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, lower : RealVector.vector, mean : RealVector.vector, nSamples : int, nShifts : int, rng : Random.gen, scale : real Tensor.t, upper : RealVector.vector} -> {evaluations : int, probability : real, rng : Random.gen, stdError : real}` |
| val | [`sampleCopula`](../sig/STATS_DIST.md#val-samplecopula) | `copula_t -> int * Random.gen -> real Tensor.t * Random.gen` |
| val | [`studentizedRangeCdf`](../sig/STATS_DIST.md#val-studentizedrangecdf) | `{df : real, nGroups : int, q : real} -> real` |
| val | [`studentizedRangeQuantile`](../sig/STATS_DIST.md#val-studentizedrangequantile) | `{df : real, nGroups : int, p : real} -> real` |
| val | [`tauToTheta`](../sig/STATS_DIST.md#val-tautotheta) | `copula_family * real -> real` |
| val | [`thetaToTau`](../sig/STATS_DIST.md#val-thetatotau) | `copula_t -> real` |
| val | [`truncCdf`](../sig/STATS_DIST.md#val-trunccdf) | `{dist : uni_t, lower : real option, upper : real option} -> real -> real` |
| val | [`truncLogPdf`](../sig/STATS_DIST.md#val-trunclogpdf) | `{dist : uni_t, lower : real option, upper : real option} -> real -> real` |
| val | [`truncPdf`](../sig/STATS_DIST.md#val-truncpdf) | `{dist : uni_t, lower : real option, upper : real option} -> real -> real` |
| val | [`truncQuantile`](../sig/STATS_DIST.md#val-truncquantile) | `{dist : uni_t, lower : real option, upper : real option} -> real -> real` |
| val | [`truncSample`](../sig/STATS_DIST.md#val-truncsample) | `{dist : uni_t, lower : real option, upper : real option} -> Random.gen -> real * Random.gen` |
| val | [`truncSampleN`](../sig/STATS_DIST.md#val-truncsamplen) | `{dist : uni_t, lower : real option, upper : real option} -> int * Random.gen -> RealVector.vector * Random.gen` |
| val | [`truncSf`](../sig/STATS_DIST.md#val-truncsf) | `{dist : uni_t, lower : real option, upper : real option} -> real -> real` |

---

<sub>Generated by runedoc from lib/stats/stats\_dist.sml; do not edit.</sub>
