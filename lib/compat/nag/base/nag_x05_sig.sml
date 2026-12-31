(* NAG Mark 31.1 Chapter `X05` date and CPU timing utilities compatibility
   facade.

   Shallow delegation over `DateTime`, `CivilDate`, `TimeOfDay`,
   `CalendarFormat`, and Standard Basis `Timer`/`Time`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `X05` (`x05aa`, `x05ab`, `x05ac`, `x05ba`);
   `DateTime`; `CalendarFormat`; `Timer`. *)
signature NAG_X05 =
sig
  (* Seven-component UTC civil date and wall-clock time matching NAG `X05` `itime` fields. *)
  type date_time = {
    year : int,        (* Proleptic Gregorian year (for example `2026`). *)
    month : int,       (* Calendar month in `1..12`. *)
    day : int,         (* Day of month in `1..31`. *)
    hour : int,        (* Hour of day in `0..23`. *)
    minute : int,      (* Minute of hour in `0..59`. *)
    second : int,      (* Second of minute in `0..59`. *)
    millisecond : int  (* Millisecond of second in `0..999`. *)
  }

  (* ---- Canonical short names ---- *)

  (* `x05aa ()` returns the current UTC system date and time.

     Equivalents: NAG `x05aa` (`nag_date_time`); `DateTime.now`. *)
  val x05aa : unit -> date_time

  (* `x05ab dt` formats validated `dt` as an ISO-8601 ASCII timestamp string.

     Raises: `CivilDate.CalendarError` if any date or time field of `dt` is invalid.

     Equivalents: NAG `x05ab` (`nag_date_to_string`); `CalendarFormat.toIsoPlain`. *)
  val x05ab : date_time -> string

  (* `x05ac (dt1, dt2)` compares two validated date-times chronologically.

     Raises: `CivilDate.CalendarError` if either `dt1` or `dt2` has invalid fields.

     Equivalents: NAG `x05ac` (`nag_compare_date_time`); `DateTime.comparePlain`. *)
  val x05ac : date_time * date_time -> order

  (* `x05ba ()` returns elapsed process CPU time (user plus system) in seconds.

     Equivalents: NAG `x05ba` (`nag_cpu_time`); `Timer.totalCPUTimer`. *)
  val x05ba : unit -> real

  (* ---- Descriptive long-name aliases and calendar bridges ---- *)

  (* `nag_date_time ()` returns the current UTC system date and time (`x05aa`).

     Equivalents: NAG `x05aa` (`nag_date_time`). *)
  val nag_date_time : unit -> date_time

  (* `nag_date_to_string dt` formats validated `dt` as an ISO-8601 ASCII string (`x05ab`).

     Raises: `CivilDate.CalendarError` if any date or time field of `dt` is invalid.

     Equivalents: NAG `x05ab` (`nag_date_to_string`). *)
  val nag_date_to_string : date_time -> string

  (* `nag_compare_date_time (dt1, dt2)` compares two validated date-times chronologically (`x05ac`).

     Raises: `CivilDate.CalendarError` if either date-time has invalid fields.

     Equivalents: NAG `x05ac` (`nag_compare_date_time`). *)
  val nag_compare_date_time : date_time * date_time -> order

  (* `nag_cpu_time ()` returns elapsed process CPU time in seconds (`x05ba`).

     Equivalents: NAG `x05ba` (`nag_cpu_time`). *)
  val nag_cpu_time : unit -> real

  (* `fromInstant inst` converts a UTC `DateTime.instant` to a `date_time` record.

     Equivalents: `DateTime.instantToUtcPlain`. *)
  val fromInstant : DateTime.instant -> date_time

  (* `toInstant dt` converts validated UTC `dt` to a `DateTime.instant`.

     Raises: `CivilDate.CalendarError` if any date or time field of `dt` is invalid.

     Equivalents: `DateTime.instantFromUtcPlain`. *)
  val toInstant : date_time -> DateTime.instant
end
