# signature STATS_MULTIVAR

[Multivariate Statistics Core](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_MULTIVAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/stats/multivar/stats\_multivar\_sig.sml](../../../../lib/stats/multivar/stats_multivar_sig.sml) |

## Synopsis

```sml
signature STATS_MULTIVAR
structure StatsMultivar :> STATS_MULTIVAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsMultivar`](../str/StatsMultivar.md) | Shared pure Standard ML '97 classical multivariate statistics and regularized linear modeling core (docs/plans/math/nag.md, P0.M5). | [lib/stats/multivar/stats\_multivar.sml](../../../../lib/stats/multivar/stats_multivar.sml) |

Shared pure-SML classical multivariate statistics and regularized linear
modeling core (`lib/stats/multivar`).

Consumed by both `lib/stats` and `lib/ml` so PCA, Factor Analysis + factor
rotations, Canonical Correlation Analysis, MDS, Procrustes, LDA/QDA,
K-Means / Hierarchical / GMM clustering, Nearest Correlation Matrix, and
Ridge / Lasso / LARS / ElasticNet share one zero-duplication kernel suite
under [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) and [`StatsLimits.t`](../../stats-core/sig/STATS_LIMITS.md#type-t).

**Equivalents** NAG Mark 31.1 `G02` (`g02aa`..`g02ap`, `g02ka`, `g02ma`),
`G03` (`g03aa`..`g03ga`); R `stats` (`prcomp`, `factanal`, `cancor`,
`cmdscale`, [`kmeans`](#val-kmeans), `hclust`), `MASS` (`lda`, `qda`), `glmnet`, `lars`;
scikit-learn `decomposition`, `cluster`, `discriminant_analysis`, `linear_model`.

## Contents

[Principal Component Analysis &amp; Factor Analysis (\`G03\`)](#principal-component-analysis--factor-analysis-g03) &middot;
[Canonical Correlation, MDS, Procrustes &amp; Discriminant Analysis](#canonical-correlation-mds-procrustes--discriminant-analysis) &middot;
[Nearest Correlation Matrix (\`G02\`)](#nearest-correlation-matrix-g02) &middot;
[Clustering, Discriminant Analysis &amp; Regularized Linear Models](#clustering-discriminant-analysis--regularized-linear-models) &middot;
[Extended Nearest Correlation Matrix (\`G02AK\`, \`G02AP\`)](#extended-nearest-correlation-matrix-g02ak-g02ap) &middot;
[Partial Correlation &amp; Fast-MCD Robust Covariance (\`G02\`)](#partial-correlation--fast-mcd-robust-covariance-g02) &middot;
[MANOVA, Hotelling T^2 &amp; Box's M (\`G03\`)](#manova-hotelling-t2--boxs-m-g03) &middot;
[Correspondence Analysis (\`G03\`)](#correspondence-analysis-g03) &middot;
[Partial Least Squares (PLS) &amp; Principal Component Regression (PCR) (\`G02\`)](#partial-least-squares-pls--principal-component-regression-pcr-g02) &middot;
[Furnival-Wilson Best-Subsets &amp; Stepwise Regression (\`G02\`)](#furnival-wilson-best-subsets--stepwise-regression-g02)

## Interface

<pre>
signature STATS_MULTIVAR =
sig
  datatype <a href="#type-rotation">rotation</a> =
      <a href="#con-norotation">NoRotation</a>
    | <a href="#con-varimax">Varimax</a>
    | <a href="#con-quartimax">Quartimax</a>
    | <a href="#con-equamax">Equamax</a>
    | <a href="#con-promax">Promax</a> of real
    | <a href="#con-oblimin">Oblimin</a> of real
  type <a href="#type-pca_result">pca_result</a> = {
    <a href="#fld-pca_result.mean">mean</a> : Tensor.f64,
    <a href="#fld-pca_result.components">components</a> : Tensor.f64,
    <a href="#fld-pca_result.explainedvariance">explainedVariance</a> : Tensor.f64,
    <a href="#fld-pca_result.explainedvarianceratio">explainedVarianceRatio</a> : Tensor.f64,
    <a href="#fld-pca_result.singularvalues">singularValues</a> : Tensor.f64,
    <a href="#fld-pca_result.scores">scores</a> : Tensor.f64
  }
  type <a href="#type-factor_result">factor_result</a> = {
    <a href="#fld-factor_result.loadings">loadings</a> : Tensor.f64,
    <a href="#fld-factor_result.uniquenesses">uniquenesses</a> : Tensor.f64,
    <a href="#fld-factor_result.rotationmatrix">rotationMatrix</a> : Tensor.f64,
    <a href="#fld-factor_result.factorcorr">factorCorr</a> : Tensor.f64,
    <a href="#fld-factor_result.loglik">logLik</a> : real,
    <a href="#fld-factor_result.chisqstat">chiSqStat</a> : real,
    <a href="#fld-factor_result.df">df</a> : int,
    <a href="#fld-factor_result.converged">converged</a> : bool
  }
  val <a href="#val-pca">pca</a> : {
    <a href="#fld-pca.limits">limits</a> : StatsLimits.t,
    <a href="#fld-pca.data">data</a> : Tensor.f64,
    <a href="#fld-pca.ncomponents">nComponents</a> : int option,
    <a href="#fld-pca.standardize">standardize</a> : bool
  } -&gt; pca_result
  val <a href="#val-factoranalysis">factorAnalysis</a> : {
    <a href="#fld-factoranalysis.limits">limits</a> : StatsLimits.t,
    <a href="#fld-factoranalysis.data">data</a> : Tensor.f64,
    <a href="#fld-factoranalysis.nfactors">nFactors</a> : int,
    <a href="#fld-factoranalysis.rotation">rotation</a> : rotation,
    <a href="#fld-factoranalysis.maxiter">maxIter</a> : int,
    <a href="#fld-factoranalysis.tol">tol</a> : real
  } -&gt; factor_result
  val <a href="#val-rotateloadings">rotateLoadings</a> : {
    <a href="#fld-rotateloadings.loadings">loadings</a> : Tensor.f64,
    <a href="#fld-rotateloadings.rotation">rotation</a> : rotation,
    <a href="#fld-rotateloadings.kaisernormalize">kaiserNormalize</a> : bool,
    <a href="#fld-rotateloadings.maxiter">maxIter</a> : int,
    <a href="#fld-rotateloadings.tol">tol</a> : real
  } -&gt; {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool}
  type <a href="#type-cca_result">cca_result</a> = {
    <a href="#fld-cca_result.correlations">correlations</a> : Tensor.f64,
    <a href="#fld-cca_result.xweights">xWeights</a> : Tensor.f64,
    <a href="#fld-cca_result.yweights">yWeights</a> : Tensor.f64,
    <a href="#fld-cca_result.xscores">xScores</a> : Tensor.f64,
    <a href="#fld-cca_result.yscores">yScores</a> : Tensor.f64,
    <a href="#fld-cca_result.wilkslambda">wilksLambda</a> : Tensor.f64,
    <a href="#fld-cca_result.pvalues">pValues</a> : Tensor.f64
  }
  val <a href="#val-cca">cca</a> : {<a href="#fld-cca.limits">limits</a> : StatsLimits.t, <a href="#fld-cca.x">x</a> : Tensor.f64, <a href="#fld-cca.y">y</a> : Tensor.f64} -&gt; cca_result
  val <a href="#val-mdsclassical">mdsClassical</a> : {
    <a href="#fld-mdsclassical.limits">limits</a> : StatsLimits.t,
    <a href="#fld-mdsclassical.distmatrix">distMatrix</a> : Tensor.f64,
    <a href="#fld-mdsclassical.ncomponents">nComponents</a> : int
  } -&gt; {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real}
  val <a href="#val-procrustes">procrustes</a> : {
    <a href="#fld-procrustes.target">target</a> : Tensor.f64,
    <a href="#fld-procrustes.source">source</a> : Tensor.f64,
    <a href="#fld-procrustes.allowscaling">allowScaling</a> : bool,
    <a href="#fld-procrustes.allowreflection">allowReflection</a> : bool
  } -&gt; {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real}
  type <a href="#type-nearest_corr_result">nearest_corr_result</a> = {
    <a href="#fld-nearest_corr_result.matrix">matrix</a> : Tensor.f64,
    <a href="#fld-nearest_corr_result.froberror">frobError</a> : real,
    <a href="#fld-nearest_corr_result.iterations">iterations</a> : int,
    <a href="#fld-nearest_corr_result.converged">converged</a> : bool
  }
  val <a href="#val-nearestcorrelation">nearestCorrelation</a> : {
    <a href="#fld-nearestcorrelation.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nearestcorrelation.matrix">matrix</a> : Tensor.f64,
    <a href="#fld-nearestcorrelation.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-nearestcorrelation.mineigenvalue">minEigenvalue</a> : real,
    <a href="#fld-nearestcorrelation.tol">tol</a> : real,
    <a href="#fld-nearestcorrelation.maxiter">maxIter</a> : int
  } -&gt; nearest_corr_result
  datatype <a href="#type-linkage">linkage</a> = <a href="#con-single">Single</a> | <a href="#con-complete">Complete</a> | <a href="#con-average">Average</a> | <a href="#con-ward">Ward</a> | <a href="#con-centroid">Centroid</a> | <a href="#con-median">Median</a>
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
    <a href="#fld-hierarchicalcluster.linkage">linkage</a> : linkage
  } -&gt; {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}
  val <a href="#val-larspath">larsPath</a> : {
    <a href="#fld-larspath.limits">limits</a> : StatsLimits.t,
    <a href="#fld-larspath.x">x</a> : Tensor.f64,
    <a href="#fld-larspath.y">y</a> : Tensor.f64,
    <a href="#fld-larspath.lassomode">lassoMode</a> : bool,
    <a href="#fld-larspath.maxsteps">maxSteps</a> : int option
  } -&gt; {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector}
  val <a href="#val-ridgefit">ridgeFit</a> : {
    <a href="#fld-ridgefit.limits">limits</a> : StatsLimits.t,
    <a href="#fld-ridgefit.x">x</a> : Tensor.f64,
    <a href="#fld-ridgefit.y">y</a> : Tensor.f64,
    <a href="#fld-ridgefit.lambda">lambda</a> : real,
    <a href="#fld-ridgefit.fitintercept">fitIntercept</a> : bool
  } -&gt; {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real}
  type <a href="#type-fixed_rank_corr_result">fixed_rank_corr_result</a> = {
    <a href="#fld-fixed_rank_corr_result.matrix">matrix</a> : Tensor.f64,
    <a href="#fld-fixed_rank_corr_result.factors">factors</a> : Tensor.f64,
    <a href="#fld-fixed_rank_corr_result.froberror">frobError</a> : real,
    <a href="#fld-fixed_rank_corr_result.iterations">iterations</a> : int,
    <a href="#fld-fixed_rank_corr_result.converged">converged</a> : bool
  }
  val <a href="#val-nearestcorrelationfixedrank">nearestCorrelationFixedRank</a> : {
    <a href="#fld-nearestcorrelationfixedrank.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nearestcorrelationfixedrank.matrix">matrix</a> : Tensor.f64,
    <a href="#fld-nearestcorrelationfixedrank.rank">rank</a> : int,
    <a href="#fld-nearestcorrelationfixedrank.strictrank">strictRank</a> : bool,
    <a href="#fld-nearestcorrelationfixedrank.mindiag">minDiag</a> : real,
    <a href="#fld-nearestcorrelationfixedrank.tol">tol</a> : real,
    <a href="#fld-nearestcorrelationfixedrank.maxiter">maxIter</a> : int
  } -&gt; fixed_rank_corr_result
  val <a href="#val-nearestcorrelationtarget">nearestCorrelationTarget</a> : {
    <a href="#fld-nearestcorrelationtarget.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nearestcorrelationtarget.matrix">matrix</a> : Tensor.f64,
    <a href="#fld-nearestcorrelationtarget.fixedmask">fixedMask</a> : Tensor.mask,
    <a href="#fld-nearestcorrelationtarget.mineigenvalue">minEigenvalue</a> : real,
    <a href="#fld-nearestcorrelationtarget.tol">tol</a> : real,
    <a href="#fld-nearestcorrelationtarget.maxiter">maxIter</a> : int
  } -&gt; nearest_corr_result
  type <a href="#type-partial_corr_result">partial_corr_result</a> = {
    <a href="#fld-partial_corr_result.partialcorr">partialCorr</a> : Tensor.f64,
    <a href="#fld-partial_corr_result.tstats">tStats</a> : Tensor.f64,
    <a href="#fld-partial_corr_result.pvalues">pValues</a> : Tensor.f64,
    <a href="#fld-partial_corr_result.df">df</a> : int
  }
  val <a href="#val-partialcorrelation">partialCorrelation</a> : {<a href="#fld-partialcorrelation.limits">limits</a> : StatsLimits.t, <a href="#fld-partialcorrelation.data">data</a> : Tensor.f64} -&gt; partial_corr_result
  val <a href="#val-partialcorrpair">partialCorrPair</a> : {
    <a href="#fld-partialcorrpair.limits">limits</a> : StatsLimits.t,
    <a href="#fld-partialcorrpair.x">x</a> : Tensor.f64,
    <a href="#fld-partialcorrpair.y">y</a> : Tensor.f64,
    <a href="#fld-partialcorrpair.z">z</a> : Tensor.f64
  } -&gt; {r : real, tStat : real, df : int, pValue : real}
  type <a href="#type-mcd_result">mcd_result</a> = {
    <a href="#fld-mcd_result.location">location</a> : Tensor.f64,
    <a href="#fld-mcd_result.covariance">covariance</a> : Tensor.f64,
    <a href="#fld-mcd_result.correlation">correlation</a> : Tensor.f64,
    <a href="#fld-mcd_result.mahalanobis">mahalanobis</a> : Tensor.f64,
    <a href="#fld-mcd_result.inliermask">inlierMask</a> : bool vector,
    <a href="#fld-mcd_result.supportsize">supportSize</a> : int,
    <a href="#fld-mcd_result.rawlogdet">rawLogDet</a> : real,
    <a href="#fld-mcd_result.rng">rng</a> : Random.gen
  }
  val <a href="#val-mcdrobustcov">mcdRobustCov</a> : {
    <a href="#fld-mcdrobustcov.limits">limits</a> : StatsLimits.t,
    <a href="#fld-mcdrobustcov.data">data</a> : Tensor.f64,
    <a href="#fld-mcdrobustcov.alpha">alpha</a> : real,
    <a href="#fld-mcdrobustcov.ntrials">nTrials</a> : int,
    <a href="#fld-mcdrobustcov.rng">rng</a> : Random.gen
  } -&gt; mcd_result
  type <a href="#type-manova_stat">manova_stat</a> = {
    <a href="#fld-manova_stat.statistic">statistic</a> : real,
    <a href="#fld-manova_stat.fstat">fStat</a> : real,
    <a href="#fld-manova_stat.df1">df1</a> : real,
    <a href="#fld-manova_stat.df2">df2</a> : real,
    <a href="#fld-manova_stat.pvalue">pValue</a> : real
  }
  type <a href="#type-manova_result">manova_result</a> = {
    <a href="#fld-manova_result.wilks">wilks</a> : manova_stat,
    <a href="#fld-manova_result.pillai">pillai</a> : manova_stat,
    <a href="#fld-manova_result.hotellinglawley">hotellingLawley</a> : manova_stat,
    <a href="#fld-manova_result.roy">roy</a> : manova_stat,
    <a href="#fld-manova_result.eigenvalues">eigenvalues</a> : Tensor.f64,
    <a href="#fld-manova_result.hmatrix">hMatrix</a> : Tensor.f64,
    <a href="#fld-manova_result.ematrix">eMatrix</a> : Tensor.f64,
    <a href="#fld-manova_result.dfhyp">dfHyp</a> : int,
    <a href="#fld-manova_result.dferr">dfErr</a> : int,
    <a href="#fld-manova_result.grouplabels">groupLabels</a> : Tensor.i64
  }
  val <a href="#val-manova">manova</a> : {<a href="#fld-manova.limits">limits</a> : StatsLimits.t, <a href="#fld-manova.data">data</a> : Tensor.f64, <a href="#fld-manova.groups">groups</a> : Tensor.i64} -&gt; manova_result
  val <a href="#val-hotellingt2">hotellingT2</a> : {<a href="#fld-hotellingt2.limits">limits</a> : StatsLimits.t, <a href="#fld-hotellingt2.x">x</a> : Tensor.f64, <a href="#fld-hotellingt2.y">y</a> : Tensor.f64} -&gt; {
    t2 : real,
    fStat : real,
    df1 : real,
    df2 : real,
    pValue : real,
    meanDiff : Tensor.f64,
    pooledCov : Tensor.f64
  }
  val <a href="#val-boxm">boxM</a> : {<a href="#fld-boxm.limits">limits</a> : StatsLimits.t, <a href="#fld-boxm.data">data</a> : Tensor.f64, <a href="#fld-boxm.groups">groups</a> : Tensor.i64} -&gt; {
    mStat : real,
    chiSqStat : real,
    df : real,
    pValue : real,
    fStat : real,
    fDf1 : real,
    fDf2 : real,
    fPValue : real
  }
  type <a href="#type-ca_result">ca_result</a> = {
    <a href="#fld-ca_result.singularvalues">singularValues</a> : Tensor.f64,
    <a href="#fld-ca_result.inertias">inertias</a> : Tensor.f64,
    <a href="#fld-ca_result.inertiaratio">inertiaRatio</a> : Tensor.f64,
    <a href="#fld-ca_result.totalinertia">totalInertia</a> : real,
    <a href="#fld-ca_result.chisqstat">chiSqStat</a> : real,
    <a href="#fld-ca_result.df">df</a> : int,
    <a href="#fld-ca_result.pvalue">pValue</a> : real,
    <a href="#fld-ca_result.rowmasses">rowMasses</a> : Tensor.f64,
    <a href="#fld-ca_result.colmasses">colMasses</a> : Tensor.f64,
    <a href="#fld-ca_result.rowcoords">rowCoords</a> : Tensor.f64,
    <a href="#fld-ca_result.colcoords">colCoords</a> : Tensor.f64,
    <a href="#fld-ca_result.rowstdcoords">rowStdCoords</a> : Tensor.f64,
    <a href="#fld-ca_result.colstdcoords">colStdCoords</a> : Tensor.f64
  }
  type <a href="#type-mca_result">mca_result</a> = {
    <a href="#fld-mca_result.singularvalues">singularValues</a> : Tensor.f64,
    <a href="#fld-mca_result.inertias">inertias</a> : Tensor.f64,
    <a href="#fld-mca_result.inertiaratio">inertiaRatio</a> : Tensor.f64,
    <a href="#fld-mca_result.totalinertia">totalInertia</a> : real,
    <a href="#fld-mca_result.rowcoords">rowCoords</a> : Tensor.f64,
    <a href="#fld-mca_result.categorycoords">categoryCoords</a> : Tensor.f64,
    <a href="#fld-mca_result.categorycounts">categoryCounts</a> : int vector,
    <a href="#fld-mca_result.ncategories">nCategories</a> : int
  }
  val <a href="#val-correspondenceanalysis">correspondenceAnalysis</a> : {
    <a href="#fld-correspondenceanalysis.limits">limits</a> : StatsLimits.t,
    <a href="#fld-correspondenceanalysis.table">table</a> : Tensor.f64,
    <a href="#fld-correspondenceanalysis.ncomponents">nComponents</a> : int option
  } -&gt; ca_result
  val <a href="#val-multiplecorrespondenceanalysis">multipleCorrespondenceAnalysis</a> : {
    <a href="#fld-multiplecorrespondenceanalysis.limits">limits</a> : StatsLimits.t,
    <a href="#fld-multiplecorrespondenceanalysis.categories">categories</a> : Tensor.i64,
    <a href="#fld-multiplecorrespondenceanalysis.ncomponents">nComponents</a> : int option
  } -&gt; mca_result
  datatype <a href="#type-pls_method">pls_method</a> =
      <a href="#con-plsnipals">PlsNipals</a>
    | <a href="#con-plssimpls">PlsSimpls</a>
  type <a href="#type-pls_result">pls_result</a> = {
    <a href="#fld-pls_result.xweights">xWeights</a> : Tensor.f64,
    <a href="#fld-pls_result.yweights">yWeights</a> : Tensor.f64,
    <a href="#fld-pls_result.xloadings">xLoadings</a> : Tensor.f64,
    <a href="#fld-pls_result.yloadings">yLoadings</a> : Tensor.f64,
    <a href="#fld-pls_result.xscores">xScores</a> : Tensor.f64,
    <a href="#fld-pls_result.yscores">yScores</a> : Tensor.f64,
    <a href="#fld-pls_result.coef">coef</a> : Tensor.f64,
    <a href="#fld-pls_result.intercept">intercept</a> : Tensor.f64,
    <a href="#fld-pls_result.xmean">xMean</a> : Tensor.f64,
    <a href="#fld-pls_result.ymean">yMean</a> : Tensor.f64,
    <a href="#fld-pls_result.explainedvarx">explainedVarX</a> : Tensor.f64,
    <a href="#fld-pls_result.explainedvary">explainedVarY</a> : Tensor.f64
  }
  type <a href="#type-pcr_result">pcr_result</a> = {
    <a href="#fld-pcr_result.coef">coef</a> : Tensor.f64,
    <a href="#fld-pcr_result.intercept">intercept</a> : Tensor.f64,
    <a href="#fld-pcr_result.xmean">xMean</a> : Tensor.f64,
    <a href="#fld-pcr_result.ymean">yMean</a> : Tensor.f64,
    <a href="#fld-pcr_result.components">components</a> : Tensor.f64,
    <a href="#fld-pcr_result.scores">scores</a> : Tensor.f64,
    <a href="#fld-pcr_result.explainedvarx">explainedVarX</a> : Tensor.f64,
    <a href="#fld-pcr_result.rsquared">rSquared</a> : Tensor.f64
  }
  val <a href="#val-plsfit">plsFit</a> : {
    <a href="#fld-plsfit.limits">limits</a> : StatsLimits.t,
    <a href="#fld-plsfit.x">x</a> : Tensor.f64,
    <a href="#fld-plsfit.y">y</a> : Tensor.f64,
    <a href="#fld-plsfit.ncomponents">nComponents</a> : int,
    <a href="#fld-plsfit.method">method</a> : pls_method,
    <a href="#fld-plsfit.scale">scale</a> : bool
  } -&gt; pls_result
  val <a href="#val-pcrfit">pcrFit</a> : {
    <a href="#fld-pcrfit.limits">limits</a> : StatsLimits.t,
    <a href="#fld-pcrfit.x">x</a> : Tensor.f64,
    <a href="#fld-pcrfit.y">y</a> : Tensor.f64,
    <a href="#fld-pcrfit.ncomponents">nComponents</a> : int,
    <a href="#fld-pcrfit.standardize">standardize</a> : bool
  } -&gt; pcr_result
  datatype <a href="#type-subset_criterion">subset_criterion</a> =
      <a href="#con-subsetaic">SubsetAic</a>
    | <a href="#con-subsetbic">SubsetBic</a>
    | <a href="#con-subsetcp">SubsetCp</a>
    | <a href="#con-subsetadjr2">SubsetAdjR2</a>
  type <a href="#type-subset_entry">subset_entry</a> = {
    <a href="#fld-subset_entry.size">size</a> : int,
    <a href="#fld-subset_entry.features">features</a> : int vector,
    <a href="#fld-subset_entry.rss">rss</a> : real,
    <a href="#fld-subset_entry.rsquared">rSquared</a> : real,
    <a href="#fld-subset_entry.adjrsquared">adjRSquared</a> : real,
    <a href="#fld-subset_entry.cp">cp</a> : real,
    <a href="#fld-subset_entry.aic">aic</a> : real,
    <a href="#fld-subset_entry.bic">bic</a> : real,
    <a href="#fld-subset_entry.coef">coef</a> : Tensor.f64,
    <a href="#fld-subset_entry.intercept">intercept</a> : real
  }
  type <a href="#type-best_subsets_result">best_subsets_result</a> = {
    <a href="#fld-best_subsets_result.bestbysize">bestBySize</a> : subset_entry vector,
    <a href="#fld-best_subsets_result.overallbest">overallBest</a> : subset_entry,
    <a href="#fld-best_subsets_result.nodesvisited">nodesVisited</a> : int,
    <a href="#fld-best_subsets_result.nodespruned">nodesPruned</a> : int
  }
  datatype <a href="#type-stepwise_direction">stepwise_direction</a> =
      <a href="#con-stepforward">StepForward</a>
    | <a href="#con-stepbackward">StepBackward</a>
    | <a href="#con-stepboth">StepBoth</a>
  type <a href="#type-stepwise_step">stepwise_step</a> = {
    <a href="#fld-stepwise_step.step">step</a> : int,
    <a href="#fld-stepwise_step.added">added</a> : bool,
    <a href="#fld-stepwise_step.feature">feature</a> : int,
    <a href="#fld-stepwise_step.score">score</a> : real,
    <a href="#fld-stepwise_step.rss">rss</a> : real
  }
  type <a href="#type-stepwise_result">stepwise_result</a> = {
    <a href="#fld-stepwise_result.selected">selected</a> : int vector,
    <a href="#fld-stepwise_result.trace">trace</a> : stepwise_step vector,
    <a href="#fld-stepwise_result.coef">coef</a> : Tensor.f64,
    <a href="#fld-stepwise_result.intercept">intercept</a> : real,
    <a href="#fld-stepwise_result.rss">rss</a> : real,
    <a href="#fld-stepwise_result.rsquared">rSquared</a> : real,
    <a href="#fld-stepwise_result.adjrsquared">adjRSquared</a> : real,
    <a href="#fld-stepwise_result.cp">cp</a> : real,
    <a href="#fld-stepwise_result.aic">aic</a> : real,
    <a href="#fld-stepwise_result.bic">bic</a> : real
  }
  val <a href="#val-bestsubsets">bestSubsets</a> : {
    <a href="#fld-bestsubsets.limits">limits</a> : StatsLimits.t,
    <a href="#fld-bestsubsets.x">x</a> : Tensor.f64,
    <a href="#fld-bestsubsets.y">y</a> : Tensor.f64,
    <a href="#fld-bestsubsets.maxsize">maxSize</a> : int option,
    <a href="#fld-bestsubsets.criterion">criterion</a> : subset_criterion
  } -&gt; best_subsets_result
  val <a href="#val-stepwiseregression">stepwiseRegression</a> : {
    <a href="#fld-stepwiseregression.limits">limits</a> : StatsLimits.t,
    <a href="#fld-stepwiseregression.x">x</a> : Tensor.f64,
    <a href="#fld-stepwiseregression.y">y</a> : Tensor.f64,
    <a href="#fld-stepwiseregression.direction">direction</a> : stepwise_direction,
    <a href="#fld-stepwiseregression.criterion">criterion</a> : subset_criterion,
    <a href="#fld-stepwiseregression.maxsteps">maxSteps</a> : int option
  } -&gt; stepwise_result
end
</pre>

## Principal Component Analysis &amp; Factor Analysis (\`G03\`)

### <a name="type-rotation"></a>`rotation`

```sml
datatype rotation =
    NoRotation
  | Varimax
  | Quartimax
  | Equamax
  | Promax of real
  | Oblimin of real
```

Orthogonal or oblique factor loading rotation rule.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-norotation"></a>`NoRotation` |  | Retain unrotated principal loadings. |
| <a name="con-varimax"></a>`Varimax` |  | Kaiser orthogonal Varimax rotation maximizing squared-loading column variance. |
| <a name="con-quartimax"></a>`Quartimax` |  | Orthogonal Quartimax rotation simplifying row loadings. |
| <a name="con-equamax"></a>`Equamax` |  | Orthogonal Equamax compromise between Varimax and Quartimax. |
| <a name="con-promax"></a>`Promax` | `real` | Hendrickson-White oblique Promax rotation with target power `kappa > 1.0`. |
| <a name="con-oblimin"></a>`Oblimin` | `real` | Jennrich-Sampson oblique Direct Oblimin rotation with parameter `gamma`. |

### <a name="type-pca_result"></a>`pca_result`

```sml
type pca_result = {
  mean : Tensor.f64,
  components : Tensor.f64,
  explainedVariance : Tensor.f64,
  explainedVarianceRatio : Tensor.f64,
  singularValues : Tensor.f64,
  scores : Tensor.f64
}
```

Fitted Principal Component Analysis model.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pca_result.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-pca_result.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-pca_result.explainedvariance"></a>`explainedVariance` | `Tensor.f64` |  |
| <a name="fld-pca_result.explainedvarianceratio"></a>`explainedVarianceRatio` | `Tensor.f64` |  |
| <a name="fld-pca_result.singularvalues"></a>`singularValues` | `Tensor.f64` |  |
| <a name="fld-pca_result.scores"></a>`scores` | `Tensor.f64` |  |

### <a name="type-factor_result"></a>`factor_result`

```sml
type factor_result = {
  loadings : Tensor.f64,
  uniquenesses : Tensor.f64,
  rotationMatrix : Tensor.f64,
  factorCorr : Tensor.f64,
  logLik : real,
  chiSqStat : real,
  df : int,
  converged : bool
}
```

Fitted Factor Analysis model with optional rotation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factor_result.loadings"></a>`loadings` | `Tensor.f64` |  |
| <a name="fld-factor_result.uniquenesses"></a>`uniquenesses` | `Tensor.f64` |  |
| <a name="fld-factor_result.rotationmatrix"></a>`rotationMatrix` | `Tensor.f64` |  |
| <a name="fld-factor_result.factorcorr"></a>`factorCorr` | `Tensor.f64` |  |
| <a name="fld-factor_result.loglik"></a>`logLik` | `real` |  |
| <a name="fld-factor_result.chisqstat"></a>`chiSqStat` | `real` |  |
| <a name="fld-factor_result.df"></a>`df` | `int` |  |
| <a name="fld-factor_result.converged"></a>`converged` | `bool` |  |

### <a name="val-pca"></a>`pca`

```sml
val pca : {
  limits : StatsLimits.t,
  data : Tensor.f64,
  nComponents : int option,
  standardize : bool
} -> pca_result
```

`pca {limits, data, nComponents, standardize}` fits exact SVD-based PCA on `(n x p)` matrix `data`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid shape, non-finite values, or limit violation.

**Equivalents** NAG `g03aa` (`nag_mv_prin_comp`); R `prcomp`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pca.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-pca.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-pca.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-pca.standardize"></a>`standardize` | `bool` |  |

### <a name="val-factoranalysis"></a>`factorAnalysis`

```sml
val factorAnalysis : {
  limits : StatsLimits.t,
  data : Tensor.f64,
  nFactors : int,
  rotation : rotation,
  maxIter : int,
  tol : real
} -> factor_result
```

`factorAnalysis {limits, data, nFactors, rotation, maxIter, tol}` fits maximum-likelihood factor analysis with optional Kaiser/oblique rotation.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid configuration, rank deficiency, or limit violation.

**Equivalents** NAG `g03ca`, `g03ba`; R `factanal`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factoranalysis.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-factoranalysis.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-factoranalysis.nfactors"></a>`nFactors` | `int` |  |
| <a name="fld-factoranalysis.rotation"></a>`rotation` | `rotation` |  |
| <a name="fld-factoranalysis.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-factoranalysis.tol"></a>`tol` | `real` |  |

### <a name="val-rotateloadings"></a>`rotateLoadings`

```sml
val rotateLoadings : {
  loadings : Tensor.f64,
  rotation : rotation,
  kaiserNormalize : bool,
  maxIter : int,
  tol : real
} -> {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool}
```

`rotateLoadings {loadings, rotation, kaiserNormalize, maxIter, tol}` applies orthogonal or oblique rotation to a `(p x k)` loading matrix.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid shape, non-finite values, or invalid rotation parameters.

**Equivalents** NAG `g03ba` (`nag_mv_orthog_rot`), `g03bb`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rotateloadings.loadings"></a>`loadings` | `Tensor.f64` |  |
| <a name="fld-rotateloadings.rotation"></a>`rotation` | `rotation` |  |
| <a name="fld-rotateloadings.kaisernormalize"></a>`kaiserNormalize` | `bool` |  |
| <a name="fld-rotateloadings.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-rotateloadings.tol"></a>`tol` | `real` |  |

## Canonical Correlation, MDS, Procrustes &amp; Discriminant Analysis

### <a name="type-cca_result"></a>`cca_result`

```sml
type cca_result = {
  correlations : Tensor.f64,
  xWeights : Tensor.f64,
  yWeights : Tensor.f64,
  xScores : Tensor.f64,
  yScores : Tensor.f64,
  wilksLambda : Tensor.f64,
  pValues : Tensor.f64
}
```

Fitted Canonical Correlation Analysis model between blocks `X` and `Y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cca_result.correlations"></a>`correlations` | `Tensor.f64` |  |
| <a name="fld-cca_result.xweights"></a>`xWeights` | `Tensor.f64` |  |
| <a name="fld-cca_result.yweights"></a>`yWeights` | `Tensor.f64` |  |
| <a name="fld-cca_result.xscores"></a>`xScores` | `Tensor.f64` |  |
| <a name="fld-cca_result.yscores"></a>`yScores` | `Tensor.f64` |  |
| <a name="fld-cca_result.wilkslambda"></a>`wilksLambda` | `Tensor.f64` |  |
| <a name="fld-cca_result.pvalues"></a>`pValues` | `Tensor.f64` |  |

### <a name="val-cca"></a>`cca`

```sml
val cca : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> cca_result
```

`cca {limits, x, y}` computes Canonical Correlation Analysis and Bartlett/Wilks significance tests.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on row mismatch, insufficient observations, or limit violation.

**Equivalents** NAG `g03ad` (`nag_mv_canon_corr`); R `cancor`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cca.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-cca.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-cca.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-mdsclassical"></a>`mdsClassical`

```sml
val mdsClassical : {
  limits : StatsLimits.t,
  distMatrix : Tensor.f64,
  nComponents : int
} -> {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real}
```

`mdsClassical {limits, distMatrix, nComponents}` performs Torgerson-Gower classical metric multidimensional scaling.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-square/non-symmetric distance matrix or limit violation.

**Equivalents** NAG `g03fa` (`nag_mv_mds`); R `cmdscale`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mdsclassical.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-mdsclassical.distmatrix"></a>`distMatrix` | `Tensor.f64` |  |
| <a name="fld-mdsclassical.ncomponents"></a>`nComponents` | `int` |  |

### <a name="val-procrustes"></a>`procrustes`

```sml
val procrustes : {
  target : Tensor.f64,
  source : Tensor.f64,
  allowScaling : bool,
  allowReflection : bool
} -> {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real}
```

`procrustes {target, source, allowScaling, allowReflection}` finds the optimal orthogonal/similarity alignment of `source` onto `target`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch or non-finite inputs.

**Equivalents** NAG `g03bc` (`nag_mv_proc_rot`); SciPy `scipy.spatial.procrustes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-procrustes.target"></a>`target` | `Tensor.f64` |  |
| <a name="fld-procrustes.source"></a>`source` | `Tensor.f64` |  |
| <a name="fld-procrustes.allowscaling"></a>`allowScaling` | `bool` |  |
| <a name="fld-procrustes.allowreflection"></a>`allowReflection` | `bool` |  |

## Nearest Correlation Matrix (\`G02\`)

### <a name="type-nearest_corr_result"></a>`nearest_corr_result`

```sml
type nearest_corr_result = {
  matrix : Tensor.f64,
  frobError : real,
  iterations : int,
  converged : bool
}
```

Result of Qi-Sun / Higham nearest correlation matrix projection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nearest_corr_result.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-nearest_corr_result.froberror"></a>`frobError` | `real` |  |
| <a name="fld-nearest_corr_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-nearest_corr_result.converged"></a>`converged` | `bool` |  |

### <a name="val-nearestcorrelation"></a>`nearestCorrelation`

```sml
val nearestCorrelation : {
  limits : StatsLimits.t,
  matrix : Tensor.f64,
  weights : Tensor.f64 option,
  minEigenvalue : real,
  tol : real,
  maxIter : int
} -> nearest_corr_result
```

`nearestCorrelation {limits, matrix, weights, minEigenvalue, tol, maxIter}` computes the nearest valid correlation matrix via Qi-Sun semismooth Newton.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-square matrix, invalid weights, or limit violation.

**Equivalents** NAG `g02aa`, `g02ab`, `g02aj` (`nag_correg_corrmat_nearest`); Higham (2002) / Qi-Sun (2006).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nearestcorrelation.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nearestcorrelation.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-nearestcorrelation.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-nearestcorrelation.mineigenvalue"></a>`minEigenvalue` | `real` |  |
| <a name="fld-nearestcorrelation.tol"></a>`tol` | `real` |  |
| <a name="fld-nearestcorrelation.maxiter"></a>`maxIter` | `int` |  |

## Clustering, Discriminant Analysis &amp; Regularized Linear Models

### <a name="type-linkage"></a>`linkage`

```sml
datatype linkage = Single | Complete | Average | Ward | Centroid | Median
```

Agglomerative hierarchical linkage criterion.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-single"></a>`Single` |  |  |
| <a name="con-complete"></a>`Complete` |  |  |
| <a name="con-average"></a>`Average` |  |  |
| <a name="con-ward"></a>`Ward` |  |  |
| <a name="con-centroid"></a>`Centroid` |  |  |
| <a name="con-median"></a>`Median` |  |  |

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

`kmeans {limits, data, k, maxIter, tol, nInit, rng}` partitions `data` into `k` clusters using K-Means++ initialization and Elkan/Lloyd refinement.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `k`, empty data, or limit violation.

**Equivalents** NAG `g03ef` (`nag_mv_kmeans_cluster_analysis`); R [`kmeans`](#val-kmeans).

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
  linkage : linkage
} -> {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}
```

`hierarchicalCluster {limits, distMatrix, linkage}` computes an agglomerative dendrogram via nearest-neighbor chain / Lance-Williams updates.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid distance matrix or limit violation.

**Equivalents** NAG `g03ec` (`nag_mv_hierar_cluster_analysis`); R `hclust`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hierarchicalcluster.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-hierarchicalcluster.distmatrix"></a>`distMatrix` | `Tensor.f64` |  |
| <a name="fld-hierarchicalcluster.linkage"></a>`linkage` | `linkage` |  |

### <a name="val-larspath"></a>`larsPath`

```sml
val larsPath : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.f64,
  lassoMode : bool,
  maxSteps : int option
} -> {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector}
```

`larsPath {limits, x, y, lassoMode, maxSteps}` computes the exact LARS or LASSO piecewise-linear regularization path.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-finite values, or limit violation.

**Equivalents** NAG `g02ma`, `g02mb` (`nag_correg_lars`); R `lars::lars`; scikit-learn `lars_path`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-larspath.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-larspath.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-larspath.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-larspath.lassomode"></a>`lassoMode` | `bool` |  |
| <a name="fld-larspath.maxsteps"></a>`maxSteps` | `int option` |  |

### <a name="val-ridgefit"></a>`ridgeFit`

```sml
val ridgeFit : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.f64,
  lambda : real,
  fitIntercept : bool
} -> {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real}
```

`ridgeFit {limits, x, y, lambda, fitIntercept}` fits L2-penalized Ridge regression via SVD with optional GCV score.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on negative `lambda`, shape mismatch, or limit violation.

**Equivalents** NAG `g02ka`, `g02kb` (`nag_correg_ridge`); scikit-learn `Ridge`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ridgefit.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-ridgefit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-ridgefit.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-ridgefit.lambda"></a>`lambda` | `real` |  |
| <a name="fld-ridgefit.fitintercept"></a>`fitIntercept` | `bool` |  |

## Extended Nearest Correlation Matrix (\`G02AK\`, \`G02AP\`)

### <a name="type-fixed_rank_corr_result"></a>`fixed_rank_corr_result`

```sml
type fixed_rank_corr_result = {
  matrix : Tensor.f64,
  factors : Tensor.f64,
  frobError : real,
  iterations : int,
  converged : bool
}
```

Result of fixed-rank or factor-structure nearest correlation matrix projection (`g02ak`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fixed_rank_corr_result.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-fixed_rank_corr_result.factors"></a>`factors` | `Tensor.f64` |  |
| <a name="fld-fixed_rank_corr_result.froberror"></a>`frobError` | `real` |  |
| <a name="fld-fixed_rank_corr_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-fixed_rank_corr_result.converged"></a>`converged` | `bool` |  |

### <a name="val-nearestcorrelationfixedrank"></a>`nearestCorrelationFixedRank`

```sml
val nearestCorrelationFixedRank : {
  limits : StatsLimits.t,
  matrix : Tensor.f64,
  rank : int,
  strictRank : bool,
  minDiag : real,
  tol : real,
  maxIter : int
} -> fixed_rank_corr_result
```

`nearestCorrelationFixedRank spec` computes the nearest fixed-rank or factor-structure correlation matrix (Borsdorf-Higham).

When `strictRank = false`, solves `X = diag(1 - diag(F F^T)) + F F^T` with `diag >= minDiag`; when `strictRank = true`, enforces exact rank `<= rank` (`X = F F^T`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-square matrix, invalid `rank` or `minDiag`, non-finite values, or limit violation.

**Equivalents** NAG `g02ak` (`nag_correg_corrmat_nearest_rank`); Borsdorf-Higham-Raydan (2010).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nearestcorrelationfixedrank.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nearestcorrelationfixedrank.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-nearestcorrelationfixedrank.rank"></a>`rank` | `int` |  |
| <a name="fld-nearestcorrelationfixedrank.strictrank"></a>`strictRank` | `bool` |  |
| <a name="fld-nearestcorrelationfixedrank.mindiag"></a>`minDiag` | `real` |  |
| <a name="fld-nearestcorrelationfixedrank.tol"></a>`tol` | `real` |  |
| <a name="fld-nearestcorrelationfixedrank.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nearestcorrelationtarget"></a>`nearestCorrelationTarget`

```sml
val nearestCorrelationTarget : {
  limits : StatsLimits.t,
  matrix : Tensor.f64,
  fixedMask : Tensor.mask,
  minEigenvalue : real,
  tol : real,
  maxIter : int
} -> nearest_corr_result
```

`nearestCorrelationTarget spec` computes the nearest valid correlation matrix holding entries where `fixedMask` is `true` equal to the symmetrized entries of `matrix`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-square matrix, mask shape mismatch, invalid `minEigenvalue`, infeasible fixed submatrix, or limit violation.

**Equivalents** NAG `g02ap` (`nag_correg_corrmat_nearest_bounded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nearestcorrelationtarget.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nearestcorrelationtarget.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-nearestcorrelationtarget.fixedmask"></a>`fixedMask` | `Tensor.mask` |  |
| <a name="fld-nearestcorrelationtarget.mineigenvalue"></a>`minEigenvalue` | `real` |  |
| <a name="fld-nearestcorrelationtarget.tol"></a>`tol` | `real` |  |
| <a name="fld-nearestcorrelationtarget.maxiter"></a>`maxIter` | `int` |  |

## Partial Correlation &amp; Fast-MCD Robust Covariance (\`G02\`)

### <a name="type-partial_corr_result"></a>`partial_corr_result`

```sml
type partial_corr_result = {
  partialCorr : Tensor.f64,
  tStats : Tensor.f64,
  pValues : Tensor.f64,
  df : int
}
```

Full partial correlation matrix and two-sided Student-t p-values controlling for all remaining variables.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partial_corr_result.partialcorr"></a>`partialCorr` | `Tensor.f64` |  |
| <a name="fld-partial_corr_result.tstats"></a>`tStats` | `Tensor.f64` |  |
| <a name="fld-partial_corr_result.pvalues"></a>`pValues` | `Tensor.f64` |  |
| <a name="fld-partial_corr_result.df"></a>`df` | `int` |  |

### <a name="val-partialcorrelation"></a>`partialCorrelation`

```sml
val partialCorrelation : {limits : StatsLimits.t, data : Tensor.f64} -> partial_corr_result
```

`partialCorrelation {limits, data}` computes the all-pairs partial correlation matrix and significance tests via precision-matrix inversion.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on insufficient observations (`n <= p + 1`), singular covariance, non-finite inputs, or limit violation.

**Equivalents** NAG `g02by` (`nag_correg_coeffs_pearson_partial`); R `ppcor::pcor`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partialcorrelation.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-partialcorrelation.data"></a>`data` | `Tensor.f64` |  |

### <a name="val-partialcorrpair"></a>`partialCorrPair`

```sml
val partialCorrPair : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.f64,
  z : Tensor.f64
} -> {r : real, tStat : real, df : int, pValue : real}
```

`partialCorrPair {limits, x, y, z}` computes the partial correlation between vectors `x` and `y` controlling for columns of matrix `z`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on length mismatch, insufficient degrees of freedom, zero residual variance, or limit violation.

**Equivalents** NAG `g02by`; R `ppcor::pcor.test`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partialcorrpair.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-partialcorrpair.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-partialcorrpair.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-partialcorrpair.z"></a>`z` | `Tensor.f64` |  |

### <a name="type-mcd_result"></a>`mcd_result`

```sml
type mcd_result = {
  location : Tensor.f64,
  covariance : Tensor.f64,
  correlation : Tensor.f64,
  mahalanobis : Tensor.f64,
  inlierMask : bool vector,
  supportSize : int,
  rawLogDet : real,
  rng : Random.gen
}
```

Reweighted Fast-MCD robust multivariate location, covariance, and correlation estimate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mcd_result.location"></a>`location` | `Tensor.f64` |  |
| <a name="fld-mcd_result.covariance"></a>`covariance` | `Tensor.f64` |  |
| <a name="fld-mcd_result.correlation"></a>`correlation` | `Tensor.f64` |  |
| <a name="fld-mcd_result.mahalanobis"></a>`mahalanobis` | `Tensor.f64` |  |
| <a name="fld-mcd_result.inliermask"></a>`inlierMask` | `bool vector` |  |
| <a name="fld-mcd_result.supportsize"></a>`supportSize` | `int` |  |
| <a name="fld-mcd_result.rawlogdet"></a>`rawLogDet` | `real` |  |
| <a name="fld-mcd_result.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-mcdrobustcov"></a>`mcdRobustCov`

```sml
val mcdRobustCov : {
  limits : StatsLimits.t,
  data : Tensor.f64,
  alpha : real,
  nTrials : int,
  rng : Random.gen
} -> mcd_result
```

`mcdRobustCov spec` computes Rousseeuw-Van Driessen reweighted Fast-MCD robust location, scatter, and correlation matrices.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `alpha` (must lie in `[0.5, 1.0]`), insufficient data, singular subsets, or limit violation.

**Equivalents** NAG `g02hl` (`nag_robust_cov_mcd`); R `MASS::cov.mcd`; scikit-learn `MinCovDet`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mcdrobustcov.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-mcdrobustcov.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-mcdrobustcov.alpha"></a>`alpha` | `real` |  |
| <a name="fld-mcdrobustcov.ntrials"></a>`nTrials` | `int` |  |
| <a name="fld-mcdrobustcov.rng"></a>`rng` | `Random.gen` |  |

## MANOVA, Hotelling T^2 &amp; Box's M (\`G03\`)

### <a name="type-manova_stat"></a>`manova_stat`

```sml
type manova_stat = {
  statistic : real,
  fStat : real,
  df1 : real,
  df2 : real,
  pValue : real
}
```

Single multivariate test statistic with its approximate or exact F transformation and p-value.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-manova_stat.statistic"></a>`statistic` | `real` |  |
| <a name="fld-manova_stat.fstat"></a>`fStat` | `real` |  |
| <a name="fld-manova_stat.df1"></a>`df1` | `real` |  |
| <a name="fld-manova_stat.df2"></a>`df2` | `real` |  |
| <a name="fld-manova_stat.pvalue"></a>`pValue` | `real` |  |

### <a name="type-manova_result"></a>`manova_result`

```sml
type manova_result = {
  wilks : manova_stat,
  pillai : manova_stat,
  hotellingLawley : manova_stat,
  roy : manova_stat,
  eigenvalues : Tensor.f64,
  hMatrix : Tensor.f64,
  eMatrix : Tensor.f64,
  dfHyp : int,
  dfErr : int,
  groupLabels : Tensor.i64
}
```

One-way MANOVA result reporting Wilks' Lambda, Pillai's trace, Hotelling-Lawley trace, and Roy's largest root.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-manova_result.wilks"></a>`wilks` | `manova_stat` |  |
| <a name="fld-manova_result.pillai"></a>`pillai` | `manova_stat` |  |
| <a name="fld-manova_result.hotellinglawley"></a>`hotellingLawley` | `manova_stat` |  |
| <a name="fld-manova_result.roy"></a>`roy` | `manova_stat` |  |
| <a name="fld-manova_result.eigenvalues"></a>`eigenvalues` | `Tensor.f64` |  |
| <a name="fld-manova_result.hmatrix"></a>`hMatrix` | `Tensor.f64` |  |
| <a name="fld-manova_result.ematrix"></a>`eMatrix` | `Tensor.f64` |  |
| <a name="fld-manova_result.dfhyp"></a>`dfHyp` | `int` |  |
| <a name="fld-manova_result.dferr"></a>`dfErr` | `int` |  |
| <a name="fld-manova_result.grouplabels"></a>`groupLabels` | `Tensor.i64` |  |

### <a name="val-manova"></a>`manova`

```sml
val manova : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> manova_result
```

`manova {limits, data, groups}` performs one-way multivariate analysis of variance with all four classical test criteria and Rao/Pillai/Roy F p-values.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on fewer than 2 groups, row mismatch, singular error SSCP `E`, non-finite values, or limit violation.

**Equivalents** NAG `g03ac` (`nag_mv_canon_var`); R `stats::manova`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-manova.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-manova.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-manova.groups"></a>`groups` | `Tensor.i64` |  |

### <a name="val-hotellingt2"></a>`hotellingT2`

```sml
val hotellingT2 : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> {
  t2 : real,
  fStat : real,
  df1 : real,
  df2 : real,
  pValue : real,
  meanDiff : Tensor.f64,
  pooledCov : Tensor.f64
}
```

`hotellingT2 {limits, x, y}` performs Hotelling's two-sample `T^2` test of equal multivariate mean vectors under pooled covariance.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on feature mismatch, insufficient samples (`n1 + n2 <= p + 1`), singular pooled covariance, or limit violation.

**Equivalents** R `Hotelling::hotelling.test`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hotellingt2.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-hotellingt2.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-hotellingt2.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-boxm"></a>`boxM`

```sml
val boxM : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> {
  mStat : real,
  chiSqStat : real,
  df : real,
  pValue : real,
  fStat : real,
  fDf1 : real,
  fDf2 : real,
  fPValue : real
}
```

`boxM {limits, data, groups}` performs Box's M test for homogeneity of covariance matrices across two or more groups.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on fewer than 2 groups, any group with `n_i <= p`, singular group covariance, or limit violation.

**Equivalents** R `biotools::boxM` / `heplots::boxM`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boxm.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-boxm.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-boxm.groups"></a>`groups` | `Tensor.i64` |  |

## Correspondence Analysis (\`G03\`)

### <a name="type-ca_result"></a>`ca_result`

```sml
type ca_result = {
  singularValues : Tensor.f64,
  inertias : Tensor.f64,
  inertiaRatio : Tensor.f64,
  totalInertia : real,
  chiSqStat : real,
  df : int,
  pValue : real,
  rowMasses : Tensor.f64,
  colMasses : Tensor.f64,
  rowCoords : Tensor.f64,
  colCoords : Tensor.f64,
  rowStdCoords : Tensor.f64,
  colStdCoords : Tensor.f64
}
```

Simple two-way Correspondence Analysis SVD inertia decomposition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ca_result.singularvalues"></a>`singularValues` | `Tensor.f64` |  |
| <a name="fld-ca_result.inertias"></a>`inertias` | `Tensor.f64` |  |
| <a name="fld-ca_result.inertiaratio"></a>`inertiaRatio` | `Tensor.f64` |  |
| <a name="fld-ca_result.totalinertia"></a>`totalInertia` | `real` |  |
| <a name="fld-ca_result.chisqstat"></a>`chiSqStat` | `real` |  |
| <a name="fld-ca_result.df"></a>`df` | `int` |  |
| <a name="fld-ca_result.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-ca_result.rowmasses"></a>`rowMasses` | `Tensor.f64` |  |
| <a name="fld-ca_result.colmasses"></a>`colMasses` | `Tensor.f64` |  |
| <a name="fld-ca_result.rowcoords"></a>`rowCoords` | `Tensor.f64` |  |
| <a name="fld-ca_result.colcoords"></a>`colCoords` | `Tensor.f64` |  |
| <a name="fld-ca_result.rowstdcoords"></a>`rowStdCoords` | `Tensor.f64` |  |
| <a name="fld-ca_result.colstdcoords"></a>`colStdCoords` | `Tensor.f64` |  |

### <a name="type-mca_result"></a>`mca_result`

```sml
type mca_result = {
  singularValues : Tensor.f64,
  inertias : Tensor.f64,
  inertiaRatio : Tensor.f64,
  totalInertia : real,
  rowCoords : Tensor.f64,
  categoryCoords : Tensor.f64,
  categoryCounts : int vector,
  nCategories : int
}
```

Multiple Correspondence Analysis (MCA) indicator-matrix decomposition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mca_result.singularvalues"></a>`singularValues` | `Tensor.f64` |  |
| <a name="fld-mca_result.inertias"></a>`inertias` | `Tensor.f64` |  |
| <a name="fld-mca_result.inertiaratio"></a>`inertiaRatio` | `Tensor.f64` |  |
| <a name="fld-mca_result.totalinertia"></a>`totalInertia` | `real` |  |
| <a name="fld-mca_result.rowcoords"></a>`rowCoords` | `Tensor.f64` |  |
| <a name="fld-mca_result.categorycoords"></a>`categoryCoords` | `Tensor.f64` |  |
| <a name="fld-mca_result.categorycounts"></a>`categoryCounts` | `int vector` |  |
| <a name="fld-mca_result.ncategories"></a>`nCategories` | `int` |  |

### <a name="val-correspondenceanalysis"></a>`correspondenceAnalysis`

```sml
val correspondenceAnalysis : {
  limits : StatsLimits.t,
  table : Tensor.f64,
  nComponents : int option
} -> ca_result
```

`correspondenceAnalysis {limits, table, nComponents}` decomposes a two-way non-negative contingency table via chi-square SVD.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on negative entries, zero row/column totals, table smaller than `2 x 2`, or limit violation.

**Equivalents** NAG `g03ea`; R `MASS::corresp` / `ca::ca`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-correspondenceanalysis.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-correspondenceanalysis.table"></a>`table` | `Tensor.f64` |  |
| <a name="fld-correspondenceanalysis.ncomponents"></a>`nComponents` | `int option` |  |

### <a name="val-multiplecorrespondenceanalysis"></a>`multipleCorrespondenceAnalysis`

```sml
val multipleCorrespondenceAnalysis : {
  limits : StatsLimits.t,
  categories : Tensor.i64,
  nComponents : int option
} -> mca_result
```

`multipleCorrespondenceAnalysis {limits, categories, nComponents}` computes multi-way MCA over an `[n, q]` integer-coded categorical matrix.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on fewer than 2 variables, empty/constant columns, or limit violation.

**Equivalents** R `MASS::mca` / `FactoMineR::MCA`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multiplecorrespondenceanalysis.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-multiplecorrespondenceanalysis.categories"></a>`categories` | `Tensor.i64` |  |
| <a name="fld-multiplecorrespondenceanalysis.ncomponents"></a>`nComponents` | `int option` |  |

## Partial Least Squares (PLS) &amp; Principal Component Regression (PCR) (\`G02\`)

### <a name="type-pls_method"></a>`pls_method`

```sml
datatype pls_method =
    PlsNipals
  | PlsSimpls
```

Algorithmic variant for Partial Least Squares regression.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-plsnipals"></a>`PlsNipals` |  | Iterative Wold NIPALS deflation algorithm. |
| <a name="con-plssimpls"></a>`PlsSimpls` |  | De Jong (1993) direct cross-covariance SIMPLS algorithm. |

### <a name="type-pls_result"></a>`pls_result`

```sml
type pls_result = {
  xWeights : Tensor.f64,
  yWeights : Tensor.f64,
  xLoadings : Tensor.f64,
  yLoadings : Tensor.f64,
  xScores : Tensor.f64,
  yScores : Tensor.f64,
  coef : Tensor.f64,
  intercept : Tensor.f64,
  xMean : Tensor.f64,
  yMean : Tensor.f64,
  explainedVarX : Tensor.f64,
  explainedVarY : Tensor.f64
}
```

Fitted Partial Least Squares regression model supporting multi-response `Y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pls_result.xweights"></a>`xWeights` | `Tensor.f64` |  |
| <a name="fld-pls_result.yweights"></a>`yWeights` | `Tensor.f64` |  |
| <a name="fld-pls_result.xloadings"></a>`xLoadings` | `Tensor.f64` |  |
| <a name="fld-pls_result.yloadings"></a>`yLoadings` | `Tensor.f64` |  |
| <a name="fld-pls_result.xscores"></a>`xScores` | `Tensor.f64` |  |
| <a name="fld-pls_result.yscores"></a>`yScores` | `Tensor.f64` |  |
| <a name="fld-pls_result.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-pls_result.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-pls_result.xmean"></a>`xMean` | `Tensor.f64` |  |
| <a name="fld-pls_result.ymean"></a>`yMean` | `Tensor.f64` |  |
| <a name="fld-pls_result.explainedvarx"></a>`explainedVarX` | `Tensor.f64` |  |
| <a name="fld-pls_result.explainedvary"></a>`explainedVarY` | `Tensor.f64` |  |

### <a name="type-pcr_result"></a>`pcr_result`

```sml
type pcr_result = {
  coef : Tensor.f64,
  intercept : Tensor.f64,
  xMean : Tensor.f64,
  yMean : Tensor.f64,
  components : Tensor.f64,
  scores : Tensor.f64,
  explainedVarX : Tensor.f64,
  rSquared : Tensor.f64
}
```

Fitted Principal Component Regression model supporting multi-response `Y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pcr_result.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-pcr_result.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-pcr_result.xmean"></a>`xMean` | `Tensor.f64` |  |
| <a name="fld-pcr_result.ymean"></a>`yMean` | `Tensor.f64` |  |
| <a name="fld-pcr_result.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-pcr_result.scores"></a>`scores` | `Tensor.f64` |  |
| <a name="fld-pcr_result.explainedvarx"></a>`explainedVarX` | `Tensor.f64` |  |
| <a name="fld-pcr_result.rsquared"></a>`rSquared` | `Tensor.f64` |  |

### <a name="val-plsfit"></a>`plsFit`

```sml
val plsFit : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.f64,
  nComponents : int,
  method : pls_method,
  scale : bool
} -> pls_result
```

`plsFit spec` fits a multi-response PLS regression model ([`PlsNipals`](#con-plsnipals) or [`PlsSimpls`](#con-plssimpls)) with `nComponents` latent factors.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on row mismatch, invalid `nComponents`, non-finite values, or limit violation.

**Equivalents** NAG `g02la`, `g02lb` (`nag_correg_pls_orth_scores`); R `pls::plsr`; scikit-learn `PLSRegression`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plsfit.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-plsfit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-plsfit.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-plsfit.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-plsfit.method"></a>`method` | `pls_method` |  |
| <a name="fld-plsfit.scale"></a>`scale` | `bool` |  |

### <a name="val-pcrfit"></a>`pcrFit`

```sml
val pcrFit : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.f64,
  nComponents : int,
  standardize : bool
} -> pcr_result
```

`pcrFit spec` fits Principal Component Regression projecting `X` onto its top `nComponents` principal components.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on row mismatch, invalid `nComponents`, non-finite values, or limit violation.

**Equivalents** R `pls::pcr`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pcrfit.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-pcrfit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-pcrfit.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-pcrfit.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-pcrfit.standardize"></a>`standardize` | `bool` |  |

## Furnival-Wilson Best-Subsets &amp; Stepwise Regression (\`G02\`)

### <a name="type-subset_criterion"></a>`subset_criterion`

```sml
datatype subset_criterion =
    SubsetAic
  | SubsetBic
  | SubsetCp
  | SubsetAdjR2
```

Model-selection criterion for best-subsets and stepwise regression.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-subsetaic"></a>`SubsetAic` |  | Akaike Information Criterion `n * ln(RSS / n) + 2 * k`. |
| <a name="con-subsetbic"></a>`SubsetBic` |  | Schwarz Bayesian Information Criterion `n * ln(RSS / n) + k * ln(n)`. |
| <a name="con-subsetcp"></a>`SubsetCp` |  | Mallows' `C_p = RSS / s_full^2 - n + 2 * k`. |
| <a name="con-subsetadjr2"></a>`SubsetAdjR2` |  | Adjusted coefficient of determination `1 - (1 - R^2) * (n - 1) / (n - k)`. |

### <a name="type-subset_entry"></a>`subset_entry`

```sml
type subset_entry = {
  size : int,
  features : int vector,
  rss : real,
  rSquared : real,
  adjRSquared : real,
  cp : real,
  aic : real,
  bic : real,
  coef : Tensor.f64,
  intercept : real
}
```

Summary record for one evaluated predictor subset.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subset_entry.size"></a>`size` | `int` |  |
| <a name="fld-subset_entry.features"></a>`features` | `int vector` |  |
| <a name="fld-subset_entry.rss"></a>`rss` | `real` |  |
| <a name="fld-subset_entry.rsquared"></a>`rSquared` | `real` |  |
| <a name="fld-subset_entry.adjrsquared"></a>`adjRSquared` | `real` |  |
| <a name="fld-subset_entry.cp"></a>`cp` | `real` |  |
| <a name="fld-subset_entry.aic"></a>`aic` | `real` |  |
| <a name="fld-subset_entry.bic"></a>`bic` | `real` |  |
| <a name="fld-subset_entry.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-subset_entry.intercept"></a>`intercept` | `real` |  |

### <a name="type-best_subsets_result"></a>`best_subsets_result`

```sml
type best_subsets_result = {
  bestBySize : subset_entry vector,
  overallBest : subset_entry,
  nodesVisited : int,
  nodesPruned : int
}
```

Result of Furnival-Wilson Leaps-and-Bounds best-subsets search.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-best_subsets_result.bestbysize"></a>`bestBySize` | `subset_entry vector` |  |
| <a name="fld-best_subsets_result.overallbest"></a>`overallBest` | `subset_entry` |  |
| <a name="fld-best_subsets_result.nodesvisited"></a>`nodesVisited` | `int` |  |
| <a name="fld-best_subsets_result.nodespruned"></a>`nodesPruned` | `int` |  |

### <a name="type-stepwise_direction"></a>`stepwise_direction`

```sml
datatype stepwise_direction =
    StepForward
  | StepBackward
  | StepBoth
```

Search direction for stepwise linear regression.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stepforward"></a>`StepForward` |  | Forward selection starting from intercept-only model. |
| <a name="con-stepbackward"></a>`StepBackward` |  | Backward elimination starting from full model. |
| <a name="con-stepboth"></a>`StepBoth` |  | Bidirectional forward/backward stepwise selection. |

### <a name="type-stepwise_step"></a>`stepwise_step`

```sml
type stepwise_step = {
  step : int,
  added : bool,
  feature : int,
  score : real,
  rss : real
}
```

Single trace entry recording one feature addition or removal during stepwise search.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stepwise_step.step"></a>`step` | `int` |  |
| <a name="fld-stepwise_step.added"></a>`added` | `bool` |  |
| <a name="fld-stepwise_step.feature"></a>`feature` | `int` |  |
| <a name="fld-stepwise_step.score"></a>`score` | `real` |  |
| <a name="fld-stepwise_step.rss"></a>`rss` | `real` |  |

### <a name="type-stepwise_result"></a>`stepwise_result`

```sml
type stepwise_result = {
  selected : int vector,
  trace : stepwise_step vector,
  coef : Tensor.f64,
  intercept : real,
  rss : real,
  rSquared : real,
  adjRSquared : real,
  cp : real,
  aic : real,
  bic : real
}
```

Fitted stepwise regression result with full selection trace.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stepwise_result.selected"></a>`selected` | `int vector` |  |
| <a name="fld-stepwise_result.trace"></a>`trace` | `stepwise_step vector` |  |
| <a name="fld-stepwise_result.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-stepwise_result.intercept"></a>`intercept` | `real` |  |
| <a name="fld-stepwise_result.rss"></a>`rss` | `real` |  |
| <a name="fld-stepwise_result.rsquared"></a>`rSquared` | `real` |  |
| <a name="fld-stepwise_result.adjrsquared"></a>`adjRSquared` | `real` |  |
| <a name="fld-stepwise_result.cp"></a>`cp` | `real` |  |
| <a name="fld-stepwise_result.aic"></a>`aic` | `real` |  |
| <a name="fld-stepwise_result.bic"></a>`bic` | `real` |  |

### <a name="val-bestsubsets"></a>`bestSubsets`

```sml
val bestSubsets : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.f64,
  maxSize : int option,
  criterion : subset_criterion
} -> best_subsets_result
```

`bestSubsets spec` finds the globally optimal predictor subsets of every size `1..maxSize` via Furnival-Wilson branch-and-bound.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, insufficient observations, `maxSize` out of range, or limit violation.

**Equivalents** NAG `g02ef` (`nag_correg_linregs_all`); R `leaps::regsubsets`; Furnival &amp; Wilson (1974).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bestsubsets.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-bestsubsets.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-bestsubsets.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-bestsubsets.maxsize"></a>`maxSize` | `int option` |  |
| <a name="fld-bestsubsets.criterion"></a>`criterion` | `subset_criterion` |  |

### <a name="val-stepwiseregression"></a>`stepwiseRegression`

```sml
val stepwiseRegression : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.f64,
  direction : stepwise_direction,
  criterion : subset_criterion,
  maxSteps : int option
} -> stepwise_result
```

`stepwiseRegression spec` performs forward, backward, or bidirectional stepwise regression optimizing `criterion`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, insufficient observations, non-finite inputs, or limit violation.

**Equivalents** NAG `g02ee` (`nag_correg_linregm_fit_stepwise`); R `stats::step`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stepwiseregression.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-stepwiseregression.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-stepwiseregression.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-stepwiseregression.direction"></a>`direction` | `stepwise_direction` |  |
| <a name="fld-stepwiseregression.criterion"></a>`criterion` | `subset_criterion` |  |
| <a name="fld-stepwiseregression.maxsteps"></a>`maxSteps` | `int option` |  |

---

<sub>Generated by runedoc from lib/stats/multivar/stats\_multivar\_sig.sml; do not edit.</sub>
