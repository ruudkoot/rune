# signature CALENDAR_FORMAT

[Dates, times, and calendars](../README.md) &rsaquo; Time and finance &rsaquo; **CALENDAR_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/calendar/calendar\_format\_sig.sml](../../../../lib/calendar/calendar_format_sig.sml) |

## Synopsis

```sml
signature CALENDAR_FORMAT
structure CalendarFormat :> CALENDAR_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CalendarFormat`](../str/CalendarFormat.md) |  | [lib/calendar/calendar\_format.sml](../../../../lib/calendar/calendar_format.sml) |

Unified Unicode UTS \#35 CLDR / JSR-310 and Unix strftime custom format
compiler, multi-calendar pretty-printer and parser, and fast-path ISO 8601,
RFC 3339, and RFC 9557 IXDTF codecs.

## Contents

[Fast-Path Standards Codecs (ISO 8601, RFC 3339, RFC 9557 IXDTF)](#fast-path-standards-codecs-iso-8601-rfc-3339-rfc-9557-ixdtf) &middot;
[RFC 9110 HTTP-Date Codecs](#rfc-9110-http-date-codecs)

## Interface

<pre>
signature CALENDAR_FORMAT =
sig
  type <a href="#type-locale">locale</a> = {
    <a href="#fld-locale.tag">tag</a> : string,
    <a href="#fld-locale.weekdayswide">weekdaysWide</a> : string vector,
    <a href="#fld-locale.weekdaysabbr">weekdaysAbbr</a> : string vector,
    <a href="#fld-locale.weekdaysnarrow">weekdaysNarrow</a> : string vector,
    <a href="#fld-locale.monthswide">monthsWide</a> : CalendarSystem.system -&gt; string vector,
    <a href="#fld-locale.monthsabbr">monthsAbbr</a> : CalendarSystem.system -&gt; string vector,
    <a href="#fld-locale.quarterswide">quartersWide</a> : string vector,
    <a href="#fld-locale.quartersabbr">quartersAbbr</a> : string vector,
    <a href="#fld-locale.eraname">eraName</a> : CalendarSystem.system * int -&gt; string,
    <a href="#fld-locale.leapmonthprefix">leapMonthPrefix</a> : string,
    <a href="#fld-locale.ampm">amPm</a> : string * string
  }
  type <a href="#type-pattern">pattern</a>
  type <a href="#type-rfc9557_value">rfc9557_value</a> = {
    <a href="#fld-rfc9557_value.zoned">zoned</a> : TimeZone.zoned,
    <a href="#fld-rfc9557_value.calendar">calendar</a> : CalendarSystem.system option
  }
  val <a href="#val-isolocale">isoLocale</a> : locale
  val <a href="#val-enuslocale">enUsLocale</a> : locale
  val <a href="#val-compilecldr">compileCldr</a> : string -&gt; pattern
  val <a href="#val-compilestrftime">compileStrftime</a> : string -&gt; pattern
  val <a href="#val-formatcivildate">formatCivilDate</a> : locale * pattern -&gt; CivilDate.t -&gt; string
  val <a href="#val-formatcaldate">formatCalDate</a> : locale * pattern -&gt; CalendarSystem.cal_date -&gt; string
  val <a href="#val-formatbucket">formatBucket</a> : locale * pattern -&gt; CalendarSystem.bucket -&gt; string
  val <a href="#val-formattimeofday">formatTimeOfDay</a> : locale * pattern -&gt; TimeOfDay.t -&gt; string
  val <a href="#val-formatplaindatetime">formatPlainDateTime</a> : locale * pattern -&gt; DateTime.plain -&gt; string
  val <a href="#val-formatinstant">formatInstant</a> : locale * pattern -&gt; DateTime.instant -&gt; string
  val <a href="#val-formatzoned">formatZoned</a> : locale * pattern -&gt; TimeZone.zoned -&gt; string
  val <a href="#val-parsecivildate">parseCivilDate</a> : locale * pattern -&gt; string -&gt; CivilDate.t
  val <a href="#val-parsetimeofday">parseTimeOfDay</a> : locale * pattern * DateTime.leap_second_mode -&gt; string -&gt; TimeOfDay.t
  val <a href="#val-parseplaindatetime">parsePlainDateTime</a> : locale * pattern * DateTime.leap_second_mode -&gt; string -&gt; DateTime.plain
  val <a href="#val-parsezoned">parseZoned</a> : {
    <a href="#fld-parsezoned.locale">locale</a> : locale,
    <a href="#fld-parsezoned.pattern">pattern</a> : pattern,
    <a href="#fld-parsezoned.cache">cache</a> : TimeZone.tz_cache,
    <a href="#fld-parsezoned.leapmode">leapMode</a> : DateTime.leap_second_mode,
    <a href="#fld-parsezoned.leaptable">leapTable</a> : DateTime.leap_table,
    <a href="#fld-parsezoned.disambiguation">disambiguation</a> : TimeZone.disambiguation
  } -&gt; string -&gt; TimeZone.zoned
  val <a href="#val-toisodate">toIsoDate</a> : CivilDate.t -&gt; string
  val <a href="#val-fromisodate">fromIsoDate</a> : string -&gt; CivilDate.t
  val <a href="#val-toisotime">toIsoTime</a> : TimeOfDay.t -&gt; string
  val <a href="#val-fromisotime">fromIsoTime</a> : DateTime.leap_second_mode -&gt; string -&gt; TimeOfDay.t
  val <a href="#val-toisoplain">toIsoPlain</a> : DateTime.plain -&gt; string
  val <a href="#val-fromisoplain">fromIsoPlain</a> : DateTime.leap_second_mode -&gt; string -&gt; DateTime.plain
  val <a href="#val-torfc3339utc">toRfc3339Utc</a> : DateTime.instant -&gt; string
  val <a href="#val-torfc3339zoned">toRfc3339Zoned</a> : TimeZone.zoned -&gt; string
  val <a href="#val-fromrfc3339">fromRfc3339</a> : {<a href="#fld-fromrfc3339.leapmode">leapMode</a> : DateTime.leap_second_mode, <a href="#fld-fromrfc3339.leaptable">leapTable</a> : DateTime.leap_table} -&gt; string -&gt; DateTime.instant
  val <a href="#val-torfc9557">toRfc9557</a> : {<a href="#fld-torfc9557.zoned">zoned</a> : TimeZone.zoned, <a href="#fld-torfc9557.calendar">calendar</a> : CalendarSystem.system option} -&gt; string
  val <a href="#val-fromrfc9557">fromRfc9557</a> : {
    <a href="#fld-fromrfc9557.cache">cache</a> : TimeZone.tz_cache,
    <a href="#fld-fromrfc9557.leapmode">leapMode</a> : DateTime.leap_second_mode,
    <a href="#fld-fromrfc9557.leaptable">leapTable</a> : DateTime.leap_table,
    <a href="#fld-fromrfc9557.offsetconflict">offsetConflict</a> : TimeZone.offset_conflict,
    <a href="#fld-fromrfc9557.disambiguation">disambiguation</a> : TimeZone.disambiguation
  } -&gt; string -&gt; rfc9557_value
  val <a href="#val-durationtoiso8601">durationToIso8601</a> : DateTime.duration -&gt; string
  val <a href="#val-durationfromiso8601">durationFromIso8601</a> : string -&gt; DateTime.duration
  val <a href="#val-periodtoiso8601">periodToIso8601</a> : CivilDate.period -&gt; string
  val <a href="#val-periodfromiso8601">periodFromIso8601</a> : string -&gt; CivilDate.period
  val <a href="#val-tohttpdate">toHttpDate</a> : DateTime.instant -&gt; string
  val <a href="#val-fromhttpdate">fromHttpDate</a> : string -&gt; DateTime.instant option
end
</pre>

### <a name="type-locale"></a>`locale`

```sml
type locale = {
  tag : string,
  weekdaysWide : string vector,
  weekdaysAbbr : string vector,
  weekdaysNarrow : string vector,
  monthsWide : CalendarSystem.system -> string vector,
  monthsAbbr : CalendarSystem.system -> string vector,
  quartersWide : string vector,
  quartersAbbr : string vector,
  eraName : CalendarSystem.system * int -> string,
  leapMonthPrefix : string,
  amPm : string * string
}
```

Extensible locale table for weekday, month, quarter, era, and AM/PM names.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-locale.tag"></a>`tag` | `string` |  |
| <a name="fld-locale.weekdayswide"></a>`weekdaysWide` | `string vector` | 7 entries ordered `Mon..Sun`. |
| <a name="fld-locale.weekdaysabbr"></a>`weekdaysAbbr` | `string vector` | 7 abbreviated weekday entries ordered `Mon..Sun`. |
| <a name="fld-locale.weekdaysnarrow"></a>`weekdaysNarrow` | `string vector` | 7 narrow weekday entries ordered `Mon..Sun`. |
| <a name="fld-locale.monthswide"></a>`monthsWide` | `CalendarSystem.system -> string vector` | Full month names for a calendar system. |
| <a name="fld-locale.monthsabbr"></a>`monthsAbbr` | `CalendarSystem.system -> string vector` | Abbreviated month names for a calendar system. |
| <a name="fld-locale.quarterswide"></a>`quartersWide` | `string vector` | 4 full quarter names `Q1..Q4`. |
| <a name="fld-locale.quartersabbr"></a>`quartersAbbr` | `string vector` | 4 abbreviated quarter names `Q1..Q4`. |
| <a name="fld-locale.eraname"></a>`eraName` | `CalendarSystem.system * int -> string` | Localized era label for `(system, era)`. |
| <a name="fld-locale.leapmonthprefix"></a>`leapMonthPrefix` | `string` | Prefix for intercalary leap months (for example `"Leap "`). |
| <a name="fld-locale.ampm"></a>`amPm` | `string * string` | Morning and afternoon markers `(am, pm)`. |

### <a name="type-pattern"></a>`pattern`

```sml
type pattern
```

Compiled reusable format pattern AST.

### <a name="type-rfc9557_value"></a>`rfc9557_value`

```sml
type rfc9557_value = {
  zoned : TimeZone.zoned,
  calendar : CalendarSystem.system option
}
```

RFC 9557 IXDTF decoded payload preserving optional calendar annotation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rfc9557_value.zoned"></a>`zoned` | `TimeZone.zoned` |  |
| <a name="fld-rfc9557_value.calendar"></a>`calendar` | `CalendarSystem.system option` |  |

### <a name="val-isolocale"></a>`isoLocale`

```sml
val isoLocale : locale
```

Built-in ISO neutral locale table.

### <a name="val-enuslocale"></a>`enUsLocale`

```sml
val enUsLocale : locale
```

Built-in US English (`en-US`) locale table with multi-calendar month and era names.

### <a name="val-compilecldr"></a>`compileCldr`

```sml
val compileCldr : string -> pattern
```

`compileCldr pat` compiles a Unicode UTS \#35 CLDR / JSR-310 date-time format string.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on unterminated quotes, unknown pattern letters, or excessive length.

### <a name="val-compilestrftime"></a>`compileStrftime`

```sml
val compileStrftime : string -> pattern
```

`compileStrftime pat` compiles a Unix `strftime` format string into a reusable [`pattern`](#type-pattern).

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on dangling `%`, unsupported directives, or excessive length.

### <a name="val-formatcivildate"></a>`formatCivilDate`

```sml
val formatCivilDate : locale * pattern -> CivilDate.t -> string
```

`formatCivilDate (loc, pat) d` formats proleptic Gregorian date `d` using `(loc, pat)`.

### <a name="val-formatcaldate"></a>`formatCalDate`

```sml
val formatCalDate : locale * pattern -> CalendarSystem.cal_date -> string
```

`formatCalDate (loc, pat) cd` formats multi-calendar date `cd` using `(loc, pat)`.

### <a name="val-formatbucket"></a>`formatBucket`

```sml
val formatBucket : locale * pattern -> CalendarSystem.bucket -> string
```

`formatBucket (loc, pat) b` formats chronological pivot bucket `b` using `(loc, pat)`.

### <a name="val-formattimeofday"></a>`formatTimeOfDay`

```sml
val formatTimeOfDay : locale * pattern -> TimeOfDay.t -> string
```

`formatTimeOfDay (loc, pat) t` formats civil wall-clock time `t` using `(loc, pat)`.

### <a name="val-formatplaindatetime"></a>`formatPlainDateTime`

```sml
val formatPlainDateTime : locale * pattern -> DateTime.plain -> string
```

`formatPlainDateTime (loc, pat) p` formats unzoned plain date-time `p` using `(loc, pat)`.

### <a name="val-formatinstant"></a>`formatInstant`

```sml
val formatInstant : locale * pattern -> DateTime.instant -> string
```

`formatInstant (loc, pat) inst` formats UTC instant `inst` (at `+00:00` / `UTC`) using `(loc, pat)`.

### <a name="val-formatzoned"></a>`formatZoned`

```sml
val formatZoned : locale * pattern -> TimeZone.zoned -> string
```

`formatZoned (loc, pat) z` formats timezone-aware `z` using `(loc, pat)`.

### <a name="val-parsecivildate"></a>`parseCivilDate`

```sml
val parseCivilDate : locale * pattern -> string -> CivilDate.t
```

`parseCivilDate (loc, pat) text` parses a civil date matching `(loc, pat)`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `text` does not match `pat` or yields an invalid date.

### <a name="val-parsetimeofday"></a>`parseTimeOfDay`

```sml
val parseTimeOfDay : locale * pattern * DateTime.leap_second_mode -> string -> TimeOfDay.t
```

`parseTimeOfDay (loc, pat, leapMode) text` parses a wall-clock time matching `pat` under `leapMode`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on mismatch, invalid time, or rejected `:60`.

### <a name="val-parseplaindatetime"></a>`parsePlainDateTime`

```sml
val parsePlainDateTime : locale * pattern * DateTime.leap_second_mode -> string -> DateTime.plain
```

`parsePlainDateTime (loc, pat, leapMode) text` parses an unzoned plain date-time matching `pat`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on mismatch or invalid fields.

### <a name="val-parsezoned"></a>`parseZoned`

```sml
val parseZoned : {
  locale : locale,
  pattern : pattern,
  cache : TimeZone.tz_cache,
  leapMode : DateTime.leap_second_mode,
  leapTable : DateTime.leap_table,
  disambiguation : TimeZone.disambiguation
} -> string -> TimeZone.zoned
```

`parseZoned cfg text` parses a timezone-aware date-time according to `cfg`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) or [`TimeZone.TimeZoneError`](../sig/TIME_ZONE.md#exn-timezoneerror) on parse, leap-second, or zone errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsezoned.locale"></a>`locale` | `locale` |  |
| <a name="fld-parsezoned.pattern"></a>`pattern` | `pattern` |  |
| <a name="fld-parsezoned.cache"></a>`cache` | `TimeZone.tz_cache` |  |
| <a name="fld-parsezoned.leapmode"></a>`leapMode` | `DateTime.leap_second_mode` |  |
| <a name="fld-parsezoned.leaptable"></a>`leapTable` | `DateTime.leap_table` |  |
| <a name="fld-parsezoned.disambiguation"></a>`disambiguation` | `TimeZone.disambiguation` |  |

## Fast-Path Standards Codecs (ISO 8601, RFC 3339, RFC 9557 IXDTF)

### <a name="val-toisodate"></a>`toIsoDate`

```sml
val toIsoDate : CivilDate.t -> string
```

`toIsoDate d` formats `d` as ISO 8601 `YYYY-MM-DD` (with signed extended years outside `0000..9999`).

**Example** `toIsoDate CivilDate.unixEpoch = "1970-01-01"`

### <a name="val-fromisodate"></a>`fromIsoDate`

```sml
val fromIsoDate : string -> CivilDate.t
```

`fromIsoDate text` parses an ISO 8601 calendar date string.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on invalid syntax or date.

**Example** `fromIsoDate "2026-12-08" = CivilDate.fromYmd {year = 2026, month = 12, day = 8}`

### <a name="val-toisotime"></a>`toIsoTime`

```sml
val toIsoTime : TimeOfDay.t -> string
```

`toIsoTime t` formats `t` as ISO 8601 `HH:MM:SS` with minimal fractional seconds when non-zero.

### <a name="val-fromisotime"></a>`fromIsoTime`

```sml
val fromIsoTime : DateTime.leap_second_mode -> string -> TimeOfDay.t
```

`fromIsoTime mode text` parses an ISO 8601 time-of-day string under leap-second policy `mode`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on invalid syntax or rejected `:60`.

### <a name="val-toisoplain"></a>`toIsoPlain`

```sml
val toIsoPlain : DateTime.plain -> string
```

`toIsoPlain p` formats `p` as ISO 8601 `YYYY-MM-DDTHH:MM:SS[.fff]`.

### <a name="val-fromisoplain"></a>`fromIsoPlain`

```sml
val fromIsoPlain : DateTime.leap_second_mode -> string -> DateTime.plain
```

`fromIsoPlain mode text` parses an ISO 8601 unzoned date-time string under `mode`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on invalid syntax or date/time.

### <a name="val-torfc3339utc"></a>`toRfc3339Utc`

```sml
val toRfc3339Utc : DateTime.instant -> string
```

`toRfc3339Utc inst` formats UTC instant `inst` as RFC 3339 ending in `Z`.

### <a name="val-torfc3339zoned"></a>`toRfc3339Zoned`

```sml
val toRfc3339Zoned : TimeZone.zoned -> string
```

`toRfc3339Zoned z` formats `z` as RFC 3339 with its numeric `+/-HH:MM` offset.

### <a name="val-fromrfc3339"></a>`fromRfc3339`

```sml
val fromRfc3339 : {leapMode : DateTime.leap_second_mode, leapTable : DateTime.leap_table} -> string -> DateTime.instant
```

`fromRfc3339 {leapMode, leapTable} text` parses an RFC 3339 timestamp with `Z` or numeric offset.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on invalid syntax or rejected `:60`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrfc3339.leapmode"></a>`leapMode` | `DateTime.leap_second_mode` |  |
| <a name="fld-fromrfc3339.leaptable"></a>`leapTable` | `DateTime.leap_table` |  |

### <a name="val-torfc9557"></a>`toRfc9557`

```sml
val toRfc9557 : {zoned : TimeZone.zoned, calendar : CalendarSystem.system option} -> string
```

`toRfc9557 {zoned, calendar}` formats an RFC 9557 IXDTF string with zone and optional `[u-ca=...]` suffix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-torfc9557.zoned"></a>`zoned` | `TimeZone.zoned` |  |
| <a name="fld-torfc9557.calendar"></a>`calendar` | `CalendarSystem.system option` |  |

### <a name="val-fromrfc9557"></a>`fromRfc9557`

```sml
val fromRfc9557 : {
  cache : TimeZone.tz_cache,
  leapMode : DateTime.leap_second_mode,
  leapTable : DateTime.leap_table,
  offsetConflict : TimeZone.offset_conflict,
  disambiguation : TimeZone.disambiguation
} -> string -> rfc9557_value
```

`fromRfc9557 cfg text` parses an RFC 9557 IXDTF timestamp, resolving zone and calendar annotations per `cfg`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) or [`TimeZone.TimeZoneError`](../sig/TIME_ZONE.md#exn-timezoneerror) on invalid syntax, conflict, or unknown annotations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrfc9557.cache"></a>`cache` | `TimeZone.tz_cache` |  |
| <a name="fld-fromrfc9557.leapmode"></a>`leapMode` | `DateTime.leap_second_mode` |  |
| <a name="fld-fromrfc9557.leaptable"></a>`leapTable` | `DateTime.leap_table` |  |
| <a name="fld-fromrfc9557.offsetconflict"></a>`offsetConflict` | `TimeZone.offset_conflict` |  |
| <a name="fld-fromrfc9557.disambiguation"></a>`disambiguation` | `TimeZone.disambiguation` |  |

### <a name="val-durationtoiso8601"></a>`durationToIso8601`

```sml
val durationToIso8601 : DateTime.duration -> string
```

`durationToIso8601 dur` formats exact civil duration `dur` in ISO 8601 `P_DT_H_M_S` form.

### <a name="val-durationfromiso8601"></a>`durationFromIso8601`

```sml
val durationFromIso8601 : string -> DateTime.duration
```

`durationFromIso8601 text` parses an ISO 8601 day/time duration string.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on invalid syntax or calendar year/month designators.

### <a name="val-periodtoiso8601"></a>`periodToIso8601`

```sml
val periodToIso8601 : CivilDate.period -> string
```

`periodToIso8601 per` formats calendar period `per` in ISO 8601 `P_Y_M_W_D` form.

### <a name="val-periodfromiso8601"></a>`periodFromIso8601`

```sml
val periodFromIso8601 : string -> CivilDate.period
```

`periodFromIso8601 text` parses an ISO 8601 calendar period string (`P_Y_M_W_D`).

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on invalid syntax or overflow.

## RFC 9110 HTTP-Date Codecs

### <a name="val-tohttpdate"></a>`toHttpDate`

```sml
val toHttpDate : DateTime.instant -> string
```

`toHttpDate inst` formats UTC instant `inst` as an RFC 9110 section 5.6.7 `IMF-fixdate` (e.g. `"Sun, 06 Nov 1994 08:49:37 GMT"`).

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the UTC year of `inst` is outside `0000..9999`.

**Example** `toHttpDate (DateTime.instantFromEpochSeconds (IntInf.fromInt 784111777, 0)) = "Sun, 06 Nov 1994 08:49:37 GMT"`

### <a name="val-fromhttpdate"></a>`fromHttpDate`

```sml
val fromHttpDate : string -> DateTime.instant option
```

`fromHttpDate text` parses an RFC 9110 section 5.6.7 HTTP-date (`IMF-fixdate`, obsolete RFC 850, or ANSI C `asctime()`), returning `NONE` if invalid.

**Example** `fromHttpDate "Sun, 06 Nov 1994 08:49:37 GMT" = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 784111777, 0))`

---

<sub>Generated by runedoc from lib/calendar/calendar\_format\_sig.sml; do not edit.</sub>
