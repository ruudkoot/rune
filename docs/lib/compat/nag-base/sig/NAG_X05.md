# signature NAG_X05

[NAG Compatibility: Base Utilities](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_X05**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/base/nag\_x05\_sig.sml](../../../../../lib/compat/nag/base/nag_x05_sig.sml) |

## Synopsis

```sml
signature NAG_X05
structure NagX05 :> NAG_X05
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagX05`](../str/NagX05.md) | NAG Mark 31.1 Chapter X05 date and CPU timing utilities compatibility facade. | [lib/compat/nag/base/nag\_x05.sml](../../../../../lib/compat/nag/base/nag_x05.sml) |

NAG Mark 31.1 Chapter `X05` date and CPU timing utilities compatibility
facade.

Shallow delegation over [`DateTime`](../../../calendar/str/DateTime.md), [`CivilDate`](../../../calendar/str/CivilDate.md), [`TimeOfDay`](../../../calendar/str/TimeOfDay.md),
[`CalendarFormat`](../../../calendar/str/CalendarFormat.md), and Standard Basis [`Timer`](../../../basis/str/Timer.md)/[`Time`](../../../basis/str/Time.md).

**Equivalents** NAG Mark 31.1 `X05` ([`x05aa`](#val-x05aa), [`x05ab`](#val-x05ab), [`x05ac`](#val-x05ac), [`x05ba`](#val-x05ba));
[`DateTime`](../../../calendar/str/DateTime.md); [`CalendarFormat`](../../../calendar/str/CalendarFormat.md); [`Timer`](../../../basis/str/Timer.md).

## Contents

[Canonical short names](#canonical-short-names) &middot;
[Descriptive long-name aliases and calendar bridges](#descriptive-long-name-aliases-and-calendar-bridges)

## Interface

<pre>
signature NAG_X05 =
sig
  type <a href="#type-date_time">date_time</a> = {
    <a href="#fld-date_time.year">year</a> : int,
    <a href="#fld-date_time.month">month</a> : int,
    <a href="#fld-date_time.day">day</a> : int,
    <a href="#fld-date_time.hour">hour</a> : int,
    <a href="#fld-date_time.minute">minute</a> : int,
    <a href="#fld-date_time.second">second</a> : int,
    <a href="#fld-date_time.millisecond">millisecond</a> : int
  }
  val <a href="#val-x05aa">x05aa</a> : unit -&gt; date_time
  val <a href="#val-x05ab">x05ab</a> : date_time -&gt; string
  val <a href="#val-x05ac">x05ac</a> : date_time * date_time -&gt; order
  val <a href="#val-x05ba">x05ba</a> : unit -&gt; real
  val <a href="#val-nag_date_time">nag_date_time</a> : unit -&gt; date_time
  val <a href="#val-nag_date_to_string">nag_date_to_string</a> : date_time -&gt; string
  val <a href="#val-nag_compare_date_time">nag_compare_date_time</a> : date_time * date_time -&gt; order
  val <a href="#val-nag_cpu_time">nag_cpu_time</a> : unit -&gt; real
  val <a href="#val-frominstant">fromInstant</a> : DateTime.instant -&gt; date_time
  val <a href="#val-toinstant">toInstant</a> : date_time -&gt; DateTime.instant
end
</pre>

### <a name="type-date_time"></a>`date_time`

```sml
type date_time = {
  year : int,
  month : int,
  day : int,
  hour : int,
  minute : int,
  second : int,
  millisecond : int
}
```

Seven-component UTC civil date and wall-clock time matching NAG `X05` `itime` fields.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-date_time.year"></a>`year` | `int` | Proleptic Gregorian year (for example `2026`). |
| <a name="fld-date_time.month"></a>`month` | `int` | Calendar month in `1..12`. |
| <a name="fld-date_time.day"></a>`day` | `int` | Day of month in `1..31`. |
| <a name="fld-date_time.hour"></a>`hour` | `int` | Hour of day in `0..23`. |
| <a name="fld-date_time.minute"></a>`minute` | `int` | Minute of hour in `0..59`. |
| <a name="fld-date_time.second"></a>`second` | `int` | Second of minute in `0..59`. |
| <a name="fld-date_time.millisecond"></a>`millisecond` | `int` | Millisecond of second in `0..999`. |

## Canonical short names

### <a name="val-x05aa"></a>`x05aa`

```sml
val x05aa : unit -> date_time
```

`x05aa ()` returns the current UTC system date and time.

**Equivalents** NAG [`x05aa`](#val-x05aa) ([`nag_date_time`](#val-nag_date_time)); [`DateTime.now`](../../../calendar/sig/DATE_TIME.md#val-now).

### <a name="val-x05ab"></a>`x05ab`

```sml
val x05ab : date_time -> string
```

`x05ab dt` formats validated `dt` as an ISO-8601 ASCII timestamp string.

**Raises** [`CivilDate.CalendarError`](../../../calendar/sig/CIVIL_DATE.md#exn-calendarerror) if any date or time field of `dt` is invalid.

**Equivalents** NAG [`x05ab`](#val-x05ab) ([`nag_date_to_string`](#val-nag_date_to_string)); [`CalendarFormat.toIsoPlain`](../../../calendar/sig/CALENDAR_FORMAT.md#val-toisoplain).

### <a name="val-x05ac"></a>`x05ac`

```sml
val x05ac : date_time * date_time -> order
```

`x05ac (dt1, dt2)` compares two validated date-times chronologically.

**Raises** [`CivilDate.CalendarError`](../../../calendar/sig/CIVIL_DATE.md#exn-calendarerror) if either `dt1` or `dt2` has invalid fields.

**Equivalents** NAG [`x05ac`](#val-x05ac) ([`nag_compare_date_time`](#val-nag_compare_date_time)); [`DateTime.comparePlain`](../../../calendar/sig/DATE_TIME.md#val-compareplain).

### <a name="val-x05ba"></a>`x05ba`

```sml
val x05ba : unit -> real
```

`x05ba ()` returns elapsed process CPU time (user plus system) in seconds.

**Equivalents** NAG [`x05ba`](#val-x05ba) ([`nag_cpu_time`](#val-nag_cpu_time)); [`Timer.totalCPUTimer`](../../../basis/sig/TIMER.md#val-totalcputimer).

## Descriptive long-name aliases and calendar bridges

### <a name="val-nag_date_time"></a>`nag_date_time`

```sml
val nag_date_time : unit -> date_time
```

`nag_date_time ()` returns the current UTC system date and time ([`x05aa`](#val-x05aa)).

**Equivalents** NAG [`x05aa`](#val-x05aa) ([`nag_date_time`](#val-nag_date_time)).

### <a name="val-nag_date_to_string"></a>`nag_date_to_string`

```sml
val nag_date_to_string : date_time -> string
```

`nag_date_to_string dt` formats validated `dt` as an ISO-8601 ASCII string ([`x05ab`](#val-x05ab)).

**Raises** [`CivilDate.CalendarError`](../../../calendar/sig/CIVIL_DATE.md#exn-calendarerror) if any date or time field of `dt` is invalid.

**Equivalents** NAG [`x05ab`](#val-x05ab) ([`nag_date_to_string`](#val-nag_date_to_string)).

### <a name="val-nag_compare_date_time"></a>`nag_compare_date_time`

```sml
val nag_compare_date_time : date_time * date_time -> order
```

`nag_compare_date_time (dt1, dt2)` compares two validated date-times chronologically ([`x05ac`](#val-x05ac)).

**Raises** [`CivilDate.CalendarError`](../../../calendar/sig/CIVIL_DATE.md#exn-calendarerror) if either date-time has invalid fields.

**Equivalents** NAG [`x05ac`](#val-x05ac) ([`nag_compare_date_time`](#val-nag_compare_date_time)).

### <a name="val-nag_cpu_time"></a>`nag_cpu_time`

```sml
val nag_cpu_time : unit -> real
```

`nag_cpu_time ()` returns elapsed process CPU time in seconds ([`x05ba`](#val-x05ba)).

**Equivalents** NAG [`x05ba`](#val-x05ba) ([`nag_cpu_time`](#val-nag_cpu_time)).

### <a name="val-frominstant"></a>`fromInstant`

```sml
val fromInstant : DateTime.instant -> date_time
```

`fromInstant inst` converts a UTC [`DateTime.instant`](../../../calendar/sig/DATE_TIME.md#type-instant) to a [`date_time`](#type-date_time) record.

**Equivalents** [`DateTime.instantToUtcPlain`](../../../calendar/sig/DATE_TIME.md#val-instanttoutcplain).

### <a name="val-toinstant"></a>`toInstant`

```sml
val toInstant : date_time -> DateTime.instant
```

`toInstant dt` converts validated UTC `dt` to a [`DateTime.instant`](../../../calendar/sig/DATE_TIME.md#type-instant).

**Raises** [`CivilDate.CalendarError`](../../../calendar/sig/CIVIL_DATE.md#exn-calendarerror) if any date or time field of `dt` is invalid.

**Equivalents** [`DateTime.instantFromUtcPlain`](../../../calendar/sig/DATE_TIME.md#val-instantfromutcplain).

---

<sub>Generated by runedoc from lib/compat/nag/base/nag\_x05\_sig.sml; do not edit.</sub>
