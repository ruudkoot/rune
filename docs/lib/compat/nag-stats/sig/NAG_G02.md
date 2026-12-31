# signature NAG_G02

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G02**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g02\_sig.sml](../../../../../lib/compat/nag/stats/nag_g02_sig.sml) |

## Synopsis

```sml
signature NAG_G02
structure NagG02 :> NAG_G02
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG02`](../str/NagG02.md) | NAG Mark 31.1 Chapter G02 compatibility facade. | [lib/compat/nag/stats/nag\_g02.sml](../../../../../lib/compat/nag/stats/nag_g02.sml) |

NAG Mark 31.1 Chapter `G02` compatibility facade: nearest correlation
matrices, Pearson/partial/MCD correlation, OLS/GLM/robust/quantile/Ridge/
LARS/PLS/PCR regression, and stepwise/best-subsets selection.

**Equivalents** NAG Mark 31.1 `G02` ([`g02aa`](#val-g02aa), [`g02ab`](#val-g02ab), [`g02aj`](#val-g02aj), [`g02ak`](#val-g02ak),
[`g02ap`](#val-g02ap), [`g02bx`](#val-g02bx), [`g02by`](#val-g02by), [`g02da`](#val-g02da), [`g02ee`](#val-g02ee), [`g02ef`](#val-g02ef), `g02ga`, [`g02ha`](#val-g02ha),
[`g02hl`](#val-g02hl), [`g02ka`](#val-g02ka), [`g02la`](#val-g02la), [`g02ma`](#val-g02ma), [`g02qg`](#val-g02qg)); [`StatsMultivar`](../../../stats-multivar/str/StatsMultivar.md), [`Regression`](../../../stats/str/Regression.md),
[`Glm`](../../../stats/str/Glm.md).

## Interface

<pre>
signature NAG_G02 =
sig
  val <a href="#val-g02aa">g02aa</a> : {<a href="#fld-g02aa.limits">limits</a> : StatsLimits.t, <a href="#fld-g02aa.matrix">matrix</a> : Tensor.f64, <a href="#fld-g02aa.tol">tol</a> : real, <a href="#fld-g02aa.maxiter">maxIter</a> : int} -&gt; StatsMultivar.nearest_corr_result
  val <a href="#val-nag_correg_corrmat_nearest">nag_correg_corrmat_nearest</a> : {<a href="#fld-nag_correg_corrmat_nearest.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_corrmat_nearest.matrix">matrix</a> : Tensor.f64, <a href="#fld-nag_correg_corrmat_nearest.tol">tol</a> : real, <a href="#fld-nag_correg_corrmat_nearest.maxiter">maxIter</a> : int} -&gt; StatsMultivar.nearest_corr_result
  val <a href="#val-g02ab">g02ab</a> : {<a href="#fld-g02ab.limits">limits</a> : StatsLimits.t, <a href="#fld-g02ab.matrix">matrix</a> : Tensor.f64, <a href="#fld-g02ab.weights">weights</a> : Tensor.f64, <a href="#fld-g02ab.tol">tol</a> : real, <a href="#fld-g02ab.maxiter">maxIter</a> : int} -&gt; StatsMultivar.nearest_corr_result
  val <a href="#val-nag_correg_corrmat_nearest_weighted">nag_correg_corrmat_nearest_weighted</a> : {<a href="#fld-nag_correg_corrmat_nearest_weighted.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_corrmat_nearest_weighted.matrix">matrix</a> : Tensor.f64, <a href="#fld-nag_correg_corrmat_nearest_weighted.weights">weights</a> : Tensor.f64, <a href="#fld-nag_correg_corrmat_nearest_weighted.tol">tol</a> : real, <a href="#fld-nag_correg_corrmat_nearest_weighted.maxiter">maxIter</a> : int} -&gt; StatsMultivar.nearest_corr_result
  val <a href="#val-g02aj">g02aj</a> : {
    <a href="#fld-g02aj.limits">limits</a> : StatsLimits.t, <a href="#fld-g02aj.matrix">matrix</a> : Tensor.f64, <a href="#fld-g02aj.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-g02aj.mineigenvalue">minEigenvalue</a> : real, <a href="#fld-g02aj.tol">tol</a> : real, <a href="#fld-g02aj.maxiter">maxIter</a> : int
  } -&gt; StatsMultivar.nearest_corr_result
  val <a href="#val-nag_correg_corrmat_nearest_bounded">nag_correg_corrmat_nearest_bounded</a> : {
    <a href="#fld-nag_correg_corrmat_nearest_bounded.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_corrmat_nearest_bounded.matrix">matrix</a> : Tensor.f64, <a href="#fld-nag_correg_corrmat_nearest_bounded.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-nag_correg_corrmat_nearest_bounded.mineigenvalue">minEigenvalue</a> : real, <a href="#fld-nag_correg_corrmat_nearest_bounded.tol">tol</a> : real, <a href="#fld-nag_correg_corrmat_nearest_bounded.maxiter">maxIter</a> : int
  } -&gt; StatsMultivar.nearest_corr_result
  val <a href="#val-g02ak">g02ak</a> : {
    <a href="#fld-g02ak.limits">limits</a> : StatsLimits.t, <a href="#fld-g02ak.matrix">matrix</a> : Tensor.f64, <a href="#fld-g02ak.rank">rank</a> : int,
    <a href="#fld-g02ak.strictrank">strictRank</a> : bool, <a href="#fld-g02ak.mindiag">minDiag</a> : real, <a href="#fld-g02ak.tol">tol</a> : real, <a href="#fld-g02ak.maxiter">maxIter</a> : int
  } -&gt; StatsMultivar.fixed_rank_corr_result
  val <a href="#val-nag_correg_corrmat_nearest_rank">nag_correg_corrmat_nearest_rank</a> : {
    <a href="#fld-nag_correg_corrmat_nearest_rank.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_corrmat_nearest_rank.matrix">matrix</a> : Tensor.f64, <a href="#fld-nag_correg_corrmat_nearest_rank.rank">rank</a> : int,
    <a href="#fld-nag_correg_corrmat_nearest_rank.strictrank">strictRank</a> : bool, <a href="#fld-nag_correg_corrmat_nearest_rank.mindiag">minDiag</a> : real, <a href="#fld-nag_correg_corrmat_nearest_rank.tol">tol</a> : real, <a href="#fld-nag_correg_corrmat_nearest_rank.maxiter">maxIter</a> : int
  } -&gt; StatsMultivar.fixed_rank_corr_result
  val <a href="#val-g02ap">g02ap</a> : {
    <a href="#fld-g02ap.limits">limits</a> : StatsLimits.t, <a href="#fld-g02ap.matrix">matrix</a> : Tensor.f64, <a href="#fld-g02ap.fixedmask">fixedMask</a> : Tensor.mask,
    <a href="#fld-g02ap.mineigenvalue">minEigenvalue</a> : real, <a href="#fld-g02ap.tol">tol</a> : real, <a href="#fld-g02ap.maxiter">maxIter</a> : int
  } -&gt; StatsMultivar.nearest_corr_result
  val <a href="#val-nag_correg_corrmat_nearest_target">nag_correg_corrmat_nearest_target</a> : {
    <a href="#fld-nag_correg_corrmat_nearest_target.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_corrmat_nearest_target.matrix">matrix</a> : Tensor.f64, <a href="#fld-nag_correg_corrmat_nearest_target.fixedmask">fixedMask</a> : Tensor.mask,
    <a href="#fld-nag_correg_corrmat_nearest_target.mineigenvalue">minEigenvalue</a> : real, <a href="#fld-nag_correg_corrmat_nearest_target.tol">tol</a> : real, <a href="#fld-nag_correg_corrmat_nearest_target.maxiter">maxIter</a> : int
  } -&gt; StatsMultivar.nearest_corr_result
  val <a href="#val-g02bx">g02bx</a> : real vector vector -&gt; RealVector.vector vector
  val <a href="#val-nag_correg_coeffs_pearson">nag_correg_coeffs_pearson</a> : real vector vector -&gt; RealVector.vector vector
  val <a href="#val-g02by">g02by</a> : {<a href="#fld-g02by.limits">limits</a> : StatsLimits.t, <a href="#fld-g02by.data">data</a> : Tensor.f64} -&gt; StatsMultivar.partial_corr_result
  val <a href="#val-nag_correg_coeffs_pearson_partial">nag_correg_coeffs_pearson_partial</a> : {<a href="#fld-nag_correg_coeffs_pearson_partial.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_coeffs_pearson_partial.data">data</a> : Tensor.f64} -&gt; StatsMultivar.partial_corr_result
  val <a href="#val-g02da">g02da</a> : {
    <a href="#fld-g02da.x">x</a> : Tensor.f64, <a href="#fld-g02da.y">y</a> : Tensor.f64, <a href="#fld-g02da.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-g02da.featurenames">featureNames</a> : string vector option, <a href="#fld-g02da.covtype">covType</a> : Regression.cov_type, <a href="#fld-g02da.alpha">alpha</a> : real
  } -&gt; Regression.ols_fit
  val <a href="#val-nag_correg_linregm_fit">nag_correg_linregm_fit</a> : {
    <a href="#fld-nag_correg_linregm_fit.x">x</a> : Tensor.f64, <a href="#fld-nag_correg_linregm_fit.y">y</a> : Tensor.f64, <a href="#fld-nag_correg_linregm_fit.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-nag_correg_linregm_fit.featurenames">featureNames</a> : string vector option, <a href="#fld-nag_correg_linregm_fit.covtype">covType</a> : Regression.cov_type, <a href="#fld-nag_correg_linregm_fit.alpha">alpha</a> : real
  } -&gt; Regression.ols_fit
  val <a href="#val-g02ee">g02ee</a> : {
    <a href="#fld-g02ee.limits">limits</a> : StatsLimits.t, <a href="#fld-g02ee.x">x</a> : Tensor.f64, <a href="#fld-g02ee.y">y</a> : Tensor.f64,
    <a href="#fld-g02ee.direction">direction</a> : StatsMultivar.stepwise_direction, <a href="#fld-g02ee.criterion">criterion</a> : StatsMultivar.subset_criterion, <a href="#fld-g02ee.maxsteps">maxSteps</a> : int option
  } -&gt; StatsMultivar.stepwise_result
  val <a href="#val-nag_correg_linregm_fit_stepwise">nag_correg_linregm_fit_stepwise</a> : {
    <a href="#fld-nag_correg_linregm_fit_stepwise.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_linregm_fit_stepwise.x">x</a> : Tensor.f64, <a href="#fld-nag_correg_linregm_fit_stepwise.y">y</a> : Tensor.f64,
    <a href="#fld-nag_correg_linregm_fit_stepwise.direction">direction</a> : StatsMultivar.stepwise_direction, <a href="#fld-nag_correg_linregm_fit_stepwise.criterion">criterion</a> : StatsMultivar.subset_criterion, <a href="#fld-nag_correg_linregm_fit_stepwise.maxsteps">maxSteps</a> : int option
  } -&gt; StatsMultivar.stepwise_result
  val <a href="#val-g02ef">g02ef</a> : {
    <a href="#fld-g02ef.limits">limits</a> : StatsLimits.t, <a href="#fld-g02ef.x">x</a> : Tensor.f64, <a href="#fld-g02ef.y">y</a> : Tensor.f64,
    <a href="#fld-g02ef.maxsize">maxSize</a> : int option, <a href="#fld-g02ef.criterion">criterion</a> : StatsMultivar.subset_criterion
  } -&gt; StatsMultivar.best_subsets_result
  val <a href="#val-nag_correg_linregs_all">nag_correg_linregs_all</a> : {
    <a href="#fld-nag_correg_linregs_all.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_linregs_all.x">x</a> : Tensor.f64, <a href="#fld-nag_correg_linregs_all.y">y</a> : Tensor.f64,
    <a href="#fld-nag_correg_linregs_all.maxsize">maxSize</a> : int option, <a href="#fld-nag_correg_linregs_all.criterion">criterion</a> : StatsMultivar.subset_criterion
  } -&gt; StatsMultivar.best_subsets_result
  val <a href="#val-g02ha">g02ha</a> : {<a href="#fld-g02ha.norm">norm</a> : Regression.robust_norm, <a href="#fld-g02ha.maxiter">maxIter</a> : int, <a href="#fld-g02ha.tol">tol</a> : real} -&gt; {
    x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
  } -&gt; Regression.robust_fit
  val <a href="#val-nag_correg_robustm_fit">nag_correg_robustm_fit</a> : {<a href="#fld-nag_correg_robustm_fit.norm">norm</a> : Regression.robust_norm, <a href="#fld-nag_correg_robustm_fit.maxiter">maxIter</a> : int, <a href="#fld-nag_correg_robustm_fit.tol">tol</a> : real} -&gt; {
    x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
  } -&gt; Regression.robust_fit
  val <a href="#val-g02hl">g02hl</a> : {
    <a href="#fld-g02hl.limits">limits</a> : StatsLimits.t, <a href="#fld-g02hl.data">data</a> : Tensor.f64, <a href="#fld-g02hl.alpha">alpha</a> : real, <a href="#fld-g02hl.ntrials">nTrials</a> : int, <a href="#fld-g02hl.rng">rng</a> : Random.gen
  } -&gt; StatsMultivar.mcd_result
  val <a href="#val-nag_robust_cov_mcd">nag_robust_cov_mcd</a> : {
    <a href="#fld-nag_robust_cov_mcd.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_robust_cov_mcd.data">data</a> : Tensor.f64, <a href="#fld-nag_robust_cov_mcd.alpha">alpha</a> : real, <a href="#fld-nag_robust_cov_mcd.ntrials">nTrials</a> : int, <a href="#fld-nag_robust_cov_mcd.rng">rng</a> : Random.gen
  } -&gt; StatsMultivar.mcd_result
  val <a href="#val-g02ka">g02ka</a> : {
    <a href="#fld-g02ka.limits">limits</a> : StatsLimits.t, <a href="#fld-g02ka.x">x</a> : Tensor.f64, <a href="#fld-g02ka.y">y</a> : Tensor.f64, <a href="#fld-g02ka.lambda">lambda</a> : real, <a href="#fld-g02ka.fitintercept">fitIntercept</a> : bool
  } -&gt; {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real}
  val <a href="#val-nag_correg_ridge">nag_correg_ridge</a> : {
    <a href="#fld-nag_correg_ridge.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_ridge.x">x</a> : Tensor.f64, <a href="#fld-nag_correg_ridge.y">y</a> : Tensor.f64, <a href="#fld-nag_correg_ridge.lambda">lambda</a> : real, <a href="#fld-nag_correg_ridge.fitintercept">fitIntercept</a> : bool
  } -&gt; {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real}
  val <a href="#val-g02la">g02la</a> : {
    <a href="#fld-g02la.limits">limits</a> : StatsLimits.t, <a href="#fld-g02la.x">x</a> : Tensor.f64, <a href="#fld-g02la.y">y</a> : Tensor.f64,
    <a href="#fld-g02la.ncomponents">nComponents</a> : int, <a href="#fld-g02la.method">method</a> : StatsMultivar.pls_method, <a href="#fld-g02la.scale">scale</a> : bool
  } -&gt; StatsMultivar.pls_result
  val <a href="#val-nag_correg_pls_orth_scores">nag_correg_pls_orth_scores</a> : {
    <a href="#fld-nag_correg_pls_orth_scores.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_pls_orth_scores.x">x</a> : Tensor.f64, <a href="#fld-nag_correg_pls_orth_scores.y">y</a> : Tensor.f64,
    <a href="#fld-nag_correg_pls_orth_scores.ncomponents">nComponents</a> : int, <a href="#fld-nag_correg_pls_orth_scores.method">method</a> : StatsMultivar.pls_method, <a href="#fld-nag_correg_pls_orth_scores.scale">scale</a> : bool
  } -&gt; StatsMultivar.pls_result
  val <a href="#val-g02lb">g02lb</a> : {
    <a href="#fld-g02lb.limits">limits</a> : StatsLimits.t, <a href="#fld-g02lb.x">x</a> : Tensor.f64, <a href="#fld-g02lb.y">y</a> : Tensor.f64, <a href="#fld-g02lb.ncomponents">nComponents</a> : int, <a href="#fld-g02lb.standardize">standardize</a> : bool
  } -&gt; StatsMultivar.pcr_result
  val <a href="#val-nag_correg_pcr">nag_correg_pcr</a> : {
    <a href="#fld-nag_correg_pcr.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_pcr.x">x</a> : Tensor.f64, <a href="#fld-nag_correg_pcr.y">y</a> : Tensor.f64, <a href="#fld-nag_correg_pcr.ncomponents">nComponents</a> : int, <a href="#fld-nag_correg_pcr.standardize">standardize</a> : bool
  } -&gt; StatsMultivar.pcr_result
  val <a href="#val-g02ma">g02ma</a> : {
    <a href="#fld-g02ma.limits">limits</a> : StatsLimits.t, <a href="#fld-g02ma.x">x</a> : Tensor.f64, <a href="#fld-g02ma.y">y</a> : Tensor.f64, <a href="#fld-g02ma.lassomode">lassoMode</a> : bool, <a href="#fld-g02ma.maxsteps">maxSteps</a> : int option
  } -&gt; {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector}
  val <a href="#val-nag_correg_lars">nag_correg_lars</a> : {
    <a href="#fld-nag_correg_lars.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_lars.x">x</a> : Tensor.f64, <a href="#fld-nag_correg_lars.y">y</a> : Tensor.f64, <a href="#fld-nag_correg_lars.lassomode">lassoMode</a> : bool, <a href="#fld-nag_correg_lars.maxsteps">maxSteps</a> : int option
  } -&gt; {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector}
  val <a href="#val-g02qg">g02qg</a> : {<a href="#fld-g02qg.tau">tau</a> : real, <a href="#fld-g02qg.semethod">seMethod</a> : string, <a href="#fld-g02qg.bootstrapreps">bootstrapReps</a> : int, <a href="#fld-g02qg.seed">seed</a> : Word64.word, <a href="#fld-g02qg.alpha">alpha</a> : real} -&gt; {
    x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
  } -&gt; Regression.quantile_fit
  val <a href="#val-nag_correg_quantile_linreg">nag_correg_quantile_linreg</a> : {<a href="#fld-nag_correg_quantile_linreg.tau">tau</a> : real, <a href="#fld-nag_correg_quantile_linreg.semethod">seMethod</a> : string, <a href="#fld-nag_correg_quantile_linreg.bootstrapreps">bootstrapReps</a> : int, <a href="#fld-nag_correg_quantile_linreg.seed">seed</a> : Word64.word, <a href="#fld-nag_correg_quantile_linreg.alpha">alpha</a> : real} -&gt; {
    x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
  } -&gt; Regression.quantile_fit
end
</pre>

### <a name="val-g02aa"></a>`g02aa`

```sml
val g02aa : {limits : StatsLimits.t, matrix : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result
```

`g02aa args` computes the unweighted nearest correlation matrix ([`StatsMultivar.nearestCorrelation`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-nearestcorrelation)).

**Equivalents** NAG [`g02aa`](#val-g02aa) ([`nag_correg_corrmat_nearest`](#val-nag_correg_corrmat_nearest)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02aa.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02aa.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-g02aa.tol"></a>`tol` | `real` |  |
| <a name="fld-g02aa.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_correg_corrmat_nearest"></a>`nag_correg_corrmat_nearest`

```sml
val nag_correg_corrmat_nearest : {limits : StatsLimits.t, matrix : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result
```

`nag_correg_corrmat_nearest args` computes the nearest correlation matrix ([`g02aa`](#val-g02aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_corrmat_nearest.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_corrmat_nearest.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-nag_correg_corrmat_nearest.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_correg_corrmat_nearest.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-g02ab"></a>`g02ab`

```sml
val g02ab : {limits : StatsLimits.t, matrix : Tensor.f64, weights : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result
```

`g02ab args` computes the weighted nearest correlation matrix ([`StatsMultivar.nearestCorrelation`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-nearestcorrelation)).

**Equivalents** NAG [`g02ab`](#val-g02ab) ([`nag_correg_corrmat_nearest_weighted`](#val-nag_correg_corrmat_nearest_weighted)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02ab.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02ab.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-g02ab.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-g02ab.tol"></a>`tol` | `real` |  |
| <a name="fld-g02ab.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_correg_corrmat_nearest_weighted"></a>`nag_correg_corrmat_nearest_weighted`

```sml
val nag_correg_corrmat_nearest_weighted : {limits : StatsLimits.t, matrix : Tensor.f64, weights : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result
```

`nag_correg_corrmat_nearest_weighted args` computes the weighted nearest correlation matrix ([`g02ab`](#val-g02ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_corrmat_nearest_weighted.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_corrmat_nearest_weighted.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-nag_correg_corrmat_nearest_weighted.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-nag_correg_corrmat_nearest_weighted.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_correg_corrmat_nearest_weighted.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-g02aj"></a>`g02aj`

```sml
val g02aj : {
  limits : StatsLimits.t, matrix : Tensor.f64, weights : Tensor.f64 option,
  minEigenvalue : real, tol : real, maxIter : int
} -> StatsMultivar.nearest_corr_result
```

`g02aj args` computes the nearest correlation matrix with minimum eigenvalue bound ([`StatsMultivar.nearestCorrelation`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-nearestcorrelation)).

**Equivalents** NAG [`g02aj`](#val-g02aj) ([`nag_correg_corrmat_nearest_bounded`](#val-nag_correg_corrmat_nearest_bounded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02aj.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02aj.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-g02aj.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-g02aj.mineigenvalue"></a>`minEigenvalue` | `real` |  |
| <a name="fld-g02aj.tol"></a>`tol` | `real` |  |
| <a name="fld-g02aj.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_correg_corrmat_nearest_bounded"></a>`nag_correg_corrmat_nearest_bounded`

```sml
val nag_correg_corrmat_nearest_bounded : {
  limits : StatsLimits.t, matrix : Tensor.f64, weights : Tensor.f64 option,
  minEigenvalue : real, tol : real, maxIter : int
} -> StatsMultivar.nearest_corr_result
```

`nag_correg_corrmat_nearest_bounded args` computes the eigenvalue-bounded nearest correlation matrix ([`g02aj`](#val-g02aj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_corrmat_nearest_bounded.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_corrmat_nearest_bounded.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-nag_correg_corrmat_nearest_bounded.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-nag_correg_corrmat_nearest_bounded.mineigenvalue"></a>`minEigenvalue` | `real` |  |
| <a name="fld-nag_correg_corrmat_nearest_bounded.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_correg_corrmat_nearest_bounded.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-g02ak"></a>`g02ak`

```sml
val g02ak : {
  limits : StatsLimits.t, matrix : Tensor.f64, rank : int,
  strictRank : bool, minDiag : real, tol : real, maxIter : int
} -> StatsMultivar.fixed_rank_corr_result
```

`g02ak args` computes the fixed-rank or factor-structure nearest correlation matrix ([`StatsMultivar.nearestCorrelationFixedRank`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-nearestcorrelationfixedrank)).

**Equivalents** NAG [`g02ak`](#val-g02ak) ([`nag_correg_corrmat_nearest_rank`](#val-nag_correg_corrmat_nearest_rank)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02ak.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02ak.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-g02ak.rank"></a>`rank` | `int` |  |
| <a name="fld-g02ak.strictrank"></a>`strictRank` | `bool` |  |
| <a name="fld-g02ak.mindiag"></a>`minDiag` | `real` |  |
| <a name="fld-g02ak.tol"></a>`tol` | `real` |  |
| <a name="fld-g02ak.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_correg_corrmat_nearest_rank"></a>`nag_correg_corrmat_nearest_rank`

```sml
val nag_correg_corrmat_nearest_rank : {
  limits : StatsLimits.t, matrix : Tensor.f64, rank : int,
  strictRank : bool, minDiag : real, tol : real, maxIter : int
} -> StatsMultivar.fixed_rank_corr_result
```

`nag_correg_corrmat_nearest_rank args` computes the fixed-rank nearest correlation matrix ([`g02ak`](#val-g02ak)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_corrmat_nearest_rank.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_corrmat_nearest_rank.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-nag_correg_corrmat_nearest_rank.rank"></a>`rank` | `int` |  |
| <a name="fld-nag_correg_corrmat_nearest_rank.strictrank"></a>`strictRank` | `bool` |  |
| <a name="fld-nag_correg_corrmat_nearest_rank.mindiag"></a>`minDiag` | `real` |  |
| <a name="fld-nag_correg_corrmat_nearest_rank.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_correg_corrmat_nearest_rank.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-g02ap"></a>`g02ap`

```sml
val g02ap : {
  limits : StatsLimits.t, matrix : Tensor.f64, fixedMask : Tensor.mask,
  minEigenvalue : real, tol : real, maxIter : int
} -> StatsMultivar.nearest_corr_result
```

`g02ap args` computes the nearest correlation matrix fixing masked target entries ([`StatsMultivar.nearestCorrelationTarget`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-nearestcorrelationtarget)).

**Equivalents** NAG [`g02ap`](#val-g02ap) ([`nag_correg_corrmat_nearest_target`](#val-nag_correg_corrmat_nearest_target)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02ap.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02ap.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-g02ap.fixedmask"></a>`fixedMask` | `Tensor.mask` |  |
| <a name="fld-g02ap.mineigenvalue"></a>`minEigenvalue` | `real` |  |
| <a name="fld-g02ap.tol"></a>`tol` | `real` |  |
| <a name="fld-g02ap.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_correg_corrmat_nearest_target"></a>`nag_correg_corrmat_nearest_target`

```sml
val nag_correg_corrmat_nearest_target : {
  limits : StatsLimits.t, matrix : Tensor.f64, fixedMask : Tensor.mask,
  minEigenvalue : real, tol : real, maxIter : int
} -> StatsMultivar.nearest_corr_result
```

`nag_correg_corrmat_nearest_target args` computes the fixed-target nearest correlation matrix ([`g02ap`](#val-g02ap)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_corrmat_nearest_target.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_corrmat_nearest_target.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-nag_correg_corrmat_nearest_target.fixedmask"></a>`fixedMask` | `Tensor.mask` |  |
| <a name="fld-nag_correg_corrmat_nearest_target.mineigenvalue"></a>`minEigenvalue` | `real` |  |
| <a name="fld-nag_correg_corrmat_nearest_target.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_correg_corrmat_nearest_target.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-g02bx"></a>`g02bx`

```sml
val g02bx : real vector vector -> RealVector.vector vector
```

`g02bx series` computes the sample Pearson correlation matrix ([`Stats.corMatrix`](../../../stats-core/sig/STATS_DESC.md#val-cormatrix)).

**Equivalents** NAG [`g02bx`](#val-g02bx) ([`nag_correg_coeffs_pearson`](#val-nag_correg_coeffs_pearson)).

### <a name="val-nag_correg_coeffs_pearson"></a>`nag_correg_coeffs_pearson`

```sml
val nag_correg_coeffs_pearson : real vector vector -> RealVector.vector vector
```

`nag_correg_coeffs_pearson series` computes the sample Pearson correlation matrix ([`g02bx`](#val-g02bx)).

### <a name="val-g02by"></a>`g02by`

```sml
val g02by : {limits : StatsLimits.t, data : Tensor.f64} -> StatsMultivar.partial_corr_result
```

`g02by args` computes the partial correlation matrix and significance tests ([`StatsMultivar.partialCorrelation`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-partialcorrelation)).

**Equivalents** NAG [`g02by`](#val-g02by) ([`nag_correg_coeffs_pearson_partial`](#val-nag_correg_coeffs_pearson_partial)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02by.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02by.data"></a>`data` | `Tensor.f64` |  |

### <a name="val-nag_correg_coeffs_pearson_partial"></a>`nag_correg_coeffs_pearson_partial`

```sml
val nag_correg_coeffs_pearson_partial : {limits : StatsLimits.t, data : Tensor.f64} -> StatsMultivar.partial_corr_result
```

`nag_correg_coeffs_pearson_partial args` computes the partial correlation matrix ([`g02by`](#val-g02by)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_coeffs_pearson_partial.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_coeffs_pearson_partial.data"></a>`data` | `Tensor.f64` |  |

### <a name="val-g02da"></a>`g02da`

```sml
val g02da : {
  x : Tensor.f64, y : Tensor.f64, weights : Tensor.f64 option,
  featureNames : string vector option, covType : Regression.cov_type, alpha : real
} -> Regression.ols_fit
```

`g02da args` fits ordinary or weighted least-squares linear regression ([`Regression.fitOls`](../../../stats/sig/REGRESSION.md#val-fitols)).

**Equivalents** NAG [`g02da`](#val-g02da) ([`nag_correg_linregm_fit`](#val-nag_correg_linregm_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02da.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g02da.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-g02da.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-g02da.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-g02da.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-g02da.alpha"></a>`alpha` | `real` |  |

### <a name="val-nag_correg_linregm_fit"></a>`nag_correg_linregm_fit`

```sml
val nag_correg_linregm_fit : {
  x : Tensor.f64, y : Tensor.f64, weights : Tensor.f64 option,
  featureNames : string vector option, covType : Regression.cov_type, alpha : real
} -> Regression.ols_fit
```

`nag_correg_linregm_fit args` fits linear regression ([`g02da`](#val-g02da)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_linregm_fit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_correg_linregm_fit.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nag_correg_linregm_fit.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-nag_correg_linregm_fit.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-nag_correg_linregm_fit.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-nag_correg_linregm_fit.alpha"></a>`alpha` | `real` |  |

### <a name="val-g02ee"></a>`g02ee`

```sml
val g02ee : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
  direction : StatsMultivar.stepwise_direction, criterion : StatsMultivar.subset_criterion, maxSteps : int option
} -> StatsMultivar.stepwise_result
```

`g02ee args` runs forward, backward, or bidirectional stepwise regression ([`StatsMultivar.stepwiseRegression`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-stepwiseregression)).

**Equivalents** NAG [`g02ee`](#val-g02ee) ([`nag_correg_linregm_fit_stepwise`](#val-nag_correg_linregm_fit_stepwise)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02ee.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02ee.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g02ee.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-g02ee.direction"></a>`direction` | `StatsMultivar.stepwise_direction` |  |
| <a name="fld-g02ee.criterion"></a>`criterion` | `StatsMultivar.subset_criterion` |  |
| <a name="fld-g02ee.maxsteps"></a>`maxSteps` | `int option` |  |

### <a name="val-nag_correg_linregm_fit_stepwise"></a>`nag_correg_linregm_fit_stepwise`

```sml
val nag_correg_linregm_fit_stepwise : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
  direction : StatsMultivar.stepwise_direction, criterion : StatsMultivar.subset_criterion, maxSteps : int option
} -> StatsMultivar.stepwise_result
```

`nag_correg_linregm_fit_stepwise args` runs stepwise regression ([`g02ee`](#val-g02ee)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_linregm_fit_stepwise.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_linregm_fit_stepwise.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_correg_linregm_fit_stepwise.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nag_correg_linregm_fit_stepwise.direction"></a>`direction` | `StatsMultivar.stepwise_direction` |  |
| <a name="fld-nag_correg_linregm_fit_stepwise.criterion"></a>`criterion` | `StatsMultivar.subset_criterion` |  |
| <a name="fld-nag_correg_linregm_fit_stepwise.maxsteps"></a>`maxSteps` | `int option` |  |

### <a name="val-g02ef"></a>`g02ef`

```sml
val g02ef : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
  maxSize : int option, criterion : StatsMultivar.subset_criterion
} -> StatsMultivar.best_subsets_result
```

`g02ef args` finds globally optimal regression subsets via Furnival-Wilson leaps-and-bounds ([`StatsMultivar.bestSubsets`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-bestsubsets)).

**Equivalents** NAG [`g02ef`](#val-g02ef) ([`nag_correg_linregs_all`](#val-nag_correg_linregs_all)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02ef.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02ef.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g02ef.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-g02ef.maxsize"></a>`maxSize` | `int option` |  |
| <a name="fld-g02ef.criterion"></a>`criterion` | `StatsMultivar.subset_criterion` |  |

### <a name="val-nag_correg_linregs_all"></a>`nag_correg_linregs_all`

```sml
val nag_correg_linregs_all : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
  maxSize : int option, criterion : StatsMultivar.subset_criterion
} -> StatsMultivar.best_subsets_result
```

`nag_correg_linregs_all args` finds globally optimal regression subsets ([`g02ef`](#val-g02ef)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_linregs_all.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_linregs_all.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_correg_linregs_all.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nag_correg_linregs_all.maxsize"></a>`maxSize` | `int option` |  |
| <a name="fld-nag_correg_linregs_all.criterion"></a>`criterion` | `StatsMultivar.subset_criterion` |  |

### <a name="val-g02ha"></a>`g02ha`

```sml
val g02ha : {norm : Regression.robust_norm, maxIter : int, tol : real} -> {
  x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
} -> Regression.robust_fit
```

`g02ha cfg data` fits robust M-estimation regression ([`Regression.fitRobustM`](../../../stats/sig/REGRESSION.md#val-fitrobustm)).

**Equivalents** NAG [`g02ha`](#val-g02ha) ([`nag_correg_robustm_fit`](#val-nag_correg_robustm_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02ha.norm"></a>`norm` | `Regression.robust_norm` |  |
| <a name="fld-g02ha.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g02ha.tol"></a>`tol` | `real` |  |

### <a name="val-nag_correg_robustm_fit"></a>`nag_correg_robustm_fit`

```sml
val nag_correg_robustm_fit : {norm : Regression.robust_norm, maxIter : int, tol : real} -> {
  x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
} -> Regression.robust_fit
```

`nag_correg_robustm_fit cfg data` fits robust M-estimation regression ([`g02ha`](#val-g02ha)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_robustm_fit.norm"></a>`norm` | `Regression.robust_norm` |  |
| <a name="fld-nag_correg_robustm_fit.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_correg_robustm_fit.tol"></a>`tol` | `real` |  |

### <a name="val-g02hl"></a>`g02hl`

```sml
val g02hl : {
  limits : StatsLimits.t, data : Tensor.f64, alpha : real, nTrials : int, rng : Random.gen
} -> StatsMultivar.mcd_result
```

`g02hl args` computes Fast-MCD robust location, covariance, and correlation ([`StatsMultivar.mcdRobustCov`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-mcdrobustcov)).

**Equivalents** NAG [`g02hl`](#val-g02hl) ([`nag_robust_cov_mcd`](#val-nag_robust_cov_mcd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02hl.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02hl.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-g02hl.alpha"></a>`alpha` | `real` |  |
| <a name="fld-g02hl.ntrials"></a>`nTrials` | `int` |  |
| <a name="fld-g02hl.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-nag_robust_cov_mcd"></a>`nag_robust_cov_mcd`

```sml
val nag_robust_cov_mcd : {
  limits : StatsLimits.t, data : Tensor.f64, alpha : real, nTrials : int, rng : Random.gen
} -> StatsMultivar.mcd_result
```

`nag_robust_cov_mcd args` computes Fast-MCD robust covariance ([`g02hl`](#val-g02hl)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_robust_cov_mcd.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_robust_cov_mcd.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-nag_robust_cov_mcd.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_robust_cov_mcd.ntrials"></a>`nTrials` | `int` |  |
| <a name="fld-nag_robust_cov_mcd.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-g02ka"></a>`g02ka`

```sml
val g02ka : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, lambda : real, fitIntercept : bool
} -> {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real}
```

`g02ka args` fits SVD Ridge regression ([`StatsMultivar.ridgeFit`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-ridgefit)).

**Equivalents** NAG [`g02ka`](#val-g02ka) ([`nag_correg_ridge`](#val-nag_correg_ridge)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02ka.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02ka.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g02ka.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-g02ka.lambda"></a>`lambda` | `real` |  |
| <a name="fld-g02ka.fitintercept"></a>`fitIntercept` | `bool` |  |

### <a name="val-nag_correg_ridge"></a>`nag_correg_ridge`

```sml
val nag_correg_ridge : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, lambda : real, fitIntercept : bool
} -> {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real}
```

`nag_correg_ridge args` fits Ridge regression ([`g02ka`](#val-g02ka)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_ridge.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_ridge.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_correg_ridge.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nag_correg_ridge.lambda"></a>`lambda` | `real` |  |
| <a name="fld-nag_correg_ridge.fitintercept"></a>`fitIntercept` | `bool` |  |

### <a name="val-g02la"></a>`g02la`

```sml
val g02la : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
  nComponents : int, method : StatsMultivar.pls_method, scale : bool
} -> StatsMultivar.pls_result
```

`g02la args` fits NIPALS or SIMPLS Partial Least Squares regression ([`StatsMultivar.plsFit`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-plsfit)).

**Equivalents** NAG [`g02la`](#val-g02la) ([`nag_correg_pls_orth_scores`](#val-nag_correg_pls_orth_scores)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02la.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02la.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g02la.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-g02la.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-g02la.method"></a>`method` | `StatsMultivar.pls_method` |  |
| <a name="fld-g02la.scale"></a>`scale` | `bool` |  |

### <a name="val-nag_correg_pls_orth_scores"></a>`nag_correg_pls_orth_scores`

```sml
val nag_correg_pls_orth_scores : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
  nComponents : int, method : StatsMultivar.pls_method, scale : bool
} -> StatsMultivar.pls_result
```

`nag_correg_pls_orth_scores args` fits PLS regression ([`g02la`](#val-g02la)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_pls_orth_scores.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_pls_orth_scores.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_correg_pls_orth_scores.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nag_correg_pls_orth_scores.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-nag_correg_pls_orth_scores.method"></a>`method` | `StatsMultivar.pls_method` |  |
| <a name="fld-nag_correg_pls_orth_scores.scale"></a>`scale` | `bool` |  |

### <a name="val-g02lb"></a>`g02lb`

```sml
val g02lb : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, nComponents : int, standardize : bool
} -> StatsMultivar.pcr_result
```

`g02lb args` fits Principal Component Regression ([`StatsMultivar.pcrFit`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-pcrfit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02lb.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02lb.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g02lb.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-g02lb.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-g02lb.standardize"></a>`standardize` | `bool` |  |

### <a name="val-nag_correg_pcr"></a>`nag_correg_pcr`

```sml
val nag_correg_pcr : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, nComponents : int, standardize : bool
} -> StatsMultivar.pcr_result
```

`nag_correg_pcr args` fits Principal Component Regression ([`g02lb`](#val-g02lb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_pcr.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_pcr.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_correg_pcr.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nag_correg_pcr.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-nag_correg_pcr.standardize"></a>`standardize` | `bool` |  |

### <a name="val-g02ma"></a>`g02ma`

```sml
val g02ma : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, lassoMode : bool, maxSteps : int option
} -> {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector}
```

`g02ma args` computes the LARS / LASSO piecewise-linear path ([`StatsMultivar.larsPath`](../../../stats-multivar/sig/STATS_MULTIVAR.md#val-larspath)).

**Equivalents** NAG [`g02ma`](#val-g02ma) ([`nag_correg_lars`](#val-nag_correg_lars)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02ma.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02ma.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g02ma.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-g02ma.lassomode"></a>`lassoMode` | `bool` |  |
| <a name="fld-g02ma.maxsteps"></a>`maxSteps` | `int option` |  |

### <a name="val-nag_correg_lars"></a>`nag_correg_lars`

```sml
val nag_correg_lars : {
  limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, lassoMode : bool, maxSteps : int option
} -> {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector}
```

`nag_correg_lars args` computes the LARS / LASSO regularization path ([`g02ma`](#val-g02ma)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_lars.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_lars.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_correg_lars.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nag_correg_lars.lassomode"></a>`lassoMode` | `bool` |  |
| <a name="fld-nag_correg_lars.maxsteps"></a>`maxSteps` | `int option` |  |

### <a name="val-g02qg"></a>`g02qg`

```sml
val g02qg : {tau : real, seMethod : string, bootstrapReps : int, seed : Word64.word, alpha : real} -> {
  x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
} -> Regression.quantile_fit
```

`g02qg cfg data` fits linear quantile regression ([`Regression.fitQuantile`](../../../stats/sig/REGRESSION.md#val-fitquantile)).

**Equivalents** NAG [`g02qg`](#val-g02qg) ([`nag_correg_quantile_linreg`](#val-nag_correg_quantile_linreg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02qg.tau"></a>`tau` | `real` |  |
| <a name="fld-g02qg.semethod"></a>`seMethod` | `string` |  |
| <a name="fld-g02qg.bootstrapreps"></a>`bootstrapReps` | `int` |  |
| <a name="fld-g02qg.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-g02qg.alpha"></a>`alpha` | `real` |  |

### <a name="val-nag_correg_quantile_linreg"></a>`nag_correg_quantile_linreg`

```sml
val nag_correg_quantile_linreg : {tau : real, seMethod : string, bootstrapReps : int, seed : Word64.word, alpha : real} -> {
  x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
} -> Regression.quantile_fit
```

`nag_correg_quantile_linreg cfg data` fits linear quantile regression ([`g02qg`](#val-g02qg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_quantile_linreg.tau"></a>`tau` | `real` |  |
| <a name="fld-nag_correg_quantile_linreg.semethod"></a>`seMethod` | `string` |  |
| <a name="fld-nag_correg_quantile_linreg.bootstrapreps"></a>`bootstrapReps` | `int` |  |
| <a name="fld-nag_correg_quantile_linreg.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-nag_correg_quantile_linreg.alpha"></a>`alpha` | `real` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g02\_sig.sml; do not edit.</sub>
