# signature NAG_G13

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G13**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g13\_sig.sml](../../../../../lib/compat/nag/stats/nag_g13_sig.sml) |

## Synopsis

```sml
signature NAG_G13
structure NagG13 :> NAG_G13
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG13`](../str/NagG13.md) | NAG Mark 31.1 Chapter G13 compatibility facade. | [lib/compat/nag/stats/nag\_g13.sml](../../../../../lib/compat/nag/stats/nag_g13.sml) |

NAG Mark 31.1 Chapter `G13` compatibility facade: time series ACF/PACF,
ARIMA/SARIMAX, transfer-function/ARMAX &amp; pre-whitening, spectral estimation,
VARMA, QR square-root / EKF / UKF / particle filters, GARCH / CCC / BEKK,
inhomogeneous EMA, and PELT / Binary Segmentation changepoint detection.

**Equivalents** NAG Mark 31.1 `G13` ([`g13ab`](#val-g13ab), [`g13ac`](#val-g13ac), [`g13af`](#val-g13af), [`g13aj`](#val-g13aj),
[`g13ba`](#val-g13ba), [`g13be`](#val-g13be), [`g13ca`](#val-g13ca), [`g13dd`](#val-g13dd), [`g13dj`](#val-g13dj), [`g13ea`](#val-g13ea), [`g13eb`](#val-g13eb), [`g13ec`](#val-g13ec),
[`g13ed`](#val-g13ed), [`g13fa`](#val-g13fa), [`g13fb`](#val-g13fb), [`g13fc`](#val-g13fc), [`g13me`](#val-g13me), [`g13na`](#val-g13na), [`g13nd`](#val-g13nd));
[`TimeSeries`](../../../stats/str/TimeSeries.md), [`StateSpace`](../../../stats/str/StateSpace.md), [`Changepoint`](../../../stats/str/Changepoint.md).

## Interface

<pre>
signature NAG_G13 =
sig
  val <a href="#val-g13ab">g13ab</a> : {<a href="#fld-g13ab.maxlag">maxLag</a> : int, <a href="#fld-g13ab.alpha">alpha</a> : real} -&gt; Tensor.f64 -&gt; {
    acf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-nag_tsa_auto_corr">nag_tsa_auto_corr</a> : {<a href="#fld-nag_tsa_auto_corr.maxlag">maxLag</a> : int, <a href="#fld-nag_tsa_auto_corr.alpha">alpha</a> : real} -&gt; Tensor.f64 -&gt; {
    acf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-g13ac">g13ac</a> : {<a href="#fld-g13ac.maxlag">maxLag</a> : int, <a href="#fld-g13ac.alpha">alpha</a> : real, <a href="#fld-g13ac.method">method</a> : string} -&gt; Tensor.f64 -&gt; {
    pacf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-nag_tsa_auto_corr_part">nag_tsa_auto_corr_part</a> : {<a href="#fld-nag_tsa_auto_corr_part.maxlag">maxLag</a> : int, <a href="#fld-nag_tsa_auto_corr_part.alpha">alpha</a> : real, <a href="#fld-nag_tsa_auto_corr_part.method">method</a> : string} -&gt; Tensor.f64 -&gt; {
    pacf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-g13af">g13af</a> : {<a href="#fld-g13af.order">order</a> : TimeSeries.arima_order, <a href="#fld-g13af.trend">trend</a> : bool} -&gt; Tensor.f64 -&gt; TimeSeries.arima_fit
  val <a href="#val-nag_tsa_uni_arima_fit">nag_tsa_uni_arima_fit</a> : {<a href="#fld-nag_tsa_uni_arima_fit.order">order</a> : TimeSeries.arima_order, <a href="#fld-nag_tsa_uni_arima_fit.trend">trend</a> : bool} -&gt; Tensor.f64 -&gt; TimeSeries.arima_fit
  val <a href="#val-g13aj">g13aj</a> : {<a href="#fld-g13aj.horizon">horizon</a> : int, <a href="#fld-g13aj.alpha">alpha</a> : real, <a href="#fld-g13aj.exogfuture">exogFuture</a> : Tensor.f64 option} -&gt; TimeSeries.arima_fit -&gt; {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-nag_tsa_uni_arima_forecast">nag_tsa_uni_arima_forecast</a> : {<a href="#fld-nag_tsa_uni_arima_forecast.horizon">horizon</a> : int, <a href="#fld-nag_tsa_uni_arima_forecast.alpha">alpha</a> : real, <a href="#fld-nag_tsa_uni_arima_forecast.exogfuture">exogFuture</a> : Tensor.f64 option} -&gt; TimeSeries.arima_fit -&gt; {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }
  val <a href="#val-g13ba">g13ba</a> : {<a href="#fld-g13ba.arorder">arOrder</a> : int, <a href="#fld-g13ba.maxlag">maxLag</a> : int, <a href="#fld-g13ba.alpha">alpha</a> : real} -&gt; Tensor.f64 * Tensor.f64 -&gt; {
    arFilter : RealVector.vector,
    alphaX : Tensor.f64,
    betaY : Tensor.f64,
    lags : Tensor.i64,
    ccf : Tensor.f64
  }
  val <a href="#val-nag_tsa_prewhiten">nag_tsa_prewhiten</a> : {<a href="#fld-nag_tsa_prewhiten.arorder">arOrder</a> : int, <a href="#fld-nag_tsa_prewhiten.maxlag">maxLag</a> : int, <a href="#fld-nag_tsa_prewhiten.alpha">alpha</a> : real} -&gt; Tensor.f64 * Tensor.f64 -&gt; {
    arFilter : RealVector.vector,
    alphaX : Tensor.f64,
    betaY : Tensor.f64,
    lags : Tensor.i64,
    ccf : Tensor.f64
  }
  val <a href="#val-g13be">g13be</a> : {
    <a href="#fld-g13be.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g13be.delay">delay</a> : int,
    <a href="#fld-g13be.border">bOrder</a> : int,
    <a href="#fld-g13be.rorder">rOrder</a> : int,
    <a href="#fld-g13be.arorder">arOrder</a> : int,
    <a href="#fld-g13be.maorder">maOrder</a> : int,
    <a href="#fld-g13be.maxiter">maxIter</a> : int
  } -&gt; {x : Tensor.f64, y : Tensor.f64} -&gt; TimeSeries.transfer_fit
  val <a href="#val-nag_tsa_transfer_fit">nag_tsa_transfer_fit</a> : {
    <a href="#fld-nag_tsa_transfer_fit.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_tsa_transfer_fit.delay">delay</a> : int,
    <a href="#fld-nag_tsa_transfer_fit.border">bOrder</a> : int,
    <a href="#fld-nag_tsa_transfer_fit.rorder">rOrder</a> : int,
    <a href="#fld-nag_tsa_transfer_fit.arorder">arOrder</a> : int,
    <a href="#fld-nag_tsa_transfer_fit.maorder">maOrder</a> : int,
    <a href="#fld-nag_tsa_transfer_fit.maxiter">maxIter</a> : int
  } -&gt; {x : Tensor.f64, y : Tensor.f64} -&gt; TimeSeries.transfer_fit
  val <a href="#val-g13ca">g13ca</a> : {<a href="#fld-g13ca.detrend">detrend</a> : bool, <a href="#fld-g13ca.window">window</a> : string option} -&gt; Tensor.f64 -&gt; {
    freqs : Tensor.f64,
    power : Tensor.f64
  }
  val <a href="#val-nag_tsa_spectrum_univar">nag_tsa_spectrum_univar</a> : {<a href="#fld-nag_tsa_spectrum_univar.detrend">detrend</a> : bool, <a href="#fld-nag_tsa_spectrum_univar.window">window</a> : string option} -&gt; Tensor.f64 -&gt; {
    freqs : Tensor.f64,
    power : Tensor.f64
  }
  val <a href="#val-g13dd">g13dd</a> : {
    <a href="#fld-g13dd.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g13dd.p">p</a> : int,
    <a href="#fld-g13dd.q">q</a> : int,
    <a href="#fld-g13dd.maxiter">maxIter</a> : int
  } -&gt; Tensor.f64 -&gt; TimeSeries.varma_fit
  val <a href="#val-nag_tsa_multi_varma_fit">nag_tsa_multi_varma_fit</a> : {
    <a href="#fld-nag_tsa_multi_varma_fit.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_tsa_multi_varma_fit.p">p</a> : int,
    <a href="#fld-nag_tsa_multi_varma_fit.q">q</a> : int,
    <a href="#fld-nag_tsa_multi_varma_fit.maxiter">maxIter</a> : int
  } -&gt; Tensor.f64 -&gt; TimeSeries.varma_fit
  val <a href="#val-g13dj">g13dj</a> : {<a href="#fld-g13dj.horizon">horizon</a> : int} -&gt; TimeSeries.varma_fit -&gt; {
    mean : Tensor.f64,
    cov : Tensor.f64
  }
  val <a href="#val-nag_tsa_multi_varma_forecast">nag_tsa_multi_varma_forecast</a> : {<a href="#fld-nag_tsa_multi_varma_forecast.horizon">horizon</a> : int} -&gt; TimeSeries.varma_fit -&gt; {
    mean : Tensor.f64,
    cov : Tensor.f64
  }
  val <a href="#val-g13ea">g13ea</a> : StateSpace.ssm_spec -&gt; Tensor.f64 -&gt; StateSpace.sqrt_kalman_result
  val <a href="#val-nag_tsa_kalman_sqrt">nag_tsa_kalman_sqrt</a> : StateSpace.ssm_spec -&gt; Tensor.f64 -&gt; StateSpace.sqrt_kalman_result
  val <a href="#val-g13eb">g13eb</a> : {
    <a href="#fld-g13eb.transfn">transFn</a> : RealVector.vector * int -&gt; RealVector.vector,
    <a href="#fld-g13eb.obsfn">obsFn</a> : RealVector.vector * int -&gt; RealVector.vector,
    <a href="#fld-g13eb.transjac">transJac</a> : (RealVector.vector * int -&gt; Tensor.f64) option,
    <a href="#fld-g13eb.obsjac">obsJac</a> : (RealVector.vector * int -&gt; Tensor.f64) option,
    <a href="#fld-g13eb.q">Q</a> : Tensor.f64,
    <a href="#fld-g13eb.h">H</a> : Tensor.f64,
    <a href="#fld-g13eb.a1">a1</a> : Tensor.f64,
    <a href="#fld-g13eb.p1">P1</a> : Tensor.f64
  } -&gt; Tensor.f64 -&gt; StateSpace.nonlinear_filter_result
  val <a href="#val-nag_tsa_ekf">nag_tsa_ekf</a> : {
    <a href="#fld-nag_tsa_ekf.transfn">transFn</a> : RealVector.vector * int -&gt; RealVector.vector,
    <a href="#fld-nag_tsa_ekf.obsfn">obsFn</a> : RealVector.vector * int -&gt; RealVector.vector,
    <a href="#fld-nag_tsa_ekf.transjac">transJac</a> : (RealVector.vector * int -&gt; Tensor.f64) option,
    <a href="#fld-nag_tsa_ekf.obsjac">obsJac</a> : (RealVector.vector * int -&gt; Tensor.f64) option,
    <a href="#fld-nag_tsa_ekf.q">Q</a> : Tensor.f64,
    <a href="#fld-nag_tsa_ekf.h">H</a> : Tensor.f64,
    <a href="#fld-nag_tsa_ekf.a1">a1</a> : Tensor.f64,
    <a href="#fld-nag_tsa_ekf.p1">P1</a> : Tensor.f64
  } -&gt; Tensor.f64 -&gt; StateSpace.nonlinear_filter_result
  val <a href="#val-g13ec">g13ec</a> : {
    <a href="#fld-g13ec.transfn">transFn</a> : RealVector.vector * int -&gt; RealVector.vector,
    <a href="#fld-g13ec.obsfn">obsFn</a> : RealVector.vector * int -&gt; RealVector.vector,
    <a href="#fld-g13ec.q">Q</a> : Tensor.f64,
    <a href="#fld-g13ec.h">H</a> : Tensor.f64,
    <a href="#fld-g13ec.a1">a1</a> : Tensor.f64,
    <a href="#fld-g13ec.p1">P1</a> : Tensor.f64,
    <a href="#fld-g13ec.alpha">alpha</a> : real,
    <a href="#fld-g13ec.beta">beta</a> : real,
    <a href="#fld-g13ec.kappa">kappa</a> : real
  } -&gt; Tensor.f64 -&gt; StateSpace.nonlinear_filter_result
  val <a href="#val-nag_tsa_ukf">nag_tsa_ukf</a> : {
    <a href="#fld-nag_tsa_ukf.transfn">transFn</a> : RealVector.vector * int -&gt; RealVector.vector,
    <a href="#fld-nag_tsa_ukf.obsfn">obsFn</a> : RealVector.vector * int -&gt; RealVector.vector,
    <a href="#fld-nag_tsa_ukf.q">Q</a> : Tensor.f64,
    <a href="#fld-nag_tsa_ukf.h">H</a> : Tensor.f64,
    <a href="#fld-nag_tsa_ukf.a1">a1</a> : Tensor.f64,
    <a href="#fld-nag_tsa_ukf.p1">P1</a> : Tensor.f64,
    <a href="#fld-nag_tsa_ukf.alpha">alpha</a> : real,
    <a href="#fld-nag_tsa_ukf.beta">beta</a> : real,
    <a href="#fld-nag_tsa_ukf.kappa">kappa</a> : real
  } -&gt; Tensor.f64 -&gt; StateSpace.nonlinear_filter_result
  val <a href="#val-g13ed">g13ed</a> : {
    <a href="#fld-g13ed.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g13ed.statedim">stateDim</a> : int,
    <a href="#fld-g13ed.nparticles">nParticles</a> : int,
    <a href="#fld-g13ed.essthreshold">essThreshold</a> : real,
    <a href="#fld-g13ed.initdraw">initDraw</a> : Random.gen -&gt; RealVector.vector * Random.gen,
    <a href="#fld-g13ed.stepstate">stepState</a> : RealVector.vector * int * Random.gen -&gt; RealVector.vector * Random.gen,
    <a href="#fld-g13ed.obsloglik">obsLogLik</a> : RealVector.vector * RealVector.vector * int -&gt; real,
    <a href="#fld-g13ed.rng">rng</a> : Random.gen
  } -&gt; Tensor.f64 -&gt; StateSpace.particle_filter_result
  val <a href="#val-nag_tsa_particle_filter">nag_tsa_particle_filter</a> : {
    <a href="#fld-nag_tsa_particle_filter.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_tsa_particle_filter.statedim">stateDim</a> : int,
    <a href="#fld-nag_tsa_particle_filter.nparticles">nParticles</a> : int,
    <a href="#fld-nag_tsa_particle_filter.essthreshold">essThreshold</a> : real,
    <a href="#fld-nag_tsa_particle_filter.initdraw">initDraw</a> : Random.gen -&gt; RealVector.vector * Random.gen,
    <a href="#fld-nag_tsa_particle_filter.stepstate">stepState</a> : RealVector.vector * int * Random.gen -&gt; RealVector.vector * Random.gen,
    <a href="#fld-nag_tsa_particle_filter.obsloglik">obsLogLik</a> : RealVector.vector * RealVector.vector * int -&gt; real,
    <a href="#fld-nag_tsa_particle_filter.rng">rng</a> : Random.gen
  } -&gt; Tensor.f64 -&gt; StateSpace.particle_filter_result
  val <a href="#val-g13fa">g13fa</a> : {
    <a href="#fld-g13fa.model">model</a> : TimeSeries.garch_model,
    <a href="#fld-g13fa.dist">dist</a> : TimeSeries.garch_dist,
    <a href="#fld-g13fa.p">p</a> : int,
    <a href="#fld-g13fa.q">q</a> : int,
    <a href="#fld-g13fa.meanorder">meanOrder</a> : int,
    <a href="#fld-g13fa.includemean">includeMean</a> : bool
  } -&gt; Tensor.f64 -&gt; TimeSeries.garch_fit
  val <a href="#val-nag_tsa_garch_fit">nag_tsa_garch_fit</a> : {
    <a href="#fld-nag_tsa_garch_fit.model">model</a> : TimeSeries.garch_model,
    <a href="#fld-nag_tsa_garch_fit.dist">dist</a> : TimeSeries.garch_dist,
    <a href="#fld-nag_tsa_garch_fit.p">p</a> : int,
    <a href="#fld-nag_tsa_garch_fit.q">q</a> : int,
    <a href="#fld-nag_tsa_garch_fit.meanorder">meanOrder</a> : int,
    <a href="#fld-nag_tsa_garch_fit.includemean">includeMean</a> : bool
  } -&gt; Tensor.f64 -&gt; TimeSeries.garch_fit
  val <a href="#val-g13fb">g13fb</a> : {<a href="#fld-g13fb.p">p</a> : int, <a href="#fld-g13fb.q">q</a> : int} -&gt; Tensor.f64 -&gt; TimeSeries.ccc_garch_fit
  val <a href="#val-nag_tsa_ccc_garch">nag_tsa_ccc_garch</a> : {<a href="#fld-nag_tsa_ccc_garch.p">p</a> : int, <a href="#fld-nag_tsa_ccc_garch.q">q</a> : int} -&gt; Tensor.f64 -&gt; TimeSeries.ccc_garch_fit
  val <a href="#val-g13fc">g13fc</a> : {
    <a href="#fld-g13fc.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g13fc.diagonal">diagonal</a> : bool,
    <a href="#fld-g13fc.maxiter">maxIter</a> : int
  } -&gt; Tensor.f64 -&gt; TimeSeries.bekk_garch_fit
  val <a href="#val-nag_tsa_bekk_garch">nag_tsa_bekk_garch</a> : {
    <a href="#fld-nag_tsa_bekk_garch.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_tsa_bekk_garch.diagonal">diagonal</a> : bool,
    <a href="#fld-nag_tsa_bekk_garch.maxiter">maxIter</a> : int
  } -&gt; Tensor.f64 -&gt; TimeSeries.bekk_garch_fit
  val <a href="#val-g13me">g13me</a> : {
    <a href="#fld-g13me.tau">tau</a> : real,
    <a href="#fld-g13me.order">order</a> : int,
    <a href="#fld-g13me.interp">interp</a> : TimeSeries.inhomo_interp
  } -&gt; {
    times : RealVector.vector,
    values : RealVector.vector
  } -&gt; {
    ema : RealVector.vector,
    emaStages : Tensor.f64,
    volatility : RealVector.vector
  }
  val <a href="#val-nag_tsa_inhomogeneous_ema">nag_tsa_inhomogeneous_ema</a> : {
    <a href="#fld-nag_tsa_inhomogeneous_ema.tau">tau</a> : real,
    <a href="#fld-nag_tsa_inhomogeneous_ema.order">order</a> : int,
    <a href="#fld-nag_tsa_inhomogeneous_ema.interp">interp</a> : TimeSeries.inhomo_interp
  } -&gt; {
    times : RealVector.vector,
    values : RealVector.vector
  } -&gt; {
    ema : RealVector.vector,
    emaStages : Tensor.f64,
    volatility : RealVector.vector
  }
  val <a href="#val-g13na">g13na</a> : {
    <a href="#fld-g13na.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g13na.cost">cost</a> : Changepoint.cost_model,
    <a href="#fld-g13na.penalty">penalty</a> : Changepoint.penalty,
    <a href="#fld-g13na.minseglen">minSegLen</a> : int
  } -&gt; RealVector.vector -&gt; Changepoint.changepoint_result
  val <a href="#val-nag_tsa_cp_pelt">nag_tsa_cp_pelt</a> : {
    <a href="#fld-nag_tsa_cp_pelt.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_tsa_cp_pelt.cost">cost</a> : Changepoint.cost_model,
    <a href="#fld-nag_tsa_cp_pelt.penalty">penalty</a> : Changepoint.penalty,
    <a href="#fld-nag_tsa_cp_pelt.minseglen">minSegLen</a> : int
  } -&gt; RealVector.vector -&gt; Changepoint.changepoint_result
  val <a href="#val-g13nd">g13nd</a> : {
    <a href="#fld-g13nd.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g13nd.cost">cost</a> : Changepoint.cost_model,
    <a href="#fld-g13nd.penalty">penalty</a> : Changepoint.penalty,
    <a href="#fld-g13nd.minseglen">minSegLen</a> : int,
    <a href="#fld-g13nd.maxchangepoints">maxChangepoints</a> : int
  } -&gt; RealVector.vector -&gt; Changepoint.changepoint_result
  val <a href="#val-nag_tsa_cp_binary">nag_tsa_cp_binary</a> : {
    <a href="#fld-nag_tsa_cp_binary.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_tsa_cp_binary.cost">cost</a> : Changepoint.cost_model,
    <a href="#fld-nag_tsa_cp_binary.penalty">penalty</a> : Changepoint.penalty,
    <a href="#fld-nag_tsa_cp_binary.minseglen">minSegLen</a> : int,
    <a href="#fld-nag_tsa_cp_binary.maxchangepoints">maxChangepoints</a> : int
  } -&gt; RealVector.vector -&gt; Changepoint.changepoint_result
end
</pre>

### <a name="val-g13ab"></a>`g13ab`

```sml
val g13ab : {maxLag : int, alpha : real} -> Tensor.f64 -> {
  acf : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`g13ab opts y` computes sample autocorrelations and Bartlett bands ([`TimeSeries.acf`](../../../stats/sig/TIME_SERIES.md#val-acf)).

**Equivalents** NAG [`g13ab`](#val-g13ab) ([`nag_tsa_auto_corr`](#val-nag_tsa_auto_corr)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13ab.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-g13ab.alpha"></a>`alpha` | `real` |  |

### <a name="val-nag_tsa_auto_corr"></a>`nag_tsa_auto_corr`

```sml
val nag_tsa_auto_corr : {maxLag : int, alpha : real} -> Tensor.f64 -> {
  acf : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`nag_tsa_auto_corr opts y` computes sample autocorrelations ([`g13ab`](#val-g13ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_auto_corr.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-nag_tsa_auto_corr.alpha"></a>`alpha` | `real` |  |

### <a name="val-g13ac"></a>`g13ac`

```sml
val g13ac : {maxLag : int, alpha : real, method : string} -> Tensor.f64 -> {
  pacf : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`g13ac opts y` computes sample partial autocorrelations ([`TimeSeries.pacf`](../../../stats/sig/TIME_SERIES.md#val-pacf)).

**Equivalents** NAG [`g13ac`](#val-g13ac) ([`nag_tsa_auto_corr_part`](#val-nag_tsa_auto_corr_part)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13ac.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-g13ac.alpha"></a>`alpha` | `real` |  |
| <a name="fld-g13ac.method"></a>`method` | `string` |  |

### <a name="val-nag_tsa_auto_corr_part"></a>`nag_tsa_auto_corr_part`

```sml
val nag_tsa_auto_corr_part : {maxLag : int, alpha : real, method : string} -> Tensor.f64 -> {
  pacf : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`nag_tsa_auto_corr_part opts y` computes partial autocorrelations ([`g13ac`](#val-g13ac)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_auto_corr_part.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-nag_tsa_auto_corr_part.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_tsa_auto_corr_part.method"></a>`method` | `string` |  |

### <a name="val-g13af"></a>`g13af`

```sml
val g13af : {order : TimeSeries.arima_order, trend : bool} -> Tensor.f64 -> TimeSeries.arima_fit
```

`g13af opts y` fits an `ARIMA(p, d, q)` model ([`TimeSeries.fitArima`](../../../stats/sig/TIME_SERIES.md#val-fitarima)).

**Equivalents** NAG [`g13af`](#val-g13af) ([`nag_tsa_uni_arima_fit`](#val-nag_tsa_uni_arima_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13af.order"></a>`order` | `TimeSeries.arima_order` |  |
| <a name="fld-g13af.trend"></a>`trend` | `bool` |  |

### <a name="val-nag_tsa_uni_arima_fit"></a>`nag_tsa_uni_arima_fit`

```sml
val nag_tsa_uni_arima_fit : {order : TimeSeries.arima_order, trend : bool} -> Tensor.f64 -> TimeSeries.arima_fit
```

`nag_tsa_uni_arima_fit opts y` fits a univariate ARIMA model ([`g13af`](#val-g13af)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_uni_arima_fit.order"></a>`order` | `TimeSeries.arima_order` |  |
| <a name="fld-nag_tsa_uni_arima_fit.trend"></a>`trend` | `bool` |  |

### <a name="val-g13aj"></a>`g13aj`

```sml
val g13aj : {horizon : int, alpha : real, exogFuture : Tensor.f64 option} -> TimeSeries.arima_fit -> {
  mean : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`g13aj opts fit` forecasts an ARIMA/SARIMAX fit ([`TimeSeries.forecastArima`](../../../stats/sig/TIME_SERIES.md#val-forecastarima)).

**Equivalents** NAG [`g13aj`](#val-g13aj) ([`nag_tsa_uni_arima_forecast`](#val-nag_tsa_uni_arima_forecast)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13aj.horizon"></a>`horizon` | `int` |  |
| <a name="fld-g13aj.alpha"></a>`alpha` | `real` |  |
| <a name="fld-g13aj.exogfuture"></a>`exogFuture` | `Tensor.f64 option` |  |

### <a name="val-nag_tsa_uni_arima_forecast"></a>`nag_tsa_uni_arima_forecast`

```sml
val nag_tsa_uni_arima_forecast : {horizon : int, alpha : real, exogFuture : Tensor.f64 option} -> TimeSeries.arima_fit -> {
  mean : Tensor.f64,
  se : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64
}
```

`nag_tsa_uni_arima_forecast opts fit` forecasts a fitted ARIMA model ([`g13aj`](#val-g13aj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_uni_arima_forecast.horizon"></a>`horizon` | `int` |  |
| <a name="fld-nag_tsa_uni_arima_forecast.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_tsa_uni_arima_forecast.exogfuture"></a>`exogFuture` | `Tensor.f64 option` |  |

### <a name="val-g13ba"></a>`g13ba`

```sml
val g13ba : {arOrder : int, maxLag : int, alpha : real} -> Tensor.f64 * Tensor.f64 -> {
  arFilter : RealVector.vector,
  alphaX : Tensor.f64,
  betaY : Tensor.f64,
  lags : Tensor.i64,
  ccf : Tensor.f64
}
```

`g13ba opts pair` pre-whitens an input-output series pair ([`TimeSeries.prewhiten`](../../../stats/sig/TIME_SERIES.md#val-prewhiten)).

**Equivalents** NAG [`g13ba`](#val-g13ba) ([`nag_tsa_prewhiten`](#val-nag_tsa_prewhiten)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13ba.arorder"></a>`arOrder` | `int` |  |
| <a name="fld-g13ba.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-g13ba.alpha"></a>`alpha` | `real` |  |

### <a name="val-nag_tsa_prewhiten"></a>`nag_tsa_prewhiten`

```sml
val nag_tsa_prewhiten : {arOrder : int, maxLag : int, alpha : real} -> Tensor.f64 * Tensor.f64 -> {
  arFilter : RealVector.vector,
  alphaX : Tensor.f64,
  betaY : Tensor.f64,
  lags : Tensor.i64,
  ccf : Tensor.f64
}
```

`nag_tsa_prewhiten opts pair` pre-whitens `(x, y)` and computes cross-correlations ([`g13ba`](#val-g13ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_prewhiten.arorder"></a>`arOrder` | `int` |  |
| <a name="fld-nag_tsa_prewhiten.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-nag_tsa_prewhiten.alpha"></a>`alpha` | `real` |  |

### <a name="val-g13be"></a>`g13be`

```sml
val g13be : {
  limits : StatsLimits.t,
  delay : int,
  bOrder : int,
  rOrder : int,
  arOrder : int,
  maOrder : int,
  maxIter : int
} -> {x : Tensor.f64, y : Tensor.f64} -> TimeSeries.transfer_fit
```

`g13be opts data` fits a Box-Jenkins transfer-function / ARMAX model ([`TimeSeries.fitTransferFunction`](../../../stats/sig/TIME_SERIES.md#val-fittransferfunction)).

**Equivalents** NAG [`g13be`](#val-g13be) ([`nag_tsa_transfer_fit`](#val-nag_tsa_transfer_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13be.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g13be.delay"></a>`delay` | `int` |  |
| <a name="fld-g13be.border"></a>`bOrder` | `int` |  |
| <a name="fld-g13be.rorder"></a>`rOrder` | `int` |  |
| <a name="fld-g13be.arorder"></a>`arOrder` | `int` |  |
| <a name="fld-g13be.maorder"></a>`maOrder` | `int` |  |
| <a name="fld-g13be.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_tsa_transfer_fit"></a>`nag_tsa_transfer_fit`

```sml
val nag_tsa_transfer_fit : {
  limits : StatsLimits.t,
  delay : int,
  bOrder : int,
  rOrder : int,
  arOrder : int,
  maOrder : int,
  maxIter : int
} -> {x : Tensor.f64, y : Tensor.f64} -> TimeSeries.transfer_fit
```

`nag_tsa_transfer_fit opts data` fits a transfer-function / ARMAX model ([`g13be`](#val-g13be)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_transfer_fit.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_tsa_transfer_fit.delay"></a>`delay` | `int` |  |
| <a name="fld-nag_tsa_transfer_fit.border"></a>`bOrder` | `int` |  |
| <a name="fld-nag_tsa_transfer_fit.rorder"></a>`rOrder` | `int` |  |
| <a name="fld-nag_tsa_transfer_fit.arorder"></a>`arOrder` | `int` |  |
| <a name="fld-nag_tsa_transfer_fit.maorder"></a>`maOrder` | `int` |  |
| <a name="fld-nag_tsa_transfer_fit.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-g13ca"></a>`g13ca`

```sml
val g13ca : {detrend : bool, window : string option} -> Tensor.f64 -> {
  freqs : Tensor.f64,
  power : Tensor.f64
}
```

`g13ca opts y` computes the FFT periodogram spectral density ([`TimeSeries.periodogram`](../../../stats/sig/TIME_SERIES.md#val-periodogram)).

**Equivalents** NAG [`g13ca`](#val-g13ca) ([`nag_tsa_spectrum_univar`](#val-nag_tsa_spectrum_univar)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13ca.detrend"></a>`detrend` | `bool` |  |
| <a name="fld-g13ca.window"></a>`window` | `string option` |  |

### <a name="val-nag_tsa_spectrum_univar"></a>`nag_tsa_spectrum_univar`

```sml
val nag_tsa_spectrum_univar : {detrend : bool, window : string option} -> Tensor.f64 -> {
  freqs : Tensor.f64,
  power : Tensor.f64
}
```

`nag_tsa_spectrum_univar opts y` computes the univariate periodogram ([`g13ca`](#val-g13ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_spectrum_univar.detrend"></a>`detrend` | `bool` |  |
| <a name="fld-nag_tsa_spectrum_univar.window"></a>`window` | `string option` |  |

### <a name="val-g13dd"></a>`g13dd`

```sml
val g13dd : {
  limits : StatsLimits.t,
  p : int,
  q : int,
  maxIter : int
} -> Tensor.f64 -> TimeSeries.varma_fit
```

`g13dd opts y` fits a multivariate `VARMA(p, q)` model ([`TimeSeries.fitVarma`](../../../stats/sig/TIME_SERIES.md#val-fitvarma)).

**Equivalents** NAG [`g13dd`](#val-g13dd) ([`nag_tsa_multi_varma_fit`](#val-nag_tsa_multi_varma_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13dd.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g13dd.p"></a>`p` | `int` |  |
| <a name="fld-g13dd.q"></a>`q` | `int` |  |
| <a name="fld-g13dd.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_tsa_multi_varma_fit"></a>`nag_tsa_multi_varma_fit`

```sml
val nag_tsa_multi_varma_fit : {
  limits : StatsLimits.t,
  p : int,
  q : int,
  maxIter : int
} -> Tensor.f64 -> TimeSeries.varma_fit
```

`nag_tsa_multi_varma_fit opts y` fits a multivariate VARMA model ([`g13dd`](#val-g13dd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_multi_varma_fit.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_tsa_multi_varma_fit.p"></a>`p` | `int` |  |
| <a name="fld-nag_tsa_multi_varma_fit.q"></a>`q` | `int` |  |
| <a name="fld-nag_tsa_multi_varma_fit.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-g13dj"></a>`g13dj`

```sml
val g13dj : {horizon : int} -> TimeSeries.varma_fit -> {
  mean : Tensor.f64,
  cov : Tensor.f64
}
```

`g13dj opts fit` computes `horizon`\-step ahead VARMA forecasts ([`TimeSeries.forecastVarma`](../../../stats/sig/TIME_SERIES.md#val-forecastvarma)).

**Equivalents** NAG [`g13dj`](#val-g13dj) ([`nag_tsa_multi_varma_forecast`](#val-nag_tsa_multi_varma_forecast)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13dj.horizon"></a>`horizon` | `int` |  |

### <a name="val-nag_tsa_multi_varma_forecast"></a>`nag_tsa_multi_varma_forecast`

```sml
val nag_tsa_multi_varma_forecast : {horizon : int} -> TimeSeries.varma_fit -> {
  mean : Tensor.f64,
  cov : Tensor.f64
}
```

`nag_tsa_multi_varma_forecast opts fit` forecasts a fitted VARMA model ([`g13dj`](#val-g13dj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_multi_varma_forecast.horizon"></a>`horizon` | `int` |  |

### <a name="val-g13ea"></a>`g13ea`

```sml
val g13ea : StateSpace.ssm_spec -> Tensor.f64 -> StateSpace.sqrt_kalman_result
```

`g13ea spec y` runs the QR Square-Root Kalman filter ([`StateSpace.kalmanFilterSqrt`](../../../stats/sig/STATE_SPACE.md#val-kalmanfiltersqrt)).

**Equivalents** NAG [`g13ea`](#val-g13ea) ([`nag_tsa_kalman_sqrt`](#val-nag_tsa_kalman_sqrt)).

### <a name="val-nag_tsa_kalman_sqrt"></a>`nag_tsa_kalman_sqrt`

```sml
val nag_tsa_kalman_sqrt : StateSpace.ssm_spec -> Tensor.f64 -> StateSpace.sqrt_kalman_result
```

`nag_tsa_kalman_sqrt spec y` runs the QR Square-Root Kalman filter ([`g13ea`](#val-g13ea)).

### <a name="val-g13eb"></a>`g13eb`

```sml
val g13eb : {
  transFn : RealVector.vector * int -> RealVector.vector,
  obsFn : RealVector.vector * int -> RealVector.vector,
  transJac : (RealVector.vector * int -> Tensor.f64) option,
  obsJac : (RealVector.vector * int -> Tensor.f64) option,
  Q : Tensor.f64,
  H : Tensor.f64,
  a1 : Tensor.f64,
  P1 : Tensor.f64
} -> Tensor.f64 -> StateSpace.nonlinear_filter_result
```

`g13eb spec y` runs the Extended Kalman Filter ([`StateSpace.ekfFilter`](../../../stats/sig/STATE_SPACE.md#val-ekffilter)).

**Equivalents** NAG `g13e*` ([`nag_tsa_ekf`](#val-nag_tsa_ekf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13eb.transfn"></a>`transFn` | `RealVector.vector * int -> RealVector.vector` |  |
| <a name="fld-g13eb.obsfn"></a>`obsFn` | `RealVector.vector * int -> RealVector.vector` |  |
| <a name="fld-g13eb.transjac"></a>`transJac` | `(RealVector.vector * int -> Tensor.f64) option` |  |
| <a name="fld-g13eb.obsjac"></a>`obsJac` | `(RealVector.vector * int -> Tensor.f64) option` |  |
| <a name="fld-g13eb.q"></a>`Q` | `Tensor.f64` |  |
| <a name="fld-g13eb.h"></a>`H` | `Tensor.f64` |  |
| <a name="fld-g13eb.a1"></a>`a1` | `Tensor.f64` |  |
| <a name="fld-g13eb.p1"></a>`P1` | `Tensor.f64` |  |

### <a name="val-nag_tsa_ekf"></a>`nag_tsa_ekf`

```sml
val nag_tsa_ekf : {
  transFn : RealVector.vector * int -> RealVector.vector,
  obsFn : RealVector.vector * int -> RealVector.vector,
  transJac : (RealVector.vector * int -> Tensor.f64) option,
  obsJac : (RealVector.vector * int -> Tensor.f64) option,
  Q : Tensor.f64,
  H : Tensor.f64,
  a1 : Tensor.f64,
  P1 : Tensor.f64
} -> Tensor.f64 -> StateSpace.nonlinear_filter_result
```

`nag_tsa_ekf spec y` runs the Extended Kalman Filter ([`g13eb`](#val-g13eb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_ekf.transfn"></a>`transFn` | `RealVector.vector * int -> RealVector.vector` |  |
| <a name="fld-nag_tsa_ekf.obsfn"></a>`obsFn` | `RealVector.vector * int -> RealVector.vector` |  |
| <a name="fld-nag_tsa_ekf.transjac"></a>`transJac` | `(RealVector.vector * int -> Tensor.f64) option` |  |
| <a name="fld-nag_tsa_ekf.obsjac"></a>`obsJac` | `(RealVector.vector * int -> Tensor.f64) option` |  |
| <a name="fld-nag_tsa_ekf.q"></a>`Q` | `Tensor.f64` |  |
| <a name="fld-nag_tsa_ekf.h"></a>`H` | `Tensor.f64` |  |
| <a name="fld-nag_tsa_ekf.a1"></a>`a1` | `Tensor.f64` |  |
| <a name="fld-nag_tsa_ekf.p1"></a>`P1` | `Tensor.f64` |  |

### <a name="val-g13ec"></a>`g13ec`

```sml
val g13ec : {
  transFn : RealVector.vector * int -> RealVector.vector,
  obsFn : RealVector.vector * int -> RealVector.vector,
  Q : Tensor.f64,
  H : Tensor.f64,
  a1 : Tensor.f64,
  P1 : Tensor.f64,
  alpha : real,
  beta : real,
  kappa : real
} -> Tensor.f64 -> StateSpace.nonlinear_filter_result
```

`g13ec spec y` runs the Unscented Kalman Filter ([`StateSpace.ukfFilter`](../../../stats/sig/STATE_SPACE.md#val-ukffilter)).

**Equivalents** NAG `g13e*` ([`nag_tsa_ukf`](#val-nag_tsa_ukf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13ec.transfn"></a>`transFn` | `RealVector.vector * int -> RealVector.vector` |  |
| <a name="fld-g13ec.obsfn"></a>`obsFn` | `RealVector.vector * int -> RealVector.vector` |  |
| <a name="fld-g13ec.q"></a>`Q` | `Tensor.f64` |  |
| <a name="fld-g13ec.h"></a>`H` | `Tensor.f64` |  |
| <a name="fld-g13ec.a1"></a>`a1` | `Tensor.f64` |  |
| <a name="fld-g13ec.p1"></a>`P1` | `Tensor.f64` |  |
| <a name="fld-g13ec.alpha"></a>`alpha` | `real` |  |
| <a name="fld-g13ec.beta"></a>`beta` | `real` |  |
| <a name="fld-g13ec.kappa"></a>`kappa` | `real` |  |

### <a name="val-nag_tsa_ukf"></a>`nag_tsa_ukf`

```sml
val nag_tsa_ukf : {
  transFn : RealVector.vector * int -> RealVector.vector,
  obsFn : RealVector.vector * int -> RealVector.vector,
  Q : Tensor.f64,
  H : Tensor.f64,
  a1 : Tensor.f64,
  P1 : Tensor.f64,
  alpha : real,
  beta : real,
  kappa : real
} -> Tensor.f64 -> StateSpace.nonlinear_filter_result
```

`nag_tsa_ukf spec y` runs the Unscented Kalman Filter ([`g13ec`](#val-g13ec)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_ukf.transfn"></a>`transFn` | `RealVector.vector * int -> RealVector.vector` |  |
| <a name="fld-nag_tsa_ukf.obsfn"></a>`obsFn` | `RealVector.vector * int -> RealVector.vector` |  |
| <a name="fld-nag_tsa_ukf.q"></a>`Q` | `Tensor.f64` |  |
| <a name="fld-nag_tsa_ukf.h"></a>`H` | `Tensor.f64` |  |
| <a name="fld-nag_tsa_ukf.a1"></a>`a1` | `Tensor.f64` |  |
| <a name="fld-nag_tsa_ukf.p1"></a>`P1` | `Tensor.f64` |  |
| <a name="fld-nag_tsa_ukf.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_tsa_ukf.beta"></a>`beta` | `real` |  |
| <a name="fld-nag_tsa_ukf.kappa"></a>`kappa` | `real` |  |

### <a name="val-g13ed"></a>`g13ed`

```sml
val g13ed : {
  limits : StatsLimits.t,
  stateDim : int,
  nParticles : int,
  essThreshold : real,
  initDraw : Random.gen -> RealVector.vector * Random.gen,
  stepState : RealVector.vector * int * Random.gen -> RealVector.vector * Random.gen,
  obsLogLik : RealVector.vector * RealVector.vector * int -> real,
  rng : Random.gen
} -> Tensor.f64 -> StateSpace.particle_filter_result
```

`g13ed spec y` runs the Bootstrap Particle Filter ([`StateSpace.particleFilter`](../../../stats/sig/STATE_SPACE.md#val-particlefilter)).

**Equivalents** NAG `g13e*` ([`nag_tsa_particle_filter`](#val-nag_tsa_particle_filter)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13ed.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g13ed.statedim"></a>`stateDim` | `int` |  |
| <a name="fld-g13ed.nparticles"></a>`nParticles` | `int` |  |
| <a name="fld-g13ed.essthreshold"></a>`essThreshold` | `real` |  |
| <a name="fld-g13ed.initdraw"></a>`initDraw` | `Random.gen -> RealVector.vector * Random.gen` |  |
| <a name="fld-g13ed.stepstate"></a>`stepState` | `RealVector.vector * int * Random.gen -> RealVector.vector * Random.gen` |  |
| <a name="fld-g13ed.obsloglik"></a>`obsLogLik` | `RealVector.vector * RealVector.vector * int -> real` |  |
| <a name="fld-g13ed.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-nag_tsa_particle_filter"></a>`nag_tsa_particle_filter`

```sml
val nag_tsa_particle_filter : {
  limits : StatsLimits.t,
  stateDim : int,
  nParticles : int,
  essThreshold : real,
  initDraw : Random.gen -> RealVector.vector * Random.gen,
  stepState : RealVector.vector * int * Random.gen -> RealVector.vector * Random.gen,
  obsLogLik : RealVector.vector * RealVector.vector * int -> real,
  rng : Random.gen
} -> Tensor.f64 -> StateSpace.particle_filter_result
```

`nag_tsa_particle_filter spec y` runs the Bootstrap Particle Filter ([`g13ed`](#val-g13ed)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_particle_filter.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_tsa_particle_filter.statedim"></a>`stateDim` | `int` |  |
| <a name="fld-nag_tsa_particle_filter.nparticles"></a>`nParticles` | `int` |  |
| <a name="fld-nag_tsa_particle_filter.essthreshold"></a>`essThreshold` | `real` |  |
| <a name="fld-nag_tsa_particle_filter.initdraw"></a>`initDraw` | `Random.gen -> RealVector.vector * Random.gen` |  |
| <a name="fld-nag_tsa_particle_filter.stepstate"></a>`stepState` | `RealVector.vector * int * Random.gen -> RealVector.vector * Random.gen` |  |
| <a name="fld-nag_tsa_particle_filter.obsloglik"></a>`obsLogLik` | `RealVector.vector * RealVector.vector * int -> real` |  |
| <a name="fld-nag_tsa_particle_filter.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-g13fa"></a>`g13fa`

```sml
val g13fa : {
  model : TimeSeries.garch_model,
  dist : TimeSeries.garch_dist,
  p : int,
  q : int,
  meanOrder : int,
  includeMean : bool
} -> Tensor.f64 -> TimeSeries.garch_fit
```

`g13fa opts y` fits a univariate GARCH-family model ([`TimeSeries.fitGarch`](../../../stats/sig/TIME_SERIES.md#val-fitgarch)).

**Equivalents** NAG [`g13fa`](#val-g13fa) ([`nag_tsa_garch_fit`](#val-nag_tsa_garch_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13fa.model"></a>`model` | `TimeSeries.garch_model` |  |
| <a name="fld-g13fa.dist"></a>`dist` | `TimeSeries.garch_dist` |  |
| <a name="fld-g13fa.p"></a>`p` | `int` |  |
| <a name="fld-g13fa.q"></a>`q` | `int` |  |
| <a name="fld-g13fa.meanorder"></a>`meanOrder` | `int` |  |
| <a name="fld-g13fa.includemean"></a>`includeMean` | `bool` |  |

### <a name="val-nag_tsa_garch_fit"></a>`nag_tsa_garch_fit`

```sml
val nag_tsa_garch_fit : {
  model : TimeSeries.garch_model,
  dist : TimeSeries.garch_dist,
  p : int,
  q : int,
  meanOrder : int,
  includeMean : bool
} -> Tensor.f64 -> TimeSeries.garch_fit
```

`nag_tsa_garch_fit opts y` fits a univariate GARCH model ([`g13fa`](#val-g13fa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_garch_fit.model"></a>`model` | `TimeSeries.garch_model` |  |
| <a name="fld-nag_tsa_garch_fit.dist"></a>`dist` | `TimeSeries.garch_dist` |  |
| <a name="fld-nag_tsa_garch_fit.p"></a>`p` | `int` |  |
| <a name="fld-nag_tsa_garch_fit.q"></a>`q` | `int` |  |
| <a name="fld-nag_tsa_garch_fit.meanorder"></a>`meanOrder` | `int` |  |
| <a name="fld-nag_tsa_garch_fit.includemean"></a>`includeMean` | `bool` |  |

### <a name="val-g13fb"></a>`g13fb`

```sml
val g13fb : {p : int, q : int} -> Tensor.f64 -> TimeSeries.ccc_garch_fit
```

`g13fb opts y` fits a multivariate CCC-GARCH model ([`TimeSeries.fitCccGarch`](../../../stats/sig/TIME_SERIES.md#val-fitcccgarch)).

**Equivalents** NAG `g13f*` ([`nag_tsa_ccc_garch`](#val-nag_tsa_ccc_garch)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13fb.p"></a>`p` | `int` |  |
| <a name="fld-g13fb.q"></a>`q` | `int` |  |

### <a name="val-nag_tsa_ccc_garch"></a>`nag_tsa_ccc_garch`

```sml
val nag_tsa_ccc_garch : {p : int, q : int} -> Tensor.f64 -> TimeSeries.ccc_garch_fit
```

`nag_tsa_ccc_garch opts y` fits a Bollerslev CCC-GARCH model ([`g13fb`](#val-g13fb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_ccc_garch.p"></a>`p` | `int` |  |
| <a name="fld-nag_tsa_ccc_garch.q"></a>`q` | `int` |  |

### <a name="val-g13fc"></a>`g13fc`

```sml
val g13fc : {
  limits : StatsLimits.t,
  diagonal : bool,
  maxIter : int
} -> Tensor.f64 -> TimeSeries.bekk_garch_fit
```

`g13fc opts y` fits a multivariate BEKK(1, 1)-GARCH model ([`TimeSeries.fitBekkGarch`](../../../stats/sig/TIME_SERIES.md#val-fitbekkgarch)).

**Equivalents** NAG `g13f*` ([`nag_tsa_bekk_garch`](#val-nag_tsa_bekk_garch)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13fc.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g13fc.diagonal"></a>`diagonal` | `bool` |  |
| <a name="fld-g13fc.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_tsa_bekk_garch"></a>`nag_tsa_bekk_garch`

```sml
val nag_tsa_bekk_garch : {
  limits : StatsLimits.t,
  diagonal : bool,
  maxIter : int
} -> Tensor.f64 -> TimeSeries.bekk_garch_fit
```

`nag_tsa_bekk_garch opts y` fits an Engle-Kroner BEKK-GARCH model ([`g13fc`](#val-g13fc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_bekk_garch.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_tsa_bekk_garch.diagonal"></a>`diagonal` | `bool` |  |
| <a name="fld-nag_tsa_bekk_garch.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-g13me"></a>`g13me`

```sml
val g13me : {
  tau : real,
  order : int,
  interp : TimeSeries.inhomo_interp
} -> {
  times : RealVector.vector,
  values : RealVector.vector
} -> {
  ema : RealVector.vector,
  emaStages : Tensor.f64,
  volatility : RealVector.vector
}
```

`g13me opts data` computes Muller's inhomogeneous iterated EMA and volatility ([`TimeSeries.inhomogeneousEma`](../../../stats/sig/TIME_SERIES.md#val-inhomogeneousema)).

**Equivalents** NAG [`g13me`](#val-g13me), `g13mf` ([`nag_tsa_inhomogeneous_ema`](#val-nag_tsa_inhomogeneous_ema)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13me.tau"></a>`tau` | `real` |  |
| <a name="fld-g13me.order"></a>`order` | `int` |  |
| <a name="fld-g13me.interp"></a>`interp` | `TimeSeries.inhomo_interp` |  |

### <a name="val-nag_tsa_inhomogeneous_ema"></a>`nag_tsa_inhomogeneous_ema`

```sml
val nag_tsa_inhomogeneous_ema : {
  tau : real,
  order : int,
  interp : TimeSeries.inhomo_interp
} -> {
  times : RealVector.vector,
  values : RealVector.vector
} -> {
  ema : RealVector.vector,
  emaStages : Tensor.f64,
  volatility : RealVector.vector
}
```

`nag_tsa_inhomogeneous_ema opts data` computes inhomogeneous iterated EMA ([`g13me`](#val-g13me)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_inhomogeneous_ema.tau"></a>`tau` | `real` |  |
| <a name="fld-nag_tsa_inhomogeneous_ema.order"></a>`order` | `int` |  |
| <a name="fld-nag_tsa_inhomogeneous_ema.interp"></a>`interp` | `TimeSeries.inhomo_interp` |  |

### <a name="val-g13na"></a>`g13na`

```sml
val g13na : {
  limits : StatsLimits.t,
  cost : Changepoint.cost_model,
  penalty : Changepoint.penalty,
  minSegLen : int
} -> RealVector.vector -> Changepoint.changepoint_result
```

`g13na spec y` detects exact changepoints via `O(n)` PELT ([`Changepoint.pelt`](../../../stats/sig/CHANGEPOINT.md#val-pelt)).

**Equivalents** NAG [`g13na`](#val-g13na) ([`nag_tsa_cp_pelt`](#val-nag_tsa_cp_pelt)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13na.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g13na.cost"></a>`cost` | `Changepoint.cost_model` |  |
| <a name="fld-g13na.penalty"></a>`penalty` | `Changepoint.penalty` |  |
| <a name="fld-g13na.minseglen"></a>`minSegLen` | `int` |  |

### <a name="val-nag_tsa_cp_pelt"></a>`nag_tsa_cp_pelt`

```sml
val nag_tsa_cp_pelt : {
  limits : StatsLimits.t,
  cost : Changepoint.cost_model,
  penalty : Changepoint.penalty,
  minSegLen : int
} -> RealVector.vector -> Changepoint.changepoint_result
```

`nag_tsa_cp_pelt spec y` detects changepoints via PELT ([`g13na`](#val-g13na)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_cp_pelt.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_tsa_cp_pelt.cost"></a>`cost` | `Changepoint.cost_model` |  |
| <a name="fld-nag_tsa_cp_pelt.penalty"></a>`penalty` | `Changepoint.penalty` |  |
| <a name="fld-nag_tsa_cp_pelt.minseglen"></a>`minSegLen` | `int` |  |

### <a name="val-g13nd"></a>`g13nd`

```sml
val g13nd : {
  limits : StatsLimits.t,
  cost : Changepoint.cost_model,
  penalty : Changepoint.penalty,
  minSegLen : int,
  maxChangepoints : int
} -> RealVector.vector -> Changepoint.changepoint_result
```

`g13nd spec y` detects changepoints via Binary Segmentation ([`Changepoint.binSeg`](../../../stats/sig/CHANGEPOINT.md#val-binseg)).

**Equivalents** NAG [`g13nd`](#val-g13nd) ([`nag_tsa_cp_binary`](#val-nag_tsa_cp_binary)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13nd.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g13nd.cost"></a>`cost` | `Changepoint.cost_model` |  |
| <a name="fld-g13nd.penalty"></a>`penalty` | `Changepoint.penalty` |  |
| <a name="fld-g13nd.minseglen"></a>`minSegLen` | `int` |  |
| <a name="fld-g13nd.maxchangepoints"></a>`maxChangepoints` | `int` |  |

### <a name="val-nag_tsa_cp_binary"></a>`nag_tsa_cp_binary`

```sml
val nag_tsa_cp_binary : {
  limits : StatsLimits.t,
  cost : Changepoint.cost_model,
  penalty : Changepoint.penalty,
  minSegLen : int,
  maxChangepoints : int
} -> RealVector.vector -> Changepoint.changepoint_result
```

`nag_tsa_cp_binary spec y` detects changepoints via Binary Segmentation ([`g13nd`](#val-g13nd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_cp_binary.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_tsa_cp_binary.cost"></a>`cost` | `Changepoint.cost_model` |  |
| <a name="fld-nag_tsa_cp_binary.penalty"></a>`penalty` | `Changepoint.penalty` |  |
| <a name="fld-nag_tsa_cp_binary.minseglen"></a>`minSegLen` | `int` |  |
| <a name="fld-nag_tsa_cp_binary.maxchangepoints"></a>`maxChangepoints` | `int` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g13\_sig.sml; do not edit.</sub>
