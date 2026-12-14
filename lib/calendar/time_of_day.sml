(* Unboxed 63-bit nanosecond-resolution civil wall-clock time of day in
   [00:00:00.000000000 .. 23:59:59.999999999] (docs/plans/lib/calendar.md, M1). *)

(* Implements: TIME_OF_DAY *)
structure TimeOfDay :> TIME_OF_DAY =
struct
  type t = int

  datatype unit_grain =
      Hour
    | Minute
    | Second
    | Millisecond
    | Microsecond
    | Nanosecond

  datatype rounding_mode =
      Trunc
    | Floor
    | Ceil
    | HalfEven
    | HalfExpand

  type hms_nano = {hour : int, minute : int, second : int, nanosecond : int}

  val nanosPerSecond = 1000000000
  val nanosPerMinute = 60000000000
  val nanosPerHour = 3600000000000
  val nanosPerDay = 86400000000000

  val nanosPerDayBig = IntInf.fromInt nanosPerDay

  val midnight : t = 0
  val noon : t = 43200000000000
  val maxTime : t = 86399999999999

  fun fromNanosOpt n =
    if n < 0 orelse n >= nanosPerDay then NONE else SOME n

  fun fromNanos n =
    if n < 0 orelse n >= nanosPerDay then
      raise CivilDate.CalendarError "TimeOfDay.fromNanos: nanoseconds out of [0, 86400000000000)"
    else
      n

  fun toNanos t = t

  fun fromSeconds s =
    if s < 0 orelse s >= 86400 then
      raise CivilDate.CalendarError "TimeOfDay.fromSeconds: seconds out of [0, 86400)"
    else
      s * nanosPerSecond

  fun fromHmsNanoOpt ({hour, minute, second, nanosecond} : hms_nano) =
    if hour < 0 orelse hour > 23
       orelse minute < 0 orelse minute > 59
       orelse second < 0 orelse second > 59
       orelse nanosecond < 0 orelse nanosecond >= nanosPerSecond then
      NONE
    else
      SOME (((hour * 60 + minute) * 60 + second) * nanosPerSecond + nanosecond)

  fun fromHmsNano hms =
    case fromHmsNanoOpt hms of
      SOME t => t
    | NONE => raise CivilDate.CalendarError "TimeOfDay.fromHmsNano: time field out of range"

  fun fromHms {hour, minute, second} =
    fromHmsNano {hour = hour, minute = minute, second = second, nanosecond = 0}

  fun toHmsNano t =
    let
      val totalSec = t div nanosPerSecond
      val nano = t mod nanosPerSecond
      val h = totalSec div 3600
      val rem = totalSec mod 3600
      val m = rem div 60
      val s = rem mod 60
    in
      {hour = h, minute = m, second = s, nanosecond = nano}
    end

  fun hour t = t div nanosPerHour
  fun minute t = (t div nanosPerMinute) mod 60
  fun second t = (t div nanosPerSecond) mod 60
  fun millisecond t = (t mod nanosPerSecond) div 1000000
  fun microsecond t = (t mod nanosPerSecond) div 1000
  fun nanosecond t = t mod nanosPerSecond

  fun addNanosWrap (t, delta) =
    let
      val total = IntInf.+ (IntInf.fromInt t, delta)
      val (daysBig, remBig) = IntInf.divMod (total, nanosPerDayBig)
      val dayCarry =
        IntInf.toInt daysBig
        handle Overflow =>
          raise CivilDate.CalendarError "TimeOfDay.addNanosWrap: dayCarry overflows int"
    in
      {time = IntInf.toInt remBig, dayCarry = dayCarry}
    end

  fun diffNanos (t1, t2) = t2 - t1

  fun grainNanos g =
    case g of
      Hour => nanosPerHour
    | Minute => nanosPerMinute
    | Second => nanosPerSecond
    | Millisecond => 1000000
    | Microsecond => 1000
    | Nanosecond => 1

  fun truncate g t =
    let
      val u = grainNanos g
    in
      (t div u) * u
    end

  fun round (g, m) t =
    let
      val u = grainNanos g
      val q = t div u
      val r = t mod u
    in
      if r = 0 then
        {time = t, dayCarry = 0}
      else
        let
          val roundUp =
            case m of
              Trunc => false
            | Floor => false
            | Ceil => true
            | HalfExpand => 2 * r >= u
            | HalfEven => 2 * r > u orelse (2 * r = u andalso q mod 2 = 1)
          val rounded = if roundUp then (q + 1) * u else q * u
        in
          if rounded >= nanosPerDay then
            {time = 0, dayCarry = 1}
          else
            {time = rounded, dayCarry = 0}
        end
    end

  fun compare (a, b) = Int.compare (a, b)
  fun min (a, b) = if a <= b then a else b
  fun max (a, b) = if a >= b then a else b
end
