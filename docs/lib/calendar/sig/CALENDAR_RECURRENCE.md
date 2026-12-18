# signature CALENDAR_RECURRENCE

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **CALENDAR_RECURRENCE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/calendar/calendar\_recurrence\_sig.sml](../../../../lib/calendar/calendar_recurrence_sig.sml) |

## Synopsis

```sml
signature CALENDAR_RECURRENCE
structure CalendarRecurrence :> CALENDAR_RECURRENCE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CalendarRecurrence`](../str/CalendarRecurrence.md) |  | [lib/calendar/calendar\_recurrence.sml](../../../../lib/calendar/calendar_recurrence.sml) |

Bounded RFC 5545 RRULE recurrence parser, serializer, and schedule iterator.

## Interface

<pre>
signature CALENDAR_RECURRENCE =
sig
  datatype <a href="#type-freq">freq</a> =
      <a href="#con-daily">Daily</a>
    | <a href="#con-weekly">Weekly</a>
    | <a href="#con-monthly">Monthly</a>
    | <a href="#con-yearly">Yearly</a>
  type <a href="#type-weekday_nth">weekday_nth</a> = {<a href="#fld-weekday_nth.nth">nth</a> : int option, <a href="#fld-weekday_nth.weekday">weekday</a> : CivilDate.weekday}
  type <a href="#type-rrule">rrule</a> = {
    <a href="#fld-rrule.freq">freq</a> : freq,
    <a href="#fld-rrule.interval">interval</a> : int,
    <a href="#fld-rrule.count">count</a> : int option,
    <a href="#fld-rrule.until">until</a> : CivilDate.t option,
    <a href="#fld-rrule.wkst">wkst</a> : CivilDate.weekday,
    <a href="#fld-rrule.bymonth">byMonth</a> : int list,
    <a href="#fld-rrule.bymonthday">byMonthDay</a> : int list,
    <a href="#fld-rrule.byday">byDay</a> : weekday_nth list,
    <a href="#fld-rrule.bysetpos">bySetPos</a> : int list
  }
  type <a href="#type-schedule">schedule</a> = {
    <a href="#fld-schedule.dtstart">dtStart</a> : CivilDate.t,
    <a href="#fld-schedule.rrule">rrule</a> : rrule,
    <a href="#fld-schedule.rdates">rDates</a> : CivilDate.t list,
    <a href="#fld-schedule.exdates">exDates</a> : CivilDate.t list
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxresults">maxResults</a> : int,
    <a href="#fld-limits.maxsteps">maxSteps</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-defaultrrule">defaultRrule</a> : freq -&gt; rrule
  val <a href="#val-parserrule">parseRrule</a> : string -&gt; rrule
  val <a href="#val-torrulestring">toRruleString</a> : rrule -&gt; string
  val <a href="#val-occurrencesbetween">occurrencesBetween</a> : limits -&gt; schedule * DateRange.t -&gt; CivilDate.t list
  val <a href="#val-takeoccurrences">takeOccurrences</a> : limits -&gt; schedule * int -&gt; CivilDate.t list
  val <a href="#val-nextafter">nextAfter</a> : limits -&gt; schedule * CivilDate.t -&gt; CivilDate.t option
end
</pre>

### <a name="type-freq"></a>`freq`

```sml
datatype freq =
    Daily
  | Weekly
  | Monthly
  | Yearly
```

Recurrence base frequency (`FREQ`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-daily"></a>`Daily` |  | Repeat every `interval` days. |
| <a name="con-weekly"></a>`Weekly` |  | Repeat every `interval` weeks. |
| <a name="con-monthly"></a>`Monthly` |  | Repeat every `interval` months. |
| <a name="con-yearly"></a>`Yearly` |  | Repeat every `interval` years. |

### <a name="type-weekday_nth"></a>`weekday_nth`

```sml
type weekday_nth = {nth : int option, weekday : CivilDate.weekday}
```

Weekday selector with optional signed nth-occurrence specifier (`NONE` \= every, `SOME 3` \= 3rd, `SOME ~1` \= last).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weekday_nth.nth"></a>`nth` | `int option` |  |
| <a name="fld-weekday_nth.weekday"></a>`weekday` | `CivilDate.weekday` |  |

### <a name="type-rrule"></a>`rrule`

```sml
type rrule = {
  freq : freq,
  interval : int,
  count : int option,
  until : CivilDate.t option,
  wkst : CivilDate.weekday,
  byMonth : int list,
  byMonthDay : int list,
  byDay : weekday_nth list,
  bySetPos : int list
}
```

RFC 5545 RRULE value.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rrule.freq"></a>`freq` | `freq` |  |
| <a name="fld-rrule.interval"></a>`interval` | `int` |  |
| <a name="fld-rrule.count"></a>`count` | `int option` |  |
| <a name="fld-rrule.until"></a>`until` | `CivilDate.t option` |  |
| <a name="fld-rrule.wkst"></a>`wkst` | `CivilDate.weekday` |  |
| <a name="fld-rrule.bymonth"></a>`byMonth` | `int list` |  |
| <a name="fld-rrule.bymonthday"></a>`byMonthDay` | `int list` | Positive `1..31` or negative `~31..~1`. |
| <a name="fld-rrule.byday"></a>`byDay` | `weekday_nth list` |  |
| <a name="fld-rrule.bysetpos"></a>`bySetPos` | `int list` |  |

### <a name="type-schedule"></a>`schedule`

```sml
type schedule = {
  dtStart : CivilDate.t,
  rrule : rrule,
  rDates : CivilDate.t list,
  exDates : CivilDate.t list
}
```

Complete recurrence schedule anchored at `dtStart` with explicit inclusions and exclusions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schedule.dtstart"></a>`dtStart` | `CivilDate.t` |  |
| <a name="fld-schedule.rrule"></a>`rrule` | `rrule` |  |
| <a name="fld-schedule.rdates"></a>`rDates` | `CivilDate.t list` |  |
| <a name="fld-schedule.exdates"></a>`exDates` | `CivilDate.t list` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxResults : int,
  maxSteps : int
}
```

Hard evaluation limits preventing starvation on unsatisfiable filters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxresults"></a>`maxResults` | `int` |  |
| <a name="fld-limits.maxsteps"></a>`maxSteps` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default bounded evaluation limits preventing runaway expansion.

### <a name="val-defaultrrule"></a>`defaultRrule`

```sml
val defaultRrule : freq -> rrule
```

`defaultRrule f` constructs a minimal [`rrule`](#type-rrule) with frequency `f`, `interval = 1`, and `wkst = Mon`.

**Example** `#freq (defaultRrule Daily) = Daily andalso #interval (defaultRrule Daily) = 1`

### <a name="val-parserrule"></a>`parseRrule`

```sml
val parseRrule : string -> rrule
```

`parseRrule text` parses an RFC 5545 `RRULE` property value string.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on unknown keys, invalid values, or missing `FREQ`.

### <a name="val-torrulestring"></a>`toRruleString`

```sml
val toRruleString : rrule -> string
```

`toRruleString r` formats `r` as a canonical RFC 5545 `RRULE` string.

### <a name="val-occurrencesbetween"></a>`occurrencesBetween`

```sml
val occurrencesBetween : limits -> schedule * DateRange.t -> CivilDate.t list
```

`occurrencesBetween lim (sched, range)` yields all sorted occurrences of `sched` inside `range` within `lim`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `lim` is invalid or exceeded.

### <a name="val-takeoccurrences"></a>`takeOccurrences`

```sml
val takeOccurrences : limits -> schedule * int -> CivilDate.t list
```

`takeOccurrences lim (sched, n)` yields up to `n` sorted occurrences of `sched` starting from `dtStart`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `n < 0` or `lim` is exceeded.

**Example** `List.length (takeOccurrences defaultLimits ({dtStart = CivilDate.fromYmd {year = 2026, month = 1, day = 1}, rrule = defaultRrule Daily, rDates = [], exDates = []}, 3)) = 3`

### <a name="val-nextafter"></a>`nextAfter`

```sml
val nextAfter : limits -> schedule * CivilDate.t -> CivilDate.t option
```

`nextAfter lim (sched, d)` finds the first occurrence of `sched` strictly after `d`, or `NONE`.

---

<sub>Generated by runedoc from lib/calendar/calendar\_recurrence\_sig.sml; do not edit.</sub>
