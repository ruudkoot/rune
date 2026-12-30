# signature SURVIVAL

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **SURVIVAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 61 of 61 entries documented |
| Tests | not listed |
| Source | [lib/stats/survival\_sig.sml](../../../../lib/stats/survival_sig.sml) |

## Synopsis

```sml
signature SURVIVAL
structure Survival :> SURVIVAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Survival`](../str/Survival.md) | Non-parametric survival estimators (Kaplan-Meier, Nelson-Aalen, Turnbull EM, Aalen-Johansen), log-rank and Gray tests, Cox PH and Fine-Gray models, parametric AFT, and shared Gamma frailty models. | [lib/stats/survival.sml](../../../../lib/stats/survival.sml) |

Non-parametric survival estimators (Kaplan-Meier, Nelson-Aalen, Turnbull EM,
Aalen-Johansen), log-rank and Gray tests, Cox PH and Fine-Gray models,
parametric AFT, and shared Gamma frailty models.

## Contents

[Non-Parametric Survival &amp; Competing Risks](#non-parametric-survival--competing-risks) &middot;
[Non-Parametric Hypothesis Tests](#non-parametric-hypothesis-tests) &middot;
[Semi-Parametric Cox PH &amp; Fine-Gray Regression](#semi-parametric-cox-ph--fine-gray-regression) &middot;
[Parametric AFT &amp; Shared Gamma Frailty](#parametric-aft--shared-gamma-frailty) &middot;
[Actuarial Life Tables (\`G12AA\`)](#actuarial-life-tables-g12aa)

## Interface

<pre>
signature SURVIVAL =
sig
  datatype <a href="#type-diff_weight">diff_weight</a> =
      <a href="#con-logrank">LogRank</a>
    | <a href="#con-petopeto">PetoPeto</a>
    | <a href="#con-gehanwilcoxon">GehanWilcoxon</a>
    | <a href="#con-taroneware">TaroneWare</a>
    | <a href="#con-flemingharrington">FlemingHarrington</a> of real
  datatype <a href="#type-tie_method">tie_method</a> =
      <a href="#con-tiebreslow">TieBreslow</a>
    | <a href="#con-tieefron">TieEfron</a>
    | <a href="#con-tieexact">TieExact</a>
  datatype <a href="#type-cox_residual">cox_residual</a> =
      <a href="#con-martingale">Martingale</a>
    | <a href="#con-deviance">Deviance</a>
    | <a href="#con-score">Score</a>
    | <a href="#con-schoenfeld">Schoenfeld</a>
    | <a href="#con-scaledschoenfeld">ScaledSchoenfeld</a>
  datatype <a href="#type-zph_transform">zph_transform</a> =
      <a href="#con-zphkm">ZphKm</a>
    | <a href="#con-zphrank">ZphRank</a>
    | <a href="#con-zphidentity">ZphIdentity</a>
    | <a href="#con-zphlog">ZphLog</a>
  datatype <a href="#type-concordance_method">concordance_method</a> =
      <a href="#con-harrellc">HarrellC</a>
    | <a href="#con-unoc">UnoC</a> of real option
  datatype <a href="#type-aft_dist">aft_dist</a> =
      <a href="#con-aftweibull">AftWeibull</a>
    | <a href="#con-aftexponential">AftExponential</a>
    | <a href="#con-aftlognormal">AftLogNormal</a>
    | <a href="#con-aftloglogistic">AftLogLogistic</a>
    | <a href="#con-aftgengamma">AftGenGamma</a>
  type <a href="#type-km_fit">km_fit</a> = {
    <a href="#fld-km_fit.times">times</a> : Tensor.f64,
    <a href="#fld-km_fit.nrisk">nRisk</a> : Tensor.f64,
    <a href="#fld-km_fit.nevent">nEvent</a> : Tensor.f64,
    <a href="#fld-km_fit.ncensor">nCensor</a> : Tensor.f64,
    <a href="#fld-km_fit.survival">survival</a> : Tensor.f64,
    <a href="#fld-km_fit.se">se</a> : Tensor.f64,
    <a href="#fld-km_fit.cilo">ciLo</a> : Tensor.f64,
    <a href="#fld-km_fit.cihi">ciHi</a> : Tensor.f64,
    <a href="#fld-km_fit.median">median</a> : real option,
    <a href="#fld-km_fit.medianci">medianCi</a> : real option * real option,
    <a href="#fld-km_fit.ntotal">nTotal</a> : int,
    <a href="#fld-km_fit.nevents">nEvents</a> : int,
    <a href="#fld-km_fit.conflevel">confLevel</a> : real
  }
  type <a href="#type-nelson_aalen_fit">nelson_aalen_fit</a> = {
    <a href="#fld-nelson_aalen_fit.times">times</a> : Tensor.f64,
    <a href="#fld-nelson_aalen_fit.nrisk">nRisk</a> : Tensor.f64,
    <a href="#fld-nelson_aalen_fit.nevent">nEvent</a> : Tensor.f64,
    <a href="#fld-nelson_aalen_fit.cumhazard">cumHazard</a> : Tensor.f64,
    <a href="#fld-nelson_aalen_fit.variance">variance</a> : Tensor.f64,
    <a href="#fld-nelson_aalen_fit.se">se</a> : Tensor.f64,
    <a href="#fld-nelson_aalen_fit.cilo">ciLo</a> : Tensor.f64,
    <a href="#fld-nelson_aalen_fit.cihi">ciHi</a> : Tensor.f64,
    <a href="#fld-nelson_aalen_fit.survival">survival</a> : Tensor.f64,
    <a href="#fld-nelson_aalen_fit.ntotal">nTotal</a> : int,
    <a href="#fld-nelson_aalen_fit.nevents">nEvents</a> : int,
    <a href="#fld-nelson_aalen_fit.conflevel">confLevel</a> : real
  }
  type <a href="#type-turnbull_fit">turnbull_fit</a> = {
    <a href="#fld-turnbull_fit.intervals">intervals</a> : (real * real) vector,
    <a href="#fld-turnbull_fit.mass">mass</a> : Tensor.f64,
    <a href="#fld-turnbull_fit.survival">survival</a> : Tensor.f64,
    <a href="#fld-turnbull_fit.loglik">logLik</a> : real,
    <a href="#fld-turnbull_fit.iterations">iterations</a> : int,
    <a href="#fld-turnbull_fit.converged">converged</a> : bool,
    <a href="#fld-turnbull_fit.ntotal">nTotal</a> : int
  }
  type <a href="#type-aalen_johansen_fit">aalen_johansen_fit</a> = {
    <a href="#fld-aalen_johansen_fit.times">times</a> : Tensor.f64,
    <a href="#fld-aalen_johansen_fit.causes">causes</a> : Tensor.i64,
    <a href="#fld-aalen_johansen_fit.nrisk">nRisk</a> : Tensor.f64,
    <a href="#fld-aalen_johansen_fit.nevent">nEvent</a> : Tensor.f64,
    <a href="#fld-aalen_johansen_fit.overallsurvival">overallSurvival</a> : Tensor.f64,
    <a href="#fld-aalen_johansen_fit.cif">cif</a> : Tensor.f64,
    <a href="#fld-aalen_johansen_fit.variance">variance</a> : Tensor.f64,
    <a href="#fld-aalen_johansen_fit.se">se</a> : Tensor.f64,
    <a href="#fld-aalen_johansen_fit.cilo">ciLo</a> : Tensor.f64,
    <a href="#fld-aalen_johansen_fit.cihi">ciHi</a> : Tensor.f64,
    <a href="#fld-aalen_johansen_fit.ntotal">nTotal</a> : int,
    <a href="#fld-aalen_johansen_fit.conflevel">confLevel</a> : real
  }
  type <a href="#type-surv_diff_result">surv_diff_result</a> = {
    <a href="#fld-surv_diff_result.weight">weight</a> : diff_weight,
    <a href="#fld-surv_diff_result.grouplabels">groupLabels</a> : Tensor.i64,
    <a href="#fld-surv_diff_result.n">n</a> : Tensor.i64,
    <a href="#fld-surv_diff_result.observed">observed</a> : Tensor.f64,
    <a href="#fld-surv_diff_result.expected">expected</a> : Tensor.f64,
    <a href="#fld-surv_diff_result.statistic">statistic</a> : real,
    <a href="#fld-surv_diff_result.df">df</a> : int,
    <a href="#fld-surv_diff_result.pvalue">pValue</a> : real,
    <a href="#fld-surv_diff_result.zstat">zStat</a> : real option
  }
  type <a href="#type-gray_test_result">gray_test_result</a> = {
    <a href="#fld-gray_test_result.cause">cause</a> : int,
    <a href="#fld-gray_test_result.grouplabels">groupLabels</a> : Tensor.i64,
    <a href="#fld-gray_test_result.scores">scores</a> : Tensor.f64,
    <a href="#fld-gray_test_result.cov">cov</a> : Tensor.f64,
    <a href="#fld-gray_test_result.statistic">statistic</a> : real,
    <a href="#fld-gray_test_result.df">df</a> : int,
    <a href="#fld-gray_test_result.pvalue">pValue</a> : real
  }
  type <a href="#type-zph_row">zph_row</a> = {
    <a href="#fld-zph_row.name">name</a> : string,
    <a href="#fld-zph_row.rho">rho</a> : real,
    <a href="#fld-zph_row.chisq">chisq</a> : real,
    <a href="#fld-zph_row.df">df</a> : int,
    <a href="#fld-zph_row.pvalue">pValue</a> : real
  }
  type <a href="#type-cox_zph_result">cox_zph_result</a> = {
    <a href="#fld-cox_zph_result.rows">rows</a> : zph_row vector,
    <a href="#fld-cox_zph_result.global">global</a> : zph_row,
    <a href="#fld-cox_zph_result.eventtimes">eventTimes</a> : Tensor.f64,
    <a href="#fld-cox_zph_result.transformedtimes">transformedTimes</a> : Tensor.f64,
    <a href="#fld-cox_zph_result.scaledschoenfeld">scaledSchoenfeld</a> : Tensor.f64
  }
  type <a href="#type-concordance_result">concordance_result</a> = {
    <a href="#fld-concordance_result.cindex">cIndex</a> : real,
    <a href="#fld-concordance_result.se">se</a> : real,
    <a href="#fld-concordance_result.concordant">concordant</a> : real,
    <a href="#fld-concordance_result.discordant">discordant</a> : real,
    <a href="#fld-concordance_result.tiedrisk">tiedRisk</a> : real,
    <a href="#fld-concordance_result.tiedtime">tiedTime</a> : real,
    <a href="#fld-concordance_result.npairs">nPairs</a> : real
  }
  type <a href="#type-baseline_hazard">baseline_hazard</a> = {
    <a href="#fld-baseline_hazard.strata">strata</a> : Tensor.i64,
    <a href="#fld-baseline_hazard.times">times</a> : Tensor.f64,
    <a href="#fld-baseline_hazard.cumhazard">cumHazard</a> : Tensor.f64,
    <a href="#fld-baseline_hazard.survival">survival</a> : Tensor.f64
  }
  type <a href="#type-cox_fit">cox_fit</a>
  type <a href="#type-fine_gray_fit">fine_gray_fit</a>
  type <a href="#type-aft_fit">aft_fit</a>
  type <a href="#type-frailty_fit">frailty_fit</a>
  val <a href="#val-kaplanmeier">kaplanMeier</a> : {
    <a href="#fld-kaplanmeier.time">time</a> : Tensor.f64,
    <a href="#fld-kaplanmeier.event">event</a> : Tensor.i64,
    <a href="#fld-kaplanmeier.entry">entry</a> : Tensor.f64 option,
    <a href="#fld-kaplanmeier.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-kaplanmeier.conflevel">confLevel</a> : real
  } -&gt; km_fit
  val <a href="#val-rmst">rmst</a> : {<a href="#fld-rmst.tau">tau</a> : real} -&gt; km_fit -&gt; {rmst : real, se : real, ciLo : real, ciHi : real}
  val <a href="#val-nelsonaalen">nelsonAalen</a> : {
    <a href="#fld-nelsonaalen.time">time</a> : Tensor.f64,
    <a href="#fld-nelsonaalen.event">event</a> : Tensor.i64,
    <a href="#fld-nelsonaalen.entry">entry</a> : Tensor.f64 option,
    <a href="#fld-nelsonaalen.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-nelsonaalen.conflevel">confLevel</a> : real
  } -&gt; nelson_aalen_fit
  val <a href="#val-turnbullem">turnbullEm</a> : {
    <a href="#fld-turnbullem.left">left</a> : Tensor.f64,
    <a href="#fld-turnbullem.right">right</a> : Tensor.f64,
    <a href="#fld-turnbullem.maxiter">maxIter</a> : int,
    <a href="#fld-turnbullem.tol">tol</a> : real
  } -&gt; turnbull_fit
  val <a href="#val-aalenjohansen">aalenJohansen</a> : {
    <a href="#fld-aalenjohansen.time">time</a> : Tensor.f64,
    <a href="#fld-aalenjohansen.event">event</a> : Tensor.i64,
    <a href="#fld-aalenjohansen.entry">entry</a> : Tensor.f64 option,
    <a href="#fld-aalenjohansen.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-aalenjohansen.conflevel">confLevel</a> : real
  } -&gt; aalen_johansen_fit
  val <a href="#val-survdiff">survDiff</a> : {
    <a href="#fld-survdiff.time">time</a> : Tensor.f64,
    <a href="#fld-survdiff.event">event</a> : Tensor.i64,
    <a href="#fld-survdiff.group">group</a> : Tensor.i64,
    <a href="#fld-survdiff.strata">strata</a> : Tensor.i64 option,
    <a href="#fld-survdiff.weight">weight</a> : diff_weight
  } -&gt; surv_diff_result
  val <a href="#val-graytest">grayTest</a> : {
    <a href="#fld-graytest.time">time</a> : Tensor.f64,
    <a href="#fld-graytest.event">event</a> : Tensor.i64,
    <a href="#fld-graytest.group">group</a> : Tensor.i64,
    <a href="#fld-graytest.cause">cause</a> : int
  } -&gt; gray_test_result
  val <a href="#val-fitcoxph">fitCoxPh</a> : {
    <a href="#fld-fitcoxph.time">time</a> : Tensor.f64,
    <a href="#fld-fitcoxph.event">event</a> : Tensor.i64,
    <a href="#fld-fitcoxph.x">x</a> : Tensor.f64,
    <a href="#fld-fitcoxph.starttime">startTime</a> : Tensor.f64 option,
    <a href="#fld-fitcoxph.strata">strata</a> : Tensor.i64 option,
    <a href="#fld-fitcoxph.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-fitcoxph.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitcoxph.cluster">cluster</a> : Tensor.i64 option,
    <a href="#fld-fitcoxph.robust">robust</a> : bool,
    <a href="#fld-fitcoxph.tiemethod">tieMethod</a> : tie_method,
    <a href="#fld-fitcoxph.ridge">ridge</a> : real,
    <a href="#fld-fitcoxph.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitcoxph.alpha">alpha</a> : real,
    <a href="#fld-fitcoxph.maxiter">maxIter</a> : int,
    <a href="#fld-fitcoxph.tol">tol</a> : real
  } -&gt; cox_fit
  val <a href="#val-coxcoeftable">coxCoefTable</a> : cox_fit -&gt; Regression.coef_row vector
  val <a href="#val-coxparams">coxParams</a> : cox_fit -&gt; Tensor.f64
  val <a href="#val-coxcovparams">coxCovParams</a> : cox_fit -&gt; Tensor.f64
  val <a href="#val-coxsummary">coxSummary</a> : cox_fit -&gt; {
    <a href="#fld-coxsummary.n">n</a> : int,
    <a href="#fld-coxsummary.nevents">nEvents</a> : int,
    <a href="#fld-coxsummary.rank">rank</a> : int,
    <a href="#fld-coxsummary.loglik">logLik</a> : real,
    <a href="#fld-coxsummary.nullloglik">nullLogLik</a> : real,
    <a href="#fld-coxsummary.lrtstat">lrtStat</a> : real,
    <a href="#fld-coxsummary.lrtpvalue">lrtPValue</a> : real,
    <a href="#fld-coxsummary.scorestat">scoreStat</a> : real,
    <a href="#fld-coxsummary.scorepvalue">scorePValue</a> : real,
    <a href="#fld-coxsummary.waldstat">waldStat</a> : real,
    <a href="#fld-coxsummary.waldpvalue">waldPValue</a> : real,
    <a href="#fld-coxsummary.concordance">concordance</a> : real,
    <a href="#fld-coxsummary.concordancese">concordanceSe</a> : real,
    <a href="#fld-coxsummary.scorenorm">scoreNorm</a> : real,
    <a href="#fld-coxsummary.iterations">iterations</a> : int,
    <a href="#fld-coxsummary.converged">converged</a> : bool
  }
  val <a href="#val-coxlinearpredictors">coxLinearPredictors</a> : cox_fit -&gt; Tensor.f64
  val <a href="#val-coxpredict">coxPredict</a> : cox_fit -&gt; {<a href="#fld-coxpredict.xnew">xNew</a> : Tensor.f64, <a href="#fld-coxpredict.offsetnew">offsetNew</a> : Tensor.f64 option} -&gt; {
    linearPredictor : Tensor.f64,
    riskScore : Tensor.f64,
    se : Tensor.f64
  }
  val <a href="#val-coxresiduals">coxResiduals</a> : cox_residual -&gt; cox_fit -&gt; Tensor.f64
  val <a href="#val-coxzph">coxZph</a> : {<a href="#fld-coxzph.transform">transform</a> : zph_transform} -&gt; cox_fit -&gt; cox_zph_result
  val <a href="#val-baselinehazard">baselineHazard</a> : cox_fit -&gt; baseline_hazard
  val <a href="#val-concordance">concordance</a> : {
    <a href="#fld-concordance.method">method</a> : concordance_method,
    <a href="#fld-concordance.strata">strata</a> : Tensor.i64 option,
    <a href="#fld-concordance.weights">weights</a> : Tensor.f64 option
  } -&gt; {
    time : Tensor.f64,
    event : Tensor.i64,
    riskScore : Tensor.f64
  } -&gt; concordance_result
  val <a href="#val-fitfinegray">fitFineGray</a> : {
    <a href="#fld-fitfinegray.time">time</a> : Tensor.f64,
    <a href="#fld-fitfinegray.event">event</a> : Tensor.i64,
    <a href="#fld-fitfinegray.cause">cause</a> : int,
    <a href="#fld-fitfinegray.x">x</a> : Tensor.f64,
    <a href="#fld-fitfinegray.strata">strata</a> : Tensor.i64 option,
    <a href="#fld-fitfinegray.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-fitfinegray.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitfinegray.alpha">alpha</a> : real,
    <a href="#fld-fitfinegray.maxiter">maxIter</a> : int,
    <a href="#fld-fitfinegray.tol">tol</a> : real
  } -&gt; fine_gray_fit
  val <a href="#val-finegraycoeftable">fineGrayCoefTable</a> : fine_gray_fit -&gt; Regression.coef_row vector
  val <a href="#val-finegrayparams">fineGrayParams</a> : fine_gray_fit -&gt; Tensor.f64
  val <a href="#val-finegraycovparams">fineGrayCovParams</a> : fine_gray_fit -&gt; Tensor.f64
  val <a href="#val-finegraysummary">fineGraySummary</a> : fine_gray_fit -&gt; {
    <a href="#fld-finegraysummary.n">n</a> : int,
    <a href="#fld-finegraysummary.neventscause">nEventsCause</a> : int,
    <a href="#fld-finegraysummary.neventscompeting">nEventsCompeting</a> : int,
    <a href="#fld-finegraysummary.ncensored">nCensored</a> : int,
    <a href="#fld-finegraysummary.cause">cause</a> : int,
    <a href="#fld-finegraysummary.loglik">logLik</a> : real,
    <a href="#fld-finegraysummary.nullloglik">nullLogLik</a> : real,
    <a href="#fld-finegraysummary.waldstat">waldStat</a> : real,
    <a href="#fld-finegraysummary.waldpvalue">waldPValue</a> : real,
    <a href="#fld-finegraysummary.scorenorm">scoreNorm</a> : real,
    <a href="#fld-finegraysummary.iterations">iterations</a> : int,
    <a href="#fld-finegraysummary.converged">converged</a> : bool
  }
  val <a href="#val-fitaft">fitAft</a> : {
    <a href="#fld-fitaft.dist">dist</a> : aft_dist,
    <a href="#fld-fitaft.time">time</a> : Tensor.f64,
    <a href="#fld-fitaft.event">event</a> : Tensor.i64,
    <a href="#fld-fitaft.x">x</a> : Tensor.f64,
    <a href="#fld-fitaft.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-fitaft.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitaft.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitaft.alpha">alpha</a> : real,
    <a href="#fld-fitaft.maxiter">maxIter</a> : int,
    <a href="#fld-fitaft.tol">tol</a> : real
  } -&gt; aft_fit
  val <a href="#val-aftcoeftable">aftCoefTable</a> : aft_fit -&gt; Regression.coef_row vector
  val <a href="#val-aftparams">aftParams</a> : aft_fit -&gt; Tensor.f64
  val <a href="#val-aftscale">aftScale</a> : aft_fit -&gt; real
  val <a href="#val-aftshape">aftShape</a> : aft_fit -&gt; real option
  val <a href="#val-aftcovparams">aftCovParams</a> : aft_fit -&gt; Tensor.f64
  val <a href="#val-aftsummary">aftSummary</a> : aft_fit -&gt; {
    <a href="#fld-aftsummary.dist">dist</a> : aft_dist,
    <a href="#fld-aftsummary.n">n</a> : int,
    <a href="#fld-aftsummary.nevents">nEvents</a> : int,
    <a href="#fld-aftsummary.scale">scale</a> : real,
    <a href="#fld-aftsummary.scalese">scaleSe</a> : real,
    <a href="#fld-aftsummary.shape">shape</a> : real option,
    <a href="#fld-aftsummary.loglik">logLik</a> : real,
    <a href="#fld-aftsummary.nullloglik">nullLogLik</a> : real,
    <a href="#fld-aftsummary.lrtstat">lrtStat</a> : real,
    <a href="#fld-aftsummary.lrtpvalue">lrtPValue</a> : real,
    <a href="#fld-aftsummary.aic">aic</a> : real,
    <a href="#fld-aftsummary.bic">bic</a> : real,
    <a href="#fld-aftsummary.scorenorm">scoreNorm</a> : real,
    <a href="#fld-aftsummary.iterations">iterations</a> : int,
    <a href="#fld-aftsummary.converged">converged</a> : bool
  }
  val <a href="#val-aftpredict">aftPredict</a> : aft_fit -&gt; {<a href="#fld-aftpredict.xnew">xNew</a> : Tensor.f64, <a href="#fld-aftpredict.offsetnew">offsetNew</a> : Tensor.f64 option, <a href="#fld-aftpredict.p">p</a> : real} -&gt; {
    linearPredictor : Tensor.f64,
    medianTime : Tensor.f64,
    quantileTime : Tensor.f64
  }
  val <a href="#val-fitgammafrailty">fitGammaFrailty</a> : {
    <a href="#fld-fitgammafrailty.time">time</a> : Tensor.f64,
    <a href="#fld-fitgammafrailty.event">event</a> : Tensor.i64,
    <a href="#fld-fitgammafrailty.x">x</a> : Tensor.f64,
    <a href="#fld-fitgammafrailty.cluster">cluster</a> : Tensor.i64,
    <a href="#fld-fitgammafrailty.starttime">startTime</a> : Tensor.f64 option,
    <a href="#fld-fitgammafrailty.strata">strata</a> : Tensor.i64 option,
    <a href="#fld-fitgammafrailty.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-fitgammafrailty.tiemethod">tieMethod</a> : tie_method,
    <a href="#fld-fitgammafrailty.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitgammafrailty.alpha">alpha</a> : real,
    <a href="#fld-fitgammafrailty.maxiter">maxIter</a> : int,
    <a href="#fld-fitgammafrailty.tol">tol</a> : real
  } -&gt; frailty_fit
  val <a href="#val-frailtycoeftable">frailtyCoefTable</a> : frailty_fit -&gt; Regression.coef_row vector
  val <a href="#val-frailtyparams">frailtyParams</a> : frailty_fit -&gt; Tensor.f64
  val <a href="#val-frailtycovparams">frailtyCovParams</a> : frailty_fit -&gt; Tensor.f64
  val <a href="#val-frailtysummary">frailtySummary</a> : frailty_fit -&gt; {
    <a href="#fld-frailtysummary.n">n</a> : int,
    <a href="#fld-frailtysummary.nevents">nEvents</a> : int,
    <a href="#fld-frailtysummary.nclusters">nClusters</a> : int,
    <a href="#fld-frailtysummary.theta">theta</a> : real,
    <a href="#fld-frailtysummary.thetase">thetaSe</a> : real,
    <a href="#fld-frailtysummary.loglik">logLik</a> : real,
    <a href="#fld-frailtysummary.marginalloglik">marginalLogLik</a> : real,
    <a href="#fld-frailtysummary.lrtfrailtystat">lrtFrailtyStat</a> : real,
    <a href="#fld-frailtysummary.lrtfrailtypvalue">lrtFrailtyPValue</a> : real,
    <a href="#fld-frailtysummary.dfeff">dfEff</a> : real,
    <a href="#fld-frailtysummary.iterations">iterations</a> : int,
    <a href="#fld-frailtysummary.converged">converged</a> : bool
  }
  val <a href="#val-frailtyterms">frailtyTerms</a> : frailty_fit -&gt; {
    <a href="#fld-frailtyterms.clusterlabels">clusterLabels</a> : Tensor.i64,
    <a href="#fld-frailtyterms.frailties">frailties</a> : Tensor.f64,
    <a href="#fld-frailtyterms.logfrailties">logFrailties</a> : Tensor.f64
  }
  type <a href="#type-life_table_row">life_table_row</a> = {
    <a href="#fld-life_table_row.lower">lower</a> : real,
    <a href="#fld-life_table_row.upper">upper</a> : real,
    <a href="#fld-life_table_row.width">width</a> : real,
    <a href="#fld-life_table_row.nenter">nEnter</a> : real,
    <a href="#fld-life_table_row.nwithdraw">nWithdraw</a> : real,
    <a href="#fld-life_table_row.ndeath">nDeath</a> : real,
    <a href="#fld-life_table_row.neffective">nEffective</a> : real,
    <a href="#fld-life_table_row.mortality">mortality</a> : real,
    <a href="#fld-life_table_row.survivalprob">survivalProb</a> : real,
    <a href="#fld-life_table_row.cumsurvival">cumSurvival</a> : real,
    <a href="#fld-life_table_row.se">se</a> : real,
    <a href="#fld-life_table_row.cilo">ciLo</a> : real,
    <a href="#fld-life_table_row.cihi">ciHi</a> : real,
    <a href="#fld-life_table_row.density">density</a> : real,
    <a href="#fld-life_table_row.hazard">hazard</a> : real,
    <a href="#fld-life_table_row.hazardse">hazardSe</a> : real
  }
  type <a href="#type-life_table_fit">life_table_fit</a> = {
    <a href="#fld-life_table_fit.rows">rows</a> : life_table_row vector,
    <a href="#fld-life_table_fit.ntotal">nTotal</a> : real,
    <a href="#fld-life_table_fit.ndeaths">nDeaths</a> : real,
    <a href="#fld-life_table_fit.nwithdrawals">nWithdrawals</a> : real,
    <a href="#fld-life_table_fit.median">median</a> : real option,
    <a href="#fld-life_table_fit.conflevel">confLevel</a> : real
  }
  val <a href="#val-lifetablefromcounts">lifeTableFromCounts</a> : {
    <a href="#fld-lifetablefromcounts.breaks">breaks</a> : RealVector.vector,
    <a href="#fld-lifetablefromcounts.nenter0">nEnter0</a> : real,
    <a href="#fld-lifetablefromcounts.nwithdraw">nWithdraw</a> : RealVector.vector,
    <a href="#fld-lifetablefromcounts.ndeath">nDeath</a> : RealVector.vector,
    <a href="#fld-lifetablefromcounts.conflevel">confLevel</a> : real
  } -&gt; life_table_fit
  val <a href="#val-lifetable">lifeTable</a> : {
    <a href="#fld-lifetable.time">time</a> : Tensor.f64,
    <a href="#fld-lifetable.event">event</a> : Tensor.i64,
    <a href="#fld-lifetable.breaks">breaks</a> : RealVector.vector,
    <a href="#fld-lifetable.conflevel">confLevel</a> : real
  } -&gt; life_table_fit
end
</pre>

### <a name="type-diff_weight"></a>`diff_weight`

```sml
datatype diff_weight =
    LogRank
  | PetoPeto
  | GehanWilcoxon
  | TaroneWare
  | FlemingHarrington of real
```

Weighting scheme for non-parametric multi-group survival comparisons ([`survDiff`](#val-survdiff)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-logrank"></a>`LogRank` |  | Unweighted Mantel-Haenszel log-rank test (`w = 1`). |
| <a name="con-petopeto"></a>`PetoPeto` |  | Peto-Peto modified survival weight `S_tilde(t)`. |
| <a name="con-gehanwilcoxon"></a>`GehanWilcoxon` |  | Gehan-Breslow generalized Wilcoxon risk-set weight `Y(t)`. |
| <a name="con-taroneware"></a>`TaroneWare` |  | Tarone-Ware square-root risk-set weight `sqrt(Y(t))`. |
| <a name="con-flemingharrington"></a>`FlemingHarrington` | `real` | Fleming-Harrington `G^rho` weight `S(t-)^rho`. |

### <a name="type-tie_method"></a>`tie_method`

```sml
datatype tie_method =
    TieBreslow
  | TieEfron
  | TieExact
```

Tie-handling approximation for the Cox proportional hazards partial likelihood.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tiebreslow"></a>`TieBreslow` |  | Breslow approximation for tied event times. |
| <a name="con-tieefron"></a>`TieEfron` |  | Efron approximation for tied event times (default in `survival::coxph`). |
| <a name="con-tieexact"></a>`TieExact` |  | Exact conditional logistic dynamic programming over tied risk sets. |

### <a name="type-cox_residual"></a>`cox_residual`

```sml
datatype cox_residual =
    Martingale
  | Deviance
  | Score
  | Schoenfeld
  | ScaledSchoenfeld
```

Residual family extracted from a fitted Cox proportional hazards model.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-martingale"></a>`Martingale` |  | Martingale residuals `delta_i - Lambda_i(t)`. |
| <a name="con-deviance"></a>`Deviance` |  | Symmetric deviance residuals transformed from martingale residuals. |
| <a name="con-score"></a>`Score` |  | `[n, p]` matrix of covariate score residuals. |
| <a name="con-schoenfeld"></a>`Schoenfeld` |  | `[nEvents, p]` matrix of Schoenfeld residuals at event times. |
| <a name="con-scaledschoenfeld"></a>`ScaledSchoenfeld` |  | `[nEvents, p]` matrix of scaled Schoenfeld residuals. |

### <a name="type-zph_transform"></a>`zph_transform`

```sml
datatype zph_transform =
    ZphKm
  | ZphRank
  | ZphIdentity
  | ZphLog
```

Time transformation for the Grambsch-Therneau proportional hazards test ([`coxZph`](#val-coxzph)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-zphkm"></a>`ZphKm` |  | Kaplan-Meier `1 - S(t-)` transformation (default in `survival::cox.zph`). |
| <a name="con-zphrank"></a>`ZphRank` |  | Event-time rank transformation. |
| <a name="con-zphidentity"></a>`ZphIdentity` |  | Untransformed event time `t`. |
| <a name="con-zphlog"></a>`ZphLog` |  | Natural log event time `ln(t)`. |

### <a name="type-concordance_method"></a>`concordance_method`

```sml
datatype concordance_method =
    HarrellC
  | UnoC of real option
```

Concordance index estimator family ([`concordance`](#val-concordance)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-harrellc"></a>`HarrellC` |  | Harrell's C-index over all comparable pairs. |
| <a name="con-unoc"></a>`UnoC` | `real option` | Uno's IPCW C-index with optional truncation horizon `tau`. |

### <a name="type-aft_dist"></a>`aft_dist`

```sml
datatype aft_dist =
    AftWeibull
  | AftExponential
  | AftLogNormal
  | AftLogLogistic
  | AftGenGamma
```

Parametric accelerated failure time (AFT) error family matching `survival::survreg`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-aftweibull"></a>`AftWeibull` |  | Weibull AFT (`log T = X beta + sigma * eps`, extreme-value error). |
| <a name="con-aftexponential"></a>`AftExponential` |  | Exponential AFT ([`AftWeibull`](#con-aftweibull) with fixed `sigma = 1`). |
| <a name="con-aftlognormal"></a>`AftLogNormal` |  | Log-normal AFT (`eps ~ N(0, 1)`). |
| <a name="con-aftloglogistic"></a>`AftLogLogistic` |  | Log-logistic AFT (`eps ~ Logistic(0, 1)`). |
| <a name="con-aftgengamma"></a>`AftGenGamma` |  | Prentice generalized gamma AFT with shape `Q`. |

### <a name="type-km_fit"></a>`km_fit`

```sml
type km_fit = {
  times : Tensor.f64,
  nRisk : Tensor.f64,
  nEvent : Tensor.f64,
  nCensor : Tensor.f64,
  survival : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64,
  median : real option,
  medianCi : real option * real option,
  nTotal : int,
  nEvents : int,
  confLevel : real
}
```

Kaplan-Meier survival curve fit with Greenwood SEs, log-log CIs, and median survival.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-km_fit.times"></a>`times` | `Tensor.f64` |  |
| <a name="fld-km_fit.nrisk"></a>`nRisk` | `Tensor.f64` |  |
| <a name="fld-km_fit.nevent"></a>`nEvent` | `Tensor.f64` |  |
| <a name="fld-km_fit.ncensor"></a>`nCensor` | `Tensor.f64` |  |
| <a name="fld-km_fit.survival"></a>`survival` | `Tensor.f64` |  |
| <a name="fld-km_fit.se"></a>`se` | `Tensor.f64` |  |
| <a name="fld-km_fit.cilo"></a>`ciLo` | `Tensor.f64` |  |
| <a name="fld-km_fit.cihi"></a>`ciHi` | `Tensor.f64` |  |
| <a name="fld-km_fit.median"></a>`median` | `real option` |  |
| <a name="fld-km_fit.medianci"></a>`medianCi` | `real option * real option` |  |
| <a name="fld-km_fit.ntotal"></a>`nTotal` | `int` |  |
| <a name="fld-km_fit.nevents"></a>`nEvents` | `int` |  |
| <a name="fld-km_fit.conflevel"></a>`confLevel` | `real` |  |

### <a name="type-nelson_aalen_fit"></a>`nelson_aalen_fit`

```sml
type nelson_aalen_fit = {
  times : Tensor.f64,
  nRisk : Tensor.f64,
  nEvent : Tensor.f64,
  cumHazard : Tensor.f64,
  variance : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64,
  survival : Tensor.f64,
  nTotal : int,
  nEvents : int,
  confLevel : real
}
```

Nelson-Aalen cumulative hazard curve fit with Aalen SEs and log-transformed CIs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nelson_aalen_fit.times"></a>`times` | `Tensor.f64` |  |
| <a name="fld-nelson_aalen_fit.nrisk"></a>`nRisk` | `Tensor.f64` |  |
| <a name="fld-nelson_aalen_fit.nevent"></a>`nEvent` | `Tensor.f64` |  |
| <a name="fld-nelson_aalen_fit.cumhazard"></a>`cumHazard` | `Tensor.f64` |  |
| <a name="fld-nelson_aalen_fit.variance"></a>`variance` | `Tensor.f64` |  |
| <a name="fld-nelson_aalen_fit.se"></a>`se` | `Tensor.f64` |  |
| <a name="fld-nelson_aalen_fit.cilo"></a>`ciLo` | `Tensor.f64` |  |
| <a name="fld-nelson_aalen_fit.cihi"></a>`ciHi` | `Tensor.f64` |  |
| <a name="fld-nelson_aalen_fit.survival"></a>`survival` | `Tensor.f64` |  |
| <a name="fld-nelson_aalen_fit.ntotal"></a>`nTotal` | `int` |  |
| <a name="fld-nelson_aalen_fit.nevents"></a>`nEvents` | `int` |  |
| <a name="fld-nelson_aalen_fit.conflevel"></a>`confLevel` | `real` |  |

### <a name="type-turnbull_fit"></a>`turnbull_fit`

```sml
type turnbull_fit = {
  intervals : (real * real) vector,
  mass : Tensor.f64,
  survival : Tensor.f64,
  logLik : real,
  iterations : int,
  converged : bool,
  nTotal : int
}
```

Turnbull self-consistent EM survival fit for arbitrary interval-censored lifetimes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-turnbull_fit.intervals"></a>`intervals` | `(real * real) vector` |  |
| <a name="fld-turnbull_fit.mass"></a>`mass` | `Tensor.f64` |  |
| <a name="fld-turnbull_fit.survival"></a>`survival` | `Tensor.f64` |  |
| <a name="fld-turnbull_fit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-turnbull_fit.iterations"></a>`iterations` | `int` |  |
| <a name="fld-turnbull_fit.converged"></a>`converged` | `bool` |  |
| <a name="fld-turnbull_fit.ntotal"></a>`nTotal` | `int` |  |

### <a name="type-aalen_johansen_fit"></a>`aalen_johansen_fit`

```sml
type aalen_johansen_fit = {
  times : Tensor.f64,
  causes : Tensor.i64,
  nRisk : Tensor.f64,
  nEvent : Tensor.f64,
  overallSurvival : Tensor.f64,
  cif : Tensor.f64,
  variance : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64,
  nTotal : int,
  confLevel : real
}
```

Aalen-Johansen competing-risks cumulative incidence fit across observed causes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aalen_johansen_fit.times"></a>`times` | `Tensor.f64` |  |
| <a name="fld-aalen_johansen_fit.causes"></a>`causes` | `Tensor.i64` |  |
| <a name="fld-aalen_johansen_fit.nrisk"></a>`nRisk` | `Tensor.f64` |  |
| <a name="fld-aalen_johansen_fit.nevent"></a>`nEvent` | `Tensor.f64` |  |
| <a name="fld-aalen_johansen_fit.overallsurvival"></a>`overallSurvival` | `Tensor.f64` |  |
| <a name="fld-aalen_johansen_fit.cif"></a>`cif` | `Tensor.f64` |  |
| <a name="fld-aalen_johansen_fit.variance"></a>`variance` | `Tensor.f64` |  |
| <a name="fld-aalen_johansen_fit.se"></a>`se` | `Tensor.f64` |  |
| <a name="fld-aalen_johansen_fit.cilo"></a>`ciLo` | `Tensor.f64` |  |
| <a name="fld-aalen_johansen_fit.cihi"></a>`ciHi` | `Tensor.f64` |  |
| <a name="fld-aalen_johansen_fit.ntotal"></a>`nTotal` | `int` |  |
| <a name="fld-aalen_johansen_fit.conflevel"></a>`confLevel` | `real` |  |

### <a name="type-surv_diff_result"></a>`surv_diff_result`

```sml
type surv_diff_result = {
  weight : diff_weight,
  groupLabels : Tensor.i64,
  n : Tensor.i64,
  observed : Tensor.f64,
  expected : Tensor.f64,
  statistic : real,
  df : int,
  pValue : real,
  zStat : real option
}
```

Stratified multi-group weighted survival comparison test result ([`survDiff`](#val-survdiff)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-surv_diff_result.weight"></a>`weight` | `diff_weight` |  |
| <a name="fld-surv_diff_result.grouplabels"></a>`groupLabels` | `Tensor.i64` |  |
| <a name="fld-surv_diff_result.n"></a>`n` | `Tensor.i64` |  |
| <a name="fld-surv_diff_result.observed"></a>`observed` | `Tensor.f64` |  |
| <a name="fld-surv_diff_result.expected"></a>`expected` | `Tensor.f64` |  |
| <a name="fld-surv_diff_result.statistic"></a>`statistic` | `real` |  |
| <a name="fld-surv_diff_result.df"></a>`df` | `int` |  |
| <a name="fld-surv_diff_result.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-surv_diff_result.zstat"></a>`zStat` | `real option` |  |

### <a name="type-gray_test_result"></a>`gray_test_result`

```sml
type gray_test_result = {
  cause : int,
  groupLabels : Tensor.i64,
  scores : Tensor.f64,
  cov : Tensor.f64,
  statistic : real,
  df : int,
  pValue : real
}
```

Gray's (1988) competing-risks subdistribution-hazard test result ([`grayTest`](#val-graytest)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gray_test_result.cause"></a>`cause` | `int` |  |
| <a name="fld-gray_test_result.grouplabels"></a>`groupLabels` | `Tensor.i64` |  |
| <a name="fld-gray_test_result.scores"></a>`scores` | `Tensor.f64` |  |
| <a name="fld-gray_test_result.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-gray_test_result.statistic"></a>`statistic` | `real` |  |
| <a name="fld-gray_test_result.df"></a>`df` | `int` |  |
| <a name="fld-gray_test_result.pvalue"></a>`pValue` | `real` |  |

### <a name="type-zph_row"></a>`zph_row`

```sml
type zph_row = {
  name : string,
  rho : real,
  chisq : real,
  df : int,
  pValue : real
}
```

Grambsch-Therneau proportional hazards test row for one covariate or global test.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zph_row.name"></a>`name` | `string` |  |
| <a name="fld-zph_row.rho"></a>`rho` | `real` |  |
| <a name="fld-zph_row.chisq"></a>`chisq` | `real` |  |
| <a name="fld-zph_row.df"></a>`df` | `int` |  |
| <a name="fld-zph_row.pvalue"></a>`pValue` | `real` |  |

### <a name="type-cox_zph_result"></a>`cox_zph_result`

```sml
type cox_zph_result = {
  rows : zph_row vector,
  global : zph_row,
  eventTimes : Tensor.f64,
  transformedTimes : Tensor.f64,
  scaledSchoenfeld : Tensor.f64
}
```

Full Grambsch-Therneau proportional hazards test result ([`coxZph`](#val-coxzph)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cox_zph_result.rows"></a>`rows` | `zph_row vector` |  |
| <a name="fld-cox_zph_result.global"></a>`global` | `zph_row` |  |
| <a name="fld-cox_zph_result.eventtimes"></a>`eventTimes` | `Tensor.f64` |  |
| <a name="fld-cox_zph_result.transformedtimes"></a>`transformedTimes` | `Tensor.f64` |  |
| <a name="fld-cox_zph_result.scaledschoenfeld"></a>`scaledSchoenfeld` | `Tensor.f64` |  |

### <a name="type-concordance_result"></a>`concordance_result`

```sml
type concordance_result = {
  cIndex : real,
  se : real,
  concordant : real,
  discordant : real,
  tiedRisk : real,
  tiedTime : real,
  nPairs : real
}
```

Concordance index result ([`concordance`](#val-concordance)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-concordance_result.cindex"></a>`cIndex` | `real` |  |
| <a name="fld-concordance_result.se"></a>`se` | `real` |  |
| <a name="fld-concordance_result.concordant"></a>`concordant` | `real` |  |
| <a name="fld-concordance_result.discordant"></a>`discordant` | `real` |  |
| <a name="fld-concordance_result.tiedrisk"></a>`tiedRisk` | `real` |  |
| <a name="fld-concordance_result.tiedtime"></a>`tiedTime` | `real` |  |
| <a name="fld-concordance_result.npairs"></a>`nPairs` | `real` |  |

### <a name="type-baseline_hazard"></a>`baseline_hazard`

```sml
type baseline_hazard = {
  strata : Tensor.i64,
  times : Tensor.f64,
  cumHazard : Tensor.f64,
  survival : Tensor.f64
}
```

Breslow cumulative baseline hazard step function by stratum ([`baselineHazard`](#val-baselinehazard)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-baseline_hazard.strata"></a>`strata` | `Tensor.i64` |  |
| <a name="fld-baseline_hazard.times"></a>`times` | `Tensor.f64` |  |
| <a name="fld-baseline_hazard.cumhazard"></a>`cumHazard` | `Tensor.f64` |  |
| <a name="fld-baseline_hazard.survival"></a>`survival` | `Tensor.f64` |  |

### <a name="type-cox_fit"></a>`cox_fit`

```sml
type cox_fit
```

Fitted Cox proportional hazards model.

### <a name="type-fine_gray_fit"></a>`fine_gray_fit`

```sml
type fine_gray_fit
```

Fitted Fine-Gray competing-risks subdistribution proportional hazards model.

### <a name="type-aft_fit"></a>`aft_fit`

```sml
type aft_fit
```

Fitted parametric accelerated failure time (AFT) model.

### <a name="type-frailty_fit"></a>`frailty_fit`

```sml
type frailty_fit
```

Fitted shared Gamma frailty Cox proportional hazards model.

## Non-Parametric Survival &amp; Competing Risks

### <a name="val-kaplanmeier"></a>`kaplanMeier`

```sml
val kaplanMeier : {
  time : Tensor.f64,
  event : Tensor.i64,
  entry : Tensor.f64 option,
  weights : Tensor.f64 option,
  confLevel : real
} -> km_fit
```

`kaplanMeier spec` fits a Kaplan-Meier survival curve with Greenwood SEs and log-log CIs.

Supports right-censoring, left-truncation (`entry`), observation weights, and Brookmeyer-Crowley median CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, invalid `event`/`entry`/`weights`, or invalid `confLevel`.

**Example** `let val t = Tensor.fromRealVector ([4], RealVector.fromList [1.0, 2.0, 3.0, 4.0]) val e = Tensor.fromList TensorDtype.i64 ([4], [1, 0, 1, 1]) val km = kaplanMeier {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95} in Real.== (Option.valOf (#median km), 3.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kaplanmeier.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-kaplanmeier.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-kaplanmeier.entry"></a>`entry` | `Tensor.f64 option` |  |
| <a name="fld-kaplanmeier.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-kaplanmeier.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-rmst"></a>`rmst`

```sml
val rmst : {tau : real} -> km_fit -> {rmst : real, se : real, ciLo : real, ciHi : real}
```

`rmst opts km` computes restricted mean survival time up to horizon `#tau opts` with Greenwood SE and CI.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `#tau opts` is non-finite or `<= 0`.

**Example** `let val t = Tensor.fromRealVector ([2], RealVector.fromList [2.0, 4.0]) val e = Tensor.fromList TensorDtype.i64 ([2], [1, 1]) val km = kaplanMeier {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95} in Real.abs (#rmst (rmst {tau = 4.0} km) - 3.0) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rmst.tau"></a>`tau` | `real` |  |

### <a name="val-nelsonaalen"></a>`nelsonAalen`

```sml
val nelsonAalen : {
  time : Tensor.f64,
  event : Tensor.i64,
  entry : Tensor.f64 option,
  weights : Tensor.f64 option,
  confLevel : real
} -> nelson_aalen_fit
```

`nelsonAalen spec` computes the Nelson-Aalen cumulative hazard estimator with Aalen variance and CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, invalid `event`/`entry`/`weights`, or invalid `confLevel`.

**Example** `let val t = Tensor.fromRealVector ([2], RealVector.fromList [1.0, 2.0]) val e = Tensor.fromList TensorDtype.i64 ([2], [1, 1]) val na = nelsonAalen {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95} in Real.abs (Tensor.get (#cumHazard na, [1]) - 1.5) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nelsonaalen.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-nelsonaalen.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-nelsonaalen.entry"></a>`entry` | `Tensor.f64 option` |  |
| <a name="fld-nelsonaalen.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-nelsonaalen.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-turnbullem"></a>`turnbullEm`

```sml
val turnbullEm : {
  left : Tensor.f64,
  right : Tensor.f64,
  maxIter : int,
  tol : real
} -> turnbull_fit
```

`turnbullEm spec` fits Turnbull's self-consistent EM survival curve for `[left, right]` interval-censored lifetimes.

Exact events satisfy `left = right` and right-censored observations use `right = Real.posInf`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/mismatched inputs, `NaN`, [`Real.posInf`](../../basis/sig/REAL.md#val-posinf) in `left`, `right < left`, or invalid `maxIter`/`tol`.

**Example** `let val l = Tensor.fromRealVector ([2], RealVector.fromList [1.0, 3.0]) val r = Tensor.fromRealVector ([2], RealVector.fromList [2.0, 4.0]) val tb = turnbullEm {left = l, right = r, maxIter = 200, tol = 1.0e~10} in #converged tb andalso Real.abs (Tensor.get (#mass tb, [0]) - 0.5) < 1.0e~8 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-turnbullem.left"></a>`left` | `Tensor.f64` |  |
| <a name="fld-turnbullem.right"></a>`right` | `Tensor.f64` |  |
| <a name="fld-turnbullem.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-turnbullem.tol"></a>`tol` | `real` |  |

### <a name="val-aalenjohansen"></a>`aalenJohansen`

```sml
val aalenJohansen : {
  time : Tensor.f64,
  event : Tensor.i64,
  entry : Tensor.f64 option,
  weights : Tensor.f64 option,
  confLevel : real
} -> aalen_johansen_fit
```

`aalenJohansen spec` estimates competing-risks cumulative incidence functions and Aalen variances.

`event = 0` denotes right-censoring and positive integers `>= 1` denote distinct event causes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, negative event codes, shape mismatch, or invalid `confLevel`.

**Example** `let val t = Tensor.fromRealVector ([2], RealVector.fromList [1.0, 2.0]) val e = Tensor.fromList TensorDtype.i64 ([2], [1, 2]) val aj = aalenJohansen {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95} in Real.abs (Tensor.get (#cif aj, [1, 0]) - 0.5) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aalenjohansen.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-aalenjohansen.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-aalenjohansen.entry"></a>`entry` | `Tensor.f64 option` |  |
| <a name="fld-aalenjohansen.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-aalenjohansen.conflevel"></a>`confLevel` | `real` |  |

## Non-Parametric Hypothesis Tests

### <a name="val-survdiff"></a>`survDiff`

```sml
val survDiff : {
  time : Tensor.f64,
  event : Tensor.i64,
  group : Tensor.i64,
  strata : Tensor.i64 option,
  weight : diff_weight
} -> surv_diff_result
```

`survDiff spec` tests equality of survival curves across groups using weighted log-rank or Fleming-Harrington statistics.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if inputs are non-finite/mismatched, fewer than 2 groups exist, no events occur, or `rho < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-survdiff.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-survdiff.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-survdiff.group"></a>`group` | `Tensor.i64` |  |
| <a name="fld-survdiff.strata"></a>`strata` | `Tensor.i64 option` |  |
| <a name="fld-survdiff.weight"></a>`weight` | `diff_weight` |  |

### <a name="val-graytest"></a>`grayTest`

```sml
val grayTest : {
  time : Tensor.f64,
  event : Tensor.i64,
  group : Tensor.i64,
  cause : int
} -> gray_test_result
```

`grayTest spec` performs Gray's (1988) K-sample test comparing cumulative incidence for `#cause spec` across groups.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if inputs are non-finite/mismatched, `#cause spec <= 0`, fewer than 2 groups exist, or no target events occur.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graytest.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-graytest.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-graytest.group"></a>`group` | `Tensor.i64` |  |
| <a name="fld-graytest.cause"></a>`cause` | `int` |  |

## Semi-Parametric Cox PH &amp; Fine-Gray Regression

### <a name="val-fitcoxph"></a>`fitCoxPh`

```sml
val fitCoxPh : {
  time : Tensor.f64,
  event : Tensor.i64,
  x : Tensor.f64,
  startTime : Tensor.f64 option,
  strata : Tensor.i64 option,
  offset : Tensor.f64 option,
  weights : Tensor.f64 option,
  cluster : Tensor.i64 option,
  robust : bool,
  tieMethod : tie_method,
  ridge : real,
  featureNames : string vector option,
  alpha : real,
  maxIter : int,
  tol : real
} -> cox_fit
```

`fitCoxPh spec` fits a Cox proportional hazards model by Newton-Raphson with step-halving.

Supports Breslow/Efron/Exact ties, `(startTime, time, event)` intervals, stratification, L2 ridge, and robust/clustered SEs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, invalid options, zero events, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcoxph.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-fitcoxph.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-fitcoxph.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitcoxph.starttime"></a>`startTime` | `Tensor.f64 option` |  |
| <a name="fld-fitcoxph.strata"></a>`strata` | `Tensor.i64 option` |  |
| <a name="fld-fitcoxph.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-fitcoxph.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitcoxph.cluster"></a>`cluster` | `Tensor.i64 option` |  |
| <a name="fld-fitcoxph.robust"></a>`robust` | `bool` |  |
| <a name="fld-fitcoxph.tiemethod"></a>`tieMethod` | `tie_method` |  |
| <a name="fld-fitcoxph.ridge"></a>`ridge` | `real` |  |
| <a name="fld-fitcoxph.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitcoxph.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitcoxph.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitcoxph.tol"></a>`tol` | `real` |  |

### <a name="val-coxcoeftable"></a>`coxCoefTable`

```sml
val coxCoefTable : cox_fit -> Regression.coef_row vector
```

`coxCoefTable fit` returns per-covariate estimates, SEs, Wald z-statistics, p-values, and CIs for `fit`.

### <a name="val-coxparams"></a>`coxParams`

```sml
val coxParams : cox_fit -> Tensor.f64
```

`coxParams fit` returns the 1-D `[p]` log hazard ratio parameter vector of `fit`.

### <a name="val-coxcovparams"></a>`coxCovParams`

```sml
val coxCovParams : cox_fit -> Tensor.f64
```

`coxCovParams fit` returns the `[p, p]` parameter covariance matrix of `fit`.

### <a name="val-coxsummary"></a>`coxSummary`

```sml
val coxSummary : cox_fit -> {
  n : int,
  nEvents : int,
  rank : int,
  logLik : real,
  nullLogLik : real,
  lrtStat : real,
  lrtPValue : real,
  scoreStat : real,
  scorePValue : real,
  waldStat : real,
  waldPValue : real,
  concordance : real,
  concordanceSe : real,
  scoreNorm : real,
  iterations : int,
  converged : bool
}
```

`coxSummary fit` returns likelihood, LRT, score, Wald, concordance, and convergence metrics for `fit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coxsummary.n"></a>`n` | `int` |  |
| <a name="fld-coxsummary.nevents"></a>`nEvents` | `int` |  |
| <a name="fld-coxsummary.rank"></a>`rank` | `int` |  |
| <a name="fld-coxsummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-coxsummary.nullloglik"></a>`nullLogLik` | `real` |  |
| <a name="fld-coxsummary.lrtstat"></a>`lrtStat` | `real` |  |
| <a name="fld-coxsummary.lrtpvalue"></a>`lrtPValue` | `real` |  |
| <a name="fld-coxsummary.scorestat"></a>`scoreStat` | `real` |  |
| <a name="fld-coxsummary.scorepvalue"></a>`scorePValue` | `real` |  |
| <a name="fld-coxsummary.waldstat"></a>`waldStat` | `real` |  |
| <a name="fld-coxsummary.waldpvalue"></a>`waldPValue` | `real` |  |
| <a name="fld-coxsummary.concordance"></a>`concordance` | `real` |  |
| <a name="fld-coxsummary.concordancese"></a>`concordanceSe` | `real` |  |
| <a name="fld-coxsummary.scorenorm"></a>`scoreNorm` | `real` |  |
| <a name="fld-coxsummary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-coxsummary.converged"></a>`converged` | `bool` |  |

### <a name="val-coxlinearpredictors"></a>`coxLinearPredictors`

```sml
val coxLinearPredictors : cox_fit -> Tensor.f64
```

`coxLinearPredictors fit` returns the centered 1-D `[n]` linear predictor vector of `fit`.

### <a name="val-coxpredict"></a>`coxPredict`

```sml
val coxPredict : cox_fit -> {xNew : Tensor.f64, offsetNew : Tensor.f64 option} -> {
  linearPredictor : Tensor.f64,
  riskScore : Tensor.f64,
  se : Tensor.f64
}
```

`coxPredict fit spec` computes centered linear predictors, relative risk scores, and SEs at `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xNew` or `offsetNew` has wrong shape or non-finite entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coxpredict.xnew"></a>`xNew` | `Tensor.f64` |  |
| <a name="fld-coxpredict.offsetnew"></a>`offsetNew` | `Tensor.f64 option` |  |

### <a name="val-coxresiduals"></a>`coxResiduals`

```sml
val coxResiduals : cox_residual -> cox_fit -> Tensor.f64
```

`coxResiduals kind fit` extracts martingale, deviance, score, Schoenfeld, or scaled Schoenfeld residuals from `fit`.

### <a name="val-coxzph"></a>`coxZph`

```sml
val coxZph : {transform : zph_transform} -> cox_fit -> cox_zph_result
```

`coxZph opts fit` runs the Grambsch-Therneau proportional hazards test under `#transform opts`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `fit` has too few events or singular residual covariance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coxzph.transform"></a>`transform` | `zph_transform` |  |

### <a name="val-baselinehazard"></a>`baselineHazard`

```sml
val baselineHazard : cox_fit -> baseline_hazard
```

`baselineHazard fit` computes the Breslow cumulative baseline hazard and baseline survival by stratum.

### <a name="val-concordance"></a>`concordance`

```sml
val concordance : {
  method : concordance_method,
  strata : Tensor.i64 option,
  weights : Tensor.f64 option
} -> {
  time : Tensor.f64,
  event : Tensor.i64,
  riskScore : Tensor.f64
} -> concordance_result
```

`concordance opts data` computes Harrell's C-index or Uno's IPCW C-index with standard error.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, invalid weights, or zero comparable pairs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-concordance.method"></a>`method` | `concordance_method` |  |
| <a name="fld-concordance.strata"></a>`strata` | `Tensor.i64 option` |  |
| <a name="fld-concordance.weights"></a>`weights` | `Tensor.f64 option` |  |

### <a name="val-fitfinegray"></a>`fitFineGray`

```sml
val fitFineGray : {
  time : Tensor.f64,
  event : Tensor.i64,
  cause : int,
  x : Tensor.f64,
  strata : Tensor.i64 option,
  offset : Tensor.f64 option,
  featureNames : string vector option,
  alpha : real,
  maxIter : int,
  tol : real
} -> fine_gray_fit
```

`fitFineGray spec` fits a Fine-Gray (1999) subdistribution hazard Cox model with IPCW censoring weights.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, invalid `cause`, zero target events, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitfinegray.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-fitfinegray.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-fitfinegray.cause"></a>`cause` | `int` |  |
| <a name="fld-fitfinegray.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitfinegray.strata"></a>`strata` | `Tensor.i64 option` |  |
| <a name="fld-fitfinegray.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-fitfinegray.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitfinegray.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitfinegray.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitfinegray.tol"></a>`tol` | `real` |  |

### <a name="val-finegraycoeftable"></a>`fineGrayCoefTable`

```sml
val fineGrayCoefTable : fine_gray_fit -> Regression.coef_row vector
```

`fineGrayCoefTable fit` returns per-covariate estimates, robust SEs, Wald z-statistics, p-values, and CIs.

### <a name="val-finegrayparams"></a>`fineGrayParams`

```sml
val fineGrayParams : fine_gray_fit -> Tensor.f64
```

`fineGrayParams fit` returns the 1-D `[p]` subdistribution log hazard ratio vector of `fit`.

### <a name="val-finegraycovparams"></a>`fineGrayCovParams`

```sml
val fineGrayCovParams : fine_gray_fit -> Tensor.f64
```

`fineGrayCovParams fit` returns the `[p, p]` robust sandwich covariance matrix of `fit`.

### <a name="val-finegraysummary"></a>`fineGraySummary`

```sml
val fineGraySummary : fine_gray_fit -> {
  n : int,
  nEventsCause : int,
  nEventsCompeting : int,
  nCensored : int,
  cause : int,
  logLik : real,
  nullLogLik : real,
  waldStat : real,
  waldPValue : real,
  scoreNorm : real,
  iterations : int,
  converged : bool
}
```

`fineGraySummary fit` returns event counts, partial log-likelihood, Wald test, and convergence diagnostics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-finegraysummary.n"></a>`n` | `int` |  |
| <a name="fld-finegraysummary.neventscause"></a>`nEventsCause` | `int` |  |
| <a name="fld-finegraysummary.neventscompeting"></a>`nEventsCompeting` | `int` |  |
| <a name="fld-finegraysummary.ncensored"></a>`nCensored` | `int` |  |
| <a name="fld-finegraysummary.cause"></a>`cause` | `int` |  |
| <a name="fld-finegraysummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-finegraysummary.nullloglik"></a>`nullLogLik` | `real` |  |
| <a name="fld-finegraysummary.waldstat"></a>`waldStat` | `real` |  |
| <a name="fld-finegraysummary.waldpvalue"></a>`waldPValue` | `real` |  |
| <a name="fld-finegraysummary.scorenorm"></a>`scoreNorm` | `real` |  |
| <a name="fld-finegraysummary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-finegraysummary.converged"></a>`converged` | `bool` |  |

## Parametric AFT &amp; Shared Gamma Frailty

### <a name="val-fitaft"></a>`fitAft`

```sml
val fitAft : {
  dist : aft_dist,
  time : Tensor.f64,
  event : Tensor.i64,
  x : Tensor.f64,
  offset : Tensor.f64 option,
  weights : Tensor.f64 option,
  featureNames : string vector option,
  alpha : real,
  maxIter : int,
  tol : real
} -> aft_fit
```

`fitAft spec` fits a parametric AFT model matching `survival::survreg` (`log T = X beta + sigma * eps`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, `time <= 0`, shape mismatch, zero events, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitaft.dist"></a>`dist` | `aft_dist` |  |
| <a name="fld-fitaft.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-fitaft.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-fitaft.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitaft.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-fitaft.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitaft.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitaft.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitaft.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitaft.tol"></a>`tol` | `real` |  |

### <a name="val-aftcoeftable"></a>`aftCoefTable`

```sml
val aftCoefTable : aft_fit -> Regression.coef_row vector
```

`aftCoefTable fit` returns covariate estimates, SEs, z-statistics, p-values, and CIs for `fit`.

### <a name="val-aftparams"></a>`aftParams`

```sml
val aftParams : aft_fit -> Tensor.f64
```

`aftParams fit` returns the 1-D `[p]` regression coefficient vector `beta` of `fit`.

### <a name="val-aftscale"></a>`aftScale`

```sml
val aftScale : aft_fit -> real
```

`aftScale fit` returns the estimated AFT scale parameter `sigma` (`1.0` for [`AftExponential`](#con-aftexponential)).

### <a name="val-aftshape"></a>`aftShape`

```sml
val aftShape : aft_fit -> real option
```

`aftShape fit` returns `SOME Q` for [`AftGenGamma`](#con-aftgengamma) and `NONE` for two-parameter AFT families.

### <a name="val-aftcovparams"></a>`aftCovParams`

```sml
val aftCovParams : aft_fit -> Tensor.f64
```

`aftCovParams fit` returns the covariance matrix over `(beta, log sigma)` (or `(beta, log sigma, Q)`).

### <a name="val-aftsummary"></a>`aftSummary`

```sml
val aftSummary : aft_fit -> {
  dist : aft_dist,
  n : int,
  nEvents : int,
  scale : real,
  scaleSe : real,
  shape : real option,
  logLik : real,
  nullLogLik : real,
  lrtStat : real,
  lrtPValue : real,
  aic : real,
  bic : real,
  scoreNorm : real,
  iterations : int,
  converged : bool
}
```

`aftSummary fit` returns scale, log-likelihood, LRT against null intercept, AIC/BIC, and score norm.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aftsummary.dist"></a>`dist` | `aft_dist` |  |
| <a name="fld-aftsummary.n"></a>`n` | `int` |  |
| <a name="fld-aftsummary.nevents"></a>`nEvents` | `int` |  |
| <a name="fld-aftsummary.scale"></a>`scale` | `real` |  |
| <a name="fld-aftsummary.scalese"></a>`scaleSe` | `real` |  |
| <a name="fld-aftsummary.shape"></a>`shape` | `real option` |  |
| <a name="fld-aftsummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-aftsummary.nullloglik"></a>`nullLogLik` | `real` |  |
| <a name="fld-aftsummary.lrtstat"></a>`lrtStat` | `real` |  |
| <a name="fld-aftsummary.lrtpvalue"></a>`lrtPValue` | `real` |  |
| <a name="fld-aftsummary.aic"></a>`aic` | `real` |  |
| <a name="fld-aftsummary.bic"></a>`bic` | `real` |  |
| <a name="fld-aftsummary.scorenorm"></a>`scoreNorm` | `real` |  |
| <a name="fld-aftsummary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-aftsummary.converged"></a>`converged` | `bool` |  |

### <a name="val-aftpredict"></a>`aftPredict`

```sml
val aftPredict : aft_fit -> {xNew : Tensor.f64, offsetNew : Tensor.f64 option, p : real} -> {
  linearPredictor : Tensor.f64,
  medianTime : Tensor.f64,
  quantileTime : Tensor.f64
}
```

`aftPredict fit spec` predicts linear predictors, median times, and `#p spec`\-quantiles at `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xNew` or `offsetNew` mismatches shape, has non-finite values, or `p` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aftpredict.xnew"></a>`xNew` | `Tensor.f64` |  |
| <a name="fld-aftpredict.offsetnew"></a>`offsetNew` | `Tensor.f64 option` |  |
| <a name="fld-aftpredict.p"></a>`p` | `real` |  |

### <a name="val-fitgammafrailty"></a>`fitGammaFrailty`

```sml
val fitGammaFrailty : {
  time : Tensor.f64,
  event : Tensor.i64,
  x : Tensor.f64,
  cluster : Tensor.i64,
  startTime : Tensor.f64 option,
  strata : Tensor.i64 option,
  offset : Tensor.f64 option,
  tieMethod : tie_method,
  featureNames : string vector option,
  alpha : real,
  maxIter : int,
  tol : real
} -> frailty_fit
```

`fitGammaFrailty spec` fits a shared Gamma frailty Cox model via penalized partial likelihood EM.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, invalid options, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitgammafrailty.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-fitgammafrailty.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-fitgammafrailty.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitgammafrailty.cluster"></a>`cluster` | `Tensor.i64` |  |
| <a name="fld-fitgammafrailty.starttime"></a>`startTime` | `Tensor.f64 option` |  |
| <a name="fld-fitgammafrailty.strata"></a>`strata` | `Tensor.i64 option` |  |
| <a name="fld-fitgammafrailty.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-fitgammafrailty.tiemethod"></a>`tieMethod` | `tie_method` |  |
| <a name="fld-fitgammafrailty.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitgammafrailty.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitgammafrailty.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitgammafrailty.tol"></a>`tol` | `real` |  |

### <a name="val-frailtycoeftable"></a>`frailtyCoefTable`

```sml
val frailtyCoefTable : frailty_fit -> Regression.coef_row vector
```

`frailtyCoefTable fit` returns covariate estimates, SEs, z-statistics, p-values, and CIs for `fit`.

### <a name="val-frailtyparams"></a>`frailtyParams`

```sml
val frailtyParams : frailty_fit -> Tensor.f64
```

`frailtyParams fit` returns the 1-D `[p]` regression coefficient vector `beta` of `fit`.

### <a name="val-frailtycovparams"></a>`frailtyCovParams`

```sml
val frailtyCovParams : frailty_fit -> Tensor.f64
```

`frailtyCovParams fit` returns the `[p, p]` frailty-adjusted parameter covariance matrix of `fit`.

### <a name="val-frailtysummary"></a>`frailtySummary`

```sml
val frailtySummary : frailty_fit -> {
  n : int,
  nEvents : int,
  nClusters : int,
  theta : real,
  thetaSe : real,
  logLik : real,
  marginalLogLik : real,
  lrtFrailtyStat : real,
  lrtFrailtyPValue : real,
  dfEff : real,
  iterations : int,
  converged : bool
}
```

`frailtySummary fit` returns frailty variance `theta`, effective df, marginal log-likelihood, and frailty LRT.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frailtysummary.n"></a>`n` | `int` |  |
| <a name="fld-frailtysummary.nevents"></a>`nEvents` | `int` |  |
| <a name="fld-frailtysummary.nclusters"></a>`nClusters` | `int` |  |
| <a name="fld-frailtysummary.theta"></a>`theta` | `real` |  |
| <a name="fld-frailtysummary.thetase"></a>`thetaSe` | `real` |  |
| <a name="fld-frailtysummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-frailtysummary.marginalloglik"></a>`marginalLogLik` | `real` |  |
| <a name="fld-frailtysummary.lrtfrailtystat"></a>`lrtFrailtyStat` | `real` |  |
| <a name="fld-frailtysummary.lrtfrailtypvalue"></a>`lrtFrailtyPValue` | `real` |  |
| <a name="fld-frailtysummary.dfeff"></a>`dfEff` | `real` |  |
| <a name="fld-frailtysummary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-frailtysummary.converged"></a>`converged` | `bool` |  |

### <a name="val-frailtyterms"></a>`frailtyTerms`

```sml
val frailtyTerms : frailty_fit -> {
  clusterLabels : Tensor.i64,
  frailties : Tensor.f64,
  logFrailties : Tensor.f64
}
```

`frailtyTerms fit` returns cluster IDs, posterior frailty means `z_c`, and log-frailties `log z_c`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frailtyterms.clusterlabels"></a>`clusterLabels` | `Tensor.i64` |  |
| <a name="fld-frailtyterms.frailties"></a>`frailties` | `Tensor.f64` |  |
| <a name="fld-frailtyterms.logfrailties"></a>`logFrailties` | `Tensor.f64` |  |

## Actuarial Life Tables (\`G12AA\`)

### <a name="type-life_table_row"></a>`life_table_row`

```sml
type life_table_row = {
  lower : real,
  upper : real,
  width : real,
  nEnter : real,
  nWithdraw : real,
  nDeath : real,
  nEffective : real,
  mortality : real,
  survivalProb : real,
  cumSurvival : real,
  se : real,
  ciLo : real,
  ciHi : real,
  density : real,
  hazard : real,
  hazardSe : real
}
```

Single interval row of an actuarial life table (`[lo, hi)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-life_table_row.lower"></a>`lower` | `real` |  |
| <a name="fld-life_table_row.upper"></a>`upper` | `real` |  |
| <a name="fld-life_table_row.width"></a>`width` | `real` |  |
| <a name="fld-life_table_row.nenter"></a>`nEnter` | `real` |  |
| <a name="fld-life_table_row.nwithdraw"></a>`nWithdraw` | `real` |  |
| <a name="fld-life_table_row.ndeath"></a>`nDeath` | `real` |  |
| <a name="fld-life_table_row.neffective"></a>`nEffective` | `real` |  |
| <a name="fld-life_table_row.mortality"></a>`mortality` | `real` |  |
| <a name="fld-life_table_row.survivalprob"></a>`survivalProb` | `real` |  |
| <a name="fld-life_table_row.cumsurvival"></a>`cumSurvival` | `real` |  |
| <a name="fld-life_table_row.se"></a>`se` | `real` |  |
| <a name="fld-life_table_row.cilo"></a>`ciLo` | `real` |  |
| <a name="fld-life_table_row.cihi"></a>`ciHi` | `real` |  |
| <a name="fld-life_table_row.density"></a>`density` | `real` |  |
| <a name="fld-life_table_row.hazard"></a>`hazard` | `real` |  |
| <a name="fld-life_table_row.hazardse"></a>`hazardSe` | `real` |  |

### <a name="type-life_table_fit"></a>`life_table_fit`

```sml
type life_table_fit = {
  rows : life_table_row vector,
  nTotal : real,
  nDeaths : real,
  nWithdrawals : real,
  median : real option,
  confLevel : real
}
```

Complete actuarial life table fit across interval boundaries `breaks`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-life_table_fit.rows"></a>`rows` | `life_table_row vector` |  |
| <a name="fld-life_table_fit.ntotal"></a>`nTotal` | `real` |  |
| <a name="fld-life_table_fit.ndeaths"></a>`nDeaths` | `real` |  |
| <a name="fld-life_table_fit.nwithdrawals"></a>`nWithdrawals` | `real` |  |
| <a name="fld-life_table_fit.median"></a>`median` | `real option` |  |
| <a name="fld-life_table_fit.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-lifetablefromcounts"></a>`lifeTableFromCounts`

```sml
val lifeTableFromCounts : {
  breaks : RealVector.vector,
  nEnter0 : real,
  nWithdraw : RealVector.vector,
  nDeath : RealVector.vector,
  confLevel : real
} -> life_table_fit
```

`lifeTableFromCounts spec` constructs an actuarial life table from interval boundaries `breaks` and interval death/withdrawal counts.

Computes effective sample size `n_j - w_j / 2`, Greenwood survival SEs, log-log CIs, midpoint density, and Gehan hazard estimates.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `breaks`, negative counts, mismatched lengths, or invalid `confLevel`.

**Equivalents** NAG `g12aa` (`nag_surviv_life_table`); Gehan (1969).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lifetablefromcounts.breaks"></a>`breaks` | `RealVector.vector` |  |
| <a name="fld-lifetablefromcounts.nenter0"></a>`nEnter0` | `real` |  |
| <a name="fld-lifetablefromcounts.nwithdraw"></a>`nWithdraw` | `RealVector.vector` |  |
| <a name="fld-lifetablefromcounts.ndeath"></a>`nDeath` | `RealVector.vector` |  |
| <a name="fld-lifetablefromcounts.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-lifetable"></a>`lifeTable`

```sml
val lifeTable : {
  time : Tensor.f64,
  event : Tensor.i64,
  breaks : RealVector.vector,
  confLevel : real
} -> life_table_fit
```

`lifeTable spec` tabulates raw survival `(time, event)` observations into an actuarial life table across strictly increasing `breaks`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, invalid `breaks` or `event` codes, shape mismatch, or invalid `confLevel`.

**Equivalents** NAG `g12aa`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lifetable.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-lifetable.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-lifetable.breaks"></a>`breaks` | `RealVector.vector` |  |
| <a name="fld-lifetable.conflevel"></a>`confLevel` | `real` |  |

---

<sub>Generated by runedoc from lib/stats/survival\_sig.sml; do not edit.</sub>
