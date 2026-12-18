(* Unboxed 63-bit Rata Die proleptic Gregorian civil dates, ISO-8601 week dates,
   astronomical Julian Day Numbers, and calendar-relative period arithmetic.

   Area: Mathematics, time, and finance *)
signature CIVIL_DATE =
sig
  (* Calendar-agnostic civil day represented as an unboxed 63-bit Rata Die integer.

     `RD 1` is proleptic Gregorian `0001-01-01`, and `RD 719163` is `1970-01-01`. *)
  eqtype t

  (* Raised on invalid dates, range overflow, or strict month-roll rejection. *)
  exception CalendarError of string

  (* ISO-8601 days of the week (`Mon = 1` through `Sun = 7`). *)
  datatype weekday =
      Mon (* Monday (`1`). *)
    | Tue (* Tuesday (`2`). *)
    | Wed (* Wednesday (`3`). *)
    | Thu (* Thursday (`4`). *)
    | Fri (* Friday (`5`). *)
    | Sat (* Saturday (`6`). *)
    | Sun (* Sunday (`7`). *)

  (* Policy governing end-of-month overflow when adding years or months. *)
  datatype roll_month_mode =
      ConstrainEndOfMonth (* Clamp day to last valid day of target month (`Jan 31 + 1M -> Feb 28/29`). *)
    | OverflowMonth       (* Carry excess days into following month (`Jan 31 + 1M -> Mar 3/2`). *)
    | PreserveEndOfMonth  (* If source date is last day of its month, snap result to last day of target month. *)
    | RejectInvalidDay    (* Raise `CalendarError` if target month lacks the source day. *)

  (* Proleptic Gregorian year-month-day triple with astronomical year numbering (`0 = 1 BCE`). *)
  type ymd = {year : int, month : int, day : int}

  (* ISO-8601 week date with `week` in `1..53`. *)
  type iso_week = {weekYear : int, week : int, weekday : weekday}

  (* Calendar-relative signed period vector (ISO 8601 `P_Y_M_W_D`). *)
  type period = {years : int, months : int, weeks : int, days : int}

  (* The Unix epoch date `1970-01-01` (`RD 719163`).

     Example: `toRataDie unixEpoch = 719163` *)
  val unixEpoch : t

  (* The Rata Die epoch `0001-01-01` (`RD 1`).

     Example: `toRataDie rataDieEpoch = 1` *)
  val rataDieEpoch : t

  (* The earliest representable civil date (`~1000000000-01-01`). *)
  val minDate : t

  (* The latest representable civil date (`1000000000-12-31`). *)
  val maxDate : t

  (* `fromRataDie rd` constructs the civil date for Rata Die day number `rd`.

     Raises: `CalendarError` if `rd` lies outside `[toRataDie minDate, toRataDie maxDate]`.

     Example: `toYmd (fromRataDie 719163) = {year = 1970, month = 1, day = 1}` *)
  val fromRataDie : int -> t

  (* `toRataDie d` returns the Rata Die day number of `d` (`RD 1 = 0001-01-01`). *)
  val toRataDie : t -> int

  (* `fromUnixDays u` constructs the civil date `u` days after `1970-01-01`.

     Raises: `CalendarError` if the resulting date lies outside `[minDate, maxDate]`.

     Example: `fromUnixDays 0 = unixEpoch` *)
  val fromUnixDays : int -> t

  (* `toUnixDays d` returns the signed day count from `1970-01-01` to `d`. *)
  val toUnixDays : t -> int

  (* `fromJdn jdn` constructs the civil date for astronomical Julian Day Number `jdn`.

     Raises: `CalendarError` if the resulting date lies outside `[minDate, maxDate]`.

     Example: `fromJdn 2440588 = unixEpoch` *)
  val fromJdn : int -> t

  (* `toJdn d` returns the integer noon-to-noon Julian Day Number (`toRataDie d + 1721425`). *)
  val toJdn : t -> int

  (* `fromMjd mjd` constructs the civil date for Modified Julian Day `mjd`.

     Raises: `CalendarError` if the resulting date lies outside `[minDate, maxDate]`.

     Example: `fromMjd 40587 = unixEpoch` *)
  val fromMjd : int -> t

  (* `toMjd d` returns the integer Modified Julian Day (`toRataDie d - 678576`). *)
  val toMjd : t -> int

  (* `fromYmd ymd` constructs a validated proleptic Gregorian date via Neri-Schneider EAF.

     Raises: `CalendarError` if `ymd` is out of range or not a valid calendar date.

     Example: `toYmd (fromYmd {year = 2024, month = 2, day = 29}) = {year = 2024, month = 2, day = 29}` *)
  val fromYmd : ymd -> t

  (* `fromYmdOpt ymd` returns `SOME d` if `ymd` is a valid representable date, or `NONE`.

     Example: `fromYmdOpt {year = 2026, month = 2, day = 29} = NONE` *)
  val fromYmdOpt : ymd -> t option

  (* `toYmd d` decomposes `d` into its proleptic Gregorian year, month, and day. *)
  val toYmd : t -> ymd

  (* `fromOrdinal {year, dayOfYear}` constructs a date from year and 1-based ordinal day (`1..366`).

     Raises: `CalendarError` if `year` or `dayOfYear` is invalid.

     Example: `toYmd (fromOrdinal {year = 2024, dayOfYear = 60}) = {year = 2024, month = 2, day = 29}` *)
  val fromOrdinal : {year : int, dayOfYear : int} -> t

  (* `toOrdinal d` returns `{year, dayOfYear}` with 1-based `dayOfYear` in `1..366`. *)
  val toOrdinal : t -> {year : int, dayOfYear : int}

  (* `fromIsoWeek w` constructs the civil date for ISO-8601 week date `w`.

     Raises: `CalendarError` if the week number or resulting date is out of range.

     Example: `toYmd (fromIsoWeek {weekYear = 2020, week = 1, weekday = Mon}) = {year = 2019, month = 12, day = 30}` *)
  val fromIsoWeek : iso_week -> t

  (* `toIsoWeek d` decomposes `d` into its ISO-8601 week year, week (`1..53`), and weekday. *)
  val toIsoWeek : t -> iso_week

  (* `isLeapYear y` is `true` iff proleptic Gregorian year `y` has 366 days.

     Example: `isLeapYear 2000 andalso not (isLeapYear 1900)` *)
  val isLeapYear : int -> bool

  (* `daysInMonth (y, m)` returns the number of days in month `m` (`1..12`) of year `y`.

     Raises: `CalendarError` if `m` is outside `1..12`. *)
  val daysInMonth : int * int -> int

  (* `daysInYear y` returns `366` if `y` is a leap year and `365` otherwise. *)
  val daysInYear : int -> int

  (* `isoWeeksInYear y` returns `53` if ISO week-year `y` has 53 weeks and `52` otherwise.

     Example: `isoWeeksInYear 2020 = 53 andalso isoWeeksInYear 2021 = 52` *)
  val isoWeeksInYear : int -> int

  (* `weekday d` returns the ISO-8601 day of the week of `d`.

     Example: `weekday unixEpoch = Thu` *)
  val weekday : t -> weekday

  (* `weekdayToIso w` maps `Mon..Sun` to `1..7`. *)
  val weekdayToIso : weekday -> int

  (* `weekdayFromIso n` maps `1..7` to `Mon..Sun`.

     Raises: `CalendarError` if `n` is outside `1..7`. *)
  val weekdayFromIso : int -> weekday

  (* `quarter d` returns the calendar quarter `1..4` containing `d`. *)
  val quarter : t -> int

  (* `isEndOfMonth d` is `true` iff `d` is the final day of its Gregorian month. *)
  val isEndOfMonth : t -> bool

  (* `startOfMonth d` returns the first day of the month containing `d`. *)
  val startOfMonth : t -> t

  (* `endOfMonth d` returns the last day of the month containing `d`. *)
  val endOfMonth : t -> t

  (* `startOfQuarter d` returns the first day of the calendar quarter containing `d`. *)
  val startOfQuarter : t -> t

  (* `endOfQuarter d` returns the last day of the calendar quarter containing `d`. *)
  val endOfQuarter : t -> t

  (* `startOfYear d` returns January 1 of the year containing `d`. *)
  val startOfYear : t -> t

  (* `endOfYear d` returns December 31 of the year containing `d`. *)
  val endOfYear : t -> t

  (* `nextWeekday (d, w)` returns the first date strictly after `d` with weekday `w`. *)
  val nextWeekday : t * weekday -> t

  (* `prevWeekday (d, w)` returns the last date strictly before `d` with weekday `w`. *)
  val prevWeekday : t * weekday -> t

  (* `onOrAfterWeekday (d, w)` returns `d` if `weekday d = w`, else `nextWeekday (d, w)`. *)
  val onOrAfterWeekday : t * weekday -> t

  (* `onOrBeforeWeekday (d, w)` returns `d` if `weekday d = w`, else `prevWeekday (d, w)`. *)
  val onOrBeforeWeekday : t * weekday -> t

  (* `nthWeekdayOfMonth {year, month, weekday, nth}` finds the `nth` occurrence of `weekday` in `month`.

     Positive `nth` (`1..5`) counts from month start; negative `nth` (`~1..~5`) counts backward from month end.

     Raises: `CalendarError` if `nth` is `0` or that occurrence does not exist in the month.

     Example: `toYmd (nthWeekdayOfMonth {year = 2026, month = 11, weekday = Thu, nth = 4}) = {year = 2026, month = 11, day = 26}` *)
  val nthWeekdayOfMonth : {year : int, month : int, weekday : weekday, nth : int} -> t

  (* `addDays (d, n)` shifts `d` by `n` signed days.

     Raises: `CalendarError` if the result lies outside `[minDate, maxDate]`. *)
  val addDays : t * int -> t

  (* `diffDays (d1, d2)` returns the signed day count `toRataDie d2 - toRataDie d1` from `d1` to `d2`.

     Example: `diffDays (fromYmd {year = 2026, month = 1, day = 1}, fromYmd {year = 2026, month = 1, day = 11}) = 10` *)
  val diffDays : t * t -> int

  (* The zero period `{years = 0, months = 0, weeks = 0, days = 0}`. *)
  val zeroPeriod : period

  (* `negatePeriod p` negates every component of `p`.

     Raises: `CalendarError` if any component overflows on negation. *)
  val negatePeriod : period -> period

  (* `addPeriod mode (d, p)` adds calendar period `p` to `d` using end-of-month policy `mode`.

     Raises: `CalendarError` on out-of-range results or `RejectInvalidDay` failure.

     Example: `toYmd (addPeriod ConstrainEndOfMonth (fromYmd {year = 2026, month = 1, day = 31}, {years = 0, months = 1, weeks = 0, days = 0})) = {year = 2026, month = 2, day = 28}` *)
  val addPeriod : roll_month_mode -> t * period -> t

  (* `diffPeriod (d1, d2)` returns the signed `(years, months, 0, days)` period from `d1` to `d2`.

     Satisfies `addPeriod ConstrainEndOfMonth (d1, diffPeriod (d1, d2)) = d2`. *)
  val diffPeriod : t * t -> period

  (* `compare (a, b)` orders two civil dates chronologically. *)
  val compare : t * t -> order

  (* `min (a, b)` returns the earlier of `a` and `b`. *)
  val min : t * t -> t

  (* `max (a, b)` returns the later of `a` and `b`. *)
  val max : t * t -> t

  (* `fromBasisDate d` extracts the civil date reading of Basis `Date.date` `d`.

     Raises: `CalendarError` if the year, month, or day is outside `[minDate, maxDate]` or invalid. *)
  val fromBasisDate : Date.date -> t

  (* `toBasisDateUtc d` converts `d` to a Basis `Date.date` at `00:00:00` UTC (`offset = SOME Time.zeroTime`).

     Example: `fromBasisDate (toBasisDateUtc unixEpoch) = unixEpoch` *)
  val toBasisDateUtc : t -> Date.date
end
