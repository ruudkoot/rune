# signature TIME_OF_DAY

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **TIME_OF_DAY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/calendar/time\_of\_day\_sig.sml](../../../../lib/calendar/time_of_day_sig.sml) |

## Synopsis

```sml
signature TIME_OF_DAY
structure TimeOfDay :> TIME_OF_DAY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TimeOfDay`](../str/TimeOfDay.md) |  | [lib/calendar/time\_of\_day.sml](../../../../lib/calendar/time_of_day.sml) |

Unboxed 63-bit nanosecond-resolution civil wall-clock time of day in
`[00:00:00.000000000 .. 23:59:59.999999999]`.

## Interface

<pre>
signature TIME_OF_DAY =
sig
  eqtype <a href="#type-t">t</a>
  datatype <a href="#type-unit_grain">unit_grain</a> =
      <a href="#con-hour">Hour</a>
    | <a href="#con-minute">Minute</a>
    | <a href="#con-second">Second</a>
    | <a href="#con-millisecond">Millisecond</a>
    | <a href="#con-microsecond">Microsecond</a>
    | <a href="#con-nanosecond">Nanosecond</a>
  datatype <a href="#type-rounding_mode">rounding_mode</a> =
      <a href="#con-trunc">Trunc</a>
    | <a href="#con-floor">Floor</a>
    | <a href="#con-ceil">Ceil</a>
    | <a href="#con-halfeven">HalfEven</a>
    | <a href="#con-halfexpand">HalfExpand</a>
  type <a href="#type-hms_nano">hms_nano</a> = {<a href="#fld-hms_nano.hour">hour</a> : int, <a href="#fld-hms_nano.minute">minute</a> : int, <a href="#fld-hms_nano.second">second</a> : int, <a href="#fld-hms_nano.nanosecond">nanosecond</a> : int}
  val <a href="#val-nanospersecond">nanosPerSecond</a> : int
  val <a href="#val-nanosperminute">nanosPerMinute</a> : int
  val <a href="#val-nanosperhour">nanosPerHour</a> : int
  val <a href="#val-nanosperday">nanosPerDay</a> : int
  val <a href="#val-midnight">midnight</a> : t
  val <a href="#val-noon">noon</a> : t
  val <a href="#val-maxtime">maxTime</a> : t
  val <a href="#val-fromnanos">fromNanos</a> : int -&gt; t
  val <a href="#val-fromnanosopt">fromNanosOpt</a> : int -&gt; t option
  val <a href="#val-tonanos">toNanos</a> : t -&gt; int
  val <a href="#val-fromseconds">fromSeconds</a> : int -&gt; t
  val <a href="#val-fromhms">fromHms</a> : {<a href="#fld-fromhms.hour">hour</a> : int, <a href="#fld-fromhms.minute">minute</a> : int, <a href="#fld-fromhms.second">second</a> : int} -&gt; t
  val <a href="#val-fromhmsnano">fromHmsNano</a> : hms_nano -&gt; t
  val <a href="#val-fromhmsnanoopt">fromHmsNanoOpt</a> : hms_nano -&gt; t option
  val <a href="#val-tohmsnano">toHmsNano</a> : t -&gt; hms_nano
  val <a href="#val-hour">hour</a> : t -&gt; int
  val <a href="#val-minute">minute</a> : t -&gt; int
  val <a href="#val-second">second</a> : t -&gt; int
  val <a href="#val-millisecond">millisecond</a> : t -&gt; int
  val <a href="#val-microsecond">microsecond</a> : t -&gt; int
  val <a href="#val-nanosecond">nanosecond</a> : t -&gt; int
  val <a href="#val-addnanoswrap">addNanosWrap</a> : t * IntInf.int -&gt; {<a href="#fld-addnanoswrap.time">time</a> : t, <a href="#fld-addnanoswrap.daycarry">dayCarry</a> : int}
  val <a href="#val-diffnanos">diffNanos</a> : t * t -&gt; int
  val <a href="#val-truncate">truncate</a> : unit_grain -&gt; t -&gt; t
  val <a href="#val-round">round</a> : unit_grain * rounding_mode -&gt; t -&gt; {<a href="#fld-round.time">time</a> : t, <a href="#fld-round.daycarry">dayCarry</a> : int}
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-min">min</a> : t * t -&gt; t
  val <a href="#val-max">max</a> : t * t -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Civil time of day stored as an unboxed 63-bit nanosecond count since midnight.

### <a name="type-unit_grain"></a>`unit_grain`

```sml
datatype unit_grain =
    Hour
  | Minute
  | Second
  | Millisecond
  | Microsecond
  | Nanosecond
```

Sub-day unit granularity for truncation and rounding.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hour"></a>`Hour` |  | Whole hours (`3600000000000` ns). |
| <a name="con-minute"></a>`Minute` |  | Whole minutes (`60000000000` ns). |
| <a name="con-second"></a>`Second` |  | Whole seconds (`1000000000` ns). |
| <a name="con-millisecond"></a>`Millisecond` |  | Whole milliseconds (`1000000` ns). |
| <a name="con-microsecond"></a>`Microsecond` |  | Whole microseconds (`1000` ns). |
| <a name="con-nanosecond"></a>`Nanosecond` |  | Single nanoseconds (`1` ns). |

### <a name="type-rounding_mode"></a>`rounding_mode`

```sml
datatype rounding_mode =
    Trunc
  | Floor
  | Ceil
  | HalfEven
  | HalfExpand
```

Rounding tie-breaking strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-trunc"></a>`Trunc` |  | Truncate toward zero (equivalent to [`Floor`](#con-floor) on non-negative times). |
| <a name="con-floor"></a>`Floor` |  | Round down toward `00:00:00`. |
| <a name="con-ceil"></a>`Ceil` |  | Round up toward the next unit, carrying `dayCarry = 1` past `23:59:59.999999999`. |
| <a name="con-halfeven"></a>`HalfEven` |  | Round to nearest unit, breaking exact halfway ties to an even unit count. |
| <a name="con-halfexpand"></a>`HalfExpand` |  | Round to nearest unit, breaking exact halfway ties upward away from zero. |

### <a name="type-hms_nano"></a>`hms_nano`

```sml
type hms_nano = {hour : int, minute : int, second : int, nanosecond : int}
```

Decomposed civil time fields ([`hour`](#val-hour) in `0..23`, [`minute`](#val-minute) in `0..59`, [`second`](#val-second) in `0..59`, [`nanosecond`](#val-nanosecond) in `0..999999999`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hms_nano.hour"></a>`hour` | `int` |  |
| <a name="fld-hms_nano.minute"></a>`minute` | `int` |  |
| <a name="fld-hms_nano.second"></a>`second` | `int` |  |
| <a name="fld-hms_nano.nanosecond"></a>`nanosecond` | `int` |  |

### <a name="val-nanospersecond"></a>`nanosPerSecond`

```sml
val nanosPerSecond : int
```

Number of nanoseconds in one second (`1000000000`).

### <a name="val-nanosperminute"></a>`nanosPerMinute`

```sml
val nanosPerMinute : int
```

Number of nanoseconds in one minute (`60000000000`).

### <a name="val-nanosperhour"></a>`nanosPerHour`

```sml
val nanosPerHour : int
```

Number of nanoseconds in one hour (`3600000000000`).

### <a name="val-nanosperday"></a>`nanosPerDay`

```sml
val nanosPerDay : int
```

Number of nanoseconds in one civil day (`86400000000000`).

### <a name="val-midnight"></a>`midnight`

```sml
val midnight : t
```

Midnight `00:00:00.000000000`.

**Example** `toNanos midnight = 0`

### <a name="val-noon"></a>`noon`

```sml
val noon : t
```

Solar noon `12:00:00.000000000`.

**Example** `hour noon = 12`

### <a name="val-maxtime"></a>`maxTime`

```sml
val maxTime : t
```

Latest representable civil time `23:59:59.999999999`.

### <a name="val-fromnanos"></a>`fromNanos`

```sml
val fromNanos : int -> t
```

`fromNanos n` constructs a time of day from nanoseconds since midnight in `[0, nanosPerDay)`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `n` is negative or `>= nanosPerDay`.

### <a name="val-fromnanosopt"></a>`fromNanosOpt`

```sml
val fromNanosOpt : int -> t option
```

`fromNanosOpt n` returns `SOME t` if `n` is in `[0, nanosPerDay)`, or `NONE`.

### <a name="val-tonanos"></a>`toNanos`

```sml
val toNanos : t -> int
```

`toNanos t` returns the nanosecond offset of `t` since midnight.

### <a name="val-fromseconds"></a>`fromSeconds`

```sml
val fromSeconds : int -> t
```

`fromSeconds s` constructs a time of day from whole seconds since midnight in `[0, 86400)`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `s` is outside `0..86399`.

### <a name="val-fromhms"></a>`fromHms`

```sml
val fromHms : {hour : int, minute : int, second : int} -> t
```

`fromHms {hour, minute, second}` constructs a time of day with zero sub-second nanoseconds.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if any field is out of range.

**Example** `fromHms {hour = 12, minute = 0, second = 0} = noon`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromhms.hour"></a>`hour` | `int` |  |
| <a name="fld-fromhms.minute"></a>`minute` | `int` |  |
| <a name="fld-fromhms.second"></a>`second` | `int` |  |

### <a name="val-fromhmsnano"></a>`fromHmsNano`

```sml
val fromHmsNano : hms_nano -> t
```

`fromHmsNano hms` constructs a validated time of day from `hms`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if any field is out of range.

### <a name="val-fromhmsnanoopt"></a>`fromHmsNanoOpt`

```sml
val fromHmsNanoOpt : hms_nano -> t option
```

`fromHmsNanoOpt hms` returns `SOME t` if all fields of `hms` are valid, or `NONE`.

**Example** `fromHmsNanoOpt {hour = 24, minute = 0, second = 0, nanosecond = 0} = NONE`

### <a name="val-tohmsnano"></a>`toHmsNano`

```sml
val toHmsNano : t -> hms_nano
```

`toHmsNano t` decomposes `t` into `{hour, minute, second, nanosecond}`.

### <a name="val-hour"></a>`hour`

```sml
val hour : t -> int
```

`hour t` returns the hour component in `0..23`.

### <a name="val-minute"></a>`minute`

```sml
val minute : t -> int
```

`minute t` returns the minute component in `0..59`.

### <a name="val-second"></a>`second`

```sml
val second : t -> int
```

`second t` returns the second component in `0..59`.

### <a name="val-millisecond"></a>`millisecond`

```sml
val millisecond : t -> int
```

`millisecond t` returns the whole sub-second milliseconds in `0..999`.

### <a name="val-microsecond"></a>`microsecond`

```sml
val microsecond : t -> int
```

`microsecond t` returns the whole sub-second microseconds in `0..999999`.

### <a name="val-nanosecond"></a>`nanosecond`

```sml
val nanosecond : t -> int
```

`nanosecond t` returns the sub-second nanoseconds in `0..999999999`.

### <a name="val-addnanoswrap"></a>`addNanosWrap`

```sml
val addNanosWrap : t * IntInf.int -> {time : t, dayCarry : int}
```

`addNanosWrap (t, delta)` adds signed `delta` nanoseconds to `t`, wrapping modulo [`nanosPerDay`](#val-nanosperday).

Returns `{time, dayCarry}` using floored division so `0 <= toNanos time < nanosPerDay`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `dayCarry` overflows `int`.

**Example** `addNanosWrap (midnight, IntInf.fromInt ~1) = {time = maxTime, dayCarry = ~1}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addnanoswrap.time"></a>`time` | `t` |  |
| <a name="fld-addnanoswrap.daycarry"></a>`dayCarry` | `int` |  |

### <a name="val-diffnanos"></a>`diffNanos`

```sml
val diffNanos : t * t -> int
```

`diffNanos (t1, t2)` returns the signed nanosecond difference `toNanos t2 - toNanos t1`.

### <a name="val-truncate"></a>`truncate`

```sml
val truncate : unit_grain -> t -> t
```

`truncate g t` truncates `t` downward to the boundary of unit grain `g`.

### <a name="val-round"></a>`round`

```sml
val round : unit_grain * rounding_mode -> t -> {time : t, dayCarry : int}
```

`round (g, m) t` rounds `t` to unit grain `g` under rounding mode `m`, returning `{time, dayCarry}`.

**Example** `round (Hour, HalfEven) (fromHms {hour = 23, minute = 30, second = 0}) = {time = midnight, dayCarry = 1}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-round.time"></a>`time` | `t` |  |
| <a name="fld-round.daycarry"></a>`dayCarry` | `int` |  |

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` orders two times of day chronologically within a day.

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

---

<sub>Generated by runedoc from lib/calendar/time\_of\_day\_sig.sml; do not edit.</sub>
