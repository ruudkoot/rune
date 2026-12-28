(* file: lib/sqlite/sqlite_datetime.sml *)
(* SQLite 3 Date and Time functions (`date`, `time`, `datetime`, `julianday`,
   `unixepoch`, `strftime`, `timediff`) over `lib/calendar` (`CivilDate`,
   `TimeOfDay`, `DateTime`, and Basis `Date` for local timezone conversions). *)
structure SqliteDateTime =
struct
  datatype num_kind =
      NoNum
    | NumReal of real
    | NumInt of Int64.int

  type dt_state =
    {instOpt : DateTime.instant option,
     rawNum : num_kind,
     autoUsed : bool,
     subsec : bool,
     floorMode : bool,
     was24 : bool}

  val minInstant : DateTime.instant =
    DateTime.instantFromUtcPlain
      (DateTime.makePlain
         (CivilDate.fromYmd {year = ~4713, month = 11, day = 24},
          TimeOfDay.noon))

  val maxInstant : DateTime.instant =
    DateTime.instantFromUtcPlain
      (DateTime.makePlain
         (CivilDate.fromYmd {year = 9999, month = 12, day = 31},
          TimeOfDay.maxTime))

  val jdUnixEpochOffset : real = 2440587.5
  val maxAutoJd : real = 5373484.5
  val nanosPerSec : int = 1000000000
  val nanosPerSecBig : IntInf.int = IntInf.fromInt 1000000000
  val nanosPerMilli : int = 1000000

  fun inValidRange (inst : DateTime.instant) : bool =
    DateTime.compareInstant (inst, minInstant) <> LESS
    andalso DateTime.compareInstant (inst, maxInstant) <> GREATER

  fun padInt (w : int, n : int) : string =
    let
      val neg = n < 0
      val absN = IntInf.abs (IntInf.fromInt n)
      val s = IntInf.toString absN
      val len = String.size s
      val padded =
        if len >= w then s
        else CharVector.tabulate (w - len, fn _ => #"0") ^ s
    in
      if neg then "-" ^ padded else padded
    end

  fun padIntBlank (w : int, n : int) : string =
    let
      val s = Int.toString n
      val len = String.size s
    in
      if len >= w then s
      else CharVector.tabulate (w - len, fn _ => #" ") ^ s
    end

  fun roundInstantToMillis (inst : DateTime.instant) : DateTime.plain * int =
    let
      val p = DateTime.instantToUtcPlain inst
      val t = DateTime.plainTime p
      val ns = TimeOfDay.nanosecond t
      val ms = (ns + 500000) div 1000000
    in
      if ms >= 1000 then
        let
          val nextInst =
            DateTime.instantAdd (inst, DateTime.durationFromNanos (IntInf.fromInt (1000000000 - ns)))
        in
          (DateTime.instantToUtcPlain nextInst, 0)
        end
      else
        (p, ms)
    end

  fun parseDigits (s : string, i : int, count : int) : (int * int) option =
    let
      val n = String.size s
      fun loop (k, idx, acc) =
        if k >= count then SOME (acc, idx)
        else if idx >= n then NONE
        else
          let
            val c = String.sub (s, idx)
          in
            if Ascii.isDigit c then
              loop (k + 1, idx + 1, acc * 10 + (Char.ord c - Char.ord #"0"))
            else
              NONE
          end
    in
      loop (0, i, 0)
    end

  fun skipSpacesOnly (s : string, i : int) : int =
    let
      val n = String.size s
      fun loop idx =
        if idx < n andalso String.sub (s, idx) = #" " then loop (idx + 1)
        else idx
    in
      loop i
    end

  fun parseFractionNanos (s : string, i : int) : int * int =
    let
      val n = String.size s
      fun loop (idx, scale, acc) =
        if idx >= n then (acc, idx)
        else
          let
            val c = String.sub (s, idx)
          in
            if Ascii.isDigit c then
              if scale > 0 then
                loop (idx + 1, scale div 10, acc + (Char.ord c - Char.ord #"0") * scale)
              else
                loop (idx + 1, 0, acc)
            else
              (acc, idx)
          end
    in
      loop (i, 100000000, 0)
    end

  (* Parse optional timezone suffix: `Z`/`z` or `[+-]HH:MM` (after optional spaces). *)
  fun parseTzSuffix (s : string, i : int) : int option =
    let
      val n = String.size s
      val j = skipSpacesOnly (s, i)
    in
      if j >= n then SOME 0
      else
        let
          val c = String.sub (s, j)
        in
          if (c = #"Z" orelse c = #"z") andalso skipSpacesOnly (s, j + 1) = n then
            SOME 0
          else if c = #"+" orelse c = #"-" then
            (case parseDigits (s, j + 1, 2) of
               NONE => NONE
             | SOME (hh, j2) =>
                 if j2 < n andalso String.sub (s, j2) = #":" then
                   (case parseDigits (s, j2 + 1, 2) of
                      NONE => NONE
                    | SOME (mm, j3) =>
                        if hh <= 23 andalso mm <= 59 andalso skipSpacesOnly (s, j3) = n then
                          let
                            val sec = (hh * 60 + mm) * 60
                          in
                            SOME (if c = #"-" then ~sec else sec)
                          end
                        else
                          NONE)
                 else
                   NONE)
          else
            NONE
        end
    end

  fun parseTimePart (s : string, i : int) : (int * int * int * int * int * bool) option =
    case parseDigits (s, i, 2) of
      NONE => NONE
    | SOME (hh, i1) =>
        let
          val n = String.size s
        in
          if i1 >= n orelse String.sub (s, i1) <> #":" then NONE
          else
            case parseDigits (s, i1 + 1, 2) of
              NONE => NONE
            | SOME (mm, i2) =>
                if mm > 59 then NONE
                else if i2 < n andalso String.sub (s, i2) = #":" then
                  case parseDigits (s, i2 + 1, 2) of
                    NONE => NONE
                  | SOME (ss, i3) =>
                      if ss > 59 then NONE
                      else
                        let
                          val (nanos, i4) =
                            if i3 < n andalso String.sub (s, i3) = #"." then
                              if i3 + 1 < n andalso Ascii.isDigit (String.sub (s, i3 + 1)) then
                                parseFractionNanos (s, i3 + 1)
                              else
                                (~1, i3)
                            else
                              (0, i3)
                        in
                          if nanos < 0 then NONE
                          else if hh = 24 andalso mm = 0 andalso ss = 0 andalso nanos = 0 then
                            SOME (24, 0, 0, 0, i4, true)
                          else if hh <= 23 then
                            SOME (hh, mm, ss, nanos, i4, false)
                          else
                            NONE
                        end
                else
                  if hh = 24 andalso mm = 0 then
                    SOME (24, 0, 0, 0, i2, true)
                  else if hh <= 23 then
                    SOME (hh, mm, 0, 0, i2, false)
                  else
                    NONE
        end

  fun parseDatePart (s : string) : (int * int * int * int) option =
    let
      val n = String.size s
      val (neg, i0) =
        if n > 0 andalso String.sub (s, 0) = #"-" then (true, 1)
        else (false, 0)
    in
      case parseDigits (s, i0, 4) of
        NONE => NONE
      | SOME (yyyy, i1) =>
          if i1 >= n orelse String.sub (s, i1) <> #"-" then NONE
          else
            case parseDigits (s, i1 + 1, 2) of
              NONE => NONE
            | SOME (mo, i2) =>
                if mo < 1 orelse mo > 12 orelse i2 >= n orelse String.sub (s, i2) <> #"-" then NONE
                else
                  case parseDigits (s, i2 + 1, 2) of
                    NONE => NONE
                  | SOME (dd, i3) =>
                      if dd < 1 orelse dd > 31 then NONE
                      else SOME (if neg then ~yyyy else yyyy, mo, dd, i3)
    end

  fun makeDateTimeInstant (y : int, m : int, d : int, hh : int, mm : int, ss : int, nanos : int, tzSec : int)
      : DateTime.instant option =
    let
      val baseDate = CivilDate.fromYmd {year = y, month = m, day = 1}
      val date = CivilDate.addDays (baseDate, d - 1)
      val (adjDate, adjHh) =
        if hh = 24 then (CivilDate.addDays (date, 1), 0) else (date, hh)
      val tod = TimeOfDay.fromHmsNano {hour = adjHh, minute = mm, second = ss, nanosecond = nanos}
      val plain = DateTime.makePlain (adjDate, tod)
      val inst = DateTime.instantFromOffsetPlain (plain, tzSec)
    in
      if inValidRange inst then SOME inst else NONE
    end
    handle CivilDate.CalendarError _ => NONE

  fun parseNumericString (s : string) : num_kind =
    let
      val n = String.size s
      fun trimEnd idx =
        if idx > 0 andalso Ascii.isSpace (String.sub (s, idx - 1)) then trimEnd (idx - 1)
        else idx
      val len = trimEnd n
      fun trimStart idx =
        if idx < len andalso Ascii.isSpace (String.sub (s, idx)) then trimStart (idx + 1)
        else idx
      val start = trimStart 0
    in
      if start >= len then NoNum
      else
        let
          val sub = String.substring (s, start, len - start)
          fun hasDotOrExp i =
            if i >= String.size sub then false
            else
              let val c = String.sub (sub, i)
              in c = #"." orelse c = #"e" orelse c = #"E" orelse hasDotOrExp (i + 1) end
          val isPureNum =
            let
              fun scanDigits (k, seen) =
                if k >= String.size sub then seen
                else if Ascii.isDigit (String.sub (sub, k)) then scanDigits (k + 1, true)
                else false
              val i0 =
                if String.size sub > 0 andalso (String.sub (sub, 0) = #"-" orelse String.sub (sub, 0) = #"+")
                then 1 else 0
              fun scanInt k =
                if k >= String.size sub then k
                else if Ascii.isDigit (String.sub (sub, k)) then scanInt (k + 1)
                else k
              val i1 = scanInt i0
              val hasInt = i1 > i0
              val (hasFrac, i2) =
                if i1 < String.size sub andalso String.sub (sub, i1) = #"." then
                  let val j = scanInt (i1 + 1)
                  in (j > i1 + 1, j) end
                else (false, i1)
            in
              if not (hasInt orelse hasFrac) then false
              else if i2 >= String.size sub then true
              else if String.sub (sub, i2) = #"e" orelse String.sub (sub, i2) = #"E" then
                let
                  val k0 = i2 + 1
                  val k1 =
                    if k0 < String.size sub andalso (String.sub (sub, k0) = #"+" orelse String.sub (sub, k0) = #"-")
                    then k0 + 1 else k0
                in
                  scanDigits (k1, false)
                end
              else false
            end
        in
          if not isPureNum orelse CharVector.exists (fn c => c = #"~") sub then NoNum
          else if not (hasDotOrExp 0) then
            let
              val smlStr =
                if String.size sub > 0 andalso String.sub (sub, 0) = #"-" then
                  "~" ^ String.extract (sub, 1, NONE)
                else if String.size sub > 0 andalso String.sub (sub, 0) = #"+" then
                  String.extract (sub, 1, NONE)
                else sub
            in
              case (Int64.fromString smlStr handle Overflow => NONE) of
                SOME iv => NumInt iv
              | NONE =>
                  (case (Real.fromString smlStr handle Overflow => NONE) of
                     SOME rv => if Real.isFinite rv then NumReal rv else NoNum
                   | NONE => NoNum)
            end
          else
            let
              val smlStr =
                String.translate
                  (fn #"-" => "~" | #"+" => "" | c => String.str c)
                  sub
            in
              case (Real.fromString smlStr handle Overflow => NONE) of
                SOME rv => if Real.isFinite rv then NumReal rv else NoNum
              | NONE => NoNum
            end
        end
    end

  fun instantFromJdReal (r : real) : DateTime.instant option =
    if not (Real.isFinite r) then NONE
    else
      let
        val inst = DateTime.instantFromJulianDate r
      in
        if inValidRange inst then SOME inst else NONE
      end
      handle CivilDate.CalendarError _ => NONE

  fun instantFromUnixReal (r : real) : DateTime.instant option =
    if not (Real.isFinite r) then NONE
    else
      let
        val whole = Real.realFloor r
        val frac = r - whole
        val secsBig = Real.toLargeInt IEEEReal.TO_ZERO whole
        val nanos = Real.round (frac * 1.0e9)
        val (sAdj, nAdj) =
          if nanos >= nanosPerSec then (IntInf.+ (secsBig, IntInf.fromInt 1), nanos - nanosPerSec)
          else if nanos < 0 then (IntInf.- (secsBig, IntInf.fromInt 1), nanos + nanosPerSec)
          else (secsBig, nanos)
        val inst = DateTime.instantFromEpochSeconds (sAdj, nAdj)
      in
        if inValidRange inst then SOME inst else NONE
      end
      handle CivilDate.CalendarError _ => NONE
           | Overflow => NONE

  fun instantFromNum (nk : num_kind, asUnix : bool) : DateTime.instant option =
    case nk of
      NoNum => NONE
    | NumInt iv =>
        if asUnix then
          let
            val inst = DateTime.instantFromEpochSeconds (Int64.toLarge iv, 0)
          in
            if inValidRange inst then SOME inst else NONE
          end
          handle CivilDate.CalendarError _ => NONE
        else
          instantFromJdReal (Real.fromLargeInt (Int64.toLarge iv))
    | NumReal rv =>
        if asUnix then instantFromUnixReal rv
        else instantFromJdReal rv

  fun parseTimeValue (nowFn : unit -> DateTime.instant, v : SqliteValue.value) : dt_state option =
    case v of
      SqliteValue.Null => NONE
    | SqliteValue.Blob _ => NONE
    | SqliteValue.Int iv =>
        SOME {instOpt = instantFromNum (NumInt iv, false), rawNum = NumInt iv, autoUsed = false,
              subsec = false, floorMode = false, was24 = false}
    | SqliteValue.Real rv =>
        if not (Real.isFinite rv) then NONE
        else
          SOME {instOpt = instantFromNum (NumReal rv, false), rawNum = NumReal rv, autoUsed = false,
                subsec = false, floorMode = false, was24 = false}
    | SqliteValue.Text s =>
        if Ascii.eqIgnoreCase (s, "now") then
          let
            val inst = nowFn ()
          in
            if inValidRange inst then
              SOME {instOpt = SOME inst, rawNum = NoNum, autoUsed = false,
                    subsec = false, floorMode = false, was24 = false}
            else NONE
          end
        else
          let
            val n = String.size s
          in
            case parseDatePart s of
              SOME (y, m, d, idx) =>
                if skipSpacesOnly (s, idx) = n then
                  (case makeDateTimeInstant (y, m, d, 0, 0, 0, 0, 0) of
                     NONE => NONE
                   | SOME inst =>
                       SOME {instOpt = SOME inst, rawNum = NoNum, autoUsed = false,
                             subsec = false, floorMode = false, was24 = false})
                else
                  let
                    val sep = String.sub (s, idx)
                  in
                    if sep = #" " orelse sep = #"T" orelse sep = #"t" then
                      let
                        val tStart = if sep = #" " then skipSpacesOnly (s, idx + 1) else idx + 1
                      in
                        case parseTimePart (s, tStart) of
                          NONE => NONE
                        | SOME (hh, mm, ss, nanos, idx2, is24) =>
                            (case parseTzSuffix (s, idx2) of
                               NONE => NONE
                             | SOME tzSec =>
                                 case makeDateTimeInstant (y, m, d, hh, mm, ss, nanos, tzSec) of
                                   NONE => NONE
                                 | SOME inst =>
                                     SOME {instOpt = SOME inst, rawNum = NoNum, autoUsed = false,
                                           subsec = false, floorMode = false,
                                           was24 = is24 andalso tzSec = 0})
                      end
                    else
                      NONE
                  end
            | NONE =>
                (case parseTimePart (s, 0) of
                   SOME (hh, mm, ss, nanos, idx2, is24) =>
                     (case parseTzSuffix (s, idx2) of
                        NONE => NONE
                      | SOME tzSec =>
                          case makeDateTimeInstant (2000, 1, 1, hh, mm, ss, nanos, tzSec) of
                            NONE => NONE
                          | SOME inst =>
                              SOME {instOpt = SOME inst, rawNum = NoNum, autoUsed = false,
                                    subsec = false, floorMode = false,
                                    was24 = is24 andalso tzSec = 0})
                 | NONE =>
                     (case parseNumericString s of
                        NoNum => NONE
                      | nk =>
                          SOME {instOpt = instantFromNum (nk, false), rawNum = nk, autoUsed = false,
                                subsec = false, floorMode = false, was24 = false}))
          end

  (* Map Basis Date.month <-> 1..12 *)
  fun basisMonthOf (m : int) : Date.month =
    case m of
      1 => Date.Jan | 2 => Date.Feb | 3 => Date.Mar | 4 => Date.Apr
    | 5 => Date.May | 6 => Date.Jun | 7 => Date.Jul | 8 => Date.Aug
    | 9 => Date.Sep | 10 => Date.Oct | 11 => Date.Nov | _ => Date.Dec

  fun intOfBasisMonth (m : Date.month) : int =
    case m of
      Date.Jan => 1 | Date.Feb => 2 | Date.Mar => 3 | Date.Apr => 4
    | Date.May => 5 | Date.Jun => 6 | Date.Jul => 7 | Date.Aug => 8
    | Date.Sep => 9 | Date.Oct => 10 | Date.Nov => 11 | Date.Dec => 12

  (* Convert an out-of-range year to an equivalent calendar year in 2000..2027
     with the same leap-year and day-of-week structure for OS timezone offset lookup. *)
  fun mapCycleYear (y : int) : int =
    let
      val r = y mod 28
    in
      2000 + r
    end

  fun utcToLocalInstant (inst : DateTime.instant) : DateTime.instant option =
    let
      val (secsBig, nanos) = DateTime.instantToEpochSeconds inst
    in
      (let
         val t = Time.fromSeconds (IntInf.toLarge secsBig)
         val d = Date.fromTimeLocal t
         val ld = CivilDate.fromYmd {year = Date.year d, month = intOfBasisMonth (Date.month d), day = Date.day d}
         val lt = TimeOfDay.fromHmsNano {hour = Date.hour d, minute = Date.minute d, second = Date.second d, nanosecond = nanos}
         val res = DateTime.instantFromUtcPlain (DateTime.makePlain (ld, lt))
       in
         if inValidRange res then SOME res else NONE
       end)
      handle Date.Date =>
        (let
           val p = DateTime.instantToUtcPlain inst
           val ymd = CivilDate.toYmd (DateTime.plainDate p)
           val cy = mapCycleYear (#year ymd)
           val cDate = CivilDate.fromYmd {year = cy, month = #month ymd, day = #day ymd}
           val cInst = DateTime.instantFromUtcPlain (DateTime.makePlain (cDate, DateTime.plainTime p))
           val (cSecs, _) = DateTime.instantToEpochSeconds cInst
           val t = Time.fromSeconds (IntInf.toLarge cSecs)
           val d = Date.fromTimeLocal t
           val ld = CivilDate.fromYmd {year = Date.year d, month = intOfBasisMonth (Date.month d), day = Date.day d}
           val lt = TimeOfDay.fromHmsNano {hour = Date.hour d, minute = Date.minute d, second = Date.second d, nanosecond = 0}
           val lInst = DateTime.instantFromUtcPlain (DateTime.makePlain (ld, lt))
           val diff = DateTime.instantDiff (cInst, lInst)
           val res = DateTime.instantAdd (inst, diff)
         in
           if inValidRange res then SOME res else NONE
         end
         handle _ => SOME inst)
      | Time.Time => SOME inst
      | CivilDate.CalendarError _ => NONE
    end

  fun localToUtcInstant (inst : DateTime.instant) : DateTime.instant option =
    let
      val p = DateTime.instantToUtcPlain inst
      val ymd = CivilDate.toYmd (DateTime.plainDate p)
      val tod = DateTime.plainTime p
      val nanos = TimeOfDay.nanosecond tod
    in
      (let
         val d = Date.date
           {year = #year ymd,
            month = basisMonthOf (#month ymd),
            day = #day ymd,
            hour = TimeOfDay.hour tod,
            minute = TimeOfDay.minute tod,
            second = TimeOfDay.second tod,
            offset = NONE}
         val t = Date.toTime d
         val secsBig = IntInf.fromLarge (Time.toSeconds t)
         val res = DateTime.instantFromEpochSeconds (secsBig, nanos)
       in
         if inValidRange res then SOME res else NONE
       end)
      handle Date.Date =>
        (let
           val cy = mapCycleYear (#year ymd)
           val d = Date.date
             {year = cy,
              month = basisMonthOf (#month ymd),
              day = #day ymd,
              hour = TimeOfDay.hour tod,
              minute = TimeOfDay.minute tod,
              second = TimeOfDay.second tod,
              offset = NONE}
           val t = Date.toTime d
           val secsBig = IntInf.fromLarge (Time.toSeconds t)
           val cUtc = DateTime.instantFromEpochSeconds (secsBig, 0)
           val cLocal = DateTime.instantFromUtcPlain
             (DateTime.makePlain
                (CivilDate.fromYmd {year = cy, month = #month ymd, day = #day ymd},
                 TimeOfDay.fromHms {hour = TimeOfDay.hour tod, minute = TimeOfDay.minute tod, second = TimeOfDay.second tod}))
           val diff = DateTime.instantDiff (cLocal, cUtc)
           val res = DateTime.instantAdd (inst, diff)
         in
           if inValidRange res then SOME res else NONE
         end
         handle _ => SOME inst)
      | Time.Time => SOME inst
      | CivilDate.CalendarError _ => NONE
    end

  fun parseRealModifierArg (s : string) : real option =
    let
      val n = String.size s
    in
      if n = 0 orelse CharVector.exists (fn c => c = #"~") s then NONE
      else
        let
          val smlStr =
            String.translate
              (fn #"-" => "~" | #"+" => "" | c => String.str c)
              s
        in
          case Real.fromString smlStr of
            SOME r => if Real.isFinite r then SOME r else NONE
          | NONE => NONE
        end
    end

  fun addMonthsAndFrac (inst : DateTime.instant, monthsReal : real, floorMode : bool) : DateTime.instant option =
    let
      val wholeMonthsReal = Real.realTrunc monthsReal
      val fracMonths = monthsReal - wholeMonthsReal
      val wholeMonths = Real.toInt IEEEReal.TO_ZERO wholeMonthsReal
      val p = DateTime.instantToUtcPlain inst
      val mode = if floorMode then CivilDate.ConstrainEndOfMonth else CivilDate.OverflowMonth
      val p1 = DateTime.plainAddPeriod mode (p, {years = 0, months = wholeMonths, weeks = 0, days = 0})
      val inst1 = DateTime.instantFromUtcPlain p1
      val extraNanos = Real.round (fracMonths * 30.0 * 86400.0 * 1.0e9)
      val inst2 = DateTime.instantAdd (inst1, DateTime.durationFromNanos (IntInf.fromInt extraNanos))
    in
      if inValidRange inst2 then SOME inst2 else NONE
    end
    handle CivilDate.CalendarError _ => NONE
         | Overflow => NONE

  fun addYearsAndFrac (inst : DateTime.instant, yearsReal : real, floorMode : bool) : DateTime.instant option =
    let
      val wholeYearsReal = Real.realTrunc yearsReal
      val fracYears = yearsReal - wholeYearsReal
      val wholeYears = Real.toInt IEEEReal.TO_ZERO wholeYearsReal
      val p = DateTime.instantToUtcPlain inst
      val mode = if floorMode then CivilDate.ConstrainEndOfMonth else CivilDate.OverflowMonth
      val p1 = DateTime.plainAddPeriod mode (p, {years = wholeYears, months = 0, weeks = 0, days = 0})
      val inst1 = DateTime.instantFromUtcPlain p1
      val extraNanos = Real.round (fracYears * 365.0 * 86400.0 * 1.0e9)
      val inst2 = DateTime.instantAdd (inst1, DateTime.durationFromNanos (IntInf.fromInt extraNanos))
    in
      if inValidRange inst2 then SOME inst2 else NONE
    end
    handle CivilDate.CalendarError _ => NONE
         | Overflow => NONE

  fun addDurationSeconds (inst : DateTime.instant, secsReal : real) : DateTime.instant option =
    let
      val whole = Real.realTrunc secsReal
      val frac = secsReal - whole
      val wholeSecBig = Real.toLargeInt IEEEReal.TO_ZERO whole
      val fracNanos = Real.round (frac * 1.0e9)
      val totalNanos = IntInf.+ (IntInf.* (wholeSecBig, nanosPerSecBig), IntInf.fromInt fracNanos)
      val res = DateTime.instantAdd (inst, DateTime.durationFromNanos totalNanos)
    in
      if inValidRange res then SOME res else NONE
    end
    handle CivilDate.CalendarError _ => NONE
         | Overflow => NONE

  fun sqliteWeekdayToCivil (n : int) : CivilDate.weekday option =
    case n of
      0 => SOME CivilDate.Sun
    | 1 => SOME CivilDate.Mon
    | 2 => SOME CivilDate.Tue
    | 3 => SOME CivilDate.Wed
    | 4 => SOME CivilDate.Thu
    | 5 => SOME CivilDate.Fri
    | 6 => SOME CivilDate.Sat
    | _ => NONE

  fun civilWeekdayToSqlite (w : CivilDate.weekday) : int =
    case w of
      CivilDate.Sun => 0
    | CivilDate.Mon => 1
    | CivilDate.Tue => 2
    | CivilDate.Wed => 3
    | CivilDate.Thu => 4
    | CivilDate.Fri => 5
    | CivilDate.Sat => 6

  fun splitWords (s : string) : string list =
    let
      val n = String.size s
      fun skipWS i =
        if i < n andalso Ascii.isSpace (String.sub (s, i)) then skipWS (i + 1) else i
      fun takeWord i =
        if i < n andalso not (Ascii.isSpace (String.sub (s, i))) then takeWord (i + 1) else i
      fun loop (i, acc) =
        let val i0 = skipWS i
        in
          if i0 >= n then List.rev acc
          else
            let val i1 = takeWord i0
            in loop (i1, String.substring (s, i0, i1 - i0) :: acc) end
        end
    in
      loop (0, [])
    end

  fun applyModifier (st : dt_state, modVal : SqliteValue.value) : dt_state option =
    case modVal of
      SqliteValue.Text modStr =>
        let
          val trimmed = Ascii.trim modStr
          val low = Ascii.toLower trimmed
          fun withInst (f : DateTime.instant -> dt_state option) : dt_state option =
            case #instOpt st of
              NONE => NONE
            | SOME inst => f inst
        in
          if low = "unixepoch" then
            (case (#rawNum st, #autoUsed st) of
               (NoNum, _) => NONE
             | (_, true) => NONE
             | (nk, false) =>
                 (case instantFromNum (nk, true) of
                    NONE => NONE
                  | SOME inst =>
                      SOME {instOpt = SOME inst, rawNum = NoNum, autoUsed = true,
                            subsec = #subsec st, floorMode = #floorMode st, was24 = false}))
          else if low = "julianday" then
            (case (#rawNum st, #autoUsed st) of
               (NoNum, _) => NONE
             | (_, true) => NONE
             | (nk, false) =>
                 (case instantFromNum (nk, false) of
                    NONE => NONE
                  | SOME inst =>
                      SOME {instOpt = SOME inst, rawNum = NoNum, autoUsed = true,
                            subsec = #subsec st, floorMode = #floorMode st, was24 = false}))
          else if low = "auto" then
            (case (#rawNum st, #autoUsed st) of
               (NoNum, _) =>
                 SOME {instOpt = #instOpt st, rawNum = NoNum, autoUsed = true,
                       subsec = #subsec st, floorMode = #floorMode st, was24 = #was24 st}
             | (_, true) => NONE
             | (nk, false) =>
                 let
                   val r =
                     case nk of
                       NumInt iv => Real.fromLargeInt (Int64.toLarge iv)
                     | NumReal rv => rv
                     | NoNum => 0.0
                   val asUnix = r < 0.0 orelse r >= maxAutoJd
                 in
                   case instantFromNum (nk, asUnix) of
                     NONE => NONE
                   | SOME inst =>
                       SOME {instOpt = SOME inst, rawNum = NoNum, autoUsed = true,
                             subsec = #subsec st, floorMode = #floorMode st, was24 = false}
                 end)
          else if low = "subsec" orelse low = "subsecond" then
            SOME {instOpt = #instOpt st, rawNum = #rawNum st, autoUsed = #autoUsed st,
                  subsec = true, floorMode = #floorMode st, was24 = #was24 st}
          else if low = "floor" then
            SOME {instOpt = #instOpt st, rawNum = #rawNum st, autoUsed = #autoUsed st,
                  subsec = #subsec st, floorMode = true, was24 = #was24 st}
          else if low = "ceiling" then
            SOME {instOpt = #instOpt st, rawNum = #rawNum st, autoUsed = #autoUsed st,
                  subsec = #subsec st, floorMode = false, was24 = #was24 st}
          else if low = "localtime" then
            withInst (fn inst =>
              case utcToLocalInstant inst of
                NONE => NONE
              | SOME inst2 =>
                  SOME {instOpt = SOME inst2, rawNum = NoNum, autoUsed = #autoUsed st,
                        subsec = #subsec st, floorMode = #floorMode st, was24 = false})
          else if low = "utc" then
            withInst (fn inst =>
              case localToUtcInstant inst of
                NONE => NONE
              | SOME inst2 =>
                  SOME {instOpt = SOME inst2, rawNum = NoNum, autoUsed = #autoUsed st,
                        subsec = #subsec st, floorMode = #floorMode st, was24 = false})
          else if low = "start of day" then
            withInst (fn inst =>
              let
                val d = DateTime.plainDate (DateTime.instantToUtcPlain inst)
                val inst2 = DateTime.instantFromUtcPlain (DateTime.makePlain (d, TimeOfDay.midnight))
              in
                SOME {instOpt = SOME inst2, rawNum = NoNum, autoUsed = #autoUsed st,
                      subsec = #subsec st, floorMode = #floorMode st, was24 = false}
              end)
          else if low = "start of month" then
            withInst (fn inst =>
              let
                val d = CivilDate.startOfMonth (DateTime.plainDate (DateTime.instantToUtcPlain inst))
                val inst2 = DateTime.instantFromUtcPlain (DateTime.makePlain (d, TimeOfDay.midnight))
              in
                SOME {instOpt = SOME inst2, rawNum = NoNum, autoUsed = #autoUsed st,
                      subsec = #subsec st, floorMode = #floorMode st, was24 = false}
              end)
          else if low = "start of year" then
            withInst (fn inst =>
              (let
                 val d = CivilDate.startOfYear (DateTime.plainDate (DateTime.instantToUtcPlain inst))
                 val inst2 = DateTime.instantFromUtcPlain (DateTime.makePlain (d, TimeOfDay.midnight))
               in
                 if inValidRange inst2 then
                   SOME {instOpt = SOME inst2, rawNum = NoNum, autoUsed = #autoUsed st,
                         subsec = #subsec st, floorMode = #floorMode st, was24 = false}
                 else NONE
               end
               handle CivilDate.CalendarError _ => NONE))
          else
            withInst (fn inst =>
              case splitWords low of
                ["weekday", nStr] =>
                  (case parseRealModifierArg nStr of
                     NONE => NONE
                   | SOME r =>
                       if r < 0.0 orelse r > 6.0 then NONE
                       else
                         let
                           val n = Real.round r
                         in
                           if Real.!= (Real.fromInt n, r) then NONE
                           else
                             case sqliteWeekdayToCivil n of
                               NONE => NONE
                             | SOME wd =>
                                 let
                                   val p = DateTime.instantToUtcPlain inst
                                   val d2 = CivilDate.onOrAfterWeekday (DateTime.plainDate p, wd)
                                   val inst2 = DateTime.instantFromUtcPlain (DateTime.makePlain (d2, DateTime.plainTime p))
                                 in
                                   if inValidRange inst2 then
                                     SOME {instOpt = SOME inst2, rawNum = NoNum, autoUsed = #autoUsed st,
                                           subsec = #subsec st, floorMode = #floorMode st, was24 = false}
                                   else NONE
                                 end
                         end)
              | [numStr, unitStr] =>
                  (case parseRealModifierArg numStr of
                     NONE => NONE
                   | SOME amount =>
                       let
                         val instOpt2 =
                           if unitStr = "day" orelse unitStr = "days" then
                             addDurationSeconds (inst, amount * 86400.0)
                           else if unitStr = "hour" orelse unitStr = "hours" then
                             addDurationSeconds (inst, amount * 3600.0)
                           else if unitStr = "minute" orelse unitStr = "minutes" then
                             addDurationSeconds (inst, amount * 60.0)
                           else if unitStr = "second" orelse unitStr = "seconds" then
                             addDurationSeconds (inst, amount)
                           else if unitStr = "month" orelse unitStr = "months" then
                             addMonthsAndFrac (inst, amount, #floorMode st)
                           else if unitStr = "year" orelse unitStr = "years" then
                             addYearsAndFrac (inst, amount, #floorMode st)
                           else
                             NONE
                       in
                         case instOpt2 of
                           NONE => NONE
                         | SOME inst2 =>
                             SOME {instOpt = SOME inst2, rawNum = NoNum, autoUsed = #autoUsed st,
                                   subsec = #subsec st, floorMode = #floorMode st, was24 = false}
                       end)
              | _ =>
                  let
                    val isNeg = String.size trimmed > 0 andalso String.sub (trimmed, 0) = #"-"
                    val isPos = String.size trimmed > 0 andalso String.sub (trimmed, 0) = #"+"
                    val body =
                      if isNeg orelse isPos then String.extract (trimmed, 1, NONE)
                      else trimmed
                    val sign = if isNeg then ~1.0 else 1.0
                  in
                    case parseTimePart (body, 0) of
                      SOME (hh, mm, ss, nanos, idx, _) =>
                        if idx = String.size body then
                          let
                            val totalSecs =
                              Real.fromInt ((hh * 3600) + (mm * 60) + ss)
                              + Real.fromInt nanos / 1.0e9
                          in
                            case addDurationSeconds (inst, sign * totalSecs) of
                              NONE => NONE
                            | SOME inst2 =>
                                SOME {instOpt = SOME inst2, rawNum = NoNum, autoUsed = #autoUsed st,
                                      subsec = #subsec st, floorMode = #floorMode st, was24 = false}
                          end
                        else NONE
                    | NONE => NONE
                  end)
        end
    | _ => NONE

  type resolved_dt =
    {inst : DateTime.instant,
     subsec : bool,
     was24 : bool}

  fun evalState (nowFn : unit -> DateTime.instant, args : SqliteValue.value list) : resolved_dt option =
    let
      val (tv, mods) =
        case args of
          [] => (SqliteValue.Text "now", [])
        | v :: rest => (v, rest)
    in
      case parseTimeValue (nowFn, tv) of
        NONE => NONE
      | SOME initSt =>
          let
            fun step (m, NONE) = NONE
              | step (m, SOME st) = applyModifier (st, m)
          in
            case List.foldl step (SOME initSt) mods of
              NONE => NONE
            | SOME st =>
                (case #instOpt st of
                   NONE => NONE
                 | SOME inst =>
                     if inValidRange inst then
                       SOME {inst = inst, subsec = #subsec st, was24 = #was24 st}
                     else NONE)
          end
    end

  fun formatYear (y : int) : string =
    if y < 0 then "-" ^ padInt (4, ~y)
    else padInt (4, y)

  fun formatDate (st : resolved_dt) : string =
    let
      val p =
        if #was24 st then
          let
            val prevInst = DateTime.instantAdd (#inst st, DateTime.durationFromSeconds (IntInf.fromInt ~86400))
          in
            DateTime.instantToUtcPlain prevInst
          end
        else if #subsec st then #1 (roundInstantToMillis (#inst st))
        else DateTime.instantToUtcPlain (#inst st)
      val ymd = CivilDate.toYmd (DateTime.plainDate p)
    in
      formatYear (#year ymd) ^ "-" ^ padInt (2, #month ymd) ^ "-" ^ padInt (2, #day ymd)
    end

  fun formatTime (st : resolved_dt) : string =
    if #was24 st then
      if #subsec st then "24:00:00.000" else "24:00:00"
    else if #subsec st then
      let
        val (p, ms) = roundInstantToMillis (#inst st)
        val t = DateTime.plainTime p
      in
        padInt (2, TimeOfDay.hour t) ^ ":"
        ^ padInt (2, TimeOfDay.minute t) ^ ":"
        ^ padInt (2, TimeOfDay.second t) ^ "."
        ^ padInt (3, ms)
      end
    else
      let
        val t = DateTime.plainTime (DateTime.instantToUtcPlain (#inst st))
      in
        padInt (2, TimeOfDay.hour t) ^ ":"
        ^ padInt (2, TimeOfDay.minute t) ^ ":"
        ^ padInt (2, TimeOfDay.second t)
      end

  fun formatDatetime (st : resolved_dt) : string =
    if #was24 st then
      let
        val prevInst = DateTime.instantAdd (#inst st, DateTime.durationFromSeconds (IntInf.fromInt ~86400))
        val ymd = CivilDate.toYmd (DateTime.plainDate (DateTime.instantToUtcPlain prevInst))
        val dStr = formatYear (#year ymd) ^ "-" ^ padInt (2, #month ymd) ^ "-" ^ padInt (2, #day ymd)
      in
        dStr ^ " " ^ formatTime st
      end
    else if #subsec st then
      let
        val (p, ms) = roundInstantToMillis (#inst st)
        val ymd = CivilDate.toYmd (DateTime.plainDate p)
        val t = DateTime.plainTime p
      in
        formatYear (#year ymd) ^ "-" ^ padInt (2, #month ymd) ^ "-" ^ padInt (2, #day ymd)
        ^ " " ^ padInt (2, TimeOfDay.hour t) ^ ":" ^ padInt (2, TimeOfDay.minute t)
        ^ ":" ^ padInt (2, TimeOfDay.second t) ^ "." ^ padInt (3, ms)
      end
    else
      let
        val p = DateTime.instantToUtcPlain (#inst st)
        val ymd = CivilDate.toYmd (DateTime.plainDate p)
        val t = DateTime.plainTime p
      in
        formatYear (#year ymd) ^ "-" ^ padInt (2, #month ymd) ^ "-" ^ padInt (2, #day ymd)
        ^ " " ^ padInt (2, TimeOfDay.hour t) ^ ":" ^ padInt (2, TimeOfDay.minute t)
        ^ ":" ^ padInt (2, TimeOfDay.second t)
      end

  (* SQLite %W week of year: 00..53, week 01 starts on first Monday of the year. *)
  fun weekOfYearMonday (d : CivilDate.t) : int =
    let
      val {year, dayOfYear} = CivilDate.toOrdinal d (* 1..366 *)
      val jan1 = CivilDate.fromYmd {year = year, month = 1, day = 1}
      val jan1Wday = civilWeekdayToSqlite (CivilDate.weekday jan1) (* 0=Sun..6=Sat *)
      val daysToFirstMon = (8 - jan1Wday) mod 7
      val doy0 = dayOfYear - 1
    in
      if doy0 < daysToFirstMon then 0
      else ((doy0 - daysToFirstMon) div 7) + 1
    end

  fun roundedEpochMillis (inst : DateTime.instant) : IntInf.int =
    let
      val (secsBig, nanos) = DateTime.instantToEpochSeconds inst
      val ms = (nanos + 500000) div 1000000
    in
      IntInf.+ (IntInf.* (secsBig, IntInf.fromInt 1000), IntInf.fromInt ms)
    end

  fun formatStrftime (fmt : string, st : resolved_dt) : string option =
    let
      val (p, ms) = roundInstantToMillis (#inst st)
      val d = DateTime.plainDate p
      val t = DateTime.plainTime p
      val ymd = CivilDate.toYmd d
      val {dayOfYear, ...} = CivilDate.toOrdinal d
      val wd = civilWeekdayToSqlite (CivilDate.weekday d)
      val isoWd = CivilDate.weekdayToIso (CivilDate.weekday d)
      val hh = TimeOfDay.hour t
      val hh12 = let val h = hh mod 12 in if h = 0 then 12 else h end
      val mm = TimeOfDay.minute t
      val ss = TimeOfDay.second t
      val epochMs = roundedEpochMillis (#inst st)
      val jd = DateTime.instantToJulianDate (#inst st)
      val n = String.size fmt
      val buf = CharBuf.new n
      fun pushEpoch () =
        if #subsec st then
          let
            val neg = IntInf.< (epochMs, 0)
            val absMs = IntInf.abs epochMs
            val whole = IntInf.div (absMs, 1000)
            val frac = IntInf.toInt (IntInf.mod (absMs, 1000))
          in
            if neg then CharBuf.pushChar (buf, #"-") else ();
            CharBuf.pushString (buf, IntInf.toString whole);
            CharBuf.pushChar (buf, #".");
            CharBuf.pushString (buf, padInt (3, frac))
          end
        else
          let
            val wholeSec = IntInf.div (epochMs, 1000)
            val s = IntInf.toString wholeSec
          in
            CharVector.app (fn c =>
              if c = #"~" then CharBuf.pushChar (buf, #"-")
              else CharBuf.pushChar (buf, c)) s
          end
      fun loop i =
        if i >= n then SOME (CharBuf.toString buf)
        else
          let
            val c = String.sub (fmt, i)
          in
            if c <> #"%" then
              (CharBuf.pushChar (buf, c); loop (i + 1))
            else if i + 1 >= n then
              NONE
            else
              let
                val spec = String.sub (fmt, i + 1)
                val ok =
                  case spec of
                    #"d" => (CharBuf.pushString (buf, padInt (2, #day ymd)); true)
                  | #"e" => (CharBuf.pushString (buf, padIntBlank (2, #day ymd)); true)
                  | #"f" => (CharBuf.pushString (buf, padInt (2, ss) ^ "." ^ padInt (3, ms)); true)
                  | #"F" => (CharBuf.pushString (buf, formatYear (#year ymd) ^ "-" ^ padInt (2, #month ymd) ^ "-" ^ padInt (2, #day ymd)); true)
                  | #"H" => (CharBuf.pushString (buf, padInt (2, hh)); true)
                  | #"I" => (CharBuf.pushString (buf, padInt (2, hh12)); true)
                  | #"j" => (CharBuf.pushString (buf, padInt (3, dayOfYear)); true)
                  | #"J" =>
                      let
                        val raw = Real.fmt (StringCvt.GEN (SOME 16)) jd
                        val fixed = String.map (fn #"~" => #"-" | ch => ch) raw
                      in
                        CharBuf.pushString (buf, fixed); true
                      end
                  | #"k" => (CharBuf.pushString (buf, padIntBlank (2, hh)); true)
                  | #"l" => (CharBuf.pushString (buf, padIntBlank (2, hh12)); true)
                  | #"m" => (CharBuf.pushString (buf, padInt (2, #month ymd)); true)
                  | #"M" => (CharBuf.pushString (buf, padInt (2, mm)); true)
                  | #"p" => (CharBuf.pushString (buf, if hh < 12 then "AM" else "PM"); true)
                  | #"P" => (CharBuf.pushString (buf, if hh < 12 then "am" else "pm"); true)
                  | #"R" => (CharBuf.pushString (buf, padInt (2, hh) ^ ":" ^ padInt (2, mm)); true)
                  | #"s" => (pushEpoch (); true)
                  | #"S" => (CharBuf.pushString (buf, padInt (2, ss)); true)
                  | #"T" => (CharBuf.pushString (buf, padInt (2, hh) ^ ":" ^ padInt (2, mm) ^ ":" ^ padInt (2, ss)); true)
                  | #"u" => (CharBuf.pushString (buf, Int.toString isoWd); true)
                  | #"w" => (CharBuf.pushString (buf, Int.toString wd); true)
                  | #"W" => (CharBuf.pushString (buf, padInt (2, weekOfYearMonday d)); true)
                  | #"Y" => (CharBuf.pushString (buf, formatYear (#year ymd)); true)
                  | #"%" => (CharBuf.pushChar (buf, #"%"); true)
                  | _ => false
              in
                if ok then loop (i + 2) else NONE
              end
          end
    in
      loop 0
    end

  fun fnDateWithNow (nowFn : unit -> DateTime.instant) (args : SqliteValue.value list) : SqliteValue.value =
    case evalState (nowFn, args) of
      NONE => SqliteValue.Null
    | SOME st => SqliteValue.Text (formatDate st)

  fun fnTimeWithNow (nowFn : unit -> DateTime.instant) (args : SqliteValue.value list) : SqliteValue.value =
    case evalState (nowFn, args) of
      NONE => SqliteValue.Null
    | SOME st => SqliteValue.Text (formatTime st)

  fun fnDatetimeWithNow (nowFn : unit -> DateTime.instant) (args : SqliteValue.value list) : SqliteValue.value =
    case evalState (nowFn, args) of
      NONE => SqliteValue.Null
    | SOME st => SqliteValue.Text (formatDatetime st)

  fun fnJuliandayWithNow (nowFn : unit -> DateTime.instant) (args : SqliteValue.value list) : SqliteValue.value =
    case evalState (nowFn, args) of
      NONE => SqliteValue.Null
    | SOME st => SqliteValue.Real (DateTime.instantToJulianDate (#inst st))

  fun fnUnixepochWithNow (nowFn : unit -> DateTime.instant) (args : SqliteValue.value list) : SqliteValue.value =
    case evalState (nowFn, args) of
      NONE => SqliteValue.Null
    | SOME st =>
        let
          val epochMs = roundedEpochMillis (#inst st)
        in
          if #subsec st then
            SqliteValue.Real (Real.fromLargeInt epochMs / 1000.0)
          else
            SqliteValue.Int (Int64.fromLarge (IntInf.div (epochMs, 1000)))
        end

  fun fnStrftimeWithNow (nowFn : unit -> DateTime.instant) (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [] => SqliteValue.Null
    | fmtVal :: rest =>
        if SqliteValue.isNull fmtVal then SqliteValue.Null
        else
          (case evalState (nowFn, rest) of
             NONE => SqliteValue.Null
           | SOME st =>
               (case formatStrftime (SqliteValue.toText fmtVal, st) of
                  NONE => SqliteValue.Null
                | SOME s => SqliteValue.Text s))

  fun fnTimediffWithNow (nowFn : unit -> DateTime.instant) (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [aVal, bVal] =>
        (case (parseTimeValue (nowFn, aVal), parseTimeValue (nowFn, bVal)) of
           (SOME stA, SOME stB) =>
             (case (#instOpt stA, #instOpt stB) of
                (SOME instA, SOME instB) =>
                  let
                    val cmp = DateTime.compareInstant (instA, instB)
                    val (signStr, laterInst, earlierInst) =
                      case cmp of
                        LESS => ("-", instB, instA)
                      | EQUAL => ("+", instA, instB)
                      | GREATER => ("+", instA, instB)
                    val (pL, msL) = roundInstantToMillis laterInst
                    val (pE, msE) = roundInstantToMillis earlierInst
                    val ymdL = CivilDate.toYmd (DateTime.plainDate pL)
                    val ymdE = CivilDate.toYmd (DateTime.plainDate pE)
                    val tL = DateTime.plainTime pL
                    val tE = DateTime.plainTime pE

                    val ms0 = msL - msE
                    val (msOut, cSec) = if ms0 < 0 then (ms0 + 1000, 1) else (ms0, 0)
                    val sec0 = TimeOfDay.second tL - TimeOfDay.second tE - cSec
                    val (secOut, cMin) = if sec0 < 0 then (sec0 + 60, 1) else (sec0, 0)
                    val min0 = TimeOfDay.minute tL - TimeOfDay.minute tE - cMin
                    val (minOut, cHour) = if min0 < 0 then (min0 + 60, 1) else (min0, 0)
                    val hr0 = TimeOfDay.hour tL - TimeOfDay.hour tE - cHour
                    val (hrOut, cDay) = if hr0 < 0 then (hr0 + 24, 1) else (hr0, 0)

                    val day0 = #day ymdL - #day ymdE - cDay
                    fun prevMonth (y : int, m : int) : int * int =
                      if m = 1 then (y - 1, 12) else (y, m - 1)
                    fun nextMonth (y : int, m : int) : int * int =
                      if m = 12 then (y + 1, 1) else (y, m + 1)
                    fun borrowDays (d : int, cMonAcc : int, by : int, bm : int) : int * int =
                      if d >= 0 then (d, cMonAcc)
                      else
                        let
                          val dm = CivilDate.daysInMonth (by, bm)
                          val (ny, nm) =
                            case cmp of
                              LESS => nextMonth (by, bm)
                            | _ => prevMonth (by, bm)
                        in
                          borrowDays (d + dm, cMonAcc + 1, ny, nm)
                        end
                    val (initBy, initBm) =
                      case cmp of
                        LESS => (#year ymdE, #month ymdE)
                      | _ => prevMonth (#year ymdL, #month ymdL)
                    val (dayOut, cMon) = borrowDays (day0, 0, initBy, initBm)

                    val mon0 = #month ymdL - #month ymdE - cMon
                    val (monOut, cYear) = if mon0 < 0 then (mon0 + 12, 1) else (mon0, 0)
                    val yearOut = #year ymdL - #year ymdE - cYear
                  in
                    SqliteValue.Text
                      (signStr ^ padInt (4, yearOut) ^ "-" ^ padInt (2, monOut) ^ "-" ^ padInt (2, dayOut)
                       ^ " " ^ padInt (2, hrOut) ^ ":" ^ padInt (2, minOut) ^ ":" ^ padInt (2, secOut)
                       ^ "." ^ padInt (3, msOut))
                  end
              | _ => SqliteValue.Null)
         | _ => SqliteValue.Null)
    | _ => SqliteValue.Null

  val fnDate : SqliteValue.value list -> SqliteValue.value = fnDateWithNow DateTime.now
  val fnTime : SqliteValue.value list -> SqliteValue.value = fnTimeWithNow DateTime.now
  val fnDatetime : SqliteValue.value list -> SqliteValue.value = fnDatetimeWithNow DateTime.now
  val fnJulianday : SqliteValue.value list -> SqliteValue.value = fnJuliandayWithNow DateTime.now
  val fnUnixepoch : SqliteValue.value list -> SqliteValue.value = fnUnixepochWithNow DateTime.now
  val fnStrftime : SqliteValue.value list -> SqliteValue.value = fnStrftimeWithNow DateTime.now
  val fnTimediff : SqliteValue.value list -> SqliteValue.value = fnTimediffWithNow DateTime.now
end
