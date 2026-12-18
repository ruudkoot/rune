# structure CalendarFormat

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **CalendarFormat**

|  |  |
| --- | --- |
| Signature | [`CALENDAR_FORMAT`](../sig/CALENDAR_FORMAT.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/calendar/calendar\_format.sml](../../../../lib/calendar/calendar_format.sml) |

## Synopsis

```sml
structure CalendarFormat :> CALENDAR_FORMAT
```

## Members

What each means is on [`CALENDAR_FORMAT`](../sig/CALENDAR_FORMAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`locale`](../sig/CALENDAR_FORMAT.md#type-locale) | `{amPm : string * string, eraName : CalendarSystem.system * int -> string, leapMonthPrefix : string, monthsAbbr : CalendarSystem.system -> string vector, monthsWide : CalendarSystem.system -> string vector, quartersAbbr : string vector, quartersWide : string vector, tag : string, weekdaysAbbr : string vector, weekdaysNarrow : string vector, weekdaysWide : string vector}` |
| type | [`pattern`](../sig/CALENDAR_FORMAT.md#type-pattern) | *a type of its own* |
| type | [`rfc9557_value`](../sig/CALENDAR_FORMAT.md#type-rfc9557_value) | `{calendar : CalendarSystem.system option, zoned : {info : {abbr : string, isDst : bool, offsetSec : int}, instant : DateTime.instant, localPlain : DateTime.plain, zone : TimeZone.t}}` |
| val | [`compileCldr`](../sig/CALENDAR_FORMAT.md#val-compilecldr) | `string -> pattern` |
| val | [`compileStrftime`](../sig/CALENDAR_FORMAT.md#val-compilestrftime) | `string -> pattern` |
| val | [`durationFromIso8601`](../sig/CALENDAR_FORMAT.md#val-durationfromiso8601) | `string -> DateTime.duration` |
| val | [`durationToIso8601`](../sig/CALENDAR_FORMAT.md#val-durationtoiso8601) | `DateTime.duration -> string` |
| val | [`enUsLocale`](../sig/CALENDAR_FORMAT.md#val-enuslocale) | `locale` |
| val | [`formatBucket`](../sig/CALENDAR_FORMAT.md#val-formatbucket) | `locale * pattern -> CalendarSystem.bucket -> string` |
| val | [`formatCalDate`](../sig/CALENDAR_FORMAT.md#val-formatcaldate) | `locale * pattern -> {day : int, era : int, isLeapMonth : bool, month : int, system : CalendarSystem.system, year : int} -> string` |
| val | [`formatCivilDate`](../sig/CALENDAR_FORMAT.md#val-formatcivildate) | `locale * pattern -> CivilDate.t -> string` |
| val | [`formatInstant`](../sig/CALENDAR_FORMAT.md#val-formatinstant) | `locale * pattern -> DateTime.instant -> string` |
| val | [`formatPlainDateTime`](../sig/CALENDAR_FORMAT.md#val-formatplaindatetime) | `locale * pattern -> DateTime.plain -> string` |
| val | [`formatTimeOfDay`](../sig/CALENDAR_FORMAT.md#val-formattimeofday) | `locale * pattern -> TimeOfDay.t -> string` |
| val | [`formatZoned`](../sig/CALENDAR_FORMAT.md#val-formatzoned) | `locale * pattern -> {info : {abbr : string, isDst : bool, offsetSec : int}, instant : DateTime.instant, localPlain : DateTime.plain, zone : TimeZone.t} -> string` |
| val | [`fromHttpDate`](../sig/CALENDAR_FORMAT.md#val-fromhttpdate) | `string -> DateTime.instant option` |
| val | [`fromIsoDate`](../sig/CALENDAR_FORMAT.md#val-fromisodate) | `string -> CivilDate.t` |
| val | [`fromIsoPlain`](../sig/CALENDAR_FORMAT.md#val-fromisoplain) | `DateTime.leap_second_mode -> string -> DateTime.plain` |
| val | [`fromIsoTime`](../sig/CALENDAR_FORMAT.md#val-fromisotime) | `DateTime.leap_second_mode -> string -> TimeOfDay.t` |
| val | [`fromRfc3339`](../sig/CALENDAR_FORMAT.md#val-fromrfc3339) | `{leapMode : DateTime.leap_second_mode, leapTable : DateTime.leap_table} -> string -> DateTime.instant` |
| val | [`fromRfc9557`](../sig/CALENDAR_FORMAT.md#val-fromrfc9557) | `{cache : TimeZone.tz_cache, disambiguation : TimeZone.disambiguation, leapMode : DateTime.leap_second_mode, leapTable : DateTime.leap_table, offsetConflict : TimeZone.offset_conflict} -> string -> rfc9557_value` |
| val | [`isoLocale`](../sig/CALENDAR_FORMAT.md#val-isolocale) | `locale` |
| val | [`parseCivilDate`](../sig/CALENDAR_FORMAT.md#val-parsecivildate) | `locale * pattern -> string -> CivilDate.t` |
| val | [`parsePlainDateTime`](../sig/CALENDAR_FORMAT.md#val-parseplaindatetime) | `locale * pattern * DateTime.leap_second_mode -> string -> DateTime.plain` |
| val | [`parseTimeOfDay`](../sig/CALENDAR_FORMAT.md#val-parsetimeofday) | `locale * pattern * DateTime.leap_second_mode -> string -> TimeOfDay.t` |
| val | [`parseZoned`](../sig/CALENDAR_FORMAT.md#val-parsezoned) | `{cache : TimeZone.tz_cache, disambiguation : TimeZone.disambiguation, leapMode : DateTime.leap_second_mode, leapTable : DateTime.leap_table, locale : locale, pattern : pattern} -> string -> {info : {abbr : string, isDst : bool, offsetSec : int}, instant : DateTime.instant, localPlain : DateTime.plain, zone : TimeZone.t}` |
| val | [`periodFromIso8601`](../sig/CALENDAR_FORMAT.md#val-periodfromiso8601) | `string -> {days : int, months : int, weeks : int, years : int}` |
| val | [`periodToIso8601`](../sig/CALENDAR_FORMAT.md#val-periodtoiso8601) | `{days : int, months : int, weeks : int, years : int} -> string` |
| val | [`toHttpDate`](../sig/CALENDAR_FORMAT.md#val-tohttpdate) | `DateTime.instant -> string` |
| val | [`toIsoDate`](../sig/CALENDAR_FORMAT.md#val-toisodate) | `CivilDate.t -> string` |
| val | [`toIsoPlain`](../sig/CALENDAR_FORMAT.md#val-toisoplain) | `DateTime.plain -> string` |
| val | [`toIsoTime`](../sig/CALENDAR_FORMAT.md#val-toisotime) | `TimeOfDay.t -> string` |
| val | [`toRfc3339Utc`](../sig/CALENDAR_FORMAT.md#val-torfc3339utc) | `DateTime.instant -> string` |
| val | [`toRfc3339Zoned`](../sig/CALENDAR_FORMAT.md#val-torfc3339zoned) | `{info : {abbr : string, isDst : bool, offsetSec : int}, instant : DateTime.instant, localPlain : DateTime.plain, zone : TimeZone.t} -> string` |
| val | [`toRfc9557`](../sig/CALENDAR_FORMAT.md#val-torfc9557) | `rfc9557_value -> string` |

---

<sub>Generated by runedoc from lib/calendar/calendar\_format.sml; do not edit.</sub>
