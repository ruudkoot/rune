# signature OPTION_PRICING

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Time and finance &rsaquo; **OPTION_PRICING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 52 of 52 entries documented |
| Tests | not listed |
| Source | [lib/finance/option\_pricing\_sig.sml](../../../../lib/finance/option_pricing_sig.sml) |

## Synopsis

```sml
signature OPTION_PRICING
structure OptionPricing :> OPTION_PRICING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptionPricing`](../str/OptionPricing.md) | Standalone scalar and Tensor.f64-vectorized option-pricing kernels, Greeks, and implied volatility inverters covering NAG Chapter S30. | [lib/finance/option\_pricing.sml](../../../../lib/finance/option_pricing.sml) |

Standalone scalar and [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64)\-vectorized option-pricing kernels, Greeks,
and implied volatility inverters covering NAG Chapter `S30`.

Decoupled from institutional [`Market.t`](../sig/MARKET.md#type-t) and [`Instrument.t`](../sig/INSTRUMENT.md#type-t) containers while
reused internally by [`Pricing`](../str/Pricing.md), unified on [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) and
[`FinanceLimits.t`](../sig/FINANCE_LIMITS.md#type-t).

**Equivalents** NAG Mark 31.1 `S30` (`s30aa`..`s30sc`); Haug \*Complete Guide to
Option Pricing Formulas\*; QuantLib analytic option engines.

## Contents

[Option flavors and model parameter records](#option-flavors-and-model-parameter-records) &middot;
[Vanilla, Heston &amp; Jump-Diffusion (\`s30aa\`..\`s30nc\`)](#vanilla-heston--jump-diffusion-s30aas30nc) &middot;
[Path-Dependent, Exotic &amp; American Approximations (\`s30ba\`..\`s30sc\`)](#path-dependent-exotic--american-approximations-s30bas30sc) &middot;
[Exotics &amp; Multi-Asset Analytical Formulas](#exotics--multi-asset-analytical-formulas) &middot;
[Implied Volatility Inversion (Scalar &amp; Vectorized Grids)](#implied-volatility-inversion-scalar--vectorized-grids)

## Interface

<pre>
signature OPTION_PRICING =
sig
  datatype <a href="#type-barrier_kind">barrier_kind</a> =
      <a href="#con-upandin">UpAndIn</a> | <a href="#con-upandout">UpAndOut</a> | <a href="#con-downandin">DownAndIn</a> | <a href="#con-downandout">DownAndOut</a>
  datatype <a href="#type-double_barrier_kind">double_barrier_kind</a> =
      <a href="#con-doubleknockout">DoubleKnockOut</a>
    | <a href="#con-doubleknockin">DoubleKnockIn</a>
  datatype <a href="#type-lookback_kind">lookback_kind</a> =
      <a href="#con-floatingstrike">FloatingStrike</a> | <a href="#con-fixedstrike">FixedStrike</a>
  datatype <a href="#type-digital_kind">digital_kind</a> =
      <a href="#con-cashornothing">CashOrNothing</a> of real
    | <a href="#con-assetornothing">AssetOrNothing</a>
  datatype <a href="#type-tree_method">tree_method</a> =
      <a href="#con-coxrossrubinstein">CoxRossRubinstein</a>
    | <a href="#con-leisenreimer">LeisenReimer</a>
  datatype <a href="#type-chooser_kind">chooser_kind</a> =
      <a href="#con-simplechooser">SimpleChooser</a> of {
        <a href="#fld-simplechooser.strike">strike</a> : real,
        <a href="#fld-simplechooser.expiry">expiry</a> : real
      }
    | <a href="#con-complexchooser">ComplexChooser</a> of {
        <a href="#fld-complexchooser.callstrike">callStrike</a> : real,
        <a href="#fld-complexchooser.callexpiry">callExpiry</a> : real,
        <a href="#fld-complexchooser.putstrike">putStrike</a> : real,
        <a href="#fld-complexchooser.putexpiry">putExpiry</a> : real
      }
  datatype <a href="#type-compound_kind">compound_kind</a> =
      <a href="#con-calloncall">CallOnCall</a>
    | <a href="#con-callonput">CallOnPut</a>
    | <a href="#con-putoncall">PutOnCall</a>
    | <a href="#con-putonput">PutOnPut</a>
  datatype <a href="#type-spread_method">spread_method</a> =
      <a href="#con-kirk">Kirk</a>
    | <a href="#con-bjerksundstensland2014">BjerksundStensland2014</a>
  type <a href="#type-greeks">greeks</a> = {
    <a href="#fld-greeks.price">price</a> : real,
    <a href="#fld-greeks.delta">delta</a> : real,
    <a href="#fld-greeks.gamma">gamma</a> : real,
    <a href="#fld-greeks.vega">vega</a> : real,
    <a href="#fld-greeks.theta">theta</a> : real,
    <a href="#fld-greeks.rho">rho</a> : real,
    <a href="#fld-greeks.vanna">vanna</a> : real,
    <a href="#fld-greeks.volga">volga</a> : real
  }
  type <a href="#type-exchange_greeks">exchange_greeks</a> = {
    <a href="#fld-exchange_greeks.price">price</a> : real,
    <a href="#fld-exchange_greeks.delta1">delta1</a> : real,
    <a href="#fld-exchange_greeks.delta2">delta2</a> : real,
    <a href="#fld-exchange_greeks.gamma1">gamma1</a> : real,
    <a href="#fld-exchange_greeks.gamma2">gamma2</a> : real,
    <a href="#fld-exchange_greeks.crossgamma">crossGamma</a> : real,
    <a href="#fld-exchange_greeks.vega1">vega1</a> : real,
    <a href="#fld-exchange_greeks.vega2">vega2</a> : real,
    <a href="#fld-exchange_greeks.theta">theta</a> : real
  }
  type <a href="#type-tree_result">tree_result</a> = {
    <a href="#fld-tree_result.price">price</a> : real,
    <a href="#fld-tree_result.delta">delta</a> : real,
    <a href="#fld-tree_result.gamma">gamma</a> : real,
    <a href="#fld-tree_result.theta">theta</a> : real
  }
  type <a href="#type-curran_result">curran_result</a> = {
    <a href="#fld-curran_result.price">price</a> : real,
    <a href="#fld-curran_result.lowerbound">lowerBound</a> : real,
    <a href="#fld-curran_result.upperbound">upperBound</a> : real
  }
  type <a href="#type-heston_params">heston_params</a> = {
    <a href="#fld-heston_params.v0">v0</a> : real,
    <a href="#fld-heston_params.kappa">kappa</a> : real,
    <a href="#fld-heston_params.theta">theta</a> : real,
    <a href="#fld-heston_params.xi">xi</a> : real,
    <a href="#fld-heston_params.rho">rho</a> : real
  }
  type <a href="#type-heston_segment">heston_segment</a> = {
    <a href="#fld-heston_segment.endtime">endTime</a> : real,
    <a href="#fld-heston_segment.kappa">kappa</a> : real,
    <a href="#fld-heston_segment.theta">theta</a> : real,
    <a href="#fld-heston_segment.xi">xi</a> : real,
    <a href="#fld-heston_segment.rho">rho</a> : real
  }
  type <a href="#type-heston_quote">heston_quote</a> = {
    <a href="#fld-heston_quote.kind">kind</a> : Instrument.call_put,
    <a href="#fld-heston_quote.strike">strike</a> : real,
    <a href="#fld-heston_quote.expiry">expiry</a> : real,
    <a href="#fld-heston_quote.marketprice">marketPrice</a> : real,
    <a href="#fld-heston_quote.weight">weight</a> : real
  }
  type <a href="#type-heston_calibration_result">heston_calibration_result</a> = {
    <a href="#fld-heston_calibration_result.params">params</a> : heston_params,
    <a href="#fld-heston_calibration_result.rmse">rmse</a> : real,
    <a href="#fld-heston_calibration_result.maxabserror">maxAbsError</a> : real,
    <a href="#fld-heston_calibration_result.iterations">iterations</a> : int,
    <a href="#fld-heston_calibration_result.converged">converged</a> : bool
  }
  type <a href="#type-merton_jump_params">merton_jump_params</a> = {
    <a href="#fld-merton_jump_params.vol">vol</a> : real,
    <a href="#fld-merton_jump_params.lambda">lambda</a> : real,
    <a href="#fld-merton_jump_params.jumpmean">jumpMean</a> : real,
    <a href="#fld-merton_jump_params.jumpvol">jumpVol</a> : real
  }
  type <a href="#type-bates_params">bates_params</a> = {
    <a href="#fld-bates_params.v0">v0</a> : real,
    <a href="#fld-bates_params.kappa">kappa</a> : real,
    <a href="#fld-bates_params.theta">theta</a> : real,
    <a href="#fld-bates_params.xi">xi</a> : real,
    <a href="#fld-bates_params.rho">rho</a> : real,
    <a href="#fld-bates_params.lambda">lambda</a> : real,
    <a href="#fld-bates_params.jumpmean">jumpMean</a> : real,
    <a href="#fld-bates_params.jumpvol">jumpVol</a> : real
  }
  val <a href="#val-blackscholes">blackScholes</a> : {
    <a href="#fld-blackscholes.kind">kind</a> : Instrument.call_put,
    <a href="#fld-blackscholes.spot">spot</a> : real,
    <a href="#fld-blackscholes.strike">strike</a> : real,
    <a href="#fld-blackscholes.rate">rate</a> : real,
    <a href="#fld-blackscholes.divyield">divYield</a> : real,
    <a href="#fld-blackscholes.vol">vol</a> : real,
    <a href="#fld-blackscholes.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-blackscholesgrid">blackScholesGrid</a> : {
    <a href="#fld-blackscholesgrid.limits">limits</a> : FinanceLimits.t,
    <a href="#fld-blackscholesgrid.kind">kind</a> : Instrument.call_put,
    <a href="#fld-blackscholesgrid.spot">spot</a> : real,
    <a href="#fld-blackscholesgrid.strikes">strikes</a> : Tensor.f64,
    <a href="#fld-blackscholesgrid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-blackscholesgrid.rate">rate</a> : real,
    <a href="#fld-blackscholesgrid.divyield">divYield</a> : real,
    <a href="#fld-blackscholesgrid.vol">vol</a> : real
  } -&gt; Tensor.f64
  val <a href="#val-heston">heston</a> : {
    <a href="#fld-heston.kind">kind</a> : Instrument.call_put,
    <a href="#fld-heston.spot">spot</a> : real,
    <a href="#fld-heston.strike">strike</a> : real,
    <a href="#fld-heston.rate">rate</a> : real,
    <a href="#fld-heston.divyield">divYield</a> : real,
    <a href="#fld-heston.expiry">expiry</a> : real,
    <a href="#fld-heston.params">params</a> : heston_params
  } -&gt; greeks
  val <a href="#val-hestongrid">hestonGrid</a> : {
    <a href="#fld-hestongrid.limits">limits</a> : FinanceLimits.t,
    <a href="#fld-hestongrid.kind">kind</a> : Instrument.call_put,
    <a href="#fld-hestongrid.spot">spot</a> : real,
    <a href="#fld-hestongrid.strikes">strikes</a> : Tensor.f64,
    <a href="#fld-hestongrid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-hestongrid.rate">rate</a> : real,
    <a href="#fld-hestongrid.divyield">divYield</a> : real,
    <a href="#fld-hestongrid.params">params</a> : heston_params
  } -&gt; Tensor.f64
  val <a href="#val-hestontermstructure">hestonTermStructure</a> : {
    <a href="#fld-hestontermstructure.kind">kind</a> : Instrument.call_put,
    <a href="#fld-hestontermstructure.spot">spot</a> : real,
    <a href="#fld-hestontermstructure.strike">strike</a> : real,
    <a href="#fld-hestontermstructure.rate">rate</a> : real,
    <a href="#fld-hestontermstructure.divyield">divYield</a> : real,
    <a href="#fld-hestontermstructure.expiry">expiry</a> : real,
    <a href="#fld-hestontermstructure.v0">v0</a> : real,
    <a href="#fld-hestontermstructure.segments">segments</a> : heston_segment vector
  } -&gt; greeks
  val <a href="#val-hestoncalibrate">hestonCalibrate</a> : {
    <a href="#fld-hestoncalibrate.spot">spot</a> : real,
    <a href="#fld-hestoncalibrate.rate">rate</a> : real,
    <a href="#fld-hestoncalibrate.divyield">divYield</a> : real,
    <a href="#fld-hestoncalibrate.quotes">quotes</a> : heston_quote vector,
    <a href="#fld-hestoncalibrate.initial">initial</a> : heston_params option,
    <a href="#fld-hestoncalibrate.maxiter">maxIter</a> : int,
    <a href="#fld-hestoncalibrate.tol">tol</a> : real
  } -&gt; heston_calibration_result
  val <a href="#val-mertonjump">mertonJump</a> : {
    <a href="#fld-mertonjump.kind">kind</a> : Instrument.call_put,
    <a href="#fld-mertonjump.spot">spot</a> : real,
    <a href="#fld-mertonjump.strike">strike</a> : real,
    <a href="#fld-mertonjump.rate">rate</a> : real,
    <a href="#fld-mertonjump.divyield">divYield</a> : real,
    <a href="#fld-mertonjump.expiry">expiry</a> : real,
    <a href="#fld-mertonjump.params">params</a> : merton_jump_params
  } -&gt; greeks
  val <a href="#val-bates">bates</a> : {
    <a href="#fld-bates.kind">kind</a> : Instrument.call_put,
    <a href="#fld-bates.spot">spot</a> : real,
    <a href="#fld-bates.strike">strike</a> : real,
    <a href="#fld-bates.rate">rate</a> : real,
    <a href="#fld-bates.divyield">divYield</a> : real,
    <a href="#fld-bates.expiry">expiry</a> : real,
    <a href="#fld-bates.params">params</a> : bates_params
  } -&gt; greeks
  val <a href="#val-barrier">barrier</a> : {
    <a href="#fld-barrier.kind">kind</a> : Instrument.call_put,
    <a href="#fld-barrier.barrierkind">barrierKind</a> : barrier_kind,
    <a href="#fld-barrier.spot">spot</a> : real,
    <a href="#fld-barrier.strike">strike</a> : real,
    <a href="#fld-barrier.barrierlevel">barrierLevel</a> : real,
    <a href="#fld-barrier.rebate">rebate</a> : real,
    <a href="#fld-barrier.rate">rate</a> : real,
    <a href="#fld-barrier.divyield">divYield</a> : real,
    <a href="#fld-barrier.vol">vol</a> : real,
    <a href="#fld-barrier.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-barrierdiscrete">barrierDiscrete</a> : {
    <a href="#fld-barrierdiscrete.kind">kind</a> : Instrument.call_put,
    <a href="#fld-barrierdiscrete.barrierkind">barrierKind</a> : barrier_kind,
    <a href="#fld-barrierdiscrete.spot">spot</a> : real,
    <a href="#fld-barrierdiscrete.strike">strike</a> : real,
    <a href="#fld-barrierdiscrete.barrierlevel">barrierLevel</a> : real,
    <a href="#fld-barrierdiscrete.rebate">rebate</a> : real,
    <a href="#fld-barrierdiscrete.monitoringsteps">monitoringSteps</a> : int,
    <a href="#fld-barrierdiscrete.rate">rate</a> : real,
    <a href="#fld-barrierdiscrete.divyield">divYield</a> : real,
    <a href="#fld-barrierdiscrete.vol">vol</a> : real,
    <a href="#fld-barrierdiscrete.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-barriergrid">barrierGrid</a> : {
    <a href="#fld-barriergrid.limits">limits</a> : FinanceLimits.t,
    <a href="#fld-barriergrid.kind">kind</a> : Instrument.call_put,
    <a href="#fld-barriergrid.barrierkind">barrierKind</a> : barrier_kind,
    <a href="#fld-barriergrid.spot">spot</a> : real,
    <a href="#fld-barriergrid.strikes">strikes</a> : Tensor.f64,
    <a href="#fld-barriergrid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-barriergrid.barrierlevel">barrierLevel</a> : real,
    <a href="#fld-barriergrid.rebate">rebate</a> : real,
    <a href="#fld-barriergrid.rate">rate</a> : real,
    <a href="#fld-barriergrid.divyield">divYield</a> : real,
    <a href="#fld-barriergrid.vol">vol</a> : real
  } -&gt; Tensor.f64
  val <a href="#val-doublebarrier">doubleBarrier</a> : {
    <a href="#fld-doublebarrier.kind">kind</a> : Instrument.call_put,
    <a href="#fld-doublebarrier.doublebarrierkind">doubleBarrierKind</a> : double_barrier_kind,
    <a href="#fld-doublebarrier.spot">spot</a> : real,
    <a href="#fld-doublebarrier.strike">strike</a> : real,
    <a href="#fld-doublebarrier.lowerbarrier">lowerBarrier</a> : real,
    <a href="#fld-doublebarrier.upperbarrier">upperBarrier</a> : real,
    <a href="#fld-doublebarrier.rebate">rebate</a> : real,
    <a href="#fld-doublebarrier.monitoringsteps">monitoringSteps</a> : int option,
    <a href="#fld-doublebarrier.rate">rate</a> : real,
    <a href="#fld-doublebarrier.divyield">divYield</a> : real,
    <a href="#fld-doublebarrier.vol">vol</a> : real,
    <a href="#fld-doublebarrier.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-asiangeometric">asianGeometric</a> : {
    <a href="#fld-asiangeometric.kind">kind</a> : Instrument.call_put,
    <a href="#fld-asiangeometric.spot">spot</a> : real,
    <a href="#fld-asiangeometric.strike">strike</a> : real,
    <a href="#fld-asiangeometric.rate">rate</a> : real,
    <a href="#fld-asiangeometric.divyield">divYield</a> : real,
    <a href="#fld-asiangeometric.vol">vol</a> : real,
    <a href="#fld-asiangeometric.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-asianarithmetic">asianArithmetic</a> : {
    <a href="#fld-asianarithmetic.kind">kind</a> : Instrument.call_put,
    <a href="#fld-asianarithmetic.spot">spot</a> : real,
    <a href="#fld-asianarithmetic.strike">strike</a> : real,
    <a href="#fld-asianarithmetic.rate">rate</a> : real,
    <a href="#fld-asianarithmetic.divyield">divYield</a> : real,
    <a href="#fld-asianarithmetic.vol">vol</a> : real,
    <a href="#fld-asianarithmetic.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-asianarithmeticcurran">asianArithmeticCurran</a> : {
    <a href="#fld-asianarithmeticcurran.kind">kind</a> : Instrument.call_put,
    <a href="#fld-asianarithmeticcurran.spot">spot</a> : real,
    <a href="#fld-asianarithmeticcurran.strike">strike</a> : real,
    <a href="#fld-asianarithmeticcurran.rate">rate</a> : real,
    <a href="#fld-asianarithmeticcurran.divyield">divYield</a> : real,
    <a href="#fld-asianarithmeticcurran.vol">vol</a> : real,
    <a href="#fld-asianarithmeticcurran.expiry">expiry</a> : real
  } -&gt; curran_result
  val <a href="#val-lookback">lookback</a> : {
    <a href="#fld-lookback.kind">kind</a> : Instrument.call_put,
    <a href="#fld-lookback.lookbackkind">lookbackKind</a> : lookback_kind,
    <a href="#fld-lookback.spot">spot</a> : real,
    <a href="#fld-lookback.strike">strike</a> : real,
    <a href="#fld-lookback.extremum">extremum</a> : real,
    <a href="#fld-lookback.rate">rate</a> : real,
    <a href="#fld-lookback.divyield">divYield</a> : real,
    <a href="#fld-lookback.vol">vol</a> : real,
    <a href="#fld-lookback.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-lookbackgrid">lookbackGrid</a> : {
    <a href="#fld-lookbackgrid.limits">limits</a> : FinanceLimits.t,
    <a href="#fld-lookbackgrid.kind">kind</a> : Instrument.call_put,
    <a href="#fld-lookbackgrid.lookbackkind">lookbackKind</a> : lookback_kind,
    <a href="#fld-lookbackgrid.spot">spot</a> : real,
    <a href="#fld-lookbackgrid.strikes">strikes</a> : Tensor.f64,
    <a href="#fld-lookbackgrid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-lookbackgrid.extremum">extremum</a> : real,
    <a href="#fld-lookbackgrid.rate">rate</a> : real,
    <a href="#fld-lookbackgrid.divyield">divYield</a> : real,
    <a href="#fld-lookbackgrid.vol">vol</a> : real
  } -&gt; Tensor.f64
  val <a href="#val-digital">digital</a> : {
    <a href="#fld-digital.kind">kind</a> : Instrument.call_put,
    <a href="#fld-digital.digitalkind">digitalKind</a> : digital_kind,
    <a href="#fld-digital.spot">spot</a> : real,
    <a href="#fld-digital.strike">strike</a> : real,
    <a href="#fld-digital.rate">rate</a> : real,
    <a href="#fld-digital.divyield">divYield</a> : real,
    <a href="#fld-digital.vol">vol</a> : real,
    <a href="#fld-digital.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-gap">gap</a> : {
    <a href="#fld-gap.kind">kind</a> : Instrument.call_put,
    <a href="#fld-gap.spot">spot</a> : real,
    <a href="#fld-gap.payoffstrike">payoffStrike</a> : real,
    <a href="#fld-gap.triggerstrike">triggerStrike</a> : real,
    <a href="#fld-gap.rate">rate</a> : real,
    <a href="#fld-gap.divyield">divYield</a> : real,
    <a href="#fld-gap.vol">vol</a> : real,
    <a href="#fld-gap.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-supershare">supershare</a> : {
    <a href="#fld-supershare.spot">spot</a> : real,
    <a href="#fld-supershare.lowerstrike">lowerStrike</a> : real,
    <a href="#fld-supershare.upperstrike">upperStrike</a> : real,
    <a href="#fld-supershare.rate">rate</a> : real,
    <a href="#fld-supershare.divyield">divYield</a> : real,
    <a href="#fld-supershare.vol">vol</a> : real,
    <a href="#fld-supershare.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-americanbjerksundstensland">americanBjerksundStensland</a> : {
    <a href="#fld-americanbjerksundstensland.kind">kind</a> : Instrument.call_put,
    <a href="#fld-americanbjerksundstensland.spot">spot</a> : real,
    <a href="#fld-americanbjerksundstensland.strike">strike</a> : real,
    <a href="#fld-americanbjerksundstensland.rate">rate</a> : real,
    <a href="#fld-americanbjerksundstensland.divyield">divYield</a> : real,
    <a href="#fld-americanbjerksundstensland.vol">vol</a> : real,
    <a href="#fld-americanbjerksundstensland.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-americanbaw">americanBaw</a> : {
    <a href="#fld-americanbaw.kind">kind</a> : Instrument.call_put,
    <a href="#fld-americanbaw.spot">spot</a> : real,
    <a href="#fld-americanbaw.strike">strike</a> : real,
    <a href="#fld-americanbaw.rate">rate</a> : real,
    <a href="#fld-americanbaw.divyield">divYield</a> : real,
    <a href="#fld-americanbaw.vol">vol</a> : real,
    <a href="#fld-americanbaw.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-americantree">americanTree</a> : {
    <a href="#fld-americantree.kind">kind</a> : Instrument.call_put,
    <a href="#fld-americantree.method">method</a> : tree_method,
    <a href="#fld-americantree.steps">steps</a> : int,
    <a href="#fld-americantree.richardson">richardson</a> : bool,
    <a href="#fld-americantree.spot">spot</a> : real,
    <a href="#fld-americantree.strike">strike</a> : real,
    <a href="#fld-americantree.rate">rate</a> : real,
    <a href="#fld-americantree.divyield">divYield</a> : real,
    <a href="#fld-americantree.vol">vol</a> : real,
    <a href="#fld-americantree.expiry">expiry</a> : real
  } -&gt; tree_result
  val <a href="#val-americangrid">americanGrid</a> : {
    <a href="#fld-americangrid.limits">limits</a> : FinanceLimits.t,
    <a href="#fld-americangrid.kind">kind</a> : Instrument.call_put,
    <a href="#fld-americangrid.spot">spot</a> : real,
    <a href="#fld-americangrid.strikes">strikes</a> : Tensor.f64,
    <a href="#fld-americangrid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-americangrid.rate">rate</a> : real,
    <a href="#fld-americangrid.divyield">divYield</a> : real,
    <a href="#fld-americangrid.vol">vol</a> : real
  } -&gt; Tensor.f64
  val <a href="#val-chooser">chooser</a> : {
    <a href="#fld-chooser.chooserkind">chooserKind</a> : chooser_kind,
    <a href="#fld-chooser.spot">spot</a> : real,
    <a href="#fld-chooser.choicetime">choiceTime</a> : real,
    <a href="#fld-chooser.rate">rate</a> : real,
    <a href="#fld-chooser.divyield">divYield</a> : real,
    <a href="#fld-chooser.vol">vol</a> : real
  } -&gt; real
  val <a href="#val-compound">compound</a> : {
    <a href="#fld-compound.compoundkind">compoundKind</a> : compound_kind,
    <a href="#fld-compound.spot">spot</a> : real,
    <a href="#fld-compound.strike1">strike1</a> : real,
    <a href="#fld-compound.strike2">strike2</a> : real,
    <a href="#fld-compound.expiry1">expiry1</a> : real,
    <a href="#fld-compound.expiry2">expiry2</a> : real,
    <a href="#fld-compound.rate">rate</a> : real,
    <a href="#fld-compound.divyield">divYield</a> : real,
    <a href="#fld-compound.vol">vol</a> : real
  } -&gt; real
  val <a href="#val-forwardstart">forwardStart</a> : {
    <a href="#fld-forwardstart.kind">kind</a> : Instrument.call_put,
    <a href="#fld-forwardstart.spot">spot</a> : real,
    <a href="#fld-forwardstart.strikeratio">strikeRatio</a> : real,
    <a href="#fld-forwardstart.starttime">startTime</a> : real,
    <a href="#fld-forwardstart.expiry">expiry</a> : real,
    <a href="#fld-forwardstart.rate">rate</a> : real,
    <a href="#fld-forwardstart.divyield">divYield</a> : real,
    <a href="#fld-forwardstart.vol">vol</a> : real
  } -&gt; greeks
  val <a href="#val-exchange">exchange</a> : {
    <a href="#fld-exchange.spot1">spot1</a> : real,
    <a href="#fld-exchange.spot2">spot2</a> : real,
    <a href="#fld-exchange.quantity1">quantity1</a> : real,
    <a href="#fld-exchange.quantity2">quantity2</a> : real,
    <a href="#fld-exchange.divyield1">divYield1</a> : real,
    <a href="#fld-exchange.divyield2">divYield2</a> : real,
    <a href="#fld-exchange.vol1">vol1</a> : real,
    <a href="#fld-exchange.vol2">vol2</a> : real,
    <a href="#fld-exchange.corr">corr</a> : real,
    <a href="#fld-exchange.expiry">expiry</a> : real
  } -&gt; exchange_greeks
  val <a href="#val-spread">spread</a> : {
    <a href="#fld-spread.kind">kind</a> : Instrument.call_put,
    <a href="#fld-spread.method">method</a> : spread_method,
    <a href="#fld-spread.spot1">spot1</a> : real,
    <a href="#fld-spread.spot2">spot2</a> : real,
    <a href="#fld-spread.strike">strike</a> : real,
    <a href="#fld-spread.rate">rate</a> : real,
    <a href="#fld-spread.divyield1">divYield1</a> : real,
    <a href="#fld-spread.divyield2">divYield2</a> : real,
    <a href="#fld-spread.vol1">vol1</a> : real,
    <a href="#fld-spread.vol2">vol2</a> : real,
    <a href="#fld-spread.corr">corr</a> : real,
    <a href="#fld-spread.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-quanto">quanto</a> : {
    <a href="#fld-quanto.kind">kind</a> : Instrument.call_put,
    <a href="#fld-quanto.spot">spot</a> : real,
    <a href="#fld-quanto.strike">strike</a> : real,
    <a href="#fld-quanto.fixedfxrate">fixedFxRate</a> : real,
    <a href="#fld-quanto.domrate">domRate</a> : real,
    <a href="#fld-quanto.forrate">forRate</a> : real,
    <a href="#fld-quanto.fordivyield">forDivYield</a> : real,
    <a href="#fld-quanto.assetvol">assetVol</a> : real,
    <a href="#fld-quanto.fxvol">fxVol</a> : real,
    <a href="#fld-quanto.fxcorr">fxCorr</a> : real,
    <a href="#fld-quanto.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-impliedvolblack">impliedVolBlack</a> : {
    <a href="#fld-impliedvolblack.kind">kind</a> : Instrument.call_put,
    <a href="#fld-impliedvolblack.forward">forward</a> : real,
    <a href="#fld-impliedvolblack.strike">strike</a> : real,
    <a href="#fld-impliedvolblack.discountfactor">discountFactor</a> : real,
    <a href="#fld-impliedvolblack.expiry">expiry</a> : real,
    <a href="#fld-impliedvolblack.targetprice">targetPrice</a> : real
  } -&gt; real
  val <a href="#val-impliedvolblackgrid">impliedVolBlackGrid</a> : {
    <a href="#fld-impliedvolblackgrid.limits">limits</a> : FinanceLimits.t,
    <a href="#fld-impliedvolblackgrid.kind">kind</a> : Instrument.call_put,
    <a href="#fld-impliedvolblackgrid.forwards">forwards</a> : Tensor.f64,
    <a href="#fld-impliedvolblackgrid.strikes">strikes</a> : Tensor.f64,
    <a href="#fld-impliedvolblackgrid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-impliedvolblackgrid.discountfactors">discountFactors</a> : Tensor.f64,
    <a href="#fld-impliedvolblackgrid.targetprices">targetPrices</a> : Tensor.f64
  } -&gt; Tensor.f64
  val <a href="#val-impliedvolnormal">impliedVolNormal</a> : {
    <a href="#fld-impliedvolnormal.kind">kind</a> : Instrument.call_put,
    <a href="#fld-impliedvolnormal.forward">forward</a> : real,
    <a href="#fld-impliedvolnormal.strike">strike</a> : real,
    <a href="#fld-impliedvolnormal.discountfactor">discountFactor</a> : real,
    <a href="#fld-impliedvolnormal.expiry">expiry</a> : real,
    <a href="#fld-impliedvolnormal.targetprice">targetPrice</a> : real
  } -&gt; real
  val <a href="#val-impliedvolnormalgrid">impliedVolNormalGrid</a> : {
    <a href="#fld-impliedvolnormalgrid.limits">limits</a> : FinanceLimits.t,
    <a href="#fld-impliedvolnormalgrid.kind">kind</a> : Instrument.call_put,
    <a href="#fld-impliedvolnormalgrid.forwards">forwards</a> : Tensor.f64,
    <a href="#fld-impliedvolnormalgrid.strikes">strikes</a> : Tensor.f64,
    <a href="#fld-impliedvolnormalgrid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-impliedvolnormalgrid.discountfactors">discountFactors</a> : Tensor.f64,
    <a href="#fld-impliedvolnormalgrid.targetprices">targetPrices</a> : Tensor.f64
  } -&gt; Tensor.f64
end
</pre>

## Option flavors and model parameter records

### <a name="type-barrier_kind"></a>`barrier_kind`

```sml
datatype barrier_kind =
    UpAndIn | UpAndOut | DownAndIn | DownAndOut
```

Barrier activation direction and knock-in / knock-out style.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-upandin"></a>`UpAndIn` |  |  |
| <a name="con-upandout"></a>`UpAndOut` |  |  |
| <a name="con-downandin"></a>`DownAndIn` |  |  |
| <a name="con-downandout"></a>`DownAndOut` |  |  |

### <a name="type-double_barrier_kind"></a>`double_barrier_kind`

```sml
datatype double_barrier_kind =
    DoubleKnockOut
  | DoubleKnockIn
```

Double-barrier knock-out or knock-in style.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-doubleknockout"></a>`DoubleKnockOut` |  | Knocks out if spot hits either `lowerBarrier` or `upperBarrier`. |
| <a name="con-doubleknockin"></a>`DoubleKnockIn` |  | Activates if spot hits either `lowerBarrier` or `upperBarrier`. |

### <a name="type-lookback_kind"></a>`lookback_kind`

```sml
datatype lookback_kind =
    FloatingStrike | FixedStrike
```

Lookback option strike convention.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-floatingstrike"></a>`FloatingStrike` |  |  |
| <a name="con-fixedstrike"></a>`FixedStrike` |  |  |

### <a name="type-digital_kind"></a>`digital_kind`

```sml
datatype digital_kind =
    CashOrNothing of real
  | AssetOrNothing
```

Digital (binary) option payoff convention.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cashornothing"></a>`CashOrNothing` | `real` | Fixed cash payout `Q` when finishing in-the-money. |
| <a name="con-assetornothing"></a>`AssetOrNothing` |  | Pays terminal asset price `S_T` when finishing in-the-money. |

### <a name="type-tree_method"></a>`tree_method`

```sml
datatype tree_method =
    CoxRossRubinstein
  | LeisenReimer
```

Binomial tree lattice construction method for American options.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-coxrossrubinstein"></a>`CoxRossRubinstein` |  | Standard Cox-Ross-Rubinstein (1979) symmetric multiplicative lattice. |
| <a name="con-leisenreimer"></a>`LeisenReimer` |  | Odd-step Leisen-Reimer (1996) Peizer-Pratt Method 2 centered lattice. |

### <a name="type-chooser_kind"></a>`chooser_kind`

```sml
datatype chooser_kind =
    SimpleChooser of {
      strike : real,
      expiry : real
    }
  | ComplexChooser of {
      callStrike : real,
      callExpiry : real,
      putStrike : real,
      putExpiry : real
    }
```

Simple or complex Rubinstein chooser option specification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-simplechooser"></a>`SimpleChooser` | `{ strike : real, expiry : real }` | Single strike `strike` and single maturity `expiry` for both call and put choices. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-simplechooser.strike"></a>`strike` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-simplechooser.expiry"></a>`expiry` | `real` |  |
| <a name="con-complexchooser"></a>`ComplexChooser` | `{ callStrike : real, callExpiry : real, putStrike : real, putExpiry : real }` | Distinct strike and maturity pairs for the call and put choices. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-complexchooser.callstrike"></a>`callStrike` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-complexchooser.callexpiry"></a>`callExpiry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-complexchooser.putstrike"></a>`putStrike` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-complexchooser.putexpiry"></a>`putExpiry` | `real` |  |

### <a name="type-compound_kind"></a>`compound_kind`

```sml
datatype compound_kind =
    CallOnCall
  | CallOnPut
  | PutOnCall
  | PutOnPut
```

Geske (1979) compound option payoff style (outer option on inner option).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-calloncall"></a>`CallOnCall` |  | Right to buy a European call at `expiry1` for `strike1`. |
| <a name="con-callonput"></a>`CallOnPut` |  | Right to buy a European put at `expiry1` for `strike1`. |
| <a name="con-putoncall"></a>`PutOnCall` |  | Right to sell a European call at `expiry1` for `strike1`. |
| <a name="con-putonput"></a>`PutOnPut` |  | Right to sell a European put at `expiry1` for `strike1`. |

### <a name="type-spread_method"></a>`spread_method`

```sml
datatype spread_method =
    Kirk
  | BjerksundStensland2014
```

Analytical two-asset spread option approximation formula.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kirk"></a>`Kirk` |  | Kirk (1995) shifted-lognormal spread approximation. |
| <a name="con-bjerksundstensland2014"></a>`BjerksundStensland2014` |  | Bjerksund-Stensland (2014) closed-form lower-bound spread formula. |

### <a name="type-greeks"></a>`greeks`

```sml
type greeks = {
  price : real,
  delta : real,
  gamma : real,
  vega : real,
  theta : real,
  rho : real,
  vanna : real,
  volga : real
}
```

Price plus first- and second-order analytical option Greeks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-greeks.price"></a>`price` | `real` |  |
| <a name="fld-greeks.delta"></a>`delta` | `real` |  |
| <a name="fld-greeks.gamma"></a>`gamma` | `real` |  |
| <a name="fld-greeks.vega"></a>`vega` | `real` |  |
| <a name="fld-greeks.theta"></a>`theta` | `real` |  |
| <a name="fld-greeks.rho"></a>`rho` | `real` |  |
| <a name="fld-greeks.vanna"></a>`vanna` | `real` |  |
| <a name="fld-greeks.volga"></a>`volga` | `real` |  |

### <a name="type-exchange_greeks"></a>`exchange_greeks`

```sml
type exchange_greeks = {
  price : real,
  delta1 : real,
  delta2 : real,
  gamma1 : real,
  gamma2 : real,
  crossGamma : real,
  vega1 : real,
  vega2 : real,
  theta : real
}
```

Multi-asset price and analytical Greeks for Margrabe exchange options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exchange_greeks.price"></a>`price` | `real` |  |
| <a name="fld-exchange_greeks.delta1"></a>`delta1` | `real` |  |
| <a name="fld-exchange_greeks.delta2"></a>`delta2` | `real` |  |
| <a name="fld-exchange_greeks.gamma1"></a>`gamma1` | `real` |  |
| <a name="fld-exchange_greeks.gamma2"></a>`gamma2` | `real` |  |
| <a name="fld-exchange_greeks.crossgamma"></a>`crossGamma` | `real` |  |
| <a name="fld-exchange_greeks.vega1"></a>`vega1` | `real` |  |
| <a name="fld-exchange_greeks.vega2"></a>`vega2` | `real` |  |
| <a name="fld-exchange_greeks.theta"></a>`theta` | `real` |  |

### <a name="type-tree_result"></a>`tree_result`

```sml
type tree_result = {
  price : real,
  delta : real,
  gamma : real,
  theta : real
}
```

Binomial tree price and lattice-derived Greeks (`delta`, `gamma`, `theta`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tree_result.price"></a>`price` | `real` |  |
| <a name="fld-tree_result.delta"></a>`delta` | `real` |  |
| <a name="fld-tree_result.gamma"></a>`gamma` | `real` |  |
| <a name="fld-tree_result.theta"></a>`theta` | `real` |  |

### <a name="type-curran_result"></a>`curran_result`

```sml
type curran_result = {
  price : real,
  lowerBound : real,
  upperBound : real
}
```

Curran (1994) geometric-conditioning arithmetic Asian price and analytical bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-curran_result.price"></a>`price` | `real` |  |
| <a name="fld-curran_result.lowerbound"></a>`lowerBound` | `real` |  |
| <a name="fld-curran_result.upperbound"></a>`upperBound` | `real` |  |

### <a name="type-heston_params"></a>`heston_params`

```sml
type heston_params = {
  v0 : real,
  kappa : real,
  theta : real,
  xi : real,
  rho : real
}
```

Heston (1993) stochastic-volatility model parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heston_params.v0"></a>`v0` | `real` |  |
| <a name="fld-heston_params.kappa"></a>`kappa` | `real` |  |
| <a name="fld-heston_params.theta"></a>`theta` | `real` |  |
| <a name="fld-heston_params.xi"></a>`xi` | `real` |  |
| <a name="fld-heston_params.rho"></a>`rho` | `real` |  |

### <a name="type-heston_segment"></a>`heston_segment`

```sml
type heston_segment = {
  endTime : real,
  kappa : real,
  theta : real,
  xi : real,
  rho : real
}
```

Piecewise-constant Heston term-structure segment ending at `endTime`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heston_segment.endtime"></a>`endTime` | `real` |  |
| <a name="fld-heston_segment.kappa"></a>`kappa` | `real` |  |
| <a name="fld-heston_segment.theta"></a>`theta` | `real` |  |
| <a name="fld-heston_segment.xi"></a>`xi` | `real` |  |
| <a name="fld-heston_segment.rho"></a>`rho` | `real` |  |

### <a name="type-heston_quote"></a>`heston_quote`

```sml
type heston_quote = {
  kind : Instrument.call_put,
  strike : real,
  expiry : real,
  marketPrice : real,
  weight : real
}
```

Single market option price quote used in Heston surface calibration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heston_quote.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-heston_quote.strike"></a>`strike` | `real` |  |
| <a name="fld-heston_quote.expiry"></a>`expiry` | `real` |  |
| <a name="fld-heston_quote.marketprice"></a>`marketPrice` | `real` |  |
| <a name="fld-heston_quote.weight"></a>`weight` | `real` |  |

### <a name="type-heston_calibration_result"></a>`heston_calibration_result`

```sml
type heston_calibration_result = {
  params : heston_params,
  rmse : real,
  maxAbsError : real,
  iterations : int,
  converged : bool
}
```

Calibrated Heston parameters and fit diagnostics returned by [`hestonCalibrate`](#val-hestoncalibrate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heston_calibration_result.params"></a>`params` | `heston_params` |  |
| <a name="fld-heston_calibration_result.rmse"></a>`rmse` | `real` |  |
| <a name="fld-heston_calibration_result.maxabserror"></a>`maxAbsError` | `real` |  |
| <a name="fld-heston_calibration_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-heston_calibration_result.converged"></a>`converged` | `bool` |  |

### <a name="type-merton_jump_params"></a>`merton_jump_params`

```sml
type merton_jump_params = {
  vol : real,
  lambda : real,
  jumpMean : real,
  jumpVol : real
}
```

Merton (1976) lognormal jump-diffusion parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-merton_jump_params.vol"></a>`vol` | `real` |  |
| <a name="fld-merton_jump_params.lambda"></a>`lambda` | `real` |  |
| <a name="fld-merton_jump_params.jumpmean"></a>`jumpMean` | `real` |  |
| <a name="fld-merton_jump_params.jumpvol"></a>`jumpVol` | `real` |  |

### <a name="type-bates_params"></a>`bates_params`

```sml
type bates_params = {
  v0 : real,
  kappa : real,
  theta : real,
  xi : real,
  rho : real,
  lambda : real,
  jumpMean : real,
  jumpVol : real
}
```

Bates (1996) Heston stochastic-volatility plus lognormal jump-diffusion parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bates_params.v0"></a>`v0` | `real` |  |
| <a name="fld-bates_params.kappa"></a>`kappa` | `real` |  |
| <a name="fld-bates_params.theta"></a>`theta` | `real` |  |
| <a name="fld-bates_params.xi"></a>`xi` | `real` |  |
| <a name="fld-bates_params.rho"></a>`rho` | `real` |  |
| <a name="fld-bates_params.lambda"></a>`lambda` | `real` |  |
| <a name="fld-bates_params.jumpmean"></a>`jumpMean` | `real` |  |
| <a name="fld-bates_params.jumpvol"></a>`jumpVol` | `real` |  |

## Vanilla, Heston &amp; Jump-Diffusion (\`s30aa\`..\`s30nc\`)

### <a name="val-blackscholes"></a>`blackScholes`

```sml
val blackScholes : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`blackScholes spec` computes exact Black-Scholes-Merton price and analytical Greeks.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `spot <= 0`, `strike <= 0`, `vol <= 0`, or `expiry < 0`.

**Equivalents** NAG `s30aa`, `s30ab` (`nag_opt_bsm_price`, `nag_opt_bsm_greeks`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blackscholes.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-blackscholes.spot"></a>`spot` | `real` |  |
| <a name="fld-blackscholes.strike"></a>`strike` | `real` |  |
| <a name="fld-blackscholes.rate"></a>`rate` | `real` |  |
| <a name="fld-blackscholes.divyield"></a>`divYield` | `real` |  |
| <a name="fld-blackscholes.vol"></a>`vol` | `real` |  |
| <a name="fld-blackscholes.expiry"></a>`expiry` | `real` |  |

### <a name="val-blackscholesgrid"></a>`blackScholesGrid`

```sml
val blackScholesGrid : {
  limits : FinanceLimits.t,
  kind : Instrument.call_put,
  spot : real,
  strikes : Tensor.f64,
  expiries : Tensor.f64,
  rate : real,
  divYield : real,
  vol : real
} -> Tensor.f64
```

`blackScholesGrid spec` evaluates Black-Scholes prices across 1D [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) strike and expiry grids (`[nStrikes, nExpiries]`).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid shapes, non-positive inputs, or [`FinanceLimits.t`](../sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** NAG `s30aa` (`nag_opt_bsm_price` vectorized strike-maturity grid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blackscholesgrid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-blackscholesgrid.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-blackscholesgrid.spot"></a>`spot` | `real` |  |
| <a name="fld-blackscholesgrid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-blackscholesgrid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-blackscholesgrid.rate"></a>`rate` | `real` |  |
| <a name="fld-blackscholesgrid.divyield"></a>`divYield` | `real` |  |
| <a name="fld-blackscholesgrid.vol"></a>`vol` | `real` |  |

### <a name="val-heston"></a>`heston`

```sml
val heston : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  expiry : real,
  params : heston_params
} -> greeks
```

`heston spec` computes Heston stochastic-volatility European price and analytical Greeks via Little-Trap Fourier integration.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters or non-convergence.

**Equivalents** NAG `s30na`, `s30nb` (`nag_opt_heston_price`, `nag_opt_heston_greeks`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heston.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-heston.spot"></a>`spot` | `real` |  |
| <a name="fld-heston.strike"></a>`strike` | `real` |  |
| <a name="fld-heston.rate"></a>`rate` | `real` |  |
| <a name="fld-heston.divyield"></a>`divYield` | `real` |  |
| <a name="fld-heston.expiry"></a>`expiry` | `real` |  |
| <a name="fld-heston.params"></a>`params` | `heston_params` |  |

### <a name="val-hestongrid"></a>`hestonGrid`

```sml
val hestonGrid : {
  limits : FinanceLimits.t,
  kind : Instrument.call_put,
  spot : real,
  strikes : Tensor.f64,
  expiries : Tensor.f64,
  rate : real,
  divYield : real,
  params : heston_params
} -> Tensor.f64
```

`hestonGrid spec` evaluates Heston prices across 1D [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) strike and expiry grids (`[nStrikes, nExpiries]`).

Shares characteristic-function evaluations across strikes per expiry for high throughput.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid shapes, invalid parameters, or [`FinanceLimits.t`](../sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** NAG `s30na` (`nag_opt_heston_price` vectorized strike-maturity grid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hestongrid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-hestongrid.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-hestongrid.spot"></a>`spot` | `real` |  |
| <a name="fld-hestongrid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-hestongrid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-hestongrid.rate"></a>`rate` | `real` |  |
| <a name="fld-hestongrid.divyield"></a>`divYield` | `real` |  |
| <a name="fld-hestongrid.params"></a>`params` | `heston_params` |  |

### <a name="val-hestontermstructure"></a>`hestonTermStructure`

```sml
val hestonTermStructure : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  expiry : real,
  v0 : real,
  segments : heston_segment vector
} -> greeks
```

`hestonTermStructure spec` computes Mikhailov-Nogel piecewise-constant term-structure Heston price and analytical Greeks.

Segments must have strictly increasing positive `endTime`; the last segment extends flat beyond its `endTime`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on empty or unordered `segments` or invalid Heston parameters.

**Equivalents** NAG `s30nc` (`nag_opt_heston_term_price`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hestontermstructure.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-hestontermstructure.spot"></a>`spot` | `real` |  |
| <a name="fld-hestontermstructure.strike"></a>`strike` | `real` |  |
| <a name="fld-hestontermstructure.rate"></a>`rate` | `real` |  |
| <a name="fld-hestontermstructure.divyield"></a>`divYield` | `real` |  |
| <a name="fld-hestontermstructure.expiry"></a>`expiry` | `real` |  |
| <a name="fld-hestontermstructure.v0"></a>`v0` | `real` |  |
| <a name="fld-hestontermstructure.segments"></a>`segments` | `heston_segment vector` |  |

### <a name="val-hestoncalibrate"></a>`hestonCalibrate`

```sml
val hestonCalibrate : {
  spot : real,
  rate : real,
  divYield : real,
  quotes : heston_quote vector,
  initial : heston_params option,
  maxIter : int,
  tol : real
} -> heston_calibration_result
```

`hestonCalibrate spec` calibrates Heston parameters `(v0, kappa, theta, xi, rho)` to market option quotes via [`Optimize.lbfgsB`](../../math/float/sig/OPTIMIZE.md#val-lbfgsb) and Levenberg-Marquardt.

Minimizes weighted squared pricing residuals subject to strict Heston domain box bounds.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on empty quotes, invalid market inputs, or non-positive tolerances/iterations.

**Equivalents** QuantLib `HestonModel` calibration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hestoncalibrate.spot"></a>`spot` | `real` |  |
| <a name="fld-hestoncalibrate.rate"></a>`rate` | `real` |  |
| <a name="fld-hestoncalibrate.divyield"></a>`divYield` | `real` |  |
| <a name="fld-hestoncalibrate.quotes"></a>`quotes` | `heston_quote vector` |  |
| <a name="fld-hestoncalibrate.initial"></a>`initial` | `heston_params option` |  |
| <a name="fld-hestoncalibrate.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-hestoncalibrate.tol"></a>`tol` | `real` |  |

### <a name="val-mertonjump"></a>`mertonJump`

```sml
val mertonJump : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  expiry : real,
  params : merton_jump_params
} -> greeks
```

`mertonJump spec` evaluates the Merton (1976) jump-diffusion European price and Greeks via truncated Poisson series.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG `s30ja`, `s30jb` (`nag_opt_jumpdiff_price`, `nag_opt_jumpdiff_greeks`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mertonjump.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-mertonjump.spot"></a>`spot` | `real` |  |
| <a name="fld-mertonjump.strike"></a>`strike` | `real` |  |
| <a name="fld-mertonjump.rate"></a>`rate` | `real` |  |
| <a name="fld-mertonjump.divyield"></a>`divYield` | `real` |  |
| <a name="fld-mertonjump.expiry"></a>`expiry` | `real` |  |
| <a name="fld-mertonjump.params"></a>`params` | `merton_jump_params` |  |

### <a name="val-bates"></a>`bates`

```sml
val bates : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  expiry : real,
  params : bates_params
} -> greeks
```

`bates spec` evaluates the Bates (1996) jump-stochastic-volatility European price and analytical Greeks via Lewis Fourier integration.

Reduces cleanly to [`heston`](#val-heston) as `lambda -> 0` and to [`mertonJump`](#val-mertonjump) as `xi -> 0` with `v0 = theta`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** Bates (1996); QuantLib `BatesEngine`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bates.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-bates.spot"></a>`spot` | `real` |  |
| <a name="fld-bates.strike"></a>`strike` | `real` |  |
| <a name="fld-bates.rate"></a>`rate` | `real` |  |
| <a name="fld-bates.divyield"></a>`divYield` | `real` |  |
| <a name="fld-bates.expiry"></a>`expiry` | `real` |  |
| <a name="fld-bates.params"></a>`params` | `bates_params` |  |

## Path-Dependent, Exotic &amp; American Approximations (\`s30ba\`..\`s30sc\`)

### <a name="val-barrier"></a>`barrier`

```sml
val barrier : {
  kind : Instrument.call_put,
  barrierKind : barrier_kind,
  spot : real,
  strike : real,
  barrierLevel : real,
  rebate : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`barrier spec` computes closed-form Reiner-Rubinstein single-barrier option price and Greeks with optional cash rebate.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid spot, strike, barrier, or volatility.

**Equivalents** NAG `s30fa`, `s30fb` (`nag_opt_barrier_price`, `nag_opt_barrier_greeks`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-barrier.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-barrier.barrierkind"></a>`barrierKind` | `barrier_kind` |  |
| <a name="fld-barrier.spot"></a>`spot` | `real` |  |
| <a name="fld-barrier.strike"></a>`strike` | `real` |  |
| <a name="fld-barrier.barrierlevel"></a>`barrierLevel` | `real` |  |
| <a name="fld-barrier.rebate"></a>`rebate` | `real` |  |
| <a name="fld-barrier.rate"></a>`rate` | `real` |  |
| <a name="fld-barrier.divyield"></a>`divYield` | `real` |  |
| <a name="fld-barrier.vol"></a>`vol` | `real` |  |
| <a name="fld-barrier.expiry"></a>`expiry` | `real` |  |

### <a name="val-barrierdiscrete"></a>`barrierDiscrete`

```sml
val barrierDiscrete : {
  kind : Instrument.call_put,
  barrierKind : barrier_kind,
  spot : real,
  strike : real,
  barrierLevel : real,
  rebate : real,
  monitoringSteps : int,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`barrierDiscrete spec` computes Broadie-Glasserman-Kou (1997) discrete-monitoring adjusted single-barrier price and Greeks.

Shifts upper barriers up and lower barriers down by `exp(+-beta * vol * sqrt(expiry / monitoringSteps))`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters or `monitoringSteps <= 0`.

**Equivalents** QuantLib `AnalyticBarrierEngine` (BGK discrete adjustment); Haug Sec. 4.17.6.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-barrierdiscrete.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-barrierdiscrete.barrierkind"></a>`barrierKind` | `barrier_kind` |  |
| <a name="fld-barrierdiscrete.spot"></a>`spot` | `real` |  |
| <a name="fld-barrierdiscrete.strike"></a>`strike` | `real` |  |
| <a name="fld-barrierdiscrete.barrierlevel"></a>`barrierLevel` | `real` |  |
| <a name="fld-barrierdiscrete.rebate"></a>`rebate` | `real` |  |
| <a name="fld-barrierdiscrete.monitoringsteps"></a>`monitoringSteps` | `int` |  |
| <a name="fld-barrierdiscrete.rate"></a>`rate` | `real` |  |
| <a name="fld-barrierdiscrete.divyield"></a>`divYield` | `real` |  |
| <a name="fld-barrierdiscrete.vol"></a>`vol` | `real` |  |
| <a name="fld-barrierdiscrete.expiry"></a>`expiry` | `real` |  |

### <a name="val-barriergrid"></a>`barrierGrid`

```sml
val barrierGrid : {
  limits : FinanceLimits.t,
  kind : Instrument.call_put,
  barrierKind : barrier_kind,
  spot : real,
  strikes : Tensor.f64,
  expiries : Tensor.f64,
  barrierLevel : real,
  rebate : real,
  rate : real,
  divYield : real,
  vol : real
} -> Tensor.f64
```

`barrierGrid spec` evaluates Reiner-Rubinstein single-barrier prices across 1D strike and expiry grids (`[nStrikes, nExpiries]`).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid shapes, invalid parameters, or [`FinanceLimits.t`](../sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** NAG `s30fa` (`nag_opt_barrier_price` vectorized grid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-barriergrid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-barriergrid.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-barriergrid.barrierkind"></a>`barrierKind` | `barrier_kind` |  |
| <a name="fld-barriergrid.spot"></a>`spot` | `real` |  |
| <a name="fld-barriergrid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-barriergrid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-barriergrid.barrierlevel"></a>`barrierLevel` | `real` |  |
| <a name="fld-barriergrid.rebate"></a>`rebate` | `real` |  |
| <a name="fld-barriergrid.rate"></a>`rate` | `real` |  |
| <a name="fld-barriergrid.divyield"></a>`divYield` | `real` |  |
| <a name="fld-barriergrid.vol"></a>`vol` | `real` |  |

### <a name="val-doublebarrier"></a>`doubleBarrier`

```sml
val doubleBarrier : {
  kind : Instrument.call_put,
  doubleBarrierKind : double_barrier_kind,
  spot : real,
  strike : real,
  lowerBarrier : real,
  upperBarrier : real,
  rebate : real,
  monitoringSteps : int option,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`doubleBarrier spec` computes Ikeda-Kunitomo (1992) double-barrier price and Greeks with optional BGK discrete monitoring.

Switches automatically to the spectral sine eigenfunction expansion on narrow corridors to prevent image-series cancellation. Rebate is paid at expiry.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `lowerBarrier >= upperBarrier`, `monitoringSteps <= 0`, or inputs are invalid.

**Equivalents** QuantLib `AnalyticDoubleBarrierEngine`; Ikeda-Kunitomo (1992).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-doublebarrier.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-doublebarrier.doublebarrierkind"></a>`doubleBarrierKind` | `double_barrier_kind` |  |
| <a name="fld-doublebarrier.spot"></a>`spot` | `real` |  |
| <a name="fld-doublebarrier.strike"></a>`strike` | `real` |  |
| <a name="fld-doublebarrier.lowerbarrier"></a>`lowerBarrier` | `real` |  |
| <a name="fld-doublebarrier.upperbarrier"></a>`upperBarrier` | `real` |  |
| <a name="fld-doublebarrier.rebate"></a>`rebate` | `real` |  |
| <a name="fld-doublebarrier.monitoringsteps"></a>`monitoringSteps` | `int option` |  |
| <a name="fld-doublebarrier.rate"></a>`rate` | `real` |  |
| <a name="fld-doublebarrier.divyield"></a>`divYield` | `real` |  |
| <a name="fld-doublebarrier.vol"></a>`vol` | `real` |  |
| <a name="fld-doublebarrier.expiry"></a>`expiry` | `real` |  |

### <a name="val-asiangeometric"></a>`asianGeometric`

```sml
val asianGeometric : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`asianGeometric spec` computes exact continuous geometric-average Asian option price and Greeks (Kemna-Vorst).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG `s30sa`, `s30sb` (`nag_opt_asian_geom_price`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asiangeometric.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-asiangeometric.spot"></a>`spot` | `real` |  |
| <a name="fld-asiangeometric.strike"></a>`strike` | `real` |  |
| <a name="fld-asiangeometric.rate"></a>`rate` | `real` |  |
| <a name="fld-asiangeometric.divyield"></a>`divYield` | `real` |  |
| <a name="fld-asiangeometric.vol"></a>`vol` | `real` |  |
| <a name="fld-asiangeometric.expiry"></a>`expiry` | `real` |  |

### <a name="val-asianarithmetic"></a>`asianArithmetic`

```sml
val asianArithmetic : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`asianArithmetic spec` computes analytical Turnbull-Wakeman / Levy / Curran arithmetic-average Asian option price.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asianarithmetic.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-asianarithmetic.spot"></a>`spot` | `real` |  |
| <a name="fld-asianarithmetic.strike"></a>`strike` | `real` |  |
| <a name="fld-asianarithmetic.rate"></a>`rate` | `real` |  |
| <a name="fld-asianarithmetic.divyield"></a>`divYield` | `real` |  |
| <a name="fld-asianarithmetic.vol"></a>`vol` | `real` |  |
| <a name="fld-asianarithmetic.expiry"></a>`expiry` | `real` |  |

### <a name="val-asianarithmeticcurran"></a>`asianArithmeticCurran`

```sml
val asianArithmeticCurran : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> curran_result
```

`asianArithmeticCurran spec` computes Curran (1994) geometric-conditioning arithmetic Asian price with Rogers-Shi lower and upper bounds.

Provides much tighter accuracy than lognormal moment-matching ([`asianArithmetic`](#val-asianarithmetic)) while preserving exact put-call parity.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** QuantLib `TurnbullWakemanAsianEngine` / `Curran` conditioning bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asianarithmeticcurran.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-asianarithmeticcurran.spot"></a>`spot` | `real` |  |
| <a name="fld-asianarithmeticcurran.strike"></a>`strike` | `real` |  |
| <a name="fld-asianarithmeticcurran.rate"></a>`rate` | `real` |  |
| <a name="fld-asianarithmeticcurran.divyield"></a>`divYield` | `real` |  |
| <a name="fld-asianarithmeticcurran.vol"></a>`vol` | `real` |  |
| <a name="fld-asianarithmeticcurran.expiry"></a>`expiry` | `real` |  |

### <a name="val-lookback"></a>`lookback`

```sml
val lookback : {
  kind : Instrument.call_put,
  lookbackKind : lookback_kind,
  spot : real,
  strike : real,
  extremum : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`lookback spec` computes closed-form Conze-Viswanathan floating- or fixed-strike lookback option price and Greeks.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid spot, extremum, strike, or volatility.

**Equivalents** NAG `s30ba`, `s30bb` (`nag_opt_lookback_fl_price`, `nag_opt_lookback_fx_price`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lookback.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-lookback.lookbackkind"></a>`lookbackKind` | `lookback_kind` |  |
| <a name="fld-lookback.spot"></a>`spot` | `real` |  |
| <a name="fld-lookback.strike"></a>`strike` | `real` |  |
| <a name="fld-lookback.extremum"></a>`extremum` | `real` |  |
| <a name="fld-lookback.rate"></a>`rate` | `real` |  |
| <a name="fld-lookback.divyield"></a>`divYield` | `real` |  |
| <a name="fld-lookback.vol"></a>`vol` | `real` |  |
| <a name="fld-lookback.expiry"></a>`expiry` | `real` |  |

### <a name="val-lookbackgrid"></a>`lookbackGrid`

```sml
val lookbackGrid : {
  limits : FinanceLimits.t,
  kind : Instrument.call_put,
  lookbackKind : lookback_kind,
  spot : real,
  strikes : Tensor.f64,
  expiries : Tensor.f64,
  extremum : real,
  rate : real,
  divYield : real,
  vol : real
} -> Tensor.f64
```

`lookbackGrid spec` evaluates lookback prices across 1D strike and expiry grids (`[nStrikes, nExpiries]`).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid shapes, invalid parameters, or [`FinanceLimits.t`](../sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** NAG `s30ba`, `s30bc` vectorized strike-maturity grids.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lookbackgrid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-lookbackgrid.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-lookbackgrid.lookbackkind"></a>`lookbackKind` | `lookback_kind` |  |
| <a name="fld-lookbackgrid.spot"></a>`spot` | `real` |  |
| <a name="fld-lookbackgrid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-lookbackgrid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-lookbackgrid.extremum"></a>`extremum` | `real` |  |
| <a name="fld-lookbackgrid.rate"></a>`rate` | `real` |  |
| <a name="fld-lookbackgrid.divyield"></a>`divYield` | `real` |  |
| <a name="fld-lookbackgrid.vol"></a>`vol` | `real` |  |

### <a name="val-digital"></a>`digital`

```sml
val digital : {
  kind : Instrument.call_put,
  digitalKind : digital_kind,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`digital spec` computes exact cash-or-nothing or asset-or-nothing European binary option price and Greeks.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG `s30ca`, `s30cb` (`nag_opt_binary_cash_price`, `nag_opt_binary_asset_price`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-digital.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-digital.digitalkind"></a>`digitalKind` | `digital_kind` |  |
| <a name="fld-digital.spot"></a>`spot` | `real` |  |
| <a name="fld-digital.strike"></a>`strike` | `real` |  |
| <a name="fld-digital.rate"></a>`rate` | `real` |  |
| <a name="fld-digital.divyield"></a>`divYield` | `real` |  |
| <a name="fld-digital.vol"></a>`vol` | `real` |  |
| <a name="fld-digital.expiry"></a>`expiry` | `real` |  |

### <a name="val-gap"></a>`gap`

```sml
val gap : {
  kind : Instrument.call_put,
  spot : real,
  payoffStrike : real,
  triggerStrike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`gap spec` computes exact Reiner-Rubinstein European gap option price and analytical Greeks.

Pays `S_T - payoffStrike` when `S_T > triggerStrike` (Call) or `payoffStrike - S_T` when `S_T < triggerStrike` (Put).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** Haug Sec. 4.2.1; NAG `S30` digital/gap family.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gap.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-gap.spot"></a>`spot` | `real` |  |
| <a name="fld-gap.payoffstrike"></a>`payoffStrike` | `real` |  |
| <a name="fld-gap.triggerstrike"></a>`triggerStrike` | `real` |  |
| <a name="fld-gap.rate"></a>`rate` | `real` |  |
| <a name="fld-gap.divyield"></a>`divYield` | `real` |  |
| <a name="fld-gap.vol"></a>`vol` | `real` |  |
| <a name="fld-gap.expiry"></a>`expiry` | `real` |  |

### <a name="val-supershare"></a>`supershare`

```sml
val supershare : {
  spot : real,
  lowerStrike : real,
  upperStrike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`supershare spec` computes exact Hakansson (1976) supershare option price and analytical Greeks.

Pays `S_T / lowerStrike` if `lowerStrike <= S_T < upperStrike`, and zero otherwise.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `lowerStrike >= upperStrike` or inputs are invalid.

**Equivalents** QuantLib `SupersharePayoff`; Hakansson (1976).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-supershare.spot"></a>`spot` | `real` |  |
| <a name="fld-supershare.lowerstrike"></a>`lowerStrike` | `real` |  |
| <a name="fld-supershare.upperstrike"></a>`upperStrike` | `real` |  |
| <a name="fld-supershare.rate"></a>`rate` | `real` |  |
| <a name="fld-supershare.divyield"></a>`divYield` | `real` |  |
| <a name="fld-supershare.vol"></a>`vol` | `real` |  |
| <a name="fld-supershare.expiry"></a>`expiry` | `real` |  |

### <a name="val-americanbjerksundstensland"></a>`americanBjerksundStensland`

```sml
val americanBjerksundStensland : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`americanBjerksundStensland spec` computes the Bjerksund-Stensland (2002) closed-form American option approximation and Greeks.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG `s30qc`, `s30qd` (`nag_opt_amer_bs_price`, `nag_opt_amer_bs_greeks`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-americanbjerksundstensland.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-americanbjerksundstensland.spot"></a>`spot` | `real` |  |
| <a name="fld-americanbjerksundstensland.strike"></a>`strike` | `real` |  |
| <a name="fld-americanbjerksundstensland.rate"></a>`rate` | `real` |  |
| <a name="fld-americanbjerksundstensland.divyield"></a>`divYield` | `real` |  |
| <a name="fld-americanbjerksundstensland.vol"></a>`vol` | `real` |  |
| <a name="fld-americanbjerksundstensland.expiry"></a>`expiry` | `real` |  |

### <a name="val-americanbaw"></a>`americanBaw`

```sml
val americanBaw : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`americanBaw spec` computes the Barone-Adesi-Whaley (1987) quadratic American option approximation and analytical Greeks.

Solves the smooth-pasting critical spot equation and applies implicit differentiation for all seven Greeks.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** QuantLib `BaroneAdesiWhaleyApproximationEngine`; Haug Sec. 3.2.1.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-americanbaw.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-americanbaw.spot"></a>`spot` | `real` |  |
| <a name="fld-americanbaw.strike"></a>`strike` | `real` |  |
| <a name="fld-americanbaw.rate"></a>`rate` | `real` |  |
| <a name="fld-americanbaw.divyield"></a>`divYield` | `real` |  |
| <a name="fld-americanbaw.vol"></a>`vol` | `real` |  |
| <a name="fld-americanbaw.expiry"></a>`expiry` | `real` |  |

### <a name="val-americantree"></a>`americanTree`

```sml
val americanTree : {
  kind : Instrument.call_put,
  method : tree_method,
  steps : int,
  richardson : bool,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> tree_result
```

`americanTree spec` prices an American option on a Cox-Ross-Rubinstein or odd-step Leisen-Reimer binomial tree.

Optionally applies Richardson extrapolation and extracts `delta`, `gamma`, and drift-adjusted `theta` in O(steps) memory.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `steps < 2`, `steps > 10000`, or market inputs are invalid.

**Equivalents** QuantLib `BinomialVanillaEngine` ([`CoxRossRubinstein`](#con-coxrossrubinstein), [`LeisenReimer`](#con-leisenreimer)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-americantree.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-americantree.method"></a>`method` | `tree_method` |  |
| <a name="fld-americantree.steps"></a>`steps` | `int` |  |
| <a name="fld-americantree.richardson"></a>`richardson` | `bool` |  |
| <a name="fld-americantree.spot"></a>`spot` | `real` |  |
| <a name="fld-americantree.strike"></a>`strike` | `real` |  |
| <a name="fld-americantree.rate"></a>`rate` | `real` |  |
| <a name="fld-americantree.divyield"></a>`divYield` | `real` |  |
| <a name="fld-americantree.vol"></a>`vol` | `real` |  |
| <a name="fld-americantree.expiry"></a>`expiry` | `real` |  |

### <a name="val-americangrid"></a>`americanGrid`

```sml
val americanGrid : {
  limits : FinanceLimits.t,
  kind : Instrument.call_put,
  spot : real,
  strikes : Tensor.f64,
  expiries : Tensor.f64,
  rate : real,
  divYield : real,
  vol : real
} -> Tensor.f64
```

`americanGrid spec` evaluates Bjerksund-Stensland (2002) American option prices across 1D strike and expiry grids (`[nStrikes, nExpiries]`).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid shapes, invalid parameters, or [`FinanceLimits.t`](../sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** NAG `s30qc` (`nag_opt_amer_bs_price` vectorized grid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-americangrid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-americangrid.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-americangrid.spot"></a>`spot` | `real` |  |
| <a name="fld-americangrid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-americangrid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-americangrid.rate"></a>`rate` | `real` |  |
| <a name="fld-americangrid.divyield"></a>`divYield` | `real` |  |
| <a name="fld-americangrid.vol"></a>`vol` | `real` |  |

## Exotics &amp; Multi-Asset Analytical Formulas

### <a name="val-chooser"></a>`chooser`

```sml
val chooser : {
  chooserKind : chooser_kind,
  spot : real,
  choiceTime : real,
  rate : real,
  divYield : real,
  vol : real
} -> real
```

`chooser spec` computes exact Rubinstein (1991) simple or complex chooser option price via bivariate normal CDF.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `choiceTime` is not strictly between `0` and the underlying expiry, or inputs are invalid.

**Equivalents** QuantLib `AnalyticSimpleChooserEngine`, `AnalyticComplexChooserEngine`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chooser.chooserkind"></a>`chooserKind` | `chooser_kind` |  |
| <a name="fld-chooser.spot"></a>`spot` | `real` |  |
| <a name="fld-chooser.choicetime"></a>`choiceTime` | `real` |  |
| <a name="fld-chooser.rate"></a>`rate` | `real` |  |
| <a name="fld-chooser.divyield"></a>`divYield` | `real` |  |
| <a name="fld-chooser.vol"></a>`vol` | `real` |  |

### <a name="val-compound"></a>`compound`

```sml
val compound : {
  compoundKind : compound_kind,
  spot : real,
  strike1 : real,
  strike2 : real,
  expiry1 : real,
  expiry2 : real,
  rate : real,
  divYield : real,
  vol : real
} -> real
```

`compound spec` computes exact Geske (1979) compound option price (call/put on call/put) via bivariate normal CDF.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `expiry1 <= 0`, `expiry2 <= expiry1`, or inputs are invalid.

**Equivalents** QuantLib `AnalyticCompoundOptionEngine`; Geske (1979).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compound.compoundkind"></a>`compoundKind` | `compound_kind` |  |
| <a name="fld-compound.spot"></a>`spot` | `real` |  |
| <a name="fld-compound.strike1"></a>`strike1` | `real` |  |
| <a name="fld-compound.strike2"></a>`strike2` | `real` |  |
| <a name="fld-compound.expiry1"></a>`expiry1` | `real` |  |
| <a name="fld-compound.expiry2"></a>`expiry2` | `real` |  |
| <a name="fld-compound.rate"></a>`rate` | `real` |  |
| <a name="fld-compound.divyield"></a>`divYield` | `real` |  |
| <a name="fld-compound.vol"></a>`vol` | `real` |  |

### <a name="val-forwardstart"></a>`forwardStart`

```sml
val forwardStart : {
  kind : Instrument.call_put,
  spot : real,
  strikeRatio : real,
  startTime : real,
  expiry : real,
  rate : real,
  divYield : real,
  vol : real
} -> greeks
```

`forwardStart spec` computes exact Rubinstein (1991) forward-start option price and analytical Greeks.

Strike is set at `startTime` to `strikeRatio * S(startTime)` for an option expiring at `expiry > startTime`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `startTime < 0`, `expiry < startTime`, `strikeRatio <= 0`, or inputs are invalid.

**Equivalents** QuantLib `ForwardVanillaEngine`; Rubinstein (1991).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forwardstart.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-forwardstart.spot"></a>`spot` | `real` |  |
| <a name="fld-forwardstart.strikeratio"></a>`strikeRatio` | `real` |  |
| <a name="fld-forwardstart.starttime"></a>`startTime` | `real` |  |
| <a name="fld-forwardstart.expiry"></a>`expiry` | `real` |  |
| <a name="fld-forwardstart.rate"></a>`rate` | `real` |  |
| <a name="fld-forwardstart.divyield"></a>`divYield` | `real` |  |
| <a name="fld-forwardstart.vol"></a>`vol` | `real` |  |

### <a name="val-exchange"></a>`exchange`

```sml
val exchange : {
  spot1 : real,
  spot2 : real,
  quantity1 : real,
  quantity2 : real,
  divYield1 : real,
  divYield2 : real,
  vol1 : real,
  vol2 : real,
  corr : real,
  expiry : real
} -> exchange_greeks
```

`exchange spec` computes exact Margrabe (1978) option-to-exchange price and multi-asset analytical Greeks.

Pays `max(quantity1 * S_1(T) - quantity2 * S_2(T), 0)` at maturity, independent of the risk-free rate.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `|corr| > 1` or spots, quantities, vols, or expiry are invalid.

**Equivalents** QuantLib `MargrabeOption`; Margrabe (1978).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exchange.spot1"></a>`spot1` | `real` |  |
| <a name="fld-exchange.spot2"></a>`spot2` | `real` |  |
| <a name="fld-exchange.quantity1"></a>`quantity1` | `real` |  |
| <a name="fld-exchange.quantity2"></a>`quantity2` | `real` |  |
| <a name="fld-exchange.divyield1"></a>`divYield1` | `real` |  |
| <a name="fld-exchange.divyield2"></a>`divYield2` | `real` |  |
| <a name="fld-exchange.vol1"></a>`vol1` | `real` |  |
| <a name="fld-exchange.vol2"></a>`vol2` | `real` |  |
| <a name="fld-exchange.corr"></a>`corr` | `real` |  |
| <a name="fld-exchange.expiry"></a>`expiry` | `real` |  |

### <a name="val-spread"></a>`spread`

```sml
val spread : {
  kind : Instrument.call_put,
  method : spread_method,
  spot1 : real,
  spot2 : real,
  strike : real,
  rate : real,
  divYield1 : real,
  divYield2 : real,
  vol1 : real,
  vol2 : real,
  corr : real,
  expiry : real
} -> real
```

`spread spec` computes two-asset spread option price via Kirk (1995) or Bjerksund-Stensland (2014).

Pays `max(S_1(T) - S_2(T) - strike, 0)` (Call) or `max(strike - (S_1(T) - S_2(T)), 0)` (Put) for any real `strike`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `|corr| > 1` or spots, vols, rates, or expiry are invalid.

**Equivalents** QuantLib `KirkEngine`, `BjerksundStenslandSpreadEngine`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spread.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-spread.method"></a>`method` | `spread_method` |  |
| <a name="fld-spread.spot1"></a>`spot1` | `real` |  |
| <a name="fld-spread.spot2"></a>`spot2` | `real` |  |
| <a name="fld-spread.strike"></a>`strike` | `real` |  |
| <a name="fld-spread.rate"></a>`rate` | `real` |  |
| <a name="fld-spread.divyield1"></a>`divYield1` | `real` |  |
| <a name="fld-spread.divyield2"></a>`divYield2` | `real` |  |
| <a name="fld-spread.vol1"></a>`vol1` | `real` |  |
| <a name="fld-spread.vol2"></a>`vol2` | `real` |  |
| <a name="fld-spread.corr"></a>`corr` | `real` |  |
| <a name="fld-spread.expiry"></a>`expiry` | `real` |  |

### <a name="val-quanto"></a>`quanto`

```sml
val quanto : {
  kind : Instrument.call_put,
  spot : real,
  strike : real,
  fixedFxRate : real,
  domRate : real,
  forRate : real,
  forDivYield : real,
  assetVol : real,
  fxVol : real,
  fxCorr : real,
  expiry : real
} -> greeks
```

`quanto spec` computes exact Reiner (1992) fixed-exchange-rate quanto option price and analytical Greeks.

`fxCorr` is the correlation between the foreign asset and the domestic-per-foreign FX rate; `fixedFxRate` converts payoff to domestic currency.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `|fxCorr| > 1`, `fixedFxRate <= 0`, or inputs are invalid.

**Equivalents** QuantLib `QuantoVanillaOption`; Reiner (1992).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quanto.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-quanto.spot"></a>`spot` | `real` |  |
| <a name="fld-quanto.strike"></a>`strike` | `real` |  |
| <a name="fld-quanto.fixedfxrate"></a>`fixedFxRate` | `real` |  |
| <a name="fld-quanto.domrate"></a>`domRate` | `real` |  |
| <a name="fld-quanto.forrate"></a>`forRate` | `real` |  |
| <a name="fld-quanto.fordivyield"></a>`forDivYield` | `real` |  |
| <a name="fld-quanto.assetvol"></a>`assetVol` | `real` |  |
| <a name="fld-quanto.fxvol"></a>`fxVol` | `real` |  |
| <a name="fld-quanto.fxcorr"></a>`fxCorr` | `real` |  |
| <a name="fld-quanto.expiry"></a>`expiry` | `real` |  |

## Implied Volatility Inversion (Scalar &amp; Vectorized Grids)

### <a name="val-impliedvolblack"></a>`impliedVolBlack`

```sml
val impliedVolBlack : {
  kind : Instrument.call_put,
  forward : real,
  strike : real,
  discountFactor : real,
  expiry : real,
  targetPrice : real
} -> real
```

`impliedVolBlack spec` inverts Black-76 to machine precision via rational-asymptotic initialization and Householder-3 refinement.

Uses cancellation-free scaled complementary error functions across deep OTM/ITM wings and extreme expiries.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `targetPrice` violates Black-76 no-arbitrage bounds or inputs are invalid.

**Equivalents** Jaeckel (2015) \*Let's Be Rational\*; NAG `S30` Black implied volatility.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-impliedvolblack.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-impliedvolblack.forward"></a>`forward` | `real` |  |
| <a name="fld-impliedvolblack.strike"></a>`strike` | `real` |  |
| <a name="fld-impliedvolblack.discountfactor"></a>`discountFactor` | `real` |  |
| <a name="fld-impliedvolblack.expiry"></a>`expiry` | `real` |  |
| <a name="fld-impliedvolblack.targetprice"></a>`targetPrice` | `real` |  |

### <a name="val-impliedvolblackgrid"></a>`impliedVolBlackGrid`

```sml
val impliedVolBlackGrid : {
  limits : FinanceLimits.t,
  kind : Instrument.call_put,
  forwards : Tensor.f64,
  strikes : Tensor.f64,
  expiries : Tensor.f64,
  discountFactors : Tensor.f64,
  targetPrices : Tensor.f64
} -> Tensor.f64
```

`impliedVolBlackGrid spec` inverts a 2D `[nStrikes, nExpiries]` grid of Black-76 prices to implied volatilities.

`forwards` and `discountFactors` are 1D `[nExpiries]` tensors aligned with `expiries`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on shape mismatch, no-arbitrage violation, or [`FinanceLimits.t`](../sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** Jaeckel (2015) `Let's Be Rational` vectorized Black IV inversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-impliedvolblackgrid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-impliedvolblackgrid.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-impliedvolblackgrid.forwards"></a>`forwards` | `Tensor.f64` |  |
| <a name="fld-impliedvolblackgrid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-impliedvolblackgrid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-impliedvolblackgrid.discountfactors"></a>`discountFactors` | `Tensor.f64` |  |
| <a name="fld-impliedvolblackgrid.targetprices"></a>`targetPrices` | `Tensor.f64` |  |

### <a name="val-impliedvolnormal"></a>`impliedVolNormal`

```sml
val impliedVolNormal : {
  kind : Instrument.call_put,
  forward : real,
  strike : real,
  discountFactor : real,
  expiry : real,
  targetPrice : real
} -> real
```

`impliedVolNormal spec` inverts the Bachelier normal model to recover exact normal implied volatility (supporting negative strikes/forwards).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `targetPrice` violates no-arbitrage bounds.

**Equivalents** Jaeckel (2017) `Let's Be Rational` normal IV; NAG `S30` normal vol inversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-impliedvolnormal.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-impliedvolnormal.forward"></a>`forward` | `real` |  |
| <a name="fld-impliedvolnormal.strike"></a>`strike` | `real` |  |
| <a name="fld-impliedvolnormal.discountfactor"></a>`discountFactor` | `real` |  |
| <a name="fld-impliedvolnormal.expiry"></a>`expiry` | `real` |  |
| <a name="fld-impliedvolnormal.targetprice"></a>`targetPrice` | `real` |  |

### <a name="val-impliedvolnormalgrid"></a>`impliedVolNormalGrid`

```sml
val impliedVolNormalGrid : {
  limits : FinanceLimits.t,
  kind : Instrument.call_put,
  forwards : Tensor.f64,
  strikes : Tensor.f64,
  expiries : Tensor.f64,
  discountFactors : Tensor.f64,
  targetPrices : Tensor.f64
} -> Tensor.f64
```

`impliedVolNormalGrid spec` inverts a 2D `[nStrikes, nExpiries]` grid of Bachelier prices to normal implied volatilities.

`forwards` and `discountFactors` are 1D `[nExpiries]` tensors aligned with `expiries`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on shape mismatch, no-arbitrage violation, or [`FinanceLimits.t`](../sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** Jaeckel (2017) `Let's Be Rational` vectorized normal IV inversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-impliedvolnormalgrid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-impliedvolnormalgrid.kind"></a>`kind` | `Instrument.call_put` |  |
| <a name="fld-impliedvolnormalgrid.forwards"></a>`forwards` | `Tensor.f64` |  |
| <a name="fld-impliedvolnormalgrid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-impliedvolnormalgrid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-impliedvolnormalgrid.discountfactors"></a>`discountFactors` | `Tensor.f64` |  |
| <a name="fld-impliedvolnormalgrid.targetprices"></a>`targetPrices` | `Tensor.f64` |  |

---

<sub>Generated by runedoc from lib/finance/option\_pricing\_sig.sml; do not edit.</sub>
