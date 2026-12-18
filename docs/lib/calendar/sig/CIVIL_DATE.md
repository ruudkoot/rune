# signature CIVIL_DATE

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **CIVIL_DATE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 57 of 57 entries documented |
| Tests | not listed |
| Source | [lib/calendar/civil\_date\_sig.sml](../../../../lib/calendar/civil_date_sig.sml) |

## Synopsis

```sml
signature CIVIL_DATE
structure CivilDate :> CIVIL_DATE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CivilDate`](../str/CivilDate.md) |  | [lib/calendar/civil\_date.sml](../../../../lib/calendar/civil_date.sml) |

Unboxed 63-bit Rata Die proleptic Gregorian civil dates, ISO-8601 week dates,
astronomical Julian Day Numbers, and calendar-relative period arithmetic.

## Interface

<pre>
signature CIVIL_DATE =
sig
  eqtype <a href="#type-t">t</a>
  exception <a href="#exn-calendarerror">CalendarError</a> of string
  datatype <a href="#type-weekday">weekday</a> =
      <a href="#con-mon">Mon</a>
    | <a href="#con-tue">Tue</a>
    | <a href="#con-wed">Wed</a>
    | <a href="#con-thu">Thu</a>
    | <a href="#con-fri">Fri</a>
    | <a href="#con-sat">Sat</a>
    | <a href="#con-sun">Sun</a>
  datatype <a href="#type-roll_month_mode">roll_month_mode</a> =
      <a href="#con-constrainendofmonth">ConstrainEndOfMonth</a>
    | <a href="#con-overflowmonth">OverflowMonth</a>
    | <a href="#con-preserveendofmonth">PreserveEndOfMonth</a>
    | <a href="#con-rejectinvalidday">RejectInvalidDay</a>
  type <a href="#type-ymd">ymd</a> = {<a href="#fld-ymd.year">year</a> : int, <a href="#fld-ymd.month">month</a> : int, <a href="#fld-ymd.day">day</a> : int}
  type <a href="#type-iso_week">iso_week</a> = {<a href="#fld-iso_week.weekyear">weekYear</a> : int, <a href="#fld-iso_week.week">week</a> : int, <a href="#fld-iso_week.weekday">weekday</a> : weekday}
  type <a href="#type-period">period</a> = {<a href="#fld-period.years">years</a> : int, <a href="#fld-period.months">months</a> : int, <a href="#fld-period.weeks">weeks</a> : int, <a href="#fld-period.days">days</a> : int}
  val <a href="#val-unixepoch">unixEpoch</a> : t
  val <a href="#val-ratadieepoch">rataDieEpoch</a> : t
  val <a href="#val-mindate">minDate</a> : t
  val <a href="#val-maxdate">maxDate</a> : t
  val <a href="#val-fromratadie">fromRataDie</a> : int -&gt; t
  val <a href="#val-toratadie">toRataDie</a> : t -&gt; int
  val <a href="#val-fromunixdays">fromUnixDays</a> : int -&gt; t
  val <a href="#val-tounixdays">toUnixDays</a> : t -&gt; int
  val <a href="#val-fromjdn">fromJdn</a> : int -&gt; t
  val <a href="#val-tojdn">toJdn</a> : t -&gt; int
  val <a href="#val-frommjd">fromMjd</a> : int -&gt; t
  val <a href="#val-tomjd">toMjd</a> : t -&gt; int
  val <a href="#val-fromymd">fromYmd</a> : ymd -&gt; t
  val <a href="#val-fromymdopt">fromYmdOpt</a> : ymd -&gt; t option
  val <a href="#val-toymd">toYmd</a> : t -&gt; ymd
  val <a href="#val-fromordinal">fromOrdinal</a> : {<a href="#fld-fromordinal.year">year</a> : int, <a href="#fld-fromordinal.dayofyear">dayOfYear</a> : int} -&gt; t
  val <a href="#val-toordinal">toOrdinal</a> : t -&gt; {<a href="#fld-toordinal.year">year</a> : int, <a href="#fld-toordinal.dayofyear">dayOfYear</a> : int}
  val <a href="#val-fromisoweek">fromIsoWeek</a> : iso_week -&gt; t
  val <a href="#val-toisoweek">toIsoWeek</a> : t -&gt; iso_week
  val <a href="#val-isleapyear">isLeapYear</a> : int -&gt; bool
  val <a href="#val-daysinmonth">daysInMonth</a> : int * int -&gt; int
  val <a href="#val-daysinyear">daysInYear</a> : int -&gt; int
  val <a href="#val-isoweeksinyear">isoWeeksInYear</a> : int -&gt; int
  val <a href="#val-weekday">weekday</a> : t -&gt; weekday
  val <a href="#val-weekdaytoiso">weekdayToIso</a> : weekday -&gt; int
  val <a href="#val-weekdayfromiso">weekdayFromIso</a> : int -&gt; weekday
  val <a href="#val-quarter">quarter</a> : t -&gt; int
  val <a href="#val-isendofmonth">isEndOfMonth</a> : t -&gt; bool
  val <a href="#val-startofmonth">startOfMonth</a> : t -&gt; t
  val <a href="#val-endofmonth">endOfMonth</a> : t -&gt; t
  val <a href="#val-startofquarter">startOfQuarter</a> : t -&gt; t
  val <a href="#val-endofquarter">endOfQuarter</a> : t -&gt; t
  val <a href="#val-startofyear">startOfYear</a> : t -&gt; t
  val <a href="#val-endofyear">endOfYear</a> : t -&gt; t
  val <a href="#val-nextweekday">nextWeekday</a> : t * weekday -&gt; t
  val <a href="#val-prevweekday">prevWeekday</a> : t * weekday -&gt; t
  val <a href="#val-onorafterweekday">onOrAfterWeekday</a> : t * weekday -&gt; t
  val <a href="#val-onorbeforeweekday">onOrBeforeWeekday</a> : t * weekday -&gt; t
  val <a href="#val-nthweekdayofmonth">nthWeekdayOfMonth</a> : {<a href="#fld-nthweekdayofmonth.year">year</a> : int, <a href="#fld-nthweekdayofmonth.month">month</a> : int, <a href="#fld-nthweekdayofmonth.weekday">weekday</a> : weekday, <a href="#fld-nthweekdayofmonth.nth">nth</a> : int} -&gt; t
  val <a href="#val-adddays">addDays</a> : t * int -&gt; t
  val <a href="#val-diffdays">diffDays</a> : t * t -&gt; int
  val <a href="#val-zeroperiod">zeroPeriod</a> : period
  val <a href="#val-negateperiod">negatePeriod</a> : period -&gt; period
  val <a href="#val-addperiod">addPeriod</a> : roll_month_mode -&gt; t * period -&gt; t
  val <a href="#val-diffperiod">diffPeriod</a> : t * t -&gt; period
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-min">min</a> : t * t -&gt; t
  val <a href="#val-max">max</a> : t * t -&gt; t
  val <a href="#val-frombasisdate">fromBasisDate</a> : Date.date -&gt; t
  val <a href="#val-tobasisdateutc">toBasisDateUtc</a> : t -&gt; Date.date
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Calendar-agnostic civil day represented as an unboxed 63-bit Rata Die integer.

`RD 1` is proleptic Gregorian `0001-01-01`, and `RD 719163` is `1970-01-01`.

### <a name="exn-calendarerror"></a>`CalendarError`

```sml
exception CalendarError of string
```

Raised on invalid dates, range overflow, or strict month-roll rejection.

### <a name="type-weekday"></a>`weekday`

```sml
datatype weekday =
    Mon
  | Tue
  | Wed
  | Thu
  | Fri
  | Sat
  | Sun
```

ISO-8601 days of the week (`Mon = 1` through `Sun = 7`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mon"></a>`Mon` |  | Monday (`1`). |
| <a name="con-tue"></a>`Tue` |  | Tuesday (`2`). |
| <a name="con-wed"></a>`Wed` |  | Wednesday (`3`). |
| <a name="con-thu"></a>`Thu` |  | Thursday (`4`). |
| <a name="con-fri"></a>`Fri` |  | Friday (`5`). |
| <a name="con-sat"></a>`Sat` |  | Saturday (`6`). |
| <a name="con-sun"></a>`Sun` |  | Sunday (`7`). |

### <a name="type-roll_month_mode"></a>`roll_month_mode`

```sml
datatype roll_month_mode =
    ConstrainEndOfMonth
  | OverflowMonth
  | PreserveEndOfMonth
  | RejectInvalidDay
```

Policy governing end-of-month overflow when adding years or months.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-constrainendofmonth"></a>`ConstrainEndOfMonth` |  | Clamp day to last valid day of target month (`Jan 31 + 1M -> Feb 28/29`). |
| <a name="con-overflowmonth"></a>`OverflowMonth` |  | Carry excess days into following month (`Jan 31 + 1M -> Mar 3/2`). |
| <a name="con-preserveendofmonth"></a>`PreserveEndOfMonth` |  | If source date is last day of its month, snap result to last day of target month. |
| <a name="con-rejectinvalidday"></a>`RejectInvalidDay` |  | Raise [`CalendarError`](#exn-calendarerror) if target month lacks the source day. |

### <a name="type-ymd"></a>`ymd`

```sml
type ymd = {year : int, month : int, day : int}
```

Proleptic Gregorian year-month-day triple with astronomical year numbering (`0 = 1 BCE`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ymd.year"></a>`year` | `int` |  |
| <a name="fld-ymd.month"></a>`month` | `int` |  |
| <a name="fld-ymd.day"></a>`day` | `int` |  |

### <a name="type-iso_week"></a>`iso_week`

```sml
type iso_week = {weekYear : int, week : int, weekday : weekday}
```

ISO-8601 week date with `week` in `1..53`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iso_week.weekyear"></a>`weekYear` | `int` |  |
| <a name="fld-iso_week.week"></a>`week` | `int` |  |
| <a name="fld-iso_week.weekday"></a>`weekday` | `weekday` |  |

### <a name="type-period"></a>`period`

```sml
type period = {years : int, months : int, weeks : int, days : int}
```

Calendar-relative signed period vector (ISO 8601 `P_Y_M_W_D`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-period.years"></a>`years` | `int` |  |
| <a name="fld-period.months"></a>`months` | `int` |  |
| <a name="fld-period.weeks"></a>`weeks` | `int` |  |
| <a name="fld-period.days"></a>`days` | `int` |  |

### <a name="val-unixepoch"></a>`unixEpoch`

```sml
val unixEpoch : t
```

The Unix epoch date `1970-01-01` (`RD 719163`).

**Example** `toRataDie unixEpoch = 719163`

### <a name="val-ratadieepoch"></a>`rataDieEpoch`

```sml
val rataDieEpoch : t
```

The Rata Die epoch `0001-01-01` (`RD 1`).

**Example** `toRataDie rataDieEpoch = 1`

### <a name="val-mindate"></a>`minDate`

```sml
val minDate : t
```

The earliest representable civil date (`~1000000000-01-01`).

### <a name="val-maxdate"></a>`maxDate`

```sml
val maxDate : t
```

The latest representable civil date (`1000000000-12-31`).

### <a name="val-fromratadie"></a>`fromRataDie`

```sml
val fromRataDie : int -> t
```

`fromRataDie rd` constructs the civil date for Rata Die day number `rd`.

**Raises** [`CalendarError`](#exn-calendarerror) if `rd` lies outside `[toRataDie minDate, toRataDie maxDate]`.

**Example** `toYmd (fromRataDie 719163) = {year = 1970, month = 1, day = 1}`

### <a name="val-toratadie"></a>`toRataDie`

```sml
val toRataDie : t -> int
```

`toRataDie d` returns the Rata Die day number of `d` (`RD 1 = 0001-01-01`).

### <a name="val-fromunixdays"></a>`fromUnixDays`

```sml
val fromUnixDays : int -> t
```

`fromUnixDays u` constructs the civil date `u` days after `1970-01-01`.

**Raises** [`CalendarError`](#exn-calendarerror) if the resulting date lies outside `[minDate, maxDate]`.

**Example** `fromUnixDays 0 = unixEpoch`

### <a name="val-tounixdays"></a>`toUnixDays`

```sml
val toUnixDays : t -> int
```

`toUnixDays d` returns the signed day count from `1970-01-01` to `d`.

### <a name="val-fromjdn"></a>`fromJdn`

```sml
val fromJdn : int -> t
```

`fromJdn jdn` constructs the civil date for astronomical Julian Day Number `jdn`.

**Raises** [`CalendarError`](#exn-calendarerror) if the resulting date lies outside `[minDate, maxDate]`.

**Example** `fromJdn 2440588 = unixEpoch`

### <a name="val-tojdn"></a>`toJdn`

```sml
val toJdn : t -> int
```

`toJdn d` returns the integer noon-to-noon Julian Day Number (`toRataDie d + 1721425`).

### <a name="val-frommjd"></a>`fromMjd`

```sml
val fromMjd : int -> t
```

`fromMjd mjd` constructs the civil date for Modified Julian Day `mjd`.

**Raises** [`CalendarError`](#exn-calendarerror) if the resulting date lies outside `[minDate, maxDate]`.

**Example** `fromMjd 40587 = unixEpoch`

### <a name="val-tomjd"></a>`toMjd`

```sml
val toMjd : t -> int
```

`toMjd d` returns the integer Modified Julian Day (`toRataDie d - 678576`).

### <a name="val-fromymd"></a>`fromYmd`

```sml
val fromYmd : ymd -> t
```

`fromYmd ymd` constructs a validated proleptic Gregorian date via Neri-Schneider EAF.

**Raises** [`CalendarError`](#exn-calendarerror) if `ymd` is out of range or not a valid calendar date.

**Example** `toYmd (fromYmd {year = 2024, month = 2, day = 29}) = {year = 2024, month = 2, day = 29}`

### <a name="val-fromymdopt"></a>`fromYmdOpt`

```sml
val fromYmdOpt : ymd -> t option
```

`fromYmdOpt ymd` returns `SOME d` if `ymd` is a valid representable date, or `NONE`.

**Example** `fromYmdOpt {year = 2026, month = 2, day = 29} = NONE`

### <a name="val-toymd"></a>`toYmd`

```sml
val toYmd : t -> ymd
```

`toYmd d` decomposes `d` into its proleptic Gregorian year, month, and day.

### <a name="val-fromordinal"></a>`fromOrdinal`

```sml
val fromOrdinal : {year : int, dayOfYear : int} -> t
```

`fromOrdinal {year, dayOfYear}` constructs a date from year and 1-based ordinal day (`1..366`).

**Raises** [`CalendarError`](#exn-calendarerror) if `year` or `dayOfYear` is invalid.

**Example** `toYmd (fromOrdinal {year = 2024, dayOfYear = 60}) = {year = 2024, month = 2, day = 29}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromordinal.year"></a>`year` | `int` |  |
| <a name="fld-fromordinal.dayofyear"></a>`dayOfYear` | `int` |  |

### <a name="val-toordinal"></a>`toOrdinal`

```sml
val toOrdinal : t -> {year : int, dayOfYear : int}
```

`toOrdinal d` returns `{year, dayOfYear}` with 1-based `dayOfYear` in `1..366`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toordinal.year"></a>`year` | `int` |  |
| <a name="fld-toordinal.dayofyear"></a>`dayOfYear` | `int` |  |

### <a name="val-fromisoweek"></a>`fromIsoWeek`

```sml
val fromIsoWeek : iso_week -> t
```

`fromIsoWeek w` constructs the civil date for ISO-8601 week date `w`.

**Raises** [`CalendarError`](#exn-calendarerror) if the week number or resulting date is out of range.

**Example** `toYmd (fromIsoWeek {weekYear = 2020, week = 1, weekday = Mon}) = {year = 2019, month = 12, day = 30}`

### <a name="val-toisoweek"></a>`toIsoWeek`

```sml
val toIsoWeek : t -> iso_week
```

`toIsoWeek d` decomposes `d` into its ISO-8601 week year, week (`1..53`), and weekday.

### <a name="val-isleapyear"></a>`isLeapYear`

```sml
val isLeapYear : int -> bool
```

`isLeapYear y` is `true` iff proleptic Gregorian year `y` has 366 days.

**Example** `isLeapYear 2000 andalso not (isLeapYear 1900)`

### <a name="val-daysinmonth"></a>`daysInMonth`

```sml
val daysInMonth : int * int -> int
```

`daysInMonth (y, m)` returns the number of days in month `m` (`1..12`) of year `y`.

**Raises** [`CalendarError`](#exn-calendarerror) if `m` is outside `1..12`.

### <a name="val-daysinyear"></a>`daysInYear`

```sml
val daysInYear : int -> int
```

`daysInYear y` returns `366` if `y` is a leap year and `365` otherwise.

### <a name="val-isoweeksinyear"></a>`isoWeeksInYear`

```sml
val isoWeeksInYear : int -> int
```

`isoWeeksInYear y` returns `53` if ISO week-year `y` has 53 weeks and `52` otherwise.

**Example** `isoWeeksInYear 2020 = 53 andalso isoWeeksInYear 2021 = 52`

### <a name="val-weekday"></a>`weekday`

```sml
val weekday : t -> weekday
```

`weekday d` returns the ISO-8601 day of the week of `d`.

**Example** `weekday unixEpoch = Thu`

### <a name="val-weekdaytoiso"></a>`weekdayToIso`

```sml
val weekdayToIso : weekday -> int
```

`weekdayToIso w` maps `Mon..Sun` to `1..7`.

### <a name="val-weekdayfromiso"></a>`weekdayFromIso`

```sml
val weekdayFromIso : int -> weekday
```

`weekdayFromIso n` maps `1..7` to `Mon..Sun`.

**Raises** [`CalendarError`](#exn-calendarerror) if `n` is outside `1..7`.

### <a name="val-quarter"></a>`quarter`

```sml
val quarter : t -> int
```

`quarter d` returns the calendar quarter `1..4` containing `d`.

### <a name="val-isendofmonth"></a>`isEndOfMonth`

```sml
val isEndOfMonth : t -> bool
```

`isEndOfMonth d` is `true` iff `d` is the final day of its Gregorian month.

### <a name="val-startofmonth"></a>`startOfMonth`

```sml
val startOfMonth : t -> t
```

`startOfMonth d` returns the first day of the month containing `d`.

### <a name="val-endofmonth"></a>`endOfMonth`

```sml
val endOfMonth : t -> t
```

`endOfMonth d` returns the last day of the month containing `d`.

### <a name="val-startofquarter"></a>`startOfQuarter`

```sml
val startOfQuarter : t -> t
```

`startOfQuarter d` returns the first day of the calendar quarter containing `d`.

### <a name="val-endofquarter"></a>`endOfQuarter`

```sml
val endOfQuarter : t -> t
```

`endOfQuarter d` returns the last day of the calendar quarter containing `d`.

### <a name="val-startofyear"></a>`startOfYear`

```sml
val startOfYear : t -> t
```

`startOfYear d` returns January 1 of the year containing `d`.

### <a name="val-endofyear"></a>`endOfYear`

```sml
val endOfYear : t -> t
```

`endOfYear d` returns December 31 of the year containing `d`.

### <a name="val-nextweekday"></a>`nextWeekday`

```sml
val nextWeekday : t * weekday -> t
```

`nextWeekday (d, w)` returns the first date strictly after `d` with weekday `w`.

### <a name="val-prevweekday"></a>`prevWeekday`

```sml
val prevWeekday : t * weekday -> t
```

`prevWeekday (d, w)` returns the last date strictly before `d` with weekday `w`.

### <a name="val-onorafterweekday"></a>`onOrAfterWeekday`

```sml
val onOrAfterWeekday : t * weekday -> t
```

`onOrAfterWeekday (d, w)` returns `d` if `weekday d = w`, else `nextWeekday (d, w)`.

### <a name="val-onorbeforeweekday"></a>`onOrBeforeWeekday`

```sml
val onOrBeforeWeekday : t * weekday -> t
```

`onOrBeforeWeekday (d, w)` returns `d` if `weekday d = w`, else `prevWeekday (d, w)`.

### <a name="val-nthweekdayofmonth"></a>`nthWeekdayOfMonth`

```sml
val nthWeekdayOfMonth : {year : int, month : int, weekday : weekday, nth : int} -> t
```

`nthWeekdayOfMonth {year, month, weekday, nth}` finds the `nth` occurrence of `weekday` in `month`.

Positive `nth` (`1..5`) counts from month start; negative `nth` (`~1..~5`) counts backward from month end.

**Raises** [`CalendarError`](#exn-calendarerror) if `nth` is `0` or that occurrence does not exist in the month.

**Example** `toYmd (nthWeekdayOfMonth {year = 2026, month = 11, weekday = Thu, nth = 4}) = {year = 2026, month = 11, day = 26}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nthweekdayofmonth.year"></a>`year` | `int` |  |
| <a name="fld-nthweekdayofmonth.month"></a>`month` | `int` |  |
| <a name="fld-nthweekdayofmonth.weekday"></a>`weekday` | `weekday` |  |
| <a name="fld-nthweekdayofmonth.nth"></a>`nth` | `int` |  |

### <a name="val-adddays"></a>`addDays`

```sml
val addDays : t * int -> t
```

`addDays (d, n)` shifts `d` by `n` signed days.

**Raises** [`CalendarError`](#exn-calendarerror) if the result lies outside `[minDate, maxDate]`.

### <a name="val-diffdays"></a>`diffDays`

```sml
val diffDays : t * t -> int
```

`diffDays (d1, d2)` returns the signed day count `toRataDie d2 - toRataDie d1` from `d1` to `d2`.

**Example** `diffDays (fromYmd {year = 2026, month = 1, day = 1}, fromYmd {year = 2026, month = 1, day = 11}) = 10`

### <a name="val-zeroperiod"></a>`zeroPeriod`

```sml
val zeroPeriod : period
```

The zero period `{years = 0, months = 0, weeks = 0, days = 0}`.

### <a name="val-negateperiod"></a>`negatePeriod`

```sml
val negatePeriod : period -> period
```

`negatePeriod p` negates every component of `p`.

**Raises** [`CalendarError`](#exn-calendarerror) if any component overflows on negation.

### <a name="val-addperiod"></a>`addPeriod`

```sml
val addPeriod : roll_month_mode -> t * period -> t
```

`addPeriod mode (d, p)` adds calendar period `p` to `d` using end-of-month policy `mode`.

**Raises** [`CalendarError`](#exn-calendarerror) on out-of-range results or [`RejectInvalidDay`](#con-rejectinvalidday) failure.

**Example** `toYmd (addPeriod ConstrainEndOfMonth (fromYmd {year = 2026, month = 1, day = 31}, {years = 0, months = 1, weeks = 0, days = 0})) = {year = 2026, month = 2, day = 28}`

### <a name="val-diffperiod"></a>`diffPeriod`

```sml
val diffPeriod : t * t -> period
```

`diffPeriod (d1, d2)` returns the signed `(years, months, 0, days)` period from `d1` to `d2`.

Satisfies `addPeriod ConstrainEndOfMonth (d1, diffPeriod (d1, d2)) = d2`.

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` orders two civil dates chronologically.

### <a name="val-min"></a>`min`

```sml
val min : t * t -> t
```

`min (a, b)` returns the earlier of `a` and `b`.

### <a name="val-max"></a>`max`

```sml
val max : t * t -> t
```

`max (a, b)` returns the later of `a` and `b`.

### <a name="val-frombasisdate"></a>`fromBasisDate`

```sml
val fromBasisDate : Date.date -> t
```

`fromBasisDate d` extracts the civil date reading of Basis [`Date.date`](../../basis/sig/DATE.md#val-date) `d`.

**Raises** [`CalendarError`](#exn-calendarerror) if the year, month, or day is outside `[minDate, maxDate]` or invalid.

### <a name="val-tobasisdateutc"></a>`toBasisDateUtc`

```sml
val toBasisDateUtc : t -> Date.date
```

`toBasisDateUtc d` converts `d` to a Basis [`Date.date`](../../basis/sig/DATE.md#val-date) at `00:00:00` UTC (`offset = SOME Time.zeroTime`).

**Example** `fromBasisDate (toBasisDateUtc unixEpoch) = unixEpoch`

---

<sub>Generated by runedoc from lib/calendar/civil\_date\_sig.sml; do not edit.</sub>
