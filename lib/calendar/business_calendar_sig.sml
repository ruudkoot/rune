(* Bitset-compiled business-day calendars with O(1) lookup, O(1) popcount
   business-day counts, O(log W) business-day addition, joint FX calendars,
   ISDA roll conventions, tenors, coupon schedules, and exact day-count fractions.

   Area: Mathematics, time, and finance *)
signature BUSINESS_CALENDAR =
sig
  (* Immutable compiled business-day calendar backed by a 1-bit/day bitmap and prefix-sum popcount rank table. *)
  type t

  (* Observed-holiday shift policy when a fixed holiday lands on a weekend. *)
  datatype observed_rule =
      Unobserved      (* Holiday is observed only on its calendar date with no weekend shift. *)
    | NearestWeekday  (* US Federal shift: Saturday observed on Friday, Sunday observed on Monday. *)
    | NextMonday      (* UK/Commonwealth shift: Saturday and Sunday shift to Monday, cascading consecutive holidays to Tuesday. *)
    | NextBusinessDay (* Advance to the first following non-weekend non-holiday date. *)

  (* Christian Easter computational basis. *)
  datatype easter_kind =
      WesternGregorian (* Anonymous Gregorian Easter computus. *)
    | EasternOrthodox  (* Julian Meeus Easter converted to proleptic Gregorian. *)

  (* Declarative recurring or incidental holiday or working-day rule. *)
  datatype holiday_rule =
      FixedDate of {
        name : string, month : int, day : int,
        observed : observed_rule,
        fromYear : int option, toYear : int option
      } (* Fixed Gregorian month/day holiday with optional observed shift and year bounds. *)
    | NthWeekday of {
        name : string, month : int, weekday : CivilDate.weekday, nth : int,
        fromYear : int option, toYear : int option
      } (* `nth` occurrence of `weekday` in `month`. *)
    | LastWeekday of {
        name : string, month : int, weekday : CivilDate.weekday,
        fromYear : int option, toYear : int option
      } (* Final occurrence of `weekday` in `month`. *)
    | EasterOffset of {
        name : string, kind : easter_kind, offsetDays : int,
        fromYear : int option, toYear : int option
      } (* Fixed day offset from Western Gregorian or Eastern Orthodox Easter Sunday. *)
    | CalendarHoliday of {
        name : string, system : CalendarSystem.system,
        month : int, isLeapMonth : bool, day : int,
        observed : observed_rule,
        fromYear : int option, toYear : int option
      } (* Movable holiday defined in another `CalendarSystem.system`. *)
    | VernalEquinoxJp of {name : string, observed : observed_rule, fromYear : int option, toYear : int option} (* Japanese Vernal Equinox Day. *)
    | AutumnalEquinoxJp of {name : string, observed : observed_rule, fromYear : int option, toYear : int option} (* Japanese Autumnal Equinox Day. *)
    | CitizensSandwichJp of {name : string, fromYear : int option, toYear : int option} (* Japanese Citizens' Holiday between two national holidays. *)
    | IncidentalHoliday of {name : string, date : CivilDate.t} (* One-off unscheduled market or national closure on `date`. *)
    | ExtraWorkingDay of {name : string, date : CivilDate.t} (* Make-up working day overriding weekend or holiday closure on `date`. *)

  (* Historical weekend regime effective from `fromDate` (inclusive). *)
  type weekend_regime = {
    fromDate : CivilDate.t option,
    weekends : CivilDate.weekday list
  }

  (* Compilation specification with explicit bitmap window cap. *)
  type spec = {
    name : string,
    compiledYears : int * int, (* Inclusive `(startYear, endYear)` window capped by `maxCompiledYears`. *)
    weekends : CivilDate.weekday list,
    weekendRegimes : weekend_regime list,
    rules : holiday_rule list
  }

  (* ISDA 2006/2021 business-day adjustment roll conventions. *)
  datatype roll_convention =
      Unadjusted                  (* Leave date unchanged even if non-business. *)
    | Following                   (* Roll forward to the next business day. *)
    | ModifiedFollowing           (* Roll forward unless that crosses a month boundary, else roll backward. *)
    | Preceding                   (* Roll backward to the previous business day. *)
    | ModifiedPreceding           (* Roll backward unless that crosses a month boundary, else roll forward. *)
    | EndOfMonthModifiedFollowing (* Preserve month-end snapping with Modified Following adjustment. *)

  (* Financial tenor descriptors for schedule and maturity calculation. *)
  datatype tenor =
      Spot of int         (* `n` business-day settlement spot lag. *)
    | TenorDays of int    (* `n` calendar days. *)
    | TenorWeeks of int   (* `n` calendar weeks. *)
    | TenorMonths of int  (* `n` calendar months. *)
    | TenorYears of int   (* `n` calendar years. *)
    | ImmQuarterly of int (* `n`-th IMM date (3rd Wednesday of March, June, September, or December). *)

  (* Coupon schedule stub placement policy. *)
  datatype stub_rule =
      ShortFront (* Short irregular first period at effective date. *)
    | LongFront  (* Long irregular first period merged with the adjacent regular period. *)
    | ShortBack  (* Short irregular final period at termination date. *)
    | LongBack   (* Long irregular final period merged with the preceding regular period. *)

  (* Bond or swap coupon schedule generator specification. *)
  type schedule_spec = {
    effective : CivilDate.t,
    termination : CivilDate.t,
    tenor : tenor,
    calendar : t,
    roll : roll_convention,
    stub : stub_rule,
    endOfMonth : bool,
    maxPeriods : int
  }

  (* ISDA / ICMA day-count fraction conventions. *)
  datatype day_count =
      Act360                                                               (* Actual / 360. *)
    | Act365Fixed                                                          (* Actual / 365 Fixed. *)
    | ActActIsda                                                           (* Actual / Actual (ISDA). *)
    | ActActIcma of {frequency : int, refStart : CivilDate.t, refEnd : CivilDate.t} (* Actual / Actual (ICMA Rule 251). *)
    | Thirty360Us                                                          (* 30/360 US Bond Basis (NASD). *)
    | ThirtyE360Eurobond                                                   (* 30E/360 Eurobond Basis. *)
    | ThirtyE360Isda of {isMaturity : bool}                                (* 30E/360 (ISDA). *)
    | Bus252 of t                                                          (* Business days under `t` divided by 252. *)

  (* Maximum span in years allowed in `compiledYears` (`1000`) to bound bitmap allocation. *)
  val maxCompiledYears : int

  (* `compile spec` compiles declarative weekend and holiday rules into a bitset-indexed calendar.

     Raises: `CivilDate.CalendarError` if `compiledYears` is invalid or exceeds `maxCompiledYears`. *)
  val compile : spec -> t

  (* `name cal` returns the display identifier of `cal`. *)
  val name : t -> string

  (* `withExtraHolidays (cal, hs)` returns a calendar adding incidental closures `hs` to `cal`. *)
  val withExtraHolidays : t * (CivilDate.t * string) list -> t

  (* `withExtraWorkingDays (cal, ws)` returns a calendar adding make-up working days `ws` to `cal`. *)
  val withExtraWorkingDays : t * (CivilDate.t * string) list -> t

  (* `joinIntersection (label, a, b)` builds a joint calendar open only when both `a` and `b` are open. *)
  val joinIntersection : string * t * t -> t

  (* `joinUnion (label, a, b)` builds a joint calendar open whenever either `a` or `b` is open. *)
  val joinUnion : string * t * t -> t

  (* `easterDate (kind, year)` computes Western Gregorian or Eastern Orthodox Easter Sunday for `year`.

     Example: `easterDate (WesternGregorian, 2026) = CivilDate.fromYmd {year = 2026, month = 4, day = 5}` *)
  val easterDate : easter_kind * int -> CivilDate.t

  (* `isBusinessDay (cal, d)` tests whether `d` is a business day in `cal` (O(1) inside the compiled window).

     Example: `isBusinessDay (isoWeekends, CivilDate.fromYmd {year = 2026, month = 12, day = 8}) andalso not (isBusinessDay (isoWeekends, CivilDate.fromYmd {year = 2026, month = 12, day = 6}))` *)
  val isBusinessDay : t * CivilDate.t -> bool

  (* `isWeekend (cal, d)` is `true` iff `d` falls on a configured weekend day for `cal`. *)
  val isWeekend : t * CivilDate.t -> bool

  (* `isHoliday (cal, d)` is `true` iff `d` is closed due to a holiday rule (excluding extra working days). *)
  val isHoliday : t * CivilDate.t -> bool

  (* `holidayNames (cal, d)` returns the list of holiday names observed on `d` in `cal`. *)
  val holidayNames : t * CivilDate.t -> string list

  (* `adjust roll (cal, d)` adjusts `d` according to ISDA roll convention `roll` under `cal`. *)
  val adjust : roll_convention -> t * CivilDate.t -> CivilDate.t

  (* `nextBusinessDay (cal, d)` returns the earliest business day strictly after `d`. *)
  val nextBusinessDay : t * CivilDate.t -> CivilDate.t

  (* `prevBusinessDay (cal, d)` returns the latest business day strictly before `d`. *)
  val prevBusinessDay : t * CivilDate.t -> CivilDate.t

  (* `addBusinessDays (cal, d, n)` moves `d` by `n` signed business days via O(log W) rank search. *)
  val addBusinessDays : t * CivilDate.t * int -> CivilDate.t

  (* `businessDaysBetween (cal, d1, d2)` returns the signed business-day count in `[d1, d2)` via O(1) popcount rank. *)
  val businessDaysBetween : t * CivilDate.t * CivilDate.t -> int

  (* `businessDaysInRange {calendar, range, maxDays}` lists all business days in `range` chronologically.

     Raises: `CivilDate.CalendarError` if `maxDays < 0` or the count exceeds `maxDays`. *)
  val businessDaysInRange : {calendar : t, range : DateRange.t, maxDays : int} -> CivilDate.t list

  (* `immDate (year, quarter)` returns the IMM third Wednesday of March, June, September, or December (`quarter` in `1..4`).

     Raises: `CivilDate.CalendarError` if `quarter` is outside `1..4`. *)
  val immDate : int * int -> CivilDate.t

  (* `nextImmDate d` returns the first IMM quarterly date strictly after `d`. *)
  val nextImmDate : CivilDate.t -> CivilDate.t

  (* `advanceTenor (cal, roll) (d, ten)` advances `d` by tenor `ten` and adjusts under `(cal, roll)`. *)
  val advanceTenor : t * roll_convention -> CivilDate.t * tenor -> CivilDate.t

  (* `generateSchedule spec` generates an adjusted coupon date schedule from `spec`.

     Raises: `CivilDate.CalendarError` on invalid bounds, non-positive tenor, or exceeding `maxPeriods`. *)
  val generateSchedule : schedule_spec -> CivilDate.t list

  (* `yearFractionRational dc (d1, d2)` computes the exact reduced `Rational.t` day-count fraction from `d1` to `d2`.

     Example: `yearFractionRational Act360 (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 4, day = 1}) = yearFractionRational Thirty360Us (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 4, day = 1})` *)
  val yearFractionRational : day_count -> CivilDate.t * CivilDate.t -> Rational.t

  (* `yearFraction dc (d1, d2)` computes the floating-point day-count fraction from `d1` to `d2`. *)
  val yearFraction : day_count -> CivilDate.t * CivilDate.t -> real

  (* Built-in calendar closing Saturdays and Sundays with no holidays. *)
  val isoWeekends : t

  (* Built-in Eurozone TARGET2 payment system holiday calendar. *)
  val target2 : t

  (* Built-in New York Stock Exchange holiday calendar. *)
  val usNyse : t

  (* Built-in United States Federal Reserve holiday calendar. *)
  val usFederal : t

  (* Built-in United Kingdom (London) bank holiday calendar. *)
  val ukLondon : t

  (* Built-in Japan (Tokyo) national and market holiday calendar. *)
  val jpTokyo : t
end
