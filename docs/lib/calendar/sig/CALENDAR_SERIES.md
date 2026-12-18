# signature CALENDAR_SERIES

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **CALENDAR_SERIES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/calendar/calendar\_series\_sig.sml](../../../../lib/calendar/calendar_series_sig.sml) |

## Synopsis

```sml
signature CALENDAR_SERIES
structure CalendarSeries :> CALENDAR_SERIES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CalendarSeries`](../str/CalendarSeries.md) |  | [lib/calendar/calendar\_series.sml](../../../../lib/calendar/calendar_series.sml) |

Polymorphic pivot-table temporal aggregations, OHLC resampling, rolling
windows, as-of joins, and multi-scale hierarchical calendar ticks.

## Contents

[Pivot-Table Grouping &amp; Gap Filling](#pivot-table-grouping--gap-filling) &middot;
[Financial Resampling, Rolling Windows &amp; As-Of Joins](#financial-resampling-rolling-windows--as-of-joins) &middot;
[Multi-Scale Hierarchical Calendar Ticks](#multi-scale-hierarchical-calendar-ticks)

## Interface

<pre>
signature CALENDAR_SERIES =
sig
  type 'a <a href="#type-timed">timed</a> = {<a href="#fld-timed.date">date</a> : CivilDate.t, <a href="#fld-timed.value">value</a> : 'a}
  type 'a <a href="#type-instant_obs">instant_obs</a> = {<a href="#fld-instant_obs.instant">instant</a> : DateTime.instant, <a href="#fld-instant_obs.value">value</a> : 'a}
  type <a href="#type-ohlc">ohlc</a> = {
    <a href="#fld-ohlc.bucket">bucket</a> : CalendarSystem.bucket,
    <a href="#fld-ohlc.range">range</a> : DateRange.t,
    <a href="#fld-ohlc.openval">openVal</a> : real,
    <a href="#fld-ohlc.highval">highVal</a> : real,
    <a href="#fld-ohlc.lowval">lowVal</a> : real,
    <a href="#fld-ohlc.closeval">closeVal</a> : real,
    <a href="#fld-ohlc.volume">volume</a> : real,
    <a href="#fld-ohlc.count">count</a> : int
  }
  type <a href="#type-axis_tick">axis_tick</a> = {
    <a href="#fld-axis_tick.value">value</a> : real,
    <a href="#fld-axis_tick.label">label</a> : string,
    <a href="#fld-axis_tick.major">major</a> : bool
  }
  val <a href="#val-groupbybucket">groupByBucket</a> : {
    <a href="#fld-groupbybucket.system">system</a> : CalendarSystem.system,
    <a href="#fld-groupbybucket.grain">grain</a> : CalendarSystem.grain
  } -&gt; 'a timed vector -&gt; (CalendarSystem.bucket * 'a timed vector) vector
  val <a href="#val-aggregatebybucket">aggregateByBucket</a> : {
    <a href="#fld-aggregatebybucket.system">system</a> : CalendarSystem.system,
    <a href="#fld-aggregatebybucket.grain">grain</a> : CalendarSystem.grain,
    <a href="#fld-aggregatebybucket.reduce">reduce</a> : 'a timed vector -&gt; 'b
  } -&gt; 'a timed vector -&gt; (CalendarSystem.bucket * 'b) vector
  val <a href="#val-fillmissingbuckets">fillMissingBuckets</a> : {
    <a href="#fld-fillmissingbuckets.default">default</a> : CalendarSystem.bucket -&gt; 'b,
    <a href="#fld-fillmissingbuckets.maxbuckets">maxBuckets</a> : int
  } -&gt; (CalendarSystem.bucket * 'b) vector -&gt; (CalendarSystem.bucket * 'b) vector
  val <a href="#val-ohlcbybucket">ohlcByBucket</a> : {
    <a href="#fld-ohlcbybucket.system">system</a> : CalendarSystem.system,
    <a href="#fld-ohlcbybucket.grain">grain</a> : CalendarSystem.grain,
    <a href="#fld-ohlcbybucket.price">price</a> : 'a -&gt; real,
    <a href="#fld-ohlcbybucket.volume">volume</a> : 'a -&gt; real
  } -&gt; 'a timed vector -&gt; ohlc vector
  val <a href="#val-rollingwindowdays">rollingWindowDays</a> : {
    <a href="#fld-rollingwindowdays.windowdays">windowDays</a> : int,
    <a href="#fld-rollingwindowdays.reduce">reduce</a> : 'a timed vector -&gt; 'b
  } -&gt; 'a timed vector -&gt; 'b timed vector
  val <a href="#val-rollingwindowcount">rollingWindowCount</a> : {
    <a href="#fld-rollingwindowcount.windowsize">windowSize</a> : int,
    <a href="#fld-rollingwindowcount.reduce">reduce</a> : 'a timed vector -&gt; 'b
  } -&gt; 'a timed vector -&gt; 'b timed vector
  val <a href="#val-asofjoin">asOfJoin</a> : {
    <a href="#fld-asofjoin.maxstaledays">maxStaleDays</a> : int option
  } -&gt; 'a timed vector * 'b timed vector -&gt; {date : CivilDate.t, left : 'a, right : 'b option} vector
  val <a href="#val-autodateticks">autoDateTicks</a> : {
    <a href="#fld-autodateticks.system">system</a> : CalendarSystem.system,
    <a href="#fld-autodateticks.locale">locale</a> : CalendarFormat.locale,
    <a href="#fld-autodateticks.first">first</a> : CivilDate.t,
    <a href="#fld-autodateticks.last">last</a> : CivilDate.t,
    <a href="#fld-autodateticks.targetcount">targetCount</a> : int
  } -&gt; axis_tick list
  val <a href="#val-autoinstantticks">autoInstantTicks</a> : {
    <a href="#fld-autoinstantticks.zone">zone</a> : TimeZone.t,
    <a href="#fld-autoinstantticks.locale">locale</a> : CalendarFormat.locale,
    <a href="#fld-autoinstantticks.start">start</a> : DateTime.instant,
    <a href="#fld-autoinstantticks.stop">stop</a> : DateTime.instant,
    <a href="#fld-autoinstantticks.targetcount">targetCount</a> : int
  } -&gt; axis_tick list
  val <a href="#val-autobusinessdayticks">autoBusinessDayTicks</a> : {
    <a href="#fld-autobusinessdayticks.calendar">calendar</a> : BusinessCalendar.t,
    <a href="#fld-autobusinessdayticks.locale">locale</a> : CalendarFormat.locale,
    <a href="#fld-autobusinessdayticks.first">first</a> : CivilDate.t,
    <a href="#fld-autobusinessdayticks.last">last</a> : CivilDate.t,
    <a href="#fld-autobusinessdayticks.targetcount">targetCount</a> : int
  } -&gt; axis_tick list
end
</pre>

### <a name="type-timed"></a>`timed`

```sml
type 'a timed = {date : CivilDate.t, value : 'a}
```

Observation stamped with a civil date.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-timed.date"></a>`date` | `CivilDate.t` |  |
| <a name="fld-timed.value"></a>`value` | `'a` |  |

### <a name="type-instant_obs"></a>`instant_obs`

```sml
type 'a instant_obs = {instant : DateTime.instant, value : 'a}
```

Observation stamped with an exact UTC instant.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-instant_obs.instant"></a>`instant` | `DateTime.instant` |  |
| <a name="fld-instant_obs.value"></a>`value` | `'a` |  |

### <a name="type-ohlc"></a>`ohlc`

```sml
type ohlc = {
  bucket : CalendarSystem.bucket,
  range : DateRange.t,
  openVal : real,
  highVal : real,
  lowVal : real,
  closeVal : real,
  volume : real,
  count : int
}
```

Aggregated OHLCV financial bar for one temporal bucket.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ohlc.bucket"></a>`bucket` | `CalendarSystem.bucket` |  |
| <a name="fld-ohlc.range"></a>`range` | `DateRange.t` |  |
| <a name="fld-ohlc.openval"></a>`openVal` | `real` |  |
| <a name="fld-ohlc.highval"></a>`highVal` | `real` |  |
| <a name="fld-ohlc.lowval"></a>`lowVal` | `real` |  |
| <a name="fld-ohlc.closeval"></a>`closeVal` | `real` |  |
| <a name="fld-ohlc.volume"></a>`volume` | `real` |  |
| <a name="fld-ohlc.count"></a>`count` | `int` |  |

### <a name="type-axis_tick"></a>`axis_tick`

```sml
type axis_tick = {
  value : real,
  label : string,
  major : bool
}
```

Axis tick emitted for plotting libraries (structurally compatible with PlotScale.tick).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axis_tick.value"></a>`value` | `real` |  |
| <a name="fld-axis_tick.label"></a>`label` | `string` |  |
| <a name="fld-axis_tick.major"></a>`major` | `bool` |  |

## Pivot-Table Grouping &amp; Gap Filling

### <a name="val-groupbybucket"></a>`groupByBucket`

```sml
val groupByBucket : {
  system : CalendarSystem.system,
  grain : CalendarSystem.grain
} -> 'a timed vector -> (CalendarSystem.bucket * 'a timed vector) vector
```

`groupByBucket {system, grain} xs` partitions observations `xs` into chronologically sorted calendar buckets.

**Example** `Vector.length (groupByBucket {system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainMonth} (Vector.fromList [{date = CivilDate.fromYmd {year = 2026, month = 1, day = 5}, value = 1}, {date = CivilDate.fromYmd {year = 2026, month = 1, day = 20}, value = 2}])) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-groupbybucket.system"></a>`system` | `CalendarSystem.system` |  |
| <a name="fld-groupbybucket.grain"></a>`grain` | `CalendarSystem.grain` |  |

### <a name="val-aggregatebybucket"></a>`aggregateByBucket`

```sml
val aggregateByBucket : {
  system : CalendarSystem.system,
  grain : CalendarSystem.grain,
  reduce : 'a timed vector -> 'b
} -> 'a timed vector -> (CalendarSystem.bucket * 'b) vector
```

`aggregateByBucket {system, grain, reduce} xs` groups `xs` by calendar bucket and summarizes each bucket via `reduce`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aggregatebybucket.system"></a>`system` | `CalendarSystem.system` |  |
| <a name="fld-aggregatebybucket.grain"></a>`grain` | `CalendarSystem.grain` |  |
| <a name="fld-aggregatebybucket.reduce"></a>`reduce` | `'a timed vector -> 'b` |  |

### <a name="val-fillmissingbuckets"></a>`fillMissingBuckets`

```sml
val fillMissingBuckets : {
  default : CalendarSystem.bucket -> 'b,
  maxBuckets : int
} -> (CalendarSystem.bucket * 'b) vector -> (CalendarSystem.bucket * 'b) vector
```

`fillMissingBuckets {default, maxBuckets} bs` inserts missing contiguous buckets between the first and last key in `bs`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `maxBuckets < 0` or the dense bucket span exceeds `maxBuckets`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fillmissingbuckets.default"></a>`default` | `CalendarSystem.bucket -> 'b` |  |
| <a name="fld-fillmissingbuckets.maxbuckets"></a>`maxBuckets` | `int` |  |

## Financial Resampling, Rolling Windows &amp; As-Of Joins

### <a name="val-ohlcbybucket"></a>`ohlcByBucket`

```sml
val ohlcByBucket : {
  system : CalendarSystem.system,
  grain : CalendarSystem.grain,
  price : 'a -> real,
  volume : 'a -> real
} -> 'a timed vector -> ohlc vector
```

`ohlcByBucket {system, grain, price, volume} xs` aggregates observations `xs` into chronological OHLCV bars.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ohlcbybucket.system"></a>`system` | `CalendarSystem.system` |  |
| <a name="fld-ohlcbybucket.grain"></a>`grain` | `CalendarSystem.grain` |  |
| <a name="fld-ohlcbybucket.price"></a>`price` | `'a -> real` |  |
| <a name="fld-ohlcbybucket.volume"></a>`volume` | `'a -> real` |  |

### <a name="val-rollingwindowdays"></a>`rollingWindowDays`

```sml
val rollingWindowDays : {
  windowDays : int,
  reduce : 'a timed vector -> 'b
} -> 'a timed vector -> 'b timed vector
```

`rollingWindowDays {windowDays, reduce} xs` applies `reduce` over trailing `[d - windowDays + 1 .. d]` windows.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `windowDays <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rollingwindowdays.windowdays"></a>`windowDays` | `int` |  |
| <a name="fld-rollingwindowdays.reduce"></a>`reduce` | `'a timed vector -> 'b` |  |

### <a name="val-rollingwindowcount"></a>`rollingWindowCount`

```sml
val rollingWindowCount : {
  windowSize : int,
  reduce : 'a timed vector -> 'b
} -> 'a timed vector -> 'b timed vector
```

`rollingWindowCount {windowSize, reduce} xs` applies `reduce` over trailing windows of at most `windowSize` observations.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `windowSize <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rollingwindowcount.windowsize"></a>`windowSize` | `int` |  |
| <a name="fld-rollingwindowcount.reduce"></a>`reduce` | `'a timed vector -> 'b` |  |

### <a name="val-asofjoin"></a>`asOfJoin`

```sml
val asOfJoin : {
  maxStaleDays : int option
} -> 'a timed vector * 'b timed vector -> {date : CivilDate.t, left : 'a, right : 'b option} vector
```

`asOfJoin {maxStaleDays} (left, right)` joins each `left` observation with the latest `right` observation on or before its date.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asofjoin.maxstaledays"></a>`maxStaleDays` | `int option` |  |

## Multi-Scale Hierarchical Calendar Ticks

### <a name="val-autodateticks"></a>`autoDateTicks`

```sml
val autoDateTicks : {
  system : CalendarSystem.system,
  locale : CalendarFormat.locale,
  first : CivilDate.t,
  last : CivilDate.t,
  targetCount : int
} -> axis_tick list
```

`autoDateTicks {system, locale, first, last, targetCount}` generates hierarchical calendar axis ticks over `[first .. last]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-autodateticks.system"></a>`system` | `CalendarSystem.system` |  |
| <a name="fld-autodateticks.locale"></a>`locale` | `CalendarFormat.locale` |  |
| <a name="fld-autodateticks.first"></a>`first` | `CivilDate.t` |  |
| <a name="fld-autodateticks.last"></a>`last` | `CivilDate.t` |  |
| <a name="fld-autodateticks.targetcount"></a>`targetCount` | `int` |  |

### <a name="val-autoinstantticks"></a>`autoInstantTicks`

```sml
val autoInstantTicks : {
  zone : TimeZone.t,
  locale : CalendarFormat.locale,
  start : DateTime.instant,
  stop : DateTime.instant,
  targetCount : int
} -> axis_tick list
```

`autoInstantTicks {zone, locale, start, stop, targetCount}` generates hierarchical zoned axis ticks over `[start, stop]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-autoinstantticks.zone"></a>`zone` | `TimeZone.t` |  |
| <a name="fld-autoinstantticks.locale"></a>`locale` | `CalendarFormat.locale` |  |
| <a name="fld-autoinstantticks.start"></a>`start` | `DateTime.instant` |  |
| <a name="fld-autoinstantticks.stop"></a>`stop` | `DateTime.instant` |  |
| <a name="fld-autoinstantticks.targetcount"></a>`targetCount` | `int` |  |

### <a name="val-autobusinessdayticks"></a>`autoBusinessDayTicks`

```sml
val autoBusinessDayTicks : {
  calendar : BusinessCalendar.t,
  locale : CalendarFormat.locale,
  first : CivilDate.t,
  last : CivilDate.t,
  targetCount : int
} -> axis_tick list
```

`autoBusinessDayTicks {calendar, locale, first, last, targetCount}` generates gap-compressed business-day axis ticks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-autobusinessdayticks.calendar"></a>`calendar` | `BusinessCalendar.t` |  |
| <a name="fld-autobusinessdayticks.locale"></a>`locale` | `CalendarFormat.locale` |  |
| <a name="fld-autobusinessdayticks.first"></a>`first` | `CivilDate.t` |  |
| <a name="fld-autobusinessdayticks.last"></a>`last` | `CivilDate.t` |  |
| <a name="fld-autobusinessdayticks.targetcount"></a>`targetCount` | `int` |  |

---

<sub>Generated by runedoc from lib/calendar/calendar\_series\_sig.sml; do not edit.</sub>
