(* TOML's four native temporal types bridged directly to `lib/calendar`:
   Offset Date-Time, Local Date-Time, Local Date, and Local Time.

   Supports proleptic Gregorian years `0000..9999`, full nanosecond precision
   (9 fractional digits) with strict truncation (never rounding) of excess
   digits per TOML 1.0/1.1, RFC 3339 `-00:00` unknown-local-offset distinction,
   and version-gated TOML 1.1.0 optional seconds.

   Area: Data formats *)
signature TOML_DATE_TIME =
sig
  (* Timezone offset presentation on a TOML Offset Date-Time. *)
  datatype offset_style =
      UtcZ               (* UTC written with `Z` (offset `0` minutes). *)
    | UnknownLocal       (* RFC 3339 `-00:00`: UTC instant with unknown local offset. *)
    | FixedOffset of int (* Explicit signed east-of-UTC offset in minutes (`~1439..1439`). *)

  (* A TOML Offset Date-Time (RFC 3339 instant paired with its original offset). *)
  type offset_datetime = {
    instant : DateTime.instant,
    offset : offset_style
  }

  (* A TOML Local Date-Time (unzoned wall-clock date and time). *)
  type local_datetime = DateTime.plain

  (* A TOML Local Date (proleptic Gregorian civil date in `0000..9999`). *)
  type local_date = CivilDate.t

  (* A TOML Local Time (wall-clock time of day in `00:00:00..23:59:59.999999999`). *)
  type local_time = TimeOfDay.t

  (* Unified discriminated sum of all four TOML temporal values (pure `eqtype`). *)
  datatype temporal =
      OffsetDateTime of offset_datetime
    | LocalDateTime of local_datetime
    | LocalDate of local_date
    | LocalTime of local_time

  (* ---- Constructors & projections ---- *)

  (* `makeOffsetDateTime {date, time, offset}` constructs a validated
     `offset_datetime` from wall-clock `date`, `time`, and `offset`.

     Raises: `TomlPos.TomlError` (`DateTimeError`) if `date` year is outside
     `0000..9999` or `FixedOffset` minutes lie outside `~1439..1439`. *)
  val makeOffsetDateTime : {
    date : CivilDate.t,
    time : TimeOfDay.t,
    offset : offset_style
  } -> offset_datetime

  (* `offsetMinutes off` returns the signed east-of-UTC offset in minutes
     (`0` for both `UtcZ` and `UnknownLocal`).

     Example: `TomlDateTime.offsetMinutes (TomlDateTime.FixedOffset ~420) = ~420` *)
  val offsetMinutes : offset_style -> int

  (* `offsetToLocalPlain dt` projects `dt` to its wall-clock civil date and time
     at its recorded offset. *)
  val offsetToLocalPlain : offset_datetime -> DateTime.plain

  (* ---- Strict TOML 1.1.0 & 1.0.0 parsing ---- *)

  (* `parseTemporal ver s` parses any of the four TOML temporal literals under
     specification version `ver` (allowing omitted seconds iff `ver = V1_1`).

     Raises: `TomlPos.TomlError` (`DateTimeError` or `VersionError`) on invalid
     syntax, invalid calendar date, leap second `:60`, or out-of-range fields.

     Example: `case TomlDateTime.parseTemporal TomlConfig.V1_1 "1979-05-27" of TomlDateTime.LocalDate d => CivilDate.toYmd d = {year = 1979, month = 5, day = 27} | _ => false` *)
  val parseTemporal : TomlConfig.version -> string -> temporal

  (* `parseOffsetDateTime ver s` parses a TOML Offset Date-Time literal. *)
  val parseOffsetDateTime : TomlConfig.version -> string -> offset_datetime

  (* `parseLocalDateTime ver s` parses a TOML Local Date-Time literal. *)
  val parseLocalDateTime : TomlConfig.version -> string -> local_datetime

  (* `parseLocalDate s` parses a TOML Local Date (`YYYY-MM-DD`). *)
  val parseLocalDate : string -> local_date

  (* `parseLocalTime ver s` parses a TOML Local Time (`HH:MM[:SS[.frac]]`). *)
  val parseLocalTime : TomlConfig.version -> string -> local_time

  (* ---- Canonical RFC 3339 / TOML formatting ---- *)

  (* `formatOffsetDateTime dt` formats `dt` in canonical RFC 3339 form.

     Emits `YYYY-MM-DDTHH:MM:SS[.fff](Z|-00:00|+/-HH:MM)`, omitting trailing
     fractional zeros while preserving precision up to nanoseconds. *)
  val formatOffsetDateTime : offset_datetime -> string

  (* `formatLocalDateTime dt` formats `dt` as `YYYY-MM-DDTHH:MM:SS[.fff]`. *)
  val formatLocalDateTime : local_datetime -> string

  (* `formatLocalDate d` formats `d` as `YYYY-MM-DD`.

     Raises: `TomlPos.TomlError` (`DateTimeError`) if year is outside `0000..9999`. *)
  val formatLocalDate : local_date -> string

  (* `formatLocalTime t` formats `t` as `HH:MM:SS[.fff]`. *)
  val formatLocalTime : local_time -> string

  (* `formatTemporal t` formats any of the four TOML temporal values. *)
  val formatTemporal : temporal -> string

  (* ---- Equality & total ordering ---- *)

  (* `equalOffset (a, b)` tests exact equality of two `offset_datetime` values
     (comparing both UTC instant and `offset_style`). *)
  val equalOffset : offset_datetime * offset_datetime -> bool

  (* `equalInstant (a, b)` is `true` iff `a` and `b` denote the same UTC instant
     regardless of offset spelling (used by `toml-test` datetime comparison). *)
  val equalInstant : offset_datetime * offset_datetime -> bool

  (* `compareTemporal (a, b)` defines a strict total order across all four
     TOML temporal types. *)
  val compareTemporal : temporal * temporal -> order
end
