# signature UDUNITS

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **UDUNITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/units/udunits\_sig.sml](../../../../lib/units/udunits_sig.sml) |

## Synopsis

```sml
signature UDUNITS
structure Udunits :> UDUNITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Udunits`](../str/Udunits.md) | Unidata UDUNITS-2 and CF-Conventions unit parser, formatter, and epoch time-axis codec bridged directly to `lib/calendar`. | [lib/units/udunits.sml](../../../../lib/units/udunits.sml) |

Unidata UDUNITS-2 and CF-Conventions unit parser, formatter, and epoch
time-axis codec bridged directly to `lib/calendar`.

Supports UDUNITS-2 logarithmic units (`lg(re 1 mW)`) and CF-1.11
reference-epoch time axes (`"seconds since ..."`, `"days since ..."`) across
all seven CF calendars.

## Interface

<pre>
signature UDUNITS =
sig
  datatype <a href="#type-cf_calendar">cf_calendar</a> =
      <a href="#con-cfstandard">CfStandard</a>
    | <a href="#con-cfgregorian">CfGregorian</a>
    | <a href="#con-cfprolepticgregorian">CfProlepticGregorian</a>
    | <a href="#con-cfjulian">CfJulian</a>
    | <a href="#con-cfnoleap">CfNoLeap</a>
    | <a href="#con-cfallleap">CfAllLeap</a>
    | <a href="#con-cf360day">Cf360Day</a>
  type <a href="#type-time_ref">time_ref</a> = {
    <a href="#fld-time_ref.unit">unit</a> : Unit.t,
    <a href="#fld-time_ref.origin">origin</a> : DateTime.instant,
    <a href="#fld-time_ref.calendar">calendar</a> : cf_calendar
  }
  datatype <a href="#type-parsed">parsed</a> =
      <a href="#con-udunit">UdUnit</a> of Unit.t
    | <a href="#con-udtimeref">UdTimeRef</a> of time_ref
  val <a href="#val-udunitsversion">udunitsVersion</a> : string
  val <a href="#val-parse">parse</a> : string -&gt; parsed
  val <a href="#val-parsewith">parseWith</a> : {<a href="#fld-parsewith.limits">limits</a> : UnitLimits.t, <a href="#fld-parsewith.calendar">calendar</a> : cf_calendar} -&gt; string -&gt; parsed
  val <a href="#val-parseunit">parseUnit</a> : string -&gt; Unit.t
  val <a href="#val-parsetimeref">parseTimeRef</a> : {<a href="#fld-parsetimeref.calendar">calendar</a> : cf_calendar} -&gt; string -&gt; time_ref
  val <a href="#val-format">format</a> : Unit.t -&gt; string
  val <a href="#val-formattimeref">formatTimeRef</a> : time_ref -&gt; string
  val <a href="#val-offsettoinstant">offsetToInstant</a> : time_ref * real -&gt; DateTime.instant
  val <a href="#val-instanttooffset">instantToOffset</a> : time_ref * DateTime.instant -&gt; real
  val <a href="#val-converttimeref">convertTimeRef</a> : {<a href="#fld-converttimeref.src">src</a> : time_ref, <a href="#fld-converttimeref.dst">dst</a> : time_ref, <a href="#fld-converttimeref.offset">offset</a> : real} -&gt; real
  val <a href="#val-iscompatible">isCompatible</a> : string * string -&gt; bool
  val <a href="#val-convert">convert</a> : {<a href="#fld-convert.value">value</a> : real, <a href="#fld-convert.fromspec">fromSpec</a> : string, <a href="#fld-convert.tospec">toSpec</a> : string} -&gt; real
  val <a href="#val-calendartostring">calendarToString</a> : cf_calendar -&gt; string
  val <a href="#val-calendarfromstring">calendarFromString</a> : string -&gt; cf_calendar option
end
</pre>

### <a name="type-cf_calendar"></a>`cf_calendar`

```sml
datatype cf_calendar =
    CfStandard
  | CfGregorian
  | CfProlepticGregorian
  | CfJulian
  | CfNoLeap
  | CfAllLeap
  | Cf360Day
```

CF-Conventions calendar variant attached to a reference-epoch time axis.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cfstandard"></a>`CfStandard` |  | Mixed Julian/Gregorian reform cutover (`1582-10-15`, CF default). |
| <a name="con-cfgregorian"></a>`CfGregorian` |  | Alias of [`CfStandard`](#con-cfstandard) per CF-1.11. |
| <a name="con-cfprolepticgregorian"></a>`CfProlepticGregorian` |  | Proleptic Gregorian calendar (`CalendarSystem.Gregorian`). |
| <a name="con-cfjulian"></a>`CfJulian` |  | Proleptic Julian calendar (`CalendarSystem.Julian`). |
| <a name="con-cfnoleap"></a>`CfNoLeap` |  | Fixed 365-day calendar without leap days (`365_day`). |
| <a name="con-cfallleap"></a>`CfAllLeap` |  | Fixed 366-day calendar where every year is a leap year (`366_day`). |
| <a name="con-cf360day"></a>`Cf360Day` |  | Idealized 12 x 30 = 360-day climate model calendar (`360_day`). |

### <a name="type-time_ref"></a>`time_ref`

```sml
type time_ref = {
  unit : Unit.t,
  origin : DateTime.instant,
  calendar : cf_calendar
}
```

Reference-epoch time unit such as `"days since 1970-01-01 00:00:00 UTC"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-time_ref.unit"></a>`unit` | `Unit.t` | Time step unit (e.g., `second`, `hour`, `day`). |
| <a name="fld-time_ref.origin"></a>`origin` | `DateTime.instant` | Resolved reference timestamp instant. |
| <a name="fld-time_ref.calendar"></a>`calendar` | `cf_calendar` | CF calendar model governing date arithmetic. |

### <a name="type-parsed"></a>`parsed`

```sml
datatype parsed =
    UdUnit of Unit.t
  | UdTimeRef of time_ref
```

Result of parsing a UDUNITS-2 specification string.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-udunit"></a>`UdUnit` | `Unit.t` | Ordinary linear, affine, or logarithmic UDUNITS-2 unit (incl. `lg(re 1 mW)`). |
| <a name="con-udtimeref"></a>`UdTimeRef` | `time_ref` | Epoch-referenced CF time unit (`"<time_unit> since <timestamp>"`). |

### <a name="val-udunitsversion"></a>`udunitsVersion`

```sml
val udunitsVersion : string
```

Supported UDUNITS-2 compatibility version (`"2.2.28"`).

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> parsed
```

`parse spec` parses any UDUNITS-2 unit or CF `"since"`/`"after"`/`"from"`/`"ref"`/`"@"` expression under [`UnitLimits.default`](../sig/UNIT_LIMITS.md#val-default).

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : {limits : UnitLimits.t, calendar : cf_calendar} -> string -> parsed
```

`parseWith {limits, calendar} spec` parses a UDUNITS-2 specification enforcing `limits` and default CF `calendar`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsewith.limits"></a>`limits` | `UnitLimits.t` |  |
| <a name="fld-parsewith.calendar"></a>`calendar` | `cf_calendar` |  |

### <a name="val-parseunit"></a>`parseUnit`

```sml
val parseUnit : string -> Unit.t
```

`parseUnit spec` parses a non-epoch UDUNITS-2 unit expression; raises [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) (`ParseError`) on epoch time refs.

### <a name="val-parsetimeref"></a>`parseTimeRef`

```sml
val parseTimeRef : {calendar : cf_calendar} -> string -> time_ref
```

`parseTimeRef {calendar} spec` parses a CF `"<unit> since <timestamp>"` time reference unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsetimeref.calendar"></a>`calendar` | `cf_calendar` |  |

### <a name="val-format"></a>`format`

```sml
val format : Unit.t -> string
```

`format u` formats `u` in canonical UDUNITS-2 syntax (e.g., `"m s-1"`, `"degC"`).

### <a name="val-formattimeref"></a>`formatTimeRef`

```sml
val formatTimeRef : time_ref -> string
```

`formatTimeRef tref` formats `tref` as `"<unit> since YYYY-MM-DD HH:MM:SS UTC"`.

### <a name="val-offsettoinstant"></a>`offsetToInstant`

```sml
val offsetToInstant : time_ref * real -> DateTime.instant
```

`offsetToInstant (tref, offset)` maps a numeric time-axis coordinate `offset` to a [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant).

### <a name="val-instanttooffset"></a>`instantToOffset`

```sml
val instantToOffset : time_ref * DateTime.instant -> real
```

`instantToOffset (tref, inst)` maps a [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) to its numeric coordinate on `tref`.

### <a name="val-converttimeref"></a>`convertTimeRef`

```sml
val convertTimeRef : {src : time_ref, dst : time_ref, offset : real} -> real
```

`convertTimeRef {src, dst, offset}` converts a numeric coordinate from epoch `src` to epoch `dst`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-converttimeref.src"></a>`src` | `time_ref` |  |
| <a name="fld-converttimeref.dst"></a>`dst` | `time_ref` |  |
| <a name="fld-converttimeref.offset"></a>`offset` | `real` |  |

### <a name="val-iscompatible"></a>`isCompatible`

```sml
val isCompatible : string * string -> bool
```

`isCompatible (specA, specB)` tests UDUNITS-2 convertibility between two unit strings (ignoring ISO kinds).

### <a name="val-convert"></a>`convert`

```sml
val convert : {value : real, fromSpec : string, toSpec : string} -> real
```

`convert {value, fromSpec, toSpec}` converts `value` between two compatible UDUNITS-2 strings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convert.value"></a>`value` | `real` |  |
| <a name="fld-convert.fromspec"></a>`fromSpec` | `string` |  |
| <a name="fld-convert.tospec"></a>`toSpec` | `string` |  |

### <a name="val-calendartostring"></a>`calendarToString`

```sml
val calendarToString : cf_calendar -> string
```

`calendarToString c` returns the official CF-Conventions calendar attribute name (e.g., `"proleptic_gregorian"`, `"360_day"`).

### <a name="val-calendarfromstring"></a>`calendarFromString`

```sml
val calendarFromString : string -> cf_calendar option
```

`calendarFromString s` parses an official CF-Conventions calendar attribute string.

---

<sub>Generated by runedoc from lib/units/udunits\_sig.sml; do not edit.</sub>
