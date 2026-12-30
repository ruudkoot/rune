(* NAG Mark 31.1 Chapter X05 date and CPU timing utilities compatibility
   facade.

   Implements: NAG_X05 *)
structure NagX05 :> NAG_X05 =
struct
  type date_time = {
    year : int,
    month : int,
    day : int,
    hour : int,
    minute : int,
    second : int,
    millisecond : int
  }

  fun toPlain ({year, month, day, hour, minute, second, millisecond} : date_time) : DateTime.plain =
    let
      val d = CivilDate.fromYmd {year = year, month = month, day = day}
      val t = TimeOfDay.fromHmsNano {
        hour = hour,
        minute = minute,
        second = second,
        nanosecond = millisecond * 1000000
      }
    in
      DateTime.makePlain (d, t)
    end

  fun fromInstant (inst : DateTime.instant) : date_time =
    let
      val p = DateTime.instantToUtcPlain inst
      val {year, month, day} = CivilDate.toYmd (DateTime.plainDate p)
      val tod = DateTime.plainTime p
    in
      {
        year = year,
        month = month,
        day = day,
        hour = TimeOfDay.hour tod,
        minute = TimeOfDay.minute tod,
        second = TimeOfDay.second tod,
        millisecond = TimeOfDay.millisecond tod
      }
    end

  fun toInstant (dt : date_time) : DateTime.instant =
    DateTime.instantFromUtcPlain (toPlain dt)

  fun x05aa () : date_time =
    fromInstant (DateTime.now ())

  val nag_date_time = x05aa

  fun x05ab (dt : date_time) : string =
    CalendarFormat.toIsoPlain (toPlain dt)

  val nag_date_to_string = x05ab

  fun x05ac (dt1 : date_time, dt2 : date_time) : order =
    DateTime.comparePlain (toPlain dt1, toPlain dt2)

  val nag_compare_date_time = x05ac

  fun x05ba () : real =
    let
      val {usr, sys} = Timer.checkCPUTimer (Timer.totalCPUTimer ())
    in
      Time.toReal (Time.+ (usr, sys))
    end

  val nag_cpu_time = x05ba
end
