# signature TOML_DATE_TIME

[TOML](../README.md) &rsaquo; Data formats &rsaquo; **TOML_DATE_TIME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/toml/toml\_datetime\_sig.sml](../../../../lib/toml/toml_datetime_sig.sml) |

## Synopsis

```sml
signature TOML_DATE_TIME
structure TomlDateTime :> TOML_DATE_TIME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TomlDateTime`](../str/TomlDateTime.md) |  | [lib/toml/toml\_datetime.sml](../../../../lib/toml/toml_datetime.sml) |

TOML's four native temporal types bridged directly to `lib/calendar`:
Offset Date-Time, Local Date-Time, Local Date, and Local Time.

Supports proleptic Gregorian years `0000..9999`, full nanosecond precision
(9 fractional digits) with strict truncation (never rounding) of excess
digits per TOML 1.0/1.1, RFC 3339 `-00:00` unknown-local-offset distinction,
and version-gated TOML 1.1.0 optional seconds.

## Contents

[Constructors &amp; projections](#constructors--projections) &middot;
[Strict TOML 1.1.0 &amp; 1.0.0 parsing](#strict-toml-110--100-parsing) &middot;
[Canonical RFC 3339 / TOML formatting](#canonical-rfc-3339--toml-formatting) &middot;
[Equality &amp; total ordering](#equality--total-ordering)

## Interface

<pre>
signature TOML_DATE_TIME =
sig
  datatype <a href="#type-offset_style">offset_style</a> =
      <a href="#con-utcz">UtcZ</a>
    | <a href="#con-unknownlocal">UnknownLocal</a>
    | <a href="#con-fixedoffset">FixedOffset</a> of int
  type <a href="#type-offset_datetime">offset_datetime</a> = {
    <a href="#fld-offset_datetime.instant">instant</a> : DateTime.instant,
    <a href="#fld-offset_datetime.offset">offset</a> : offset_style
  }
  type <a href="#type-local_datetime">local_datetime</a> = DateTime.plain
  type <a href="#type-local_date">local_date</a> = CivilDate.t
  type <a href="#type-local_time">local_time</a> = TimeOfDay.t
  datatype <a href="#type-temporal">temporal</a> =
      <a href="#con-offsetdatetime">OffsetDateTime</a> of offset_datetime
    | <a href="#con-localdatetime">LocalDateTime</a> of local_datetime
    | <a href="#con-localdate">LocalDate</a> of local_date
    | <a href="#con-localtime">LocalTime</a> of local_time
  val <a href="#val-makeoffsetdatetime">makeOffsetDateTime</a> : {
    <a href="#fld-makeoffsetdatetime.date">date</a> : CivilDate.t,
    <a href="#fld-makeoffsetdatetime.time">time</a> : TimeOfDay.t,
    <a href="#fld-makeoffsetdatetime.offset">offset</a> : offset_style
  } -&gt; offset_datetime
  val <a href="#val-offsetminutes">offsetMinutes</a> : offset_style -&gt; int
  val <a href="#val-offsettolocalplain">offsetToLocalPlain</a> : offset_datetime -&gt; DateTime.plain
  val <a href="#val-parsetemporal">parseTemporal</a> : TomlConfig.version -&gt; string -&gt; temporal
  val <a href="#val-parseoffsetdatetime">parseOffsetDateTime</a> : TomlConfig.version -&gt; string -&gt; offset_datetime
  val <a href="#val-parselocaldatetime">parseLocalDateTime</a> : TomlConfig.version -&gt; string -&gt; local_datetime
  val <a href="#val-parselocaldate">parseLocalDate</a> : string -&gt; local_date
  val <a href="#val-parselocaltime">parseLocalTime</a> : TomlConfig.version -&gt; string -&gt; local_time
  val <a href="#val-formatoffsetdatetime">formatOffsetDateTime</a> : offset_datetime -&gt; string
  val <a href="#val-formatlocaldatetime">formatLocalDateTime</a> : local_datetime -&gt; string
  val <a href="#val-formatlocaldate">formatLocalDate</a> : local_date -&gt; string
  val <a href="#val-formatlocaltime">formatLocalTime</a> : local_time -&gt; string
  val <a href="#val-formattemporal">formatTemporal</a> : temporal -&gt; string
  val <a href="#val-equaloffset">equalOffset</a> : offset_datetime * offset_datetime -&gt; bool
  val <a href="#val-equalinstant">equalInstant</a> : offset_datetime * offset_datetime -&gt; bool
  val <a href="#val-comparetemporal">compareTemporal</a> : temporal * temporal -&gt; order
end
</pre>

### <a name="type-offset_style"></a>`offset_style`

```sml
datatype offset_style =
    UtcZ
  | UnknownLocal
  | FixedOffset of int
```

Timezone offset presentation on a TOML Offset Date-Time.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-utcz"></a>`UtcZ` |  | UTC written with `Z` (offset `0` minutes). |
| <a name="con-unknownlocal"></a>`UnknownLocal` |  | RFC 3339 `-00:00`: UTC instant with unknown local offset. |
| <a name="con-fixedoffset"></a>`FixedOffset` | `int` | Explicit signed east-of-UTC offset in minutes (`~1439..1439`). |

### <a name="type-offset_datetime"></a>`offset_datetime`

```sml
type offset_datetime = {
  instant : DateTime.instant,
  offset : offset_style
}
```

A TOML Offset Date-Time (RFC 3339 instant paired with its original offset).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-offset_datetime.instant"></a>`instant` | `DateTime.instant` |  |
| <a name="fld-offset_datetime.offset"></a>`offset` | `offset_style` |  |

### <a name="type-local_datetime"></a>`local_datetime`

```sml
type local_datetime = DateTime.plain
```

A TOML Local Date-Time (unzoned wall-clock date and time).

### <a name="type-local_date"></a>`local_date`

```sml
type local_date = CivilDate.t
```

A TOML Local Date (proleptic Gregorian civil date in `0000..9999`).

### <a name="type-local_time"></a>`local_time`

```sml
type local_time = TimeOfDay.t
```

A TOML Local Time (wall-clock time of day in `00:00:00..23:59:59.999999999`).

### <a name="type-temporal"></a>`temporal`

```sml
datatype temporal =
    OffsetDateTime of offset_datetime
  | LocalDateTime of local_datetime
  | LocalDate of local_date
  | LocalTime of local_time
```

Unified discriminated sum of all four TOML temporal values (pure `eqtype`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-offsetdatetime"></a>`OffsetDateTime` | `offset_datetime` |  |
| <a name="con-localdatetime"></a>`LocalDateTime` | `local_datetime` |  |
| <a name="con-localdate"></a>`LocalDate` | `local_date` |  |
| <a name="con-localtime"></a>`LocalTime` | `local_time` |  |

## Constructors &amp; projections

### <a name="val-makeoffsetdatetime"></a>`makeOffsetDateTime`

```sml
val makeOffsetDateTime : {
  date : CivilDate.t,
  time : TimeOfDay.t,
  offset : offset_style
} -> offset_datetime
```

`makeOffsetDateTime {date, time, offset}` constructs a validated
[`offset_datetime`](#type-offset_datetime) from wall-clock `date`, `time`, and `offset`.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`DateTimeError`) if `date` year is outside
`0000..9999` or [`FixedOffset`](#con-fixedoffset) minutes lie outside `~1439..1439`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeoffsetdatetime.date"></a>`date` | `CivilDate.t` |  |
| <a name="fld-makeoffsetdatetime.time"></a>`time` | `TimeOfDay.t` |  |
| <a name="fld-makeoffsetdatetime.offset"></a>`offset` | `offset_style` |  |

### <a name="val-offsetminutes"></a>`offsetMinutes`

```sml
val offsetMinutes : offset_style -> int
```

`offsetMinutes off` returns the signed east-of-UTC offset in minutes
(`0` for both [`UtcZ`](#con-utcz) and [`UnknownLocal`](#con-unknownlocal)).

**Example** `TomlDateTime.offsetMinutes (TomlDateTime.FixedOffset ~420) = ~420`

### <a name="val-offsettolocalplain"></a>`offsetToLocalPlain`

```sml
val offsetToLocalPlain : offset_datetime -> DateTime.plain
```

`offsetToLocalPlain dt` projects `dt` to its wall-clock civil date and time
at its recorded offset.

## Strict TOML 1.1.0 &amp; 1.0.0 parsing

### <a name="val-parsetemporal"></a>`parseTemporal`

```sml
val parseTemporal : TomlConfig.version -> string -> temporal
```

`parseTemporal ver s` parses any of the four TOML temporal literals under
specification version `ver` (allowing omitted seconds iff `ver = V1_1`).

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`DateTimeError` or `VersionError`) on invalid
syntax, invalid calendar date, leap second `:60`, or out-of-range fields.

**Example** `case TomlDateTime.parseTemporal TomlConfig.V1_1 "1979-05-27" of TomlDateTime.LocalDate d => CivilDate.toYmd d = {year = 1979, month = 5, day = 27} | _ => false`

### <a name="val-parseoffsetdatetime"></a>`parseOffsetDateTime`

```sml
val parseOffsetDateTime : TomlConfig.version -> string -> offset_datetime
```

`parseOffsetDateTime ver s` parses a TOML Offset Date-Time literal.

### <a name="val-parselocaldatetime"></a>`parseLocalDateTime`

```sml
val parseLocalDateTime : TomlConfig.version -> string -> local_datetime
```

`parseLocalDateTime ver s` parses a TOML Local Date-Time literal.

### <a name="val-parselocaldate"></a>`parseLocalDate`

```sml
val parseLocalDate : string -> local_date
```

`parseLocalDate s` parses a TOML Local Date (`YYYY-MM-DD`).

### <a name="val-parselocaltime"></a>`parseLocalTime`

```sml
val parseLocalTime : TomlConfig.version -> string -> local_time
```

`parseLocalTime ver s` parses a TOML Local Time (`HH:MM[:SS[.frac]]`).

## Canonical RFC 3339 / TOML formatting

### <a name="val-formatoffsetdatetime"></a>`formatOffsetDateTime`

```sml
val formatOffsetDateTime : offset_datetime -> string
```

`formatOffsetDateTime dt` formats `dt` in canonical RFC 3339 form.

Emits `YYYY-MM-DDTHH:MM:SS[.fff](Z|-00:00|+/-HH:MM)`, omitting trailing
fractional zeros while preserving precision up to nanoseconds.

### <a name="val-formatlocaldatetime"></a>`formatLocalDateTime`

```sml
val formatLocalDateTime : local_datetime -> string
```

`formatLocalDateTime dt` formats `dt` as `YYYY-MM-DDTHH:MM:SS[.fff]`.

### <a name="val-formatlocaldate"></a>`formatLocalDate`

```sml
val formatLocalDate : local_date -> string
```

`formatLocalDate d` formats `d` as `YYYY-MM-DD`.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`DateTimeError`) if year is outside `0000..9999`.

### <a name="val-formatlocaltime"></a>`formatLocalTime`

```sml
val formatLocalTime : local_time -> string
```

`formatLocalTime t` formats `t` as `HH:MM:SS[.fff]`.

### <a name="val-formattemporal"></a>`formatTemporal`

```sml
val formatTemporal : temporal -> string
```

`formatTemporal t` formats any of the four TOML temporal values.

## Equality &amp; total ordering

### <a name="val-equaloffset"></a>`equalOffset`

```sml
val equalOffset : offset_datetime * offset_datetime -> bool
```

`equalOffset (a, b)` tests exact equality of two [`offset_datetime`](#type-offset_datetime) values
(comparing both UTC instant and [`offset_style`](#type-offset_style)).

### <a name="val-equalinstant"></a>`equalInstant`

```sml
val equalInstant : offset_datetime * offset_datetime -> bool
```

`equalInstant (a, b)` is `true` iff `a` and `b` denote the same UTC instant
regardless of offset spelling (used by `toml-test` datetime comparison).

### <a name="val-comparetemporal"></a>`compareTemporal`

```sml
val compareTemporal : temporal * temporal -> order
```

`compareTemporal (a, b)` defines a strict total order across all four
TOML temporal types.

---

<sub>Generated by runedoc from lib/toml/toml\_datetime\_sig.sml; do not edit.</sub>
