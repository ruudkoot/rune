(* Bounded RFC 5545 RRULE recurrence parser, serializer, and schedule iterator.

   Area: Mathematics, time, and finance *)
signature CALENDAR_RECURRENCE =
sig
  (* Recurrence base frequency (`FREQ`). *)
  datatype freq =
      Daily   (* Repeat every `interval` days. *)
    | Weekly  (* Repeat every `interval` weeks. *)
    | Monthly (* Repeat every `interval` months. *)
    | Yearly  (* Repeat every `interval` years. *)

  (* Weekday selector with optional signed nth-occurrence specifier (`NONE` = every, `SOME 3` = 3rd, `SOME ~1` = last). *)
  type weekday_nth = {nth : int option, weekday : CivilDate.weekday}

  (* RFC 5545 RRULE value. *)
  type rrule = {
    freq : freq,
    interval : int,
    count : int option,
    until : CivilDate.t option,
    wkst : CivilDate.weekday,
    byMonth : int list,
    byMonthDay : int list, (* Positive `1..31` or negative `~31..~1`. *)
    byDay : weekday_nth list,
    bySetPos : int list
  }

  (* Complete recurrence schedule anchored at `dtStart` with explicit inclusions and exclusions. *)
  type schedule = {
    dtStart : CivilDate.t,
    rrule : rrule,
    rDates : CivilDate.t list,
    exDates : CivilDate.t list
  }

  (* Hard evaluation limits preventing starvation on unsatisfiable filters. *)
  type limits = {
    maxResults : int,
    maxSteps : int
  }

  (* Default bounded evaluation limits preventing runaway expansion. *)
  val defaultLimits : limits

  (* `defaultRrule f` constructs a minimal `rrule` with frequency `f`, `interval = 1`, and `wkst = Mon`.

     Example: `#freq (defaultRrule Daily) = Daily andalso #interval (defaultRrule Daily) = 1` *)
  val defaultRrule : freq -> rrule

  (* `parseRrule text` parses an RFC 5545 `RRULE` property value string.

     Raises: `CivilDate.CalendarError` on unknown keys, invalid values, or missing `FREQ`. *)
  val parseRrule : string -> rrule

  (* `toRruleString r` formats `r` as a canonical RFC 5545 `RRULE` string. *)
  val toRruleString : rrule -> string

  (* `occurrencesBetween lim (sched, range)` yields all sorted occurrences of `sched` inside `range` within `lim`.

     Raises: `CivilDate.CalendarError` if `lim` is invalid or exceeded. *)
  val occurrencesBetween : limits -> schedule * DateRange.t -> CivilDate.t list

  (* `takeOccurrences lim (sched, n)` yields up to `n` sorted occurrences of `sched` starting from `dtStart`.

     Raises: `CivilDate.CalendarError` if `n < 0` or `lim` is exceeded.

     Example: `List.length (takeOccurrences defaultLimits ({dtStart = CivilDate.fromYmd {year = 2026, month = 1, day = 1}, rrule = defaultRrule Daily, rDates = [], exDates = []}, 3)) = 3` *)
  val takeOccurrences : limits -> schedule * int -> CivilDate.t list

  (* `nextAfter lim (sched, d)` finds the first occurrence of `sched` strictly after `d`, or `NONE`. *)
  val nextAfter : limits -> schedule * CivilDate.t -> CivilDate.t option
end
