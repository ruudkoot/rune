(* Unidata UDUNITS-2 and CF-Conventions unit parser, formatter, and epoch
   time-axis codec bridged directly to `lib/calendar`.

   Supports UDUNITS-2 logarithmic units (`lg(re 1 mW)`) and CF-1.11
   reference-epoch time axes (`"seconds since ..."`, `"days since ..."`) across
   all seven CF calendars.

   Area: Science and engineering *)
signature UDUNITS =
sig
  (* CF-Conventions calendar variant attached to a reference-epoch time axis. *)
  datatype cf_calendar =
      CfStandard           (* Mixed Julian/Gregorian reform cutover (`1582-10-15`, CF default). *)
    | CfGregorian          (* Alias of `CfStandard` per CF-1.11. *)
    | CfProlepticGregorian (* Proleptic Gregorian calendar (`CalendarSystem.Gregorian`). *)
    | CfJulian             (* Proleptic Julian calendar (`CalendarSystem.Julian`). *)
    | CfNoLeap             (* Fixed 365-day calendar without leap days (`365_day`). *)
    | CfAllLeap            (* Fixed 366-day calendar where every year is a leap year (`366_day`). *)
    | Cf360Day             (* Idealized 12 x 30 = 360-day climate model calendar (`360_day`). *)

  (* Reference-epoch time unit such as `"days since 1970-01-01 00:00:00 UTC"`. *)
  type time_ref = {
    unit : Unit.t,            (* Time step unit (e.g., `second`, `hour`, `day`). *)
    origin : DateTime.instant,(* Resolved reference timestamp instant. *)
    calendar : cf_calendar    (* CF calendar model governing date arithmetic. *)
  }

  (* Result of parsing a UDUNITS-2 specification string. *)
  datatype parsed =
      UdUnit of Unit.t       (* Ordinary linear, affine, or logarithmic UDUNITS-2 unit (incl. `lg(re 1 mW)`). *)
    | UdTimeRef of time_ref  (* Epoch-referenced CF time unit (`"<time_unit> since <timestamp>"`). *)

  (* Supported UDUNITS-2 compatibility version (`"2.2.28"`). *)
  val udunitsVersion : string

  (* `parse spec` parses any UDUNITS-2 unit or CF `"since"`/`"after"`/`"from"`/`"ref"`/`"@"` expression under `UnitLimits.default`. *)
  val parse : string -> parsed

  (* `parseWith {limits, calendar} spec` parses a UDUNITS-2 specification enforcing `limits` and default CF `calendar`. *)
  val parseWith : {limits : UnitLimits.t, calendar : cf_calendar} -> string -> parsed

  (* `parseUnit spec` parses a non-epoch UDUNITS-2 unit expression; raises `UnitError.Error` (`ParseError`) on epoch time refs. *)
  val parseUnit : string -> Unit.t

  (* `parseTimeRef {calendar} spec` parses a CF `"<unit> since <timestamp>"` time reference unit. *)
  val parseTimeRef : {calendar : cf_calendar} -> string -> time_ref

  (* `format u` formats `u` in canonical UDUNITS-2 syntax (e.g., `"m s-1"`, `"degC"`). *)
  val format : Unit.t -> string

  (* `formatTimeRef tref` formats `tref` as `"<unit> since YYYY-MM-DD HH:MM:SS UTC"`. *)
  val formatTimeRef : time_ref -> string

  (* `offsetToInstant (tref, offset)` maps a numeric time-axis coordinate `offset` to a `DateTime.instant`. *)
  val offsetToInstant : time_ref * real -> DateTime.instant

  (* `instantToOffset (tref, inst)` maps a `DateTime.instant` to its numeric coordinate on `tref`. *)
  val instantToOffset : time_ref * DateTime.instant -> real

  (* `convertTimeRef {src, dst, offset}` converts a numeric coordinate from epoch `src` to epoch `dst`. *)
  val convertTimeRef : {src : time_ref, dst : time_ref, offset : real} -> real

  (* `isCompatible (specA, specB)` tests UDUNITS-2 convertibility between two unit strings (ignoring ISO kinds). *)
  val isCompatible : string * string -> bool

  (* `convert {value, fromSpec, toSpec}` converts `value` between two compatible UDUNITS-2 strings. *)
  val convert : {value : real, fromSpec : string, toSpec : string} -> real

  (* `calendarToString c` returns the official CF-Conventions calendar attribute name (e.g., `"proleptic_gregorian"`, `"360_day"`). *)
  val calendarToString : cf_calendar -> string

  (* `calendarFromString s` parses an official CF-Conventions calendar attribute string. *)
  val calendarFromString : string -> cf_calendar option
end
