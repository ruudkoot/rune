# structure DateTime

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **DateTime**

|  |  |
| --- | --- |
| Signature | [`DATE_TIME`](../sig/DATE_TIME.md) |
| Status | required |
| Members | 57 |
| Tests | not listed |
| Source | [lib/calendar/date\_time.sml](../../../../lib/calendar/date_time.sml) |

## Synopsis

```sml
structure DateTime :> DATE_TIME
```

## Members

What each means is on [`DATE_TIME`](../sig/DATE_TIME.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`duration`](../sig/DATE_TIME.md#type-duration) | *a type of its own* |
| type | [`instant`](../sig/DATE_TIME.md#type-instant) | *a type of its own* |
| type | [`leap_entry`](../sig/DATE_TIME.md#type-leap_entry) | `{effectiveDate : CivilDate.t, taiMinusUtcSec : int}` |
| datatype | [`leap_second_mode`](../sig/DATE_TIME.md#type-leap_second_mode) | `ClampTo59_999999999` &#124; `RollToNextSecond` &#124; `ValidateIersTable` &#124; `RejectLeapSecond` |
| type | [`leap_table`](../sig/DATE_TIME.md#type-leap_table) | *a type of its own* |
| type | [`plain`](../sig/DATE_TIME.md#type-plain) | *a type of its own* |
| val | [`compareDuration`](../sig/DATE_TIME.md#val-compareduration) | `duration * duration -> order` |
| val | [`compareInstant`](../sig/DATE_TIME.md#val-compareinstant) | `instant * instant -> order` |
| val | [`comparePlain`](../sig/DATE_TIME.md#val-compareplain) | `plain * plain -> order` |
| val | [`defaultIersLeapTable`](../sig/DATE_TIME.md#val-defaultiersleaptable) | `leap_table` |
| val | [`durationAbs`](../sig/DATE_TIME.md#val-durationabs) | `duration -> duration` |
| val | [`durationAdd`](../sig/DATE_TIME.md#val-durationadd) | `duration * duration -> duration` |
| val | [`durationFromBasisTime`](../sig/DATE_TIME.md#val-durationfrombasistime) | `Time.time -> duration` |
| val | [`durationFromDaysNanos`](../sig/DATE_TIME.md#val-durationfromdaysnanos) | `int * int -> duration` |
| val | [`durationFromMicros`](../sig/DATE_TIME.md#val-durationfrommicros) | `IntInf.int -> duration` |
| val | [`durationFromMillis`](../sig/DATE_TIME.md#val-durationfrommillis) | `IntInf.int -> duration` |
| val | [`durationFromNanos`](../sig/DATE_TIME.md#val-durationfromnanos) | `IntInf.int -> duration` |
| val | [`durationFromSeconds`](../sig/DATE_TIME.md#val-durationfromseconds) | `IntInf.int -> duration` |
| val | [`durationNeg`](../sig/DATE_TIME.md#val-durationneg) | `duration -> duration` |
| val | [`durationScale`](../sig/DATE_TIME.md#val-durationscale) | `duration * int -> duration` |
| val | [`durationSub`](../sig/DATE_TIME.md#val-durationsub) | `duration * duration -> duration` |
| val | [`durationToBasisTime`](../sig/DATE_TIME.md#val-durationtobasistime) | `duration -> Time.time` |
| val | [`durationToDaysNanos`](../sig/DATE_TIME.md#val-durationtodaysnanos) | `duration -> int * int` |
| val | [`durationToSecondsReal`](../sig/DATE_TIME.md#val-durationtosecondsreal) | `duration -> real` |
| val | [`durationToTotalNanos`](../sig/DATE_TIME.md#val-durationtototalnanos) | `duration -> IntInf.int` |
| val | [`elapsedSiNanos`](../sig/DATE_TIME.md#val-elapsedsinanos) | `leap_table -> instant * instant -> IntInf.int` |
| val | [`instantAdd`](../sig/DATE_TIME.md#val-instantadd) | `instant * duration -> instant` |
| val | [`instantDiff`](../sig/DATE_TIME.md#val-instantdiff) | `instant * instant -> duration` |
| val | [`instantFromBasisTime`](../sig/DATE_TIME.md#val-instantfrombasistime) | `Time.time -> instant` |
| val | [`instantFromEpochMillis`](../sig/DATE_TIME.md#val-instantfromepochmillis) | `IntInf.int -> instant` |
| val | [`instantFromEpochNanos`](../sig/DATE_TIME.md#val-instantfromepochnanos) | `IntInf.int -> instant` |
| val | [`instantFromEpochSeconds`](../sig/DATE_TIME.md#val-instantfromepochseconds) | `IntInf.int * int -> instant` |
| val | [`instantFromJulianDate`](../sig/DATE_TIME.md#val-instantfromjuliandate) | `real -> instant` |
| val | [`instantFromModifiedJulianDate`](../sig/DATE_TIME.md#val-instantfrommodifiedjuliandate) | `real -> instant` |
| val | [`instantFromOffsetPlain`](../sig/DATE_TIME.md#val-instantfromoffsetplain) | `plain * int -> instant` |
| val | [`instantFromUtcPlain`](../sig/DATE_TIME.md#val-instantfromutcplain) | `plain -> instant` |
| val | [`instantToBasisTime`](../sig/DATE_TIME.md#val-instanttobasistime) | `instant -> Time.time` |
| val | [`instantToEpochMillis`](../sig/DATE_TIME.md#val-instanttoepochmillis) | `instant -> IntInf.int` |
| val | [`instantToEpochNanos`](../sig/DATE_TIME.md#val-instanttoepochnanos) | `instant -> IntInf.int` |
| val | [`instantToEpochSeconds`](../sig/DATE_TIME.md#val-instanttoepochseconds) | `instant -> IntInf.int * int` |
| val | [`instantToJulianDate`](../sig/DATE_TIME.md#val-instanttojuliandate) | `instant -> real` |
| val | [`instantToModifiedJulianDate`](../sig/DATE_TIME.md#val-instanttomodifiedjuliandate) | `instant -> real` |
| val | [`instantToOffsetPlain`](../sig/DATE_TIME.md#val-instanttooffsetplain) | `instant * int -> plain` |
| val | [`instantToUtcPlain`](../sig/DATE_TIME.md#val-instanttoutcplain) | `instant -> plain` |
| val | [`isLeapSecondUtc`](../sig/DATE_TIME.md#val-isleapsecondutc) | `leap_table * CivilDate.t -> bool` |
| val | [`leapEntries`](../sig/DATE_TIME.md#val-leapentries) | `leap_table -> leap_entry list` |
| val | [`makePlain`](../sig/DATE_TIME.md#val-makeplain) | `CivilDate.t * TimeOfDay.t -> plain` |
| val | [`now`](../sig/DATE_TIME.md#val-now) | `unit -> instant` |
| val | [`parseLeapSecondsList`](../sig/DATE_TIME.md#val-parseleapsecondslist) | `string -> leap_table` |
| val | [`plainAddDuration`](../sig/DATE_TIME.md#val-plainaddduration) | `plain * duration -> plain` |
| val | [`plainAddPeriod`](../sig/DATE_TIME.md#val-plainaddperiod) | `CivilDate.roll_month_mode -> plain * {days : int, months : int, weeks : int, years : int} -> plain` |
| val | [`plainDate`](../sig/DATE_TIME.md#val-plaindate) | `plain -> CivilDate.t` |
| val | [`plainDiff`](../sig/DATE_TIME.md#val-plaindiff) | `plain * plain -> duration` |
| val | [`plainTime`](../sig/DATE_TIME.md#val-plaintime) | `plain -> TimeOfDay.t` |
| val | [`taiMinusUtcSeconds`](../sig/DATE_TIME.md#val-taiminusutcseconds) | `leap_table * instant -> int` |
| val | [`unixEpochInstant`](../sig/DATE_TIME.md#val-unixepochinstant) | `instant` |
| val | [`zeroDuration`](../sig/DATE_TIME.md#val-zeroduration) | `duration` |

---

<sub>Generated by runedoc from lib/calendar/date\_time.sml; do not edit.</sub>
