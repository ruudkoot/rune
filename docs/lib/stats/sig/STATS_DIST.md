# signature STATS_DIST

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_DIST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 74 of 74 entries documented |
| Tests | not listed |
| Source | [lib/stats/stats\_dist\_sig.sml](../../../../lib/stats/stats_dist_sig.sml) |

## Synopsis

```sml
signature STATS_DIST
structure StatsDist :> STATS_DIST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsDist`](../str/StatsDist.md) | Extended and noncentral univariate distributions, distribution combinators ([`Truncated`](#con-truncated), [`Censored`](#con-censored), [`Mixture`](#con-mixture)), information theory and MLE/MoM fitting, multivariate distributions, and parametric copulas. | [lib/stats/stats\_dist.sml](../../../../lib/stats/stats_dist.sml) |

Extended and noncentral univariate distributions, distribution combinators
([`Truncated`](#con-truncated), [`Censored`](#con-censored), [`Mixture`](#con-mixture)), information theory and MLE/MoM fitting,
multivariate distributions, and parametric copulas.

## Contents

[Extended Univariate Distributions](#extended-univariate-distributions) &middot;
[Distribution Combinators (\`Truncated\`, \`Censored\`, \`Mixture\`)](#distribution-combinators-truncated-censored-mixture) &middot;
[Information Theory &amp; Parametric Fitting](#information-theory--parametric-fitting) &middot;
[Multivariate Distributions](#multivariate-distributions) &middot;
[Parametric Copulas](#parametric-copulas) &middot;
[Bivariate / Multivariate CDFs &amp; Special Test Distributions (\`G01\`)](#bivariate--multivariate-cdfs--special-test-distributions-g01)

## Interface

<pre>
signature STATS_DIST =
sig
  datatype <a href="#type-ext_t">ext_t</a> =
      <a href="#con-noncentralchisquare">NoncentralChiSquare</a> of {<a href="#fld-noncentralchisquare.df">df</a> : real, <a href="#fld-noncentralchisquare.ncp">ncp</a> : real}
    | <a href="#con-noncentralt">NoncentralT</a> of {<a href="#fld-noncentralt.df">df</a> : real, <a href="#fld-noncentralt.ncp">ncp</a> : real}
    | <a href="#con-noncentralf">NoncentralF</a> of {<a href="#fld-noncentralf.df1">df1</a> : real, <a href="#fld-noncentralf.df2">df2</a> : real, <a href="#fld-noncentralf.ncp">ncp</a> : real}
    | <a href="#con-betabinomial">BetaBinomial</a> of {<a href="#fld-betabinomial.n">n</a> : int, <a href="#fld-betabinomial.alpha">alpha</a> : real, <a href="#fld-betabinomial.beta">beta</a> : real}
    | <a href="#con-zeroinflatedpoisson">ZeroInflatedPoisson</a> of {<a href="#fld-zeroinflatedpoisson.pi0">pi0</a> : real, <a href="#fld-zeroinflatedpoisson.lambda">lambda</a> : real}
    | <a href="#con-zeroinflatednegbin">ZeroInflatedNegBin</a> of {<a href="#fld-zeroinflatednegbin.pi0">pi0</a> : real, <a href="#fld-zeroinflatednegbin.r">r</a> : real, <a href="#fld-zeroinflatednegbin.p">p</a> : real}
    | <a href="#con-gev">GEV</a> of {<a href="#fld-gev.loc">loc</a> : real, <a href="#fld-gev.scale">scale</a> : real, <a href="#fld-gev.shape">shape</a> : real}
    | <a href="#con-gpd">GPD</a> of {<a href="#fld-gpd.loc">loc</a> : real, <a href="#fld-gpd.scale">scale</a> : real, <a href="#fld-gpd.shape">shape</a> : real}
    | <a href="#con-skewnormal">SkewNormal</a> of {<a href="#fld-skewnormal.loc">loc</a> : real, <a href="#fld-skewnormal.scale">scale</a> : real, <a href="#fld-skewnormal.alpha">alpha</a> : real}
    | <a href="#con-vonmises">VonMises</a> of {<a href="#fld-vonmises.mu">mu</a> : real, <a href="#fld-vonmises.kappa">kappa</a> : real}
    | <a href="#con-loglogistic">LogLogistic</a> of {<a href="#fld-loglogistic.alpha">alpha</a> : real, <a href="#fld-loglogistic.beta">beta</a> : real}
    | <a href="#con-betaprime">BetaPrime</a> of {<a href="#fld-betaprime.alpha">alpha</a> : real, <a href="#fld-betaprime.beta">beta</a> : real}
  datatype <a href="#type-uni_t">uni_t</a> =
      <a href="#con-basecontinuous">BaseContinuous</a> of Dist.t
    | <a href="#con-basediscrete">BaseDiscrete</a> of Dist.discrete_t
    | <a href="#con-extdist">ExtDist</a> of ext_t
  datatype <a href="#type-comb_t">comb_t</a> =
      <a href="#con-truncated">Truncated</a> of {<a href="#fld-truncated.dist">dist</a> : uni_t, <a href="#fld-truncated.lower">lower</a> : real option, <a href="#fld-truncated.upper">upper</a> : real option}
    | <a href="#con-censored">Censored</a> of {<a href="#fld-censored.dist">dist</a> : uni_t, <a href="#fld-censored.lower">lower</a> : real option, <a href="#fld-censored.upper">upper</a> : real option}
    | <a href="#con-mixture">Mixture</a> of {<a href="#fld-mixture.weights">weights</a> : real vector, <a href="#fld-mixture.components">components</a> : uni_t vector}
  datatype <a href="#type-mv_t">mv_t</a> =
      <a href="#con-mvnormal">MvNormal</a> of {<a href="#fld-mvnormal.mean">mean</a> : Tensor.f64, <a href="#fld-mvnormal.chol">chol</a> : Tensor.f64}
    | <a href="#con-mvstudentt">MvStudentT</a> of {<a href="#fld-mvstudentt.df">df</a> : real, <a href="#fld-mvstudentt.mean">mean</a> : Tensor.f64, <a href="#fld-mvstudentt.chol">chol</a> : Tensor.f64}
    | <a href="#con-dirichlet">Dirichlet</a> of {<a href="#fld-dirichlet.alpha">alpha</a> : Tensor.f64}
    | <a href="#con-multinomial">Multinomial</a> of {<a href="#fld-multinomial.n">n</a> : int, <a href="#fld-multinomial.probs">probs</a> : Tensor.f64}
    | <a href="#con-dirichletmultinomial">DirichletMultinomial</a> of {<a href="#fld-dirichletmultinomial.n">n</a> : int, <a href="#fld-dirichletmultinomial.alpha">alpha</a> : Tensor.f64}
    | <a href="#con-wishart">Wishart</a> of {<a href="#fld-wishart.df">df</a> : real, <a href="#fld-wishart.scalechol">scaleChol</a> : Tensor.f64}
    | <a href="#con-invwishart">InvWishart</a> of {<a href="#fld-invwishart.df">df</a> : real, <a href="#fld-invwishart.scalechol">scaleChol</a> : Tensor.f64}
    | <a href="#con-lkjcholesky">LkjCholesky</a> of {<a href="#fld-lkjcholesky.dim">dim</a> : int, <a href="#fld-lkjcholesky.eta">eta</a> : real}
    | <a href="#con-matrixnormal">MatrixNormal</a> of {<a href="#fld-matrixnormal.mean">mean</a> : Tensor.f64, <a href="#fld-matrixnormal.rowchol">rowChol</a> : Tensor.f64, <a href="#fld-matrixnormal.colchol">colChol</a> : Tensor.f64}
  datatype <a href="#type-copula_family">copula_family</a> =
      <a href="#con-copulagaussian">CopulaGaussian</a>
    | <a href="#con-copulastudentt">CopulaStudentT</a>
    | <a href="#con-copulaclayton">CopulaClayton</a>
    | <a href="#con-copulagumbel">CopulaGumbel</a>
    | <a href="#con-copulafrank">CopulaFrank</a>
  datatype <a href="#type-copula_t">copula_t</a> =
      <a href="#con-gaussiancopula">GaussianCopula</a> of {<a href="#fld-gaussiancopula.corr">corr</a> : Tensor.f64}
    | <a href="#con-tcopula">TCopula</a> of {<a href="#fld-tcopula.df">df</a> : real, <a href="#fld-tcopula.corr">corr</a> : Tensor.f64}
    | <a href="#con-clayton">Clayton</a> of {<a href="#fld-clayton.theta">theta</a> : real}
    | <a href="#con-gumbel">Gumbel</a> of {<a href="#fld-gumbel.theta">theta</a> : real}
    | <a href="#con-frank">Frank</a> of {<a href="#fld-frank.theta">theta</a> : real}
  val <a href="#val-extpdf">extPdf</a> : ext_t -&gt; real -&gt; real
  val <a href="#val-extlogpdf">extLogPdf</a> : ext_t -&gt; real -&gt; real
  val <a href="#val-extpmf">extPmf</a> : ext_t -&gt; int -&gt; real
  val <a href="#val-extlogpmf">extLogPmf</a> : ext_t -&gt; int -&gt; real
  val <a href="#val-extcdf">extCdf</a> : ext_t -&gt; real -&gt; real
  val <a href="#val-extsf">extSf</a> : ext_t -&gt; real -&gt; real
  val <a href="#val-extquantile">extQuantile</a> : ext_t -&gt; real -&gt; real
  val <a href="#val-extmean">extMean</a> : ext_t -&gt; real option
  val <a href="#val-extvariance">extVariance</a> : ext_t -&gt; real option
  val <a href="#val-extsample">extSample</a> : ext_t -&gt; Random.gen -&gt; real * Random.gen
  val <a href="#val-extsamplen">extSampleN</a> : ext_t -&gt; int * Random.gen -&gt; RealVector.vector * Random.gen
  val <a href="#val-combpdf">combPdf</a> : comb_t -&gt; real -&gt; real
  val <a href="#val-comblogpdf">combLogPdf</a> : comb_t -&gt; real -&gt; real
  val <a href="#val-combcdf">combCdf</a> : comb_t -&gt; real -&gt; real
  val <a href="#val-combsf">combSf</a> : comb_t -&gt; real -&gt; real
  val <a href="#val-combquantile">combQuantile</a> : comb_t -&gt; real -&gt; real
  val <a href="#val-combmean">combMean</a> : comb_t -&gt; real option
  val <a href="#val-combvariance">combVariance</a> : comb_t -&gt; real option
  val <a href="#val-combsample">combSample</a> : comb_t -&gt; Random.gen -&gt; real * Random.gen
  val <a href="#val-combsamplen">combSampleN</a> : comb_t -&gt; int * Random.gen -&gt; RealVector.vector * Random.gen
  val <a href="#val-truncpdf">truncPdf</a> : {<a href="#fld-truncpdf.dist">dist</a> : uni_t, <a href="#fld-truncpdf.lower">lower</a> : real option, <a href="#fld-truncpdf.upper">upper</a> : real option} -&gt; real -&gt; real
  val <a href="#val-trunclogpdf">truncLogPdf</a> : {<a href="#fld-trunclogpdf.dist">dist</a> : uni_t, <a href="#fld-trunclogpdf.lower">lower</a> : real option, <a href="#fld-trunclogpdf.upper">upper</a> : real option} -&gt; real -&gt; real
  val <a href="#val-trunccdf">truncCdf</a> : {<a href="#fld-trunccdf.dist">dist</a> : uni_t, <a href="#fld-trunccdf.lower">lower</a> : real option, <a href="#fld-trunccdf.upper">upper</a> : real option} -&gt; real -&gt; real
  val <a href="#val-truncsf">truncSf</a> : {<a href="#fld-truncsf.dist">dist</a> : uni_t, <a href="#fld-truncsf.lower">lower</a> : real option, <a href="#fld-truncsf.upper">upper</a> : real option} -&gt; real -&gt; real
  val <a href="#val-truncquantile">truncQuantile</a> : {<a href="#fld-truncquantile.dist">dist</a> : uni_t, <a href="#fld-truncquantile.lower">lower</a> : real option, <a href="#fld-truncquantile.upper">upper</a> : real option} -&gt; real -&gt; real
  val <a href="#val-truncsample">truncSample</a> : {<a href="#fld-truncsample.dist">dist</a> : uni_t, <a href="#fld-truncsample.lower">lower</a> : real option, <a href="#fld-truncsample.upper">upper</a> : real option} -&gt; Random.gen -&gt; real * Random.gen
  val <a href="#val-truncsamplen">truncSampleN</a> : {<a href="#fld-truncsamplen.dist">dist</a> : uni_t, <a href="#fld-truncsamplen.lower">lower</a> : real option, <a href="#fld-truncsamplen.upper">upper</a> : real option} -&gt; int * Random.gen -&gt; RealVector.vector * Random.gen
  val <a href="#val-censorpdf">censorPdf</a> : {<a href="#fld-censorpdf.dist">dist</a> : uni_t, <a href="#fld-censorpdf.lower">lower</a> : real option, <a href="#fld-censorpdf.upper">upper</a> : real option} -&gt; real -&gt; real
  val <a href="#val-censorlogpdf">censorLogPdf</a> : {<a href="#fld-censorlogpdf.dist">dist</a> : uni_t, <a href="#fld-censorlogpdf.lower">lower</a> : real option, <a href="#fld-censorlogpdf.upper">upper</a> : real option} -&gt; real -&gt; real
  val <a href="#val-censorcdf">censorCdf</a> : {<a href="#fld-censorcdf.dist">dist</a> : uni_t, <a href="#fld-censorcdf.lower">lower</a> : real option, <a href="#fld-censorcdf.upper">upper</a> : real option} -&gt; real -&gt; real
  val <a href="#val-censorsf">censorSf</a> : {<a href="#fld-censorsf.dist">dist</a> : uni_t, <a href="#fld-censorsf.lower">lower</a> : real option, <a href="#fld-censorsf.upper">upper</a> : real option} -&gt; real -&gt; real
  val <a href="#val-censorsample">censorSample</a> : {<a href="#fld-censorsample.dist">dist</a> : uni_t, <a href="#fld-censorsample.lower">lower</a> : real option, <a href="#fld-censorsample.upper">upper</a> : real option} -&gt; Random.gen -&gt; real * Random.gen
  val <a href="#val-censorsamplen">censorSampleN</a> : {<a href="#fld-censorsamplen.dist">dist</a> : uni_t, <a href="#fld-censorsamplen.lower">lower</a> : real option, <a href="#fld-censorsamplen.upper">upper</a> : real option} -&gt; int * Random.gen -&gt; RealVector.vector * Random.gen
  val <a href="#val-mixturepdf">mixturePdf</a> : {<a href="#fld-mixturepdf.weights">weights</a> : real vector, <a href="#fld-mixturepdf.components">components</a> : uni_t vector} -&gt; real -&gt; real
  val <a href="#val-mixturelogpdf">mixtureLogPdf</a> : {<a href="#fld-mixturelogpdf.weights">weights</a> : real vector, <a href="#fld-mixturelogpdf.components">components</a> : uni_t vector} -&gt; real -&gt; real
  val <a href="#val-mixturecdf">mixtureCdf</a> : {<a href="#fld-mixturecdf.weights">weights</a> : real vector, <a href="#fld-mixturecdf.components">components</a> : uni_t vector} -&gt; real -&gt; real
  val <a href="#val-mixturesf">mixtureSf</a> : {<a href="#fld-mixturesf.weights">weights</a> : real vector, <a href="#fld-mixturesf.components">components</a> : uni_t vector} -&gt; real -&gt; real
  val <a href="#val-mixturequantile">mixtureQuantile</a> : {<a href="#fld-mixturequantile.weights">weights</a> : real vector, <a href="#fld-mixturequantile.components">components</a> : uni_t vector} -&gt; real -&gt; real
  val <a href="#val-mixturemean">mixtureMean</a> : {<a href="#fld-mixturemean.weights">weights</a> : real vector, <a href="#fld-mixturemean.components">components</a> : uni_t vector} -&gt; real option
  val <a href="#val-mixturevariance">mixtureVariance</a> : {<a href="#fld-mixturevariance.weights">weights</a> : real vector, <a href="#fld-mixturevariance.components">components</a> : uni_t vector} -&gt; real option
  val <a href="#val-mixturesample">mixtureSample</a> : {<a href="#fld-mixturesample.weights">weights</a> : real vector, <a href="#fld-mixturesample.components">components</a> : uni_t vector} -&gt; Random.gen -&gt; real * Random.gen
  val <a href="#val-mixturesamplen">mixtureSampleN</a> : {<a href="#fld-mixturesamplen.weights">weights</a> : real vector, <a href="#fld-mixturesamplen.components">components</a> : uni_t vector} -&gt; int * Random.gen -&gt; RealVector.vector * Random.gen
  val <a href="#val-entropy">entropy</a> : uni_t -&gt; real
  val <a href="#val-kldivergence">klDivergence</a> : uni_t * uni_t -&gt; real
  val <a href="#val-mlefit">mleFit</a> : string -&gt; RealVector.vector -&gt; {
    <a href="#fld-mlefit.dist">dist</a> : Dist.t,
    <a href="#fld-mlefit.params">params</a> : real vector,
    <a href="#fld-mlefit.se">se</a> : real vector,
    <a href="#fld-mlefit.loglik">logLik</a> : real,
    <a href="#fld-mlefit.aic">aic</a> : real,
    <a href="#fld-mlefit.bic">bic</a> : real,
    <a href="#fld-mlefit.converged">converged</a> : bool
  }
  val <a href="#val-momfit">momFit</a> : string -&gt; RealVector.vector -&gt; {
    <a href="#fld-momfit.dist">dist</a> : Dist.t,
    <a href="#fld-momfit.params">params</a> : real vector
  }
  val <a href="#val-mvlogpdf">mvLogPdf</a> : mv_t -&gt; Tensor.f64 -&gt; real
  val <a href="#val-mvpdf">mvPdf</a> : mv_t -&gt; Tensor.f64 -&gt; real
  val <a href="#val-mvsample">mvSample</a> : mv_t -&gt; Random.gen -&gt; Tensor.f64 * Random.gen
  val <a href="#val-mvsamplen">mvSampleN</a> : mv_t -&gt; int * Random.gen -&gt; Tensor.f64 * Random.gen
  val <a href="#val-mvmean">mvMean</a> : mv_t -&gt; Tensor.f64 option
  val <a href="#val-mvcov">mvCov</a> : mv_t -&gt; Tensor.f64 option
  val <a href="#val-copulalogpdf">copulaLogPdf</a> : copula_t -&gt; Tensor.f64 -&gt; real
  val <a href="#val-copulapdf">copulaPdf</a> : copula_t -&gt; Tensor.f64 -&gt; real
  val <a href="#val-copulacdf">copulaCdf</a> : copula_t -&gt; Tensor.f64 -&gt; real
  val <a href="#val-samplecopula">sampleCopula</a> : copula_t -&gt; int * Random.gen -&gt; Tensor.f64 * Random.gen
  val <a href="#val-tautotheta">tauToTheta</a> : copula_family * real -&gt; real
  val <a href="#val-thetatotau">thetaToTau</a> : copula_t -&gt; real
  val <a href="#val-fitcopula">fitCopula</a> : copula_family -&gt; Tensor.f64 -&gt; copula_t
  val <a href="#val-bivnormalcdf">bivNormalCdf</a> : {<a href="#fld-bivnormalcdf.x">x</a> : real, <a href="#fld-bivnormalcdf.y">y</a> : real, <a href="#fld-bivnormalcdf.rho">rho</a> : real} -&gt; real
  val <a href="#val-mvnormalcdf">mvNormalCdf</a> : {
    <a href="#fld-mvnormalcdf.limits">limits</a> : StatsLimits.t,
    <a href="#fld-mvnormalcdf.lower">lower</a> : RealVector.vector,
    <a href="#fld-mvnormalcdf.upper">upper</a> : RealVector.vector,
    <a href="#fld-mvnormalcdf.mean">mean</a> : RealVector.vector,
    <a href="#fld-mvnormalcdf.cov">cov</a> : Tensor.f64,
    <a href="#fld-mvnormalcdf.nsamples">nSamples</a> : int,
    <a href="#fld-mvnormalcdf.nshifts">nShifts</a> : int,
    <a href="#fld-mvnormalcdf.rng">rng</a> : Random.gen
  } -&gt; StatsMvProb.mv_prob_result
  val <a href="#val-mvstudenttcdf">mvStudentTCdf</a> : {
    <a href="#fld-mvstudenttcdf.limits">limits</a> : StatsLimits.t,
    <a href="#fld-mvstudenttcdf.df">df</a> : real,
    <a href="#fld-mvstudenttcdf.lower">lower</a> : RealVector.vector,
    <a href="#fld-mvstudenttcdf.upper">upper</a> : RealVector.vector,
    <a href="#fld-mvstudenttcdf.mean">mean</a> : RealVector.vector,
    <a href="#fld-mvstudenttcdf.scale">scale</a> : Tensor.f64,
    <a href="#fld-mvstudenttcdf.nsamples">nSamples</a> : int,
    <a href="#fld-mvstudenttcdf.nshifts">nShifts</a> : int,
    <a href="#fld-mvstudenttcdf.rng">rng</a> : Random.gen
  } -&gt; StatsMvProb.mv_prob_result
  val <a href="#val-studentizedrangecdf">studentizedRangeCdf</a> : {<a href="#fld-studentizedrangecdf.q">q</a> : real, <a href="#fld-studentizedrangecdf.ngroups">nGroups</a> : int, <a href="#fld-studentizedrangecdf.df">df</a> : real} -&gt; real
  val <a href="#val-studentizedrangequantile">studentizedRangeQuantile</a> : {<a href="#fld-studentizedrangequantile.p">p</a> : real, <a href="#fld-studentizedrangequantile.ngroups">nGroups</a> : int, <a href="#fld-studentizedrangequantile.df">df</a> : real} -&gt; real
  val <a href="#val-ksdistcdf">ksDistCdf</a> : {<a href="#fld-ksdistcdf.n">n</a> : int, <a href="#fld-ksdistcdf.d">d</a> : real} -&gt; real
  val <a href="#val-ksdistsf">ksDistSf</a> : {<a href="#fld-ksdistsf.n">n</a> : int, <a href="#fld-ksdistsf.d">d</a> : real} -&gt; real
  val <a href="#val-andersondarlingcdf">andersonDarlingCdf</a> : {<a href="#fld-andersondarlingcdf.n">n</a> : int option, <a href="#fld-andersondarlingcdf.a2">a2</a> : real} -&gt; real
  val <a href="#val-andersondarlingsf">andersonDarlingSf</a> : {<a href="#fld-andersondarlingsf.n">n</a> : int option, <a href="#fld-andersondarlingsf.a2">a2</a> : real} -&gt; real
end
</pre>

### <a name="type-ext_t"></a>`ext_t`

```sml
datatype ext_t =
    NoncentralChiSquare of {df : real, ncp : real}
  | NoncentralT of {df : real, ncp : real}
  | NoncentralF of {df1 : real, df2 : real, ncp : real}
  | BetaBinomial of {n : int, alpha : real, beta : real}
  | ZeroInflatedPoisson of {pi0 : real, lambda : real}
  | ZeroInflatedNegBin of {pi0 : real, r : real, p : real}
  | GEV of {loc : real, scale : real, shape : real}
  | GPD of {loc : real, scale : real, shape : real}
  | SkewNormal of {loc : real, scale : real, alpha : real}
  | VonMises of {mu : real, kappa : real}
  | LogLogistic of {alpha : real, beta : real}
  | BetaPrime of {alpha : real, beta : real}
```

Extended continuous and discrete univariate probability distribution families.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noncentralchisquare"></a>`NoncentralChiSquare` | `{df : real, ncp : real}` | Noncentral chi-square with degrees of freedom `df > 0` and noncentrality `ncp >= 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noncentralchisquare.df"></a>`df` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noncentralchisquare.ncp"></a>`ncp` | `real` |  |
| <a name="con-noncentralt"></a>`NoncentralT` | `{df : real, ncp : real}` | Noncentral Student's t with `df > 0` and finite noncentrality `ncp`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noncentralt.df"></a>`df` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noncentralt.ncp"></a>`ncp` | `real` |  |
| <a name="con-noncentralf"></a>`NoncentralF` | `{df1 : real, df2 : real, ncp : real}` | Noncentral Fisher F with `df1 > 0`, `df2 > 0`, and `ncp >= 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noncentralf.df1"></a>`df1` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noncentralf.df2"></a>`df2` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noncentralf.ncp"></a>`ncp` | `real` |  |
| <a name="con-betabinomial"></a>`BetaBinomial` | `{n : int, alpha : real, beta : real}` | Discrete Beta-Binomial on `{0, ..., n}` with `n >= 0`, `alpha > 0`, `beta > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-betabinomial.n"></a>`n` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-betabinomial.alpha"></a>`alpha` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-betabinomial.beta"></a>`beta` | `real` |  |
| <a name="con-zeroinflatedpoisson"></a>`ZeroInflatedPoisson` | `{pi0 : real, lambda : real}` | Discrete zero-inflated Poisson with structural zero prob `pi0 in [0, 1]` and `lambda >= 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zeroinflatedpoisson.pi0"></a>`pi0` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zeroinflatedpoisson.lambda"></a>`lambda` | `real` |  |
| <a name="con-zeroinflatednegbin"></a>`ZeroInflatedNegBin` | `{pi0 : real, r : real, p : real}` | Discrete zero-inflated negative binomial with `pi0 in [0, 1]`, `r > 0`, `p in (0, 1]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zeroinflatednegbin.pi0"></a>`pi0` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zeroinflatednegbin.r"></a>`r` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zeroinflatednegbin.p"></a>`p` | `real` |  |
| <a name="con-gev"></a>`GEV` | `{loc : real, scale : real, shape : real}` | Generalized extreme value (`shape = xi`, `scale > 0`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gev.loc"></a>`loc` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gev.scale"></a>`scale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gev.shape"></a>`shape` | `real` |  |
| <a name="con-gpd"></a>`GPD` | `{loc : real, scale : real, shape : real}` | Generalized Pareto (`shape = xi`, `scale > 0`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gpd.loc"></a>`loc` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gpd.scale"></a>`scale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gpd.shape"></a>`shape` | `real` |  |
| <a name="con-skewnormal"></a>`SkewNormal` | `{loc : real, scale : real, alpha : real}` | Azzalini skew-normal with `loc`, `scale > 0`, and slant `alpha`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skewnormal.loc"></a>`loc` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skewnormal.scale"></a>`scale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skewnormal.alpha"></a>`alpha` | `real` |  |
| <a name="con-vonmises"></a>`VonMises` | `{mu : real, kappa : real}` | Circular von Mises on `[mu - pi, mu + pi]` with `kappa >= 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vonmises.mu"></a>`mu` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vonmises.kappa"></a>`kappa` | `real` |  |
| <a name="con-loglogistic"></a>`LogLogistic` | `{alpha : real, beta : real}` | Log-logistic (Fisk) on `(0, +inf)` with scale `alpha > 0` and shape `beta > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-loglogistic.alpha"></a>`alpha` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-loglogistic.beta"></a>`beta` | `real` |  |
| <a name="con-betaprime"></a>`BetaPrime` | `{alpha : real, beta : real}` | Beta-prime (inverted beta) on `(0, +inf)` with `alpha > 0`, `beta > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-betaprime.alpha"></a>`alpha` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-betaprime.beta"></a>`beta` | `real` |  |

### <a name="type-uni_t"></a>`uni_t`

```sml
datatype uni_t =
    BaseContinuous of Dist.t
  | BaseDiscrete of Dist.discrete_t
  | ExtDist of ext_t
```

Unified univariate distribution wrapper over [`Dist.t`](../../stats-core/sig/DIST.md#type-t), [`Dist.discrete_t`](../../stats-core/sig/DIST.md#type-discrete_t), and [`ext_t`](#type-ext_t).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-basecontinuous"></a>`BaseContinuous` | `Dist.t` | Base continuous distribution from `Dist`. |
| <a name="con-basediscrete"></a>`BaseDiscrete` | `Dist.discrete_t` | Base discrete distribution from `Dist`. |
| <a name="con-extdist"></a>`ExtDist` | `ext_t` | Extended univariate distribution from [`StatsDist`](../str/StatsDist.md). |

### <a name="type-comb_t"></a>`comb_t`

```sml
datatype comb_t =
    Truncated of {dist : uni_t, lower : real option, upper : real option}
  | Censored of {dist : uni_t, lower : real option, upper : real option}
  | Mixture of {weights : real vector, components : uni_t vector}
```

Distribution combinator constructing truncated, censored, or finite mixture models.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-truncated"></a>`Truncated` | `{dist : uni_t, lower : real option, upper : real option}` | Distribution conditioned on `[lower, upper]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-truncated.dist"></a>`dist` | `uni_t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-truncated.lower"></a>`lower` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-truncated.upper"></a>`upper` | `real option` |  |
| <a name="con-censored"></a>`Censored` | `{dist : uni_t, lower : real option, upper : real option}` | Distribution clamped to `[lower, upper]` with boundary point masses. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-censored.dist"></a>`dist` | `uni_t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-censored.lower"></a>`lower` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-censored.upper"></a>`upper` | `real option` |  |
| <a name="con-mixture"></a>`Mixture` | `{weights : real vector, components : uni_t vector}` | Finite convex mixture of univariate components. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mixture.weights"></a>`weights` | `real vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mixture.components"></a>`components` | `uni_t vector` |  |

### <a name="type-mv_t"></a>`mv_t`

```sml
datatype mv_t =
    MvNormal of {mean : Tensor.f64, chol : Tensor.f64}
  | MvStudentT of {df : real, mean : Tensor.f64, chol : Tensor.f64}
  | Dirichlet of {alpha : Tensor.f64}
  | Multinomial of {n : int, probs : Tensor.f64}
  | DirichletMultinomial of {n : int, alpha : Tensor.f64}
  | Wishart of {df : real, scaleChol : Tensor.f64}
  | InvWishart of {df : real, scaleChol : Tensor.f64}
  | LkjCholesky of {dim : int, eta : real}
  | MatrixNormal of {mean : Tensor.f64, rowChol : Tensor.f64, colChol : Tensor.f64}
```

Multivariate probability distribution families over vectors and SPD/correlation matrices.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mvnormal"></a>`MvNormal` | `{mean : Tensor.f64, chol : Tensor.f64}` | Multivariate normal parameterized by `mean` `[d]` and lower Cholesky `chol` `[d, d]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mvnormal.mean"></a>`mean` | `Tensor.f64` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mvnormal.chol"></a>`chol` | `Tensor.f64` |  |
| <a name="con-mvstudentt"></a>`MvStudentT` | `{df : real, mean : Tensor.f64, chol : Tensor.f64}` | Multivariate Student's t with `df > 0`, `mean`, and lower scale Cholesky `chol`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mvstudentt.df"></a>`df` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mvstudentt.mean"></a>`mean` | `Tensor.f64` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mvstudentt.chol"></a>`chol` | `Tensor.f64` |  |
| <a name="con-dirichlet"></a>`Dirichlet` | `{alpha : Tensor.f64}` | Dirichlet distribution on the open simplex with concentration `alpha > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dirichlet.alpha"></a>`alpha` | `Tensor.f64` |  |
| <a name="con-multinomial"></a>`Multinomial` | `{n : int, probs : Tensor.f64}` | Multinomial distribution for `n >= 0` trials and probability vector `probs`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-multinomial.n"></a>`n` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-multinomial.probs"></a>`probs` | `Tensor.f64` |  |
| <a name="con-dirichletmultinomial"></a>`DirichletMultinomial` | `{n : int, alpha : Tensor.f64}` | Compound Dirichlet-Multinomial for `n >= 0` trials and concentration `alpha > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dirichletmultinomial.n"></a>`n` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dirichletmultinomial.alpha"></a>`alpha` | `Tensor.f64` |  |
| <a name="con-wishart"></a>`Wishart` | `{df : real, scaleChol : Tensor.f64}` | Wishart distribution on `[d, d]` SPD matrices with `df > d - 1` and lower Cholesky `scaleChol`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wishart.df"></a>`df` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wishart.scalechol"></a>`scaleChol` | `Tensor.f64` |  |
| <a name="con-invwishart"></a>`InvWishart` | `{df : real, scaleChol : Tensor.f64}` | Inverse-Wishart distribution on `[d, d]` SPD matrices with `df > d - 1` and `scaleChol`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-invwishart.df"></a>`df` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-invwishart.scalechol"></a>`scaleChol` | `Tensor.f64` |  |
| <a name="con-lkjcholesky"></a>`LkjCholesky` | `{dim : int, eta : real}` | LKJ prior on `[dim, dim]` lower-triangular correlation Cholesky factors (`eta > 0`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lkjcholesky.dim"></a>`dim` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lkjcholesky.eta"></a>`eta` | `real` |  |
| <a name="con-matrixnormal"></a>`MatrixNormal` | `{mean : Tensor.f64, rowChol : Tensor.f64, colChol : Tensor.f64}` | Matrix normal on `[n, p]` matrices with `mean`, `rowChol` `[n, n]`, and `colChol` `[p, p]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-matrixnormal.mean"></a>`mean` | `Tensor.f64` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-matrixnormal.rowchol"></a>`rowChol` | `Tensor.f64` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-matrixnormal.colchol"></a>`colChol` | `Tensor.f64` |  |

### <a name="type-copula_family"></a>`copula_family`

```sml
datatype copula_family =
    CopulaGaussian
  | CopulaStudentT
  | CopulaClayton
  | CopulaGumbel
  | CopulaFrank
```

Parametric copula family identifier used for fitting and Kendall's tau conversion.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-copulagaussian"></a>`CopulaGaussian` |  | Gaussian copula family. |
| <a name="con-copulastudentt"></a>`CopulaStudentT` |  | Student's t copula family. |
| <a name="con-copulaclayton"></a>`CopulaClayton` |  | Bivariate Clayton Archimedean copula (`theta > 0`). |
| <a name="con-copulagumbel"></a>`CopulaGumbel` |  | Bivariate Gumbel-Hougaard Archimedean copula (`theta >= 1`). |
| <a name="con-copulafrank"></a>`CopulaFrank` |  | Bivariate Frank Archimedean copula (`theta <> 0`). |

### <a name="type-copula_t"></a>`copula_t`

```sml
datatype copula_t =
    GaussianCopula of {corr : Tensor.f64}
  | TCopula of {df : real, corr : Tensor.f64}
  | Clayton of {theta : real}
  | Gumbel of {theta : real}
  | Frank of {theta : real}
```

Fitted or parameterized copula model on `[0, 1]^d`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gaussiancopula"></a>`GaussianCopula` | `{corr : Tensor.f64}` | `d`\-dimensional Gaussian copula with correlation matrix `corr`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gaussiancopula.corr"></a>`corr` | `Tensor.f64` |  |
| <a name="con-tcopula"></a>`TCopula` | `{df : real, corr : Tensor.f64}` | `d`\-dimensional Student's t copula with `df > 0` and correlation matrix `corr`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tcopula.df"></a>`df` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tcopula.corr"></a>`corr` | `Tensor.f64` |  |
| <a name="con-clayton"></a>`Clayton` | `{theta : real}` | Bivariate Clayton copula with dependence parameter `theta > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clayton.theta"></a>`theta` | `real` |  |
| <a name="con-gumbel"></a>`Gumbel` | `{theta : real}` | Bivariate Gumbel copula with dependence parameter `theta >= 1`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gumbel.theta"></a>`theta` | `real` |  |
| <a name="con-frank"></a>`Frank` | `{theta : real}` | Bivariate Frank copula with non-zero dependence parameter `theta`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frank.theta"></a>`theta` | `real` |  |

## Extended Univariate Distributions

### <a name="val-extpdf"></a>`extPdf`

```sml
val extPdf : ext_t -> real -> real
```

`extPdf d x` evaluates the density (or PMF at integer `x` for discrete families) of `d`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the parameters of `d` are invalid.

**Example** `Real.abs (extPdf (SkewNormal {loc = 0.0, scale = 1.0, alpha = 0.0}) 0.0 - 1.0 / Math.sqrt (2.0 * Math.pi)) < 1.0e~13`

### <a name="val-extlogpdf"></a>`extLogPdf`

```sml
val extLogPdf : ext_t -> real -> real
```

`extLogPdf d x` evaluates the natural log-density (or log-PMF) of `d` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the parameters of `d` are invalid.

### <a name="val-extpmf"></a>`extPmf`

```sml
val extPmf : ext_t -> int -> real
```

`extPmf d k` evaluates the probability mass function of discrete extended family `d` at integer `k`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` is invalid or is a continuous extended family.

### <a name="val-extlogpmf"></a>`extLogPmf`

```sml
val extLogPmf : ext_t -> int -> real
```

`extLogPmf d k` evaluates the natural log-PMF of discrete extended family `d` at integer `k`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` is invalid or is a continuous extended family.

### <a name="val-extcdf"></a>`extCdf`

```sml
val extCdf : ext_t -> real -> real
```

`extCdf d x` evaluates the cumulative distribution function `P(X <= x)` of `d` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the parameters of `d` are invalid.

**Example** `Real.abs (extCdf (SkewNormal {loc = 0.0, scale = 1.0, alpha = 0.0}) 0.0 - 0.5) < 1.0e~14`

### <a name="val-extsf"></a>`extSf`

```sml
val extSf : ext_t -> real -> real
```

`extSf d x` evaluates the survival function `P(X > x)` of `d` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the parameters of `d` are invalid.

### <a name="val-extquantile"></a>`extQuantile`

```sml
val extQuantile : ext_t -> real -> real
```

`extQuantile d p` evaluates the quantile (inverse CDF) of `d` at probability `p in [0, 1]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` is invalid, `p` is outside `[0, 1]`, or `p = 1.0` on unbounded discrete support.

**Example** `Real.abs (extQuantile (LogLogistic {alpha = 2.0, beta = 3.0}) 0.5 - 2.0) < 1.0e~12`

### <a name="val-extmean"></a>`extMean`

```sml
val extMean : ext_t -> real option
```

`extMean d` returns `SOME` of the finite mean of `d`, or `NONE` when infinite or undefined.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the parameters of `d` are invalid.

**Example** `Real.abs (Option.valOf (extMean (NoncentralChiSquare {df = 4.0, ncp = 3.0})) - 7.0) < 1.0e~14`

### <a name="val-extvariance"></a>`extVariance`

```sml
val extVariance : ext_t -> real option
```

`extVariance d` returns `SOME` of the finite variance of `d`, or `NONE` when infinite or undefined.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the parameters of `d` are invalid.

### <a name="val-extsample"></a>`extSample`

```sml
val extSample : ext_t -> Random.gen -> real * Random.gen
```

`extSample d g` draws one variate from `d` and advances generator `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the parameters of `d` are invalid.

### <a name="val-extsamplen"></a>`extSampleN`

```sml
val extSampleN : ext_t -> int * Random.gen -> RealVector.vector * Random.gen
```

`extSampleN d (n, g)` draws `n` variates from `d` and advances generator `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` is invalid, `n < 0`, or `n` exceeds `maxSamples`.

## Distribution Combinators (\`Truncated\`, \`Censored\`, \`Mixture\`)

### <a name="val-combpdf"></a>`combPdf`

```sml
val combPdf : comb_t -> real -> real
```

`combPdf c x` evaluates the PDF/PMF of combinator distribution `c` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the combinator parameters or underlying distribution are invalid.

### <a name="val-comblogpdf"></a>`combLogPdf`

```sml
val combLogPdf : comb_t -> real -> real
```

`combLogPdf c x` evaluates the log-PDF/log-PMF of combinator distribution `c` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the combinator parameters or underlying distribution are invalid.

### <a name="val-combcdf"></a>`combCdf`

```sml
val combCdf : comb_t -> real -> real
```

`combCdf c x` evaluates the CDF `P(X <= x)` of combinator distribution `c` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the combinator parameters or underlying distribution are invalid.

### <a name="val-combsf"></a>`combSf`

```sml
val combSf : comb_t -> real -> real
```

`combSf c x` evaluates the survival function `P(X > x)` of combinator distribution `c` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the combinator parameters or underlying distribution are invalid.

### <a name="val-combquantile"></a>`combQuantile`

```sml
val combQuantile : comb_t -> real -> real
```

`combQuantile c p` evaluates the quantile of combinator distribution `c` at `p in [0, 1]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `c` is invalid or `p` is outside `[0, 1]`.

### <a name="val-combmean"></a>`combMean`

```sml
val combMean : comb_t -> real option
```

`combMean c` returns `SOME` of the finite mean of `c`, or `NONE` when unavailable or infinite.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the combinator parameters or underlying distribution are invalid.

### <a name="val-combvariance"></a>`combVariance`

```sml
val combVariance : comb_t -> real option
```

`combVariance c` returns `SOME` of the finite variance of `c`, or `NONE` when unavailable or infinite.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the combinator parameters or underlying distribution are invalid.

### <a name="val-combsample"></a>`combSample`

```sml
val combSample : comb_t -> Random.gen -> real * Random.gen
```

`combSample c g` draws one variate from combinator distribution `c` and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the combinator parameters or underlying distribution are invalid.

### <a name="val-combsamplen"></a>`combSampleN`

```sml
val combSampleN : comb_t -> int * Random.gen -> RealVector.vector * Random.gen
```

`combSampleN c (n, g)` draws `n` variates from combinator distribution `c` and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `c` is invalid, `n < 0`, or `n` exceeds `maxSamples`.

### <a name="val-truncpdf"></a>`truncPdf`

```sml
val truncPdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real
```

`truncPdf spec x` evaluates the PDF/PMF of `dist` truncated to `[lower, upper]` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if truncation bounds or `dist` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncpdf.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-truncpdf.lower"></a>`lower` | `real option` |  |
| <a name="fld-truncpdf.upper"></a>`upper` | `real option` |  |

### <a name="val-trunclogpdf"></a>`truncLogPdf`

```sml
val truncLogPdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real
```

`truncLogPdf spec x` evaluates the log-PDF/PMF of `dist` truncated to `[lower, upper]` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if truncation bounds or `dist` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trunclogpdf.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-trunclogpdf.lower"></a>`lower` | `real option` |  |
| <a name="fld-trunclogpdf.upper"></a>`upper` | `real option` |  |

### <a name="val-trunccdf"></a>`truncCdf`

```sml
val truncCdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real
```

`truncCdf spec x` evaluates the CDF of `dist` truncated to `[lower, upper]` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if truncation bounds or `dist` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trunccdf.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-trunccdf.lower"></a>`lower` | `real option` |  |
| <a name="fld-trunccdf.upper"></a>`upper` | `real option` |  |

### <a name="val-truncsf"></a>`truncSf`

```sml
val truncSf : {dist : uni_t, lower : real option, upper : real option} -> real -> real
```

`truncSf spec x` evaluates the survival function of `dist` truncated to `[lower, upper]` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if truncation bounds or `dist` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncsf.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-truncsf.lower"></a>`lower` | `real option` |  |
| <a name="fld-truncsf.upper"></a>`upper` | `real option` |  |

### <a name="val-truncquantile"></a>`truncQuantile`

```sml
val truncQuantile : {dist : uni_t, lower : real option, upper : real option} -> real -> real
```

`truncQuantile spec p` evaluates the quantile of `dist` truncated to `[lower, upper]` at `p in [0, 1]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if truncation bounds, `dist`, or `p` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncquantile.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-truncquantile.lower"></a>`lower` | `real option` |  |
| <a name="fld-truncquantile.upper"></a>`upper` | `real option` |  |

### <a name="val-truncsample"></a>`truncSample`

```sml
val truncSample : {dist : uni_t, lower : real option, upper : real option} -> Random.gen -> real * Random.gen
```

`truncSample spec g` draws one variate from `dist` truncated to `[lower, upper]` and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if truncation bounds or `dist` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncsample.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-truncsample.lower"></a>`lower` | `real option` |  |
| <a name="fld-truncsample.upper"></a>`upper` | `real option` |  |

### <a name="val-truncsamplen"></a>`truncSampleN`

```sml
val truncSampleN : {dist : uni_t, lower : real option, upper : real option} -> int * Random.gen -> RealVector.vector * Random.gen
```

`truncSampleN spec (n, g)` draws `n` variates from `dist` truncated to `[lower, upper]` and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if bounds, `dist`, or `n` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncsamplen.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-truncsamplen.lower"></a>`lower` | `real option` |  |
| <a name="fld-truncsamplen.upper"></a>`upper` | `real option` |  |

### <a name="val-censorpdf"></a>`censorPdf`

```sml
val censorPdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real
```

`censorPdf spec x` evaluates the density/probability mass of `dist` censored to `[lower, upper]` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if censoring bounds or `dist` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-censorpdf.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-censorpdf.lower"></a>`lower` | `real option` |  |
| <a name="fld-censorpdf.upper"></a>`upper` | `real option` |  |

### <a name="val-censorlogpdf"></a>`censorLogPdf`

```sml
val censorLogPdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real
```

`censorLogPdf spec x` evaluates the log-density/log-mass of `dist` censored to `[lower, upper]` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if censoring bounds or `dist` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-censorlogpdf.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-censorlogpdf.lower"></a>`lower` | `real option` |  |
| <a name="fld-censorlogpdf.upper"></a>`upper` | `real option` |  |

### <a name="val-censorcdf"></a>`censorCdf`

```sml
val censorCdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real
```

`censorCdf spec x` evaluates the CDF of `dist` censored to `[lower, upper]` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if censoring bounds or `dist` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-censorcdf.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-censorcdf.lower"></a>`lower` | `real option` |  |
| <a name="fld-censorcdf.upper"></a>`upper` | `real option` |  |

### <a name="val-censorsf"></a>`censorSf`

```sml
val censorSf : {dist : uni_t, lower : real option, upper : real option} -> real -> real
```

`censorSf spec x` evaluates the survival function of `dist` censored to `[lower, upper]` at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if censoring bounds or `dist` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-censorsf.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-censorsf.lower"></a>`lower` | `real option` |  |
| <a name="fld-censorsf.upper"></a>`upper` | `real option` |  |

### <a name="val-censorsample"></a>`censorSample`

```sml
val censorSample : {dist : uni_t, lower : real option, upper : real option} -> Random.gen -> real * Random.gen
```

`censorSample spec g` draws one variate from `dist` censored to `[lower, upper]` and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if censoring bounds or `dist` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-censorsample.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-censorsample.lower"></a>`lower` | `real option` |  |
| <a name="fld-censorsample.upper"></a>`upper` | `real option` |  |

### <a name="val-censorsamplen"></a>`censorSampleN`

```sml
val censorSampleN : {dist : uni_t, lower : real option, upper : real option} -> int * Random.gen -> RealVector.vector * Random.gen
```

`censorSampleN spec (n, g)` draws `n` variates from `dist` censored to `[lower, upper]` and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if bounds, `dist`, or `n` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-censorsamplen.dist"></a>`dist` | `uni_t` |  |
| <a name="fld-censorsamplen.lower"></a>`lower` | `real option` |  |
| <a name="fld-censorsamplen.upper"></a>`upper` | `real option` |  |

### <a name="val-mixturepdf"></a>`mixturePdf`

```sml
val mixturePdf : {weights : real vector, components : uni_t vector} -> real -> real
```

`mixturePdf spec x` evaluates the finite mixture PDF/PMF at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if mixture weights or components are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mixturepdf.weights"></a>`weights` | `real vector` |  |
| <a name="fld-mixturepdf.components"></a>`components` | `uni_t vector` |  |

### <a name="val-mixturelogpdf"></a>`mixtureLogPdf`

```sml
val mixtureLogPdf : {weights : real vector, components : uni_t vector} -> real -> real
```

`mixtureLogPdf spec x` evaluates the finite mixture log-PDF/log-PMF at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if mixture weights or components are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mixturelogpdf.weights"></a>`weights` | `real vector` |  |
| <a name="fld-mixturelogpdf.components"></a>`components` | `uni_t vector` |  |

### <a name="val-mixturecdf"></a>`mixtureCdf`

```sml
val mixtureCdf : {weights : real vector, components : uni_t vector} -> real -> real
```

`mixtureCdf spec x` evaluates the finite mixture CDF at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if mixture weights or components are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mixturecdf.weights"></a>`weights` | `real vector` |  |
| <a name="fld-mixturecdf.components"></a>`components` | `uni_t vector` |  |

### <a name="val-mixturesf"></a>`mixtureSf`

```sml
val mixtureSf : {weights : real vector, components : uni_t vector} -> real -> real
```

`mixtureSf spec x` evaluates the finite mixture survival function at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if mixture weights or components are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mixturesf.weights"></a>`weights` | `real vector` |  |
| <a name="fld-mixturesf.components"></a>`components` | `uni_t vector` |  |

### <a name="val-mixturequantile"></a>`mixtureQuantile`

```sml
val mixtureQuantile : {weights : real vector, components : uni_t vector} -> real -> real
```

`mixtureQuantile spec p` evaluates the finite mixture quantile at `p in [0, 1]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if mixture parameters or `p` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mixturequantile.weights"></a>`weights` | `real vector` |  |
| <a name="fld-mixturequantile.components"></a>`components` | `uni_t vector` |  |

### <a name="val-mixturemean"></a>`mixtureMean`

```sml
val mixtureMean : {weights : real vector, components : uni_t vector} -> real option
```

`mixtureMean spec` returns `SOME` of the finite mixture mean, or `NONE` if any component mean is infinite.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if mixture weights or components are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mixturemean.weights"></a>`weights` | `real vector` |  |
| <a name="fld-mixturemean.components"></a>`components` | `uni_t vector` |  |

### <a name="val-mixturevariance"></a>`mixtureVariance`

```sml
val mixtureVariance : {weights : real vector, components : uni_t vector} -> real option
```

`mixtureVariance spec` returns `SOME` of the finite mixture variance via total variance, or `NONE` if infinite.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if mixture weights or components are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mixturevariance.weights"></a>`weights` | `real vector` |  |
| <a name="fld-mixturevariance.components"></a>`components` | `uni_t vector` |  |

### <a name="val-mixturesample"></a>`mixtureSample`

```sml
val mixtureSample : {weights : real vector, components : uni_t vector} -> Random.gen -> real * Random.gen
```

`mixtureSample spec g` draws one variate from the finite mixture and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if mixture weights or components are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mixturesample.weights"></a>`weights` | `real vector` |  |
| <a name="fld-mixturesample.components"></a>`components` | `uni_t vector` |  |

### <a name="val-mixturesamplen"></a>`mixtureSampleN`

```sml
val mixtureSampleN : {weights : real vector, components : uni_t vector} -> int * Random.gen -> RealVector.vector * Random.gen
```

`mixtureSampleN spec (n, g)` draws `n` variates from the finite mixture and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if mixture parameters or `n` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mixturesamplen.weights"></a>`weights` | `real vector` |  |
| <a name="fld-mixturesamplen.components"></a>`components` | `uni_t vector` |  |

## Information Theory &amp; Parametric Fitting

### <a name="val-entropy"></a>`entropy`

```sml
val entropy : uni_t -> real
```

`entropy d` computes the differential (continuous) or Shannon (discrete) entropy of `d` in nats.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` is invalid or numerical integration fails.

**Example** `Real.abs (entropy (BaseContinuous (Dist.Normal {mu = 0.0, sigma = 1.0})) - 0.5 * Math.ln (2.0 * Math.pi * Math.e)) < 1.0e~13`

### <a name="val-kldivergence"></a>`klDivergence`

```sml
val klDivergence : uni_t * uni_t -> real
```

`klDivergence (p, q)` computes the Kullback-Leibler divergence `D_KL(p || q)` in nats.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `p` or `q` is invalid or mixes continuous and discrete families.

**Example** `Real.abs (klDivergence (BaseContinuous (Dist.Normal {mu = 0.0, sigma = 1.0}), BaseContinuous (Dist.Normal {mu = 1.0, sigma = 1.0})) - 0.5) < 1.0e~13`

### <a name="val-mlefit"></a>`mleFit`

```sml
val mleFit : string -> RealVector.vector -> {
  dist : Dist.t,
  params : real vector,
  se : real vector,
  logLik : real,
  aic : real,
  bic : real,
  converged : bool
}
```

`mleFit family xs` fits a [`Dist.t`](../../stats-core/sig/DIST.md#type-t) distribution of `family` to sample `xs` by maximum likelihood.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `family` is unsupported, `xs` is empty/non-finite/out-of-support, or MLE fails to converge.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mlefit.dist"></a>`dist` | `Dist.t` |  |
| <a name="fld-mlefit.params"></a>`params` | `real vector` |  |
| <a name="fld-mlefit.se"></a>`se` | `real vector` |  |
| <a name="fld-mlefit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-mlefit.aic"></a>`aic` | `real` |  |
| <a name="fld-mlefit.bic"></a>`bic` | `real` |  |
| <a name="fld-mlefit.converged"></a>`converged` | `bool` |  |

### <a name="val-momfit"></a>`momFit`

```sml
val momFit : string -> RealVector.vector -> {
  dist : Dist.t,
  params : real vector
}
```

`momFit family xs` fits a [`Dist.t`](../../stats-core/sig/DIST.md#type-t) distribution of `family` to sample `xs` by method of moments.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `family` is unsupported or `xs` is empty, non-finite, or degenerate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-momfit.dist"></a>`dist` | `Dist.t` |  |
| <a name="fld-momfit.params"></a>`params` | `real vector` |  |

## Multivariate Distributions

### <a name="val-mvlogpdf"></a>`mvLogPdf`

```sml
val mvLogPdf : mv_t -> Tensor.f64 -> real
```

`mvLogPdf d x` evaluates the natural log-density (or log-PMF) of multivariate distribution `d` at tensor `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` is invalid, `x` contains non-finite values, or `x`'s shape mismatches `d`.

### <a name="val-mvpdf"></a>`mvPdf`

```sml
val mvPdf : mv_t -> Tensor.f64 -> real
```

`mvPdf d x` evaluates the probability density (or PMF) of multivariate distribution `d` at tensor `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` is invalid, `x` contains non-finite values, or `x`'s shape mismatches `d`.

### <a name="val-mvsample"></a>`mvSample`

```sml
val mvSample : mv_t -> Random.gen -> Tensor.f64 * Random.gen
```

`mvSample d g` draws one variate tensor from multivariate distribution `d` and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` has invalid parameters or shapes.

### <a name="val-mvsamplen"></a>`mvSampleN`

```sml
val mvSampleN : mv_t -> int * Random.gen -> Tensor.f64 * Random.gen
```

`mvSampleN d (n, g)` draws `n` variates stacked along leading axis `0` and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` is invalid, `n < 0`, or `n` exceeds `maxSamples`.

### <a name="val-mvmean"></a>`mvMean`

```sml
val mvMean : mv_t -> Tensor.f64 option
```

`mvMean d` returns `SOME` of the finite mean tensor of `d`, or `NONE` when infinite or undefined.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` has invalid parameters or shapes.

### <a name="val-mvcov"></a>`mvCov`

```sml
val mvCov : mv_t -> Tensor.f64 option
```

`mvCov d` returns `SOME` of the finite covariance matrix of `d`, or `NONE` when infinite or undefined.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d` has invalid parameters or shapes.

## Parametric Copulas

### <a name="val-copulalogpdf"></a>`copulaLogPdf`

```sml
val copulaLogPdf : copula_t -> Tensor.f64 -> real
```

`copulaLogPdf c u` evaluates the log-copula density of `c` at `[0, 1]^d` point `u`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `c` is invalid, `u` has wrong shape, or `u` contains non-finite entries.

### <a name="val-copulapdf"></a>`copulaPdf`

```sml
val copulaPdf : copula_t -> Tensor.f64 -> real
```

`copulaPdf c u` evaluates the copula density of `c` at `[0, 1]^d` point `u`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `c` is invalid, `u` has wrong shape, or `u` contains non-finite entries.

### <a name="val-copulacdf"></a>`copulaCdf`

```sml
val copulaCdf : copula_t -> Tensor.f64 -> real
```

`copulaCdf c u` evaluates the copula CDF `C(u)` of `c` at `[0, 1]^d` point `u`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `c` is invalid, `u` has wrong shape, or `u` contains non-finite entries.

### <a name="val-samplecopula"></a>`sampleCopula`

```sml
val sampleCopula : copula_t -> int * Random.gen -> Tensor.f64 * Random.gen
```

`sampleCopula c (n, g)` draws `n` correlated `[0, 1]^d` vectors of shape `[n, d]` and advances `g`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `c` is invalid, `n < 0`, or `n` exceeds `maxSamples`.

### <a name="val-tautotheta"></a>`tauToTheta`

```sml
val tauToTheta : copula_family * real -> real
```

`tauToTheta (fam, tau)` converts Kendall's rank correlation `tau` to the canonical dependence parameter of `fam`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `tau` is outside the valid range for `fam`.

**Example** `Real.abs (tauToTheta (CopulaClayton, 0.5) - 2.0) < 1.0e~14`

### <a name="val-thetatotau"></a>`thetaToTau`

```sml
val thetaToTau : copula_t -> real
```

`thetaToTau c` returns the theoretical Kendall's rank correlation `tau` implied by bivariate copula `c` (or `(0, 1)` pair).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `c` has invalid parameters.

**Example** `Real.abs (thetaToTau (Clayton {theta = 2.0}) - 0.5) < 1.0e~14`

### <a name="val-fitcopula"></a>`fitCopula`

```sml
val fitCopula : copula_family -> Tensor.f64 -> copula_t
```

`fitCopula fam u` fits copula family `fam` to `[n, d]` uniform or raw sample matrix `u` via pseudo-observations.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `u` is invalid, non-finite, has too few rows, or mismatches `fam`'s dimension.

## Bivariate / Multivariate CDFs &amp; Special Test Distributions (\`G01\`)

### <a name="val-bivnormalcdf"></a>`bivNormalCdf`

```sml
val bivNormalCdf : {x : real, y : real, rho : real} -> real
```

`bivNormalCdf spec` evaluates the standard bivariate normal CDF `P(X <= x, Y <= y)` to `< 1e~14` ([`StatsMvProb.bivNormalCdf`](../sig/STATS_MVPROB.md#val-bivnormalcdf)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `NaN` bounds or invalid correlation `rho`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bivnormalcdf.x"></a>`x` | `real` |  |
| <a name="fld-bivnormalcdf.y"></a>`y` | `real` |  |
| <a name="fld-bivnormalcdf.rho"></a>`rho` | `real` |  |

### <a name="val-mvnormalcdf"></a>`mvNormalCdf`

```sml
val mvNormalCdf : {
  limits : StatsLimits.t,
  lower : RealVector.vector,
  upper : RealVector.vector,
  mean : RealVector.vector,
  cov : Tensor.f64,
  nSamples : int,
  nShifts : int,
  rng : Random.gen
} -> StatsMvProb.mv_prob_result
```

`mvNormalCdf spec` computes multivariate normal rectangle probability via Genz Cholesky reordering and randomized Sobol QMC ([`StatsMvProb.mvNormalCdf`](../sig/STATS_MVPROB.md#val-mvnormalcdf)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-SPD `cov`, invalid bounds, or limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mvnormalcdf.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-mvnormalcdf.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-mvnormalcdf.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-mvnormalcdf.mean"></a>`mean` | `RealVector.vector` |  |
| <a name="fld-mvnormalcdf.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-mvnormalcdf.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-mvnormalcdf.nshifts"></a>`nShifts` | `int` |  |
| <a name="fld-mvnormalcdf.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-mvstudenttcdf"></a>`mvStudentTCdf`

```sml
val mvStudentTCdf : {
  limits : StatsLimits.t,
  df : real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  mean : RealVector.vector,
  scale : Tensor.f64,
  nSamples : int,
  nShifts : int,
  rng : Random.gen
} -> StatsMvProb.mv_prob_result
```

`mvStudentTCdf spec` computes multivariate Student-t rectangle probability via Genz-Bretz QMC ([`StatsMvProb.mvStudentTCdf`](../sig/STATS_MVPROB.md#val-mvstudenttcdf)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `df`, shape mismatch, non-SPD `scale`, or limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mvstudenttcdf.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-mvstudenttcdf.df"></a>`df` | `real` |  |
| <a name="fld-mvstudenttcdf.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-mvstudenttcdf.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-mvstudenttcdf.mean"></a>`mean` | `RealVector.vector` |  |
| <a name="fld-mvstudenttcdf.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-mvstudenttcdf.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-mvstudenttcdf.nshifts"></a>`nShifts` | `int` |  |
| <a name="fld-mvstudenttcdf.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-studentizedrangecdf"></a>`studentizedRangeCdf`

```sml
val studentizedRangeCdf : {q : real, nGroups : int, df : real} -> real
```

`studentizedRangeCdf spec` evaluates the Studentized range (Tukey q) CDF ([`StatsMvProb.studentizedRangeCdf`](../sig/STATS_MVPROB.md#val-studentizedrangecdf)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `q`, `nGroups < 2`, or `df <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-studentizedrangecdf.q"></a>`q` | `real` |  |
| <a name="fld-studentizedrangecdf.ngroups"></a>`nGroups` | `int` |  |
| <a name="fld-studentizedrangecdf.df"></a>`df` | `real` |  |

### <a name="val-studentizedrangequantile"></a>`studentizedRangeQuantile`

```sml
val studentizedRangeQuantile : {p : real, nGroups : int, df : real} -> real
```

`studentizedRangeQuantile spec` evaluates the Studentized range (Tukey q) inverse CDF ([`StatsMvProb.studentizedRangeQuantile`](../sig/STATS_MVPROB.md#val-studentizedrangequantile)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `p` outside `[0, 1]`, `nGroups < 2`, or `df <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-studentizedrangequantile.p"></a>`p` | `real` |  |
| <a name="fld-studentizedrangequantile.ngroups"></a>`nGroups` | `int` |  |
| <a name="fld-studentizedrangequantile.df"></a>`df` | `real` |  |

### <a name="val-ksdistcdf"></a>`ksDistCdf`

```sml
val ksDistCdf : {n : int, d : real} -> real
```

`ksDistCdf spec` evaluates the exact Marsaglia-Tsang-Wang Kolmogorov-Smirnov CDF `P(D_n <= d)` ([`StatsMvProb.ksDistCdf`](../sig/STATS_MVPROB.md#val-ksdistcdf)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `n < 1` or `NaN` `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ksdistcdf.n"></a>`n` | `int` |  |
| <a name="fld-ksdistcdf.d"></a>`d` | `real` |  |

### <a name="val-ksdistsf"></a>`ksDistSf`

```sml
val ksDistSf : {n : int, d : real} -> real
```

`ksDistSf spec` evaluates the exact Kolmogorov-Smirnov upper-tail probability `P(D_n >= d)` ([`StatsMvProb.ksDistSf`](../sig/STATS_MVPROB.md#val-ksdistsf)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `n < 1` or `NaN` `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ksdistsf.n"></a>`n` | `int` |  |
| <a name="fld-ksdistsf.d"></a>`d` | `real` |  |

### <a name="val-andersondarlingcdf"></a>`andersonDarlingCdf`

```sml
val andersonDarlingCdf : {n : int option, a2 : real} -> real
```

`andersonDarlingCdf spec` evaluates the Marsaglia-Marsaglia Anderson-Darling CDF ([`StatsMvProb.andersonDarlingCdf`](../sig/STATS_MVPROB.md#val-andersondarlingcdf)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `n` or `NaN` `a2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-andersondarlingcdf.n"></a>`n` | `int option` |  |
| <a name="fld-andersondarlingcdf.a2"></a>`a2` | `real` |  |

### <a name="val-andersondarlingsf"></a>`andersonDarlingSf`

```sml
val andersonDarlingSf : {n : int option, a2 : real} -> real
```

`andersonDarlingSf spec` evaluates the Anderson-Darling upper-tail probability ([`StatsMvProb.andersonDarlingSf`](../sig/STATS_MVPROB.md#val-andersondarlingsf)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `n` or `NaN` `a2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-andersondarlingsf.n"></a>`n` | `int option` |  |
| <a name="fld-andersondarlingsf.a2"></a>`a2` | `real` |  |

---

<sub>Generated by runedoc from lib/stats/stats\_dist\_sig.sml; do not edit.</sub>
