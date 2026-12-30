# structure OptionPricing

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Time and finance &rsaquo; [Structures](../structures.md) &rsaquo; **OptionPricing**

|  |  |
| --- | --- |
| Signature | [`OPTION_PRICING`](../sig/OPTION_PRICING.md) |
| Status | required |
| Members | 52 |
| Tests | not listed |
| Source | [lib/finance/option\_pricing.sml](../../../../lib/finance/option_pricing.sml) |

## Synopsis

```sml
structure OptionPricing :> OPTION_PRICING
```

Standalone scalar and Tensor.f64-vectorized option-pricing kernels, Greeks,
and implied volatility inverters covering NAG Chapter S30.

## Members

What each means is on [`OPTION_PRICING`](../sig/OPTION_PRICING.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`barrier_kind`](../sig/OPTION_PRICING.md#type-barrier_kind) | `UpAndIn` &#124; `UpAndOut` &#124; `DownAndIn` &#124; `DownAndOut` |
| type | [`bates_params`](../sig/OPTION_PRICING.md#type-bates_params) | `{jumpMean : real, jumpVol : real, kappa : real, lambda : real, rho : real, theta : real, v0 : real, xi : real}` |
| datatype | [`chooser_kind`](../sig/OPTION_PRICING.md#type-chooser_kind) | `SimpleChooser` &#124; `ComplexChooser` |
| datatype | [`compound_kind`](../sig/OPTION_PRICING.md#type-compound_kind) | `CallOnCall` &#124; `CallOnPut` &#124; `PutOnCall` &#124; `PutOnPut` |
| type | [`curran_result`](../sig/OPTION_PRICING.md#type-curran_result) | `{lowerBound : real, price : real, upperBound : real}` |
| datatype | [`digital_kind`](../sig/OPTION_PRICING.md#type-digital_kind) | `CashOrNothing` &#124; `AssetOrNothing` |
| datatype | [`double_barrier_kind`](../sig/OPTION_PRICING.md#type-double_barrier_kind) | `DoubleKnockOut` &#124; `DoubleKnockIn` |
| type | [`exchange_greeks`](../sig/OPTION_PRICING.md#type-exchange_greeks) | `{crossGamma : real, delta1 : real, delta2 : real, gamma1 : real, gamma2 : real, price : real, theta : real, vega1 : real, vega2 : real}` |
| type | [`greeks`](../sig/OPTION_PRICING.md#type-greeks) | `{delta : real, gamma : real, price : real, rho : real, theta : real, vanna : real, vega : real, volga : real}` |
| type | [`heston_calibration_result`](../sig/OPTION_PRICING.md#type-heston_calibration_result) | `{converged : bool, iterations : int, maxAbsError : real, params : heston_params, rmse : real}` |
| type | [`heston_params`](../sig/OPTION_PRICING.md#type-heston_params) | `{kappa : real, rho : real, theta : real, v0 : real, xi : real}` |
| type | [`heston_quote`](../sig/OPTION_PRICING.md#type-heston_quote) | `{expiry : real, kind : Instrument.call_put, marketPrice : real, strike : real, weight : real}` |
| type | [`heston_segment`](../sig/OPTION_PRICING.md#type-heston_segment) | `{endTime : real, kappa : real, rho : real, theta : real, xi : real}` |
| datatype | [`lookback_kind`](../sig/OPTION_PRICING.md#type-lookback_kind) | `FloatingStrike` &#124; `FixedStrike` |
| type | [`merton_jump_params`](../sig/OPTION_PRICING.md#type-merton_jump_params) | `{jumpMean : real, jumpVol : real, lambda : real, vol : real}` |
| datatype | [`spread_method`](../sig/OPTION_PRICING.md#type-spread_method) | `Kirk` &#124; `BjerksundStensland2014` |
| datatype | [`tree_method`](../sig/OPTION_PRICING.md#type-tree_method) | `CoxRossRubinstein` &#124; `LeisenReimer` |
| type | [`tree_result`](../sig/OPTION_PRICING.md#type-tree_result) | `{delta : real, gamma : real, price : real, theta : real}` |
| val | [`americanBaw`](../sig/OPTION_PRICING.md#val-americanbaw) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`americanBjerksundStensland`](../sig/OPTION_PRICING.md#val-americanbjerksundstensland) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`americanGrid`](../sig/OPTION_PRICING.md#val-americangrid) | `{divYield : real, expiries : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, rate : real, spot : real, strikes : real Tensor.t, vol : real} -> real Tensor.t` |
| val | [`americanTree`](../sig/OPTION_PRICING.md#val-americantree) | `{divYield : real, expiry : real, kind : Instrument.call_put, method : tree_method, rate : real, richardson : bool, spot : real, steps : int, strike : real, vol : real} -> tree_result` |
| val | [`asianArithmetic`](../sig/OPTION_PRICING.md#val-asianarithmetic) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`asianArithmeticCurran`](../sig/OPTION_PRICING.md#val-asianarithmeticcurran) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> curran_result` |
| val | [`asianGeometric`](../sig/OPTION_PRICING.md#val-asiangeometric) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`barrier`](../sig/OPTION_PRICING.md#val-barrier) | `{barrierKind : barrier_kind, barrierLevel : real, divYield : real, expiry : real, kind : Instrument.call_put, rate : real, rebate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`barrierDiscrete`](../sig/OPTION_PRICING.md#val-barrierdiscrete) | `{barrierKind : barrier_kind, barrierLevel : real, divYield : real, expiry : real, kind : Instrument.call_put, monitoringSteps : int, rate : real, rebate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`barrierGrid`](../sig/OPTION_PRICING.md#val-barriergrid) | `{barrierKind : barrier_kind, barrierLevel : real, divYield : real, expiries : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, rate : real, rebate : real, spot : real, strikes : real Tensor.t, vol : real} -> real Tensor.t` |
| val | [`bates`](../sig/OPTION_PRICING.md#val-bates) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : bates_params, rate : real, spot : real, strike : real} -> greeks` |
| val | [`blackScholes`](../sig/OPTION_PRICING.md#val-blackscholes) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`blackScholesGrid`](../sig/OPTION_PRICING.md#val-blackscholesgrid) | `{divYield : real, expiries : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, rate : real, spot : real, strikes : real Tensor.t, vol : real} -> real Tensor.t` |
| val | [`chooser`](../sig/OPTION_PRICING.md#val-chooser) | `{choiceTime : real, chooserKind : chooser_kind, divYield : real, rate : real, spot : real, vol : real} -> real` |
| val | [`compound`](../sig/OPTION_PRICING.md#val-compound) | `{compoundKind : compound_kind, divYield : real, expiry1 : real, expiry2 : real, rate : real, spot : real, strike1 : real, strike2 : real, vol : real} -> real` |
| val | [`digital`](../sig/OPTION_PRICING.md#val-digital) | `{digitalKind : digital_kind, divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`doubleBarrier`](../sig/OPTION_PRICING.md#val-doublebarrier) | `{divYield : real, doubleBarrierKind : double_barrier_kind, expiry : real, kind : Instrument.call_put, lowerBarrier : real, monitoringSteps : int option, rate : real, rebate : real, spot : real, strike : real, upperBarrier : real, vol : real} -> greeks` |
| val | [`exchange`](../sig/OPTION_PRICING.md#val-exchange) | `{corr : real, divYield1 : real, divYield2 : real, expiry : real, quantity1 : real, quantity2 : real, spot1 : real, spot2 : real, vol1 : real, vol2 : real} -> exchange_greeks` |
| val | [`forwardStart`](../sig/OPTION_PRICING.md#val-forwardstart) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, startTime : real, strikeRatio : real, vol : real} -> greeks` |
| val | [`gap`](../sig/OPTION_PRICING.md#val-gap) | `{divYield : real, expiry : real, kind : Instrument.call_put, payoffStrike : real, rate : real, spot : real, triggerStrike : real, vol : real} -> greeks` |
| val | [`heston`](../sig/OPTION_PRICING.md#val-heston) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : heston_params, rate : real, spot : real, strike : real} -> greeks` |
| val | [`hestonCalibrate`](../sig/OPTION_PRICING.md#val-hestoncalibrate) | `{divYield : real, initial : heston_params option, maxIter : int, quotes : heston_quote vector, rate : real, spot : real, tol : real} -> heston_calibration_result` |
| val | [`hestonGrid`](../sig/OPTION_PRICING.md#val-hestongrid) | `{divYield : real, expiries : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, params : heston_params, rate : real, spot : real, strikes : real Tensor.t} -> real Tensor.t` |
| val | [`hestonTermStructure`](../sig/OPTION_PRICING.md#val-hestontermstructure) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, segments : heston_segment vector, spot : real, strike : real, v0 : real} -> greeks` |
| val | [`impliedVolBlack`](../sig/OPTION_PRICING.md#val-impliedvolblack) | `{discountFactor : real, expiry : real, forward : real, kind : Instrument.call_put, strike : real, targetPrice : real} -> real` |
| val | [`impliedVolBlackGrid`](../sig/OPTION_PRICING.md#val-impliedvolblackgrid) | `{discountFactors : real Tensor.t, expiries : real Tensor.t, forwards : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, strikes : real Tensor.t, targetPrices : real Tensor.t} -> real Tensor.t` |
| val | [`impliedVolNormal`](../sig/OPTION_PRICING.md#val-impliedvolnormal) | `{discountFactor : real, expiry : real, forward : real, kind : Instrument.call_put, strike : real, targetPrice : real} -> real` |
| val | [`impliedVolNormalGrid`](../sig/OPTION_PRICING.md#val-impliedvolnormalgrid) | `{discountFactors : real Tensor.t, expiries : real Tensor.t, forwards : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, strikes : real Tensor.t, targetPrices : real Tensor.t} -> real Tensor.t` |
| val | [`lookback`](../sig/OPTION_PRICING.md#val-lookback) | `{divYield : real, expiry : real, extremum : real, kind : Instrument.call_put, lookbackKind : lookback_kind, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`lookbackGrid`](../sig/OPTION_PRICING.md#val-lookbackgrid) | `{divYield : real, expiries : real Tensor.t, extremum : real, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, lookbackKind : lookback_kind, rate : real, spot : real, strikes : real Tensor.t, vol : real} -> real Tensor.t` |
| val | [`mertonJump`](../sig/OPTION_PRICING.md#val-mertonjump) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : merton_jump_params, rate : real, spot : real, strike : real} -> greeks` |
| val | [`quanto`](../sig/OPTION_PRICING.md#val-quanto) | `{assetVol : real, domRate : real, expiry : real, fixedFxRate : real, forDivYield : real, forRate : real, fxCorr : real, fxVol : real, kind : Instrument.call_put, spot : real, strike : real} -> greeks` |
| val | [`spread`](../sig/OPTION_PRICING.md#val-spread) | `{corr : real, divYield1 : real, divYield2 : real, expiry : real, kind : Instrument.call_put, method : spread_method, rate : real, spot1 : real, spot2 : real, strike : real, vol1 : real, vol2 : real} -> real` |
| val | [`supershare`](../sig/OPTION_PRICING.md#val-supershare) | `{divYield : real, expiry : real, lowerStrike : real, rate : real, spot : real, upperStrike : real, vol : real} -> greeks` |

---

<sub>Generated by runedoc from lib/finance/option\_pricing.sml; do not edit.</sub>
