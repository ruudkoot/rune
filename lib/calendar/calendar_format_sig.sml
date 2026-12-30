(* Unified Unicode UTS #35 CLDR / JSR-310 and Unix strftime custom format
   compiler, multi-calendar pretty-printer and parser, and fast-path ISO 8601,
   RFC 3339, and RFC 9557 IXDTF codecs.

   Area: Time and finance *)
signature CALENDAR_FORMAT =
sig
  (* Extensible locale table for weekday, month, quarter, era, and AM/PM names. *)
  type locale = {
    tag : string,
    weekdaysWide : string vector,    (* 7 entries ordered `Mon..Sun`. *)
    weekdaysAbbr : string vector,    (* 7 abbreviated weekday entries ordered `Mon..Sun`. *)
    weekdaysNarrow : string vector,  (* 7 narrow weekday entries ordered `Mon..Sun`. *)
    monthsWide : CalendarSystem.system -> string vector, (* Full month names for a calendar system. *)
    monthsAbbr : CalendarSystem.system -> string vector, (* Abbreviated month names for a calendar system. *)
    quartersWide : string vector,    (* 4 full quarter names `Q1..Q4`. *)
    quartersAbbr : string vector,    (* 4 abbreviated quarter names `Q1..Q4`. *)
    eraName : CalendarSystem.system * int -> string, (* Localized era label for `(system, era)`. *)
    leapMonthPrefix : string,        (* Prefix for intercalary leap months (for example `"Leap "`). *)
    amPm : string * string           (* Morning and afternoon markers `(am, pm)`. *)
  }

  (* Compiled reusable format pattern AST. *)
  type pattern

  (* RFC 9557 IXDTF decoded payload preserving optional calendar annotation. *)
  type rfc9557_value = {
    zoned : TimeZone.zoned,
    calendar : CalendarSystem.system option
  }

  (* Built-in ISO neutral locale table. *)
  val isoLocale : locale

  (* Built-in US English (`en-US`) locale table with multi-calendar month and era names. *)
  val enUsLocale : locale

  (* `compileCldr pat` compiles a Unicode UTS #35 CLDR / JSR-310 date-time format string.

     Raises: `CivilDate.CalendarError` on unterminated quotes, unknown pattern letters, or excessive length. *)
  val compileCldr : string -> pattern

  (* `compileStrftime pat` compiles a Unix `strftime` format string into a reusable `pattern`.

     Raises: `CivilDate.CalendarError` on dangling `%`, unsupported directives, or excessive length. *)
  val compileStrftime : string -> pattern

  (* `formatCivilDate (loc, pat) d` formats proleptic Gregorian date `d` using `(loc, pat)`. *)
  val formatCivilDate : locale * pattern -> CivilDate.t -> string

  (* `formatCalDate (loc, pat) cd` formats multi-calendar date `cd` using `(loc, pat)`. *)
  val formatCalDate : locale * pattern -> CalendarSystem.cal_date -> string

  (* `formatBucket (loc, pat) b` formats chronological pivot bucket `b` using `(loc, pat)`. *)
  val formatBucket : locale * pattern -> CalendarSystem.bucket -> string

  (* `formatTimeOfDay (loc, pat) t` formats civil wall-clock time `t` using `(loc, pat)`. *)
  val formatTimeOfDay : locale * pattern -> TimeOfDay.t -> string

  (* `formatPlainDateTime (loc, pat) p` formats unzoned plain date-time `p` using `(loc, pat)`. *)
  val formatPlainDateTime : locale * pattern -> DateTime.plain -> string

  (* `formatInstant (loc, pat) inst` formats UTC instant `inst` (at `+00:00` / `UTC`) using `(loc, pat)`. *)
  val formatInstant : locale * pattern -> DateTime.instant -> string

  (* `formatZoned (loc, pat) z` formats timezone-aware `z` using `(loc, pat)`. *)
  val formatZoned : locale * pattern -> TimeZone.zoned -> string

  (* `parseCivilDate (loc, pat) text` parses a civil date matching `(loc, pat)`.

     Raises: `CivilDate.CalendarError` if `text` does not match `pat` or yields an invalid date. *)
  val parseCivilDate : locale * pattern -> string -> CivilDate.t

  (* `parseTimeOfDay (loc, pat, leapMode) text` parses a wall-clock time matching `pat` under `leapMode`.

     Raises: `CivilDate.CalendarError` on mismatch, invalid time, or rejected `:60`. *)
  val parseTimeOfDay : locale * pattern * DateTime.leap_second_mode -> string -> TimeOfDay.t

  (* `parsePlainDateTime (loc, pat, leapMode) text` parses an unzoned plain date-time matching `pat`.

     Raises: `CivilDate.CalendarError` on mismatch or invalid fields. *)
  val parsePlainDateTime : locale * pattern * DateTime.leap_second_mode -> string -> DateTime.plain

  (* `parseZoned cfg text` parses a timezone-aware date-time according to `cfg`.

     Raises: `CivilDate.CalendarError` or `TimeZone.TimeZoneError` on parse, leap-second, or zone errors. *)
  val parseZoned : {
    locale : locale,
    pattern : pattern,
    cache : TimeZone.tz_cache,
    leapMode : DateTime.leap_second_mode,
    leapTable : DateTime.leap_table,
    disambiguation : TimeZone.disambiguation
  } -> string -> TimeZone.zoned

  (* ---- Fast-Path Standards Codecs (ISO 8601, RFC 3339, RFC 9557 IXDTF) ---- *)

  (* `toIsoDate d` formats `d` as ISO 8601 `YYYY-MM-DD` (with signed extended years outside `0000..9999`).

     Example: `toIsoDate CivilDate.unixEpoch = "1970-01-01"` *)
  val toIsoDate : CivilDate.t -> string

  (* `fromIsoDate text` parses an ISO 8601 calendar date string.

     Raises: `CivilDate.CalendarError` on invalid syntax or date.

     Example: `fromIsoDate "2026-12-08" = CivilDate.fromYmd {year = 2026, month = 12, day = 8}` *)
  val fromIsoDate : string -> CivilDate.t

  (* `toIsoTime t` formats `t` as ISO 8601 `HH:MM:SS` with minimal fractional seconds when non-zero. *)
  val toIsoTime : TimeOfDay.t -> string

  (* `fromIsoTime mode text` parses an ISO 8601 time-of-day string under leap-second policy `mode`.

     Raises: `CivilDate.CalendarError` on invalid syntax or rejected `:60`. *)
  val fromIsoTime : DateTime.leap_second_mode -> string -> TimeOfDay.t

  (* `toIsoPlain p` formats `p` as ISO 8601 `YYYY-MM-DDTHH:MM:SS[.fff]`. *)
  val toIsoPlain : DateTime.plain -> string

  (* `fromIsoPlain mode text` parses an ISO 8601 unzoned date-time string under `mode`.

     Raises: `CivilDate.CalendarError` on invalid syntax or date/time. *)
  val fromIsoPlain : DateTime.leap_second_mode -> string -> DateTime.plain

  (* `toRfc3339Utc inst` formats UTC instant `inst` as RFC 3339 ending in `Z`. *)
  val toRfc3339Utc : DateTime.instant -> string

  (* `toRfc3339Zoned z` formats `z` as RFC 3339 with its numeric `+/-HH:MM` offset. *)
  val toRfc3339Zoned : TimeZone.zoned -> string

  (* `fromRfc3339 {leapMode, leapTable} text` parses an RFC 3339 timestamp with `Z` or numeric offset.

     Raises: `CivilDate.CalendarError` on invalid syntax or rejected `:60`. *)
  val fromRfc3339 : {leapMode : DateTime.leap_second_mode, leapTable : DateTime.leap_table} -> string -> DateTime.instant

  (* `toRfc9557 {zoned, calendar}` formats an RFC 9557 IXDTF string with zone and optional `[u-ca=...]` suffix. *)
  val toRfc9557 : {zoned : TimeZone.zoned, calendar : CalendarSystem.system option} -> string

  (* `fromRfc9557 cfg text` parses an RFC 9557 IXDTF timestamp, resolving zone and calendar annotations per `cfg`.

     Raises: `CivilDate.CalendarError` or `TimeZone.TimeZoneError` on invalid syntax, conflict, or unknown annotations. *)
  val fromRfc9557 : {
    cache : TimeZone.tz_cache,
    leapMode : DateTime.leap_second_mode,
    leapTable : DateTime.leap_table,
    offsetConflict : TimeZone.offset_conflict,
    disambiguation : TimeZone.disambiguation
  } -> string -> rfc9557_value

  (* `durationToIso8601 dur` formats exact civil duration `dur` in ISO 8601 `P_DT_H_M_S` form. *)
  val durationToIso8601 : DateTime.duration -> string

  (* `durationFromIso8601 text` parses an ISO 8601 day/time duration string.

     Raises: `CivilDate.CalendarError` on invalid syntax or calendar year/month designators. *)
  val durationFromIso8601 : string -> DateTime.duration

  (* `periodToIso8601 per` formats calendar period `per` in ISO 8601 `P_Y_M_W_D` form. *)
  val periodToIso8601 : CivilDate.period -> string

  (* `periodFromIso8601 text` parses an ISO 8601 calendar period string (`P_Y_M_W_D`).

     Raises: `CivilDate.CalendarError` on invalid syntax or overflow. *)
  val periodFromIso8601 : string -> CivilDate.period

  (* ---- RFC 9110 HTTP-Date Codecs ---- *)

  (* `toHttpDate inst` formats UTC instant `inst` as an RFC 9110 section 5.6.7 `IMF-fixdate` (e.g. `"Sun, 06 Nov 1994 08:49:37 GMT"`).

     Raises: `CivilDate.CalendarError` if the UTC year of `inst` is outside `0000..9999`.

     Example: `toHttpDate (DateTime.instantFromEpochSeconds (IntInf.fromInt 784111777, 0)) = "Sun, 06 Nov 1994 08:49:37 GMT"` *)
  val toHttpDate : DateTime.instant -> string

  (* `fromHttpDate text` parses an RFC 9110 section 5.6.7 HTTP-date (`IMF-fixdate`, obsolete RFC 850, or ANSI C `asctime()`), returning `NONE` if invalid.

     Example: `fromHttpDate "Sun, 06 Nov 1994 08:49:37 GMT" = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 784111777, 0))` *)
  val fromHttpDate : string -> DateTime.instant option
end
