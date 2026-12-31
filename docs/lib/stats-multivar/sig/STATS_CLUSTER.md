# signature STATS_CLUSTER

[Multivariate Statistics Core](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_CLUSTER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/stats/multivar/stats\_cluster\_sig.sml](../../../../lib/stats/multivar/stats_cluster_sig.sml) |

## Synopsis

```sml
signature STATS_CLUSTER
structure StatsCluster :> STATS_CLUSTER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsCluster`](../str/StatsCluster.md) | Shared pure Standard ML '97 Gaussian Mixture Models (`GMM`) with EM estimation plus unified K-Means and Hierarchical clustering wrappers (docs/plans/math/nag/stats-g.md, P8.M1). | [lib/stats/multivar/stats\_cluster.sml](../../../../lib/stats/multivar/stats_cluster.sml) |

Shared pure-SML Gaussian Mixture Models (`GMM`) with EM estimation plus
unified access to K-Means and Agglomerative Hierarchical clustering.

**Equivalents** NAG Mark 31.1 `G03` (`g03ec`, `g03ef`); R `mclust::Mclust`,
`stats::kmeans`, `stats::hclust`; scikit-learn `GaussianMixture`, `KMeans`,
`AgglomerativeClustering`.

## Interface

<pre>
signature STATS_CLUSTER =
sig
  datatype <a href="#type-cov_type">cov_type</a> =
      <a href="#con-fullcov">FullCov</a>
    | <a href="#con-tiedcov">TiedCov</a>
    | <a href="#con-diagcov">DiagCov</a>
    | <a href="#con-sphericalcov">SphericalCov</a>
  type <a href="#type-gmm_fit">gmm_fit</a>
  val <a href="#val-fitgmm">fitGmm</a> : {
    <a href="#fld-fitgmm.limits">limits</a> : StatsLimits.t,
    <a href="#fld-fitgmm.data">data</a> : Tensor.f64,
    <a href="#fld-fitgmm.k">k</a> : int,
    <a href="#fld-fitgmm.covtype">covType</a> : cov_type,
    <a href="#fld-fitgmm.regcovar">regCovar</a> : real,
    <a href="#fld-fitgmm.maxiter">maxIter</a> : int,
    <a href="#fld-fitgmm.tol">tol</a> : real,
    <a href="#fld-fitgmm.ninit">nInit</a> : int,
    <a href="#fld-fitgmm.rng">rng</a> : Random.gen
  } -&gt; gmm_fit * Random.gen
  val <a href="#val-predictgmm">predictGmm</a> : gmm_fit -&gt; Tensor.f64 -&gt; int vector
  val <a href="#val-predictprobagmm">predictProbaGmm</a> : gmm_fit -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-scoresamplesgmm">scoreSamplesGmm</a> : gmm_fit -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-samplegmm">sampleGmm</a> : gmm_fit -&gt; int * Random.gen -&gt; {<a href="#fld-samplegmm.samples">samples</a> : Tensor.f64, <a href="#fld-samplegmm.labels">labels</a> : int vector, <a href="#fld-samplegmm.rng">rng</a> : Random.gen}
  val <a href="#val-gmmsummary">gmmSummary</a> : gmm_fit -&gt; {
    <a href="#fld-gmmsummary.k">k</a> : int,
    <a href="#fld-gmmsummary.nsamples">nSamples</a> : int,
    <a href="#fld-gmmsummary.nfeatures">nFeatures</a> : int,
    <a href="#fld-gmmsummary.covtype">covType</a> : cov_type,
    <a href="#fld-gmmsummary.weights">weights</a> : Tensor.f64,
    <a href="#fld-gmmsummary.means">means</a> : Tensor.f64,
    <a href="#fld-gmmsummary.covariances">covariances</a> : Tensor.f64,
    <a href="#fld-gmmsummary.loglik">logLik</a> : real,
    <a href="#fld-gmmsummary.aic">aic</a> : real,
    <a href="#fld-gmmsummary.bic">bic</a> : real,
    <a href="#fld-gmmsummary.iterations">iterations</a> : int,
    <a href="#fld-gmmsummary.converged">converged</a> : bool
  }
  val <a href="#val-kmeans">kmeans</a> : {
    <a href="#fld-kmeans.limits">limits</a> : StatsLimits.t,
    <a href="#fld-kmeans.data">data</a> : Tensor.f64,
    <a href="#fld-kmeans.k">k</a> : int,
    <a href="#fld-kmeans.maxiter">maxIter</a> : int,
    <a href="#fld-kmeans.tol">tol</a> : real,
    <a href="#fld-kmeans.ninit">nInit</a> : int,
    <a href="#fld-kmeans.rng">rng</a> : Random.gen
  } -&gt; {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}
  val <a href="#val-hierarchicalcluster">hierarchicalCluster</a> : {
    <a href="#fld-hierarchicalcluster.limits">limits</a> : StatsLimits.t,
    <a href="#fld-hierarchicalcluster.distmatrix">distMatrix</a> : Tensor.f64,
    <a href="#fld-hierarchicalcluster.linkage">linkage</a> : StatsMultivar.linkage
  } -&gt; {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}
end
</pre>

### <a name="type-cov_type"></a>`cov_type`

```sml
datatype cov_type =
    FullCov
  | TiedCov
  | DiagCov
  | SphericalCov
```

Covariance structure shared or per-component in a Gaussian Mixture Model.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fullcov"></a>`FullCov` |  | Unrestricted per-component `[p, p]` SPD covariance matrices. |
| <a name="con-tiedcov"></a>`TiedCov` |  | Single `[p, p]` SPD covariance matrix shared across all components. |
| <a name="con-diagcov"></a>`DiagCov` |  | Per-component diagonal covariance matrices. |
| <a name="con-sphericalcov"></a>`SphericalCov` |  | Per-component isotropic variance `sigma_k^2 * I`. |

### <a name="type-gmm_fit"></a>`gmm_fit`

```sml
type gmm_fit
```

Immutable fitted Gaussian Mixture Model.

### <a name="val-fitgmm"></a>`fitGmm`

```sml
val fitGmm : {
  limits : StatsLimits.t,
  data : Tensor.f64,
  k : int,
  covType : cov_type,
  regCovar : real,
  maxIter : int,
  tol : real,
  nInit : int,
  rng : Random.gen
} -> gmm_fit * Random.gen
```

`fitGmm spec` fits a `k`\-component Gaussian Mixture Model via K-Means++ initialization and regularized EM.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `k`, `regCovar`, `tol`, `maxIter`, `nInit`, non-finite input, or limit violation.

**Equivalents** R `mclust::Mclust`; scikit-learn `GaussianMixture`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitgmm.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-fitgmm.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-fitgmm.k"></a>`k` | `int` |  |
| <a name="fld-fitgmm.covtype"></a>`covType` | `cov_type` |  |
| <a name="fld-fitgmm.regcovar"></a>`regCovar` | `real` |  |
| <a name="fld-fitgmm.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitgmm.tol"></a>`tol` | `real` |  |
| <a name="fld-fitgmm.ninit"></a>`nInit` | `int` |  |
| <a name="fld-fitgmm.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-predictgmm"></a>`predictGmm`

```sml
val predictGmm : gmm_fit -> Tensor.f64 -> int vector
```

`predictGmm fit xNew` assigns each row of `xNew` to its highest-responsibility Gaussian component `0..k-1`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on feature dimension mismatch or non-finite input.

### <a name="val-predictprobagmm"></a>`predictProbaGmm`

```sml
val predictProbaGmm : gmm_fit -> Tensor.f64 -> Tensor.f64
```

`predictProbaGmm fit xNew` returns the `[m, k]` posterior responsibility matrix for rows of `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on feature dimension mismatch or non-finite input.

### <a name="val-scoresamplesgmm"></a>`scoreSamplesGmm`

```sml
val scoreSamplesGmm : gmm_fit -> Tensor.f64 -> Tensor.f64
```

`scoreSamplesGmm fit xNew` evaluates the per-row log-density `ln p(x_i)` of `xNew` under `fit`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on feature dimension mismatch or non-finite input.

### <a name="val-samplegmm"></a>`sampleGmm`

```sml
val sampleGmm : gmm_fit -> int * Random.gen -> {samples : Tensor.f64, labels : int vector, rng : Random.gen}
```

`sampleGmm fit (n, rng)` draws `n` synthetic observations and component labels from `fit`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `n < 0` or `n` exceeding `#maxSamples StatsLimits.default`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplegmm.samples"></a>`samples` | `Tensor.f64` |  |
| <a name="fld-samplegmm.labels"></a>`labels` | `int vector` |  |
| <a name="fld-samplegmm.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-gmmsummary"></a>`gmmSummary`

```sml
val gmmSummary : gmm_fit -> {
  k : int,
  nSamples : int,
  nFeatures : int,
  covType : cov_type,
  weights : Tensor.f64,
  means : Tensor.f64,
  covariances : Tensor.f64,
  logLik : real,
  aic : real,
  bic : real,
  iterations : int,
  converged : bool
}
```

`gmmSummary fit` returns mixture weights `[k]`, means `[k, p]`, covariances `[k, p, p]`, log-likelihood, AIC, BIC, and convergence diagnostics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gmmsummary.k"></a>`k` | `int` |  |
| <a name="fld-gmmsummary.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-gmmsummary.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-gmmsummary.covtype"></a>`covType` | `cov_type` |  |
| <a name="fld-gmmsummary.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-gmmsummary.means"></a>`means` | `Tensor.f64` |  |
| <a name="fld-gmmsummary.covariances"></a>`covariances` | `Tensor.f64` |  |
| <a name="fld-gmmsummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-gmmsummary.aic"></a>`aic` | `real` |  |
| <a name="fld-gmmsummary.bic"></a>`bic` | `real` |  |
| <a name="fld-gmmsummary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-gmmsummary.converged"></a>`converged` | `bool` |  |

### <a name="val-kmeans"></a>`kmeans`

```sml
val kmeans : {
  limits : StatsLimits.t,
  data : Tensor.f64,
  k : int,
  maxIter : int,
  tol : real,
  nInit : int,
  rng : Random.gen
} -> {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}
```

`kmeans spec` delegates K-Means++ / Lloyd clustering to [`StatsMultivar.kmeans`](../sig/STATS_MULTIVAR.md#val-kmeans).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `k`, empty data, or limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kmeans.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-kmeans.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-kmeans.k"></a>`k` | `int` |  |
| <a name="fld-kmeans.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-kmeans.tol"></a>`tol` | `real` |  |
| <a name="fld-kmeans.ninit"></a>`nInit` | `int` |  |
| <a name="fld-kmeans.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-hierarchicalcluster"></a>`hierarchicalCluster`

```sml
val hierarchicalCluster : {
  limits : StatsLimits.t,
  distMatrix : Tensor.f64,
  linkage : StatsMultivar.linkage
} -> {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}
```

`hierarchicalCluster spec` delegates agglomerative clustering to [`StatsMultivar.hierarchicalCluster`](../sig/STATS_MULTIVAR.md#val-hierarchicalcluster).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid distance matrix or limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hierarchicalcluster.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-hierarchicalcluster.distmatrix"></a>`distMatrix` | `Tensor.f64` |  |
| <a name="fld-hierarchicalcluster.linkage"></a>`linkage` | `StatsMultivar.linkage` |  |

---

<sub>Generated by runedoc from lib/stats/multivar/stats\_cluster\_sig.sml; do not edit.</sub>
