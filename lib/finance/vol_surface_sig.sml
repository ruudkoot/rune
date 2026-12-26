(* Arbitrage-aware implied volatility surfaces: total-variance interpolation,
   Gatheral SVI, Hagan SABR (lognormal Black and normal Bachelier), FX Delta
   risk-reversal/butterfly smile inversion, Dupire local volatility, and
   calendar/butterfly no-arbitrage checks.

   Area: Mathematics, time, and finance

   Equivalents: QuantLib `BlackVolTermStructure` / `SABR` / `SVI`; OpenGamma Strata `BlackVolatilitySurface`. *)
signature VOL_SURFACE =
sig
  (* Immutable calibrated implied volatility surface. *)
  type t

  (* Volatility quoting convention (lognormal Black vs. normal Bachelier for low/negative rates). *)
  datatype vol_quote_type =
      LognormalBlack  (* Geometric Brownian / Black-76 lognormal volatility `sigma_B`. *)
    | NormalBachelier (* Arithmetic Brownian / Bachelier normal volatility `sigma_N`. *)

  (* Gatheral raw SVI total-variance slice parameters `w(k) = a + b*(rho*(k - m) + sqrt((k - m)^2 + sigma^2))`. *)
  type svi_params = {a : real, b : real, rho : real, m : real, sigma : real}

  (* Hagan et al. (2002) SABR stochastic-volatility parameters (`alpha > 0`, `beta in [0, 1]`, `|rho| < 1`, `nu >= 0`). *)
  type sabr_params = {alpha : real, beta : real, rho : real, nu : real}

  (* Market-standard FX Delta-quoted smile slice (ATM straddle + 25D/10D Risk Reversal and Butterfly). *)
  type fx_delta_slice = {
    expiry : real,
    forward : real,
    atmVol : real,
    rr25 : real,
    bf25 : real,
    rr10 : real option,
    bf10 : real option
  }

  (* Diagnostic report of calendar-spread (`d_T w >= 0`) and Durrleman butterfly (`g(k) >= 0`) no-arbitrage checks. *)
  type arbitrage_report = {
    calendarFree : bool,
    butterflyFree : bool,
    minTotalVarianceSlope : real,
    minDensityProxy : real,
    notes : string list
  }

  (* Maximum expiry slices permitted on a surface (`128`). *)
  val maxSlices : int

  (* `flatBlack spec` constructs a constant lognormal Black volatility surface.

     Raises: `FinanceError.Error` if `#vol spec <= 0.0` or non-finite.

     Example: `let val s = flatBlack {id = "SPX", asOf = CivilDate.fromYmd {year = 2026, month = 1, day = 1}, dayCount = BusinessCalendar.Act365Fixed, vol = 0.2} in Real.abs (impliedVolBlack s {expiry = 1.0, forward = 100.0, strike = 100.0} - 0.2) < 1.0e~15 end` *)
  val flatBlack : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    vol : real
  } -> t

  (* `flatNormal spec` constructs a constant Bachelier normal volatility surface.

     Raises: `FinanceError.Error` if `#normalVol spec <= 0.0` or non-finite. *)
  val flatNormal : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    normalVol : real
  } -> t

  (* `fromStrikeGrid spec` builds a total-variance surface interpolated via PCHIP in log-moneyness and linear total variance across expiries.

     Raises: `FinanceError.Error` on mismatched dimensions, non-increasing expiries/strikes, or non-positive volatilities. *)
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

  (* `fromSviSlices spec` builds a surface from calibrated Gatheral SVI expiry slices interpolated linearly in total variance.

     Raises: `FinanceError.Error` on invalid SVI constraints or non-increasing expiries. *)
  val fromSviSlices : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    slices : {expiry : real, forward : real, params : svi_params} vector
  } -> t

  (* `fromSabrSlices spec` builds a surface from Hagan SABR expiry slices under `#quoteType spec`.

     Raises: `FinanceError.Error` on invalid SABR parameters or non-increasing expiries. *)
  val fromSabrSlices : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    quoteType : vol_quote_type,
    slices : {expiry : real, forward : real, params : sabr_params} vector
  } -> t

  (* `fromFxDeltaSlices spec` inverts market-standard FX Delta quotes (`ATM`, `25D`/`10D` RR & BF) to strike space and fits SABR expiry slices.

     Raises: `FinanceError.Error` on non-positive forwards/ATM vols or invalid delta spreads. *)
  val fromFxDeltaSlices : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    slices : fx_delta_slice vector
  } -> t

  (* `sviTotalVariance params k` evaluates Gatheral raw SVI total variance `w(k)` at log-moneyness `k = ln(K / F)`. *)
  val sviTotalVariance : svi_params -> real -> real

  (* `sabrImpliedVolBlack params q` evaluates the Hagan (2002) lognormal Black implied volatility for `q`.

     Raises: `FinanceError.Error` if `forward <= 0`, `strike <= 0`, `expiry <= 0`, or SABR parameters are invalid. *)
  val sabrImpliedVolBlack : sabr_params -> {forward : real, strike : real, expiry : real} -> real

  (* `sabrImpliedVolNormal params q` evaluates the Hagan (2002) Bachelier normal implied volatility for `q`.

     Raises: `FinanceError.Error` if `expiry <= 0` or SABR parameters are invalid. *)
  val sabrImpliedVolNormal : sabr_params -> {forward : real, strike : real, expiry : real} -> real

  (* `calibrateSviSlice spec` fits no-arbitrage-constrained SVI parameters to strike/Black-vol pairs via damped least squares.

     Raises: `FinanceError.Error` if fewer than 3 valid quotes are supplied. *)
  val calibrateSviSlice : {
    expiry : real,
    forward : real,
    strikes : real vector,
    blackVols : real vector
  } -> {params : svi_params, rmseVol : real}

  (* `calibrateSabrSlice spec` fits SABR `(alpha, rho, nu)` for fixed `#beta spec` to strike/vol quotes under `#quoteType spec`.

     Raises: `FinanceError.Error` if fewer than 3 valid quotes are supplied or `beta` is outside `[0, 1]`. *)
  val calibrateSabrSlice : {
    expiry : real,
    forward : real,
    beta : real,
    strikes : real vector,
    vols : real vector,
    quoteType : vol_quote_type
  } -> {params : sabr_params, rmseVol : real}

  (* `id s` returns the surface identifier of `s`. *)
  val id : t -> string

  (* `asOf s` returns the anchor valuation date of `s`. *)
  val asOf : t -> CivilDate.t

  (* `dayCount s` returns the year-fraction convention of `s`. *)
  val dayCount : t -> BusinessCalendar.day_count

  (* `quoteType s` returns the native quoting convention of `s`. *)
  val quoteType : t -> vol_quote_type

  (* `impliedVolBlack s q` evaluates the lognormal Black implied volatility at `q`. *)
  val impliedVolBlack : t -> {expiry : real, forward : real, strike : real} -> real

  (* `impliedVolBlackAtDate s q` evaluates the lognormal Black implied volatility at `#expiryDate q`. *)
  val impliedVolBlackAtDate : t -> {expiryDate : CivilDate.t, forward : real, strike : real} -> real

  (* `impliedVolNormal s q` evaluates the Bachelier normal implied volatility at `q`. *)
  val impliedVolNormal : t -> {expiry : real, forward : real, strike : real} -> real

  (* `totalVariance s q` evaluates total lognormal variance `w(k, T) = T * sigma_B^2`. *)
  val totalVariance : t -> {expiry : real, forward : real, strike : real} -> real

  (* `localVolDupire s q` evaluates Dupire local volatility `sigma_loc(K, T)` from total-variance finite differences. *)
  val localVolDupire : t -> {expiry : real, forward : real, strike : real} -> real

  (* `checkArbitrage s grid` checks calendar-spread and Durrleman butterfly no-arbitrage across `grid`. *)
  val checkArbitrage : t -> {
    expiries : real vector,
    forwards : real vector,
    logMoneynessGrid : real vector
  } -> arbitrage_report

  (* `parallelShiftVol (s, shiftAbs)` shifts the surface volatility uniformly by `shiftAbs` (floored at `1e~4`). *)
  val parallelShiftVol : t * real -> t
end
