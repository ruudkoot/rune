# signature NAG_S30

[NAG Compatibility: Financial Option Pricing (S30)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_S30**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 92 of 92 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/finance/nag\_s30\_sig.sml](../../../../../lib/compat/nag/finance/nag_s30_sig.sml) |

## Synopsis

```sml
signature NAG_S30
structure NagS30 :> NAG_S30
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagS30`](../str/NagS30.md) | NAG Mark 31.1 Chapter S30 financial option pricing compatibility facade. | [lib/compat/nag/finance/nag\_s30.sml](../../../../../lib/compat/nag/finance/nag_s30.sml) |

NAG Mark 31.1 Chapter `S30` financial option pricing compatibility facade.

Shallow delegation over [`OptionPricing`](../../../finance/str/OptionPricing.md) exposing canonical NAG `S30` short
names ([`s30aa`](#val-s30aa)..[`s30sb`](#val-s30sb)) and descriptive `nag_opt_*` long-name aliases.

**Equivalents** NAG Mark 31.1 `S30` ([`s30aa`](#val-s30aa), [`s30ab`](#val-s30ab), [`s30ba`](#val-s30ba)..[`s30bd`](#val-s30bd),
[`s30ca`](#val-s30ca)..[`s30cd`](#val-s30cd), [`s30fa`](#val-s30fa), [`s30fb`](#val-s30fb), [`s30ja`](#val-s30ja), [`s30jb`](#val-s30jb), [`s30na`](#val-s30na)..[`s30nc`](#val-s30nc),
[`s30qc`](#val-s30qc), [`s30qd`](#val-s30qd), [`s30sa`](#val-s30sa), [`s30sb`](#val-s30sb)).

## Contents

[Re-exported domain types](#re-exported-domain-types) &middot;
[Canonical NAG S30 short names](#canonical-nag-s30-short-names) &middot;
[Descriptive long-name aliases](#descriptive-long-name-aliases)

## Interface

<pre>
signature NAG_S30 =
sig
  type <a href="#type-call_put">call_put</a> = Instrument.call_put
  type <a href="#type-greeks">greeks</a> = OptionPricing.greeks
  type <a href="#type-barrier_kind">barrier_kind</a> = OptionPricing.barrier_kind
  type <a href="#type-double_barrier_kind">double_barrier_kind</a> = OptionPricing.double_barrier_kind
  type <a href="#type-lookback_kind">lookback_kind</a> = OptionPricing.lookback_kind
  type <a href="#type-heston_params">heston_params</a> = OptionPricing.heston_params
  type <a href="#type-heston_segment">heston_segment</a> = OptionPricing.heston_segment
  type <a href="#type-heston_quote">heston_quote</a> = OptionPricing.heston_quote
  type <a href="#type-heston_calibration_result">heston_calibration_result</a> = OptionPricing.heston_calibration_result
  type <a href="#type-merton_jump_params">merton_jump_params</a> = OptionPricing.merton_jump_params
  type <a href="#type-bates_params">bates_params</a> = OptionPricing.bates_params
  type <a href="#type-tree_method">tree_method</a> = OptionPricing.tree_method
  type <a href="#type-tree_result">tree_result</a> = OptionPricing.tree_result
  type <a href="#type-curran_result">curran_result</a> = OptionPricing.curran_result
  type <a href="#type-chooser_kind">chooser_kind</a> = OptionPricing.chooser_kind
  type <a href="#type-compound_kind">compound_kind</a> = OptionPricing.compound_kind
  type <a href="#type-spread_method">spread_method</a> = OptionPricing.spread_method
  type <a href="#type-exchange_greeks">exchange_greeks</a> = OptionPricing.exchange_greeks
  val <a href="#val-s30aa">s30aa</a> : {
    <a href="#fld-s30aa.kind">kind</a> : call_put,
    <a href="#fld-s30aa.spot">spot</a> : real,
    <a href="#fld-s30aa.strike">strike</a> : real,
    <a href="#fld-s30aa.rate">rate</a> : real,
    <a href="#fld-s30aa.divyield">divYield</a> : real,
    <a href="#fld-s30aa.vol">vol</a> : real,
    <a href="#fld-s30aa.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-s30ab">s30ab</a> : {
    <a href="#fld-s30ab.kind">kind</a> : call_put,
    <a href="#fld-s30ab.spot">spot</a> : real,
    <a href="#fld-s30ab.strike">strike</a> : real,
    <a href="#fld-s30ab.rate">rate</a> : real,
    <a href="#fld-s30ab.divyield">divYield</a> : real,
    <a href="#fld-s30ab.vol">vol</a> : real,
    <a href="#fld-s30ab.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-s30ba">s30ba</a> : {
    <a href="#fld-s30ba.kind">kind</a> : call_put,
    <a href="#fld-s30ba.spot">spot</a> : real,
    <a href="#fld-s30ba.extremum">extremum</a> : real,
    <a href="#fld-s30ba.rate">rate</a> : real,
    <a href="#fld-s30ba.divyield">divYield</a> : real,
    <a href="#fld-s30ba.vol">vol</a> : real,
    <a href="#fld-s30ba.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-s30bb">s30bb</a> : {
    <a href="#fld-s30bb.kind">kind</a> : call_put,
    <a href="#fld-s30bb.spot">spot</a> : real,
    <a href="#fld-s30bb.extremum">extremum</a> : real,
    <a href="#fld-s30bb.rate">rate</a> : real,
    <a href="#fld-s30bb.divyield">divYield</a> : real,
    <a href="#fld-s30bb.vol">vol</a> : real,
    <a href="#fld-s30bb.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-s30bc">s30bc</a> : {
    <a href="#fld-s30bc.kind">kind</a> : call_put,
    <a href="#fld-s30bc.spot">spot</a> : real,
    <a href="#fld-s30bc.strike">strike</a> : real,
    <a href="#fld-s30bc.extremum">extremum</a> : real,
    <a href="#fld-s30bc.rate">rate</a> : real,
    <a href="#fld-s30bc.divyield">divYield</a> : real,
    <a href="#fld-s30bc.vol">vol</a> : real,
    <a href="#fld-s30bc.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-s30bd">s30bd</a> : {
    <a href="#fld-s30bd.kind">kind</a> : call_put,
    <a href="#fld-s30bd.spot">spot</a> : real,
    <a href="#fld-s30bd.strike">strike</a> : real,
    <a href="#fld-s30bd.extremum">extremum</a> : real,
    <a href="#fld-s30bd.rate">rate</a> : real,
    <a href="#fld-s30bd.divyield">divYield</a> : real,
    <a href="#fld-s30bd.vol">vol</a> : real,
    <a href="#fld-s30bd.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-s30ca">s30ca</a> : {
    <a href="#fld-s30ca.kind">kind</a> : call_put,
    <a href="#fld-s30ca.payout">payout</a> : real,
    <a href="#fld-s30ca.spot">spot</a> : real,
    <a href="#fld-s30ca.strike">strike</a> : real,
    <a href="#fld-s30ca.rate">rate</a> : real,
    <a href="#fld-s30ca.divyield">divYield</a> : real,
    <a href="#fld-s30ca.vol">vol</a> : real,
    <a href="#fld-s30ca.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-s30cb">s30cb</a> : {
    <a href="#fld-s30cb.kind">kind</a> : call_put,
    <a href="#fld-s30cb.payout">payout</a> : real,
    <a href="#fld-s30cb.spot">spot</a> : real,
    <a href="#fld-s30cb.strike">strike</a> : real,
    <a href="#fld-s30cb.rate">rate</a> : real,
    <a href="#fld-s30cb.divyield">divYield</a> : real,
    <a href="#fld-s30cb.vol">vol</a> : real,
    <a href="#fld-s30cb.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-s30cc">s30cc</a> : {
    <a href="#fld-s30cc.kind">kind</a> : call_put,
    <a href="#fld-s30cc.spot">spot</a> : real,
    <a href="#fld-s30cc.strike">strike</a> : real,
    <a href="#fld-s30cc.rate">rate</a> : real,
    <a href="#fld-s30cc.divyield">divYield</a> : real,
    <a href="#fld-s30cc.vol">vol</a> : real,
    <a href="#fld-s30cc.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-s30cd">s30cd</a> : {
    <a href="#fld-s30cd.kind">kind</a> : call_put,
    <a href="#fld-s30cd.spot">spot</a> : real,
    <a href="#fld-s30cd.strike">strike</a> : real,
    <a href="#fld-s30cd.rate">rate</a> : real,
    <a href="#fld-s30cd.divyield">divYield</a> : real,
    <a href="#fld-s30cd.vol">vol</a> : real,
    <a href="#fld-s30cd.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-s30fa">s30fa</a> : {
    <a href="#fld-s30fa.kind">kind</a> : call_put,
    <a href="#fld-s30fa.barrierkind">barrierKind</a> : barrier_kind,
    <a href="#fld-s30fa.spot">spot</a> : real,
    <a href="#fld-s30fa.strike">strike</a> : real,
    <a href="#fld-s30fa.barrierlevel">barrierLevel</a> : real,
    <a href="#fld-s30fa.rebate">rebate</a> : real,
    <a href="#fld-s30fa.rate">rate</a> : real,
    <a href="#fld-s30fa.divyield">divYield</a> : real,
    <a href="#fld-s30fa.vol">vol</a> : real,
    <a href="#fld-s30fa.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-s30fb">s30fb</a> : {
    <a href="#fld-s30fb.kind">kind</a> : call_put,
    <a href="#fld-s30fb.barrierkind">barrierKind</a> : barrier_kind,
    <a href="#fld-s30fb.spot">spot</a> : real,
    <a href="#fld-s30fb.strike">strike</a> : real,
    <a href="#fld-s30fb.barrierlevel">barrierLevel</a> : real,
    <a href="#fld-s30fb.rebate">rebate</a> : real,
    <a href="#fld-s30fb.rate">rate</a> : real,
    <a href="#fld-s30fb.divyield">divYield</a> : real,
    <a href="#fld-s30fb.vol">vol</a> : real,
    <a href="#fld-s30fb.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-s30ja">s30ja</a> : {
    <a href="#fld-s30ja.kind">kind</a> : call_put,
    <a href="#fld-s30ja.spot">spot</a> : real,
    <a href="#fld-s30ja.strike">strike</a> : real,
    <a href="#fld-s30ja.rate">rate</a> : real,
    <a href="#fld-s30ja.divyield">divYield</a> : real,
    <a href="#fld-s30ja.expiry">expiry</a> : real,
    <a href="#fld-s30ja.params">params</a> : merton_jump_params
  } -&gt; real
  val <a href="#val-s30jb">s30jb</a> : {
    <a href="#fld-s30jb.kind">kind</a> : call_put,
    <a href="#fld-s30jb.spot">spot</a> : real,
    <a href="#fld-s30jb.strike">strike</a> : real,
    <a href="#fld-s30jb.rate">rate</a> : real,
    <a href="#fld-s30jb.divyield">divYield</a> : real,
    <a href="#fld-s30jb.expiry">expiry</a> : real,
    <a href="#fld-s30jb.params">params</a> : merton_jump_params
  } -&gt; greeks
  val <a href="#val-s30na">s30na</a> : {
    <a href="#fld-s30na.kind">kind</a> : call_put,
    <a href="#fld-s30na.spot">spot</a> : real,
    <a href="#fld-s30na.strike">strike</a> : real,
    <a href="#fld-s30na.rate">rate</a> : real,
    <a href="#fld-s30na.divyield">divYield</a> : real,
    <a href="#fld-s30na.expiry">expiry</a> : real,
    <a href="#fld-s30na.params">params</a> : heston_params
  } -&gt; real
  val <a href="#val-s30nb">s30nb</a> : {
    <a href="#fld-s30nb.kind">kind</a> : call_put,
    <a href="#fld-s30nb.spot">spot</a> : real,
    <a href="#fld-s30nb.strike">strike</a> : real,
    <a href="#fld-s30nb.rate">rate</a> : real,
    <a href="#fld-s30nb.divyield">divYield</a> : real,
    <a href="#fld-s30nb.expiry">expiry</a> : real,
    <a href="#fld-s30nb.params">params</a> : heston_params
  } -&gt; greeks
  val <a href="#val-s30nc">s30nc</a> : {
    <a href="#fld-s30nc.kind">kind</a> : call_put,
    <a href="#fld-s30nc.spot">spot</a> : real,
    <a href="#fld-s30nc.strike">strike</a> : real,
    <a href="#fld-s30nc.rate">rate</a> : real,
    <a href="#fld-s30nc.divyield">divYield</a> : real,
    <a href="#fld-s30nc.expiry">expiry</a> : real,
    <a href="#fld-s30nc.v0">v0</a> : real,
    <a href="#fld-s30nc.segments">segments</a> : heston_segment vector
  } -&gt; real
  val <a href="#val-s30qc">s30qc</a> : {
    <a href="#fld-s30qc.kind">kind</a> : call_put,
    <a href="#fld-s30qc.spot">spot</a> : real,
    <a href="#fld-s30qc.strike">strike</a> : real,
    <a href="#fld-s30qc.rate">rate</a> : real,
    <a href="#fld-s30qc.divyield">divYield</a> : real,
    <a href="#fld-s30qc.vol">vol</a> : real,
    <a href="#fld-s30qc.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-s30qd">s30qd</a> : {
    <a href="#fld-s30qd.kind">kind</a> : call_put,
    <a href="#fld-s30qd.spot">spot</a> : real,
    <a href="#fld-s30qd.strike">strike</a> : real,
    <a href="#fld-s30qd.rate">rate</a> : real,
    <a href="#fld-s30qd.divyield">divYield</a> : real,
    <a href="#fld-s30qd.vol">vol</a> : real,
    <a href="#fld-s30qd.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-s30sa">s30sa</a> : {
    <a href="#fld-s30sa.kind">kind</a> : call_put,
    <a href="#fld-s30sa.spot">spot</a> : real,
    <a href="#fld-s30sa.strike">strike</a> : real,
    <a href="#fld-s30sa.rate">rate</a> : real,
    <a href="#fld-s30sa.divyield">divYield</a> : real,
    <a href="#fld-s30sa.vol">vol</a> : real,
    <a href="#fld-s30sa.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-s30sb">s30sb</a> : {
    <a href="#fld-s30sb.kind">kind</a> : call_put,
    <a href="#fld-s30sb.spot">spot</a> : real,
    <a href="#fld-s30sb.strike">strike</a> : real,
    <a href="#fld-s30sb.rate">rate</a> : real,
    <a href="#fld-s30sb.divyield">divYield</a> : real,
    <a href="#fld-s30sb.vol">vol</a> : real,
    <a href="#fld-s30sb.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_bsm_price">nag_opt_bsm_price</a> : {
    <a href="#fld-nag_opt_bsm_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_bsm_price.spot">spot</a> : real, <a href="#fld-nag_opt_bsm_price.strike">strike</a> : real, <a href="#fld-nag_opt_bsm_price.rate">rate</a> : real,
    <a href="#fld-nag_opt_bsm_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_bsm_price.vol">vol</a> : real, <a href="#fld-nag_opt_bsm_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_bsm_greeks">nag_opt_bsm_greeks</a> : {
    <a href="#fld-nag_opt_bsm_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_bsm_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_bsm_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_bsm_greeks.rate">rate</a> : real,
    <a href="#fld-nag_opt_bsm_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_bsm_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_bsm_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_bsm_grid">nag_opt_bsm_grid</a> : {
    <a href="#fld-nag_opt_bsm_grid.limits">limits</a> : FinanceLimits.t, <a href="#fld-nag_opt_bsm_grid.kind">kind</a> : call_put, <a href="#fld-nag_opt_bsm_grid.spot">spot</a> : real,
    <a href="#fld-nag_opt_bsm_grid.strikes">strikes</a> : Tensor.f64, <a href="#fld-nag_opt_bsm_grid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-nag_opt_bsm_grid.rate">rate</a> : real, <a href="#fld-nag_opt_bsm_grid.divyield">divYield</a> : real, <a href="#fld-nag_opt_bsm_grid.vol">vol</a> : real
  } -&gt; Tensor.f64
  val <a href="#val-nag_opt_lookback_fl_price">nag_opt_lookback_fl_price</a> : {
    <a href="#fld-nag_opt_lookback_fl_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_lookback_fl_price.spot">spot</a> : real, <a href="#fld-nag_opt_lookback_fl_price.extremum">extremum</a> : real,
    <a href="#fld-nag_opt_lookback_fl_price.rate">rate</a> : real, <a href="#fld-nag_opt_lookback_fl_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_lookback_fl_price.vol">vol</a> : real, <a href="#fld-nag_opt_lookback_fl_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_lookback_fl_greeks">nag_opt_lookback_fl_greeks</a> : {
    <a href="#fld-nag_opt_lookback_fl_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_lookback_fl_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_lookback_fl_greeks.extremum">extremum</a> : real,
    <a href="#fld-nag_opt_lookback_fl_greeks.rate">rate</a> : real, <a href="#fld-nag_opt_lookback_fl_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_lookback_fl_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_lookback_fl_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_lookback_fx_price">nag_opt_lookback_fx_price</a> : {
    <a href="#fld-nag_opt_lookback_fx_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_lookback_fx_price.spot">spot</a> : real, <a href="#fld-nag_opt_lookback_fx_price.strike">strike</a> : real, <a href="#fld-nag_opt_lookback_fx_price.extremum">extremum</a> : real,
    <a href="#fld-nag_opt_lookback_fx_price.rate">rate</a> : real, <a href="#fld-nag_opt_lookback_fx_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_lookback_fx_price.vol">vol</a> : real, <a href="#fld-nag_opt_lookback_fx_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_lookback_fx_greeks">nag_opt_lookback_fx_greeks</a> : {
    <a href="#fld-nag_opt_lookback_fx_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_lookback_fx_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_lookback_fx_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_lookback_fx_greeks.extremum">extremum</a> : real,
    <a href="#fld-nag_opt_lookback_fx_greeks.rate">rate</a> : real, <a href="#fld-nag_opt_lookback_fx_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_lookback_fx_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_lookback_fx_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_lookback_grid">nag_opt_lookback_grid</a> : {
    <a href="#fld-nag_opt_lookback_grid.limits">limits</a> : FinanceLimits.t, <a href="#fld-nag_opt_lookback_grid.kind">kind</a> : call_put, <a href="#fld-nag_opt_lookback_grid.lookbackkind">lookbackKind</a> : lookback_kind,
    <a href="#fld-nag_opt_lookback_grid.spot">spot</a> : real, <a href="#fld-nag_opt_lookback_grid.strikes">strikes</a> : Tensor.f64, <a href="#fld-nag_opt_lookback_grid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-nag_opt_lookback_grid.extremum">extremum</a> : real, <a href="#fld-nag_opt_lookback_grid.rate">rate</a> : real, <a href="#fld-nag_opt_lookback_grid.divyield">divYield</a> : real, <a href="#fld-nag_opt_lookback_grid.vol">vol</a> : real
  } -&gt; Tensor.f64
  val <a href="#val-nag_opt_binary_cash_price">nag_opt_binary_cash_price</a> : {
    <a href="#fld-nag_opt_binary_cash_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_binary_cash_price.payout">payout</a> : real, <a href="#fld-nag_opt_binary_cash_price.spot">spot</a> : real, <a href="#fld-nag_opt_binary_cash_price.strike">strike</a> : real,
    <a href="#fld-nag_opt_binary_cash_price.rate">rate</a> : real, <a href="#fld-nag_opt_binary_cash_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_binary_cash_price.vol">vol</a> : real, <a href="#fld-nag_opt_binary_cash_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_binary_cash_greeks">nag_opt_binary_cash_greeks</a> : {
    <a href="#fld-nag_opt_binary_cash_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_binary_cash_greeks.payout">payout</a> : real, <a href="#fld-nag_opt_binary_cash_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_binary_cash_greeks.strike">strike</a> : real,
    <a href="#fld-nag_opt_binary_cash_greeks.rate">rate</a> : real, <a href="#fld-nag_opt_binary_cash_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_binary_cash_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_binary_cash_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_binary_asset_price">nag_opt_binary_asset_price</a> : {
    <a href="#fld-nag_opt_binary_asset_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_binary_asset_price.spot">spot</a> : real, <a href="#fld-nag_opt_binary_asset_price.strike">strike</a> : real,
    <a href="#fld-nag_opt_binary_asset_price.rate">rate</a> : real, <a href="#fld-nag_opt_binary_asset_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_binary_asset_price.vol">vol</a> : real, <a href="#fld-nag_opt_binary_asset_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_binary_asset_greeks">nag_opt_binary_asset_greeks</a> : {
    <a href="#fld-nag_opt_binary_asset_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_binary_asset_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_binary_asset_greeks.strike">strike</a> : real,
    <a href="#fld-nag_opt_binary_asset_greeks.rate">rate</a> : real, <a href="#fld-nag_opt_binary_asset_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_binary_asset_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_binary_asset_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_gap_price">nag_opt_gap_price</a> : {
    <a href="#fld-nag_opt_gap_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_gap_price.spot">spot</a> : real, <a href="#fld-nag_opt_gap_price.payoffstrike">payoffStrike</a> : real, <a href="#fld-nag_opt_gap_price.triggerstrike">triggerStrike</a> : real,
    <a href="#fld-nag_opt_gap_price.rate">rate</a> : real, <a href="#fld-nag_opt_gap_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_gap_price.vol">vol</a> : real, <a href="#fld-nag_opt_gap_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_gap_greeks">nag_opt_gap_greeks</a> : {
    <a href="#fld-nag_opt_gap_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_gap_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_gap_greeks.payoffstrike">payoffStrike</a> : real, <a href="#fld-nag_opt_gap_greeks.triggerstrike">triggerStrike</a> : real,
    <a href="#fld-nag_opt_gap_greeks.rate">rate</a> : real, <a href="#fld-nag_opt_gap_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_gap_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_gap_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_supershare_price">nag_opt_supershare_price</a> : {
    <a href="#fld-nag_opt_supershare_price.spot">spot</a> : real, <a href="#fld-nag_opt_supershare_price.lowerstrike">lowerStrike</a> : real, <a href="#fld-nag_opt_supershare_price.upperstrike">upperStrike</a> : real,
    <a href="#fld-nag_opt_supershare_price.rate">rate</a> : real, <a href="#fld-nag_opt_supershare_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_supershare_price.vol">vol</a> : real, <a href="#fld-nag_opt_supershare_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_barrier_price">nag_opt_barrier_price</a> : {
    <a href="#fld-nag_opt_barrier_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_barrier_price.barrierkind">barrierKind</a> : barrier_kind, <a href="#fld-nag_opt_barrier_price.spot">spot</a> : real, <a href="#fld-nag_opt_barrier_price.strike">strike</a> : real,
    <a href="#fld-nag_opt_barrier_price.barrierlevel">barrierLevel</a> : real, <a href="#fld-nag_opt_barrier_price.rebate">rebate</a> : real, <a href="#fld-nag_opt_barrier_price.rate">rate</a> : real, <a href="#fld-nag_opt_barrier_price.divyield">divYield</a> : real,
    <a href="#fld-nag_opt_barrier_price.vol">vol</a> : real, <a href="#fld-nag_opt_barrier_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_barrier_greeks">nag_opt_barrier_greeks</a> : {
    <a href="#fld-nag_opt_barrier_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_barrier_greeks.barrierkind">barrierKind</a> : barrier_kind, <a href="#fld-nag_opt_barrier_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_barrier_greeks.strike">strike</a> : real,
    <a href="#fld-nag_opt_barrier_greeks.barrierlevel">barrierLevel</a> : real, <a href="#fld-nag_opt_barrier_greeks.rebate">rebate</a> : real, <a href="#fld-nag_opt_barrier_greeks.rate">rate</a> : real, <a href="#fld-nag_opt_barrier_greeks.divyield">divYield</a> : real,
    <a href="#fld-nag_opt_barrier_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_barrier_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_barrier_discrete_greeks">nag_opt_barrier_discrete_greeks</a> : {
    <a href="#fld-nag_opt_barrier_discrete_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_barrier_discrete_greeks.barrierkind">barrierKind</a> : barrier_kind, <a href="#fld-nag_opt_barrier_discrete_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_barrier_discrete_greeks.strike">strike</a> : real,
    <a href="#fld-nag_opt_barrier_discrete_greeks.barrierlevel">barrierLevel</a> : real, <a href="#fld-nag_opt_barrier_discrete_greeks.rebate">rebate</a> : real, <a href="#fld-nag_opt_barrier_discrete_greeks.monitoringsteps">monitoringSteps</a> : int,
    <a href="#fld-nag_opt_barrier_discrete_greeks.rate">rate</a> : real, <a href="#fld-nag_opt_barrier_discrete_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_barrier_discrete_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_barrier_discrete_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_barrier_grid">nag_opt_barrier_grid</a> : {
    <a href="#fld-nag_opt_barrier_grid.limits">limits</a> : FinanceLimits.t, <a href="#fld-nag_opt_barrier_grid.kind">kind</a> : call_put, <a href="#fld-nag_opt_barrier_grid.barrierkind">barrierKind</a> : barrier_kind,
    <a href="#fld-nag_opt_barrier_grid.spot">spot</a> : real, <a href="#fld-nag_opt_barrier_grid.strikes">strikes</a> : Tensor.f64, <a href="#fld-nag_opt_barrier_grid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-nag_opt_barrier_grid.barrierlevel">barrierLevel</a> : real, <a href="#fld-nag_opt_barrier_grid.rebate">rebate</a> : real, <a href="#fld-nag_opt_barrier_grid.rate">rate</a> : real, <a href="#fld-nag_opt_barrier_grid.divyield">divYield</a> : real, <a href="#fld-nag_opt_barrier_grid.vol">vol</a> : real
  } -&gt; Tensor.f64
  val <a href="#val-nag_opt_double_barrier_price">nag_opt_double_barrier_price</a> : {
    <a href="#fld-nag_opt_double_barrier_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_double_barrier_price.doublebarrierkind">doubleBarrierKind</a> : double_barrier_kind,
    <a href="#fld-nag_opt_double_barrier_price.spot">spot</a> : real, <a href="#fld-nag_opt_double_barrier_price.strike">strike</a> : real, <a href="#fld-nag_opt_double_barrier_price.lowerbarrier">lowerBarrier</a> : real, <a href="#fld-nag_opt_double_barrier_price.upperbarrier">upperBarrier</a> : real,
    <a href="#fld-nag_opt_double_barrier_price.rebate">rebate</a> : real, <a href="#fld-nag_opt_double_barrier_price.monitoringsteps">monitoringSteps</a> : int option,
    <a href="#fld-nag_opt_double_barrier_price.rate">rate</a> : real, <a href="#fld-nag_opt_double_barrier_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_double_barrier_price.vol">vol</a> : real, <a href="#fld-nag_opt_double_barrier_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_double_barrier_greeks">nag_opt_double_barrier_greeks</a> : {
    <a href="#fld-nag_opt_double_barrier_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_double_barrier_greeks.doublebarrierkind">doubleBarrierKind</a> : double_barrier_kind,
    <a href="#fld-nag_opt_double_barrier_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_double_barrier_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_double_barrier_greeks.lowerbarrier">lowerBarrier</a> : real, <a href="#fld-nag_opt_double_barrier_greeks.upperbarrier">upperBarrier</a> : real,
    <a href="#fld-nag_opt_double_barrier_greeks.rebate">rebate</a> : real, <a href="#fld-nag_opt_double_barrier_greeks.monitoringsteps">monitoringSteps</a> : int option,
    <a href="#fld-nag_opt_double_barrier_greeks.rate">rate</a> : real, <a href="#fld-nag_opt_double_barrier_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_double_barrier_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_double_barrier_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_jumpdiff_price">nag_opt_jumpdiff_price</a> : {
    <a href="#fld-nag_opt_jumpdiff_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_jumpdiff_price.spot">spot</a> : real, <a href="#fld-nag_opt_jumpdiff_price.strike">strike</a> : real, <a href="#fld-nag_opt_jumpdiff_price.rate">rate</a> : real,
    <a href="#fld-nag_opt_jumpdiff_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_jumpdiff_price.expiry">expiry</a> : real, <a href="#fld-nag_opt_jumpdiff_price.params">params</a> : merton_jump_params
  } -&gt; real
  val <a href="#val-nag_opt_jumpdiff_greeks">nag_opt_jumpdiff_greeks</a> : {
    <a href="#fld-nag_opt_jumpdiff_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_jumpdiff_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_jumpdiff_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_jumpdiff_greeks.rate">rate</a> : real,
    <a href="#fld-nag_opt_jumpdiff_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_jumpdiff_greeks.expiry">expiry</a> : real, <a href="#fld-nag_opt_jumpdiff_greeks.params">params</a> : merton_jump_params
  } -&gt; greeks
  val <a href="#val-nag_opt_bates_price">nag_opt_bates_price</a> : {
    <a href="#fld-nag_opt_bates_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_bates_price.spot">spot</a> : real, <a href="#fld-nag_opt_bates_price.strike">strike</a> : real, <a href="#fld-nag_opt_bates_price.rate">rate</a> : real,
    <a href="#fld-nag_opt_bates_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_bates_price.expiry">expiry</a> : real, <a href="#fld-nag_opt_bates_price.params">params</a> : bates_params
  } -&gt; real
  val <a href="#val-nag_opt_bates_greeks">nag_opt_bates_greeks</a> : {
    <a href="#fld-nag_opt_bates_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_bates_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_bates_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_bates_greeks.rate">rate</a> : real,
    <a href="#fld-nag_opt_bates_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_bates_greeks.expiry">expiry</a> : real, <a href="#fld-nag_opt_bates_greeks.params">params</a> : bates_params
  } -&gt; greeks
  val <a href="#val-nag_opt_heston_price">nag_opt_heston_price</a> : {
    <a href="#fld-nag_opt_heston_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_heston_price.spot">spot</a> : real, <a href="#fld-nag_opt_heston_price.strike">strike</a> : real, <a href="#fld-nag_opt_heston_price.rate">rate</a> : real,
    <a href="#fld-nag_opt_heston_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_heston_price.expiry">expiry</a> : real, <a href="#fld-nag_opt_heston_price.params">params</a> : heston_params
  } -&gt; real
  val <a href="#val-nag_opt_heston_greeks">nag_opt_heston_greeks</a> : {
    <a href="#fld-nag_opt_heston_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_heston_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_heston_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_heston_greeks.rate">rate</a> : real,
    <a href="#fld-nag_opt_heston_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_heston_greeks.expiry">expiry</a> : real, <a href="#fld-nag_opt_heston_greeks.params">params</a> : heston_params
  } -&gt; greeks
  val <a href="#val-nag_opt_heston_grid">nag_opt_heston_grid</a> : {
    <a href="#fld-nag_opt_heston_grid.limits">limits</a> : FinanceLimits.t, <a href="#fld-nag_opt_heston_grid.kind">kind</a> : call_put, <a href="#fld-nag_opt_heston_grid.spot">spot</a> : real,
    <a href="#fld-nag_opt_heston_grid.strikes">strikes</a> : Tensor.f64, <a href="#fld-nag_opt_heston_grid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-nag_opt_heston_grid.rate">rate</a> : real, <a href="#fld-nag_opt_heston_grid.divyield">divYield</a> : real, <a href="#fld-nag_opt_heston_grid.params">params</a> : heston_params
  } -&gt; Tensor.f64
  val <a href="#val-nag_opt_heston_term_price">nag_opt_heston_term_price</a> : {
    <a href="#fld-nag_opt_heston_term_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_heston_term_price.spot">spot</a> : real, <a href="#fld-nag_opt_heston_term_price.strike">strike</a> : real, <a href="#fld-nag_opt_heston_term_price.rate">rate</a> : real,
    <a href="#fld-nag_opt_heston_term_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_heston_term_price.expiry">expiry</a> : real, <a href="#fld-nag_opt_heston_term_price.v0">v0</a> : real, <a href="#fld-nag_opt_heston_term_price.segments">segments</a> : heston_segment vector
  } -&gt; real
  val <a href="#val-nag_opt_heston_term_greeks">nag_opt_heston_term_greeks</a> : {
    <a href="#fld-nag_opt_heston_term_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_heston_term_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_heston_term_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_heston_term_greeks.rate">rate</a> : real,
    <a href="#fld-nag_opt_heston_term_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_heston_term_greeks.expiry">expiry</a> : real, <a href="#fld-nag_opt_heston_term_greeks.v0">v0</a> : real, <a href="#fld-nag_opt_heston_term_greeks.segments">segments</a> : heston_segment vector
  } -&gt; greeks
  val <a href="#val-nag_opt_heston_calibrate">nag_opt_heston_calibrate</a> : {
    <a href="#fld-nag_opt_heston_calibrate.spot">spot</a> : real, <a href="#fld-nag_opt_heston_calibrate.rate">rate</a> : real, <a href="#fld-nag_opt_heston_calibrate.divyield">divYield</a> : real, <a href="#fld-nag_opt_heston_calibrate.quotes">quotes</a> : heston_quote vector,
    <a href="#fld-nag_opt_heston_calibrate.initial">initial</a> : heston_params option, <a href="#fld-nag_opt_heston_calibrate.maxiter">maxIter</a> : int, <a href="#fld-nag_opt_heston_calibrate.tol">tol</a> : real
  } -&gt; heston_calibration_result
  val <a href="#val-nag_opt_amer_bs_price">nag_opt_amer_bs_price</a> : {
    <a href="#fld-nag_opt_amer_bs_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_amer_bs_price.spot">spot</a> : real, <a href="#fld-nag_opt_amer_bs_price.strike">strike</a> : real, <a href="#fld-nag_opt_amer_bs_price.rate">rate</a> : real,
    <a href="#fld-nag_opt_amer_bs_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_amer_bs_price.vol">vol</a> : real, <a href="#fld-nag_opt_amer_bs_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_amer_bs_greeks">nag_opt_amer_bs_greeks</a> : {
    <a href="#fld-nag_opt_amer_bs_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_amer_bs_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_amer_bs_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_amer_bs_greeks.rate">rate</a> : real,
    <a href="#fld-nag_opt_amer_bs_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_amer_bs_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_amer_bs_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_amer_grid">nag_opt_amer_grid</a> : {
    <a href="#fld-nag_opt_amer_grid.limits">limits</a> : FinanceLimits.t, <a href="#fld-nag_opt_amer_grid.kind">kind</a> : call_put, <a href="#fld-nag_opt_amer_grid.spot">spot</a> : real,
    <a href="#fld-nag_opt_amer_grid.strikes">strikes</a> : Tensor.f64, <a href="#fld-nag_opt_amer_grid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-nag_opt_amer_grid.rate">rate</a> : real, <a href="#fld-nag_opt_amer_grid.divyield">divYield</a> : real, <a href="#fld-nag_opt_amer_grid.vol">vol</a> : real
  } -&gt; Tensor.f64
  val <a href="#val-nag_opt_amer_baw_price">nag_opt_amer_baw_price</a> : {
    <a href="#fld-nag_opt_amer_baw_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_amer_baw_price.spot">spot</a> : real, <a href="#fld-nag_opt_amer_baw_price.strike">strike</a> : real, <a href="#fld-nag_opt_amer_baw_price.rate">rate</a> : real,
    <a href="#fld-nag_opt_amer_baw_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_amer_baw_price.vol">vol</a> : real, <a href="#fld-nag_opt_amer_baw_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_amer_baw_greeks">nag_opt_amer_baw_greeks</a> : {
    <a href="#fld-nag_opt_amer_baw_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_amer_baw_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_amer_baw_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_amer_baw_greeks.rate">rate</a> : real,
    <a href="#fld-nag_opt_amer_baw_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_amer_baw_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_amer_baw_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_amer_tree">nag_opt_amer_tree</a> : {
    <a href="#fld-nag_opt_amer_tree.kind">kind</a> : call_put, <a href="#fld-nag_opt_amer_tree.method">method</a> : tree_method, <a href="#fld-nag_opt_amer_tree.steps">steps</a> : int, <a href="#fld-nag_opt_amer_tree.richardson">richardson</a> : bool,
    <a href="#fld-nag_opt_amer_tree.spot">spot</a> : real, <a href="#fld-nag_opt_amer_tree.strike">strike</a> : real, <a href="#fld-nag_opt_amer_tree.rate">rate</a> : real, <a href="#fld-nag_opt_amer_tree.divyield">divYield</a> : real, <a href="#fld-nag_opt_amer_tree.vol">vol</a> : real, <a href="#fld-nag_opt_amer_tree.expiry">expiry</a> : real
  } -&gt; tree_result
  val <a href="#val-nag_opt_asian_geom_price">nag_opt_asian_geom_price</a> : {
    <a href="#fld-nag_opt_asian_geom_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_asian_geom_price.spot">spot</a> : real, <a href="#fld-nag_opt_asian_geom_price.strike">strike</a> : real, <a href="#fld-nag_opt_asian_geom_price.rate">rate</a> : real,
    <a href="#fld-nag_opt_asian_geom_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_asian_geom_price.vol">vol</a> : real, <a href="#fld-nag_opt_asian_geom_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_asian_geom_greeks">nag_opt_asian_geom_greeks</a> : {
    <a href="#fld-nag_opt_asian_geom_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_asian_geom_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_asian_geom_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_asian_geom_greeks.rate">rate</a> : real,
    <a href="#fld-nag_opt_asian_geom_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_asian_geom_greeks.vol">vol</a> : real, <a href="#fld-nag_opt_asian_geom_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_asian_arith_price">nag_opt_asian_arith_price</a> : {
    <a href="#fld-nag_opt_asian_arith_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_asian_arith_price.spot">spot</a> : real, <a href="#fld-nag_opt_asian_arith_price.strike">strike</a> : real, <a href="#fld-nag_opt_asian_arith_price.rate">rate</a> : real,
    <a href="#fld-nag_opt_asian_arith_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_asian_arith_price.vol">vol</a> : real, <a href="#fld-nag_opt_asian_arith_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_asian_arith_curran">nag_opt_asian_arith_curran</a> : {
    <a href="#fld-nag_opt_asian_arith_curran.kind">kind</a> : call_put, <a href="#fld-nag_opt_asian_arith_curran.spot">spot</a> : real, <a href="#fld-nag_opt_asian_arith_curran.strike">strike</a> : real, <a href="#fld-nag_opt_asian_arith_curran.rate">rate</a> : real,
    <a href="#fld-nag_opt_asian_arith_curran.divyield">divYield</a> : real, <a href="#fld-nag_opt_asian_arith_curran.vol">vol</a> : real, <a href="#fld-nag_opt_asian_arith_curran.expiry">expiry</a> : real
  } -&gt; curran_result
  val <a href="#val-nag_opt_chooser_price">nag_opt_chooser_price</a> : {
    <a href="#fld-nag_opt_chooser_price.chooserkind">chooserKind</a> : chooser_kind, <a href="#fld-nag_opt_chooser_price.spot">spot</a> : real, <a href="#fld-nag_opt_chooser_price.choicetime">choiceTime</a> : real,
    <a href="#fld-nag_opt_chooser_price.rate">rate</a> : real, <a href="#fld-nag_opt_chooser_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_chooser_price.vol">vol</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_compound_price">nag_opt_compound_price</a> : {
    <a href="#fld-nag_opt_compound_price.compoundkind">compoundKind</a> : compound_kind, <a href="#fld-nag_opt_compound_price.spot">spot</a> : real, <a href="#fld-nag_opt_compound_price.strike1">strike1</a> : real, <a href="#fld-nag_opt_compound_price.strike2">strike2</a> : real,
    <a href="#fld-nag_opt_compound_price.expiry1">expiry1</a> : real, <a href="#fld-nag_opt_compound_price.expiry2">expiry2</a> : real, <a href="#fld-nag_opt_compound_price.rate">rate</a> : real, <a href="#fld-nag_opt_compound_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_compound_price.vol">vol</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_forward_start_price">nag_opt_forward_start_price</a> : {
    <a href="#fld-nag_opt_forward_start_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_forward_start_price.spot">spot</a> : real, <a href="#fld-nag_opt_forward_start_price.strikeratio">strikeRatio</a> : real, <a href="#fld-nag_opt_forward_start_price.starttime">startTime</a> : real,
    <a href="#fld-nag_opt_forward_start_price.expiry">expiry</a> : real, <a href="#fld-nag_opt_forward_start_price.rate">rate</a> : real, <a href="#fld-nag_opt_forward_start_price.divyield">divYield</a> : real, <a href="#fld-nag_opt_forward_start_price.vol">vol</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_forward_start_greeks">nag_opt_forward_start_greeks</a> : {
    <a href="#fld-nag_opt_forward_start_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_forward_start_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_forward_start_greeks.strikeratio">strikeRatio</a> : real, <a href="#fld-nag_opt_forward_start_greeks.starttime">startTime</a> : real,
    <a href="#fld-nag_opt_forward_start_greeks.expiry">expiry</a> : real, <a href="#fld-nag_opt_forward_start_greeks.rate">rate</a> : real, <a href="#fld-nag_opt_forward_start_greeks.divyield">divYield</a> : real, <a href="#fld-nag_opt_forward_start_greeks.vol">vol</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_exchange_greeks">nag_opt_exchange_greeks</a> : {
    <a href="#fld-nag_opt_exchange_greeks.spot1">spot1</a> : real, <a href="#fld-nag_opt_exchange_greeks.spot2">spot2</a> : real, <a href="#fld-nag_opt_exchange_greeks.quantity1">quantity1</a> : real, <a href="#fld-nag_opt_exchange_greeks.quantity2">quantity2</a> : real,
    <a href="#fld-nag_opt_exchange_greeks.divyield1">divYield1</a> : real, <a href="#fld-nag_opt_exchange_greeks.divyield2">divYield2</a> : real, <a href="#fld-nag_opt_exchange_greeks.vol1">vol1</a> : real, <a href="#fld-nag_opt_exchange_greeks.vol2">vol2</a> : real,
    <a href="#fld-nag_opt_exchange_greeks.corr">corr</a> : real, <a href="#fld-nag_opt_exchange_greeks.expiry">expiry</a> : real
  } -&gt; exchange_greeks
  val <a href="#val-nag_opt_spread_price">nag_opt_spread_price</a> : {
    <a href="#fld-nag_opt_spread_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_spread_price.method">method</a> : spread_method, <a href="#fld-nag_opt_spread_price.spot1">spot1</a> : real, <a href="#fld-nag_opt_spread_price.spot2">spot2</a> : real,
    <a href="#fld-nag_opt_spread_price.strike">strike</a> : real, <a href="#fld-nag_opt_spread_price.rate">rate</a> : real, <a href="#fld-nag_opt_spread_price.divyield1">divYield1</a> : real, <a href="#fld-nag_opt_spread_price.divyield2">divYield2</a> : real,
    <a href="#fld-nag_opt_spread_price.vol1">vol1</a> : real, <a href="#fld-nag_opt_spread_price.vol2">vol2</a> : real, <a href="#fld-nag_opt_spread_price.corr">corr</a> : real, <a href="#fld-nag_opt_spread_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_quanto_price">nag_opt_quanto_price</a> : {
    <a href="#fld-nag_opt_quanto_price.kind">kind</a> : call_put, <a href="#fld-nag_opt_quanto_price.spot">spot</a> : real, <a href="#fld-nag_opt_quanto_price.strike">strike</a> : real, <a href="#fld-nag_opt_quanto_price.fixedfxrate">fixedFxRate</a> : real,
    <a href="#fld-nag_opt_quanto_price.domrate">domRate</a> : real, <a href="#fld-nag_opt_quanto_price.forrate">forRate</a> : real, <a href="#fld-nag_opt_quanto_price.fordivyield">forDivYield</a> : real,
    <a href="#fld-nag_opt_quanto_price.assetvol">assetVol</a> : real, <a href="#fld-nag_opt_quanto_price.fxvol">fxVol</a> : real, <a href="#fld-nag_opt_quanto_price.fxcorr">fxCorr</a> : real, <a href="#fld-nag_opt_quanto_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_quanto_greeks">nag_opt_quanto_greeks</a> : {
    <a href="#fld-nag_opt_quanto_greeks.kind">kind</a> : call_put, <a href="#fld-nag_opt_quanto_greeks.spot">spot</a> : real, <a href="#fld-nag_opt_quanto_greeks.strike">strike</a> : real, <a href="#fld-nag_opt_quanto_greeks.fixedfxrate">fixedFxRate</a> : real,
    <a href="#fld-nag_opt_quanto_greeks.domrate">domRate</a> : real, <a href="#fld-nag_opt_quanto_greeks.forrate">forRate</a> : real, <a href="#fld-nag_opt_quanto_greeks.fordivyield">forDivYield</a> : real,
    <a href="#fld-nag_opt_quanto_greeks.assetvol">assetVol</a> : real, <a href="#fld-nag_opt_quanto_greeks.fxvol">fxVol</a> : real, <a href="#fld-nag_opt_quanto_greeks.fxcorr">fxCorr</a> : real, <a href="#fld-nag_opt_quanto_greeks.expiry">expiry</a> : real
  } -&gt; greeks
  val <a href="#val-nag_opt_implied_vol_black">nag_opt_implied_vol_black</a> : {
    <a href="#fld-nag_opt_implied_vol_black.kind">kind</a> : call_put, <a href="#fld-nag_opt_implied_vol_black.forward">forward</a> : real, <a href="#fld-nag_opt_implied_vol_black.strike">strike</a> : real,
    <a href="#fld-nag_opt_implied_vol_black.discountfactor">discountFactor</a> : real, <a href="#fld-nag_opt_implied_vol_black.expiry">expiry</a> : real, <a href="#fld-nag_opt_implied_vol_black.targetprice">targetPrice</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_implied_vol_black_grid">nag_opt_implied_vol_black_grid</a> : {
    <a href="#fld-nag_opt_implied_vol_black_grid.limits">limits</a> : FinanceLimits.t, <a href="#fld-nag_opt_implied_vol_black_grid.kind">kind</a> : call_put, <a href="#fld-nag_opt_implied_vol_black_grid.forwards">forwards</a> : Tensor.f64,
    <a href="#fld-nag_opt_implied_vol_black_grid.strikes">strikes</a> : Tensor.f64, <a href="#fld-nag_opt_implied_vol_black_grid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-nag_opt_implied_vol_black_grid.discountfactors">discountFactors</a> : Tensor.f64, <a href="#fld-nag_opt_implied_vol_black_grid.targetprices">targetPrices</a> : Tensor.f64
  } -&gt; Tensor.f64
  val <a href="#val-nag_opt_implied_vol_normal">nag_opt_implied_vol_normal</a> : {
    <a href="#fld-nag_opt_implied_vol_normal.kind">kind</a> : call_put, <a href="#fld-nag_opt_implied_vol_normal.forward">forward</a> : real, <a href="#fld-nag_opt_implied_vol_normal.strike">strike</a> : real,
    <a href="#fld-nag_opt_implied_vol_normal.discountfactor">discountFactor</a> : real, <a href="#fld-nag_opt_implied_vol_normal.expiry">expiry</a> : real, <a href="#fld-nag_opt_implied_vol_normal.targetprice">targetPrice</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_implied_vol_normal_grid">nag_opt_implied_vol_normal_grid</a> : {
    <a href="#fld-nag_opt_implied_vol_normal_grid.limits">limits</a> : FinanceLimits.t, <a href="#fld-nag_opt_implied_vol_normal_grid.kind">kind</a> : call_put, <a href="#fld-nag_opt_implied_vol_normal_grid.forwards">forwards</a> : Tensor.f64,
    <a href="#fld-nag_opt_implied_vol_normal_grid.strikes">strikes</a> : Tensor.f64, <a href="#fld-nag_opt_implied_vol_normal_grid.expiries">expiries</a> : Tensor.f64,
    <a href="#fld-nag_opt_implied_vol_normal_grid.discountfactors">discountFactors</a> : Tensor.f64, <a href="#fld-nag_opt_implied_vol_normal_grid.targetprices">targetPrices</a> : Tensor.f64
  } -&gt; Tensor.f64
end
</pre>

## Re-exported domain types

### <a name="type-call_put"></a>`call_put`

```sml
type call_put = Instrument.call_put
```

Option payoff parity ([`Instrument.call_put`](../../../finance/sig/INSTRUMENT.md#type-call_put)).

### <a name="type-greeks"></a>`greeks`

```sml
type greeks = OptionPricing.greeks
```

Price plus first- and second-order analytical option Greeks ([`OptionPricing.greeks`](../../../finance/sig/OPTION_PRICING.md#type-greeks)).

### <a name="type-barrier_kind"></a>`barrier_kind`

```sml
type barrier_kind = OptionPricing.barrier_kind
```

Single-barrier activation direction and knock-in / knock-out style ([`OptionPricing.barrier_kind`](../../../finance/sig/OPTION_PRICING.md#type-barrier_kind)).

### <a name="type-double_barrier_kind"></a>`double_barrier_kind`

```sml
type double_barrier_kind = OptionPricing.double_barrier_kind
```

Double-barrier knock-out or knock-in style ([`OptionPricing.double_barrier_kind`](../../../finance/sig/OPTION_PRICING.md#type-double_barrier_kind)).

### <a name="type-lookback_kind"></a>`lookback_kind`

```sml
type lookback_kind = OptionPricing.lookback_kind
```

Lookback strike convention ([`OptionPricing.lookback_kind`](../../../finance/sig/OPTION_PRICING.md#type-lookback_kind)).

### <a name="type-heston_params"></a>`heston_params`

```sml
type heston_params = OptionPricing.heston_params
```

Heston (1993) stochastic-volatility parameter record ([`OptionPricing.heston_params`](../../../finance/sig/OPTION_PRICING.md#type-heston_params)).

### <a name="type-heston_segment"></a>`heston_segment`

```sml
type heston_segment = OptionPricing.heston_segment
```

Piecewise-constant Heston term-structure segment ([`OptionPricing.heston_segment`](../../../finance/sig/OPTION_PRICING.md#type-heston_segment)).

### <a name="type-heston_quote"></a>`heston_quote`

```sml
type heston_quote = OptionPricing.heston_quote
```

Market option quote for Heston calibration ([`OptionPricing.heston_quote`](../../../finance/sig/OPTION_PRICING.md#type-heston_quote)).

### <a name="type-heston_calibration_result"></a>`heston_calibration_result`

```sml
type heston_calibration_result = OptionPricing.heston_calibration_result
```

Heston calibration result record ([`OptionPricing.heston_calibration_result`](../../../finance/sig/OPTION_PRICING.md#type-heston_calibration_result)).

### <a name="type-merton_jump_params"></a>`merton_jump_params`

```sml
type merton_jump_params = OptionPricing.merton_jump_params
```

Merton (1976) lognormal jump-diffusion parameters ([`OptionPricing.merton_jump_params`](../../../finance/sig/OPTION_PRICING.md#type-merton_jump_params)).

### <a name="type-bates_params"></a>`bates_params`

```sml
type bates_params = OptionPricing.bates_params
```

Bates (1996) jump-stochastic-volatility parameters ([`OptionPricing.bates_params`](../../../finance/sig/OPTION_PRICING.md#type-bates_params)).

### <a name="type-tree_method"></a>`tree_method`

```sml
type tree_method = OptionPricing.tree_method
```

Binomial tree lattice method ([`OptionPricing.tree_method`](../../../finance/sig/OPTION_PRICING.md#type-tree_method)).

### <a name="type-tree_result"></a>`tree_result`

```sml
type tree_result = OptionPricing.tree_result
```

Binomial tree price and Greeks ([`OptionPricing.tree_result`](../../../finance/sig/OPTION_PRICING.md#type-tree_result)).

### <a name="type-curran_result"></a>`curran_result`

```sml
type curran_result = OptionPricing.curran_result
```

Curran (1994) arithmetic Asian price and bounds ([`OptionPricing.curran_result`](../../../finance/sig/OPTION_PRICING.md#type-curran_result)).

### <a name="type-chooser_kind"></a>`chooser_kind`

```sml
type chooser_kind = OptionPricing.chooser_kind
```

Rubinstein chooser option specification ([`OptionPricing.chooser_kind`](../../../finance/sig/OPTION_PRICING.md#type-chooser_kind)).

### <a name="type-compound_kind"></a>`compound_kind`

```sml
type compound_kind = OptionPricing.compound_kind
```

Geske compound option payoff style ([`OptionPricing.compound_kind`](../../../finance/sig/OPTION_PRICING.md#type-compound_kind)).

### <a name="type-spread_method"></a>`spread_method`

```sml
type spread_method = OptionPricing.spread_method
```

Spread option approximation method ([`OptionPricing.spread_method`](../../../finance/sig/OPTION_PRICING.md#type-spread_method)).

### <a name="type-exchange_greeks"></a>`exchange_greeks`

```sml
type exchange_greeks = OptionPricing.exchange_greeks
```

Margrabe exchange option price and multi-asset Greeks ([`OptionPricing.exchange_greeks`](../../../finance/sig/OPTION_PRICING.md#type-exchange_greeks)).

## Canonical NAG S30 short names

### <a name="val-s30aa"></a>`s30aa`

```sml
val s30aa : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`s30aa spec` computes the Black-Scholes-Merton European option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30aa`](#val-s30aa) ([`nag_opt_bsm_price`](#val-nag_opt_bsm_price)); [`OptionPricing.blackScholes`](../../../finance/sig/OPTION_PRICING.md#val-blackscholes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30aa.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30aa.spot"></a>`spot` | `real` |  |
| <a name="fld-s30aa.strike"></a>`strike` | `real` |  |
| <a name="fld-s30aa.rate"></a>`rate` | `real` |  |
| <a name="fld-s30aa.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30aa.vol"></a>`vol` | `real` |  |
| <a name="fld-s30aa.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30ab"></a>`s30ab`

```sml
val s30ab : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`s30ab spec` computes the Black-Scholes-Merton European option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30ab`](#val-s30ab) ([`nag_opt_bsm_greeks`](#val-nag_opt_bsm_greeks)); [`OptionPricing.blackScholes`](../../../finance/sig/OPTION_PRICING.md#val-blackscholes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30ab.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30ab.spot"></a>`spot` | `real` |  |
| <a name="fld-s30ab.strike"></a>`strike` | `real` |  |
| <a name="fld-s30ab.rate"></a>`rate` | `real` |  |
| <a name="fld-s30ab.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30ab.vol"></a>`vol` | `real` |  |
| <a name="fld-s30ab.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30ba"></a>`s30ba`

```sml
val s30ba : {
  kind : call_put,
  spot : real,
  extremum : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`s30ba spec` computes the floating-strike lookback option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters or extremum ordering.

**Equivalents** NAG [`s30ba`](#val-s30ba) ([`nag_opt_lookback_fl_price`](#val-nag_opt_lookback_fl_price)); [`OptionPricing.lookback`](../../../finance/sig/OPTION_PRICING.md#val-lookback).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30ba.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30ba.spot"></a>`spot` | `real` |  |
| <a name="fld-s30ba.extremum"></a>`extremum` | `real` |  |
| <a name="fld-s30ba.rate"></a>`rate` | `real` |  |
| <a name="fld-s30ba.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30ba.vol"></a>`vol` | `real` |  |
| <a name="fld-s30ba.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30bb"></a>`s30bb`

```sml
val s30bb : {
  kind : call_put,
  spot : real,
  extremum : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`s30bb spec` computes the floating-strike lookback option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters or extremum ordering.

**Equivalents** NAG [`s30bb`](#val-s30bb) ([`nag_opt_lookback_fl_greeks`](#val-nag_opt_lookback_fl_greeks)); [`OptionPricing.lookback`](../../../finance/sig/OPTION_PRICING.md#val-lookback).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30bb.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30bb.spot"></a>`spot` | `real` |  |
| <a name="fld-s30bb.extremum"></a>`extremum` | `real` |  |
| <a name="fld-s30bb.rate"></a>`rate` | `real` |  |
| <a name="fld-s30bb.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30bb.vol"></a>`vol` | `real` |  |
| <a name="fld-s30bb.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30bc"></a>`s30bc`

```sml
val s30bc : {
  kind : call_put,
  spot : real,
  strike : real,
  extremum : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`s30bc spec` computes the fixed-strike lookback option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters or extremum ordering.

**Equivalents** NAG [`s30bc`](#val-s30bc) ([`nag_opt_lookback_fx_price`](#val-nag_opt_lookback_fx_price)); [`OptionPricing.lookback`](../../../finance/sig/OPTION_PRICING.md#val-lookback).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30bc.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30bc.spot"></a>`spot` | `real` |  |
| <a name="fld-s30bc.strike"></a>`strike` | `real` |  |
| <a name="fld-s30bc.extremum"></a>`extremum` | `real` |  |
| <a name="fld-s30bc.rate"></a>`rate` | `real` |  |
| <a name="fld-s30bc.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30bc.vol"></a>`vol` | `real` |  |
| <a name="fld-s30bc.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30bd"></a>`s30bd`

```sml
val s30bd : {
  kind : call_put,
  spot : real,
  strike : real,
  extremum : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`s30bd spec` computes the fixed-strike lookback option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters or extremum ordering.

**Equivalents** NAG [`s30bd`](#val-s30bd) ([`nag_opt_lookback_fx_greeks`](#val-nag_opt_lookback_fx_greeks)); [`OptionPricing.lookback`](../../../finance/sig/OPTION_PRICING.md#val-lookback).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30bd.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30bd.spot"></a>`spot` | `real` |  |
| <a name="fld-s30bd.strike"></a>`strike` | `real` |  |
| <a name="fld-s30bd.extremum"></a>`extremum` | `real` |  |
| <a name="fld-s30bd.rate"></a>`rate` | `real` |  |
| <a name="fld-s30bd.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30bd.vol"></a>`vol` | `real` |  |
| <a name="fld-s30bd.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30ca"></a>`s30ca`

```sml
val s30ca : {
  kind : call_put,
  payout : real,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`s30ca spec` computes the cash-or-nothing binary option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30ca`](#val-s30ca) ([`nag_opt_binary_cash_price`](#val-nag_opt_binary_cash_price)); [`OptionPricing.digital`](../../../finance/sig/OPTION_PRICING.md#val-digital).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30ca.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30ca.payout"></a>`payout` | `real` |  |
| <a name="fld-s30ca.spot"></a>`spot` | `real` |  |
| <a name="fld-s30ca.strike"></a>`strike` | `real` |  |
| <a name="fld-s30ca.rate"></a>`rate` | `real` |  |
| <a name="fld-s30ca.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30ca.vol"></a>`vol` | `real` |  |
| <a name="fld-s30ca.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30cb"></a>`s30cb`

```sml
val s30cb : {
  kind : call_put,
  payout : real,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`s30cb spec` computes the cash-or-nothing binary option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30cb`](#val-s30cb) ([`nag_opt_binary_cash_greeks`](#val-nag_opt_binary_cash_greeks)); [`OptionPricing.digital`](../../../finance/sig/OPTION_PRICING.md#val-digital).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30cb.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30cb.payout"></a>`payout` | `real` |  |
| <a name="fld-s30cb.spot"></a>`spot` | `real` |  |
| <a name="fld-s30cb.strike"></a>`strike` | `real` |  |
| <a name="fld-s30cb.rate"></a>`rate` | `real` |  |
| <a name="fld-s30cb.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30cb.vol"></a>`vol` | `real` |  |
| <a name="fld-s30cb.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30cc"></a>`s30cc`

```sml
val s30cc : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`s30cc spec` computes the asset-or-nothing binary option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30cc`](#val-s30cc) ([`nag_opt_binary_asset_price`](#val-nag_opt_binary_asset_price)); [`OptionPricing.digital`](../../../finance/sig/OPTION_PRICING.md#val-digital).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30cc.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30cc.spot"></a>`spot` | `real` |  |
| <a name="fld-s30cc.strike"></a>`strike` | `real` |  |
| <a name="fld-s30cc.rate"></a>`rate` | `real` |  |
| <a name="fld-s30cc.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30cc.vol"></a>`vol` | `real` |  |
| <a name="fld-s30cc.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30cd"></a>`s30cd`

```sml
val s30cd : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`s30cd spec` computes the asset-or-nothing binary option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30cd`](#val-s30cd) ([`nag_opt_binary_asset_greeks`](#val-nag_opt_binary_asset_greeks)); [`OptionPricing.digital`](../../../finance/sig/OPTION_PRICING.md#val-digital).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30cd.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30cd.spot"></a>`spot` | `real` |  |
| <a name="fld-s30cd.strike"></a>`strike` | `real` |  |
| <a name="fld-s30cd.rate"></a>`rate` | `real` |  |
| <a name="fld-s30cd.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30cd.vol"></a>`vol` | `real` |  |
| <a name="fld-s30cd.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30fa"></a>`s30fa`

```sml
val s30fa : {
  kind : call_put,
  barrierKind : barrier_kind,
  spot : real,
  strike : real,
  barrierLevel : real,
  rebate : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`s30fa spec` computes the Reiner-Rubinstein single-barrier option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30fa`](#val-s30fa) ([`nag_opt_barrier_price`](#val-nag_opt_barrier_price)); [`OptionPricing.barrier`](../../../finance/sig/OPTION_PRICING.md#val-barrier).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30fa.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30fa.barrierkind"></a>`barrierKind` | `barrier_kind` |  |
| <a name="fld-s30fa.spot"></a>`spot` | `real` |  |
| <a name="fld-s30fa.strike"></a>`strike` | `real` |  |
| <a name="fld-s30fa.barrierlevel"></a>`barrierLevel` | `real` |  |
| <a name="fld-s30fa.rebate"></a>`rebate` | `real` |  |
| <a name="fld-s30fa.rate"></a>`rate` | `real` |  |
| <a name="fld-s30fa.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30fa.vol"></a>`vol` | `real` |  |
| <a name="fld-s30fa.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30fb"></a>`s30fb`

```sml
val s30fb : {
  kind : call_put,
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

`s30fb spec` computes the Reiner-Rubinstein single-barrier option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30fb`](#val-s30fb) ([`nag_opt_barrier_greeks`](#val-nag_opt_barrier_greeks)); [`OptionPricing.barrier`](../../../finance/sig/OPTION_PRICING.md#val-barrier).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30fb.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30fb.barrierkind"></a>`barrierKind` | `barrier_kind` |  |
| <a name="fld-s30fb.spot"></a>`spot` | `real` |  |
| <a name="fld-s30fb.strike"></a>`strike` | `real` |  |
| <a name="fld-s30fb.barrierlevel"></a>`barrierLevel` | `real` |  |
| <a name="fld-s30fb.rebate"></a>`rebate` | `real` |  |
| <a name="fld-s30fb.rate"></a>`rate` | `real` |  |
| <a name="fld-s30fb.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30fb.vol"></a>`vol` | `real` |  |
| <a name="fld-s30fb.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30ja"></a>`s30ja`

```sml
val s30ja : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  expiry : real,
  params : merton_jump_params
} -> real
```

`s30ja spec` computes the Merton (1976) jump-diffusion European option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30ja`](#val-s30ja) ([`nag_opt_jumpdiff_price`](#val-nag_opt_jumpdiff_price)); [`OptionPricing.mertonJump`](../../../finance/sig/OPTION_PRICING.md#val-mertonjump).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30ja.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30ja.spot"></a>`spot` | `real` |  |
| <a name="fld-s30ja.strike"></a>`strike` | `real` |  |
| <a name="fld-s30ja.rate"></a>`rate` | `real` |  |
| <a name="fld-s30ja.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30ja.expiry"></a>`expiry` | `real` |  |
| <a name="fld-s30ja.params"></a>`params` | `merton_jump_params` |  |

### <a name="val-s30jb"></a>`s30jb`

```sml
val s30jb : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  expiry : real,
  params : merton_jump_params
} -> greeks
```

`s30jb spec` computes the Merton (1976) jump-diffusion European option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30jb`](#val-s30jb) ([`nag_opt_jumpdiff_greeks`](#val-nag_opt_jumpdiff_greeks)); [`OptionPricing.mertonJump`](../../../finance/sig/OPTION_PRICING.md#val-mertonjump).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30jb.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30jb.spot"></a>`spot` | `real` |  |
| <a name="fld-s30jb.strike"></a>`strike` | `real` |  |
| <a name="fld-s30jb.rate"></a>`rate` | `real` |  |
| <a name="fld-s30jb.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30jb.expiry"></a>`expiry` | `real` |  |
| <a name="fld-s30jb.params"></a>`params` | `merton_jump_params` |  |

### <a name="val-s30na"></a>`s30na`

```sml
val s30na : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  expiry : real,
  params : heston_params
} -> real
```

`s30na spec` computes the Heston stochastic-volatility European option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30na`](#val-s30na) ([`nag_opt_heston_price`](#val-nag_opt_heston_price)); [`OptionPricing.heston`](../../../finance/sig/OPTION_PRICING.md#val-heston).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30na.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30na.spot"></a>`spot` | `real` |  |
| <a name="fld-s30na.strike"></a>`strike` | `real` |  |
| <a name="fld-s30na.rate"></a>`rate` | `real` |  |
| <a name="fld-s30na.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30na.expiry"></a>`expiry` | `real` |  |
| <a name="fld-s30na.params"></a>`params` | `heston_params` |  |

### <a name="val-s30nb"></a>`s30nb`

```sml
val s30nb : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  expiry : real,
  params : heston_params
} -> greeks
```

`s30nb spec` computes the Heston stochastic-volatility European option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30nb`](#val-s30nb) ([`nag_opt_heston_greeks`](#val-nag_opt_heston_greeks)); [`OptionPricing.heston`](../../../finance/sig/OPTION_PRICING.md#val-heston).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30nb.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30nb.spot"></a>`spot` | `real` |  |
| <a name="fld-s30nb.strike"></a>`strike` | `real` |  |
| <a name="fld-s30nb.rate"></a>`rate` | `real` |  |
| <a name="fld-s30nb.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30nb.expiry"></a>`expiry` | `real` |  |
| <a name="fld-s30nb.params"></a>`params` | `heston_params` |  |

### <a name="val-s30nc"></a>`s30nc`

```sml
val s30nc : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  expiry : real,
  v0 : real,
  segments : heston_segment vector
} -> real
```

`s30nc spec` computes the piecewise-constant term-structure Heston European option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid segments or parameters.

**Equivalents** NAG [`s30nc`](#val-s30nc) ([`nag_opt_heston_term_price`](#val-nag_opt_heston_term_price)); [`OptionPricing.hestonTermStructure`](../../../finance/sig/OPTION_PRICING.md#val-hestontermstructure).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30nc.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30nc.spot"></a>`spot` | `real` |  |
| <a name="fld-s30nc.strike"></a>`strike` | `real` |  |
| <a name="fld-s30nc.rate"></a>`rate` | `real` |  |
| <a name="fld-s30nc.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30nc.expiry"></a>`expiry` | `real` |  |
| <a name="fld-s30nc.v0"></a>`v0` | `real` |  |
| <a name="fld-s30nc.segments"></a>`segments` | `heston_segment vector` |  |

### <a name="val-s30qc"></a>`s30qc`

```sml
val s30qc : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`s30qc spec` computes the Bjerksund-Stensland (2002) American option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30qc`](#val-s30qc) ([`nag_opt_amer_bs_price`](#val-nag_opt_amer_bs_price)); [`OptionPricing.americanBjerksundStensland`](../../../finance/sig/OPTION_PRICING.md#val-americanbjerksundstensland).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30qc.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30qc.spot"></a>`spot` | `real` |  |
| <a name="fld-s30qc.strike"></a>`strike` | `real` |  |
| <a name="fld-s30qc.rate"></a>`rate` | `real` |  |
| <a name="fld-s30qc.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30qc.vol"></a>`vol` | `real` |  |
| <a name="fld-s30qc.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30qd"></a>`s30qd`

```sml
val s30qd : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`s30qd spec` computes the Bjerksund-Stensland (2002) American option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30qd`](#val-s30qd) ([`nag_opt_amer_bs_greeks`](#val-nag_opt_amer_bs_greeks)); [`OptionPricing.americanBjerksundStensland`](../../../finance/sig/OPTION_PRICING.md#val-americanbjerksundstensland).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30qd.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30qd.spot"></a>`spot` | `real` |  |
| <a name="fld-s30qd.strike"></a>`strike` | `real` |  |
| <a name="fld-s30qd.rate"></a>`rate` | `real` |  |
| <a name="fld-s30qd.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30qd.vol"></a>`vol` | `real` |  |
| <a name="fld-s30qd.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30sa"></a>`s30sa`

```sml
val s30sa : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`s30sa spec` computes the continuous geometric-average Asian option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30sa`](#val-s30sa) ([`nag_opt_asian_geom_price`](#val-nag_opt_asian_geom_price)); [`OptionPricing.asianGeometric`](../../../finance/sig/OPTION_PRICING.md#val-asiangeometric).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30sa.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30sa.spot"></a>`spot` | `real` |  |
| <a name="fld-s30sa.strike"></a>`strike` | `real` |  |
| <a name="fld-s30sa.rate"></a>`rate` | `real` |  |
| <a name="fld-s30sa.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30sa.vol"></a>`vol` | `real` |  |
| <a name="fld-s30sa.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30sb"></a>`s30sb`

```sml
val s30sb : {
  kind : call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> greeks
```

`s30sb spec` computes the continuous geometric-average Asian option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30sb`](#val-s30sb) ([`nag_opt_asian_geom_greeks`](#val-nag_opt_asian_geom_greeks)); [`OptionPricing.asianGeometric`](../../../finance/sig/OPTION_PRICING.md#val-asiangeometric).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30sb.kind"></a>`kind` | `call_put` |  |
| <a name="fld-s30sb.spot"></a>`spot` | `real` |  |
| <a name="fld-s30sb.strike"></a>`strike` | `real` |  |
| <a name="fld-s30sb.rate"></a>`rate` | `real` |  |
| <a name="fld-s30sb.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30sb.vol"></a>`vol` | `real` |  |
| <a name="fld-s30sb.expiry"></a>`expiry` | `real` |  |

## Descriptive long-name aliases

### <a name="val-nag_opt_bsm_price"></a>`nag_opt_bsm_price`

```sml
val nag_opt_bsm_price : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_bsm_price spec` computes the Black-Scholes-Merton European option price ([`s30aa`](#val-s30aa)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30aa`](#val-s30aa) ([`nag_opt_bsm_price`](#val-nag_opt_bsm_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_bsm_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_bsm_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_bsm_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_bsm_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_bsm_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_bsm_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_bsm_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_bsm_greeks"></a>`nag_opt_bsm_greeks`

```sml
val nag_opt_bsm_greeks : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_bsm_greeks spec` computes Black-Scholes-Merton price and Greeks ([`s30ab`](#val-s30ab)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30ab`](#val-s30ab) ([`nag_opt_bsm_greeks`](#val-nag_opt_bsm_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_bsm_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_bsm_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_bsm_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_bsm_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_bsm_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_bsm_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_bsm_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_bsm_grid"></a>`nag_opt_bsm_grid`

```sml
val nag_opt_bsm_grid : {
  limits : FinanceLimits.t, kind : call_put, spot : real,
  strikes : Tensor.f64, expiries : Tensor.f64,
  rate : real, divYield : real, vol : real
} -> Tensor.f64
```

`nag_opt_bsm_grid spec` evaluates Black-Scholes-Merton prices over a 2D strike-expiry grid.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on shape, parameter, or [`FinanceLimits.t`](../../../finance/sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** NAG [`s30aa`](#val-s30aa) vectorized grid; [`OptionPricing.blackScholesGrid`](../../../finance/sig/OPTION_PRICING.md#val-blackscholesgrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_bsm_grid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-nag_opt_bsm_grid.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_bsm_grid.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_bsm_grid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-nag_opt_bsm_grid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-nag_opt_bsm_grid.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_bsm_grid.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_bsm_grid.vol"></a>`vol` | `real` |  |

### <a name="val-nag_opt_lookback_fl_price"></a>`nag_opt_lookback_fl_price`

```sml
val nag_opt_lookback_fl_price : {
  kind : call_put, spot : real, extremum : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_lookback_fl_price spec` computes the floating-strike lookback price ([`s30ba`](#val-s30ba)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30ba`](#val-s30ba) ([`nag_opt_lookback_fl_price`](#val-nag_opt_lookback_fl_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_lookback_fl_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_lookback_fl_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_lookback_fl_price.extremum"></a>`extremum` | `real` |  |
| <a name="fld-nag_opt_lookback_fl_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_lookback_fl_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_lookback_fl_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_lookback_fl_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_lookback_fl_greeks"></a>`nag_opt_lookback_fl_greeks`

```sml
val nag_opt_lookback_fl_greeks : {
  kind : call_put, spot : real, extremum : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_lookback_fl_greeks spec` computes floating-strike lookback price and Greeks ([`s30bb`](#val-s30bb)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30bb`](#val-s30bb) ([`nag_opt_lookback_fl_greeks`](#val-nag_opt_lookback_fl_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_lookback_fl_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_lookback_fl_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_lookback_fl_greeks.extremum"></a>`extremum` | `real` |  |
| <a name="fld-nag_opt_lookback_fl_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_lookback_fl_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_lookback_fl_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_lookback_fl_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_lookback_fx_price"></a>`nag_opt_lookback_fx_price`

```sml
val nag_opt_lookback_fx_price : {
  kind : call_put, spot : real, strike : real, extremum : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_lookback_fx_price spec` computes the fixed-strike lookback price ([`s30bc`](#val-s30bc)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30bc`](#val-s30bc) ([`nag_opt_lookback_fx_price`](#val-nag_opt_lookback_fx_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_lookback_fx_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_lookback_fx_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_price.extremum"></a>`extremum` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_lookback_fx_greeks"></a>`nag_opt_lookback_fx_greeks`

```sml
val nag_opt_lookback_fx_greeks : {
  kind : call_put, spot : real, strike : real, extremum : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_lookback_fx_greeks spec` computes fixed-strike lookback price and Greeks ([`s30bd`](#val-s30bd)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30bd`](#val-s30bd) ([`nag_opt_lookback_fx_greeks`](#val-nag_opt_lookback_fx_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_lookback_fx_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_lookback_fx_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_greeks.extremum"></a>`extremum` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_lookback_fx_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_lookback_grid"></a>`nag_opt_lookback_grid`

```sml
val nag_opt_lookback_grid : {
  limits : FinanceLimits.t, kind : call_put, lookbackKind : lookback_kind,
  spot : real, strikes : Tensor.f64, expiries : Tensor.f64,
  extremum : real, rate : real, divYield : real, vol : real
} -> Tensor.f64
```

`nag_opt_lookback_grid spec` evaluates lookback prices over a 2D strike-expiry grid.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on shape, parameter, or [`FinanceLimits.t`](../../../finance/sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** [`OptionPricing.lookbackGrid`](../../../finance/sig/OPTION_PRICING.md#val-lookbackgrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_lookback_grid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-nag_opt_lookback_grid.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_lookback_grid.lookbackkind"></a>`lookbackKind` | `lookback_kind` |  |
| <a name="fld-nag_opt_lookback_grid.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_lookback_grid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-nag_opt_lookback_grid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-nag_opt_lookback_grid.extremum"></a>`extremum` | `real` |  |
| <a name="fld-nag_opt_lookback_grid.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_lookback_grid.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_lookback_grid.vol"></a>`vol` | `real` |  |

### <a name="val-nag_opt_binary_cash_price"></a>`nag_opt_binary_cash_price`

```sml
val nag_opt_binary_cash_price : {
  kind : call_put, payout : real, spot : real, strike : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_binary_cash_price spec` computes the cash-or-nothing binary price ([`s30ca`](#val-s30ca)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30ca`](#val-s30ca) ([`nag_opt_binary_cash_price`](#val-nag_opt_binary_cash_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_binary_cash_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_binary_cash_price.payout"></a>`payout` | `real` |  |
| <a name="fld-nag_opt_binary_cash_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_binary_cash_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_binary_cash_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_binary_cash_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_binary_cash_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_binary_cash_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_binary_cash_greeks"></a>`nag_opt_binary_cash_greeks`

```sml
val nag_opt_binary_cash_greeks : {
  kind : call_put, payout : real, spot : real, strike : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_binary_cash_greeks spec` computes cash-or-nothing binary price and Greeks ([`s30cb`](#val-s30cb)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30cb`](#val-s30cb) ([`nag_opt_binary_cash_greeks`](#val-nag_opt_binary_cash_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_binary_cash_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_binary_cash_greeks.payout"></a>`payout` | `real` |  |
| <a name="fld-nag_opt_binary_cash_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_binary_cash_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_binary_cash_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_binary_cash_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_binary_cash_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_binary_cash_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_binary_asset_price"></a>`nag_opt_binary_asset_price`

```sml
val nag_opt_binary_asset_price : {
  kind : call_put, spot : real, strike : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_binary_asset_price spec` computes the asset-or-nothing binary price ([`s30cc`](#val-s30cc)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30cc`](#val-s30cc) ([`nag_opt_binary_asset_price`](#val-nag_opt_binary_asset_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_binary_asset_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_binary_asset_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_binary_asset_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_binary_asset_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_binary_asset_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_binary_asset_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_binary_asset_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_binary_asset_greeks"></a>`nag_opt_binary_asset_greeks`

```sml
val nag_opt_binary_asset_greeks : {
  kind : call_put, spot : real, strike : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_binary_asset_greeks spec` computes asset-or-nothing binary price and Greeks ([`s30cd`](#val-s30cd)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30cd`](#val-s30cd) ([`nag_opt_binary_asset_greeks`](#val-nag_opt_binary_asset_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_binary_asset_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_binary_asset_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_binary_asset_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_binary_asset_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_binary_asset_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_binary_asset_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_binary_asset_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_gap_price"></a>`nag_opt_gap_price`

```sml
val nag_opt_gap_price : {
  kind : call_put, spot : real, payoffStrike : real, triggerStrike : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_gap_price spec` computes the European gap option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.gap`](../../../finance/sig/OPTION_PRICING.md#val-gap).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_gap_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_gap_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_gap_price.payoffstrike"></a>`payoffStrike` | `real` |  |
| <a name="fld-nag_opt_gap_price.triggerstrike"></a>`triggerStrike` | `real` |  |
| <a name="fld-nag_opt_gap_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_gap_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_gap_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_gap_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_gap_greeks"></a>`nag_opt_gap_greeks`

```sml
val nag_opt_gap_greeks : {
  kind : call_put, spot : real, payoffStrike : real, triggerStrike : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_gap_greeks spec` computes the European gap option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.gap`](../../../finance/sig/OPTION_PRICING.md#val-gap).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_gap_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_gap_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_gap_greeks.payoffstrike"></a>`payoffStrike` | `real` |  |
| <a name="fld-nag_opt_gap_greeks.triggerstrike"></a>`triggerStrike` | `real` |  |
| <a name="fld-nag_opt_gap_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_gap_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_gap_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_gap_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_supershare_price"></a>`nag_opt_supershare_price`

```sml
val nag_opt_supershare_price : {
  spot : real, lowerStrike : real, upperStrike : real,
  rate : real, divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_supershare_price spec` computes the Hakansson supershare option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.supershare`](../../../finance/sig/OPTION_PRICING.md#val-supershare).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_supershare_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_supershare_price.lowerstrike"></a>`lowerStrike` | `real` |  |
| <a name="fld-nag_opt_supershare_price.upperstrike"></a>`upperStrike` | `real` |  |
| <a name="fld-nag_opt_supershare_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_supershare_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_supershare_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_supershare_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_barrier_price"></a>`nag_opt_barrier_price`

```sml
val nag_opt_barrier_price : {
  kind : call_put, barrierKind : barrier_kind, spot : real, strike : real,
  barrierLevel : real, rebate : real, rate : real, divYield : real,
  vol : real, expiry : real
} -> real
```

`nag_opt_barrier_price spec` computes the single-barrier option price ([`s30fa`](#val-s30fa)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30fa`](#val-s30fa) ([`nag_opt_barrier_price`](#val-nag_opt_barrier_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_barrier_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_barrier_price.barrierkind"></a>`barrierKind` | `barrier_kind` |  |
| <a name="fld-nag_opt_barrier_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_barrier_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_barrier_price.barrierlevel"></a>`barrierLevel` | `real` |  |
| <a name="fld-nag_opt_barrier_price.rebate"></a>`rebate` | `real` |  |
| <a name="fld-nag_opt_barrier_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_barrier_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_barrier_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_barrier_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_barrier_greeks"></a>`nag_opt_barrier_greeks`

```sml
val nag_opt_barrier_greeks : {
  kind : call_put, barrierKind : barrier_kind, spot : real, strike : real,
  barrierLevel : real, rebate : real, rate : real, divYield : real,
  vol : real, expiry : real
} -> greeks
```

`nag_opt_barrier_greeks spec` computes single-barrier price and Greeks ([`s30fb`](#val-s30fb)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30fb`](#val-s30fb) ([`nag_opt_barrier_greeks`](#val-nag_opt_barrier_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_barrier_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_barrier_greeks.barrierkind"></a>`barrierKind` | `barrier_kind` |  |
| <a name="fld-nag_opt_barrier_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_barrier_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_barrier_greeks.barrierlevel"></a>`barrierLevel` | `real` |  |
| <a name="fld-nag_opt_barrier_greeks.rebate"></a>`rebate` | `real` |  |
| <a name="fld-nag_opt_barrier_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_barrier_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_barrier_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_barrier_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_barrier_discrete_greeks"></a>`nag_opt_barrier_discrete_greeks`

```sml
val nag_opt_barrier_discrete_greeks : {
  kind : call_put, barrierKind : barrier_kind, spot : real, strike : real,
  barrierLevel : real, rebate : real, monitoringSteps : int,
  rate : real, divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_barrier_discrete_greeks spec` computes BGK discrete-monitoring single-barrier price and Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.barrierDiscrete`](../../../finance/sig/OPTION_PRICING.md#val-barrierdiscrete).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_barrier_discrete_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_barrier_discrete_greeks.barrierkind"></a>`barrierKind` | `barrier_kind` |  |
| <a name="fld-nag_opt_barrier_discrete_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_barrier_discrete_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_barrier_discrete_greeks.barrierlevel"></a>`barrierLevel` | `real` |  |
| <a name="fld-nag_opt_barrier_discrete_greeks.rebate"></a>`rebate` | `real` |  |
| <a name="fld-nag_opt_barrier_discrete_greeks.monitoringsteps"></a>`monitoringSteps` | `int` |  |
| <a name="fld-nag_opt_barrier_discrete_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_barrier_discrete_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_barrier_discrete_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_barrier_discrete_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_barrier_grid"></a>`nag_opt_barrier_grid`

```sml
val nag_opt_barrier_grid : {
  limits : FinanceLimits.t, kind : call_put, barrierKind : barrier_kind,
  spot : real, strikes : Tensor.f64, expiries : Tensor.f64,
  barrierLevel : real, rebate : real, rate : real, divYield : real, vol : real
} -> Tensor.f64
```

`nag_opt_barrier_grid spec` evaluates single-barrier prices over a 2D strike-expiry grid.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on shape, parameter, or [`FinanceLimits.t`](../../../finance/sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** [`OptionPricing.barrierGrid`](../../../finance/sig/OPTION_PRICING.md#val-barriergrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_barrier_grid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-nag_opt_barrier_grid.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_barrier_grid.barrierkind"></a>`barrierKind` | `barrier_kind` |  |
| <a name="fld-nag_opt_barrier_grid.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_barrier_grid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-nag_opt_barrier_grid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-nag_opt_barrier_grid.barrierlevel"></a>`barrierLevel` | `real` |  |
| <a name="fld-nag_opt_barrier_grid.rebate"></a>`rebate` | `real` |  |
| <a name="fld-nag_opt_barrier_grid.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_barrier_grid.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_barrier_grid.vol"></a>`vol` | `real` |  |

### <a name="val-nag_opt_double_barrier_price"></a>`nag_opt_double_barrier_price`

```sml
val nag_opt_double_barrier_price : {
  kind : call_put, doubleBarrierKind : double_barrier_kind,
  spot : real, strike : real, lowerBarrier : real, upperBarrier : real,
  rebate : real, monitoringSteps : int option,
  rate : real, divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_double_barrier_price spec` computes the Ikeda-Kunitomo double-barrier option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.doubleBarrier`](../../../finance/sig/OPTION_PRICING.md#val-doublebarrier).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_double_barrier_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_double_barrier_price.doublebarrierkind"></a>`doubleBarrierKind` | `double_barrier_kind` |  |
| <a name="fld-nag_opt_double_barrier_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_double_barrier_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_double_barrier_price.lowerbarrier"></a>`lowerBarrier` | `real` |  |
| <a name="fld-nag_opt_double_barrier_price.upperbarrier"></a>`upperBarrier` | `real` |  |
| <a name="fld-nag_opt_double_barrier_price.rebate"></a>`rebate` | `real` |  |
| <a name="fld-nag_opt_double_barrier_price.monitoringsteps"></a>`monitoringSteps` | `int option` |  |
| <a name="fld-nag_opt_double_barrier_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_double_barrier_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_double_barrier_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_double_barrier_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_double_barrier_greeks"></a>`nag_opt_double_barrier_greeks`

```sml
val nag_opt_double_barrier_greeks : {
  kind : call_put, doubleBarrierKind : double_barrier_kind,
  spot : real, strike : real, lowerBarrier : real, upperBarrier : real,
  rebate : real, monitoringSteps : int option,
  rate : real, divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_double_barrier_greeks spec` computes double-barrier price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.doubleBarrier`](../../../finance/sig/OPTION_PRICING.md#val-doublebarrier).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_double_barrier_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_double_barrier_greeks.doublebarrierkind"></a>`doubleBarrierKind` | `double_barrier_kind` |  |
| <a name="fld-nag_opt_double_barrier_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_double_barrier_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_double_barrier_greeks.lowerbarrier"></a>`lowerBarrier` | `real` |  |
| <a name="fld-nag_opt_double_barrier_greeks.upperbarrier"></a>`upperBarrier` | `real` |  |
| <a name="fld-nag_opt_double_barrier_greeks.rebate"></a>`rebate` | `real` |  |
| <a name="fld-nag_opt_double_barrier_greeks.monitoringsteps"></a>`monitoringSteps` | `int option` |  |
| <a name="fld-nag_opt_double_barrier_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_double_barrier_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_double_barrier_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_double_barrier_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_jumpdiff_price"></a>`nag_opt_jumpdiff_price`

```sml
val nag_opt_jumpdiff_price : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, expiry : real, params : merton_jump_params
} -> real
```

`nag_opt_jumpdiff_price spec` computes the Merton jump-diffusion price ([`s30ja`](#val-s30ja)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30ja`](#val-s30ja) ([`nag_opt_jumpdiff_price`](#val-nag_opt_jumpdiff_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_jumpdiff_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_jumpdiff_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_jumpdiff_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_jumpdiff_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_jumpdiff_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_jumpdiff_price.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_jumpdiff_price.params"></a>`params` | `merton_jump_params` |  |

### <a name="val-nag_opt_jumpdiff_greeks"></a>`nag_opt_jumpdiff_greeks`

```sml
val nag_opt_jumpdiff_greeks : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, expiry : real, params : merton_jump_params
} -> greeks
```

`nag_opt_jumpdiff_greeks spec` computes Merton jump-diffusion price and Greeks ([`s30jb`](#val-s30jb)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30jb`](#val-s30jb) ([`nag_opt_jumpdiff_greeks`](#val-nag_opt_jumpdiff_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_jumpdiff_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_jumpdiff_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_jumpdiff_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_jumpdiff_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_jumpdiff_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_jumpdiff_greeks.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_jumpdiff_greeks.params"></a>`params` | `merton_jump_params` |  |

### <a name="val-nag_opt_bates_price"></a>`nag_opt_bates_price`

```sml
val nag_opt_bates_price : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, expiry : real, params : bates_params
} -> real
```

`nag_opt_bates_price spec` computes the Bates (1996) jump-stochastic-volatility option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.bates`](../../../finance/sig/OPTION_PRICING.md#val-bates).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_bates_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_bates_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_bates_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_bates_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_bates_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_bates_price.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_bates_price.params"></a>`params` | `bates_params` |  |

### <a name="val-nag_opt_bates_greeks"></a>`nag_opt_bates_greeks`

```sml
val nag_opt_bates_greeks : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, expiry : real, params : bates_params
} -> greeks
```

`nag_opt_bates_greeks spec` computes Bates (1996) price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.bates`](../../../finance/sig/OPTION_PRICING.md#val-bates).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_bates_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_bates_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_bates_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_bates_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_bates_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_bates_greeks.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_bates_greeks.params"></a>`params` | `bates_params` |  |

### <a name="val-nag_opt_heston_price"></a>`nag_opt_heston_price`

```sml
val nag_opt_heston_price : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, expiry : real, params : heston_params
} -> real
```

`nag_opt_heston_price spec` computes the Heston stochastic-volatility price ([`s30na`](#val-s30na)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30na`](#val-s30na) ([`nag_opt_heston_price`](#val-nag_opt_heston_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_heston_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_heston_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_heston_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_heston_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_heston_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_heston_price.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_heston_price.params"></a>`params` | `heston_params` |  |

### <a name="val-nag_opt_heston_greeks"></a>`nag_opt_heston_greeks`

```sml
val nag_opt_heston_greeks : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, expiry : real, params : heston_params
} -> greeks
```

`nag_opt_heston_greeks spec` computes Heston price and analytical Greeks ([`s30nb`](#val-s30nb)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30nb`](#val-s30nb) ([`nag_opt_heston_greeks`](#val-nag_opt_heston_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_heston_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_heston_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_heston_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_heston_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_heston_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_heston_greeks.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_heston_greeks.params"></a>`params` | `heston_params` |  |

### <a name="val-nag_opt_heston_grid"></a>`nag_opt_heston_grid`

```sml
val nag_opt_heston_grid : {
  limits : FinanceLimits.t, kind : call_put, spot : real,
  strikes : Tensor.f64, expiries : Tensor.f64,
  rate : real, divYield : real, params : heston_params
} -> Tensor.f64
```

`nag_opt_heston_grid spec` evaluates Heston prices over a 2D strike-expiry grid.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on shape, parameter, or [`FinanceLimits.t`](../../../finance/sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** [`OptionPricing.hestonGrid`](../../../finance/sig/OPTION_PRICING.md#val-hestongrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_heston_grid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-nag_opt_heston_grid.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_heston_grid.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_heston_grid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-nag_opt_heston_grid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-nag_opt_heston_grid.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_heston_grid.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_heston_grid.params"></a>`params` | `heston_params` |  |

### <a name="val-nag_opt_heston_term_price"></a>`nag_opt_heston_term_price`

```sml
val nag_opt_heston_term_price : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, expiry : real, v0 : real, segments : heston_segment vector
} -> real
```

`nag_opt_heston_term_price spec` computes term-structure Heston option price ([`s30nc`](#val-s30nc)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid segments or parameters.

**Equivalents** NAG [`s30nc`](#val-s30nc) ([`nag_opt_heston_term_price`](#val-nag_opt_heston_term_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_heston_term_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_heston_term_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_heston_term_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_heston_term_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_heston_term_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_heston_term_price.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_heston_term_price.v0"></a>`v0` | `real` |  |
| <a name="fld-nag_opt_heston_term_price.segments"></a>`segments` | `heston_segment vector` |  |

### <a name="val-nag_opt_heston_term_greeks"></a>`nag_opt_heston_term_greeks`

```sml
val nag_opt_heston_term_greeks : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, expiry : real, v0 : real, segments : heston_segment vector
} -> greeks
```

`nag_opt_heston_term_greeks spec` computes term-structure Heston price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid segments or parameters.

**Equivalents** [`OptionPricing.hestonTermStructure`](../../../finance/sig/OPTION_PRICING.md#val-hestontermstructure).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_heston_term_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_heston_term_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_heston_term_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_heston_term_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_heston_term_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_heston_term_greeks.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_heston_term_greeks.v0"></a>`v0` | `real` |  |
| <a name="fld-nag_opt_heston_term_greeks.segments"></a>`segments` | `heston_segment vector` |  |

### <a name="val-nag_opt_heston_calibrate"></a>`nag_opt_heston_calibrate`

```sml
val nag_opt_heston_calibrate : {
  spot : real, rate : real, divYield : real, quotes : heston_quote vector,
  initial : heston_params option, maxIter : int, tol : real
} -> heston_calibration_result
```

`nag_opt_heston_calibrate spec` calibrates Heston parameters to market option quotes.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid quotes or tolerances.

**Equivalents** [`OptionPricing.hestonCalibrate`](../../../finance/sig/OPTION_PRICING.md#val-hestoncalibrate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_heston_calibrate.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_heston_calibrate.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_heston_calibrate.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_heston_calibrate.quotes"></a>`quotes` | `heston_quote vector` |  |
| <a name="fld-nag_opt_heston_calibrate.initial"></a>`initial` | `heston_params option` |  |
| <a name="fld-nag_opt_heston_calibrate.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_opt_heston_calibrate.tol"></a>`tol` | `real` |  |

### <a name="val-nag_opt_amer_bs_price"></a>`nag_opt_amer_bs_price`

```sml
val nag_opt_amer_bs_price : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_amer_bs_price spec` computes the Bjerksund-Stensland American price ([`s30qc`](#val-s30qc)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30qc`](#val-s30qc) ([`nag_opt_amer_bs_price`](#val-nag_opt_amer_bs_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_amer_bs_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_amer_bs_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_amer_bs_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_amer_bs_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_amer_bs_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_amer_bs_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_amer_bs_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_amer_bs_greeks"></a>`nag_opt_amer_bs_greeks`

```sml
val nag_opt_amer_bs_greeks : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_amer_bs_greeks spec` computes Bjerksund-Stensland American price and Greeks ([`s30qd`](#val-s30qd)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30qd`](#val-s30qd) ([`nag_opt_amer_bs_greeks`](#val-nag_opt_amer_bs_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_amer_bs_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_amer_bs_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_amer_bs_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_amer_bs_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_amer_bs_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_amer_bs_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_amer_bs_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_amer_grid"></a>`nag_opt_amer_grid`

```sml
val nag_opt_amer_grid : {
  limits : FinanceLimits.t, kind : call_put, spot : real,
  strikes : Tensor.f64, expiries : Tensor.f64,
  rate : real, divYield : real, vol : real
} -> Tensor.f64
```

`nag_opt_amer_grid spec` evaluates American option prices over a 2D strike-expiry grid.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on shape, parameter, or [`FinanceLimits.t`](../../../finance/sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** [`OptionPricing.americanGrid`](../../../finance/sig/OPTION_PRICING.md#val-americangrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_amer_grid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-nag_opt_amer_grid.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_amer_grid.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_amer_grid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-nag_opt_amer_grid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-nag_opt_amer_grid.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_amer_grid.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_amer_grid.vol"></a>`vol` | `real` |  |

### <a name="val-nag_opt_amer_baw_price"></a>`nag_opt_amer_baw_price`

```sml
val nag_opt_amer_baw_price : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_amer_baw_price spec` computes the Barone-Adesi-Whaley American option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.americanBaw`](../../../finance/sig/OPTION_PRICING.md#val-americanbaw).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_amer_baw_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_amer_baw_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_amer_baw_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_amer_baw_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_amer_baw_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_amer_baw_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_amer_baw_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_amer_baw_greeks"></a>`nag_opt_amer_baw_greeks`

```sml
val nag_opt_amer_baw_greeks : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_amer_baw_greeks spec` computes Barone-Adesi-Whaley American price and Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.americanBaw`](../../../finance/sig/OPTION_PRICING.md#val-americanbaw).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_amer_baw_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_amer_baw_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_amer_baw_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_amer_baw_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_amer_baw_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_amer_baw_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_amer_baw_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_amer_tree"></a>`nag_opt_amer_tree`

```sml
val nag_opt_amer_tree : {
  kind : call_put, method : tree_method, steps : int, richardson : bool,
  spot : real, strike : real, rate : real, divYield : real, vol : real, expiry : real
} -> tree_result
```

`nag_opt_amer_tree spec` prices an American option on a CRR or Leisen-Reimer binomial tree.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters or step count.

**Equivalents** [`OptionPricing.americanTree`](../../../finance/sig/OPTION_PRICING.md#val-americantree).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_amer_tree.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_amer_tree.method"></a>`method` | `tree_method` |  |
| <a name="fld-nag_opt_amer_tree.steps"></a>`steps` | `int` |  |
| <a name="fld-nag_opt_amer_tree.richardson"></a>`richardson` | `bool` |  |
| <a name="fld-nag_opt_amer_tree.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_amer_tree.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_amer_tree.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_amer_tree.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_amer_tree.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_amer_tree.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_asian_geom_price"></a>`nag_opt_asian_geom_price`

```sml
val nag_opt_asian_geom_price : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_asian_geom_price spec` computes the geometric Asian option price ([`s30sa`](#val-s30sa)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30sa`](#val-s30sa) ([`nag_opt_asian_geom_price`](#val-nag_opt_asian_geom_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_asian_geom_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_asian_geom_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_asian_geom_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_asian_geom_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_asian_geom_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_asian_geom_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_asian_geom_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_asian_geom_greeks"></a>`nag_opt_asian_geom_greeks`

```sml
val nag_opt_asian_geom_greeks : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, vol : real, expiry : real
} -> greeks
```

`nag_opt_asian_geom_greeks spec` computes geometric Asian price and Greeks ([`s30sb`](#val-s30sb)).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** NAG [`s30sb`](#val-s30sb) ([`nag_opt_asian_geom_greeks`](#val-nag_opt_asian_geom_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_asian_geom_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_asian_geom_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_asian_geom_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_asian_geom_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_asian_geom_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_asian_geom_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_asian_geom_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_asian_arith_price"></a>`nag_opt_asian_arith_price`

```sml
val nag_opt_asian_arith_price : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, vol : real, expiry : real
} -> real
```

`nag_opt_asian_arith_price spec` computes the Turnbull-Wakeman arithmetic Asian price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.asianArithmetic`](../../../finance/sig/OPTION_PRICING.md#val-asianarithmetic).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_asian_arith_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_asian_arith_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_asian_arith_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_asian_arith_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_asian_arith_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_asian_arith_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_asian_arith_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_asian_arith_curran"></a>`nag_opt_asian_arith_curran`

```sml
val nag_opt_asian_arith_curran : {
  kind : call_put, spot : real, strike : real, rate : real,
  divYield : real, vol : real, expiry : real
} -> curran_result
```

`nag_opt_asian_arith_curran spec` computes the Curran conditioning arithmetic Asian price and bounds.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.asianArithmeticCurran`](../../../finance/sig/OPTION_PRICING.md#val-asianarithmeticcurran).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_asian_arith_curran.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_asian_arith_curran.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_asian_arith_curran.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_asian_arith_curran.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_asian_arith_curran.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_asian_arith_curran.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_asian_arith_curran.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_chooser_price"></a>`nag_opt_chooser_price`

```sml
val nag_opt_chooser_price : {
  chooserKind : chooser_kind, spot : real, choiceTime : real,
  rate : real, divYield : real, vol : real
} -> real
```

`nag_opt_chooser_price spec` computes the Rubinstein simple or complex chooser option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.chooser`](../../../finance/sig/OPTION_PRICING.md#val-chooser).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_chooser_price.chooserkind"></a>`chooserKind` | `chooser_kind` |  |
| <a name="fld-nag_opt_chooser_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_chooser_price.choicetime"></a>`choiceTime` | `real` |  |
| <a name="fld-nag_opt_chooser_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_chooser_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_chooser_price.vol"></a>`vol` | `real` |  |

### <a name="val-nag_opt_compound_price"></a>`nag_opt_compound_price`

```sml
val nag_opt_compound_price : {
  compoundKind : compound_kind, spot : real, strike1 : real, strike2 : real,
  expiry1 : real, expiry2 : real, rate : real, divYield : real, vol : real
} -> real
```

`nag_opt_compound_price spec` computes the Geske compound option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.compound`](../../../finance/sig/OPTION_PRICING.md#val-compound).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_compound_price.compoundkind"></a>`compoundKind` | `compound_kind` |  |
| <a name="fld-nag_opt_compound_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_compound_price.strike1"></a>`strike1` | `real` |  |
| <a name="fld-nag_opt_compound_price.strike2"></a>`strike2` | `real` |  |
| <a name="fld-nag_opt_compound_price.expiry1"></a>`expiry1` | `real` |  |
| <a name="fld-nag_opt_compound_price.expiry2"></a>`expiry2` | `real` |  |
| <a name="fld-nag_opt_compound_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_compound_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_compound_price.vol"></a>`vol` | `real` |  |

### <a name="val-nag_opt_forward_start_price"></a>`nag_opt_forward_start_price`

```sml
val nag_opt_forward_start_price : {
  kind : call_put, spot : real, strikeRatio : real, startTime : real,
  expiry : real, rate : real, divYield : real, vol : real
} -> real
```

`nag_opt_forward_start_price spec` computes the Rubinstein forward-start option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.forwardStart`](../../../finance/sig/OPTION_PRICING.md#val-forwardstart).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_forward_start_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_forward_start_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_forward_start_price.strikeratio"></a>`strikeRatio` | `real` |  |
| <a name="fld-nag_opt_forward_start_price.starttime"></a>`startTime` | `real` |  |
| <a name="fld-nag_opt_forward_start_price.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_forward_start_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_forward_start_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_forward_start_price.vol"></a>`vol` | `real` |  |

### <a name="val-nag_opt_forward_start_greeks"></a>`nag_opt_forward_start_greeks`

```sml
val nag_opt_forward_start_greeks : {
  kind : call_put, spot : real, strikeRatio : real, startTime : real,
  expiry : real, rate : real, divYield : real, vol : real
} -> greeks
```

`nag_opt_forward_start_greeks spec` computes forward-start price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.forwardStart`](../../../finance/sig/OPTION_PRICING.md#val-forwardstart).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_forward_start_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_forward_start_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_forward_start_greeks.strikeratio"></a>`strikeRatio` | `real` |  |
| <a name="fld-nag_opt_forward_start_greeks.starttime"></a>`startTime` | `real` |  |
| <a name="fld-nag_opt_forward_start_greeks.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_forward_start_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_forward_start_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_forward_start_greeks.vol"></a>`vol` | `real` |  |

### <a name="val-nag_opt_exchange_greeks"></a>`nag_opt_exchange_greeks`

```sml
val nag_opt_exchange_greeks : {
  spot1 : real, spot2 : real, quantity1 : real, quantity2 : real,
  divYield1 : real, divYield2 : real, vol1 : real, vol2 : real,
  corr : real, expiry : real
} -> exchange_greeks
```

`nag_opt_exchange_greeks spec` computes the Margrabe exchange option price and multi-asset Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.exchange`](../../../finance/sig/OPTION_PRICING.md#val-exchange).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_exchange_greeks.spot1"></a>`spot1` | `real` |  |
| <a name="fld-nag_opt_exchange_greeks.spot2"></a>`spot2` | `real` |  |
| <a name="fld-nag_opt_exchange_greeks.quantity1"></a>`quantity1` | `real` |  |
| <a name="fld-nag_opt_exchange_greeks.quantity2"></a>`quantity2` | `real` |  |
| <a name="fld-nag_opt_exchange_greeks.divyield1"></a>`divYield1` | `real` |  |
| <a name="fld-nag_opt_exchange_greeks.divyield2"></a>`divYield2` | `real` |  |
| <a name="fld-nag_opt_exchange_greeks.vol1"></a>`vol1` | `real` |  |
| <a name="fld-nag_opt_exchange_greeks.vol2"></a>`vol2` | `real` |  |
| <a name="fld-nag_opt_exchange_greeks.corr"></a>`corr` | `real` |  |
| <a name="fld-nag_opt_exchange_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_spread_price"></a>`nag_opt_spread_price`

```sml
val nag_opt_spread_price : {
  kind : call_put, method : spread_method, spot1 : real, spot2 : real,
  strike : real, rate : real, divYield1 : real, divYield2 : real,
  vol1 : real, vol2 : real, corr : real, expiry : real
} -> real
```

`nag_opt_spread_price spec` computes the two-asset spread option price (Kirk or Bjerksund-Stensland).

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.spread`](../../../finance/sig/OPTION_PRICING.md#val-spread).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_spread_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_spread_price.method"></a>`method` | `spread_method` |  |
| <a name="fld-nag_opt_spread_price.spot1"></a>`spot1` | `real` |  |
| <a name="fld-nag_opt_spread_price.spot2"></a>`spot2` | `real` |  |
| <a name="fld-nag_opt_spread_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_spread_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_spread_price.divyield1"></a>`divYield1` | `real` |  |
| <a name="fld-nag_opt_spread_price.divyield2"></a>`divYield2` | `real` |  |
| <a name="fld-nag_opt_spread_price.vol1"></a>`vol1` | `real` |  |
| <a name="fld-nag_opt_spread_price.vol2"></a>`vol2` | `real` |  |
| <a name="fld-nag_opt_spread_price.corr"></a>`corr` | `real` |  |
| <a name="fld-nag_opt_spread_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_quanto_price"></a>`nag_opt_quanto_price`

```sml
val nag_opt_quanto_price : {
  kind : call_put, spot : real, strike : real, fixedFxRate : real,
  domRate : real, forRate : real, forDivYield : real,
  assetVol : real, fxVol : real, fxCorr : real, expiry : real
} -> real
```

`nag_opt_quanto_price spec` computes the Reiner fixed-FX quanto option price.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.quanto`](../../../finance/sig/OPTION_PRICING.md#val-quanto).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_quanto_price.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_quanto_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_quanto_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_quanto_price.fixedfxrate"></a>`fixedFxRate` | `real` |  |
| <a name="fld-nag_opt_quanto_price.domrate"></a>`domRate` | `real` |  |
| <a name="fld-nag_opt_quanto_price.forrate"></a>`forRate` | `real` |  |
| <a name="fld-nag_opt_quanto_price.fordivyield"></a>`forDivYield` | `real` |  |
| <a name="fld-nag_opt_quanto_price.assetvol"></a>`assetVol` | `real` |  |
| <a name="fld-nag_opt_quanto_price.fxvol"></a>`fxVol` | `real` |  |
| <a name="fld-nag_opt_quanto_price.fxcorr"></a>`fxCorr` | `real` |  |
| <a name="fld-nag_opt_quanto_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_quanto_greeks"></a>`nag_opt_quanto_greeks`

```sml
val nag_opt_quanto_greeks : {
  kind : call_put, spot : real, strike : real, fixedFxRate : real,
  domRate : real, forRate : real, forDivYield : real,
  assetVol : real, fxVol : real, fxCorr : real, expiry : real
} -> greeks
```

`nag_opt_quanto_greeks spec` computes the Reiner quanto option price and analytical Greeks.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on invalid parameters.

**Equivalents** [`OptionPricing.quanto`](../../../finance/sig/OPTION_PRICING.md#val-quanto).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_quanto_greeks.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_quanto_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_quanto_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_quanto_greeks.fixedfxrate"></a>`fixedFxRate` | `real` |  |
| <a name="fld-nag_opt_quanto_greeks.domrate"></a>`domRate` | `real` |  |
| <a name="fld-nag_opt_quanto_greeks.forrate"></a>`forRate` | `real` |  |
| <a name="fld-nag_opt_quanto_greeks.fordivyield"></a>`forDivYield` | `real` |  |
| <a name="fld-nag_opt_quanto_greeks.assetvol"></a>`assetVol` | `real` |  |
| <a name="fld-nag_opt_quanto_greeks.fxvol"></a>`fxVol` | `real` |  |
| <a name="fld-nag_opt_quanto_greeks.fxcorr"></a>`fxCorr` | `real` |  |
| <a name="fld-nag_opt_quanto_greeks.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_implied_vol_black"></a>`nag_opt_implied_vol_black`

```sml
val nag_opt_implied_vol_black : {
  kind : call_put, forward : real, strike : real,
  discountFactor : real, expiry : real, targetPrice : real
} -> real
```

`nag_opt_implied_vol_black spec` computes machine-precision Black-76 implied volatility.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on arbitrage-bound violation or invalid inputs.

**Equivalents** [`OptionPricing.impliedVolBlack`](../../../finance/sig/OPTION_PRICING.md#val-impliedvolblack).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_implied_vol_black.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_implied_vol_black.forward"></a>`forward` | `real` |  |
| <a name="fld-nag_opt_implied_vol_black.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_implied_vol_black.discountfactor"></a>`discountFactor` | `real` |  |
| <a name="fld-nag_opt_implied_vol_black.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_implied_vol_black.targetprice"></a>`targetPrice` | `real` |  |

### <a name="val-nag_opt_implied_vol_black_grid"></a>`nag_opt_implied_vol_black_grid`

```sml
val nag_opt_implied_vol_black_grid : {
  limits : FinanceLimits.t, kind : call_put, forwards : Tensor.f64,
  strikes : Tensor.f64, expiries : Tensor.f64,
  discountFactors : Tensor.f64, targetPrices : Tensor.f64
} -> Tensor.f64
```

`nag_opt_implied_vol_black_grid spec` inverts a 2D strike-expiry grid of Black-76 prices.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on shape, arbitrage-bound, or [`FinanceLimits.t`](../../../finance/sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** [`OptionPricing.impliedVolBlackGrid`](../../../finance/sig/OPTION_PRICING.md#val-impliedvolblackgrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_implied_vol_black_grid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-nag_opt_implied_vol_black_grid.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_implied_vol_black_grid.forwards"></a>`forwards` | `Tensor.f64` |  |
| <a name="fld-nag_opt_implied_vol_black_grid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-nag_opt_implied_vol_black_grid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-nag_opt_implied_vol_black_grid.discountfactors"></a>`discountFactors` | `Tensor.f64` |  |
| <a name="fld-nag_opt_implied_vol_black_grid.targetprices"></a>`targetPrices` | `Tensor.f64` |  |

### <a name="val-nag_opt_implied_vol_normal"></a>`nag_opt_implied_vol_normal`

```sml
val nag_opt_implied_vol_normal : {
  kind : call_put, forward : real, strike : real,
  discountFactor : real, expiry : real, targetPrice : real
} -> real
```

`nag_opt_implied_vol_normal spec` computes Bachelier normal implied volatility.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on arbitrage-bound violation or invalid inputs.

**Equivalents** [`OptionPricing.impliedVolNormal`](../../../finance/sig/OPTION_PRICING.md#val-impliedvolnormal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_implied_vol_normal.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_implied_vol_normal.forward"></a>`forward` | `real` |  |
| <a name="fld-nag_opt_implied_vol_normal.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_implied_vol_normal.discountfactor"></a>`discountFactor` | `real` |  |
| <a name="fld-nag_opt_implied_vol_normal.expiry"></a>`expiry` | `real` |  |
| <a name="fld-nag_opt_implied_vol_normal.targetprice"></a>`targetPrice` | `real` |  |

### <a name="val-nag_opt_implied_vol_normal_grid"></a>`nag_opt_implied_vol_normal_grid`

```sml
val nag_opt_implied_vol_normal_grid : {
  limits : FinanceLimits.t, kind : call_put, forwards : Tensor.f64,
  strikes : Tensor.f64, expiries : Tensor.f64,
  discountFactors : Tensor.f64, targetPrices : Tensor.f64
} -> Tensor.f64
```

`nag_opt_implied_vol_normal_grid spec` inverts a 2D strike-expiry grid of Bachelier prices.

**Raises** [`FinanceError.Error`](../../../finance/sig/FINANCE_ERROR.md#exn-error) on shape, arbitrage-bound, or [`FinanceLimits.t`](../../../finance/sig/FINANCE_LIMITS.md#type-t) violation.

**Equivalents** [`OptionPricing.impliedVolNormalGrid`](../../../finance/sig/OPTION_PRICING.md#val-impliedvolnormalgrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_implied_vol_normal_grid.limits"></a>`limits` | `FinanceLimits.t` |  |
| <a name="fld-nag_opt_implied_vol_normal_grid.kind"></a>`kind` | `call_put` |  |
| <a name="fld-nag_opt_implied_vol_normal_grid.forwards"></a>`forwards` | `Tensor.f64` |  |
| <a name="fld-nag_opt_implied_vol_normal_grid.strikes"></a>`strikes` | `Tensor.f64` |  |
| <a name="fld-nag_opt_implied_vol_normal_grid.expiries"></a>`expiries` | `Tensor.f64` |  |
| <a name="fld-nag_opt_implied_vol_normal_grid.discountfactors"></a>`discountFactors` | `Tensor.f64` |  |
| <a name="fld-nag_opt_implied_vol_normal_grid.targetprices"></a>`targetPrices` | `Tensor.f64` |  |

---

<sub>Generated by runedoc from lib/compat/nag/finance/nag\_s30\_sig.sml; do not edit.</sub>
