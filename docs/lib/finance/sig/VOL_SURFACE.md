# signature VOL_SURFACE

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **VOL_SURFACE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/finance/vol\_surface\_sig.sml](../../../../lib/finance/vol_surface_sig.sml) |

## Synopsis

```sml
signature VOL_SURFACE
structure VolSurface :> VOL_SURFACE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`VolSurface`](../str/VolSurface.md) |  | [lib/finance/vol\_surface.sml](../../../../lib/finance/vol_surface.sml) |

Arbitrage-aware implied volatility surfaces: total-variance interpolation,
Gatheral SVI, Hagan SABR (lognormal Black and normal Bachelier), FX Delta
risk-reversal/butterfly smile inversion, Dupire local volatility, and
calendar/butterfly no-arbitrage checks.

**Equivalents** QuantLib `BlackVolTermStructure` / `SABR` / `SVI`; OpenGamma Strata `BlackVolatilitySurface`.

## Interface

<pre>
signature VOL_SURFACE =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-vol_quote_type">vol_quote_type</a> =
      <a href="#con-lognormalblack">LognormalBlack</a>
    | <a href="#con-normalbachelier">NormalBachelier</a>
  type <a href="#type-svi_params">svi_params</a> = {<a href="#fld-svi_params.a">a</a> : real, <a href="#fld-svi_params.b">b</a> : real, <a href="#fld-svi_params.rho">rho</a> : real, <a href="#fld-svi_params.m">m</a> : real, <a href="#fld-svi_params.sigma">sigma</a> : real}
  type <a href="#type-sabr_params">sabr_params</a> = {<a href="#fld-sabr_params.alpha">alpha</a> : real, <a href="#fld-sabr_params.beta">beta</a> : real, <a href="#fld-sabr_params.rho">rho</a> : real, <a href="#fld-sabr_params.nu">nu</a> : real}
  type <a href="#type-fx_delta_slice">fx_delta_slice</a> = {
    <a href="#fld-fx_delta_slice.expiry">expiry</a> : real,
    <a href="#fld-fx_delta_slice.forward">forward</a> : real,
    <a href="#fld-fx_delta_slice.atmvol">atmVol</a> : real,
    <a href="#fld-fx_delta_slice.rr25">rr25</a> : real,
    <a href="#fld-fx_delta_slice.bf25">bf25</a> : real,
    <a href="#fld-fx_delta_slice.rr10">rr10</a> : real option,
    <a href="#fld-fx_delta_slice.bf10">bf10</a> : real option
  }
  type <a href="#type-arbitrage_report">arbitrage_report</a> = {
    <a href="#fld-arbitrage_report.calendarfree">calendarFree</a> : bool,
    <a href="#fld-arbitrage_report.butterflyfree">butterflyFree</a> : bool,
    <a href="#fld-arbitrage_report.mintotalvarianceslope">minTotalVarianceSlope</a> : real,
    <a href="#fld-arbitrage_report.mindensityproxy">minDensityProxy</a> : real,
    <a href="#fld-arbitrage_report.notes">notes</a> : string list
  }
  val <a href="#val-maxslices">maxSlices</a> : int
  val <a href="#val-flatblack">flatBlack</a> : {
    <a href="#fld-flatblack.id">id</a> : string,
    <a href="#fld-flatblack.asof">asOf</a> : CivilDate.t,
    <a href="#fld-flatblack.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-flatblack.vol">vol</a> : real
  } -&gt; t
  val <a href="#val-flatnormal">flatNormal</a> : {
    <a href="#fld-flatnormal.id">id</a> : string,
    <a href="#fld-flatnormal.asof">asOf</a> : CivilDate.t,
    <a href="#fld-flatnormal.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-flatnormal.normalvol">normalVol</a> : real
  } -&gt; t
  val <a href="#val-fromstrikegrid">fromStrikeGrid</a> : {
    <a href="#fld-fromstrikegrid.id">id</a> : string,
    <a href="#fld-fromstrikegrid.asof">asOf</a> : CivilDate.t,
    <a href="#fld-fromstrikegrid.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-fromstrikegrid.quotetype">quoteType</a> : vol_quote_type,
    <a href="#fld-fromstrikegrid.expiries">expiries</a> : real vector,
    <a href="#fld-fromstrikegrid.forwards">forwards</a> : real vector,
    <a href="#fld-fromstrikegrid.strikes">strikes</a> : real vector,
    <a href="#fld-fromstrikegrid.vols">vols</a> : real vector vector
  } -&gt; t
  val <a href="#val-fromsvislices">fromSviSlices</a> : {
    <a href="#fld-fromsvislices.id">id</a> : string,
    <a href="#fld-fromsvislices.asof">asOf</a> : CivilDate.t,
    <a href="#fld-fromsvislices.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-fromsvislices.slices">slices</a> : {expiry : real, forward : real, params : svi_params} vector
  } -&gt; t
  val <a href="#val-fromsabrslices">fromSabrSlices</a> : {
    <a href="#fld-fromsabrslices.id">id</a> : string,
    <a href="#fld-fromsabrslices.asof">asOf</a> : CivilDate.t,
    <a href="#fld-fromsabrslices.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-fromsabrslices.quotetype">quoteType</a> : vol_quote_type,
    <a href="#fld-fromsabrslices.slices">slices</a> : {expiry : real, forward : real, params : sabr_params} vector
  } -&gt; t
  val <a href="#val-fromfxdeltaslices">fromFxDeltaSlices</a> : {
    <a href="#fld-fromfxdeltaslices.id">id</a> : string,
    <a href="#fld-fromfxdeltaslices.asof">asOf</a> : CivilDate.t,
    <a href="#fld-fromfxdeltaslices.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-fromfxdeltaslices.slices">slices</a> : fx_delta_slice vector
  } -&gt; t
  val <a href="#val-svitotalvariance">sviTotalVariance</a> : svi_params -&gt; real -&gt; real
  val <a href="#val-sabrimpliedvolblack">sabrImpliedVolBlack</a> : sabr_params -&gt; {<a href="#fld-sabrimpliedvolblack.forward">forward</a> : real, <a href="#fld-sabrimpliedvolblack.strike">strike</a> : real, <a href="#fld-sabrimpliedvolblack.expiry">expiry</a> : real} -&gt; real
  val <a href="#val-sabrimpliedvolnormal">sabrImpliedVolNormal</a> : sabr_params -&gt; {<a href="#fld-sabrimpliedvolnormal.forward">forward</a> : real, <a href="#fld-sabrimpliedvolnormal.strike">strike</a> : real, <a href="#fld-sabrimpliedvolnormal.expiry">expiry</a> : real} -&gt; real
  val <a href="#val-calibratesvislice">calibrateSviSlice</a> : {
    <a href="#fld-calibratesvislice.expiry">expiry</a> : real,
    <a href="#fld-calibratesvislice.forward">forward</a> : real,
    <a href="#fld-calibratesvislice.strikes">strikes</a> : real vector,
    <a href="#fld-calibratesvislice.blackvols">blackVols</a> : real vector
  } -&gt; {params : svi_params, rmseVol : real}
  val <a href="#val-calibratesabrslice">calibrateSabrSlice</a> : {
    <a href="#fld-calibratesabrslice.expiry">expiry</a> : real,
    <a href="#fld-calibratesabrslice.forward">forward</a> : real,
    <a href="#fld-calibratesabrslice.beta">beta</a> : real,
    <a href="#fld-calibratesabrslice.strikes">strikes</a> : real vector,
    <a href="#fld-calibratesabrslice.vols">vols</a> : real vector,
    <a href="#fld-calibratesabrslice.quotetype">quoteType</a> : vol_quote_type
  } -&gt; {params : sabr_params, rmseVol : real}
  val <a href="#val-id">id</a> : t -&gt; string
  val <a href="#val-asof">asOf</a> : t -&gt; CivilDate.t
  val <a href="#val-daycount">dayCount</a> : t -&gt; BusinessCalendar.day_count
  val <a href="#val-quotetype">quoteType</a> : t -&gt; vol_quote_type
  val <a href="#val-impliedvolblack">impliedVolBlack</a> : t -&gt; {<a href="#fld-impliedvolblack.expiry">expiry</a> : real, <a href="#fld-impliedvolblack.forward">forward</a> : real, <a href="#fld-impliedvolblack.strike">strike</a> : real} -&gt; real
  val <a href="#val-impliedvolblackatdate">impliedVolBlackAtDate</a> : t -&gt; {<a href="#fld-impliedvolblackatdate.expirydate">expiryDate</a> : CivilDate.t, <a href="#fld-impliedvolblackatdate.forward">forward</a> : real, <a href="#fld-impliedvolblackatdate.strike">strike</a> : real} -&gt; real
  val <a href="#val-impliedvolnormal">impliedVolNormal</a> : t -&gt; {<a href="#fld-impliedvolnormal.expiry">expiry</a> : real, <a href="#fld-impliedvolnormal.forward">forward</a> : real, <a href="#fld-impliedvolnormal.strike">strike</a> : real} -&gt; real
  val <a href="#val-totalvariance">totalVariance</a> : t -&gt; {<a href="#fld-totalvariance.expiry">expiry</a> : real, <a href="#fld-totalvariance.forward">forward</a> : real, <a href="#fld-totalvariance.strike">strike</a> : real} -&gt; real
  val <a href="#val-localvoldupire">localVolDupire</a> : t -&gt; {<a href="#fld-localvoldupire.expiry">expiry</a> : real, <a href="#fld-localvoldupire.forward">forward</a> : real, <a href="#fld-localvoldupire.strike">strike</a> : real} -&gt; real
  val <a href="#val-checkarbitrage">checkArbitrage</a> : t -&gt; {
    <a href="#fld-checkarbitrage.expiries">expiries</a> : real vector,
    <a href="#fld-checkarbitrage.forwards">forwards</a> : real vector,
    <a href="#fld-checkarbitrage.logmoneynessgrid">logMoneynessGrid</a> : real vector
  } -&gt; arbitrage_report
  val <a href="#val-parallelshiftvol">parallelShiftVol</a> : t * real -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable calibrated implied volatility surface.

### <a name="type-vol_quote_type"></a>`vol_quote_type`

```sml
datatype vol_quote_type =
    LognormalBlack
  | NormalBachelier
```

Volatility quoting convention (lognormal Black vs. normal Bachelier for low/negative rates).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lognormalblack"></a>`LognormalBlack` |  | Geometric Brownian / Black-76 lognormal volatility `sigma_B`. |
| <a name="con-normalbachelier"></a>`NormalBachelier` |  | Arithmetic Brownian / Bachelier normal volatility `sigma_N`. |

### <a name="type-svi_params"></a>`svi_params`

```sml
type svi_params = {a : real, b : real, rho : real, m : real, sigma : real}
```

Gatheral raw SVI total-variance slice parameters `w(k) = a + b*(rho*(k - m) + sqrt((k - m)^2 + sigma^2))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svi_params.a"></a>`a` | `real` |  |
| <a name="fld-svi_params.b"></a>`b` | `real` |  |
| <a name="fld-svi_params.rho"></a>`rho` | `real` |  |
| <a name="fld-svi_params.m"></a>`m` | `real` |  |
| <a name="fld-svi_params.sigma"></a>`sigma` | `real` |  |

### <a name="type-sabr_params"></a>`sabr_params`

```sml
type sabr_params = {alpha : real, beta : real, rho : real, nu : real}
```

Hagan et al. (2002) SABR stochastic-volatility parameters (`alpha > 0`, `beta in [0, 1]`, `|rho| < 1`, `nu >= 0`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sabr_params.alpha"></a>`alpha` | `real` |  |
| <a name="fld-sabr_params.beta"></a>`beta` | `real` |  |
| <a name="fld-sabr_params.rho"></a>`rho` | `real` |  |
| <a name="fld-sabr_params.nu"></a>`nu` | `real` |  |

### <a name="type-fx_delta_slice"></a>`fx_delta_slice`

```sml
type fx_delta_slice = {
  expiry : real,
  forward : real,
  atmVol : real,
  rr25 : real,
  bf25 : real,
  rr10 : real option,
  bf10 : real option
}
```

Market-standard FX Delta-quoted smile slice (ATM straddle + 25D/10D Risk Reversal and Butterfly).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fx_delta_slice.expiry"></a>`expiry` | `real` |  |
| <a name="fld-fx_delta_slice.forward"></a>`forward` | `real` |  |
| <a name="fld-fx_delta_slice.atmvol"></a>`atmVol` | `real` |  |
| <a name="fld-fx_delta_slice.rr25"></a>`rr25` | `real` |  |
| <a name="fld-fx_delta_slice.bf25"></a>`bf25` | `real` |  |
| <a name="fld-fx_delta_slice.rr10"></a>`rr10` | `real option` |  |
| <a name="fld-fx_delta_slice.bf10"></a>`bf10` | `real option` |  |

### <a name="type-arbitrage_report"></a>`arbitrage_report`

```sml
type arbitrage_report = {
  calendarFree : bool,
  butterflyFree : bool,
  minTotalVarianceSlope : real,
  minDensityProxy : real,
  notes : string list
}
```

Diagnostic report of calendar-spread (`d_T w >= 0`) and Durrleman butterfly (`g(k) >= 0`) no-arbitrage checks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arbitrage_report.calendarfree"></a>`calendarFree` | `bool` |  |
| <a name="fld-arbitrage_report.butterflyfree"></a>`butterflyFree` | `bool` |  |
| <a name="fld-arbitrage_report.mintotalvarianceslope"></a>`minTotalVarianceSlope` | `real` |  |
| <a name="fld-arbitrage_report.mindensityproxy"></a>`minDensityProxy` | `real` |  |
| <a name="fld-arbitrage_report.notes"></a>`notes` | `string list` |  |

### <a name="val-maxslices"></a>`maxSlices`

```sml
val maxSlices : int
```

Maximum expiry slices permitted on a surface (`128`).

### <a name="val-flatblack"></a>`flatBlack`

```sml
val flatBlack : {
  id : string,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  vol : real
} -> t
```

`flatBlack spec` constructs a constant lognormal Black volatility surface.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#vol spec <= 0.0` or non-finite.

**Example** `let val s = flatBlack {id = "SPX", asOf = CivilDate.fromYmd {year = 2026, month = 1, day = 1}, dayCount = BusinessCalendar.Act365Fixed, vol = 0.2} in Real.abs (impliedVolBlack s {expiry = 1.0, forward = 100.0, strike = 100.0} - 0.2) < 1.0e~15 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flatblack.id"></a>`id` | `string` |  |
| <a name="fld-flatblack.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-flatblack.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-flatblack.vol"></a>`vol` | `real` |  |

### <a name="val-flatnormal"></a>`flatNormal`

```sml
val flatNormal : {
  id : string,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  normalVol : real
} -> t
```

`flatNormal spec` constructs a constant Bachelier normal volatility surface.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#normalVol spec <= 0.0` or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flatnormal.id"></a>`id` | `string` |  |
| <a name="fld-flatnormal.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-flatnormal.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-flatnormal.normalvol"></a>`normalVol` | `real` |  |

### <a name="val-fromstrikegrid"></a>`fromStrikeGrid`

```sml
val fromStrikeGrid : {
  id : string,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  quoteType : vol_quote_type,
  expiries : real vector,
  forwards : real vector,
  strikes : real vector,
  vols : real vector vector
} -> t
```

`fromStrikeGrid spec` builds a total-variance surface interpolated via PCHIP in log-moneyness and linear total variance across expiries.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on mismatched dimensions, non-increasing expiries/strikes, or non-positive volatilities.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromstrikegrid.id"></a>`id` | `string` |  |
| <a name="fld-fromstrikegrid.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-fromstrikegrid.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-fromstrikegrid.quotetype"></a>`quoteType` | `vol_quote_type` |  |
| <a name="fld-fromstrikegrid.expiries"></a>`expiries` | `real vector` |  |
| <a name="fld-fromstrikegrid.forwards"></a>`forwards` | `real vector` |  |
| <a name="fld-fromstrikegrid.strikes"></a>`strikes` | `real vector` |  |
| <a name="fld-fromstrikegrid.vols"></a>`vols` | `real vector vector` |  |

### <a name="val-fromsvislices"></a>`fromSviSlices`

```sml
val fromSviSlices : {
  id : string,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  slices : {expiry : real, forward : real, params : svi_params} vector
} -> t
```

`fromSviSlices spec` builds a surface from calibrated Gatheral SVI expiry slices interpolated linearly in total variance.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid SVI constraints or non-increasing expiries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsvislices.id"></a>`id` | `string` |  |
| <a name="fld-fromsvislices.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-fromsvislices.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-fromsvislices.slices"></a>`slices` | `{expiry : real, forward : real, params : svi_params} vector` |  |

### <a name="val-fromsabrslices"></a>`fromSabrSlices`

```sml
val fromSabrSlices : {
  id : string,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  quoteType : vol_quote_type,
  slices : {expiry : real, forward : real, params : sabr_params} vector
} -> t
```

`fromSabrSlices spec` builds a surface from Hagan SABR expiry slices under `#quoteType spec`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid SABR parameters or non-increasing expiries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsabrslices.id"></a>`id` | `string` |  |
| <a name="fld-fromsabrslices.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-fromsabrslices.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-fromsabrslices.quotetype"></a>`quoteType` | `vol_quote_type` |  |
| <a name="fld-fromsabrslices.slices"></a>`slices` | `{expiry : real, forward : real, params : sabr_params} vector` |  |

### <a name="val-fromfxdeltaslices"></a>`fromFxDeltaSlices`

```sml
val fromFxDeltaSlices : {
  id : string,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  slices : fx_delta_slice vector
} -> t
```

`fromFxDeltaSlices spec` inverts market-standard FX Delta quotes (`ATM`, `25D`/`10D` RR &amp; BF) to strike space and fits SABR expiry slices.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on non-positive forwards/ATM vols or invalid delta spreads.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfxdeltaslices.id"></a>`id` | `string` |  |
| <a name="fld-fromfxdeltaslices.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-fromfxdeltaslices.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-fromfxdeltaslices.slices"></a>`slices` | `fx_delta_slice vector` |  |

### <a name="val-svitotalvariance"></a>`sviTotalVariance`

```sml
val sviTotalVariance : svi_params -> real -> real
```

`sviTotalVariance params k` evaluates Gatheral raw SVI total variance `w(k)` at log-moneyness `k = ln(K / F)`.

### <a name="val-sabrimpliedvolblack"></a>`sabrImpliedVolBlack`

```sml
val sabrImpliedVolBlack : sabr_params -> {forward : real, strike : real, expiry : real} -> real
```

`sabrImpliedVolBlack params q` evaluates the Hagan (2002) lognormal Black implied volatility for `q`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `forward <= 0`, `strike <= 0`, `expiry <= 0`, or SABR parameters are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sabrimpliedvolblack.forward"></a>`forward` | `real` |  |
| <a name="fld-sabrimpliedvolblack.strike"></a>`strike` | `real` |  |
| <a name="fld-sabrimpliedvolblack.expiry"></a>`expiry` | `real` |  |

### <a name="val-sabrimpliedvolnormal"></a>`sabrImpliedVolNormal`

```sml
val sabrImpliedVolNormal : sabr_params -> {forward : real, strike : real, expiry : real} -> real
```

`sabrImpliedVolNormal params q` evaluates the Hagan (2002) Bachelier normal implied volatility for `q`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `expiry <= 0` or SABR parameters are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sabrimpliedvolnormal.forward"></a>`forward` | `real` |  |
| <a name="fld-sabrimpliedvolnormal.strike"></a>`strike` | `real` |  |
| <a name="fld-sabrimpliedvolnormal.expiry"></a>`expiry` | `real` |  |

### <a name="val-calibratesvislice"></a>`calibrateSviSlice`

```sml
val calibrateSviSlice : {
  expiry : real,
  forward : real,
  strikes : real vector,
  blackVols : real vector
} -> {params : svi_params, rmseVol : real}
```

`calibrateSviSlice spec` fits no-arbitrage-constrained SVI parameters to strike/Black-vol pairs via damped least squares.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if fewer than 3 valid quotes are supplied.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calibratesvislice.expiry"></a>`expiry` | `real` |  |
| <a name="fld-calibratesvislice.forward"></a>`forward` | `real` |  |
| <a name="fld-calibratesvislice.strikes"></a>`strikes` | `real vector` |  |
| <a name="fld-calibratesvislice.blackvols"></a>`blackVols` | `real vector` |  |

### <a name="val-calibratesabrslice"></a>`calibrateSabrSlice`

```sml
val calibrateSabrSlice : {
  expiry : real,
  forward : real,
  beta : real,
  strikes : real vector,
  vols : real vector,
  quoteType : vol_quote_type
} -> {params : sabr_params, rmseVol : real}
```

`calibrateSabrSlice spec` fits SABR `(alpha, rho, nu)` for fixed `#beta spec` to strike/vol quotes under `#quoteType spec`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if fewer than 3 valid quotes are supplied or `beta` is outside `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calibratesabrslice.expiry"></a>`expiry` | `real` |  |
| <a name="fld-calibratesabrslice.forward"></a>`forward` | `real` |  |
| <a name="fld-calibratesabrslice.beta"></a>`beta` | `real` |  |
| <a name="fld-calibratesabrslice.strikes"></a>`strikes` | `real vector` |  |
| <a name="fld-calibratesabrslice.vols"></a>`vols` | `real vector` |  |
| <a name="fld-calibratesabrslice.quotetype"></a>`quoteType` | `vol_quote_type` |  |

### <a name="val-id"></a>`id`

```sml
val id : t -> string
```

`id s` returns the surface identifier of `s`.

### <a name="val-asof"></a>`asOf`

```sml
val asOf : t -> CivilDate.t
```

`asOf s` returns the anchor valuation date of `s`.

### <a name="val-daycount"></a>`dayCount`

```sml
val dayCount : t -> BusinessCalendar.day_count
```

`dayCount s` returns the year-fraction convention of `s`.

### <a name="val-quotetype"></a>`quoteType`

```sml
val quoteType : t -> vol_quote_type
```

`quoteType s` returns the native quoting convention of `s`.

### <a name="val-impliedvolblack"></a>`impliedVolBlack`

```sml
val impliedVolBlack : t -> {expiry : real, forward : real, strike : real} -> real
```

`impliedVolBlack s q` evaluates the lognormal Black implied volatility at `q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-impliedvolblack.expiry"></a>`expiry` | `real` |  |
| <a name="fld-impliedvolblack.forward"></a>`forward` | `real` |  |
| <a name="fld-impliedvolblack.strike"></a>`strike` | `real` |  |

### <a name="val-impliedvolblackatdate"></a>`impliedVolBlackAtDate`

```sml
val impliedVolBlackAtDate : t -> {expiryDate : CivilDate.t, forward : real, strike : real} -> real
```

`impliedVolBlackAtDate s q` evaluates the lognormal Black implied volatility at `#expiryDate q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-impliedvolblackatdate.expirydate"></a>`expiryDate` | `CivilDate.t` |  |
| <a name="fld-impliedvolblackatdate.forward"></a>`forward` | `real` |  |
| <a name="fld-impliedvolblackatdate.strike"></a>`strike` | `real` |  |

### <a name="val-impliedvolnormal"></a>`impliedVolNormal`

```sml
val impliedVolNormal : t -> {expiry : real, forward : real, strike : real} -> real
```

`impliedVolNormal s q` evaluates the Bachelier normal implied volatility at `q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-impliedvolnormal.expiry"></a>`expiry` | `real` |  |
| <a name="fld-impliedvolnormal.forward"></a>`forward` | `real` |  |
| <a name="fld-impliedvolnormal.strike"></a>`strike` | `real` |  |

### <a name="val-totalvariance"></a>`totalVariance`

```sml
val totalVariance : t -> {expiry : real, forward : real, strike : real} -> real
```

`totalVariance s q` evaluates total lognormal variance `w(k, T) = T * sigma_B^2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-totalvariance.expiry"></a>`expiry` | `real` |  |
| <a name="fld-totalvariance.forward"></a>`forward` | `real` |  |
| <a name="fld-totalvariance.strike"></a>`strike` | `real` |  |

### <a name="val-localvoldupire"></a>`localVolDupire`

```sml
val localVolDupire : t -> {expiry : real, forward : real, strike : real} -> real
```

`localVolDupire s q` evaluates Dupire local volatility `sigma_loc(K, T)` from total-variance finite differences.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-localvoldupire.expiry"></a>`expiry` | `real` |  |
| <a name="fld-localvoldupire.forward"></a>`forward` | `real` |  |
| <a name="fld-localvoldupire.strike"></a>`strike` | `real` |  |

### <a name="val-checkarbitrage"></a>`checkArbitrage`

```sml
val checkArbitrage : t -> {
  expiries : real vector,
  forwards : real vector,
  logMoneynessGrid : real vector
} -> arbitrage_report
```

`checkArbitrage s grid` checks calendar-spread and Durrleman butterfly no-arbitrage across `grid`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkarbitrage.expiries"></a>`expiries` | `real vector` |  |
| <a name="fld-checkarbitrage.forwards"></a>`forwards` | `real vector` |  |
| <a name="fld-checkarbitrage.logmoneynessgrid"></a>`logMoneynessGrid` | `real vector` |  |

### <a name="val-parallelshiftvol"></a>`parallelShiftVol`

```sml
val parallelShiftVol : t * real -> t
```

`parallelShiftVol (s, shiftAbs)` shifts the surface volatility uniformly by `shiftAbs` (floored at `1e~4`).

---

<sub>Generated by runedoc from lib/finance/vol\_surface\_sig.sml; do not edit.</sub>
