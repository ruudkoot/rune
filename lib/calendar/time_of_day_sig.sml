(* Unboxed 63-bit nanosecond-resolution civil wall-clock time of day in
   `[00:00:00.000000000 .. 23:59:59.999999999]`.

   Area: Mathematics, time, and finance *)
signature TIME_OF_DAY =
sig
  (* Civil time of day stored as an unboxed 63-bit nanosecond count since midnight. *)
  eqtype t

  (* Sub-day unit granularity for truncation and rounding. *)
  datatype unit_grain =
      Hour        (* Whole hours (`3600000000000` ns). *)
    | Minute      (* Whole minutes (`60000000000` ns). *)
    | Second      (* Whole seconds (`1000000000` ns). *)
    | Millisecond (* Whole milliseconds (`1000000` ns). *)
    | Microsecond (* Whole microseconds (`1000` ns). *)
    | Nanosecond  (* Single nanoseconds (`1` ns). *)

  (* Rounding tie-breaking strategy. *)
  datatype rounding_mode =
      Trunc      (* Truncate toward zero (equivalent to `Floor` on non-negative times). *)
    | Floor      (* Round down toward `00:00:00`. *)
    | Ceil       (* Round up toward the next unit, carrying `dayCarry = 1` past `23:59:59.999999999`. *)
    | HalfEven   (* Round to nearest unit, breaking exact halfway ties to an even unit count. *)
    | HalfExpand (* Round to nearest unit, breaking exact halfway ties upward away from zero. *)

  (* Decomposed civil time fields (`hour` in `0..23`, `minute` in `0..59`, `second` in `0..59`, `nanosecond` in `0..999999999`). *)
  type hms_nano = {hour : int, minute : int, second : int, nanosecond : int}

  (* Number of nanoseconds in one second (`1000000000`). *)
  val nanosPerSecond : int

  (* Number of nanoseconds in one minute (`60000000000`). *)
  val nanosPerMinute : int

  (* Number of nanoseconds in one hour (`3600000000000`). *)
  val nanosPerHour : int

  (* Number of nanoseconds in one civil day (`86400000000000`). *)
  val nanosPerDay : int

  (* Midnight `00:00:00.000000000`.

     Example: `toNanos midnight = 0` *)
  val midnight : t

  (* Solar noon `12:00:00.000000000`.

     Example: `hour noon = 12` *)
  val noon : t

  (* Latest representable civil time `23:59:59.999999999`. *)
  val maxTime : t

  (* `fromNanos n` constructs a time of day from nanoseconds since midnight in `[0, nanosPerDay)`.

     Raises: `CivilDate.CalendarError` if `n` is negative or `>= nanosPerDay`. *)
  val fromNanos : int -> t

  (* `fromNanosOpt n` returns `SOME t` if `n` is in `[0, nanosPerDay)`, or `NONE`. *)
  val fromNanosOpt : int -> t option

  (* `toNanos t` returns the nanosecond offset of `t` since midnight. *)
  val toNanos : t -> int

  (* `fromSeconds s` constructs a time of day from whole seconds since midnight in `[0, 86400)`.

     Raises: `CivilDate.CalendarError` if `s` is outside `0..86399`. *)
  val fromSeconds : int -> t

  (* `fromHms {hour, minute, second}` constructs a time of day with zero sub-second nanoseconds.

     Raises: `CivilDate.CalendarError` if any field is out of range.

     Example: `fromHms {hour = 12, minute = 0, second = 0} = noon` *)
  val fromHms : {hour : int, minute : int, second : int} -> t

  (* `fromHmsNano hms` constructs a validated time of day from `hms`.

     Raises: `CivilDate.CalendarError` if any field is out of range. *)
  val fromHmsNano : hms_nano -> t

  (* `fromHmsNanoOpt hms` returns `SOME t` if all fields of `hms` are valid, or `NONE`.

     Example: `fromHmsNanoOpt {hour = 24, minute = 0, second = 0, nanosecond = 0} = NONE` *)
  val fromHmsNanoOpt : hms_nano -> t option

  (* `toHmsNano t` decomposes `t` into `{hour, minute, second, nanosecond}`. *)
  val toHmsNano : t -> hms_nano

  (* `hour t` returns the hour component in `0..23`. *)
  val hour : t -> int

  (* `minute t` returns the minute component in `0..59`. *)
  val minute : t -> int

  (* `second t` returns the second component in `0..59`. *)
  val second : t -> int

  (* `millisecond t` returns the whole sub-second milliseconds in `0..999`. *)
  val millisecond : t -> int

  (* `microsecond t` returns the whole sub-second microseconds in `0..999999`. *)
  val microsecond : t -> int

  (* `nanosecond t` returns the sub-second nanoseconds in `0..999999999`. *)
  val nanosecond : t -> int

  (* `addNanosWrap (t, delta)` adds signed `delta` nanoseconds to `t`, wrapping modulo `nanosPerDay`.

     Returns `{time, dayCarry}` using floored division so `0 <= toNanos time < nanosPerDay`.

     Raises: `CivilDate.CalendarError` if `dayCarry` overflows `int`.

     Example: `addNanosWrap (midnight, IntInf.fromInt ~1) = {time = maxTime, dayCarry = ~1}` *)
  val addNanosWrap : t * IntInf.int -> {time : t, dayCarry : int}

  (* `diffNanos (t1, t2)` returns the signed nanosecond difference `toNanos t2 - toNanos t1`. *)
  val diffNanos : t * t -> int

  (* `truncate g t` truncates `t` downward to the boundary of unit grain `g`. *)
  val truncate : unit_grain -> t -> t

  (* `round (g, m) t` rounds `t` to unit grain `g` under rounding mode `m`, returning `{time, dayCarry}`.

     Example: `round (Hour, HalfEven) (fromHms {hour = 23, minute = 30, second = 0}) = {time = midnight, dayCarry = 1}` *)
  val round : unit_grain * rounding_mode -> t -> {time : t, dayCarry : int}

  (* `compare (a, b)` orders two times of day chronologically within a day. *)
  val compare : t * t -> order

  (* `min (a, b)` returns the earlier of `a` and `b`. *)
  val min : t * t -> t

  (* `max (a, b)` returns the later of `a` and `b`. *)
  val max : t * t -> t
end
