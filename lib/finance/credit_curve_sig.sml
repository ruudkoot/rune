(* Single-name credit survival and piecewise-constant hazard-rate curves
   bootstrapped from ISDA standard par CDS spread quotes.

   Area: Mathematics, time, and finance

   Equivalents: QuantLib `DefaultProbabilityTermStructure` / `IsdaCdsEngine`; OpenGamma Strata `IsdaCreditCurve`. *)
signature CREDIT_CURVE =
sig
  (* Immutable calibrated credit survival curve for a reference entity or counterparty. *)
  type t

  (* Par single-name Credit Default Swap calibration quote. *)
  type cds_quote = {
    tenorLabel : string,
    maturity : CivilDate.t,
    parSpreadBps : real,
    runningCouponBps : real,
    paymentTenor : BusinessCalendar.tenor,
    calendar : BusinessCalendar.t,
    roll : BusinessCalendar.roll_convention,
    dayCount : BusinessCalendar.day_count,
    accruedOnDefault : bool
  }

  (* Maximum number of hazard-rate knots permitted per credit curve (`256`). *)
  val maxKnots : int

  (* `flat spec` builds a constant-hazard credit curve `S(0, t) = exp(-hazardRate * t)` with `#recoveryRate spec` in `[0, 1)`.

     Raises: `FinanceError.Error` if `hazardRate < 0.0` or `recoveryRate` is outside `[0.0, 1.0)`.

     Example: `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val cc = flat {entityId = "ACME", currency = Money.usd, asOf = d0, hazardRate = 0.02, recoveryRate = 0.4, dayCount = BusinessCalendar.Act365Fixed} in Real.abs (survivalAtTime (cc, 1.0) - Math.exp ~0.02) < 1.0e~14 end` *)
  val flat : {
    entityId : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    hazardRate : real,
    recoveryRate : real,
    dayCount : BusinessCalendar.day_count
  } -> t

  (* `fromPiecewiseHazard spec` builds a credit curve from strictly increasing knot dates and non-negative piecewise-constant hazard intensities.

     Raises: `FinanceError.Error` if knots are empty, unsorted, exceed `maxKnots`, contain negative hazard rates, or have invalid recovery. *)
  val fromPiecewiseHazard : {
    entityId : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    recoveryRate : real,
    dayCount : BusinessCalendar.day_count,
    knots : (CivilDate.t * real) vector
  } -> t

  (* `bootstrapCds spec` sequentially strips piecewise-constant hazard rates from `#quotes spec` discounted on `#discountCurve spec` under the ISDA standard CDS integral.

     Raises: `FinanceError.Error` on invalid quotes, non-positive spreads, or negative implied hazard intensity. *)
  val bootstrapCds : {
    entityId : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    recoveryRate : real,
    discountCurve : YieldCurve.t,
    quotes : cds_quote list
  } -> t

  (* `entityId c` returns the reference entity or counterparty identifier of `c`. *)
  val entityId : t -> string

  (* `currency c` returns the denomination currency of `c`. *)
  val currency : t -> Money.currency

  (* `asOf c` returns the valuation anchor date of `c`. *)
  val asOf : t -> CivilDate.t

  (* `recoveryRate c` returns the assumed recovery fraction `R` in `[0, 1)` of `c`. *)
  val recoveryRate : t -> real

  (* `knots c` returns the calibrated `(knotDate, hazardRate)` vector of `c`. *)
  val knots : t -> (CivilDate.t * real) vector

  (* `survival (c, d)` evaluates the survival probability `S(asOf, d)` in `(0, 1]`.

     Raises: `FinanceError.Error` if `d < asOf c`. *)
  val survival : t * CivilDate.t -> real

  (* `survivalAtTime (c, tYears)` evaluates `S(0, tYears)` for `tYears >= 0.0`. *)
  val survivalAtTime : t * real -> real

  (* `forwardSurvival (c, d1, d2)` evaluates conditional survival `S(0, d2) / S(0, d1)` for `asOf <= d1 <= d2`. *)
  val forwardSurvival : t * CivilDate.t * CivilDate.t -> real

  (* `defaultProb (c, d)` evaluates cumulative default probability `1.0 - survival (c, d)`. *)
  val defaultProb : t * CivilDate.t -> real

  (* `hazardRateAtTime (c, tYears)` returns the piecewise-constant hazard intensity `lambda(tYears)` at `tYears >= 0.0`. *)
  val hazardRateAtTime : t * real -> real

  (* `shiftHazardBps (c, bps)` returns a credit curve whose piecewise hazard rates are shifted by `bps * 1e~4` (floored at `0.0`). *)
  val shiftHazardBps : t * real -> t
end
