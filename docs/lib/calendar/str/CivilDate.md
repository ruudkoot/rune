# structure CivilDate

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **CivilDate**

|  |  |
| --- | --- |
| Signature | [`CIVIL_DATE`](../sig/CIVIL_DATE.md) |
| Status | required |
| Members | 57 |
| Tests | not listed |
| Source | [lib/calendar/civil\_date.sml](../../../../lib/calendar/civil_date.sml) |

## Synopsis

```sml
structure CivilDate :> CIVIL_DATE
```

## Members

What each means is on [`CIVIL_DATE`](../sig/CIVIL_DATE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`iso_week`](../sig/CIVIL_DATE.md#type-iso_week) | `{week : int, weekYear : int, weekday : weekday}` |
| type | [`period`](../sig/CIVIL_DATE.md#type-period) | `{days : int, months : int, weeks : int, years : int}` |
| datatype | [`roll_month_mode`](../sig/CIVIL_DATE.md#type-roll_month_mode) | `ConstrainEndOfMonth` &#124; `OverflowMonth` &#124; `PreserveEndOfMonth` &#124; `RejectInvalidDay` |
| type | [`t`](../sig/CIVIL_DATE.md#type-t) | *a type of its own* |
| datatype | [`weekday`](../sig/CIVIL_DATE.md#type-weekday) | `Mon` &#124; `Tue` &#124; `Wed` &#124; `Thu` &#124; `Fri` &#124; `Sat` &#124; `Sun` |
| type | [`ymd`](../sig/CIVIL_DATE.md#type-ymd) | `{day : int, month : int, year : int}` |
| exception | [`CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) | `of string` |
| val | [`addDays`](../sig/CIVIL_DATE.md#val-adddays) | `t * int -> t` |
| val | [`addPeriod`](../sig/CIVIL_DATE.md#val-addperiod) | `roll_month_mode -> t * period -> t` |
| val | [`compare`](../sig/CIVIL_DATE.md#val-compare) | `t * t -> order` |
| val | [`daysInMonth`](../sig/CIVIL_DATE.md#val-daysinmonth) | `int * int -> int` |
| val | [`daysInYear`](../sig/CIVIL_DATE.md#val-daysinyear) | `int -> int` |
| val | [`diffDays`](../sig/CIVIL_DATE.md#val-diffdays) | `t * t -> int` |
| val | [`diffPeriod`](../sig/CIVIL_DATE.md#val-diffperiod) | `t * t -> period` |
| val | [`endOfMonth`](../sig/CIVIL_DATE.md#val-endofmonth) | `t -> t` |
| val | [`endOfQuarter`](../sig/CIVIL_DATE.md#val-endofquarter) | `t -> t` |
| val | [`endOfYear`](../sig/CIVIL_DATE.md#val-endofyear) | `t -> t` |
| val | [`fromBasisDate`](../sig/CIVIL_DATE.md#val-frombasisdate) | `Date.date -> t` |
| val | [`fromIsoWeek`](../sig/CIVIL_DATE.md#val-fromisoweek) | `iso_week -> t` |
| val | [`fromJdn`](../sig/CIVIL_DATE.md#val-fromjdn) | `int -> t` |
| val | [`fromMjd`](../sig/CIVIL_DATE.md#val-frommjd) | `int -> t` |
| val | [`fromOrdinal`](../sig/CIVIL_DATE.md#val-fromordinal) | `{dayOfYear : int, year : int} -> t` |
| val | [`fromRataDie`](../sig/CIVIL_DATE.md#val-fromratadie) | `int -> t` |
| val | [`fromUnixDays`](../sig/CIVIL_DATE.md#val-fromunixdays) | `int -> t` |
| val | [`fromYmd`](../sig/CIVIL_DATE.md#val-fromymd) | `ymd -> t` |
| val | [`fromYmdOpt`](../sig/CIVIL_DATE.md#val-fromymdopt) | `ymd -> t option` |
| val | [`isEndOfMonth`](../sig/CIVIL_DATE.md#val-isendofmonth) | `t -> bool` |
| val | [`isLeapYear`](../sig/CIVIL_DATE.md#val-isleapyear) | `int -> bool` |
| val | [`isoWeeksInYear`](../sig/CIVIL_DATE.md#val-isoweeksinyear) | `int -> int` |
| val | [`max`](../sig/CIVIL_DATE.md#val-max) | `t * t -> t` |
| val | [`maxDate`](../sig/CIVIL_DATE.md#val-maxdate) | `t` |
| val | [`min`](../sig/CIVIL_DATE.md#val-min) | `t * t -> t` |
| val | [`minDate`](../sig/CIVIL_DATE.md#val-mindate) | `t` |
| val | [`negatePeriod`](../sig/CIVIL_DATE.md#val-negateperiod) | `period -> period` |
| val | [`nextWeekday`](../sig/CIVIL_DATE.md#val-nextweekday) | `t * weekday -> t` |
| val | [`nthWeekdayOfMonth`](../sig/CIVIL_DATE.md#val-nthweekdayofmonth) | `{month : int, nth : int, weekday : weekday, year : int} -> t` |
| val | [`onOrAfterWeekday`](../sig/CIVIL_DATE.md#val-onorafterweekday) | `t * weekday -> t` |
| val | [`onOrBeforeWeekday`](../sig/CIVIL_DATE.md#val-onorbeforeweekday) | `t * weekday -> t` |
| val | [`prevWeekday`](../sig/CIVIL_DATE.md#val-prevweekday) | `t * weekday -> t` |
| val | [`quarter`](../sig/CIVIL_DATE.md#val-quarter) | `t -> int` |
| val | [`rataDieEpoch`](../sig/CIVIL_DATE.md#val-ratadieepoch) | `t` |
| val | [`startOfMonth`](../sig/CIVIL_DATE.md#val-startofmonth) | `t -> t` |
| val | [`startOfQuarter`](../sig/CIVIL_DATE.md#val-startofquarter) | `t -> t` |
| val | [`startOfYear`](../sig/CIVIL_DATE.md#val-startofyear) | `t -> t` |
| val | [`toBasisDateUtc`](../sig/CIVIL_DATE.md#val-tobasisdateutc) | `t -> Date.date` |
| val | [`toIsoWeek`](../sig/CIVIL_DATE.md#val-toisoweek) | `t -> iso_week` |
| val | [`toJdn`](../sig/CIVIL_DATE.md#val-tojdn) | `t -> int` |
| val | [`toMjd`](../sig/CIVIL_DATE.md#val-tomjd) | `t -> int` |
| val | [`toOrdinal`](../sig/CIVIL_DATE.md#val-toordinal) | `t -> {dayOfYear : int, year : int}` |
| val | [`toRataDie`](../sig/CIVIL_DATE.md#val-toratadie) | `t -> int` |
| val | [`toUnixDays`](../sig/CIVIL_DATE.md#val-tounixdays) | `t -> int` |
| val | [`toYmd`](../sig/CIVIL_DATE.md#val-toymd) | `t -> ymd` |
| val | [`unixEpoch`](../sig/CIVIL_DATE.md#val-unixepoch) | `t` |
| val | [`weekday`](../sig/CIVIL_DATE.md#val-weekday) | `t -> weekday` |
| val | [`weekdayFromIso`](../sig/CIVIL_DATE.md#val-weekdayfromiso) | `int -> weekday` |
| val | [`weekdayToIso`](../sig/CIVIL_DATE.md#val-weekdaytoiso) | `weekday -> int` |
| val | [`zeroPeriod`](../sig/CIVIL_DATE.md#val-zeroperiod) | `period` |

---

<sub>Generated by runedoc from lib/calendar/civil\_date.sml; do not edit.</sub>
