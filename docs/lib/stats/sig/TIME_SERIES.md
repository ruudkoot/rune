# signature TIME_SERIES

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **TIME_SERIES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 85 of 85 entries documented |
| Tests | not listed |
| Source | [lib/stats/time\_series\_sig.sml](../../../../lib/stats/time_series_sig.sml) |

## Synopsis

```sml
signature TIME_SERIES
structure TimeSeries :> TIME_SERIES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TimeSeries`](../str/TimeSeries.md) | Time series diagnostics, seasonal decomposition, ARIMA/SARIMAX/autoArima/ETS forecasting, VAR/SVAR/IRF/FEVD/Johansen/VECM multivariate analysis, and ARCH-LM, GARCH/EGARCH/GJR-GARCH/APARCH, and DCC-GARCH volatility models. | [lib/stats/time\_series.sml](../../../../lib/stats/time_series.sml) |

Time series diagnostics, seasonal decomposition, ARIMA/SARIMAX/autoArima/ETS
forecasting, VAR/SVAR/IRF/FEVD/Johansen/VECM multivariate analysis, and
ARCH-LM, GARCH/EGARCH/GJR-GARCH/APARCH, and DCC-GARCH volatility models.

## Contents

[Diagnostics, Unit-Root Tests &amp; Decomposition](#diagnostics-unit-root-tests--decomposition) &middot;
[Univariate Forecasting (\`ARIMA\`, \`SARIMAX\`, \`autoArima\`, \`ETS\`)](#univariate-forecasting-arima-sarimax-autoarima-ets) &middot;
[Multivariate Time Series (\`VAR\`, \`SVAR\`, \`IRF\`, \`FEVD\`, \`Johansen\`, \`VECM\`)](#multivariate-time-series-var-svar-irf-fevd-johansen-vecm) &middot;
[Volatility Econometrics (\`ARCH-LM\`, \`GARCH\`, \`EGARCH\`, \`GJR\`, \`APARCH\`, \`DCC\`)](#volatility-econometrics-arch-lm-garch-egarch-gjr-aparch-dcc) &middot;
[VARMA, Transfer Functions / Pre-Whitening, BEKK/CCC-GARCH &amp; Inhomogeneous EMA (\`G13\`)](#varma-transfer-functions--pre-whitening-bekkccc-garch--inhomogeneous-ema-g13)

## Interface

<pre>
signature TIME_SERIES =
sig
  datatype <a href="#type-trend_spec">trend_spec</a> =
      <a href="#con-trendnone">TrendNone</a>
    | <a href="#con-trendconst">TrendConst</a>
    | <a href="#con-trendconsttrend">TrendConstTrend</a>
  datatype <a href="#type-decomp_kind">decomp_kind</a> =
      <a href="#con-additive">Additive</a>
    | <a href="#con-multiplicative">Multiplicative</a>
  type <a href="#type-arima_order">arima_order</a> = {<a href="#fld-arima_order.p">p</a> : int, <a href="#fld-arima_order.d">d</a> : int, <a href="#fld-arima_order.q">q</a> : int}
  type <a href="#type-seasonal_order">seasonal_order</a> = {<a href="#fld-seasonal_order.p">P</a> : int, <a href="#fld-seasonal_order.d">D</a> : int, <a href="#fld-seasonal_order.q">Q</a> : int, <a href="#fld-seasonal_order.s">s</a> : int}
  type <a href="#type-arima_fit">arima_fit</a>
  datatype <a href="#type-ets_error">ets_error</a> =
      <a href="#con-etsadd">EtsAdd</a>
    | <a href="#con-etsmul">EtsMul</a>
  datatype <a href="#type-ets_trend">ets_trend</a> =
      <a href="#con-etstrendnone">EtsTrendNone</a>
    | <a href="#con-etstrendadd">EtsTrendAdd</a>
    | <a href="#con-etstrendadddamped">EtsTrendAddDamped</a>
  datatype <a href="#type-ets_seasonal">ets_seasonal</a> =
      <a href="#con-etsseasnone">EtsSeasNone</a>
    | <a href="#con-etsseasadd">EtsSeasAdd</a>
    | <a href="#con-etsseasmul">EtsSeasMul</a>
  type <a href="#type-ets_fit">ets_fit</a>
  type <a href="#type-var_fit">var_fit</a>
  datatype <a href="#type-svar_kind">svar_kind</a> =
      <a href="#con-shortrun">ShortRun</a>
    | <a href="#con-longrun">LongRun</a>
  type <a href="#type-svar_fit">svar_fit</a>
  type <a href="#type-vecm_fit">vecm_fit</a>
  datatype <a href="#type-garch_model">garch_model</a> =
      <a href="#con-garch">Garch</a>
    | <a href="#con-egarch">Egarch</a>
    | <a href="#con-gjrgarch">GjrGarch</a>
    | <a href="#con-aparch">Aparch</a>
  datatype <a href="#type-garch_dist">garch_dist</a> =
      <a href="#con-innovnormal">InnovNormal</a>
    | <a href="#con-innovstudentt">InnovStudentT</a>
    | <a href="#con-innovskewt">InnovSkewT</a>
    | <a href="#con-innovged">InnovGed</a>
  type <a href="#type-garch_fit">garch_fit</a>
  type <a href="#type-dcc_garch_fit">dcc_garch_fit</a>
  val <a href="#val-acf">acf</a> : {<a href="#fld-acf.maxlag">maxLag</a> : int, <a href="#fld-acf.alpha">alpha</a> : real} -&gt; Tensor.f64 -&gt; {
    acf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-pacf">pacf</a> : {<a href="#fld-pacf.maxlag">maxLag</a> : int, <a href="#fld-pacf.alpha">alpha</a> : real, <a href="#fld-pacf.method">method</a> : string} -&gt; Tensor.f64 -&gt; {
    pacf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-ccf">ccf</a> : {<a href="#fld-ccf.maxlag">maxLag</a> : int, <a href="#fld-ccf.alpha">alpha</a> : real} -&gt; Tensor.f64 * Tensor.f64 -&gt; {
    lags : Tensor.i64,
    ccf : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-ljungbox">ljungBox</a> : {<a href="#fld-ljungbox.lags">lags</a> : int list, <a href="#fld-ljungbox.fitdf">fitDf</a> : int} -&gt; Tensor.f64 -&gt; {
    lags : Tensor.i64,
    stats : Tensor.f64,
    pValues : Tensor.f64
  }
  val <a href="#val-adftest">adfTest</a> : {<a href="#fld-adftest.maxlag">maxLag</a> : int option, <a href="#fld-adftest.trend">trend</a> : trend_spec} -&gt; Tensor.f64 -&gt; {
    stat : real,
    pValue : real,
    usedLag : int,
    nObs : int,
    crit1 : real,
    crit5 : real,
    crit10 : real
  }
  val <a href="#val-kpsstest">kpssTest</a> : {<a href="#fld-kpsstest.trend">trend</a> : trend_spec, <a href="#fld-kpsstest.lags">lags</a> : int option} -&gt; Tensor.f64 -&gt; {
    stat : real,
    pValue : real,
    usedLag : int,
    crit1 : real,
    crit5 : real,
    crit10 : real
  }
  val <a href="#val-phillipsperron">phillipsPerron</a> : {<a href="#fld-phillipsperron.trend">trend</a> : trend_spec, <a href="#fld-phillipsperron.lags">lags</a> : int option} -&gt; Tensor.f64 -&gt; {
    stat : real,
    pValue : real,
    usedLag : int,
    crit1 : real,
    crit5 : real,
    crit10 : real
  }
  val <a href="#val-zivotandrews">zivotAndrews</a> : {<a href="#fld-zivotandrews.trend">trend</a> : trend_spec, <a href="#fld-zivotandrews.trim">trim</a> : real, <a href="#fld-zivotandrews.maxlag">maxLag</a> : int option} -&gt; Tensor.f64 -&gt; {
    stat : real,
    breakIdx : int,
    usedLag : int,
    pValue : real,
    crit1 : real,
    crit5 : real,
    crit10 : real
  }
  val <a href="#val-grangercausality">grangerCausality</a> : {<a href="#fld-grangercausality.maxlag">maxLag</a> : int} -&gt; {x : Tensor.f64, y : Tensor.f64} -&gt; {
    lags : Tensor.i64,
    fStats : Tensor.f64,
    pValues : Tensor.f64,
    lrStats : Tensor.f64,
    lrPValues : Tensor.f64
  }
  val <a href="#val-decompose">decompose</a> : {<a href="#fld-decompose.period">period</a> : int, <a href="#fld-decompose.kind">kind</a> : decomp_kind} -&gt; Tensor.f64 -&gt; {
    observed : Tensor.f64,
    trend : Tensor.f64,
    seasonal : Tensor.f64,
    resid : Tensor.f64
  }
  val <a href="#val-stl">stl</a> : {
    <a href="#fld-stl.period">period</a> : int,
    <a href="#fld-stl.swindow">sWindow</a> : int option,
    <a href="#fld-stl.twindow">tWindow</a> : int option,
    <a href="#fld-stl.lwindow">lWindow</a> : int option,
    <a href="#fld-stl.sdegree">sDegree</a> : int,
    <a href="#fld-stl.tdegree">tDegree</a> : int,
    <a href="#fld-stl.ldegree">lDegree</a> : int,
    <a href="#fld-stl.inner">inner</a> : int,
    <a href="#fld-stl.outer">outer</a> : int,
    <a href="#fld-stl.robust">robust</a> : bool
  } -&gt; Tensor.f64 -&gt; {
    observed : Tensor.f64,
    trend : Tensor.f64,
    seasonal : Tensor.f64,
    resid : Tensor.f64,
    weights : Tensor.f64
  }
  val <a href="#val-hpfilter">hpFilter</a> : {<a href="#fld-hpfilter.lambda">lambda</a> : real} -&gt; Tensor.f64 -&gt; {
    trend : Tensor.f64,
    cycle : Tensor.f64
  }
  val <a href="#val-periodogram">periodogram</a> : {<a href="#fld-periodogram.detrend">detrend</a> : bool, <a href="#fld-periodogram.window">window</a> : string option} -&gt; Tensor.f64 -&gt; {
    freqs : Tensor.f64,
    power : Tensor.f64
  }
  val <a href="#val-welchpsd">welchPsd</a> : {<a href="#fld-welchpsd.nperseg">nPerSeg</a> : int, <a href="#fld-welchpsd.noverlap">nOverlap</a> : int option, <a href="#fld-welchpsd.window">window</a> : string} -&gt; Tensor.f64 -&gt; {
    freqs : Tensor.f64,
    power : Tensor.f64
  }
  val <a href="#val-fitarima">fitArima</a> : {<a href="#fld-fitarima.order">order</a> : arima_order, <a href="#fld-fitarima.trend">trend</a> : bool} -&gt; Tensor.f64 -&gt; arima_fit
  val <a href="#val-fitsarimax">fitSarimax</a> : {
    <a href="#fld-fitsarimax.order">order</a> : arima_order,
    <a href="#fld-fitsarimax.seasonal">seasonal</a> : seasonal_order,
    <a href="#fld-fitsarimax.exog">exog</a> : Tensor.f64 option,
    <a href="#fld-fitsarimax.trend">trend</a> : bool,
    <a href="#fld-fitsarimax.enforcestationarity">enforceStationarity</a> : bool,
    <a href="#fld-fitsarimax.enforceinvertibility">enforceInvertibility</a> : bool
  } -&gt; Tensor.f64 -&gt; arima_fit
  val <a href="#val-autoarima">autoArima</a> : {
    <a href="#fld-autoarima.maxp">maxP</a> : int,
    <a href="#fld-autoarima.maxd">maxD</a> : int,
    <a href="#fld-autoarima.maxq">maxQ</a> : int,
    <a href="#fld-autoarima.maxsp">maxSP</a> : int,
    <a href="#fld-autoarima.maxsd">maxSD</a> : int,
    <a href="#fld-autoarima.maxsq">maxSQ</a> : int,
    <a href="#fld-autoarima.period">period</a> : int,
    <a href="#fld-autoarima.exog">exog</a> : Tensor.f64 option,
    <a href="#fld-autoarima.seasonal">seasonal</a> : bool,
    <a href="#fld-autoarima.stepwise">stepwise</a> : bool,
    <a href="#fld-autoarima.ic">ic</a> : string
  } -&gt; Tensor.f64 -&gt; arima_fit
  val <a href="#val-forecastarima">forecastArima</a> : {<a href="#fld-forecastarima.horizon">horizon</a> : int, <a href="#fld-forecastarima.alpha">alpha</a> : real, <a href="#fld-forecastarima.exogfuture">exogFuture</a> : Tensor.f64 option} -&gt; arima_fit -&gt; {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-arimasummary">arimaSummary</a> : arima_fit -&gt; {
    <a href="#fld-arimasummary.order">order</a> : arima_order,
    <a href="#fld-arimasummary.seasonal">seasonal</a> : seasonal_order,
    <a href="#fld-arimasummary.n">n</a> : int,
    <a href="#fld-arimasummary.neff">nEff</a> : int,
    <a href="#fld-arimasummary.sigma2">sigma2</a> : real,
    <a href="#fld-arimasummary.loglik">logLik</a> : real,
    <a href="#fld-arimasummary.aic">aic</a> : real,
    <a href="#fld-arimasummary.aicc">aicc</a> : real,
    <a href="#fld-arimasummary.bic">bic</a> : real,
    <a href="#fld-arimasummary.converged">converged</a> : bool
  }
  val <a href="#val-arimacoeftable">arimaCoefTable</a> : arima_fit -&gt; Regression.coef_row vector
  val <a href="#val-arimaparams">arimaParams</a> : arima_fit -&gt; {
    <a href="#fld-arimaparams.ar">ar</a> : Tensor.f64,
    <a href="#fld-arimaparams.ma">ma</a> : Tensor.f64,
    <a href="#fld-arimaparams.sar">sar</a> : Tensor.f64,
    <a href="#fld-arimaparams.sma">sma</a> : Tensor.f64,
    <a href="#fld-arimaparams.trend">trend</a> : real option,
    <a href="#fld-arimaparams.exog">exog</a> : Tensor.f64 option
  }
  val <a href="#val-arimaresiduals">arimaResiduals</a> : arima_fit -&gt; Tensor.f64
  val <a href="#val-arimafitted">arimaFitted</a> : arima_fit -&gt; Tensor.f64
  val <a href="#val-fitets">fitEts</a> : {
    <a href="#fld-fitets.error">error</a> : ets_error option,
    <a href="#fld-fitets.trend">trend</a> : ets_trend option,
    <a href="#fld-fitets.seasonal">seasonal</a> : ets_seasonal option,
    <a href="#fld-fitets.period">period</a> : int,
    <a href="#fld-fitets.damped">damped</a> : bool option
  } -&gt; Tensor.f64 -&gt; ets_fit
  val <a href="#val-forecastets">forecastEts</a> : {<a href="#fld-forecastets.horizon">horizon</a> : int, <a href="#fld-forecastets.alpha">alpha</a> : real} -&gt; ets_fit -&gt; {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-etssummary">etsSummary</a> : ets_fit -&gt; {
    <a href="#fld-etssummary.error">error</a> : ets_error,
    <a href="#fld-etssummary.trend">trend</a> : ets_trend,
    <a href="#fld-etssummary.seasonal">seasonal</a> : ets_seasonal,
    <a href="#fld-etssummary.period">period</a> : int,
    <a href="#fld-etssummary.alpha">alpha</a> : real,
    <a href="#fld-etssummary.beta">beta</a> : real option,
    <a href="#fld-etssummary.gamma">gamma</a> : real option,
    <a href="#fld-etssummary.phi">phi</a> : real option,
    <a href="#fld-etssummary.sigma2">sigma2</a> : real,
    <a href="#fld-etssummary.loglik">logLik</a> : real,
    <a href="#fld-etssummary.aic">aic</a> : real,
    <a href="#fld-etssummary.aicc">aicc</a> : real,
    <a href="#fld-etssummary.bic">bic</a> : real,
    <a href="#fld-etssummary.converged">converged</a> : bool
  }
  val <a href="#val-etsfitted">etsFitted</a> : ets_fit -&gt; Tensor.f64
  val <a href="#val-etsresiduals">etsResiduals</a> : ets_fit -&gt; Tensor.f64
  val <a href="#val-fitvar">fitVar</a> : {
    <a href="#fld-fitvar.lags">lags</a> : int option,
    <a href="#fld-fitvar.maxlag">maxLag</a> : int,
    <a href="#fld-fitvar.ic">ic</a> : string,
    <a href="#fld-fitvar.trend">trend</a> : trend_spec,
    <a href="#fld-fitvar.exog">exog</a> : Tensor.f64 option
  } -&gt; Tensor.f64 -&gt; var_fit
  val <a href="#val-varsummary">varSummary</a> : var_fit -&gt; {
    <a href="#fld-varsummary.lags">lags</a> : int,
    <a href="#fld-varsummary.k">k</a> : int,
    <a href="#fld-varsummary.nobs">nObs</a> : int,
    <a href="#fld-varsummary.loglik">logLik</a> : real,
    <a href="#fld-varsummary.aic">aic</a> : real,
    <a href="#fld-varsummary.bic">bic</a> : real,
    <a href="#fld-varsummary.hqic">hqic</a> : real,
    <a href="#fld-varsummary.fpe">fpe</a> : real,
    <a href="#fld-varsummary.isstable">isStable</a> : bool
  }
  val <a href="#val-varcoefs">varCoefs</a> : var_fit -&gt; {
    <a href="#fld-varcoefs.coefs">coefs</a> : Tensor.f64,
    <a href="#fld-varcoefs.intercept">intercept</a> : Tensor.f64 option,
    <a href="#fld-varcoefs.cov">cov</a> : Tensor.f64
  }
  val <a href="#val-varresiduals">varResiduals</a> : var_fit -&gt; Tensor.f64
  val <a href="#val-forecastvar">forecastVar</a> : {<a href="#fld-forecastvar.horizon">horizon</a> : int, <a href="#fld-forecastvar.alpha">alpha</a> : real, <a href="#fld-forecastvar.exogfuture">exogFuture</a> : Tensor.f64 option} -&gt; var_fit -&gt; {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-fitsvar">fitSvar</a> : {
    <a href="#fld-fitsvar.kind">kind</a> : svar_kind,
    <a href="#fld-fitsvar.amask">aMask</a> : Tensor.f64 option,
    <a href="#fld-fitsvar.bmask">bMask</a> : Tensor.f64 option
  } -&gt; var_fit -&gt; svar_fit
  val <a href="#val-svarmats">svarMats</a> : svar_fit -&gt; {
    <a href="#fld-svarmats.amat">aMat</a> : Tensor.f64,
    <a href="#fld-svarmats.bmat">bMat</a> : Tensor.f64,
    <a href="#fld-svarmats.impact">impact</a> : Tensor.f64,
    <a href="#fld-svarmats.loglik">logLik</a> : real
  }
  val <a href="#val-irf">irf</a> : {
    <a href="#fld-irf.horizon">horizon</a> : int,
    <a href="#fld-irf.orthogonalized">orthogonalized</a> : bool,
    <a href="#fld-irf.cumulative">cumulative</a> : bool,
    <a href="#fld-irf.bootstrapreps">bootstrapReps</a> : int,
    <a href="#fld-irf.alpha">alpha</a> : real,
    <a href="#fld-irf.seed">seed</a> : Word64.word
  } -&gt; var_fit -&gt; {
    irf : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-svarirf">svarIrf</a> : {
    <a href="#fld-svarirf.horizon">horizon</a> : int,
    <a href="#fld-svarirf.cumulative">cumulative</a> : bool,
    <a href="#fld-svarirf.bootstrapreps">bootstrapReps</a> : int,
    <a href="#fld-svarirf.alpha">alpha</a> : real,
    <a href="#fld-svarirf.seed">seed</a> : Word64.word
  } -&gt; svar_fit -&gt; {
    irf : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-fevd">fevd</a> : {<a href="#fld-fevd.horizon">horizon</a> : int} -&gt; var_fit -&gt; Tensor.f64
  val <a href="#val-johansentest">johansenTest</a> : {<a href="#fld-johansentest.lags">lags</a> : int, <a href="#fld-johansentest.detorder">detOrder</a> : int} -&gt; Tensor.f64 -&gt; {
    eigenvalues : Tensor.f64,
    eigenvectors : Tensor.f64,
    traceStats : Tensor.f64,
    maxEigStats : Tensor.f64,
    traceCrit90 : Tensor.f64,
    traceCrit95 : Tensor.f64,
    traceCrit99 : Tensor.f64,
    maxEigCrit90 : Tensor.f64,
    maxEigCrit95 : Tensor.f64,
    maxEigCrit99 : Tensor.f64,
    tracePValues : Tensor.f64,
    maxEigPValues : Tensor.f64,
    rank95 : int
  }
  val <a href="#val-fitvecm">fitVecm</a> : {<a href="#fld-fitvecm.lags">lags</a> : int, <a href="#fld-fitvecm.rank">rank</a> : int, <a href="#fld-fitvecm.detorder">detOrder</a> : int} -&gt; Tensor.f64 -&gt; vecm_fit
  val <a href="#val-vecmsummary">vecmSummary</a> : vecm_fit -&gt; {
    <a href="#fld-vecmsummary.rank">rank</a> : int,
    <a href="#fld-vecmsummary.lags">lags</a> : int,
    <a href="#fld-vecmsummary.k">k</a> : int,
    <a href="#fld-vecmsummary.nobs">nObs</a> : int,
    <a href="#fld-vecmsummary.alpha">alpha</a> : Tensor.f64,
    <a href="#fld-vecmsummary.beta">beta</a> : Tensor.f64,
    <a href="#fld-vecmsummary.gamma">gamma</a> : Tensor.f64,
    <a href="#fld-vecmsummary.cov">cov</a> : Tensor.f64,
    <a href="#fld-vecmsummary.loglik">logLik</a> : real,
    <a href="#fld-vecmsummary.aic">aic</a> : real,
    <a href="#fld-vecmsummary.bic">bic</a> : real
  }
  val <a href="#val-forecastvecm">forecastVecm</a> : {<a href="#fld-forecastvecm.horizon">horizon</a> : int, <a href="#fld-forecastvecm.alpha">alpha</a> : real} -&gt; vecm_fit -&gt; {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-archlmtest">archLmTest</a> : {<a href="#fld-archlmtest.lags">lags</a> : int} -&gt; Tensor.f64 -&gt; {
    stat : real,
    df : int,
    pValue : real
  }
  val <a href="#val-fitgarch">fitGarch</a> : {
    <a href="#fld-fitgarch.model">model</a> : garch_model,
    <a href="#fld-fitgarch.dist">dist</a> : garch_dist,
    <a href="#fld-fitgarch.p">p</a> : int,
    <a href="#fld-fitgarch.q">q</a> : int,
    <a href="#fld-fitgarch.meanorder">meanOrder</a> : int,
    <a href="#fld-fitgarch.includemean">includeMean</a> : bool
  } -&gt; Tensor.f64 -&gt; garch_fit
  val <a href="#val-garchsummary">garchSummary</a> : garch_fit -&gt; {
    <a href="#fld-garchsummary.model">model</a> : garch_model,
    <a href="#fld-garchsummary.dist">dist</a> : garch_dist,
    <a href="#fld-garchsummary.p">p</a> : int,
    <a href="#fld-garchsummary.q">q</a> : int,
    <a href="#fld-garchsummary.n">n</a> : int,
    <a href="#fld-garchsummary.loglik">logLik</a> : real,
    <a href="#fld-garchsummary.aic">aic</a> : real,
    <a href="#fld-garchsummary.bic">bic</a> : real,
    <a href="#fld-garchsummary.persistence">persistence</a> : real,
    <a href="#fld-garchsummary.converged">converged</a> : bool
  }
  val <a href="#val-garchcoeftable">garchCoefTable</a> : garch_fit -&gt; Regression.coef_row vector
  val <a href="#val-garchqmlcoeftable">garchQmlCoefTable</a> : garch_fit -&gt; Regression.coef_row vector
  val <a href="#val-garchvolatility">garchVolatility</a> : garch_fit -&gt; Tensor.f64
  val <a href="#val-garchresiduals">garchResiduals</a> : garch_fit -&gt; Tensor.f64
  val <a href="#val-garchstdresiduals">garchStdResiduals</a> : garch_fit -&gt; Tensor.f64
  val <a href="#val-forecastgarch">forecastGarch</a> : {<a href="#fld-forecastgarch.horizon">horizon</a> : int} -&gt; garch_fit -&gt; {
    mean : Tensor.f64,
    variance : Tensor.f64,
    volatility : Tensor.f64
  }
  val <a href="#val-fitdccgarch">fitDccGarch</a> : {
    <a href="#fld-fitdccgarch.univariatemodel">univariateModel</a> : garch_model,
    <a href="#fld-fitdccgarch.dist">dist</a> : garch_dist,
    <a href="#fld-fitdccgarch.p">p</a> : int,
    <a href="#fld-fitdccgarch.q">q</a> : int,
    <a href="#fld-fitdccgarch.dcca">dccA</a> : int,
    <a href="#fld-fitdccgarch.dccb">dccB</a> : int
  } -&gt; Tensor.f64 -&gt; dcc_garch_fit
  val <a href="#val-dccsummary">dccSummary</a> : dcc_garch_fit -&gt; {
    <a href="#fld-dccsummary.k">k</a> : int,
    <a href="#fld-dccsummary.n">n</a> : int,
    <a href="#fld-dccsummary.dccalpha">dccAlpha</a> : Tensor.f64,
    <a href="#fld-dccsummary.dccbeta">dccBeta</a> : Tensor.f64,
    <a href="#fld-dccsummary.loglik">logLik</a> : real,
    <a href="#fld-dccsummary.aic">aic</a> : real,
    <a href="#fld-dccsummary.bic">bic</a> : real,
    <a href="#fld-dccsummary.converged">converged</a> : bool
  }
  val <a href="#val-dcccorrelations">dccCorrelations</a> : dcc_garch_fit -&gt; Tensor.f64
  val <a href="#val-dcccovariances">dccCovariances</a> : dcc_garch_fit -&gt; Tensor.f64
  val <a href="#val-forecastdccgarch">forecastDccGarch</a> : {<a href="#fld-forecastdccgarch.horizon">horizon</a> : int} -&gt; dcc_garch_fit -&gt; {
    correlations : Tensor.f64,
    covariances : Tensor.f64
  }
  type <a href="#type-varma_fit">varma_fit</a> = {
    <a href="#fld-varma_fit.p">p</a> : int,
    <a href="#fld-varma_fit.q">q</a> : int,
    <a href="#fld-varma_fit.k">k</a> : int,
    <a href="#fld-varma_fit.nobs">nObs</a> : int,
    <a href="#fld-varma_fit.mean">mean</a> : Tensor.f64,
    <a href="#fld-varma_fit.ar">ar</a> : Tensor.f64,
    <a href="#fld-varma_fit.ma">ma</a> : Tensor.f64,
    <a href="#fld-varma_fit.cov">cov</a> : Tensor.f64,
    <a href="#fld-varma_fit.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-varma_fit.lasty">lastY</a> : Tensor.f64,
    <a href="#fld-varma_fit.lasteps">lastEps</a> : Tensor.f64,
    <a href="#fld-varma_fit.loglik">logLik</a> : real,
    <a href="#fld-varma_fit.aic">aic</a> : real,
    <a href="#fld-varma_fit.bic">bic</a> : real,
    <a href="#fld-varma_fit.converged">converged</a> : bool
  }
  type <a href="#type-transfer_fit">transfer_fit</a> = {
    <a href="#fld-transfer_fit.delay">delay</a> : int,
    <a href="#fld-transfer_fit.intercept">intercept</a> : real,
    <a href="#fld-transfer_fit.omega">omega</a> : RealVector.vector,
    <a href="#fld-transfer_fit.delta">delta</a> : RealVector.vector,
    <a href="#fld-transfer_fit.ar">ar</a> : RealVector.vector,
    <a href="#fld-transfer_fit.ma">ma</a> : RealVector.vector,
    <a href="#fld-transfer_fit.sigma2">sigma2</a> : real,
    <a href="#fld-transfer_fit.fitted">fitted</a> : Tensor.f64,
    <a href="#fld-transfer_fit.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-transfer_fit.loglik">logLik</a> : real,
    <a href="#fld-transfer_fit.aic">aic</a> : real,
    <a href="#fld-transfer_fit.bic">bic</a> : real,
    <a href="#fld-transfer_fit.converged">converged</a> : bool
  }
  type <a href="#type-ccc_garch_fit">ccc_garch_fit</a> = {
    <a href="#fld-ccc_garch_fit.k">k</a> : int,
    <a href="#fld-ccc_garch_fit.n">n</a> : int,
    <a href="#fld-ccc_garch_fit.corr">corr</a> : Tensor.f64,
    <a href="#fld-ccc_garch_fit.volatilities">volatilities</a> : Tensor.f64,
    <a href="#fld-ccc_garch_fit.covariances">covariances</a> : Tensor.f64,
    <a href="#fld-ccc_garch_fit.loglik">logLik</a> : real,
    <a href="#fld-ccc_garch_fit.aic">aic</a> : real,
    <a href="#fld-ccc_garch_fit.bic">bic</a> : real
  }
  type <a href="#type-bekk_garch_fit">bekk_garch_fit</a> = {
    <a href="#fld-bekk_garch_fit.k">k</a> : int,
    <a href="#fld-bekk_garch_fit.n">n</a> : int,
    <a href="#fld-bekk_garch_fit.diagonal">diagonal</a> : bool,
    <a href="#fld-bekk_garch_fit.cmat">cMat</a> : Tensor.f64,
    <a href="#fld-bekk_garch_fit.amat">aMat</a> : Tensor.f64,
    <a href="#fld-bekk_garch_fit.bmat">bMat</a> : Tensor.f64,
    <a href="#fld-bekk_garch_fit.covariances">covariances</a> : Tensor.f64,
    <a href="#fld-bekk_garch_fit.loglik">logLik</a> : real,
    <a href="#fld-bekk_garch_fit.aic">aic</a> : real,
    <a href="#fld-bekk_garch_fit.bic">bic</a> : real,
    <a href="#fld-bekk_garch_fit.converged">converged</a> : bool
  }
  datatype <a href="#type-inhomo_interp">inhomo_interp</a> =
      <a href="#con-interpprevious">InterpPrevious</a>
    | <a href="#con-interplinear">InterpLinear</a>
    | <a href="#con-interpnext">InterpNext</a>
  val <a href="#val-fitvarma">fitVarma</a> : {
    <a href="#fld-fitvarma.limits">limits</a> : StatsLimits.t,
    <a href="#fld-fitvarma.p">p</a> : int,
    <a href="#fld-fitvarma.q">q</a> : int,
    <a href="#fld-fitvarma.maxiter">maxIter</a> : int
  } -&gt; Tensor.f64 -&gt; varma_fit
  val <a href="#val-forecastvarma">forecastVarma</a> : {<a href="#fld-forecastvarma.horizon">horizon</a> : int} -&gt; varma_fit -&gt; {
    mean : Tensor.f64,
    cov : Tensor.f64
  }
  val <a href="#val-prewhiten">prewhiten</a> : {<a href="#fld-prewhiten.arorder">arOrder</a> : int, <a href="#fld-prewhiten.maxlag">maxLag</a> : int, <a href="#fld-prewhiten.alpha">alpha</a> : real} -&gt; Tensor.f64 * Tensor.f64 -&gt; {
    arFilter : RealVector.vector,
    alphaX : Tensor.f64,
    betaY : Tensor.f64,
    lags : Tensor.i64,
    ccf : Tensor.f64
  }
  val <a href="#val-fittransferfunction">fitTransferFunction</a> : {
    <a href="#fld-fittransferfunction.limits">limits</a> : StatsLimits.t,
    <a href="#fld-fittransferfunction.delay">delay</a> : int,
    <a href="#fld-fittransferfunction.border">bOrder</a> : int,
    <a href="#fld-fittransferfunction.rorder">rOrder</a> : int,
    <a href="#fld-fittransferfunction.arorder">arOrder</a> : int,
    <a href="#fld-fittransferfunction.maorder">maOrder</a> : int,
    <a href="#fld-fittransferfunction.maxiter">maxIter</a> : int
  } -&gt; {x : Tensor.f64, y : Tensor.f64} -&gt; transfer_fit
  val <a href="#val-fitcccgarch">fitCccGarch</a> : {<a href="#fld-fitcccgarch.p">p</a> : int, <a href="#fld-fitcccgarch.q">q</a> : int} -&gt; Tensor.f64 -&gt; ccc_garch_fit
  val <a href="#val-fitbekkgarch">fitBekkGarch</a> : {
    <a href="#fld-fitbekkgarch.limits">limits</a> : StatsLimits.t,
    <a href="#fld-fitbekkgarch.diagonal">diagonal</a> : bool,
    <a href="#fld-fitbekkgarch.maxiter">maxIter</a> : int
  } -&gt; Tensor.f64 -&gt; bekk_garch_fit
  val <a href="#val-inhomogeneousema">inhomogeneousEma</a> : {
    <a href="#fld-inhomogeneousema.tau">tau</a> : real,
    <a href="#fld-inhomogeneousema.order">order</a> : int,
    <a href="#fld-inhomogeneousema.interp">interp</a> : inhomo_interp
  } -&gt; {
    times : RealVector.vector,
    values : RealVector.vector
  } -&gt; {
    ema : RealVector.vector,
    emaStages : Tensor.f64,
    volatility : RealVector.vector
  }
end
</pre>

### <a name="type-trend_spec"></a>`trend_spec`

```sml
datatype trend_spec =
    TrendNone
  | TrendConst
  | TrendConstTrend
```

Deterministic trend specification for unit-root tests and VAR/VECM models.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-trendnone"></a>`TrendNone` |  | No intercept or linear time trend. |
| <a name="con-trendconst"></a>`TrendConst` |  | Intercept (constant drift) only. |
| <a name="con-trendconsttrend"></a>`TrendConstTrend` |  | Intercept and linear time trend. |

### <a name="type-decomp_kind"></a>`decomp_kind`

```sml
datatype decomp_kind =
    Additive
  | Multiplicative
```

Classical seasonal decomposition mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-additive"></a>`Additive` |  | `y = trend + seasonal + resid`. |
| <a name="con-multiplicative"></a>`Multiplicative` |  | `y = trend * seasonal * resid` for positive series. |

### <a name="type-arima_order"></a>`arima_order`

```sml
type arima_order = {p : int, d : int, q : int}
```

Non-seasonal ARIMA order `(p, d, q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arima_order.p"></a>`p` | `int` |  |
| <a name="fld-arima_order.d"></a>`d` | `int` |  |
| <a name="fld-arima_order.q"></a>`q` | `int` |  |

### <a name="type-seasonal_order"></a>`seasonal_order`

```sml
type seasonal_order = {P : int, D : int, Q : int, s : int}
```

Seasonal ARIMA order `(P, D, Q)_s`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-seasonal_order.p"></a>`P` | `int` |  |
| <a name="fld-seasonal_order.d"></a>`D` | `int` |  |
| <a name="fld-seasonal_order.q"></a>`Q` | `int` |  |
| <a name="fld-seasonal_order.s"></a>`s` | `int` |  |

### <a name="type-arima_fit"></a>`arima_fit`

```sml
type arima_fit
```

Fitted `ARIMA` or `SARIMAX` model estimated by CSS initialization and exact Kalman MLE.

### <a name="type-ets_error"></a>`ets_error`

```sml
datatype ets_error =
    EtsAdd
  | EtsMul
```

Error component specification for exponential smoothing (`ETS`) state-space models.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-etsadd"></a>`EtsAdd` |  | Additive observation errors. |
| <a name="con-etsmul"></a>`EtsMul` |  | Multiplicative observation errors requiring strictly positive data. |

### <a name="type-ets_trend"></a>`ets_trend`

```sml
datatype ets_trend =
    EtsTrendNone
  | EtsTrendAdd
  | EtsTrendAddDamped
```

Trend component specification for exponential smoothing (`ETS`) state-space models.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-etstrendnone"></a>`EtsTrendNone` |  | No trend component. |
| <a name="con-etstrendadd"></a>`EtsTrendAdd` |  | Additive linear trend component. |
| <a name="con-etstrendadddamped"></a>`EtsTrendAddDamped` |  | Damped additive linear trend component. |

### <a name="type-ets_seasonal"></a>`ets_seasonal`

```sml
datatype ets_seasonal =
    EtsSeasNone
  | EtsSeasAdd
  | EtsSeasMul
```

Seasonal component specification for exponential smoothing (`ETS`) state-space models.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-etsseasnone"></a>`EtsSeasNone` |  | No seasonal component. |
| <a name="con-etsseasadd"></a>`EtsSeasAdd` |  | Additive seasonal component. |
| <a name="con-etsseasmul"></a>`EtsSeasMul` |  | Multiplicative seasonal component requiring strictly positive data. |

### <a name="type-ets_fit"></a>`ets_fit`

```sml
type ets_fit
```

Fitted exponential smoothing (`ETS`) state-space model.

### <a name="type-var_fit"></a>`var_fit`

```sml
type var_fit
```

Fitted vector autoregression (`VAR` or `VARX`) model.

### <a name="type-svar_kind"></a>`svar_kind`

```sml
datatype svar_kind =
    ShortRun
  | LongRun
```

Structural VAR identification scheme.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shortrun"></a>`ShortRun` |  | Contemporaneous structural restrictions `A u_t = B e_t`. |
| <a name="con-longrun"></a>`LongRun` |  | Blanchard-Quah long-run cumulative impact restrictions. |

### <a name="type-svar_fit"></a>`svar_fit`

```sml
type svar_fit
```

Fitted structural vector autoregression (`SVAR`) model.

### <a name="type-vecm_fit"></a>`vecm_fit`

```sml
type vecm_fit
```

Fitted vector error-correction model (`VECM`).

### <a name="type-garch_model"></a>`garch_model`

```sml
datatype garch_model =
    Garch
  | Egarch
  | GjrGarch
  | Aparch
```

Conditional heteroskedasticity model family.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-garch"></a>`Garch` |  | Standard symmetric GARCH(p, q). |
| <a name="con-egarch"></a>`Egarch` |  | Nelson exponential EGARCH(p, q) in log-variance. |
| <a name="con-gjrgarch"></a>`GjrGarch` |  | Glosten-Jagannathan-Runkle asymmetric GJR-GARCH(p, q). |
| <a name="con-aparch"></a>`Aparch` |  | Ding-Granger-Engle asymmetric power APARCH(p, q). |

### <a name="type-garch_dist"></a>`garch_dist`

```sml
datatype garch_dist =
    InnovNormal
  | InnovStudentT
  | InnovSkewT
  | InnovGed
```

Conditional innovation distribution for univariate and multivariate GARCH models.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-innovnormal"></a>`InnovNormal` |  | Standard Gaussian innovations. |
| <a name="con-innovstudentt"></a>`InnovStudentT` |  | Standardized Student's t innovations (`df > 2`). |
| <a name="con-innovskewt"></a>`InnovSkewT` |  | Hansen standardized skewed Student's t innovations (`df > 2`, `lambda in (-1, 1)`). |
| <a name="con-innovged"></a>`InnovGed` |  | Standardized Generalized Error Distribution innovations (`nu > 0`). |

### <a name="type-garch_fit"></a>`garch_fit`

```sml
type garch_fit
```

Fitted univariate GARCH-family volatility model with classical and QML covariances.

### <a name="type-dcc_garch_fit"></a>`dcc_garch_fit`

```sml
type dcc_garch_fit
```

Fitted Engle dynamic conditional correlation (`DCC-GARCH`) multivariate volatility model.

## Diagnostics, Unit-Root Tests &amp; Decomposition

### <a name="val-acf"></a>`acf`

```sml
val acf : {maxLag : int, alpha : real} -> Tensor.f64 -> {
  acf : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`acf opts y` computes sample autocorrelations at lags `0 .. maxLag` with Bartlett standard errors and confidence bands.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite, constant, or too short, or if `opts` is invalid.

**Example** `Tensor.shape (#acf (acf {maxLag = 5, alpha = 0.05} (Tensor.fromRealVector ([20], RealVector.tabulate (20, fn i => Real.fromInt i))))) = [6]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-acf.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-acf.alpha"></a>`alpha` | `real` |  |

### <a name="val-pacf"></a>`pacf`

```sml
val pacf : {maxLag : int, alpha : real, method : string} -> Tensor.f64 -> {
  pacf : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`pacf opts y` computes sample partial autocorrelations at lags `1 .. maxLag` using `"yw"` (Durbin-Levinson) or `"ols"`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite, constant, or too short, or if `opts` is invalid.

**Example** `Tensor.shape (#pacf (pacf {maxLag = 4, alpha = 0.05, method = "yw"} (Tensor.fromRealVector ([20], RealVector.tabulate (20, fn i => Math.sin (Real.fromInt i)))))) = [4]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pacf.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-pacf.alpha"></a>`alpha` | `real` |  |
| <a name="fld-pacf.method"></a>`method` | `string` |  |

### <a name="val-ccf"></a>`ccf`

```sml
val ccf : {maxLag : int, alpha : real} -> Tensor.f64 * Tensor.f64 -> {
  lags : Tensor.i64,
  ccf : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`ccf opts (x, y)` computes sample cross-correlations `Corr(x[t+k], y[t])` for lags `-maxLag .. +maxLag`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `x` and `y` differ in length, are non-finite or constant, or if `opts` is invalid.

**Example** `Tensor.shape (#ccf (ccf {maxLag = 3, alpha = 0.05} (Tensor.arange {start = 0.0, stop = 20.0, step = 1.0}, Tensor.arange {start = 1.0, stop = 21.0, step = 1.0}))) = [7]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ccf.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-ccf.alpha"></a>`alpha` | `real` |  |

### <a name="val-ljungbox"></a>`ljungBox`

```sml
val ljungBox : {lags : int list, fitDf : int} -> Tensor.f64 -> {
  lags : Tensor.i64,
  stats : Tensor.f64,
  pValues : Tensor.f64
}
```

`ljungBox opts y` computes Ljung-Box portmanteau Q-statistics and chi-square p-values at the specified `lags`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or too short, or if `lags` or `fitDf` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ljungbox.lags"></a>`lags` | `int list` |  |
| <a name="fld-ljungbox.fitdf"></a>`fitDf` | `int` |  |

### <a name="val-adftest"></a>`adfTest`

```sml
val adfTest : {maxLag : int option, trend : trend_spec} -> Tensor.f64 -> {
  stat : real,
  pValue : real,
  usedLag : int,
  nObs : int,
  crit1 : real,
  crit5 : real,
  crit10 : real
}
```

`adfTest opts y` runs the Augmented Dickey-Fuller unit-root test with MacKinnon critical values and p-value.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite, too short, or `maxLag` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adftest.maxlag"></a>`maxLag` | `int option` |  |
| <a name="fld-adftest.trend"></a>`trend` | `trend_spec` |  |

### <a name="val-kpsstest"></a>`kpssTest`

```sml
val kpssTest : {trend : trend_spec, lags : int option} -> Tensor.f64 -> {
  stat : real,
  pValue : real,
  usedLag : int,
  crit1 : real,
  crit5 : real,
  crit10 : real
}
```

`kpssTest opts y` runs the KPSS stationarity test using a Bartlett Newey-West long-run variance estimator.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or too short, or if `trend = TrendNone` or `lags` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kpsstest.trend"></a>`trend` | `trend_spec` |  |
| <a name="fld-kpsstest.lags"></a>`lags` | `int option` |  |

### <a name="val-phillipsperron"></a>`phillipsPerron`

```sml
val phillipsPerron : {trend : trend_spec, lags : int option} -> Tensor.f64 -> {
  stat : real,
  pValue : real,
  usedLag : int,
  crit1 : real,
  crit5 : real,
  crit10 : real
}
```

`phillipsPerron opts y` runs the Phillips-Perron Z\_tau unit-root test with Newey-West variance correction.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite, too short, or `lags` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-phillipsperron.trend"></a>`trend` | `trend_spec` |  |
| <a name="fld-phillipsperron.lags"></a>`lags` | `int option` |  |

### <a name="val-zivotandrews"></a>`zivotAndrews`

```sml
val zivotAndrews : {trend : trend_spec, trim : real, maxLag : int option} -> Tensor.f64 -> {
  stat : real,
  breakIdx : int,
  usedLag : int,
  pValue : real,
  crit1 : real,
  crit5 : real,
  crit10 : real
}
```

`zivotAndrews opts y` runs the Zivot-Andrews unit-root test allowing an endogenous structural break.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or too short, or if `trim` or `maxLag` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zivotandrews.trend"></a>`trend` | `trend_spec` |  |
| <a name="fld-zivotandrews.trim"></a>`trim` | `real` |  |
| <a name="fld-zivotandrews.maxlag"></a>`maxLag` | `int option` |  |

### <a name="val-grangercausality"></a>`grangerCausality`

```sml
val grangerCausality : {maxLag : int} -> {x : Tensor.f64, y : Tensor.f64} -> {
  lags : Tensor.i64,
  fStats : Tensor.f64,
  pValues : Tensor.f64,
  lrStats : Tensor.f64,
  lrPValues : Tensor.f64
}
```

`grangerCausality opts data` tests whether `x` Granger-causes `y` at lags `1 .. maxLag` via F and LR tests.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `x` and `y` differ in length, are non-finite or too short, or if `maxLag < 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grangercausality.maxlag"></a>`maxLag` | `int` |  |

### <a name="val-decompose"></a>`decompose`

```sml
val decompose : {period : int, kind : decomp_kind} -> Tensor.f64 -> {
  observed : Tensor.f64,
  trend : Tensor.f64,
  seasonal : Tensor.f64,
  resid : Tensor.f64
}
```

`decompose opts y` performs classical additive or multiplicative moving-average seasonal decomposition.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite, shorter than `2 * period`, non-positive for [`Multiplicative`](#con-multiplicative), or `period < 2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompose.period"></a>`period` | `int` |  |
| <a name="fld-decompose.kind"></a>`kind` | `decomp_kind` |  |

### <a name="val-stl"></a>`stl`

```sml
val stl : {
  period : int,
  sWindow : int option,
  tWindow : int option,
  lWindow : int option,
  sDegree : int,
  tDegree : int,
  lDegree : int,
  inner : int,
  outer : int,
  robust : bool
} -> Tensor.f64 -> {
  observed : Tensor.f64,
  trend : Tensor.f64,
  seasonal : Tensor.f64,
  resid : Tensor.f64,
  weights : Tensor.f64
}
```

`stl opts y` performs Cleveland (1990) seasonal-trend LOESS decomposition with low-pass filtering and robustness weights.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or too short, or if window/degree/iteration options are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stl.period"></a>`period` | `int` |  |
| <a name="fld-stl.swindow"></a>`sWindow` | `int option` |  |
| <a name="fld-stl.twindow"></a>`tWindow` | `int option` |  |
| <a name="fld-stl.lwindow"></a>`lWindow` | `int option` |  |
| <a name="fld-stl.sdegree"></a>`sDegree` | `int` |  |
| <a name="fld-stl.tdegree"></a>`tDegree` | `int` |  |
| <a name="fld-stl.ldegree"></a>`lDegree` | `int` |  |
| <a name="fld-stl.inner"></a>`inner` | `int` |  |
| <a name="fld-stl.outer"></a>`outer` | `int` |  |
| <a name="fld-stl.robust"></a>`robust` | `bool` |  |

### <a name="val-hpfilter"></a>`hpFilter`

```sml
val hpFilter : {lambda : real} -> Tensor.f64 -> {
  trend : Tensor.f64,
  cycle : Tensor.f64
}
```

`hpFilter opts y` extracts the Hodrick-Prescott trend and cyclical components in O(n) via pentadiagonal solve.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite, shorter than `3`, or if `lambda <= 0.0`.

**Example** `Tensor.shape (#trend (hpFilter {lambda = 1600.0} (Tensor.arange {start = 1.0, stop = 21.0, step = 1.0}))) = [20]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hpfilter.lambda"></a>`lambda` | `real` |  |

### <a name="val-periodogram"></a>`periodogram`

```sml
val periodogram : {detrend : bool, window : string option} -> Tensor.f64 -> {
  freqs : Tensor.f64,
  power : Tensor.f64
}
```

`periodogram opts y` computes the one-sided FFT periodogram power spectral density via [`Spectral.periodogram`](../../fft/sig/SPECTRAL.md#val-periodogram) (`lib/fft`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is empty, non-finite, or uses an unsupported window name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-periodogram.detrend"></a>`detrend` | `bool` |  |
| <a name="fld-periodogram.window"></a>`window` | `string option` |  |

### <a name="val-welchpsd"></a>`welchPsd`

```sml
val welchPsd : {nPerSeg : int, nOverlap : int option, window : string} -> Tensor.f64 -> {
  freqs : Tensor.f64,
  power : Tensor.f64
}
```

`welchPsd opts y` computes Welch's averaged modified periodogram power spectral density via [`Spectral.welch`](../../fft/sig/SPECTRAL.md#val-welch) (`lib/fft`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or shorter than `nPerSeg`, or if segment/window options are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-welchpsd.nperseg"></a>`nPerSeg` | `int` |  |
| <a name="fld-welchpsd.noverlap"></a>`nOverlap` | `int option` |  |
| <a name="fld-welchpsd.window"></a>`window` | `string` |  |

## Univariate Forecasting (\`ARIMA\`, \`SARIMAX\`, \`autoArima\`, \`ETS\`)

### <a name="val-fitarima"></a>`fitArima`

```sml
val fitArima : {order : arima_order, trend : bool} -> Tensor.f64 -> arima_fit
```

`fitArima opts y` fits an `ARIMA(p, d, q)` model via CSS initialization and exact Kalman MLE.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or too short, [`order`](../../basis/sig/GENERAL.md#type-order) is invalid, or estimation fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitarima.order"></a>`order` | `arima_order` |  |
| <a name="fld-fitarima.trend"></a>`trend` | `bool` |  |

### <a name="val-fitsarimax"></a>`fitSarimax`

```sml
val fitSarimax : {
  order : arima_order,
  seasonal : seasonal_order,
  exog : Tensor.f64 option,
  trend : bool,
  enforceStationarity : bool,
  enforceInvertibility : bool
} -> Tensor.f64 -> arima_fit
```

`fitSarimax opts y` fits a seasonal `SARIMAX(p, d, q)(P, D, Q)_s` model with optional exogenous regressors.

Uses Jones/Monahan unconstrained PACF parameterization and [`StateSpace.kalmanFilter`](../sig/STATE_SPACE.md#val-kalmanfilter) exact likelihood.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` or `exog` is non-finite, shapes mismatch, orders are invalid, or estimation fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitsarimax.order"></a>`order` | `arima_order` |  |
| <a name="fld-fitsarimax.seasonal"></a>`seasonal` | `seasonal_order` |  |
| <a name="fld-fitsarimax.exog"></a>`exog` | `Tensor.f64 option` |  |
| <a name="fld-fitsarimax.trend"></a>`trend` | `bool` |  |
| <a name="fld-fitsarimax.enforcestationarity"></a>`enforceStationarity` | `bool` |  |
| <a name="fld-fitsarimax.enforceinvertibility"></a>`enforceInvertibility` | `bool` |  |

### <a name="val-autoarima"></a>`autoArima`

```sml
val autoArima : {
  maxP : int,
  maxD : int,
  maxQ : int,
  maxSP : int,
  maxSD : int,
  maxSQ : int,
  period : int,
  exog : Tensor.f64 option,
  seasonal : bool,
  stepwise : bool,
  ic : string
} -> Tensor.f64 -> arima_fit
```

`autoArima opts y` selects a SARIMAX model via Hyndman-Khandakar KPSS/OCSB differencing and stepwise search.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` or `exog` is non-finite, shapes mismatch, or bounds/`ic` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-autoarima.maxp"></a>`maxP` | `int` |  |
| <a name="fld-autoarima.maxd"></a>`maxD` | `int` |  |
| <a name="fld-autoarima.maxq"></a>`maxQ` | `int` |  |
| <a name="fld-autoarima.maxsp"></a>`maxSP` | `int` |  |
| <a name="fld-autoarima.maxsd"></a>`maxSD` | `int` |  |
| <a name="fld-autoarima.maxsq"></a>`maxSQ` | `int` |  |
| <a name="fld-autoarima.period"></a>`period` | `int` |  |
| <a name="fld-autoarima.exog"></a>`exog` | `Tensor.f64 option` |  |
| <a name="fld-autoarima.seasonal"></a>`seasonal` | `bool` |  |
| <a name="fld-autoarima.stepwise"></a>`stepwise` | `bool` |  |
| <a name="fld-autoarima.ic"></a>`ic` | `string` |  |

### <a name="val-forecastarima"></a>`forecastArima`

```sml
val forecastArima : {horizon : int, alpha : real, exogFuture : Tensor.f64 option} -> arima_fit -> {
  mean : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`forecastArima opts fit` computes `horizon`\-step ahead forecasts, standard errors, and `1 - alpha` intervals.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 1`, `alpha` is outside `(0, 1)`, or `exogFuture` is missing or mismatched.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forecastarima.horizon"></a>`horizon` | `int` |  |
| <a name="fld-forecastarima.alpha"></a>`alpha` | `real` |  |
| <a name="fld-forecastarima.exogfuture"></a>`exogFuture` | `Tensor.f64 option` |  |

### <a name="val-arimasummary"></a>`arimaSummary`

```sml
val arimaSummary : arima_fit -> {
  order : arima_order,
  seasonal : seasonal_order,
  n : int,
  nEff : int,
  sigma2 : real,
  logLik : real,
  aic : real,
  aicc : real,
  bic : real,
  converged : bool
}
```

`arimaSummary fit` returns order, sample count, innovation variance, log-likelihood, and information criteria.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arimasummary.order"></a>`order` | `arima_order` |  |
| <a name="fld-arimasummary.seasonal"></a>`seasonal` | `seasonal_order` |  |
| <a name="fld-arimasummary.n"></a>`n` | `int` |  |
| <a name="fld-arimasummary.neff"></a>`nEff` | `int` |  |
| <a name="fld-arimasummary.sigma2"></a>`sigma2` | `real` |  |
| <a name="fld-arimasummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-arimasummary.aic"></a>`aic` | `real` |  |
| <a name="fld-arimasummary.aicc"></a>`aicc` | `real` |  |
| <a name="fld-arimasummary.bic"></a>`bic` | `real` |  |
| <a name="fld-arimasummary.converged"></a>`converged` | `bool` |  |

### <a name="val-arimacoeftable"></a>`arimaCoefTable`

```sml
val arimaCoefTable : arima_fit -> Regression.coef_row vector
```

`arimaCoefTable fit` returns estimated parameter rows with Hessian standard errors, z-statistics, and p-values.

### <a name="val-arimaparams"></a>`arimaParams`

```sml
val arimaParams : arima_fit -> {
  ar : Tensor.f64,
  ma : Tensor.f64,
  sar : Tensor.f64,
  sma : Tensor.f64,
  trend : real option,
  exog : Tensor.f64 option
}
```

`arimaParams fit` returns the fitted AR, MA, seasonal AR, seasonal MA, trend, and exogenous coefficients.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arimaparams.ar"></a>`ar` | `Tensor.f64` |  |
| <a name="fld-arimaparams.ma"></a>`ma` | `Tensor.f64` |  |
| <a name="fld-arimaparams.sar"></a>`sar` | `Tensor.f64` |  |
| <a name="fld-arimaparams.sma"></a>`sma` | `Tensor.f64` |  |
| <a name="fld-arimaparams.trend"></a>`trend` | `real option` |  |
| <a name="fld-arimaparams.exog"></a>`exog` | `Tensor.f64 option` |  |

### <a name="val-arimaresiduals"></a>`arimaResiduals`

```sml
val arimaResiduals : arima_fit -> Tensor.f64
```

`arimaResiduals fit` returns the 1-D vector of Kalman innovation residuals.

### <a name="val-arimafitted"></a>`arimaFitted`

```sml
val arimaFitted : arima_fit -> Tensor.f64
```

`arimaFitted fit` returns the 1-D vector of one-step-ahead in-sample fitted values.

### <a name="val-fitets"></a>`fitEts`

```sml
val fitEts : {
  error : ets_error option,
  trend : ets_trend option,
  seasonal : ets_seasonal option,
  period : int,
  damped : bool option
} -> Tensor.f64 -> ets_fit
```

`fitEts opts y` fits an exponential smoothing (`ETS`) state-space model with optional automatic AICc selection.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or too short, non-positive for multiplicative modes, or options are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitets.error"></a>`error` | `ets_error option` |  |
| <a name="fld-fitets.trend"></a>`trend` | `ets_trend option` |  |
| <a name="fld-fitets.seasonal"></a>`seasonal` | `ets_seasonal option` |  |
| <a name="fld-fitets.period"></a>`period` | `int` |  |
| <a name="fld-fitets.damped"></a>`damped` | `bool option` |  |

### <a name="val-forecastets"></a>`forecastEts`

```sml
val forecastEts : {horizon : int, alpha : real} -> ets_fit -> {
  mean : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`forecastEts opts fit` computes `horizon`\-step ahead ETS forecasts, standard errors, and `1 - alpha` intervals.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 1` or `alpha` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forecastets.horizon"></a>`horizon` | `int` |  |
| <a name="fld-forecastets.alpha"></a>`alpha` | `real` |  |

### <a name="val-etssummary"></a>`etsSummary`

```sml
val etsSummary : ets_fit -> {
  error : ets_error,
  trend : ets_trend,
  seasonal : ets_seasonal,
  period : int,
  alpha : real,
  beta : real option,
  gamma : real option,
  phi : real option,
  sigma2 : real,
  logLik : real,
  aic : real,
  aicc : real,
  bic : real,
  converged : bool
}
```

`etsSummary fit` returns the selected ETS specification, smoothing parameters, and fit statistics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-etssummary.error"></a>`error` | `ets_error` |  |
| <a name="fld-etssummary.trend"></a>`trend` | `ets_trend` |  |
| <a name="fld-etssummary.seasonal"></a>`seasonal` | `ets_seasonal` |  |
| <a name="fld-etssummary.period"></a>`period` | `int` |  |
| <a name="fld-etssummary.alpha"></a>`alpha` | `real` |  |
| <a name="fld-etssummary.beta"></a>`beta` | `real option` |  |
| <a name="fld-etssummary.gamma"></a>`gamma` | `real option` |  |
| <a name="fld-etssummary.phi"></a>`phi` | `real option` |  |
| <a name="fld-etssummary.sigma2"></a>`sigma2` | `real` |  |
| <a name="fld-etssummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-etssummary.aic"></a>`aic` | `real` |  |
| <a name="fld-etssummary.aicc"></a>`aicc` | `real` |  |
| <a name="fld-etssummary.bic"></a>`bic` | `real` |  |
| <a name="fld-etssummary.converged"></a>`converged` | `bool` |  |

### <a name="val-etsfitted"></a>`etsFitted`

```sml
val etsFitted : ets_fit -> Tensor.f64
```

`etsFitted fit` returns the 1-D vector of in-sample one-step-ahead ETS fitted values.

### <a name="val-etsresiduals"></a>`etsResiduals`

```sml
val etsResiduals : ets_fit -> Tensor.f64
```

`etsResiduals fit` returns the 1-D vector of in-sample ETS residuals (`y - mu`).

## Multivariate Time Series (\`VAR\`, \`SVAR\`, \`IRF\`, \`FEVD\`, \`Johansen\`, \`VECM\`)

### <a name="val-fitvar"></a>`fitVar`

```sml
val fitVar : {
  lags : int option,
  maxLag : int,
  ic : string,
  trend : trend_spec,
  exog : Tensor.f64 option
} -> Tensor.f64 -> var_fit
```

`fitVar opts y` fits a `VAR(p)` or `VARX(p)` model on `[n, k]` matrix `y` with optional IC lag selection.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` or `exog` is non-finite, shapes mismatch, sample size is insufficient, or `opts` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitvar.lags"></a>`lags` | `int option` |  |
| <a name="fld-fitvar.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-fitvar.ic"></a>`ic` | `string` |  |
| <a name="fld-fitvar.trend"></a>`trend` | `trend_spec` |  |
| <a name="fld-fitvar.exog"></a>`exog` | `Tensor.f64 option` |  |

### <a name="val-varsummary"></a>`varSummary`

```sml
val varSummary : var_fit -> {
  lags : int,
  k : int,
  nObs : int,
  logLik : real,
  aic : real,
  bic : real,
  hqic : real,
  fpe : real,
  isStable : bool
}
```

`varSummary fit` returns lag order, variable count, effective sample size, information criteria, and stability flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-varsummary.lags"></a>`lags` | `int` |  |
| <a name="fld-varsummary.k"></a>`k` | `int` |  |
| <a name="fld-varsummary.nobs"></a>`nObs` | `int` |  |
| <a name="fld-varsummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-varsummary.aic"></a>`aic` | `real` |  |
| <a name="fld-varsummary.bic"></a>`bic` | `real` |  |
| <a name="fld-varsummary.hqic"></a>`hqic` | `real` |  |
| <a name="fld-varsummary.fpe"></a>`fpe` | `real` |  |
| <a name="fld-varsummary.isstable"></a>`isStable` | `bool` |  |

### <a name="val-varcoefs"></a>`varCoefs`

```sml
val varCoefs : var_fit -> {
  coefs : Tensor.f64,
  intercept : Tensor.f64 option,
  cov : Tensor.f64
}
```

`varCoefs fit` returns the `[lags, k, k]` lag coefficient tensor `A_1 .. A_p` and `[k, k]` residual covariance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-varcoefs.coefs"></a>`coefs` | `Tensor.f64` |  |
| <a name="fld-varcoefs.intercept"></a>`intercept` | `Tensor.f64 option` |  |
| <a name="fld-varcoefs.cov"></a>`cov` | `Tensor.f64` |  |

### <a name="val-varresiduals"></a>`varResiduals`

```sml
val varResiduals : var_fit -> Tensor.f64
```

`varResiduals fit` returns the `[nObs, k]` matrix of VAR residuals.

### <a name="val-forecastvar"></a>`forecastVar`

```sml
val forecastVar : {horizon : int, alpha : real, exogFuture : Tensor.f64 option} -> var_fit -> {
  mean : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`forecastVar opts fit` computes `horizon`\-step ahead VAR forecasts and `1 - alpha` forecast intervals.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 1`, `alpha` is outside `(0, 1)`, or `exogFuture` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forecastvar.horizon"></a>`horizon` | `int` |  |
| <a name="fld-forecastvar.alpha"></a>`alpha` | `real` |  |
| <a name="fld-forecastvar.exogfuture"></a>`exogFuture` | `Tensor.f64 option` |  |

### <a name="val-fitsvar"></a>`fitSvar`

```sml
val fitSvar : {
  kind : svar_kind,
  aMask : Tensor.f64 option,
  bMask : Tensor.f64 option
} -> var_fit -> svar_fit
```

`fitSvar opts fit` identifies a structural VAR ([`ShortRun`](#con-shortrun) or Blanchard-Quah [`LongRun`](#con-longrun)) from reduced-form `fit`.

Mask tensors use `0.0` for zero restrictions and non-zero for free/diagonal elements.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if masks have wrong shape or non-finite entries, or if structural identification fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitsvar.kind"></a>`kind` | `svar_kind` |  |
| <a name="fld-fitsvar.amask"></a>`aMask` | `Tensor.f64 option` |  |
| <a name="fld-fitsvar.bmask"></a>`bMask` | `Tensor.f64 option` |  |

### <a name="val-svarmats"></a>`svarMats`

```sml
val svarMats : svar_fit -> {
  aMat : Tensor.f64,
  bMat : Tensor.f64,
  impact : Tensor.f64,
  logLik : real
}
```

`svarMats fit` returns the identified `[k, k]` structural matrices `A`, `B`, and `A^{-1} B`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svarmats.amat"></a>`aMat` | `Tensor.f64` |  |
| <a name="fld-svarmats.bmat"></a>`bMat` | `Tensor.f64` |  |
| <a name="fld-svarmats.impact"></a>`impact` | `Tensor.f64` |  |
| <a name="fld-svarmats.loglik"></a>`logLik` | `real` |  |

### <a name="val-irf"></a>`irf`

```sml
val irf : {
  horizon : int,
  orthogonalized : bool,
  cumulative : bool,
  bootstrapReps : int,
  alpha : real,
  seed : Word64.word
} -> var_fit -> {
  irf : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`irf opts fit` computes reduced-form or Cholesky-orthogonalized impulse responses `[horizon + 1, k, k]` with bootstrap CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 0`, `bootstrapReps < 0`, or `alpha` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-irf.horizon"></a>`horizon` | `int` |  |
| <a name="fld-irf.orthogonalized"></a>`orthogonalized` | `bool` |  |
| <a name="fld-irf.cumulative"></a>`cumulative` | `bool` |  |
| <a name="fld-irf.bootstrapreps"></a>`bootstrapReps` | `int` |  |
| <a name="fld-irf.alpha"></a>`alpha` | `real` |  |
| <a name="fld-irf.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-svarirf"></a>`svarIrf`

```sml
val svarIrf : {
  horizon : int,
  cumulative : bool,
  bootstrapReps : int,
  alpha : real,
  seed : Word64.word
} -> svar_fit -> {
  irf : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`svarIrf opts fit` computes structural impulse responses `[horizon + 1, k, k]` with bootstrap confidence bands.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 0`, `bootstrapReps < 0`, or `alpha` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svarirf.horizon"></a>`horizon` | `int` |  |
| <a name="fld-svarirf.cumulative"></a>`cumulative` | `bool` |  |
| <a name="fld-svarirf.bootstrapreps"></a>`bootstrapReps` | `int` |  |
| <a name="fld-svarirf.alpha"></a>`alpha` | `real` |  |
| <a name="fld-svarirf.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fevd"></a>`fevd`

```sml
val fevd : {horizon : int} -> var_fit -> Tensor.f64
```

`fevd opts fit` computes the `[horizon, k, k]` forecast error variance decomposition of `fit`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 1` or `horizon` exceeds `maxOrder`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fevd.horizon"></a>`horizon` | `int` |  |

### <a name="val-johansentest"></a>`johansenTest`

```sml
val johansenTest : {lags : int, detOrder : int} -> Tensor.f64 -> {
  eigenvalues : Tensor.f64,
  eigenvectors : Tensor.f64,
  traceStats : Tensor.f64,
  maxEigStats : Tensor.f64,
  traceCrit90 : Tensor.f64,
  traceCrit95 : Tensor.f64,
  traceCrit99 : Tensor.f64,
  maxEigCrit90 : Tensor.f64,
  maxEigCrit95 : Tensor.f64,
  maxEigCrit99 : Tensor.f64,
  tracePValues : Tensor.f64,
  maxEigPValues : Tensor.f64,
  rank95 : int
}
```

`johansenTest opts y` performs Johansen's trace and max-eigenvalue cointegration tests via [`Lapack.eighGen`](../../tensor/sig/LAPACK.md#val-eighgen).

`detOrder` selects deterministic terms: `~1` (none), `0` (restricted const), `1` (unrestricted const), `2` (restricted trend), `3` (unrestricted trend).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or too short, or if `lags < 1` or `detOrder` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-johansentest.lags"></a>`lags` | `int` |  |
| <a name="fld-johansentest.detorder"></a>`detOrder` | `int` |  |

### <a name="val-fitvecm"></a>`fitVecm`

```sml
val fitVecm : {lags : int, rank : int, detOrder : int} -> Tensor.f64 -> vecm_fit
```

`fitVecm opts y` fits a rank-`rank` vector error-correction model on `[n, k]` matrix `y` via Johansen ML.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or too short, or if `lags`, `rank`, or `detOrder` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitvecm.lags"></a>`lags` | `int` |  |
| <a name="fld-fitvecm.rank"></a>`rank` | `int` |  |
| <a name="fld-fitvecm.detorder"></a>`detOrder` | `int` |  |

### <a name="val-vecmsummary"></a>`vecmSummary`

```sml
val vecmSummary : vecm_fit -> {
  rank : int,
  lags : int,
  k : int,
  nObs : int,
  alpha : Tensor.f64,
  beta : Tensor.f64,
  gamma : Tensor.f64,
  cov : Tensor.f64,
  logLik : real,
  aic : real,
  bic : real
}
```

`vecmSummary fit` returns cointegration rank, lag order, adjustment `alpha`, cointegrating `beta`, short-run `gamma`, and `cov`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vecmsummary.rank"></a>`rank` | `int` |  |
| <a name="fld-vecmsummary.lags"></a>`lags` | `int` |  |
| <a name="fld-vecmsummary.k"></a>`k` | `int` |  |
| <a name="fld-vecmsummary.nobs"></a>`nObs` | `int` |  |
| <a name="fld-vecmsummary.alpha"></a>`alpha` | `Tensor.f64` |  |
| <a name="fld-vecmsummary.beta"></a>`beta` | `Tensor.f64` |  |
| <a name="fld-vecmsummary.gamma"></a>`gamma` | `Tensor.f64` |  |
| <a name="fld-vecmsummary.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-vecmsummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-vecmsummary.aic"></a>`aic` | `real` |  |
| <a name="fld-vecmsummary.bic"></a>`bic` | `real` |  |

### <a name="val-forecastvecm"></a>`forecastVecm`

```sml
val forecastVecm : {horizon : int, alpha : real} -> vecm_fit -> {
  mean : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`forecastVecm opts fit` computes `horizon`\-step ahead VECM forecasts and `1 - alpha` intervals.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 1` or `alpha` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forecastvecm.horizon"></a>`horizon` | `int` |  |
| <a name="fld-forecastvecm.alpha"></a>`alpha` | `real` |  |

## Volatility Econometrics (\`ARCH-LM\`, \`GARCH\`, \`EGARCH\`, \`GJR\`, \`APARCH\`, \`DCC\`)

### <a name="val-archlmtest"></a>`archLmTest`

```sml
val archLmTest : {lags : int} -> Tensor.f64 -> {
  stat : real,
  df : int,
  pValue : real
}
```

`archLmTest opts resid` performs Engle's ARCH-LM test for conditional heteroskedasticity up to `lags`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `resid` is non-finite or too short, or if `lags < 1` or exceeds limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-archlmtest.lags"></a>`lags` | `int` |  |

### <a name="val-fitgarch"></a>`fitGarch`

```sml
val fitGarch : {
  model : garch_model,
  dist : garch_dist,
  p : int,
  q : int,
  meanOrder : int,
  includeMean : bool
} -> Tensor.f64 -> garch_fit
```

`fitGarch opts y` fits a univariate `GARCH`/`EGARCH`/`GJR-GARCH`/`APARCH` model by MLE with QML sandwich SEs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or too short, `(p, q, meanOrder)` is invalid, or estimation fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitgarch.model"></a>`model` | `garch_model` |  |
| <a name="fld-fitgarch.dist"></a>`dist` | `garch_dist` |  |
| <a name="fld-fitgarch.p"></a>`p` | `int` |  |
| <a name="fld-fitgarch.q"></a>`q` | `int` |  |
| <a name="fld-fitgarch.meanorder"></a>`meanOrder` | `int` |  |
| <a name="fld-fitgarch.includemean"></a>`includeMean` | `bool` |  |

### <a name="val-garchsummary"></a>`garchSummary`

```sml
val garchSummary : garch_fit -> {
  model : garch_model,
  dist : garch_dist,
  p : int,
  q : int,
  n : int,
  logLik : real,
  aic : real,
  bic : real,
  persistence : real,
  converged : bool
}
```

`garchSummary fit` returns model specification, log-likelihood, information criteria, and convergence status.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-garchsummary.model"></a>`model` | `garch_model` |  |
| <a name="fld-garchsummary.dist"></a>`dist` | `garch_dist` |  |
| <a name="fld-garchsummary.p"></a>`p` | `int` |  |
| <a name="fld-garchsummary.q"></a>`q` | `int` |  |
| <a name="fld-garchsummary.n"></a>`n` | `int` |  |
| <a name="fld-garchsummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-garchsummary.aic"></a>`aic` | `real` |  |
| <a name="fld-garchsummary.bic"></a>`bic` | `real` |  |
| <a name="fld-garchsummary.persistence"></a>`persistence` | `real` |  |
| <a name="fld-garchsummary.converged"></a>`converged` | `bool` |  |

### <a name="val-garchcoeftable"></a>`garchCoefTable`

```sml
val garchCoefTable : garch_fit -> Regression.coef_row vector
```

`garchCoefTable fit` returns parameter estimates with Hessian-based standard errors, z-statistics, and p-values.

### <a name="val-garchqmlcoeftable"></a>`garchQmlCoefTable`

```sml
val garchQmlCoefTable : garch_fit -> Regression.coef_row vector
```

`garchQmlCoefTable fit` returns parameter estimates with Bollerslev-Wooldridge QML sandwich standard errors.

### <a name="val-garchvolatility"></a>`garchVolatility`

```sml
val garchVolatility : garch_fit -> Tensor.f64
```

`garchVolatility fit` returns the 1-D vector of estimated conditional standard deviations `sigma_t`.

### <a name="val-garchresiduals"></a>`garchResiduals`

```sml
val garchResiduals : garch_fit -> Tensor.f64
```

`garchResiduals fit` returns the 1-D vector of mean-equation innovations `eps_t`.

### <a name="val-garchstdresiduals"></a>`garchStdResiduals`

```sml
val garchStdResiduals : garch_fit -> Tensor.f64
```

`garchStdResiduals fit` returns the 1-D vector of standardized innovations `eps_t / sigma_t`.

### <a name="val-forecastgarch"></a>`forecastGarch`

```sml
val forecastGarch : {horizon : int} -> garch_fit -> {
  mean : Tensor.f64,
  variance : Tensor.f64,
  volatility : Tensor.f64
}
```

`forecastGarch opts fit` computes `horizon`\-step ahead conditional mean, variance, and volatility forecasts.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 1` or exceeds limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forecastgarch.horizon"></a>`horizon` | `int` |  |

### <a name="val-fitdccgarch"></a>`fitDccGarch`

```sml
val fitDccGarch : {
  univariateModel : garch_model,
  dist : garch_dist,
  p : int,
  q : int,
  dccA : int,
  dccB : int
} -> Tensor.f64 -> dcc_garch_fit
```

`fitDccGarch opts y` fits a two-step Engle DCC-GARCH multivariate volatility model on `[n, k]` returns `y`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` is non-finite or too short, `k < 2`, or DCC estimation fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitdccgarch.univariatemodel"></a>`univariateModel` | `garch_model` |  |
| <a name="fld-fitdccgarch.dist"></a>`dist` | `garch_dist` |  |
| <a name="fld-fitdccgarch.p"></a>`p` | `int` |  |
| <a name="fld-fitdccgarch.q"></a>`q` | `int` |  |
| <a name="fld-fitdccgarch.dcca"></a>`dccA` | `int` |  |
| <a name="fld-fitdccgarch.dccb"></a>`dccB` | `int` |  |

### <a name="val-dccsummary"></a>`dccSummary`

```sml
val dccSummary : dcc_garch_fit -> {
  k : int,
  n : int,
  dccAlpha : Tensor.f64,
  dccBeta : Tensor.f64,
  logLik : real,
  aic : real,
  bic : real,
  converged : bool
}
```

`dccSummary fit` returns DCC parameters, persistence, log-likelihood, information criteria, and convergence flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dccsummary.k"></a>`k` | `int` |  |
| <a name="fld-dccsummary.n"></a>`n` | `int` |  |
| <a name="fld-dccsummary.dccalpha"></a>`dccAlpha` | `Tensor.f64` |  |
| <a name="fld-dccsummary.dccbeta"></a>`dccBeta` | `Tensor.f64` |  |
| <a name="fld-dccsummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-dccsummary.aic"></a>`aic` | `real` |  |
| <a name="fld-dccsummary.bic"></a>`bic` | `real` |  |
| <a name="fld-dccsummary.converged"></a>`converged` | `bool` |  |

### <a name="val-dcccorrelations"></a>`dccCorrelations`

```sml
val dccCorrelations : dcc_garch_fit -> Tensor.f64
```

`dccCorrelations fit` returns the `[n, k, k]` dynamic conditional correlation matrices `R_t`.

### <a name="val-dcccovariances"></a>`dccCovariances`

```sml
val dccCovariances : dcc_garch_fit -> Tensor.f64
```

`dccCovariances fit` returns the `[n, k, k]` dynamic conditional covariance matrices `H_t`.

### <a name="val-forecastdccgarch"></a>`forecastDccGarch`

```sml
val forecastDccGarch : {horizon : int} -> dcc_garch_fit -> {
  correlations : Tensor.f64,
  covariances : Tensor.f64
}
```

`forecastDccGarch opts fit` forecasts `horizon`\-step ahead `[horizon, k, k]` conditional correlation and covariance matrices.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 1` or exceeds limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forecastdccgarch.horizon"></a>`horizon` | `int` |  |

## VARMA, Transfer Functions / Pre-Whitening, BEKK/CCC-GARCH &amp; Inhomogeneous EMA (\`G13\`)

### <a name="type-varma_fit"></a>`varma_fit`

```sml
type varma_fit = {
  p : int,
  q : int,
  k : int,
  nObs : int,
  mean : Tensor.f64,
  ar : Tensor.f64,
  ma : Tensor.f64,
  cov : Tensor.f64,
  residuals : Tensor.f64,
  lastY : Tensor.f64,
  lastEps : Tensor.f64,
  logLik : real,
  aic : real,
  bic : real,
  converged : bool
}
```

Fitted multivariate `VARMA(p, q)` model estimated via Hannan-Rissanen initialization and exact state-space Gaussian MLE.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-varma_fit.p"></a>`p` | `int` |  |
| <a name="fld-varma_fit.q"></a>`q` | `int` |  |
| <a name="fld-varma_fit.k"></a>`k` | `int` |  |
| <a name="fld-varma_fit.nobs"></a>`nObs` | `int` |  |
| <a name="fld-varma_fit.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-varma_fit.ar"></a>`ar` | `Tensor.f64` |  |
| <a name="fld-varma_fit.ma"></a>`ma` | `Tensor.f64` |  |
| <a name="fld-varma_fit.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-varma_fit.residuals"></a>`residuals` | `Tensor.f64` |  |
| <a name="fld-varma_fit.lasty"></a>`lastY` | `Tensor.f64` |  |
| <a name="fld-varma_fit.lasteps"></a>`lastEps` | `Tensor.f64` |  |
| <a name="fld-varma_fit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-varma_fit.aic"></a>`aic` | `real` |  |
| <a name="fld-varma_fit.bic"></a>`bic` | `real` |  |
| <a name="fld-varma_fit.converged"></a>`converged` | `bool` |  |

### <a name="type-transfer_fit"></a>`transfer_fit`

```sml
type transfer_fit = {
  delay : int,
  intercept : real,
  omega : RealVector.vector,
  delta : RealVector.vector,
  ar : RealVector.vector,
  ma : RealVector.vector,
  sigma2 : real,
  fitted : Tensor.f64,
  residuals : Tensor.f64,
  logLik : real,
  aic : real,
  bic : real,
  converged : bool
}
```

Fitted Box-Jenkins rational transfer-function / ARMAX model (`g13b*`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transfer_fit.delay"></a>`delay` | `int` |  |
| <a name="fld-transfer_fit.intercept"></a>`intercept` | `real` |  |
| <a name="fld-transfer_fit.omega"></a>`omega` | `RealVector.vector` |  |
| <a name="fld-transfer_fit.delta"></a>`delta` | `RealVector.vector` |  |
| <a name="fld-transfer_fit.ar"></a>`ar` | `RealVector.vector` |  |
| <a name="fld-transfer_fit.ma"></a>`ma` | `RealVector.vector` |  |
| <a name="fld-transfer_fit.sigma2"></a>`sigma2` | `real` |  |
| <a name="fld-transfer_fit.fitted"></a>`fitted` | `Tensor.f64` |  |
| <a name="fld-transfer_fit.residuals"></a>`residuals` | `Tensor.f64` |  |
| <a name="fld-transfer_fit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-transfer_fit.aic"></a>`aic` | `real` |  |
| <a name="fld-transfer_fit.bic"></a>`bic` | `real` |  |
| <a name="fld-transfer_fit.converged"></a>`converged` | `bool` |  |

### <a name="type-ccc_garch_fit"></a>`ccc_garch_fit`

```sml
type ccc_garch_fit = {
  k : int,
  n : int,
  corr : Tensor.f64,
  volatilities : Tensor.f64,
  covariances : Tensor.f64,
  logLik : real,
  aic : real,
  bic : real
}
```

Fitted Bollerslev Constant Conditional Correlation (`CCC-GARCH`) multivariate volatility model.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ccc_garch_fit.k"></a>`k` | `int` |  |
| <a name="fld-ccc_garch_fit.n"></a>`n` | `int` |  |
| <a name="fld-ccc_garch_fit.corr"></a>`corr` | `Tensor.f64` |  |
| <a name="fld-ccc_garch_fit.volatilities"></a>`volatilities` | `Tensor.f64` |  |
| <a name="fld-ccc_garch_fit.covariances"></a>`covariances` | `Tensor.f64` |  |
| <a name="fld-ccc_garch_fit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-ccc_garch_fit.aic"></a>`aic` | `real` |  |
| <a name="fld-ccc_garch_fit.bic"></a>`bic` | `real` |  |

### <a name="type-bekk_garch_fit"></a>`bekk_garch_fit`

```sml
type bekk_garch_fit = {
  k : int,
  n : int,
  diagonal : bool,
  cMat : Tensor.f64,
  aMat : Tensor.f64,
  bMat : Tensor.f64,
  covariances : Tensor.f64,
  logLik : real,
  aic : real,
  bic : real,
  converged : bool
}
```

Fitted Engle-Kroner `BEKK(1, 1)` multivariate GARCH model (`H_t = C C^T + A e e^T A^T + B H B^T`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bekk_garch_fit.k"></a>`k` | `int` |  |
| <a name="fld-bekk_garch_fit.n"></a>`n` | `int` |  |
| <a name="fld-bekk_garch_fit.diagonal"></a>`diagonal` | `bool` |  |
| <a name="fld-bekk_garch_fit.cmat"></a>`cMat` | `Tensor.f64` |  |
| <a name="fld-bekk_garch_fit.amat"></a>`aMat` | `Tensor.f64` |  |
| <a name="fld-bekk_garch_fit.bmat"></a>`bMat` | `Tensor.f64` |  |
| <a name="fld-bekk_garch_fit.covariances"></a>`covariances` | `Tensor.f64` |  |
| <a name="fld-bekk_garch_fit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-bekk_garch_fit.aic"></a>`aic` | `real` |  |
| <a name="fld-bekk_garch_fit.bic"></a>`bic` | `real` |  |
| <a name="fld-bekk_garch_fit.converged"></a>`converged` | `bool` |  |

### <a name="type-inhomo_interp"></a>`inhomo_interp`

```sml
datatype inhomo_interp =
    InterpPrevious
  | InterpLinear
  | InterpNext
```

Interpolation mode for Muller inhomogeneous time-series iterated EMA operators (`g13me`/`g13mf`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-interpprevious"></a>`InterpPrevious` |  | Piece-wise constant previous observation interpolation. |
| <a name="con-interplinear"></a>`InterpLinear` |  | Linear interpolation between consecutive irregular timestamps. |
| <a name="con-interpnext"></a>`InterpNext` |  | Piece-wise constant next observation interpolation. |

### <a name="val-fitvarma"></a>`fitVarma`

```sml
val fitVarma : {
  limits : StatsLimits.t,
  p : int,
  q : int,
  maxIter : int
} -> Tensor.f64 -> varma_fit
```

`fitVarma opts y` fits a multivariate `VARMA(p, q)` model on `[n, k]` series `y` via exact state-space Kalman log-likelihood and L-BFGS.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-finite inputs, invalid orders, or limit violation.

**Equivalents** NAG `g13dd`, `g13dc`, `g13dj`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitvarma.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-fitvarma.p"></a>`p` | `int` |  |
| <a name="fld-fitvarma.q"></a>`q` | `int` |  |
| <a name="fld-fitvarma.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-forecastvarma"></a>`forecastVarma`

```sml
val forecastVarma : {horizon : int} -> varma_fit -> {
  mean : Tensor.f64,
  cov : Tensor.f64
}
```

`forecastVarma opts fit` computes `horizon`\-step ahead VARMA point forecasts `[horizon, k]` and forecast MSE covariances `[horizon, k, k]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 1` or exceeds limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forecastvarma.horizon"></a>`horizon` | `int` |  |

### <a name="val-prewhiten"></a>`prewhiten`

```sml
val prewhiten : {arOrder : int, maxLag : int, alpha : real} -> Tensor.f64 * Tensor.f64 -> {
  arFilter : RealVector.vector,
  alphaX : Tensor.f64,
  betaY : Tensor.f64,
  lags : Tensor.i64,
  ccf : Tensor.f64
}
```

`prewhiten opts (x, y)` fits an `AR(arOrder)` filter to input `x`, applies it to both `x` and `y`, and returns whitened series and cross-correlations.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on length mismatch, insufficient data, or invalid `arOrder`/`maxLag`.

**Equivalents** NAG `g13ba`, `g13bb`; Box &amp; Jenkins (1976).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prewhiten.arorder"></a>`arOrder` | `int` |  |
| <a name="fld-prewhiten.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-prewhiten.alpha"></a>`alpha` | `real` |  |

### <a name="val-fittransferfunction"></a>`fitTransferFunction`

```sml
val fitTransferFunction : {
  limits : StatsLimits.t,
  delay : int,
  bOrder : int,
  rOrder : int,
  arOrder : int,
  maOrder : int,
  maxIter : int
} -> {x : Tensor.f64, y : Tensor.f64} -> transfer_fit
```

`fitTransferFunction opts {x, y}` fits a Box-Jenkins transfer-function / ARMAX model `y_t = c + (omega(B) / delta(B)) x_{t-delay} + (theta(B) / phi(B)) a_t`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on length mismatch, invalid orders/delay, non-finite inputs, or limit violation.

**Equivalents** NAG `g13be`, `g13bj`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fittransferfunction.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-fittransferfunction.delay"></a>`delay` | `int` |  |
| <a name="fld-fittransferfunction.border"></a>`bOrder` | `int` |  |
| <a name="fld-fittransferfunction.rorder"></a>`rOrder` | `int` |  |
| <a name="fld-fittransferfunction.arorder"></a>`arOrder` | `int` |  |
| <a name="fld-fittransferfunction.maorder"></a>`maOrder` | `int` |  |
| <a name="fld-fittransferfunction.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-fitcccgarch"></a>`fitCccGarch`

```sml
val fitCccGarch : {p : int, q : int} -> Tensor.f64 -> ccc_garch_fit
```

`fitCccGarch opts y` fits a Bollerslev Constant Conditional Correlation (`CCC-GARCH`) model on `[n, k]` returns `y`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `k < 2`, insufficient observations, non-finite inputs, or invalid `(p, q)`.

**Equivalents** NAG `g13f*`; Bollerslev (1990).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcccgarch.p"></a>`p` | `int` |  |
| <a name="fld-fitcccgarch.q"></a>`q` | `int` |  |

### <a name="val-fitbekkgarch"></a>`fitBekkGarch`

```sml
val fitBekkGarch : {
  limits : StatsLimits.t,
  diagonal : bool,
  maxIter : int
} -> Tensor.f64 -> bekk_garch_fit
```

`fitBekkGarch opts y` fits a PSD-guaranteed Engle-Kroner `BEKK(1, 1)` multivariate GARCH model (`diagonal = true` or full) on `[n, k]` returns `y`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `k < 2`, insufficient observations, non-finite inputs, or limit violation.

**Equivalents** NAG `g13f*`; Engle &amp; Kroner (1995).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitbekkgarch.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-fitbekkgarch.diagonal"></a>`diagonal` | `bool` |  |
| <a name="fld-fitbekkgarch.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-inhomogeneousema"></a>`inhomogeneousEma`

```sml
val inhomogeneousEma : {
  tau : real,
  order : int,
  interp : inhomo_interp
} -> {
  times : RealVector.vector,
  values : RealVector.vector
} -> {
  ema : RealVector.vector,
  emaStages : Tensor.f64,
  volatility : RealVector.vector
}
```

`inhomogeneousEma opts {times, values}` computes Muller's iterated EMA and realized volatility on irregularly spaced timestamps.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-increasing timestamps, length mismatch, `tau <= 0`, `order < 1`, or non-finite inputs.

**Equivalents** NAG `g13me`, `g13mf`; Zumbach &amp; Muller (2001).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inhomogeneousema.tau"></a>`tau` | `real` |  |
| <a name="fld-inhomogeneousema.order"></a>`order` | `int` |  |
| <a name="fld-inhomogeneousema.interp"></a>`interp` | `inhomo_interp` |  |

---

<sub>Generated by runedoc from lib/stats/time\_series\_sig.sml; do not edit.</sub>
