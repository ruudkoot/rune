# signature PRICING

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **PRICING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/finance/pricing\_sig.sml](../../../../lib/finance/pricing_sig.sml) |

## Synopsis

```sml
signature PRICING
structure Pricing :> PRICING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Pricing`](../str/Pricing.md) |  | [lib/finance/pricing.sml](../../../../lib/finance/pricing.sml) |

Fair-value pricing dispatcher combining exact closed-form / Fourier
analytical kernels, 1D Crank-Nicolson-Rannacher-PSOR finite-difference PDE,
and contract-lowered Monte Carlo, plus fixed-income, swap, CDS, and option
analytics.

**Equivalents** QuantLib `PricingEngine` / `FdBlackScholesVanillaEngine` / `AnalyticHestonEngine`; OpenGamma Strata `Pricer`.

## Interface

<pre>
signature PRICING =
sig
  val <a href="#val-maxpdegridnodes">maxPdeGridNodes</a> : int
  type <a href="#type-pde_config">pde_config</a> = {
    <a href="#fld-pde_config.spacenodes">spaceNodes</a> : int,
    <a href="#fld-pde_config.timesteps">timeSteps</a> : int,
    <a href="#fld-pde_config.rannachersteps">rannacherSteps</a> : int,
    <a href="#fld-pde_config.stddevs">stdDevs</a> : real
  }
  type <a href="#type-heston_params">heston_params</a> = {
    <a href="#fld-heston_params.v0">v0</a> : real,
    <a href="#fld-heston_params.kappa">kappa</a> : real,
    <a href="#fld-heston_params.theta">theta</a> : real,
    <a href="#fld-heston_params.xi">xi</a> : real,
    <a href="#fld-heston_params.rho">rho</a> : real
  }
  datatype <a href="#type-method">method</a> =
      <a href="#con-analytical">Analytical</a>
    | <a href="#con-hestonfourier">HestonFourier</a> of heston_params
    | <a href="#con-pde1d">Pde1d</a> of pde_config
    | <a href="#con-montecarlomethod">MonteCarloMethod</a> of MonteCarlo.config
    | <a href="#con-automethod">AutoMethod</a>
  type <a href="#type-valuation">valuation</a> = {
    <a href="#fld-valuation.npv">npv</a> : Money.amount,
    <a href="#fld-valuation.nativenpv">nativeNpv</a> : Money.bag,
    <a href="#fld-valuation.methodused">methodUsed</a> : string,
    <a href="#fld-valuation.stderror">stdError</a> : real option
  }
  type <a href="#type-option_greeks">option_greeks</a> = {
    <a href="#fld-option_greeks.price">price</a> : real,
    <a href="#fld-option_greeks.delta">delta</a> : real,
    <a href="#fld-option_greeks.gamma">gamma</a> : real,
    <a href="#fld-option_greeks.vega">vega</a> : real,
    <a href="#fld-option_greeks.thetaperday">thetaPerDay</a> : real,
    <a href="#fld-option_greeks.rho">rho</a> : real,
    <a href="#fld-option_greeks.foreignrho">foreignRho</a> : real option,
    <a href="#fld-option_greeks.vanna">vanna</a> : real,
    <a href="#fld-option_greeks.volga">volga</a> : real
  }
  type <a href="#type-bond_metrics">bond_metrics</a> = {
    <a href="#fld-bond_metrics.cleanpricepct">cleanPricePct</a> : real,
    <a href="#fld-bond_metrics.dirtypricepct">dirtyPricePct</a> : real,
    <a href="#fld-bond_metrics.accruedinterestpct">accruedInterestPct</a> : real,
    <a href="#fld-bond_metrics.npv">npv</a> : Money.amount,
    <a href="#fld-bond_metrics.ytm">ytm</a> : real,
    <a href="#fld-bond_metrics.macaulayduration">macaulayDuration</a> : real,
    <a href="#fld-bond_metrics.modifiedduration">modifiedDuration</a> : real,
    <a href="#fld-bond_metrics.convexity">convexity</a> : real,
    <a href="#fld-bond_metrics.zspreadbps">zSpreadBps</a> : real
  }
  type <a href="#type-swap_metrics">swap_metrics</a> = {
    <a href="#fld-swap_metrics.npv">npv</a> : Money.amount,
    <a href="#fld-swap_metrics.parrate">parRate</a> : real,
    <a href="#fld-swap_metrics.annuity">annuity</a> : real,
    <a href="#fld-swap_metrics.fixedlegpv">fixedLegPv</a> : real,
    <a href="#fld-swap_metrics.floatlegpv">floatLegPv</a> : real
  }
  type <a href="#type-cds_metrics">cds_metrics</a> = {
    <a href="#fld-cds_metrics.npv">npv</a> : Money.amount,
    <a href="#fld-cds_metrics.cleannpv">cleanNpv</a> : real,
    <a href="#fld-cds_metrics.parspreadbps">parSpreadBps</a> : real,
    <a href="#fld-cds_metrics.rpv01">rpv01</a> : real,
    <a href="#fld-cds_metrics.protectionlegpv">protectionLegPv</a> : real,
    <a href="#fld-cds_metrics.premiumlegpv">premiumLegPv</a> : real,
    <a href="#fld-cds_metrics.accruedpremium">accruedPremium</a> : real
  }
  val <a href="#val-defaultpdeconfig">defaultPdeConfig</a> : pde_config
  val <a href="#val-blackscholes">blackScholes</a> : {
    <a href="#fld-blackscholes.optionkind">optionKind</a> : Instrument.call_put,
    <a href="#fld-blackscholes.spot">spot</a> : real,
    <a href="#fld-blackscholes.strike">strike</a> : real,
    <a href="#fld-blackscholes.rate">rate</a> : real,
    <a href="#fld-blackscholes.divyield">divYield</a> : real,
    <a href="#fld-blackscholes.vol">vol</a> : real,
    <a href="#fld-blackscholes.expiry">expiry</a> : real
  } -&gt; option_greeks
  val <a href="#val-garmankohlhagen">garmanKohlhagen</a> : {
    <a href="#fld-garmankohlhagen.optionkind">optionKind</a> : Instrument.call_put,
    <a href="#fld-garmankohlhagen.spot">spot</a> : real,
    <a href="#fld-garmankohlhagen.strike">strike</a> : real,
    <a href="#fld-garmankohlhagen.domrate">domRate</a> : real,
    <a href="#fld-garmankohlhagen.forrate">forRate</a> : real,
    <a href="#fld-garmankohlhagen.vol">vol</a> : real,
    <a href="#fld-garmankohlhagen.expiry">expiry</a> : real
  } -&gt; option_greeks
  val <a href="#val-black76">black76</a> : {
    <a href="#fld-black76.optionkind">optionKind</a> : Instrument.call_put,
    <a href="#fld-black76.forward">forward</a> : real,
    <a href="#fld-black76.strike">strike</a> : real,
    <a href="#fld-black76.discountfactor">discountFactor</a> : real,
    <a href="#fld-black76.vol">vol</a> : real,
    <a href="#fld-black76.expiry">expiry</a> : real
  } -&gt; {price : real, deltaFwd : real, gammaFwd : real, vega : real}
  val <a href="#val-bachelier">bachelier</a> : {
    <a href="#fld-bachelier.optionkind">optionKind</a> : Instrument.call_put,
    <a href="#fld-bachelier.forward">forward</a> : real,
    <a href="#fld-bachelier.strike">strike</a> : real,
    <a href="#fld-bachelier.discountfactor">discountFactor</a> : real,
    <a href="#fld-bachelier.normalvol">normalVol</a> : real,
    <a href="#fld-bachelier.expiry">expiry</a> : real
  } -&gt; {price : real, deltaFwd : real, gammaFwd : real, normalVega : real}
  val <a href="#val-hestoneuropean">hestonEuropean</a> : heston_params -&gt; {
    <a href="#fld-hestoneuropean.optionkind">optionKind</a> : Instrument.call_put,
    <a href="#fld-hestoneuropean.spot">spot</a> : real,
    <a href="#fld-hestoneuropean.strike">strike</a> : real,
    <a href="#fld-hestoneuropean.rate">rate</a> : real,
    <a href="#fld-hestoneuropean.divyield">divYield</a> : real,
    <a href="#fld-hestoneuropean.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-impliedvolblack">impliedVolBlack</a> : {
    <a href="#fld-impliedvolblack.optionkind">optionKind</a> : Instrument.call_put,
    <a href="#fld-impliedvolblack.forward">forward</a> : real,
    <a href="#fld-impliedvolblack.strike">strike</a> : real,
    <a href="#fld-impliedvolblack.discountfactor">discountFactor</a> : real,
    <a href="#fld-impliedvolblack.expiry">expiry</a> : real,
    <a href="#fld-impliedvolblack.targetprice">targetPrice</a> : real
  } -&gt; real
  val <a href="#val-pricecontract">priceContract</a> : MonteCarlo.config -&gt; {
    <a href="#fld-pricecontract.market">market</a> : Market.t,
    <a href="#fld-pricecontract.fixings">fixings</a> : Market.fixings,
    <a href="#fld-pricecontract.reportingcurrency">reportingCurrency</a> : Money.currency
  } -&gt; Contract.t -&gt; valuation
  val <a href="#val-priceinstrument">priceInstrument</a> : method -&gt; {
    <a href="#fld-priceinstrument.market">market</a> : Market.t,
    <a href="#fld-priceinstrument.fixings">fixings</a> : Market.fixings,
    <a href="#fld-priceinstrument.reportingcurrency">reportingCurrency</a> : Money.currency
  } -&gt; Instrument.t -&gt; valuation
  val <a href="#val-priceinstrumentwithlimits">priceInstrumentWithLimits</a> : FinanceLimits.t -&gt; method -&gt; {
    <a href="#fld-priceinstrumentwithlimits.market">market</a> : Market.t,
    <a href="#fld-priceinstrumentwithlimits.fixings">fixings</a> : Market.fixings,
    <a href="#fld-priceinstrumentwithlimits.reportingcurrency">reportingCurrency</a> : Money.currency
  } -&gt; Instrument.t -&gt; valuation
  val <a href="#val-pricetrade">priceTrade</a> : method -&gt; {
    <a href="#fld-pricetrade.market">market</a> : Market.t,
    <a href="#fld-pricetrade.fixings">fixings</a> : Market.fixings,
    <a href="#fld-pricetrade.reportingcurrency">reportingCurrency</a> : Money.currency,
    <a href="#fld-pricetrade.perspective">perspective</a> : Legal.party_id
  } -&gt; Instrument.trade -&gt; valuation
  val <a href="#val-optiongreeks">optionGreeks</a> : method -&gt; {
    <a href="#fld-optiongreeks.market">market</a> : Market.t,
    <a href="#fld-optiongreeks.fixings">fixings</a> : Market.fixings
  } -&gt; Instrument.t -&gt; option_greeks
  val <a href="#val-bondmetrics">bondMetrics</a> : {
    <a href="#fld-bondmetrics.market">market</a> : Market.t,
    <a href="#fld-bondmetrics.fixings">fixings</a> : Market.fixings
  } -&gt; Instrument.t -&gt; bond_metrics
  val <a href="#val-swapmetrics">swapMetrics</a> : {
    <a href="#fld-swapmetrics.market">market</a> : Market.t,
    <a href="#fld-swapmetrics.fixings">fixings</a> : Market.fixings
  } -&gt; Instrument.t -&gt; swap_metrics
  val <a href="#val-cdsmetrics">cdsMetrics</a> : {
    <a href="#fld-cdsmetrics.market">market</a> : Market.t,
    <a href="#fld-cdsmetrics.fixings">fixings</a> : Market.fixings
  } -&gt; Instrument.t -&gt; cds_metrics
end
</pre>

### <a name="val-maxpdegridnodes"></a>`maxPdeGridNodes`

```sml
val maxPdeGridNodes : int
```

Maximum `(spaceNodes * timeSteps)` cell cap (`5000000`) and single-axis node cap (`50000`) for 1D PDE grids.

### <a name="type-pde_config"></a>`pde_config`

```sml
type pde_config = {
  spaceNodes : int,
  timeSteps : int,
  rannacherSteps : int,
  stdDevs : real
}
```

1D log-spot Crank-Nicolson finite-difference PDE configuration with Rannacher half-step smoothing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pde_config.spacenodes"></a>`spaceNodes` | `int` |  |
| <a name="fld-pde_config.timesteps"></a>`timeSteps` | `int` |  |
| <a name="fld-pde_config.rannachersteps"></a>`rannacherSteps` | `int` |  |
| <a name="fld-pde_config.stddevs"></a>`stdDevs` | `real` |  |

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

Heston (1993) stochastic-volatility parameters for Fourier characteristic-function pricing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heston_params.v0"></a>`v0` | `real` |  |
| <a name="fld-heston_params.kappa"></a>`kappa` | `real` |  |
| <a name="fld-heston_params.theta"></a>`theta` | `real` |  |
| <a name="fld-heston_params.xi"></a>`xi` | `real` |  |
| <a name="fld-heston_params.rho"></a>`rho` | `real` |  |

### <a name="type-method"></a>`method`

```sml
datatype method =
    Analytical
  | HestonFourier of heston_params
  | Pde1d of pde_config
  | MonteCarloMethod of MonteCarlo.config
  | AutoMethod
```

Pricing engine selection strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-analytical"></a>`Analytical` |  | Exact closed-form, multi-curve, ISDA CDS, or Levy moment-matched analytical engine. |
| <a name="con-hestonfourier"></a>`HestonFourier` | `heston_params` | Semi-analytical Heston (1993) Little-Trap Fourier quadrature over `Complex`. |
| <a name="con-pde1d"></a>`Pde1d` | `pde_config` | 1D Crank-Nicolson + Rannacher + PSOR finite-difference PDE solver. |
| <a name="con-montecarlomethod"></a>`MonteCarloMethod` | `MonteCarlo.config` | Universal [`Contract.t`](../sig/CONTRACT.md#type-t)\-lowered correlated Monte Carlo engine. |
| <a name="con-automethod"></a>`AutoMethod` |  | Dispatches [`Analytical`](#con-analytical) for closed-form vanilla, [`Pde1d`](#con-pde1d) for single-asset American/barrier, and [`MonteCarloMethod`](#con-montecarlomethod) for baskets/exotics. |

### <a name="type-valuation"></a>`valuation`

```sml
type valuation = {
  npv : Money.amount,
  nativeNpv : Money.bag,
  methodUsed : string,
  stdError : real option
}
```

Fair-value pricing result in reporting currency plus native multi-currency PV breakdown.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-valuation.npv"></a>`npv` | `Money.amount` |  |
| <a name="fld-valuation.nativenpv"></a>`nativeNpv` | `Money.bag` |  |
| <a name="fld-valuation.methodused"></a>`methodUsed` | `string` |  |
| <a name="fld-valuation.stderror"></a>`stdError` | `real option` |  |

### <a name="type-option_greeks"></a>`option_greeks`

```sml
type option_greeks = {
  price : real,
  delta : real,
  gamma : real,
  vega : real,
  thetaPerDay : real,
  rho : real,
  foreignRho : real option,
  vanna : real,
  volga : real
}
```

Complete first- and second-order analytical or PDE/FD option Greeks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-option_greeks.price"></a>`price` | `real` |  |
| <a name="fld-option_greeks.delta"></a>`delta` | `real` |  |
| <a name="fld-option_greeks.gamma"></a>`gamma` | `real` |  |
| <a name="fld-option_greeks.vega"></a>`vega` | `real` |  |
| <a name="fld-option_greeks.thetaperday"></a>`thetaPerDay` | `real` |  |
| <a name="fld-option_greeks.rho"></a>`rho` | `real` |  |
| <a name="fld-option_greeks.foreignrho"></a>`foreignRho` | `real option` |  |
| <a name="fld-option_greeks.vanna"></a>`vanna` | `real` |  |
| <a name="fld-option_greeks.volga"></a>`volga` | `real` |  |

### <a name="type-bond_metrics"></a>`bond_metrics`

```sml
type bond_metrics = {
  cleanPricePct : real,
  dirtyPricePct : real,
  accruedInterestPct : real,
  npv : Money.amount,
  ytm : real,
  macaulayDuration : real,
  modifiedDuration : real,
  convexity : real,
  zSpreadBps : real
}
```

Institutional fixed-income bond analytics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bond_metrics.cleanpricepct"></a>`cleanPricePct` | `real` |  |
| <a name="fld-bond_metrics.dirtypricepct"></a>`dirtyPricePct` | `real` |  |
| <a name="fld-bond_metrics.accruedinterestpct"></a>`accruedInterestPct` | `real` |  |
| <a name="fld-bond_metrics.npv"></a>`npv` | `Money.amount` |  |
| <a name="fld-bond_metrics.ytm"></a>`ytm` | `real` |  |
| <a name="fld-bond_metrics.macaulayduration"></a>`macaulayDuration` | `real` |  |
| <a name="fld-bond_metrics.modifiedduration"></a>`modifiedDuration` | `real` |  |
| <a name="fld-bond_metrics.convexity"></a>`convexity` | `real` |  |
| <a name="fld-bond_metrics.zspreadbps"></a>`zSpreadBps` | `real` |  |

### <a name="type-swap_metrics"></a>`swap_metrics`

```sml
type swap_metrics = {
  npv : Money.amount,
  parRate : real,
  annuity : real,
  fixedLegPv : real,
  floatLegPv : real
}
```

Multi-curve interest-rate swap analytics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-swap_metrics.npv"></a>`npv` | `Money.amount` |  |
| <a name="fld-swap_metrics.parrate"></a>`parRate` | `real` |  |
| <a name="fld-swap_metrics.annuity"></a>`annuity` | `real` |  |
| <a name="fld-swap_metrics.fixedlegpv"></a>`fixedLegPv` | `real` |  |
| <a name="fld-swap_metrics.floatlegpv"></a>`floatLegPv` | `real` |  |

### <a name="type-cds_metrics"></a>`cds_metrics`

```sml
type cds_metrics = {
  npv : Money.amount,
  cleanNpv : real,
  parSpreadBps : real,
  rpv01 : real,
  protectionLegPv : real,
  premiumLegPv : real,
  accruedPremium : real
}
```

ISDA standard Credit Default Swap analytics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cds_metrics.npv"></a>`npv` | `Money.amount` |  |
| <a name="fld-cds_metrics.cleannpv"></a>`cleanNpv` | `real` |  |
| <a name="fld-cds_metrics.parspreadbps"></a>`parSpreadBps` | `real` |  |
| <a name="fld-cds_metrics.rpv01"></a>`rpv01` | `real` |  |
| <a name="fld-cds_metrics.protectionlegpv"></a>`protectionLegPv` | `real` |  |
| <a name="fld-cds_metrics.premiumlegpv"></a>`premiumLegPv` | `real` |  |
| <a name="fld-cds_metrics.accruedpremium"></a>`accruedPremium` | `real` |  |

### <a name="val-defaultpdeconfig"></a>`defaultPdeConfig`

```sml
val defaultPdeConfig : pde_config
```

Default 1D PDE configuration (`200` space nodes, `100` time steps, `4` Rannacher half-steps, `6.0` stdDevs).

### <a name="val-blackscholes"></a>`blackScholes`

```sml
val blackScholes : {
  optionKind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> option_greeks
```

`blackScholes spec` evaluates exact Black-Scholes-Merton (1973) price and first/second-order Greeks.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `spot <= 0`, `strike <= 0`, `vol <= 0`, or `expiry < 0`.

**Example** `let val g = blackScholes {optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0} in Real.abs (#price g - 10.450583572185565) < 1.0e~9 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blackscholes.optionkind"></a>`optionKind` | `Instrument.call_put` |  |
| <a name="fld-blackscholes.spot"></a>`spot` | `real` |  |
| <a name="fld-blackscholes.strike"></a>`strike` | `real` |  |
| <a name="fld-blackscholes.rate"></a>`rate` | `real` |  |
| <a name="fld-blackscholes.divyield"></a>`divYield` | `real` |  |
| <a name="fld-blackscholes.vol"></a>`vol` | `real` |  |
| <a name="fld-blackscholes.expiry"></a>`expiry` | `real` |  |

### <a name="val-garmankohlhagen"></a>`garmanKohlhagen`

```sml
val garmanKohlhagen : {
  optionKind : Instrument.call_put,
  spot : real,
  strike : real,
  domRate : real,
  forRate : real,
  vol : real,
  expiry : real
} -> option_greeks
```

`garmanKohlhagen spec` evaluates exact Garman-Kohlhagen (1983) FX option price and domestic/foreign Greeks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-garmankohlhagen.optionkind"></a>`optionKind` | `Instrument.call_put` |  |
| <a name="fld-garmankohlhagen.spot"></a>`spot` | `real` |  |
| <a name="fld-garmankohlhagen.strike"></a>`strike` | `real` |  |
| <a name="fld-garmankohlhagen.domrate"></a>`domRate` | `real` |  |
| <a name="fld-garmankohlhagen.forrate"></a>`forRate` | `real` |  |
| <a name="fld-garmankohlhagen.vol"></a>`vol` | `real` |  |
| <a name="fld-garmankohlhagen.expiry"></a>`expiry` | `real` |  |

### <a name="val-black76"></a>`black76`

```sml
val black76 : {
  optionKind : Instrument.call_put,
  forward : real,
  strike : real,
  discountFactor : real,
  vol : real,
  expiry : real
} -> {price : real, deltaFwd : real, gammaFwd : real, vega : real}
```

`black76 spec` evaluates the Black (1976) lognormal forward-measure option price and forward Greeks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-black76.optionkind"></a>`optionKind` | `Instrument.call_put` |  |
| <a name="fld-black76.forward"></a>`forward` | `real` |  |
| <a name="fld-black76.strike"></a>`strike` | `real` |  |
| <a name="fld-black76.discountfactor"></a>`discountFactor` | `real` |  |
| <a name="fld-black76.vol"></a>`vol` | `real` |  |
| <a name="fld-black76.expiry"></a>`expiry` | `real` |  |

### <a name="val-bachelier"></a>`bachelier`

```sml
val bachelier : {
  optionKind : Instrument.call_put,
  forward : real,
  strike : real,
  discountFactor : real,
  normalVol : real,
  expiry : real
} -> {price : real, deltaFwd : real, gammaFwd : real, normalVega : real}
```

`bachelier spec` evaluates the Bachelier (1900) normal forward-measure option price and Greeks (supporting negative rates/strikes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bachelier.optionkind"></a>`optionKind` | `Instrument.call_put` |  |
| <a name="fld-bachelier.forward"></a>`forward` | `real` |  |
| <a name="fld-bachelier.strike"></a>`strike` | `real` |  |
| <a name="fld-bachelier.discountfactor"></a>`discountFactor` | `real` |  |
| <a name="fld-bachelier.normalvol"></a>`normalVol` | `real` |  |
| <a name="fld-bachelier.expiry"></a>`expiry` | `real` |  |

### <a name="val-hestoneuropean"></a>`hestonEuropean`

```sml
val hestonEuropean : heston_params -> {
  optionKind : Instrument.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  expiry : real
} -> real
```

`hestonEuropean params spec` evaluates a European option under Heston (1993) stochastic volatility via Little-Trap Fourier quadrature.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hestoneuropean.optionkind"></a>`optionKind` | `Instrument.call_put` |  |
| <a name="fld-hestoneuropean.spot"></a>`spot` | `real` |  |
| <a name="fld-hestoneuropean.strike"></a>`strike` | `real` |  |
| <a name="fld-hestoneuropean.rate"></a>`rate` | `real` |  |
| <a name="fld-hestoneuropean.divyield"></a>`divYield` | `real` |  |
| <a name="fld-hestoneuropean.expiry"></a>`expiry` | `real` |  |

### <a name="val-impliedvolblack"></a>`impliedVolBlack`

```sml
val impliedVolBlack : {
  optionKind : Instrument.call_put,
  forward : real,
  strike : real,
  discountFactor : real,
  expiry : real,
  targetPrice : real
} -> real
```

`impliedVolBlack spec` inverts [`black76`](#val-black76) via safeguarded Brent root-finding to recover lognormal Black implied volatility.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#targetPrice spec` violates no-arbitrage intrinsic bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-impliedvolblack.optionkind"></a>`optionKind` | `Instrument.call_put` |  |
| <a name="fld-impliedvolblack.forward"></a>`forward` | `real` |  |
| <a name="fld-impliedvolblack.strike"></a>`strike` | `real` |  |
| <a name="fld-impliedvolblack.discountfactor"></a>`discountFactor` | `real` |  |
| <a name="fld-impliedvolblack.expiry"></a>`expiry` | `real` |  |
| <a name="fld-impliedvolblack.targetprice"></a>`targetPrice` | `real` |  |

### <a name="val-pricecontract"></a>`priceContract`

```sml
val priceContract : MonteCarlo.config -> {
  market : Market.t,
  fixings : Market.fixings,
  reportingCurrency : Money.currency
} -> Contract.t -> valuation
```

`priceContract cfg env c` prices arbitrary [`Contract.t`](../sig/CONTRACT.md#type-t) `c` via [`MonteCarlo.priceContract`](../sig/MONTE_CARLO.md#val-pricecontract).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pricecontract.market"></a>`market` | `Market.t` |  |
| <a name="fld-pricecontract.fixings"></a>`fixings` | `Market.fixings` |  |
| <a name="fld-pricecontract.reportingcurrency"></a>`reportingCurrency` | `Money.currency` |  |

### <a name="val-priceinstrument"></a>`priceInstrument`

```sml
val priceInstrument : method -> {
  market : Market.t,
  fixings : Market.fixings,
  reportingCurrency : Money.currency
} -> Instrument.t -> valuation
```

`priceInstrument meth env inst` prices any [`Instrument.t`](../sig/INSTRUMENT.md#type-t) under pricing strategy `meth`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `meth` is incompatible with `inst` (e.g. [`Pde1d`](#con-pde1d) on a 5-stock basket) or market inputs are missing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-priceinstrument.market"></a>`market` | `Market.t` |  |
| <a name="fld-priceinstrument.fixings"></a>`fixings` | `Market.fixings` |  |
| <a name="fld-priceinstrument.reportingcurrency"></a>`reportingCurrency` | `Money.currency` |  |

### <a name="val-priceinstrumentwithlimits"></a>`priceInstrumentWithLimits`

```sml
val priceInstrumentWithLimits : FinanceLimits.t -> method -> {
  market : Market.t,
  fixings : Market.fixings,
  reportingCurrency : Money.currency
} -> Instrument.t -> valuation
```

`priceInstrumentWithLimits lim meth env inst` prices `inst` under `meth` while enforcing [`FinanceLimits.t`](../sig/FINANCE_LIMITS.md#type-t) bounds `lim`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `lim` is invalid or any PDE / Monte Carlo resource limit is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-priceinstrumentwithlimits.market"></a>`market` | `Market.t` |  |
| <a name="fld-priceinstrumentwithlimits.fixings"></a>`fixings` | `Market.fixings` |  |
| <a name="fld-priceinstrumentwithlimits.reportingcurrency"></a>`reportingCurrency` | `Money.currency` |  |

### <a name="val-pricetrade"></a>`priceTrade`

```sml
val priceTrade : method -> {
  market : Market.t,
  fixings : Market.fixings,
  reportingCurrency : Money.currency,
  perspective : Legal.party_id
} -> Instrument.trade -> valuation
```

`priceTrade meth env tr` prices directed [`Instrument.trade`](../sig/INSTRUMENT.md#type-trade) `tr` from `#perspective env` (`+1` for `ourParty`, `-1` for `counterparty`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pricetrade.market"></a>`market` | `Market.t` |  |
| <a name="fld-pricetrade.fixings"></a>`fixings` | `Market.fixings` |  |
| <a name="fld-pricetrade.reportingcurrency"></a>`reportingCurrency` | `Money.currency` |  |
| <a name="fld-pricetrade.perspective"></a>`perspective` | `Legal.party_id` |  |

### <a name="val-optiongreeks"></a>`optionGreeks`

```sml
val optionGreeks : method -> {
  market : Market.t,
  fixings : Market.fixings
} -> Instrument.t -> option_greeks
```

`optionGreeks meth env inst` computes first- and second-order option Greeks for `FxOption` or `EquityOption`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-optiongreeks.market"></a>`market` | `Market.t` |  |
| <a name="fld-optiongreeks.fixings"></a>`fixings` | `Market.fixings` |  |

### <a name="val-bondmetrics"></a>`bondMetrics`

```sml
val bondMetrics : {
  market : Market.t,
  fixings : Market.fixings
} -> Instrument.t -> bond_metrics
```

`bondMetrics env inst` computes clean/dirty price, accrued interest, YTM, Macaulay/Modified duration, convexity, and Z-spread for [`Instrument.Bond`](../sig/INSTRUMENT.md#con-bond).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bondmetrics.market"></a>`market` | `Market.t` |  |
| <a name="fld-bondmetrics.fixings"></a>`fixings` | `Market.fixings` |  |

### <a name="val-swapmetrics"></a>`swapMetrics`

```sml
val swapMetrics : {
  market : Market.t,
  fixings : Market.fixings
} -> Instrument.t -> swap_metrics
```

`swapMetrics env inst` computes NPV, par fixed rate, annuity, and leg present values for [`Instrument.InterestRateSwap`](../sig/INSTRUMENT.md#con-interestrateswap).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-swapmetrics.market"></a>`market` | `Market.t` |  |
| <a name="fld-swapmetrics.fixings"></a>`fixings` | `Market.fixings` |  |

### <a name="val-cdsmetrics"></a>`cdsMetrics`

```sml
val cdsMetrics : {
  market : Market.t,
  fixings : Market.fixings
} -> Instrument.t -> cds_metrics
```

`cdsMetrics env inst` computes NPV, clean NPV, par spread (bps), risky PV01, and protection/premium legs for [`Instrument.CreditDefaultSwap`](../sig/INSTRUMENT.md#con-creditdefaultswap).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cdsmetrics.market"></a>`market` | `Market.t` |  |
| <a name="fld-cdsmetrics.fixings"></a>`fixings` | `Market.fixings` |  |

---

<sub>Generated by runedoc from lib/finance/pricing\_sig.sml; do not edit.</sub>
