(* Multi-curve interest-rate term structures: OIS/CSA discount curves, IBOR/RFR
   tenor projection curves, FX-swap-implied cross-currency basis curves,
   arbitrage-aware interpolation, and Brent sequential bootstrapping.

   Area: Mathematics, time, and finance

   Equivalents: QuantLib `YieldTermStructure` / `PiecewiseYieldCurve`; OpenGamma Strata `DiscountCurve`. *)
signature YIELD_CURVE =
sig
  (* Immutable calibrated yield term structure anchored at a valuation date `asOf`. *)
  type t

  (* Arbitrage-aware curve interpolation scheme between calibrated maturity pillars. *)
  datatype interp_kind =
      LogLinearDiscount (* Piecewise-linear log discount factor (piecewise-constant instantaneous forward rate). *)
    | MonotonePchipZero (* Fritsch-Carlson shape-preserving PCHIP cubic spline on continuous zero rates. *)
    | LogCubicDiscount  (* Not-a-knot cubic spline on log discount factors with flat-forward extrapolation. *)

  (* Rate compounding convention for zero-rate extraction and construction. *)
  datatype rate_compounding =
      Continuous      (* Continuous compounding `P(0, t) = exp(-r * t)`. *)
    | Simple          (* Simple money-market compounding `P(0, t) = 1 / (1 + r * t)`. *)
    | Periodic of int (* Periodic compounding `m` times per year `P(0, t) = (1 + r / m)^(-m * t)`. *)

  (* Par market calibration instrument consumed by single- and dual-curve bootstrappers. *)
  datatype rate_helper =
      DepositHelper of {
        tenorLabel : string,
        startDate : CivilDate.t,
        maturity : CivilDate.t,
        rate : real,
        dayCount : BusinessCalendar.day_count
      } (* Cash / money-market deposit quote. *)
    | FraHelper of {
        tenorLabel : string,
        startDate : CivilDate.t,
        endDate : CivilDate.t,
        rate : real,
        dayCount : BusinessCalendar.day_count
      } (* Forward Rate Agreement fixing over `[startDate, endDate]`. *)
    | OisSwapHelper of {
        tenorLabel : string,
        schedule : BusinessCalendar.schedule_spec,
        fixedRate : real,
        fixedDayCount : BusinessCalendar.day_count,
        floatDayCount : BusinessCalendar.day_count
      } (* Single-curve par OIS swap quote bootstrapping the CSA discount curve. *)
    | IborSwapHelper of {
        tenorLabel : string,
        fixedSchedule : BusinessCalendar.schedule_spec,
        floatSchedule : BusinessCalendar.schedule_spec,
        fixedRate : real,
        fixedDayCount : BusinessCalendar.day_count,
        floatDayCount : BusinessCalendar.day_count
      } (* Par fixed-vs-floating IBOR swap quote bootstrapping a tenor projection curve given an OIS discount curve. *)
    | ZeroBondHelper of {
        tenorLabel : string,
        maturity : CivilDate.t,
        pricePct : real
      } (* Zero-coupon bond quoted in percent of par (`100.0 = par`). *)
    | CouponBondHelper of {
        tenorLabel : string,
        schedule : BusinessCalendar.schedule_spec,
        couponRate : real,
        dirtyPricePct : real,
        dayCount : BusinessCalendar.day_count
      } (* Fixed-coupon bond quoted at dirty price in percent of par. *)

  (* Maximum number of calibration pillars permitted per curve (`512`) to bound bootstrap work. *)
  val maxPillars : int

  (* `flat spec` builds a flat continuously compounded yield curve at `#continuousRate spec`.

     Raises: `FinanceError.Error` if `#continuousRate spec` is non-finite.

     Example: `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val c = flat {id = "USD-OIS", currency = Money.usd, asOf = d0, continuousRate = 0.04, dayCount = BusinessCalendar.Act365Fixed} in Real.abs (discount (c, d0) - 1.0) < 1.0e~15 end` *)
  val flat : {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    continuousRate : real,
    dayCount : BusinessCalendar.day_count
  } -> t

  (* `fromDiscountFactors spec` builds a curve directly from strictly increasing pillar dates and positive discount factors.

     Raises: `FinanceError.Error` if pillars are empty, unsorted, exceed `maxPillars`, or have non-positive discount factors. *)
  val fromDiscountFactors : {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    interp : interp_kind,
    pillars : (CivilDate.t * real) vector
  } -> t

  (* `fromZeroRates spec` builds a curve from strictly increasing pillar dates and zero rates under `#compounding spec`.

     Raises: `FinanceError.Error` if pillars are invalid or produce non-positive discount factors. *)
  val fromZeroRates : {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    compounding : rate_compounding,
    interp : interp_kind,
    pillars : (CivilDate.t * real) vector
  } -> t

  (* `bootstrapDiscount spec` sequentially bootstraps an OIS/discount curve from `#helpers spec` via safeguarded Brent root-finding.

     Raises: `FinanceError.Error` on duplicate/unsorted maturities, arbitrage violations, or solver failure. *)
  val bootstrapDiscount : {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    interp : interp_kind,
    helpers : rate_helper list
  } -> t

  (* `bootstrapProjection spec` bootstraps a multi-curve tenor projection curve given an already calibrated `#discountCurve spec`.

     Raises: `FinanceError.Error` on invalid helpers, currency mismatch, or solver failure. *)
  val bootstrapProjection : {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    interp : interp_kind,
    discountCurve : t,
    helpers : rate_helper list
  } -> t

  (* `bootstrapFxImpliedDiscount spec` constructs a cross-currency basis-adjusted quote-currency discount curve via covered interest-rate parity.

     Calibrates against `#baseDiscountCurve spec`.

     Raises: `FinanceError.Error` if spot or outright forwards are non-positive or pillars are invalid. *)
  val bootstrapFxImpliedDiscount : {
    id : string,
    quoteCurrency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    interp : interp_kind,
    spotQuotePerBase : real,
    baseDiscountCurve : t,
    pillars : {tenorLabel : string, maturity : CivilDate.t, outrightForward : real} list
  } -> t

  (* `id c` returns the curve identifier string of `c`. *)
  val id : t -> string

  (* `currency c` returns the ISO currency of `c`. *)
  val currency : t -> Money.currency

  (* `asOf c` returns the valuation anchor date of `c`. *)
  val asOf : t -> CivilDate.t

  (* `dayCount c` returns the internal curve year-fraction convention of `c`. *)
  val dayCount : t -> BusinessCalendar.day_count

  (* `interp c` returns the interpolation scheme of `c`. *)
  val interp : t -> interp_kind

  (* `pillars c` returns the calibrated `(maturityDate, discountFactor)` pillar vector of `c`. *)
  val pillars : t -> (CivilDate.t * real) vector

  (* `yearFrac (c, d)` computes the curve time in years from `asOf c` to `d`. *)
  val yearFrac : t * CivilDate.t -> real

  (* `discount (c, d)` evaluates the discount factor `P(asOf, d)` (`1.0` at `d = asOf`).

     Raises: `FinanceError.Error` if `d` precedes `asOf c`. *)
  val discount : t * CivilDate.t -> real

  (* `discountAtTime (c, tYears)` evaluates `P(0, tYears)` for `tYears >= 0.0`.

     Raises: `FinanceError.Error` if `tYears < 0.0` or non-finite. *)
  val discountAtTime : t * real -> real

  (* `forwardDiscount (c, d1, d2)` evaluates `P(asOf, d2) / P(asOf, d1)` for `asOf <= d1 <= d2`.

     Raises: `FinanceError.Error` if `d1 < asOf c` or `d2 < d1`. *)
  val forwardDiscount : t * CivilDate.t * CivilDate.t -> real

  (* `zeroRate (c, comp, d)` returns the zero rate at `d` under compounding convention `comp`.

     Raises: `FinanceError.Error` if `d < asOf c` or `Periodic m` has `m <= 0`. *)
  val zeroRate : t * rate_compounding * CivilDate.t -> real

  (* `zeroRateAtTime (c, tYears)` returns the continuously compounded zero rate at `tYears >= 0.0`. *)
  val zeroRateAtTime : t * real -> real

  (* `instForwardAtTime (c, tYears)` evaluates the instantaneous forward rate `f(0, tYears) = -d/dt ln P(0, t)`. *)
  val instForwardAtTime : t * real -> real

  (* `forwardRate (c, dc, d1, d2)` evaluates the simply compounded forward rate `(P(0, d1)/P(0, d2) - 1) / tau(d1, d2)`.

     Raises: `FinanceError.Error` if `d2 <= d1` or `d1 < asOf c`. *)
  val forwardRate : t * BusinessCalendar.day_count * CivilDate.t * CivilDate.t -> real

  (* `compoundedRfr spec` computes the backward-looking daily compounded RFR over `[#startDate spec, #endDate spec]`.

     Combines historical `#lookupFixing spec` on dates `< asOf c` with projected overnight forward rates from `c` on dates `>= asOf c`. *)
  val compoundedRfr : {
    curve : t,
    calendar : BusinessCalendar.t,
    dayCount : BusinessCalendar.day_count,
    startDate : CivilDate.t,
    endDate : CivilDate.t,
    lookupFixing : CivilDate.t -> real option
  } -> real

  (* `parallelShiftBps (c, bps)` returns a curve whose continuous zero rates are shifted uniformly by `bps * 1e~4`. *)
  val parallelShiftBps : t * real -> t
end
