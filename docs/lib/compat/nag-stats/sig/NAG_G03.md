# signature NAG_G03

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G03**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g03\_sig.sml](../../../../../lib/compat/nag/stats/nag_g03_sig.sml) |

## Synopsis

```sml
signature NAG_G03
structure NagG03 :> NAG_G03
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG03`](../str/NagG03.md) | NAG Mark 31.1 Chapter G03 compatibility facade. | [lib/compat/nag/stats/nag\_g03.sml](../../../../../lib/compat/nag/stats/nag_g03.sml) |

NAG Mark 31.1 Chapter `G03` compatibility facade: PCA, MANOVA, CCA, factor
analysis and rotations, Procrustes, LDA/QDA, Hotelling `T^2`, Box's M,
correspondence analysis, hierarchical/K-Means/GMM clustering, and MDS.

**Equivalents** NAG Mark 31.1 `G03` ([`g03aa`](#val-g03aa), [`g03ac`](#val-g03ac), [`g03ad`](#val-g03ad), [`g03ba`](#val-g03ba),
[`g03bc`](#val-g03bc), [`g03ca`](#val-g03ca), [`g03da`](#val-g03da), [`g03db`](#val-g03db), [`g03ea`](#val-g03ea), [`g03ec`](#val-g03ec), [`g03ef`](#val-g03ef), [`g03fa`](#val-g03fa));
[`StatsMultivar`](../../../stats-multivar/str/StatsMultivar.md), [`StatsDiscrim`](../../../stats-multivar/str/StatsDiscrim.md), [`StatsCluster`](../../../stats-multivar/str/StatsCluster.md).

## Interface

<pre>
signature NAG_G03 =
sig
  val <a href="#val-g03aa">g03aa</a> : {<a href="#fld-g03aa.limits">limits</a> : StatsLimits.t, <a href="#fld-g03aa.data">data</a> : Tensor.f64, <a href="#fld-g03aa.ncomponents">nComponents</a> : int option, <a href="#fld-g03aa.standardize">standardize</a> : bool} -&gt; StatsMultivar.pca_result
  val <a href="#val-nag_mv_prin_comp">nag_mv_prin_comp</a> : {<a href="#fld-nag_mv_prin_comp.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_prin_comp.data">data</a> : Tensor.f64, <a href="#fld-nag_mv_prin_comp.ncomponents">nComponents</a> : int option, <a href="#fld-nag_mv_prin_comp.standardize">standardize</a> : bool} -&gt; StatsMultivar.pca_result
  val <a href="#val-g03ac">g03ac</a> : {<a href="#fld-g03ac.limits">limits</a> : StatsLimits.t, <a href="#fld-g03ac.data">data</a> : Tensor.f64, <a href="#fld-g03ac.groups">groups</a> : Tensor.i64} -&gt; StatsMultivar.manova_result
  val <a href="#val-nag_mv_manova">nag_mv_manova</a> : {<a href="#fld-nag_mv_manova.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_manova.data">data</a> : Tensor.f64, <a href="#fld-nag_mv_manova.groups">groups</a> : Tensor.i64} -&gt; StatsMultivar.manova_result
  val <a href="#val-g03ad">g03ad</a> : {<a href="#fld-g03ad.limits">limits</a> : StatsLimits.t, <a href="#fld-g03ad.x">x</a> : Tensor.f64, <a href="#fld-g03ad.y">y</a> : Tensor.f64} -&gt; StatsMultivar.cca_result
  val <a href="#val-nag_mv_canon_corr">nag_mv_canon_corr</a> : {<a href="#fld-nag_mv_canon_corr.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_canon_corr.x">x</a> : Tensor.f64, <a href="#fld-nag_mv_canon_corr.y">y</a> : Tensor.f64} -&gt; StatsMultivar.cca_result
  val <a href="#val-g03ba">g03ba</a> : {
    <a href="#fld-g03ba.loadings">loadings</a> : Tensor.f64, <a href="#fld-g03ba.rotation">rotation</a> : StatsMultivar.rotation, <a href="#fld-g03ba.kaisernormalize">kaiserNormalize</a> : bool, <a href="#fld-g03ba.maxiter">maxIter</a> : int, <a href="#fld-g03ba.tol">tol</a> : real
  } -&gt; {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool}
  val <a href="#val-nag_mv_orthog_rot">nag_mv_orthog_rot</a> : {
    <a href="#fld-nag_mv_orthog_rot.loadings">loadings</a> : Tensor.f64, <a href="#fld-nag_mv_orthog_rot.rotation">rotation</a> : StatsMultivar.rotation, <a href="#fld-nag_mv_orthog_rot.kaisernormalize">kaiserNormalize</a> : bool, <a href="#fld-nag_mv_orthog_rot.maxiter">maxIter</a> : int, <a href="#fld-nag_mv_orthog_rot.tol">tol</a> : real
  } -&gt; {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool}
  val <a href="#val-g03bc">g03bc</a> : {
    <a href="#fld-g03bc.target">target</a> : Tensor.f64, <a href="#fld-g03bc.source">source</a> : Tensor.f64, <a href="#fld-g03bc.allowscaling">allowScaling</a> : bool, <a href="#fld-g03bc.allowreflection">allowReflection</a> : bool
  } -&gt; {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real}
  val <a href="#val-nag_mv_proc_rot">nag_mv_proc_rot</a> : {
    <a href="#fld-nag_mv_proc_rot.target">target</a> : Tensor.f64, <a href="#fld-nag_mv_proc_rot.source">source</a> : Tensor.f64, <a href="#fld-nag_mv_proc_rot.allowscaling">allowScaling</a> : bool, <a href="#fld-nag_mv_proc_rot.allowreflection">allowReflection</a> : bool
  } -&gt; {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real}
  val <a href="#val-g03ca">g03ca</a> : {
    <a href="#fld-g03ca.limits">limits</a> : StatsLimits.t, <a href="#fld-g03ca.data">data</a> : Tensor.f64, <a href="#fld-g03ca.nfactors">nFactors</a> : int,
    <a href="#fld-g03ca.rotation">rotation</a> : StatsMultivar.rotation, <a href="#fld-g03ca.maxiter">maxIter</a> : int, <a href="#fld-g03ca.tol">tol</a> : real
  } -&gt; StatsMultivar.factor_result
  val <a href="#val-nag_mv_factor">nag_mv_factor</a> : {
    <a href="#fld-nag_mv_factor.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_factor.data">data</a> : Tensor.f64, <a href="#fld-nag_mv_factor.nfactors">nFactors</a> : int,
    <a href="#fld-nag_mv_factor.rotation">rotation</a> : StatsMultivar.rotation, <a href="#fld-nag_mv_factor.maxiter">maxIter</a> : int, <a href="#fld-nag_mv_factor.tol">tol</a> : real
  } -&gt; StatsMultivar.factor_result
  val <a href="#val-g03da">g03da</a> : {
    <a href="#fld-g03da.limits">limits</a> : StatsLimits.t, <a href="#fld-g03da.x">x</a> : Tensor.f64, <a href="#fld-g03da.y">y</a> : Tensor.i64,
    <a href="#fld-g03da.priors">priors</a> : RealVector.vector option, <a href="#fld-g03da.shrinkage">shrinkage</a> : real option
  } -&gt; StatsDiscrim.lda_fit
  val <a href="#val-nag_mv_discrim_lda">nag_mv_discrim_lda</a> : {
    <a href="#fld-nag_mv_discrim_lda.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_discrim_lda.x">x</a> : Tensor.f64, <a href="#fld-nag_mv_discrim_lda.y">y</a> : Tensor.i64,
    <a href="#fld-nag_mv_discrim_lda.priors">priors</a> : RealVector.vector option, <a href="#fld-nag_mv_discrim_lda.shrinkage">shrinkage</a> : real option
  } -&gt; StatsDiscrim.lda_fit
  val <a href="#val-g03db">g03db</a> : {
    <a href="#fld-g03db.limits">limits</a> : StatsLimits.t, <a href="#fld-g03db.x">x</a> : Tensor.f64, <a href="#fld-g03db.y">y</a> : Tensor.i64,
    <a href="#fld-g03db.priors">priors</a> : RealVector.vector option, <a href="#fld-g03db.regparam">regParam</a> : real
  } -&gt; StatsDiscrim.qda_fit
  val <a href="#val-nag_mv_discrim_qda">nag_mv_discrim_qda</a> : {
    <a href="#fld-nag_mv_discrim_qda.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_discrim_qda.x">x</a> : Tensor.f64, <a href="#fld-nag_mv_discrim_qda.y">y</a> : Tensor.i64,
    <a href="#fld-nag_mv_discrim_qda.priors">priors</a> : RealVector.vector option, <a href="#fld-nag_mv_discrim_qda.regparam">regParam</a> : real
  } -&gt; StatsDiscrim.qda_fit
  val <a href="#val-g03dc">g03dc</a> : {<a href="#fld-g03dc.limits">limits</a> : StatsLimits.t, <a href="#fld-g03dc.x">x</a> : Tensor.f64, <a href="#fld-g03dc.y">y</a> : Tensor.f64} -&gt; {
    t2 : real, fStat : real, df1 : real, df2 : real, pValue : real, meanDiff : Tensor.f64, pooledCov : Tensor.f64
  }
  val <a href="#val-nag_mv_discrim_hotelling_t2">nag_mv_discrim_hotelling_t2</a> : {<a href="#fld-nag_mv_discrim_hotelling_t2.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_discrim_hotelling_t2.x">x</a> : Tensor.f64, <a href="#fld-nag_mv_discrim_hotelling_t2.y">y</a> : Tensor.f64} -&gt; {
    t2 : real, fStat : real, df1 : real, df2 : real, pValue : real, meanDiff : Tensor.f64, pooledCov : Tensor.f64
  }
  val <a href="#val-g03dd">g03dd</a> : {<a href="#fld-g03dd.limits">limits</a> : StatsLimits.t, <a href="#fld-g03dd.data">data</a> : Tensor.f64, <a href="#fld-g03dd.groups">groups</a> : Tensor.i64} -&gt; {
    mStat : real, chiSqStat : real, df : real, pValue : real, fStat : real, fDf1 : real, fDf2 : real, fPValue : real
  }
  val <a href="#val-nag_mv_box_m">nag_mv_box_m</a> : {<a href="#fld-nag_mv_box_m.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_box_m.data">data</a> : Tensor.f64, <a href="#fld-nag_mv_box_m.groups">groups</a> : Tensor.i64} -&gt; {
    mStat : real, chiSqStat : real, df : real, pValue : real, fStat : real, fDf1 : real, fDf2 : real, fPValue : real
  }
  val <a href="#val-g03ea">g03ea</a> : {<a href="#fld-g03ea.limits">limits</a> : StatsLimits.t, <a href="#fld-g03ea.table">table</a> : Tensor.f64, <a href="#fld-g03ea.ncomponents">nComponents</a> : int option} -&gt; StatsMultivar.ca_result
  val <a href="#val-nag_mv_corresp">nag_mv_corresp</a> : {<a href="#fld-nag_mv_corresp.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_corresp.table">table</a> : Tensor.f64, <a href="#fld-nag_mv_corresp.ncomponents">nComponents</a> : int option} -&gt; StatsMultivar.ca_result
  val <a href="#val-g03eb">g03eb</a> : {<a href="#fld-g03eb.limits">limits</a> : StatsLimits.t, <a href="#fld-g03eb.categories">categories</a> : Tensor.i64, <a href="#fld-g03eb.ncomponents">nComponents</a> : int option} -&gt; StatsMultivar.mca_result
  val <a href="#val-nag_mv_mca">nag_mv_mca</a> : {<a href="#fld-nag_mv_mca.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_mca.categories">categories</a> : Tensor.i64, <a href="#fld-nag_mv_mca.ncomponents">nComponents</a> : int option} -&gt; StatsMultivar.mca_result
  val <a href="#val-g03ec">g03ec</a> : {
    <a href="#fld-g03ec.limits">limits</a> : StatsLimits.t, <a href="#fld-g03ec.distmatrix">distMatrix</a> : Tensor.f64, <a href="#fld-g03ec.linkage">linkage</a> : StatsMultivar.linkage
  } -&gt; {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}
  val <a href="#val-nag_mv_hierar_cluster_analysis">nag_mv_hierar_cluster_analysis</a> : {
    <a href="#fld-nag_mv_hierar_cluster_analysis.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_hierar_cluster_analysis.distmatrix">distMatrix</a> : Tensor.f64, <a href="#fld-nag_mv_hierar_cluster_analysis.linkage">linkage</a> : StatsMultivar.linkage
  } -&gt; {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}
  val <a href="#val-g03ef">g03ef</a> : {
    <a href="#fld-g03ef.limits">limits</a> : StatsLimits.t, <a href="#fld-g03ef.data">data</a> : Tensor.f64, <a href="#fld-g03ef.k">k</a> : int,
    <a href="#fld-g03ef.maxiter">maxIter</a> : int, <a href="#fld-g03ef.tol">tol</a> : real, <a href="#fld-g03ef.ninit">nInit</a> : int, <a href="#fld-g03ef.rng">rng</a> : Random.gen
  } -&gt; {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}
  val <a href="#val-nag_mv_kmeans_cluster_analysis">nag_mv_kmeans_cluster_analysis</a> : {
    <a href="#fld-nag_mv_kmeans_cluster_analysis.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_kmeans_cluster_analysis.data">data</a> : Tensor.f64, <a href="#fld-nag_mv_kmeans_cluster_analysis.k">k</a> : int,
    <a href="#fld-nag_mv_kmeans_cluster_analysis.maxiter">maxIter</a> : int, <a href="#fld-nag_mv_kmeans_cluster_analysis.tol">tol</a> : real, <a href="#fld-nag_mv_kmeans_cluster_analysis.ninit">nInit</a> : int, <a href="#fld-nag_mv_kmeans_cluster_analysis.rng">rng</a> : Random.gen
  } -&gt; {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}
  val <a href="#val-g03eg">g03eg</a> : {
    <a href="#fld-g03eg.limits">limits</a> : StatsLimits.t, <a href="#fld-g03eg.data">data</a> : Tensor.f64, <a href="#fld-g03eg.k">k</a> : int, <a href="#fld-g03eg.covtype">covType</a> : StatsCluster.cov_type,
    <a href="#fld-g03eg.regcovar">regCovar</a> : real, <a href="#fld-g03eg.maxiter">maxIter</a> : int, <a href="#fld-g03eg.tol">tol</a> : real, <a href="#fld-g03eg.ninit">nInit</a> : int, <a href="#fld-g03eg.rng">rng</a> : Random.gen
  } -&gt; StatsCluster.gmm_fit * Random.gen
  val <a href="#val-nag_mv_gmm_cluster">nag_mv_gmm_cluster</a> : {
    <a href="#fld-nag_mv_gmm_cluster.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_gmm_cluster.data">data</a> : Tensor.f64, <a href="#fld-nag_mv_gmm_cluster.k">k</a> : int, <a href="#fld-nag_mv_gmm_cluster.covtype">covType</a> : StatsCluster.cov_type,
    <a href="#fld-nag_mv_gmm_cluster.regcovar">regCovar</a> : real, <a href="#fld-nag_mv_gmm_cluster.maxiter">maxIter</a> : int, <a href="#fld-nag_mv_gmm_cluster.tol">tol</a> : real, <a href="#fld-nag_mv_gmm_cluster.ninit">nInit</a> : int, <a href="#fld-nag_mv_gmm_cluster.rng">rng</a> : Random.gen
  } -&gt; StatsCluster.gmm_fit * Random.gen
  val <a href="#val-g03fa">g03fa</a> : {
    <a href="#fld-g03fa.limits">limits</a> : StatsLimits.t, <a href="#fld-g03fa.distmatrix">distMatrix</a> : Tensor.f64, <a href="#fld-g03fa.ncomponents">nComponents</a> : int
  } -&gt; {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real}
  val <a href="#val-nag_mv_mds">nag_mv_mds</a> : {
    <a href="#fld-nag_mv_mds.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_mds.distmatrix">distMatrix</a> : Tensor.f64, <a href="#fld-nag_mv_mds.ncomponents">nComponents</a> : int
  } -&gt; {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real}
end
</pre>

### <a name="val-g03aa"></a>`g03aa`

```sml
val g03aa : {limits : StatsLimits.t, data : Tensor.f64, nComponents : int option, standardize : bool} -> StatsMultivar.pca_result
```

`g03aa args` performs SVD Principal Component Analysis ([`StatsMultivar.pca`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-pca)).

**Equivalents** NAG [`g03aa`](#val-g03aa) ([`nag_mv_prin_comp`](#val-nag_mv_prin_comp)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03aa.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03aa.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-g03aa.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-g03aa.standardize"></a>`standardize` | `bool` |  |

### <a name="val-nag_mv_prin_comp"></a>`nag_mv_prin_comp`

```sml
val nag_mv_prin_comp : {limits : StatsLimits.t, data : Tensor.f64, nComponents : int option, standardize : bool} -> StatsMultivar.pca_result
```

`nag_mv_prin_comp args` performs Principal Component Analysis ([`g03aa`](#val-g03aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_prin_comp.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_prin_comp.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-nag_mv_prin_comp.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-nag_mv_prin_comp.standardize"></a>`standardize` | `bool` |  |

### <a name="val-g03ac"></a>`g03ac`

```sml
val g03ac : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> StatsMultivar.manova_result
```

`g03ac args` performs one-way MANOVA ([`StatsMultivar.manova`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-manova)).

**Equivalents** NAG [`g03ac`](#val-g03ac) ([`nag_mv_manova`](#val-nag_mv_manova)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03ac.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03ac.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-g03ac.groups"></a>`groups` | `Tensor.i64` |  |

### <a name="val-nag_mv_manova"></a>`nag_mv_manova`

```sml
val nag_mv_manova : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> StatsMultivar.manova_result
```

`nag_mv_manova args` performs one-way MANOVA ([`g03ac`](#val-g03ac)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_manova.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_manova.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-nag_mv_manova.groups"></a>`groups` | `Tensor.i64` |  |

### <a name="val-g03ad"></a>`g03ad`

```sml
val g03ad : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> StatsMultivar.cca_result
```

`g03ad args` performs Canonical Correlation Analysis ([`StatsMultivar.cca`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-cca)).

**Equivalents** NAG [`g03ad`](#val-g03ad) ([`nag_mv_canon_corr`](#val-nag_mv_canon_corr)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03ad.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03ad.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g03ad.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-nag_mv_canon_corr"></a>`nag_mv_canon_corr`

```sml
val nag_mv_canon_corr : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> StatsMultivar.cca_result
```

`nag_mv_canon_corr args` performs Canonical Correlation Analysis ([`g03ad`](#val-g03ad)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_canon_corr.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_canon_corr.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_mv_canon_corr.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-g03ba"></a>`g03ba`

```sml
val g03ba : {
  loadings : Tensor.f64, rotation : StatsMultivar.rotation, kaiserNormalize : bool, maxIter : int, tol : real
} -> {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool}
```

`g03ba args` applies orthogonal or oblique factor loading rotation ([`StatsMultivar.rotateLoadings`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-rotateloadings)).

**Equivalents** NAG [`g03ba`](#val-g03ba) ([`nag_mv_orthog_rot`](#val-nag_mv_orthog_rot)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03ba.loadings"></a>`loadings` | `Tensor.f64` |  |
| <a name="fld-g03ba.rotation"></a>`rotation` | `StatsMultivar.rotation` |  |
| <a name="fld-g03ba.kaisernormalize"></a>`kaiserNormalize` | `bool` |  |
| <a name="fld-g03ba.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g03ba.tol"></a>`tol` | `real` |  |

### <a name="val-nag_mv_orthog_rot"></a>`nag_mv_orthog_rot`

```sml
val nag_mv_orthog_rot : {
  loadings : Tensor.f64, rotation : StatsMultivar.rotation, kaiserNormalize : bool, maxIter : int, tol : real
} -> {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool}
```

`nag_mv_orthog_rot args` applies factor loading rotation ([`g03ba`](#val-g03ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_orthog_rot.loadings"></a>`loadings` | `Tensor.f64` |  |
| <a name="fld-nag_mv_orthog_rot.rotation"></a>`rotation` | `StatsMultivar.rotation` |  |
| <a name="fld-nag_mv_orthog_rot.kaisernormalize"></a>`kaiserNormalize` | `bool` |  |
| <a name="fld-nag_mv_orthog_rot.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_mv_orthog_rot.tol"></a>`tol` | `real` |  |

### <a name="val-g03bc"></a>`g03bc`

```sml
val g03bc : {
  target : Tensor.f64, source : Tensor.f64, allowScaling : bool, allowReflection : bool
} -> {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real}
```

`g03bc args` computes orthogonal/similarity Procrustes alignment ([`StatsMultivar.procrustes`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-procrustes)).

**Equivalents** NAG [`g03bc`](#val-g03bc) ([`nag_mv_proc_rot`](#val-nag_mv_proc_rot)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03bc.target"></a>`target` | `Tensor.f64` |  |
| <a name="fld-g03bc.source"></a>`source` | `Tensor.f64` |  |
| <a name="fld-g03bc.allowscaling"></a>`allowScaling` | `bool` |  |
| <a name="fld-g03bc.allowreflection"></a>`allowReflection` | `bool` |  |

### <a name="val-nag_mv_proc_rot"></a>`nag_mv_proc_rot`

```sml
val nag_mv_proc_rot : {
  target : Tensor.f64, source : Tensor.f64, allowScaling : bool, allowReflection : bool
} -> {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real}
```

`nag_mv_proc_rot args` computes Procrustes alignment ([`g03bc`](#val-g03bc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_proc_rot.target"></a>`target` | `Tensor.f64` |  |
| <a name="fld-nag_mv_proc_rot.source"></a>`source` | `Tensor.f64` |  |
| <a name="fld-nag_mv_proc_rot.allowscaling"></a>`allowScaling` | `bool` |  |
| <a name="fld-nag_mv_proc_rot.allowreflection"></a>`allowReflection` | `bool` |  |

### <a name="val-g03ca"></a>`g03ca`

```sml
val g03ca : {
  limits : StatsLimits.t, data : Tensor.f64, nFactors : int,
  rotation : StatsMultivar.rotation, maxIter : int, tol : real
} -> StatsMultivar.factor_result
```

`g03ca args` fits maximum-likelihood Factor Analysis ([`StatsMultivar.factorAnalysis`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-factoranalysis)).

**Equivalents** NAG [`g03ca`](#val-g03ca) ([`nag_mv_factor`](#val-nag_mv_factor)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03ca.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03ca.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-g03ca.nfactors"></a>`nFactors` | `int` |  |
| <a name="fld-g03ca.rotation"></a>`rotation` | `StatsMultivar.rotation` |  |
| <a name="fld-g03ca.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g03ca.tol"></a>`tol` | `real` |  |

### <a name="val-nag_mv_factor"></a>`nag_mv_factor`

```sml
val nag_mv_factor : {
  limits : StatsLimits.t, data : Tensor.f64, nFactors : int,
  rotation : StatsMultivar.rotation, maxIter : int, tol : real
} -> StatsMultivar.factor_result
```

`nag_mv_factor args` fits Factor Analysis ([`g03ca`](#val-g03ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_factor.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_factor.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-nag_mv_factor.nfactors"></a>`nFactors` | `int` |  |
| <a name="fld-nag_mv_factor.rotation"></a>`rotation` | `StatsMultivar.rotation` |  |
| <a name="fld-nag_mv_factor.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_mv_factor.tol"></a>`tol` | `real` |  |

### <a name="val-g03da"></a>`g03da`

```sml
val g03da : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64,
  priors : RealVector.vector option, shrinkage : real option
} -> StatsDiscrim.lda_fit
```

`g03da args` fits Linear Discriminant Analysis ([`StatsDiscrim.fitLda`](../../../stats-multivar/sig/STATS_DISCRIM.md#val-fitlda)).

**Equivalents** NAG [`g03da`](#val-g03da) ([`nag_mv_discrim_lda`](#val-nag_mv_discrim_lda)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03da.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03da.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g03da.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-g03da.priors"></a>`priors` | `RealVector.vector option` |  |
| <a name="fld-g03da.shrinkage"></a>`shrinkage` | `real option` |  |

### <a name="val-nag_mv_discrim_lda"></a>`nag_mv_discrim_lda`

```sml
val nag_mv_discrim_lda : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64,
  priors : RealVector.vector option, shrinkage : real option
} -> StatsDiscrim.lda_fit
```

`nag_mv_discrim_lda args` fits Linear Discriminant Analysis ([`g03da`](#val-g03da)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_discrim_lda.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_discrim_lda.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_mv_discrim_lda.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-nag_mv_discrim_lda.priors"></a>`priors` | `RealVector.vector option` |  |
| <a name="fld-nag_mv_discrim_lda.shrinkage"></a>`shrinkage` | `real option` |  |

### <a name="val-g03db"></a>`g03db`

```sml
val g03db : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64,
  priors : RealVector.vector option, regParam : real
} -> StatsDiscrim.qda_fit
```

`g03db args` fits Quadratic Discriminant Analysis ([`StatsDiscrim.fitQda`](../../../stats-multivar/sig/STATS_DISCRIM.md#val-fitqda)).

**Equivalents** NAG [`g03db`](#val-g03db) ([`nag_mv_discrim_qda`](#val-nag_mv_discrim_qda)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03db.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03db.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g03db.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-g03db.priors"></a>`priors` | `RealVector.vector option` |  |
| <a name="fld-g03db.regparam"></a>`regParam` | `real` |  |

### <a name="val-nag_mv_discrim_qda"></a>`nag_mv_discrim_qda`

```sml
val nag_mv_discrim_qda : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64,
  priors : RealVector.vector option, regParam : real
} -> StatsDiscrim.qda_fit
```

`nag_mv_discrim_qda args` fits Quadratic Discriminant Analysis ([`g03db`](#val-g03db)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_discrim_qda.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_discrim_qda.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_mv_discrim_qda.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-nag_mv_discrim_qda.priors"></a>`priors` | `RealVector.vector option` |  |
| <a name="fld-nag_mv_discrim_qda.regparam"></a>`regParam` | `real` |  |

### <a name="val-g03dc"></a>`g03dc`

```sml
val g03dc : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> {
  t2 : real, fStat : real, df1 : real, df2 : real, pValue : real, meanDiff : Tensor.f64, pooledCov : Tensor.f64
}
```

`g03dc args` performs Hotelling's two-sample `T^2` test ([`StatsMultivar.hotellingT2`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-hotellingt2)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03dc.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03dc.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g03dc.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-nag_mv_discrim_hotelling_t2"></a>`nag_mv_discrim_hotelling_t2`

```sml
val nag_mv_discrim_hotelling_t2 : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> {
  t2 : real, fStat : real, df1 : real, df2 : real, pValue : real, meanDiff : Tensor.f64, pooledCov : Tensor.f64
}
```

`nag_mv_discrim_hotelling_t2 args` performs Hotelling's two-sample `T^2` test ([`g03dc`](#val-g03dc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_discrim_hotelling_t2.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_discrim_hotelling_t2.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_mv_discrim_hotelling_t2.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-g03dd"></a>`g03dd`

```sml
val g03dd : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> {
  mStat : real, chiSqStat : real, df : real, pValue : real, fStat : real, fDf1 : real, fDf2 : real, fPValue : real
}
```

`g03dd args` performs Box's M test of covariance homogeneity ([`StatsMultivar.boxM`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-boxm)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03dd.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03dd.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-g03dd.groups"></a>`groups` | `Tensor.i64` |  |

### <a name="val-nag_mv_box_m"></a>`nag_mv_box_m`

```sml
val nag_mv_box_m : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> {
  mStat : real, chiSqStat : real, df : real, pValue : real, fStat : real, fDf1 : real, fDf2 : real, fPValue : real
}
```

`nag_mv_box_m args` performs Box's M test ([`g03dd`](#val-g03dd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_box_m.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_box_m.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-nag_mv_box_m.groups"></a>`groups` | `Tensor.i64` |  |

### <a name="val-g03ea"></a>`g03ea`

```sml
val g03ea : {limits : StatsLimits.t, table : Tensor.f64, nComponents : int option} -> StatsMultivar.ca_result
```

`g03ea args` performs simple two-way Correspondence Analysis ([`StatsMultivar.correspondenceAnalysis`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-correspondenceanalysis)).

**Equivalents** NAG [`g03ea`](#val-g03ea) ([`nag_mv_corresp`](#val-nag_mv_corresp)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03ea.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03ea.table"></a>`table` | `Tensor.f64` |  |
| <a name="fld-g03ea.ncomponents"></a>`nComponents` | `int option` |  |

### <a name="val-nag_mv_corresp"></a>`nag_mv_corresp`

```sml
val nag_mv_corresp : {limits : StatsLimits.t, table : Tensor.f64, nComponents : int option} -> StatsMultivar.ca_result
```

`nag_mv_corresp args` performs Correspondence Analysis ([`g03ea`](#val-g03ea)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_corresp.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_corresp.table"></a>`table` | `Tensor.f64` |  |
| <a name="fld-nag_mv_corresp.ncomponents"></a>`nComponents` | `int option` |  |

### <a name="val-g03eb"></a>`g03eb`

```sml
val g03eb : {limits : StatsLimits.t, categories : Tensor.i64, nComponents : int option} -> StatsMultivar.mca_result
```

`g03eb args` performs Multiple Correspondence Analysis ([`StatsMultivar.multipleCorrespondenceAnalysis`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-multiplecorrespondenceanalysis)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03eb.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03eb.categories"></a>`categories` | `Tensor.i64` |  |
| <a name="fld-g03eb.ncomponents"></a>`nComponents` | `int option` |  |

### <a name="val-nag_mv_mca"></a>`nag_mv_mca`

```sml
val nag_mv_mca : {limits : StatsLimits.t, categories : Tensor.i64, nComponents : int option} -> StatsMultivar.mca_result
```

`nag_mv_mca args` performs Multiple Correspondence Analysis ([`g03eb`](#val-g03eb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_mca.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_mca.categories"></a>`categories` | `Tensor.i64` |  |
| <a name="fld-nag_mv_mca.ncomponents"></a>`nComponents` | `int option` |  |

### <a name="val-g03ec"></a>`g03ec`

```sml
val g03ec : {
  limits : StatsLimits.t, distMatrix : Tensor.f64, linkage : StatsMultivar.linkage
} -> {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}
```

`g03ec args` computes agglomerative hierarchical clustering ([`StatsMultivar.hierarchicalCluster`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-hierarchicalcluster)).

**Equivalents** NAG [`g03ec`](#val-g03ec) ([`nag_mv_hierar_cluster_analysis`](#val-nag_mv_hierar_cluster_analysis)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03ec.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03ec.distmatrix"></a>`distMatrix` | `Tensor.f64` |  |
| <a name="fld-g03ec.linkage"></a>`linkage` | `StatsMultivar.linkage` |  |

### <a name="val-nag_mv_hierar_cluster_analysis"></a>`nag_mv_hierar_cluster_analysis`

```sml
val nag_mv_hierar_cluster_analysis : {
  limits : StatsLimits.t, distMatrix : Tensor.f64, linkage : StatsMultivar.linkage
} -> {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}
```

`nag_mv_hierar_cluster_analysis args` computes hierarchical clustering ([`g03ec`](#val-g03ec)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_hierar_cluster_analysis.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_hierar_cluster_analysis.distmatrix"></a>`distMatrix` | `Tensor.f64` |  |
| <a name="fld-nag_mv_hierar_cluster_analysis.linkage"></a>`linkage` | `StatsMultivar.linkage` |  |

### <a name="val-g03ef"></a>`g03ef`

```sml
val g03ef : {
  limits : StatsLimits.t, data : Tensor.f64, k : int,
  maxIter : int, tol : real, nInit : int, rng : Random.gen
} -> {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}
```

`g03ef args` performs K-Means++ clustering ([`StatsMultivar.kmeans`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-kmeans)).

**Equivalents** NAG [`g03ef`](#val-g03ef) ([`nag_mv_kmeans_cluster_analysis`](#val-nag_mv_kmeans_cluster_analysis)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03ef.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03ef.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-g03ef.k"></a>`k` | `int` |  |
| <a name="fld-g03ef.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g03ef.tol"></a>`tol` | `real` |  |
| <a name="fld-g03ef.ninit"></a>`nInit` | `int` |  |
| <a name="fld-g03ef.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-nag_mv_kmeans_cluster_analysis"></a>`nag_mv_kmeans_cluster_analysis`

```sml
val nag_mv_kmeans_cluster_analysis : {
  limits : StatsLimits.t, data : Tensor.f64, k : int,
  maxIter : int, tol : real, nInit : int, rng : Random.gen
} -> {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}
```

`nag_mv_kmeans_cluster_analysis args` performs K-Means clustering ([`g03ef`](#val-g03ef)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_kmeans_cluster_analysis.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_kmeans_cluster_analysis.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-nag_mv_kmeans_cluster_analysis.k"></a>`k` | `int` |  |
| <a name="fld-nag_mv_kmeans_cluster_analysis.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_mv_kmeans_cluster_analysis.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_mv_kmeans_cluster_analysis.ninit"></a>`nInit` | `int` |  |
| <a name="fld-nag_mv_kmeans_cluster_analysis.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-g03eg"></a>`g03eg`

```sml
val g03eg : {
  limits : StatsLimits.t, data : Tensor.f64, k : int, covType : StatsCluster.cov_type,
  regCovar : real, maxIter : int, tol : real, nInit : int, rng : Random.gen
} -> StatsCluster.gmm_fit * Random.gen
```

`g03eg args` fits a Gaussian Mixture Model ([`StatsCluster.fitGmm`](../../../stats-multivar/sig/STATS_CLUSTER.md#val-fitgmm)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03eg.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03eg.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-g03eg.k"></a>`k` | `int` |  |
| <a name="fld-g03eg.covtype"></a>`covType` | `StatsCluster.cov_type` |  |
| <a name="fld-g03eg.regcovar"></a>`regCovar` | `real` |  |
| <a name="fld-g03eg.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g03eg.tol"></a>`tol` | `real` |  |
| <a name="fld-g03eg.ninit"></a>`nInit` | `int` |  |
| <a name="fld-g03eg.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-nag_mv_gmm_cluster"></a>`nag_mv_gmm_cluster`

```sml
val nag_mv_gmm_cluster : {
  limits : StatsLimits.t, data : Tensor.f64, k : int, covType : StatsCluster.cov_type,
  regCovar : real, maxIter : int, tol : real, nInit : int, rng : Random.gen
} -> StatsCluster.gmm_fit * Random.gen
```

`nag_mv_gmm_cluster args` fits a Gaussian Mixture Model ([`g03eg`](#val-g03eg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_gmm_cluster.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_gmm_cluster.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-nag_mv_gmm_cluster.k"></a>`k` | `int` |  |
| <a name="fld-nag_mv_gmm_cluster.covtype"></a>`covType` | `StatsCluster.cov_type` |  |
| <a name="fld-nag_mv_gmm_cluster.regcovar"></a>`regCovar` | `real` |  |
| <a name="fld-nag_mv_gmm_cluster.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_mv_gmm_cluster.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_mv_gmm_cluster.ninit"></a>`nInit` | `int` |  |
| <a name="fld-nag_mv_gmm_cluster.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-g03fa"></a>`g03fa`

```sml
val g03fa : {
  limits : StatsLimits.t, distMatrix : Tensor.f64, nComponents : int
} -> {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real}
```

`g03fa args` performs classical metric multidimensional scaling ([`StatsMultivar.mdsClassical`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-mdsclassical)).

**Equivalents** NAG [`g03fa`](#val-g03fa) ([`nag_mv_mds`](#val-nag_mv_mds)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03fa.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03fa.distmatrix"></a>`distMatrix` | `Tensor.f64` |  |
| <a name="fld-g03fa.ncomponents"></a>`nComponents` | `int` |  |

### <a name="val-nag_mv_mds"></a>`nag_mv_mds`

```sml
val nag_mv_mds : {
  limits : StatsLimits.t, distMatrix : Tensor.f64, nComponents : int
} -> {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real}
```

`nag_mv_mds args` performs classical metric MDS ([`g03fa`](#val-g03fa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_mds.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_mds.distmatrix"></a>`distMatrix` | `Tensor.f64` |  |
| <a name="fld-nag_mv_mds.ncomponents"></a>`nComponents` | `int` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g03\_sig.sml; do not edit.</sub>
