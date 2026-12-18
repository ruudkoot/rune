# signature DATE_TIME

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **DATE_TIME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 57 of 57 entries documented |
| Tests | not listed |
| Source | [lib/calendar/date\_time\_sig.sml](../../../../lib/calendar/date_time_sig.sml) |

## Synopsis

```sml
signature DATE_TIME
structure DateTime :> DATE_TIME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DateTime`](../str/DateTime.md) |  | [lib/calendar/date\_time.sml](../../../../lib/calendar/date_time.sml) |

Exact civil durations, unzoned plain date-times, unambiguous UTC instants,
astronomical Julian Dates, and the embedded IERS leap-second TAI bridge.

## Contents

[Duration](#duration) &middot;
[PlainDateTime (unzoned civil wall clock)](#plaindatetime-unzoned-civil-wall-clock) &middot;
[Instant (unambiguous UTC timeline)](#instant-unambiguous-utc-timeline) &middot;
[IERS Leap-Second Table &amp; Future Physical-Time TAI Bridge](#iers-leap-second-table--future-physical-time-tai-bridge)

## Interface

<pre>
signature DATE_TIME =
sig
  eqtype <a href="#type-duration">duration</a>
  eqtype <a href="#type-plain">plain</a>
  eqtype <a href="#type-instant">instant</a>
  datatype <a href="#type-leap_second_mode">leap_second_mode</a> =
      <a href="#con-clampto59_999999999">ClampTo59_999999999</a>
    | <a href="#con-rolltonextsecond">RollToNextSecond</a>
    | <a href="#con-validateierstable">ValidateIersTable</a>
    | <a href="#con-rejectleapsecond">RejectLeapSecond</a>
  type <a href="#type-leap_table">leap_table</a>
  type <a href="#type-leap_entry">leap_entry</a> = {
    <a href="#fld-leap_entry.effectivedate">effectiveDate</a> : CivilDate.t,
    <a href="#fld-leap_entry.taiminusutcsec">taiMinusUtcSec</a> : int
  }
  val <a href="#val-zeroduration">zeroDuration</a> : duration
  val <a href="#val-durationfromdaysnanos">durationFromDaysNanos</a> : int * int -&gt; duration
  val <a href="#val-durationfromseconds">durationFromSeconds</a> : IntInf.int -&gt; duration
  val <a href="#val-durationfrommillis">durationFromMillis</a> : IntInf.int -&gt; duration
  val <a href="#val-durationfrommicros">durationFromMicros</a> : IntInf.int -&gt; duration
  val <a href="#val-durationfromnanos">durationFromNanos</a> : IntInf.int -&gt; duration
  val <a href="#val-durationtodaysnanos">durationToDaysNanos</a> : duration -&gt; int * int
  val <a href="#val-durationtototalnanos">durationToTotalNanos</a> : duration -&gt; IntInf.int
  val <a href="#val-durationtosecondsreal">durationToSecondsReal</a> : duration -&gt; real
  val <a href="#val-durationadd">durationAdd</a> : duration * duration -&gt; duration
  val <a href="#val-durationsub">durationSub</a> : duration * duration -&gt; duration
  val <a href="#val-durationneg">durationNeg</a> : duration -&gt; duration
  val <a href="#val-durationabs">durationAbs</a> : duration -&gt; duration
  val <a href="#val-durationscale">durationScale</a> : duration * int -&gt; duration
  val <a href="#val-compareduration">compareDuration</a> : duration * duration -&gt; order
  val <a href="#val-durationfrombasistime">durationFromBasisTime</a> : Time.time -&gt; duration
  val <a href="#val-durationtobasistime">durationToBasisTime</a> : duration -&gt; Time.time
  val <a href="#val-makeplain">makePlain</a> : CivilDate.t * TimeOfDay.t -&gt; plain
  val <a href="#val-plaindate">plainDate</a> : plain -&gt; CivilDate.t
  val <a href="#val-plaintime">plainTime</a> : plain -&gt; TimeOfDay.t
  val <a href="#val-plainaddduration">plainAddDuration</a> : plain * duration -&gt; plain
  val <a href="#val-plaindiff">plainDiff</a> : plain * plain -&gt; duration
  val <a href="#val-plainaddperiod">plainAddPeriod</a> : CivilDate.roll_month_mode -&gt; plain * CivilDate.period -&gt; plain
  val <a href="#val-compareplain">comparePlain</a> : plain * plain -&gt; order
  val <a href="#val-unixepochinstant">unixEpochInstant</a> : instant
  val <a href="#val-now">now</a> : unit -&gt; instant
  val <a href="#val-instantfromutcplain">instantFromUtcPlain</a> : plain -&gt; instant
  val <a href="#val-instanttoutcplain">instantToUtcPlain</a> : instant -&gt; plain
  val <a href="#val-instantfromoffsetplain">instantFromOffsetPlain</a> : plain * int -&gt; instant
  val <a href="#val-instanttooffsetplain">instantToOffsetPlain</a> : instant * int -&gt; plain
  val <a href="#val-instantfromepochseconds">instantFromEpochSeconds</a> : IntInf.int * int -&gt; instant
  val <a href="#val-instanttoepochseconds">instantToEpochSeconds</a> : instant -&gt; IntInf.int * int
  val <a href="#val-instantfromepochmillis">instantFromEpochMillis</a> : IntInf.int -&gt; instant
  val <a href="#val-instanttoepochmillis">instantToEpochMillis</a> : instant -&gt; IntInf.int
  val <a href="#val-instantfromepochnanos">instantFromEpochNanos</a> : IntInf.int -&gt; instant
  val <a href="#val-instanttoepochnanos">instantToEpochNanos</a> : instant -&gt; IntInf.int
  val <a href="#val-instanttojuliandate">instantToJulianDate</a> : instant -&gt; real
  val <a href="#val-instantfromjuliandate">instantFromJulianDate</a> : real -&gt; instant
  val <a href="#val-instanttomodifiedjuliandate">instantToModifiedJulianDate</a> : instant -&gt; real
  val <a href="#val-instantfrommodifiedjuliandate">instantFromModifiedJulianDate</a> : real -&gt; instant
  val <a href="#val-instantadd">instantAdd</a> : instant * duration -&gt; instant
  val <a href="#val-instantdiff">instantDiff</a> : instant * instant -&gt; duration
  val <a href="#val-compareinstant">compareInstant</a> : instant * instant -&gt; order
  val <a href="#val-instantfrombasistime">instantFromBasisTime</a> : Time.time -&gt; instant
  val <a href="#val-instanttobasistime">instantToBasisTime</a> : instant -&gt; Time.time
  val <a href="#val-defaultiersleaptable">defaultIersLeapTable</a> : leap_table
  val <a href="#val-parseleapsecondslist">parseLeapSecondsList</a> : string -&gt; leap_table
  val <a href="#val-leapentries">leapEntries</a> : leap_table -&gt; leap_entry list
  val <a href="#val-isleapsecondutc">isLeapSecondUtc</a> : leap_table * CivilDate.t -&gt; bool
  val <a href="#val-taiminusutcseconds">taiMinusUtcSeconds</a> : leap_table * instant -&gt; int
  val <a href="#val-elapsedsinanos">elapsedSiNanos</a> : leap_table -&gt; instant * instant -&gt; IntInf.int
end
</pre>

### <a name="type-duration"></a>`duration`

```sml
eqtype duration
```

Exact signed civil duration normalized to `{days, nanos}` with `0 <= nanos < 86400000000000`.

### <a name="type-plain"></a>`plain`

```sml
eqtype plain
```

Unzoned civil wall-clock date and time with O(1) zero-division projection to [`CivilDate.t`](../sig/CIVIL_DATE.md#type-t) and [`TimeOfDay.t`](../sig/TIME_OF_DAY.md#type-t).

### <a name="type-instant"></a>`instant`

```sml
eqtype instant
```

Unambiguous UTC proleptic timeline instant with 1 ns resolution across +/- 10^9 years.

### <a name="type-leap_second_mode"></a>`leap_second_mode`

```sml
datatype leap_second_mode =
    ClampTo59_999999999
  | RollToNextSecond
  | ValidateIersTable
  | RejectLeapSecond
```

Leap-second handling policy used by RFC 3339, ISO 8601, and RFC 9557 parsers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clampto59_999999999"></a>`ClampTo59_999999999` |  | Clamp `:60` to `23:59:59.999999999` (or `:59.999999999` of that minute). |
| <a name="con-rolltonextsecond"></a>`RollToNextSecond` |  | Advance `:60` to `:00` of the following second/day. |
| <a name="con-validateierstable"></a>`ValidateIersTable` |  | Accept `:60` only on genuine IERS UTC leap seconds and clamp to `:59.999999999`. |
| <a name="con-rejectleapsecond"></a>`RejectLeapSecond` |  | Reject any `:60` timestamp with an error. |

### <a name="type-leap_table"></a>`leap_table`

```sml
type leap_table
```

Immutable IERS UTC-to-TAI leap-second table.

### <a name="type-leap_entry"></a>`leap_entry`

```sml
type leap_entry = {
  effectiveDate : CivilDate.t,
  taiMinusUtcSec : int
}
```

Single IERS leap-second entry effective at `00:00:00` UTC on `effectiveDate`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-leap_entry.effectivedate"></a>`effectiveDate` | `CivilDate.t` |  |
| <a name="fld-leap_entry.taiminusutcsec"></a>`taiMinusUtcSec` | `int` |  |

## Duration

### <a name="val-zeroduration"></a>`zeroDuration`

```sml
val zeroDuration : duration
```

The zero duration (`0` days, `0` nanoseconds).

**Example** `durationToDaysNanos zeroDuration = (0, 0)`

### <a name="val-durationfromdaysnanos"></a>`durationFromDaysNanos`

```sml
val durationFromDaysNanos : int * int -> duration
```

`durationFromDaysNanos (days, nanos)` normalizes signed `days` and `nanos` into a [`duration`](#type-duration).

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the normalized day count overflows `int`.

### <a name="val-durationfromseconds"></a>`durationFromSeconds`

```sml
val durationFromSeconds : IntInf.int -> duration
```

`durationFromSeconds s` constructs a [`duration`](#type-duration) from `s` signed civil seconds.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the normalized day count overflows `int`.

### <a name="val-durationfrommillis"></a>`durationFromMillis`

```sml
val durationFromMillis : IntInf.int -> duration
```

`durationFromMillis ms` constructs a [`duration`](#type-duration) from `ms` signed milliseconds.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the normalized day count overflows `int`.

### <a name="val-durationfrommicros"></a>`durationFromMicros`

```sml
val durationFromMicros : IntInf.int -> duration
```

`durationFromMicros us` constructs a [`duration`](#type-duration) from `us` signed microseconds.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the normalized day count overflows `int`.

### <a name="val-durationfromnanos"></a>`durationFromNanos`

```sml
val durationFromNanos : IntInf.int -> duration
```

`durationFromNanos ns` constructs a [`duration`](#type-duration) from `ns` signed nanoseconds.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the normalized day count overflows `int`.

### <a name="val-durationtodaysnanos"></a>`durationToDaysNanos`

```sml
val durationToDaysNanos : duration -> int * int
```

`durationToDaysNanos d` returns normalized `(days, nanos)` with `0 <= nanos < 86400000000000`.

### <a name="val-durationtototalnanos"></a>`durationToTotalNanos`

```sml
val durationToTotalNanos : duration -> IntInf.int
```

`durationToTotalNanos d` returns the exact signed total nanosecond count of `d`.

### <a name="val-durationtosecondsreal"></a>`durationToSecondsReal`

```sml
val durationToSecondsReal : duration -> real
```

`durationToSecondsReal d` converts `d` to floating-point seconds.

### <a name="val-durationadd"></a>`durationAdd`

```sml
val durationAdd : duration * duration -> duration
```

`durationAdd (a, b)` returns the exact sum `a + b`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the normalized day count overflows `int`.

### <a name="val-durationsub"></a>`durationSub`

```sml
val durationSub : duration * duration -> duration
```

`durationSub (a, b)` returns the exact difference `a - b`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the normalized day count overflows `int`.

### <a name="val-durationneg"></a>`durationNeg`

```sml
val durationNeg : duration -> duration
```

`durationNeg d` returns the exact negation `~d`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the normalized day count overflows `int`.

### <a name="val-durationabs"></a>`durationAbs`

```sml
val durationAbs : duration -> duration
```

`durationAbs d` returns the non-negative magnitude of `d`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if negation overflows `int`.

### <a name="val-durationscale"></a>`durationScale`

```sml
val durationScale : duration * int -> duration
```

`durationScale (d, k)` multiplies `d` by signed integer factor `k`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the normalized day count overflows `int`.

### <a name="val-compareduration"></a>`compareDuration`

```sml
val compareDuration : duration * duration -> order
```

`compareDuration (a, b)` orders two durations chronologically.

### <a name="val-durationfrombasistime"></a>`durationFromBasisTime`

```sml
val durationFromBasisTime : Time.time -> duration
```

`durationFromBasisTime t` converts a Basis [`Time.time`](../../basis/sig/TIME.md#type-time) losslessly at microsecond precision.

### <a name="val-durationtobasistime"></a>`durationToBasisTime`

```sml
val durationToBasisTime : duration -> Time.time
```

`durationToBasisTime d` converts `d` to Basis [`Time.time`](../../basis/sig/TIME.md#type-time), truncating sub-microsecond nanoseconds toward zero.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `d` lies outside the Basis [`Time.time`](../../basis/sig/TIME.md#type-time) range.

## PlainDateTime (unzoned civil wall clock)

### <a name="val-makeplain"></a>`makePlain`

```sml
val makePlain : CivilDate.t * TimeOfDay.t -> plain
```

`makePlain (d, t)` combines civil date `d` and time of day `t` without division.

**Example** `plainDate (makePlain (CivilDate.unixEpoch, TimeOfDay.noon)) = CivilDate.unixEpoch`

### <a name="val-plaindate"></a>`plainDate`

```sml
val plainDate : plain -> CivilDate.t
```

`plainDate p` projects the [`CivilDate.t`](../sig/CIVIL_DATE.md#type-t) component of `p` in O(1).

### <a name="val-plaintime"></a>`plainTime`

```sml
val plainTime : plain -> TimeOfDay.t
```

`plainTime p` projects the [`TimeOfDay.t`](../sig/TIME_OF_DAY.md#type-t) component of `p` in O(1).

### <a name="val-plainaddduration"></a>`plainAddDuration`

```sml
val plainAddDuration : plain * duration -> plain
```

`plainAddDuration (p, dur)` shifts unzoned plain date-time `p` by exact civil duration `dur`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the resulting date lies outside `[CivilDate.minDate, CivilDate.maxDate]`.

### <a name="val-plaindiff"></a>`plainDiff`

```sml
val plainDiff : plain * plain -> duration
```

`plainDiff (p1, p2)` returns the exact signed civil duration from `p1` to `p2`.

### <a name="val-plainaddperiod"></a>`plainAddPeriod`

```sml
val plainAddPeriod : CivilDate.roll_month_mode -> plain * CivilDate.period -> plain
```

`plainAddPeriod mode (p, per)` adds calendar period `per` to `plainDate p` while preserving `plainTime p`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if [`CivilDate.addPeriod`](../sig/CIVIL_DATE.md#val-addperiod) fails.

### <a name="val-compareplain"></a>`comparePlain`

```sml
val comparePlain : plain * plain -> order
```

`comparePlain (a, b)` orders two plain date-times by date then time of day.

## Instant (unambiguous UTC timeline)

### <a name="val-unixepochinstant"></a>`unixEpochInstant`

```sml
val unixEpochInstant : instant
```

The Unix epoch instant `1970-01-01T00:00:00Z`.

**Example** `instantToEpochNanos unixEpochInstant = IntInf.fromInt 0`

### <a name="val-now"></a>`now`

```sml
val now : unit -> instant
```

`now ()` returns the current system UTC instant obtained from [`Time.now`](../../basis/sig/TIME.md#val-now).

### <a name="val-instantfromutcplain"></a>`instantFromUtcPlain`

```sml
val instantFromUtcPlain : plain -> instant
```

`instantFromUtcPlain p` interprets `p` as a UTC wall-clock instant.

### <a name="val-instanttoutcplain"></a>`instantToUtcPlain`

```sml
val instantToUtcPlain : instant -> plain
```

`instantToUtcPlain inst` projects `inst` to its UTC civil date and time of day.

### <a name="val-instantfromoffsetplain"></a>`instantFromOffsetPlain`

```sml
val instantFromOffsetPlain : plain * int -> instant
```

`instantFromOffsetPlain (p, offsetSec)` converts wall-clock `p` at ISO east-of-UTC `offsetSec` to a UTC instant.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the resulting instant lies out of range.

### <a name="val-instanttooffsetplain"></a>`instantToOffsetPlain`

```sml
val instantToOffsetPlain : instant * int -> plain
```

`instantToOffsetPlain (inst, offsetSec)` projects `inst` to wall-clock civil time at ISO east-of-UTC `offsetSec`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the resulting date lies out of range.

### <a name="val-instantfromepochseconds"></a>`instantFromEpochSeconds`

```sml
val instantFromEpochSeconds : IntInf.int * int -> instant
```

`instantFromEpochSeconds (secs, nanos)` constructs an instant from signed Unix epoch seconds and nanoseconds.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the resulting instant lies out of range.

### <a name="val-instanttoepochseconds"></a>`instantToEpochSeconds`

```sml
val instantToEpochSeconds : instant -> IntInf.int * int
```

`instantToEpochSeconds inst` returns `(secs, nanos)` with floored `secs` and `0 <= nanos < 1000000000`.

### <a name="val-instantfromepochmillis"></a>`instantFromEpochMillis`

```sml
val instantFromEpochMillis : IntInf.int -> instant
```

`instantFromEpochMillis ms` constructs an instant from signed Unix epoch milliseconds.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the resulting instant lies out of range.

### <a name="val-instanttoepochmillis"></a>`instantToEpochMillis`

```sml
val instantToEpochMillis : instant -> IntInf.int
```

`instantToEpochMillis inst` returns floored signed Unix epoch milliseconds.

### <a name="val-instantfromepochnanos"></a>`instantFromEpochNanos`

```sml
val instantFromEpochNanos : IntInf.int -> instant
```

`instantFromEpochNanos ns` constructs an instant from signed Unix epoch nanoseconds.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the resulting instant lies out of range.

### <a name="val-instanttoepochnanos"></a>`instantToEpochNanos`

```sml
val instantToEpochNanos : instant -> IntInf.int
```

`instantToEpochNanos inst` returns exact signed Unix epoch nanoseconds.

### <a name="val-instanttojuliandate"></a>`instantToJulianDate`

```sml
val instantToJulianDate : instant -> real
```

`instantToJulianDate inst` returns the continuous astronomical Julian Date (`J2000.0 = 2451545.0`).

**Example** `Real.== (instantToJulianDate (instantFromUtcPlain (makePlain (CivilDate.fromYmd {year = 2000, month = 1, day = 1}, TimeOfDay.noon))), 2451545.0)`

### <a name="val-instantfromjuliandate"></a>`instantFromJulianDate`

```sml
val instantFromJulianDate : real -> instant
```

`instantFromJulianDate jd` converts a finite Julian Date to the nearest nanosecond UTC instant.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `jd` is non-finite or out of range.

### <a name="val-instanttomodifiedjuliandate"></a>`instantToModifiedJulianDate`

```sml
val instantToModifiedJulianDate : instant -> real
```

`instantToModifiedJulianDate inst` returns the continuous Modified Julian Date (`JD - 2400000.5`).

### <a name="val-instantfrommodifiedjuliandate"></a>`instantFromModifiedJulianDate`

```sml
val instantFromModifiedJulianDate : real -> instant
```

`instantFromModifiedJulianDate mjd` converts a finite Modified Julian Date to the nearest nanosecond UTC instant.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `mjd` is non-finite or out of range.

### <a name="val-instantadd"></a>`instantAdd`

```sml
val instantAdd : instant * duration -> instant
```

`instantAdd (inst, dur)` advances UTC instant `inst` by civil duration `dur`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the resulting instant lies out of range.

### <a name="val-instantdiff"></a>`instantDiff`

```sml
val instantDiff : instant * instant -> duration
```

`instantDiff (a, b)` returns the exact signed civil duration from `a` to `b`.

### <a name="val-compareinstant"></a>`compareInstant`

```sml
val compareInstant : instant * instant -> order
```

`compareInstant (a, b)` orders two UTC instants chronologically.

### <a name="val-instantfrombasistime"></a>`instantFromBasisTime`

```sml
val instantFromBasisTime : Time.time -> instant
```

`instantFromBasisTime t` converts a Basis [`Time.time`](../../basis/sig/TIME.md#type-time) (since Unix epoch) to a UTC instant.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if out of range.

### <a name="val-instanttobasistime"></a>`instantToBasisTime`

```sml
val instantToBasisTime : instant -> Time.time
```

`instantToBasisTime inst` converts `inst` to Basis [`Time.time`](../../basis/sig/TIME.md#type-time), truncating sub-microsecond nanoseconds toward zero.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `inst` lies outside the Basis [`Time.time`](../../basis/sig/TIME.md#type-time) range.

## IERS Leap-Second Table &amp; Future Physical-Time TAI Bridge

### <a name="val-defaultiersleaptable"></a>`defaultIersLeapTable`

```sml
val defaultIersLeapTable : leap_table
```

Embedded IERS leap-second table from `1972-01-01` (`10s`) through `2017-01-01` (`37s`, 27 leap seconds).

**Example** `taiMinusUtcSeconds (defaultIersLeapTable, instantFromUtcPlain (makePlain (CivilDate.fromYmd {year = 2017, month = 1, day = 1}, TimeOfDay.midnight))) = 37`

### <a name="val-parseleapsecondslist"></a>`parseLeapSecondsList`

```sml
val parseLeapSecondsList : string -> leap_table
```

`parseLeapSecondsList text` parses an IERS/NIST `leap-seconds.list` file (NTP epoch `1900-01-01`).

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on malformed lines, non-day NTP timestamps, empty tables, or non-monotonic dates.

### <a name="val-leapentries"></a>`leapEntries`

```sml
val leapEntries : leap_table -> leap_entry list
```

`leapEntries table` returns the chronological list of [`leap_entry`](#type-leap_entry) records in `table`.

### <a name="val-isleapsecondutc"></a>`isLeapSecondUtc`

```sml
val isLeapSecondUtc : leap_table * CivilDate.t -> bool
```

`isLeapSecondUtc (table, d)` is `true` iff UTC day `d` ends with a positive `23:59:60` leap second in `table`.

**Example** `isLeapSecondUtc (defaultIersLeapTable, CivilDate.fromYmd {year = 2016, month = 12, day = 31})`

### <a name="val-taiminusutcseconds"></a>`taiMinusUtcSeconds`

```sml
val taiMinusUtcSeconds : leap_table * instant -> int
```

`taiMinusUtcSeconds (table, inst)` returns integer `TAI - UTC` seconds effective at `inst`, or `0` before the first entry.

### <a name="val-elapsedsinanos"></a>`elapsedSiNanos`

```sml
val elapsedSiNanos : leap_table -> instant * instant -> IntInf.int
```

`elapsedSiNanos table (a, b)` returns signed SI nanoseconds from `a` to `b`, including leap seconds inserted in `(a, b]`.

**Example** `elapsedSiNanos defaultIersLeapTable (instantFromUtcPlain (makePlain (CivilDate.fromYmd {year = 2016, month = 12, day = 31}, TimeOfDay.fromHms {hour = 23, minute = 59, second = 59})), instantFromUtcPlain (makePlain (CivilDate.fromYmd {year = 2017, month = 1, day = 1}, TimeOfDay.fromHms {hour = 0, minute = 0, second = 1}))) = IntInf.fromInt 3000000000`

---

<sub>Generated by runedoc from lib/calendar/date\_time\_sig.sml; do not edit.</sub>
