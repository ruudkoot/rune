# structure NagS30

[NAG Compatibility: Financial Option Pricing (S30)](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagS30**

|  |  |
| --- | --- |
| Signature | [`NAG_S30`](../sig/NAG_S30.md) |
| Status | required |
| Members | 92 |
| Tests | not listed |
| Source | [lib/compat/nag/finance/nag\_s30.sml](../../../../../lib/compat/nag/finance/nag_s30.sml) |

## Synopsis

```sml
structure NagS30 :> NAG_S30
```

NAG Mark 31.1 Chapter S30 financial option pricing compatibility facade.

## Members

What each means is on [`NAG_S30`](../sig/NAG_S30.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`barrier_kind`](../sig/NAG_S30.md#type-barrier_kind) | `OptionPricing.barrier_kind` |
| type | [`bates_params`](../sig/NAG_S30.md#type-bates_params) | `{jumpMean : real, jumpVol : real, kappa : real, lambda : real, rho : real, theta : real, v0 : real, xi : real}` |
| type | [`call_put`](../sig/NAG_S30.md#type-call_put) | `Instrument.call_put` |
| type | [`chooser_kind`](../sig/NAG_S30.md#type-chooser_kind) | `OptionPricing.chooser_kind` |
| type | [`compound_kind`](../sig/NAG_S30.md#type-compound_kind) | `OptionPricing.compound_kind` |
| type | [`curran_result`](../sig/NAG_S30.md#type-curran_result) | `{lowerBound : real, price : real, upperBound : real}` |
| type | [`double_barrier_kind`](../sig/NAG_S30.md#type-double_barrier_kind) | `OptionPricing.double_barrier_kind` |
| type | [`exchange_greeks`](../sig/NAG_S30.md#type-exchange_greeks) | `{crossGamma : real, delta1 : real, delta2 : real, gamma1 : real, gamma2 : real, price : real, theta : real, vega1 : real, vega2 : real}` |
| type | [`greeks`](../sig/NAG_S30.md#type-greeks) | `{delta : real, gamma : real, price : real, rho : real, theta : real, vanna : real, vega : real, volga : real}` |
| type | [`heston_calibration_result`](../sig/NAG_S30.md#type-heston_calibration_result) | `{converged : bool, iterations : int, maxAbsError : real, params : heston_params, rmse : real}` |
| type | [`heston_params`](../sig/NAG_S30.md#type-heston_params) | `{kappa : real, rho : real, theta : real, v0 : real, xi : real}` |
| type | [`heston_quote`](../sig/NAG_S30.md#type-heston_quote) | `{expiry : real, kind : Instrument.call_put, marketPrice : real, strike : real, weight : real}` |
| type | [`heston_segment`](../sig/NAG_S30.md#type-heston_segment) | `{endTime : real, kappa : real, rho : real, theta : real, xi : real}` |
| type | [`lookback_kind`](../sig/NAG_S30.md#type-lookback_kind) | `OptionPricing.lookback_kind` |
| type | [`merton_jump_params`](../sig/NAG_S30.md#type-merton_jump_params) | `{jumpMean : real, jumpVol : real, lambda : real, vol : real}` |
| type | [`spread_method`](../sig/NAG_S30.md#type-spread_method) | `OptionPricing.spread_method` |
| type | [`tree_method`](../sig/NAG_S30.md#type-tree_method) | `OptionPricing.tree_method` |
| type | [`tree_result`](../sig/NAG_S30.md#type-tree_result) | `{delta : real, gamma : real, price : real, theta : real}` |
| val | [`nag_opt_amer_baw_greeks`](../sig/NAG_S30.md#val-nag_opt_amer_baw_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`nag_opt_amer_baw_price`](../sig/NAG_S30.md#val-nag_opt_amer_baw_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`nag_opt_amer_bs_greeks`](../sig/NAG_S30.md#val-nag_opt_amer_bs_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`nag_opt_amer_bs_price`](../sig/NAG_S30.md#val-nag_opt_amer_bs_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`nag_opt_amer_grid`](../sig/NAG_S30.md#val-nag_opt_amer_grid) | `{divYield : real, expiries : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, rate : real, spot : real, strikes : real Tensor.t, vol : real} -> real Tensor.t` |
| val | [`nag_opt_amer_tree`](../sig/NAG_S30.md#val-nag_opt_amer_tree) | `{divYield : real, expiry : real, kind : Instrument.call_put, method : OptionPricing.tree_method, rate : real, richardson : bool, spot : real, steps : int, strike : real, vol : real} -> tree_result` |
| val | [`nag_opt_asian_arith_curran`](../sig/NAG_S30.md#val-nag_opt_asian_arith_curran) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> curran_result` |
| val | [`nag_opt_asian_arith_price`](../sig/NAG_S30.md#val-nag_opt_asian_arith_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`nag_opt_asian_geom_greeks`](../sig/NAG_S30.md#val-nag_opt_asian_geom_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`nag_opt_asian_geom_price`](../sig/NAG_S30.md#val-nag_opt_asian_geom_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`nag_opt_barrier_discrete_greeks`](../sig/NAG_S30.md#val-nag_opt_barrier_discrete_greeks) | `{barrierKind : OptionPricing.barrier_kind, barrierLevel : real, divYield : real, expiry : real, kind : Instrument.call_put, monitoringSteps : int, rate : real, rebate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`nag_opt_barrier_greeks`](../sig/NAG_S30.md#val-nag_opt_barrier_greeks) | `{barrierKind : OptionPricing.barrier_kind, barrierLevel : real, divYield : real, expiry : real, kind : Instrument.call_put, rate : real, rebate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`nag_opt_barrier_grid`](../sig/NAG_S30.md#val-nag_opt_barrier_grid) | `{barrierKind : OptionPricing.barrier_kind, barrierLevel : real, divYield : real, expiries : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, rate : real, rebate : real, spot : real, strikes : real Tensor.t, vol : real} -> real Tensor.t` |
| val | [`nag_opt_barrier_price`](../sig/NAG_S30.md#val-nag_opt_barrier_price) | `{barrierKind : OptionPricing.barrier_kind, barrierLevel : real, divYield : real, expiry : real, kind : Instrument.call_put, rate : real, rebate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`nag_opt_bates_greeks`](../sig/NAG_S30.md#val-nag_opt_bates_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : bates_params, rate : real, spot : real, strike : real} -> greeks` |
| val | [`nag_opt_bates_price`](../sig/NAG_S30.md#val-nag_opt_bates_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : bates_params, rate : real, spot : real, strike : real} -> real` |
| val | [`nag_opt_binary_asset_greeks`](../sig/NAG_S30.md#val-nag_opt_binary_asset_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`nag_opt_binary_asset_price`](../sig/NAG_S30.md#val-nag_opt_binary_asset_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`nag_opt_binary_cash_greeks`](../sig/NAG_S30.md#val-nag_opt_binary_cash_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, payout : real, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`nag_opt_binary_cash_price`](../sig/NAG_S30.md#val-nag_opt_binary_cash_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, payout : real, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`nag_opt_bsm_greeks`](../sig/NAG_S30.md#val-nag_opt_bsm_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`nag_opt_bsm_grid`](../sig/NAG_S30.md#val-nag_opt_bsm_grid) | `{divYield : real, expiries : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, rate : real, spot : real, strikes : real Tensor.t, vol : real} -> real Tensor.t` |
| val | [`nag_opt_bsm_price`](../sig/NAG_S30.md#val-nag_opt_bsm_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`nag_opt_chooser_price`](../sig/NAG_S30.md#val-nag_opt_chooser_price) | `{choiceTime : real, chooserKind : OptionPricing.chooser_kind, divYield : real, rate : real, spot : real, vol : real} -> real` |
| val | [`nag_opt_compound_price`](../sig/NAG_S30.md#val-nag_opt_compound_price) | `{compoundKind : OptionPricing.compound_kind, divYield : real, expiry1 : real, expiry2 : real, rate : real, spot : real, strike1 : real, strike2 : real, vol : real} -> real` |
| val | [`nag_opt_double_barrier_greeks`](../sig/NAG_S30.md#val-nag_opt_double_barrier_greeks) | `{divYield : real, doubleBarrierKind : OptionPricing.double_barrier_kind, expiry : real, kind : Instrument.call_put, lowerBarrier : real, monitoringSteps : int option, rate : real, rebate : real, spot : real, strike : real, upperBarrier : real, vol : real} -> greeks` |
| val | [`nag_opt_double_barrier_price`](../sig/NAG_S30.md#val-nag_opt_double_barrier_price) | `{divYield : real, doubleBarrierKind : OptionPricing.double_barrier_kind, expiry : real, kind : Instrument.call_put, lowerBarrier : real, monitoringSteps : int option, rate : real, rebate : real, spot : real, strike : real, upperBarrier : real, vol : real} -> real` |
| val | [`nag_opt_exchange_greeks`](../sig/NAG_S30.md#val-nag_opt_exchange_greeks) | `{corr : real, divYield1 : real, divYield2 : real, expiry : real, quantity1 : real, quantity2 : real, spot1 : real, spot2 : real, vol1 : real, vol2 : real} -> exchange_greeks` |
| val | [`nag_opt_forward_start_greeks`](../sig/NAG_S30.md#val-nag_opt_forward_start_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, startTime : real, strikeRatio : real, vol : real} -> greeks` |
| val | [`nag_opt_forward_start_price`](../sig/NAG_S30.md#val-nag_opt_forward_start_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, startTime : real, strikeRatio : real, vol : real} -> real` |
| val | [`nag_opt_gap_greeks`](../sig/NAG_S30.md#val-nag_opt_gap_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, payoffStrike : real, rate : real, spot : real, triggerStrike : real, vol : real} -> greeks` |
| val | [`nag_opt_gap_price`](../sig/NAG_S30.md#val-nag_opt_gap_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, payoffStrike : real, rate : real, spot : real, triggerStrike : real, vol : real} -> real` |
| val | [`nag_opt_heston_calibrate`](../sig/NAG_S30.md#val-nag_opt_heston_calibrate) | `{divYield : real, initial : heston_params option, maxIter : int, quotes : heston_quote vector, rate : real, spot : real, tol : real} -> heston_calibration_result` |
| val | [`nag_opt_heston_greeks`](../sig/NAG_S30.md#val-nag_opt_heston_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : heston_params, rate : real, spot : real, strike : real} -> greeks` |
| val | [`nag_opt_heston_grid`](../sig/NAG_S30.md#val-nag_opt_heston_grid) | `{divYield : real, expiries : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, params : heston_params, rate : real, spot : real, strikes : real Tensor.t} -> real Tensor.t` |
| val | [`nag_opt_heston_price`](../sig/NAG_S30.md#val-nag_opt_heston_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : heston_params, rate : real, spot : real, strike : real} -> real` |
| val | [`nag_opt_heston_term_greeks`](../sig/NAG_S30.md#val-nag_opt_heston_term_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, segments : heston_segment vector, spot : real, strike : real, v0 : real} -> greeks` |
| val | [`nag_opt_heston_term_price`](../sig/NAG_S30.md#val-nag_opt_heston_term_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, segments : heston_segment vector, spot : real, strike : real, v0 : real} -> real` |
| val | [`nag_opt_implied_vol_black`](../sig/NAG_S30.md#val-nag_opt_implied_vol_black) | `{discountFactor : real, expiry : real, forward : real, kind : Instrument.call_put, strike : real, targetPrice : real} -> real` |
| val | [`nag_opt_implied_vol_black_grid`](../sig/NAG_S30.md#val-nag_opt_implied_vol_black_grid) | `{discountFactors : real Tensor.t, expiries : real Tensor.t, forwards : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, strikes : real Tensor.t, targetPrices : real Tensor.t} -> real Tensor.t` |
| val | [`nag_opt_implied_vol_normal`](../sig/NAG_S30.md#val-nag_opt_implied_vol_normal) | `{discountFactor : real, expiry : real, forward : real, kind : Instrument.call_put, strike : real, targetPrice : real} -> real` |
| val | [`nag_opt_implied_vol_normal_grid`](../sig/NAG_S30.md#val-nag_opt_implied_vol_normal_grid) | `{discountFactors : real Tensor.t, expiries : real Tensor.t, forwards : real Tensor.t, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, strikes : real Tensor.t, targetPrices : real Tensor.t} -> real Tensor.t` |
| val | [`nag_opt_jumpdiff_greeks`](../sig/NAG_S30.md#val-nag_opt_jumpdiff_greeks) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : merton_jump_params, rate : real, spot : real, strike : real} -> greeks` |
| val | [`nag_opt_jumpdiff_price`](../sig/NAG_S30.md#val-nag_opt_jumpdiff_price) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : merton_jump_params, rate : real, spot : real, strike : real} -> real` |
| val | [`nag_opt_lookback_fl_greeks`](../sig/NAG_S30.md#val-nag_opt_lookback_fl_greeks) | `{divYield : real, expiry : real, extremum : real, kind : Instrument.call_put, rate : real, spot : real, vol : real} -> greeks` |
| val | [`nag_opt_lookback_fl_price`](../sig/NAG_S30.md#val-nag_opt_lookback_fl_price) | `{divYield : real, expiry : real, extremum : real, kind : Instrument.call_put, rate : real, spot : real, vol : real} -> real` |
| val | [`nag_opt_lookback_fx_greeks`](../sig/NAG_S30.md#val-nag_opt_lookback_fx_greeks) | `{divYield : real, expiry : real, extremum : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`nag_opt_lookback_fx_price`](../sig/NAG_S30.md#val-nag_opt_lookback_fx_price) | `{divYield : real, expiry : real, extremum : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`nag_opt_lookback_grid`](../sig/NAG_S30.md#val-nag_opt_lookback_grid) | `{divYield : real, expiries : real Tensor.t, extremum : real, kind : Instrument.call_put, limits : {maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int}, lookbackKind : OptionPricing.lookback_kind, rate : real, spot : real, strikes : real Tensor.t, vol : real} -> real Tensor.t` |
| val | [`nag_opt_quanto_greeks`](../sig/NAG_S30.md#val-nag_opt_quanto_greeks) | `{assetVol : real, domRate : real, expiry : real, fixedFxRate : real, forDivYield : real, forRate : real, fxCorr : real, fxVol : real, kind : Instrument.call_put, spot : real, strike : real} -> greeks` |
| val | [`nag_opt_quanto_price`](../sig/NAG_S30.md#val-nag_opt_quanto_price) | `{assetVol : real, domRate : real, expiry : real, fixedFxRate : real, forDivYield : real, forRate : real, fxCorr : real, fxVol : real, kind : Instrument.call_put, spot : real, strike : real} -> real` |
| val | [`nag_opt_spread_price`](../sig/NAG_S30.md#val-nag_opt_spread_price) | `{corr : real, divYield1 : real, divYield2 : real, expiry : real, kind : Instrument.call_put, method : OptionPricing.spread_method, rate : real, spot1 : real, spot2 : real, strike : real, vol1 : real, vol2 : real} -> real` |
| val | [`nag_opt_supershare_price`](../sig/NAG_S30.md#val-nag_opt_supershare_price) | `{divYield : real, expiry : real, lowerStrike : real, rate : real, spot : real, upperStrike : real, vol : real} -> real` |
| val | [`s30aa`](../sig/NAG_S30.md#val-s30aa) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`s30ab`](../sig/NAG_S30.md#val-s30ab) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`s30ba`](../sig/NAG_S30.md#val-s30ba) | `{divYield : real, expiry : real, extremum : real, kind : Instrument.call_put, rate : real, spot : real, vol : real} -> real` |
| val | [`s30bb`](../sig/NAG_S30.md#val-s30bb) | `{divYield : real, expiry : real, extremum : real, kind : Instrument.call_put, rate : real, spot : real, vol : real} -> greeks` |
| val | [`s30bc`](../sig/NAG_S30.md#val-s30bc) | `{divYield : real, expiry : real, extremum : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`s30bd`](../sig/NAG_S30.md#val-s30bd) | `{divYield : real, expiry : real, extremum : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`s30ca`](../sig/NAG_S30.md#val-s30ca) | `{divYield : real, expiry : real, kind : Instrument.call_put, payout : real, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`s30cb`](../sig/NAG_S30.md#val-s30cb) | `{divYield : real, expiry : real, kind : Instrument.call_put, payout : real, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`s30cc`](../sig/NAG_S30.md#val-s30cc) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`s30cd`](../sig/NAG_S30.md#val-s30cd) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`s30fa`](../sig/NAG_S30.md#val-s30fa) | `{barrierKind : OptionPricing.barrier_kind, barrierLevel : real, divYield : real, expiry : real, kind : Instrument.call_put, rate : real, rebate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`s30fb`](../sig/NAG_S30.md#val-s30fb) | `{barrierKind : OptionPricing.barrier_kind, barrierLevel : real, divYield : real, expiry : real, kind : Instrument.call_put, rate : real, rebate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`s30ja`](../sig/NAG_S30.md#val-s30ja) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : merton_jump_params, rate : real, spot : real, strike : real} -> real` |
| val | [`s30jb`](../sig/NAG_S30.md#val-s30jb) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : merton_jump_params, rate : real, spot : real, strike : real} -> greeks` |
| val | [`s30na`](../sig/NAG_S30.md#val-s30na) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : heston_params, rate : real, spot : real, strike : real} -> real` |
| val | [`s30nb`](../sig/NAG_S30.md#val-s30nb) | `{divYield : real, expiry : real, kind : Instrument.call_put, params : heston_params, rate : real, spot : real, strike : real} -> greeks` |
| val | [`s30nc`](../sig/NAG_S30.md#val-s30nc) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, segments : heston_segment vector, spot : real, strike : real, v0 : real} -> real` |
| val | [`s30qc`](../sig/NAG_S30.md#val-s30qc) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`s30qd`](../sig/NAG_S30.md#val-s30qd) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |
| val | [`s30sa`](../sig/NAG_S30.md#val-s30sa) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> real` |
| val | [`s30sb`](../sig/NAG_S30.md#val-s30sb) | `{divYield : real, expiry : real, kind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> greeks` |

---

<sub>Generated by runedoc from lib/compat/nag/finance/nag\_s30.sml; do not edit.</sub>
