(* Pure-SML Calendar, Time Zone, Financial Schedule, Format, and Time-Series
   Conformance Runner (docs/plans/lib/calendar.md, D10 & M11).
   Verifies offline pure-SML self-checks plus live differential parity against:
     1. Host ICU 74 (libicui18n.so.74 / ucal_open_74) across 13 calendar systems
        (11 exact systems with 0 diffs + Hebrew outside upstream ICU-22587 +
        Chinese outside documented ICU 74 Duffett-Smith midnight spans).
     2. Host /usr/bin/zdump and Python 3 zoneinfo across 28 global IANA zones
        (1900..2100, pre-1970, DST gaps/folds) + full /usr/share/zoneinfo sweep.
     3. Host /usr/share/zoneinfo/leap-seconds.list entry-for-entry parity with
        DateTime.defaultIersLeapTable and DateTime.parseLeapSecondsList.
     4. End-to-end CalendarSeries + PlotCalendar SVG 2 & PDF 2.0 export
        validation (SvgValidate & PdfValidate %PDF-2.0). *)
structure CalendarConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun hasPyCdll (libName : string) : bool =
    isExec "/usr/bin/python3" andalso
    OS.Process.isSuccess (OS.Process.system (
      "/usr/bin/python3 -c " ^ shQuote ("import ctypes; ctypes.CDLL('" ^ libName ^ "')") ^ " >/dev/null 2>&1"))

  fun runCommandOutput (prog : string, args : string list) : string option =
    let
      val proc = Unix.execute (prog, args)
      val out = TextIO.inputAll (Unix.textInstreamOf proc)
      val status = Unix.fromStatus (Unix.reap proc)
    in
      case status of
        Unix.W_EXITED => SOME out
      | _ => NONE
    end
    handle _ => NONE

  fun parseSignedAsciiInt (s : string) : int =
    let
      val n = String.size s
      val (neg, start) =
        if n > 0 andalso String.sub (s, 0) = #"-" then (true, 1)
        else if n > 0 andalso String.sub (s, 0) = #"+" then (false, 1)
        else (false, 0)
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, acc * 10 + (Char.ord (String.sub (s, i)) - 48))
      val mag = go (start, 0)
    in
      if neg then ~mag else mag
    end

  fun parseHmsColon (s : string) : int * int * int =
    case String.fields (fn c => c = #":") s of
      [h, m, sec] => (parseSignedAsciiInt h, parseSignedAsciiInt m, parseSignedAsciiInt sec)
    | _ => raise TimeZone.TimeZoneError ("Bad HMS string: " ^ s)

  fun parseMonthAbbr (m : string) : int =
    case m of
      "Jan" => 1 | "Feb" => 2 | "Mar" => 3 | "Apr" => 4
    | "May" => 5 | "Jun" => 6 | "Jul" => 7 | "Aug" => 8
    | "Sep" => 9 | "Oct" => 10 | "Nov" => 11 | "Dec" => 12
    | _ => raise TimeZone.TimeZoneError ("Unknown zdump month: " ^ m)

  fun stripPrefixVal (pref : string, s : string) : string =
    let
      val pLen = String.size pref
    in
      if String.size s >= pLen andalso String.substring (s, 0, pLen) = pref then
        String.extract (s, pLen, NONE)
      else
        raise TimeZone.TimeZoneError ("Expected prefix " ^ pref ^ " in " ^ s)
    end

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}
  fun hms (h, m, s) = TimeOfDay.fromHms {hour = h, minute = m, second = s}
  fun hmsn (h, m, s, n) = TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = n}
  fun mkPlain (y, m, d, hh, mm, ss) = DateTime.makePlain (ymd (y, m, d), hms (hh, mm, ss))
  fun utcInst (y, m, d, hh, mm, ss) = DateTime.instantFromUtcPlain (mkPlain (y, m, d, hh, mm, ss))
  fun rat (n, d) = Rational.make (IntInf.fromInt n, IntInf.fromInt d)

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun raisesTimeZoneError f =
    (ignore (f ()); false) handle TimeZone.TimeZoneError _ => true

  (* ---- Result accumulator ---- *)

  type ctx = {
    oracleEnabled : bool,
    verbose : bool,
    filter : string option,
    passN : int ref,
    failN : int ref,
    skipN : int ref,
    failuresRev : string list ref
  }

  fun wantCheck (c : ctx, name : string) : bool =
    case #filter c of
      NONE => true
    | SOME f => String.isSubstring f name

  fun recordPass (c : ctx, section : string, detail : string) : unit =
    (#passN c := !(#passN c) + 1;
     if #verbose c then print ("PASS calendarconf [" ^ section ^ "]: " ^ detail ^ "\n")
     else print ("PASS calendarconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, section : string, detail : string) : unit =
    (#failN c := !(#failN c) + 1;
     #failuresRev c := ("[" ^ section ^ "] " ^ detail) :: !(#failuresRev c);
     print ("FAIL calendarconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, section : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     print ("SKIP calendarconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, section : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, section, detail)
    else recordFail (c, section, detail)

  (* ---- Section 1: Pure-SML Offline Core Self-Checks ---- *)

  fun runCoreCivilAndDateTime (c : ctx) : unit =
    let
      (* 1a. Neri-Schneider EAF bijection & ISO-8601 week boundaries *)
      val () =
        if not (wantCheck (c, "core/civil-neri-schneider-isoweek")) then ()
        else
          let
            fun refIsLeap y = (y mod 4 = 0 andalso y mod 100 <> 0) orelse (y mod 400 = 0)
            fun verifyYears y =
              if y > 4000 then true
              else
                let
                  val leap = refIsLeap y
                  val jan1 = ymd (y, 1, 1)
                  val feb28 = ymd (y, 2, 28)
                  val mar1 = ymd (y, 3, 1)
                  val dec31 = ymd (y, 12, 31)
                in
                  CivilDate.isLeapYear y = leap
                  andalso CivilDate.toYmd jan1 = {year = y, month = 1, day = 1}
                  andalso CivilDate.toYmd dec31 = {year = y, month = 12, day = 31}
                  andalso CivilDate.diffDays (feb28, mar1) = (if leap then 2 else 1)
                  andalso CivilDate.fromIsoWeek (CivilDate.toIsoWeek jan1) = jan1
                  andalso CivilDate.fromIsoWeek (CivilDate.toIsoWeek dec31) = dec31
                  andalso verifyYears (y + 1)
                end
            val isoOk =
              CivilDate.isoWeeksInYear 2004 = 53
              andalso CivilDate.isoWeeksInYear 2020 = 53
              andalso CivilDate.isoWeeksInYear 2021 = 52
              andalso CivilDate.toIsoWeek (ymd (2019, 12, 30)) = {weekYear = 2020, week = 1, weekday = CivilDate.Mon}
              andalso CivilDate.toIsoWeek (ymd (2021, 1, 3)) = {weekYear = 2020, week = 53, weekday = CivilDate.Sun}
              andalso CivilDate.toIsoWeek (ymd (2026, 1, 1)) = {weekYear = 2026, week = 1, weekday = CivilDate.Thu}
              andalso CivilDate.fromJdn 2440588 = CivilDate.unixEpoch
              andalso CivilDate.fromMjd 40587 = CivilDate.unixEpoch
              andalso CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (ymd (2026, 1, 31), {years = 0, months = 1, weeks = 0, days = 0}) = ymd (2026, 2, 28)
              andalso CivilDate.addPeriod CivilDate.OverflowMonth (ymd (2026, 1, 31), {years = 0, months = 1, weeks = 0, days = 0}) = ymd (2026, 3, 3)
              andalso CivilDate.addPeriod CivilDate.PreserveEndOfMonth (ymd (2026, 2, 28), {years = 0, months = 1, weeks = 0, days = 0}) = ymd (2026, 3, 31)
              andalso raisesCalendarError (fn () =>
                CivilDate.addPeriod CivilDate.RejectInvalidDay (ymd (2026, 1, 31), {years = 0, months = 1, weeks = 0, days = 0}))
              andalso CivilDate.fromBasisDate (CivilDate.toBasisDateUtc CivilDate.unixEpoch) = CivilDate.unixEpoch
          in
            recordBool (c, "core/civil-neri-schneider-isoweek", verifyYears ~4000 andalso isoOk,
              "Neri-Schneider EAF bijection [-4000..+4000], ISO-8601 weeks (2004/2020-W53, 2026-W01), EOM policies, JDN/MJD")
          end

      (* 1b. TimeOfDay rounding/midnight wrap & DateTime duration group + JD/MJD *)
      val () =
        if not (wantCheck (c, "core/timeofday-and-datetime")) then ()
        else
          let
            val todOk =
              TimeOfDay.addNanosWrap (TimeOfDay.midnight, IntInf.fromInt ~1) = {time = TimeOfDay.maxTime, dayCarry = ~1}
              andalso TimeOfDay.addNanosWrap (TimeOfDay.maxTime, IntInf.fromInt 1) = {time = TimeOfDay.midnight, dayCarry = 1}
              andalso TimeOfDay.round (TimeOfDay.Hour, TimeOfDay.HalfEven) (hms (23, 30, 0)) = {time = TimeOfDay.midnight, dayCarry = 1}
              andalso TimeOfDay.round (TimeOfDay.Hour, TimeOfDay.HalfEven) (hms (22, 30, 0)) = {time = hms (22, 0, 0), dayCarry = 0}
              andalso TimeOfDay.round (TimeOfDay.Hour, TimeOfDay.HalfExpand) (hms (22, 30, 0)) = {time = hms (23, 0, 0), dayCarry = 0}
              andalso TimeOfDay.round (TimeOfDay.Minute, TimeOfDay.Ceil) (hmsn (23, 59, 0, 1)) = {time = TimeOfDay.midnight, dayCarry = 1}
              andalso TimeOfDay.truncate TimeOfDay.Second (hmsn (12, 34, 56, 987654321)) = hms (12, 34, 56)

            val dA = DateTime.durationFromDaysNanos (12, 34567890123)
            val dB = DateTime.durationFromNanos (IntInf.fromInt ~999999999)
            val dC = DateTime.durationFromMillis (IntInf.fromInt 86400500)
            val j2000 = utcInst (2000, 1, 1, 12, 0, 0)
            val bLeap = utcInst (2016, 12, 31, 23, 59, 59)
            val aLeap = utcInst (2017, 1, 1, 0, 0, 1)
            val dtOk =
              DateTime.durationAdd (dA, DateTime.zeroDuration) = dA
              andalso DateTime.durationAdd (dA, dB) = DateTime.durationAdd (dB, dA)
              andalso DateTime.durationAdd (DateTime.durationAdd (dA, dB), dC) = DateTime.durationAdd (dA, DateTime.durationAdd (dB, dC))
              andalso DateTime.durationAdd (dA, DateTime.durationNeg dA) = DateTime.zeroDuration
              andalso Real.== (DateTime.instantToJulianDate j2000, 2451545.0)
              andalso Real.== (DateTime.instantToModifiedJulianDate DateTime.unixEpochInstant, 40587.0)
              andalso DateTime.instantFromJulianDate 2451545.0 = j2000
              andalso DateTime.elapsedSiNanos DateTime.defaultIersLeapTable (bLeap, aLeap) = IntInf.fromInt 3000000000
          in
            recordBool (c, "core/timeofday-and-datetime", todOk andalso dtOk,
              "TimeOfDay rounding/midnight carry, DateTime duration Abelian group, JD/MJD (J2000.0), SI leap elapsed nanos")
          end

      (* 1c. DateRange.set Boolean algebra & Allen's 13 relations *)
      val () =
        if not (wantCheck (c, "core/daterange-and-allen")) then ()
        else
          let
            fun d n = CivilDate.addDays (ymd (2026, 1, 1), n)
            fun converse r =
              case r of
                DateRange.Before => DateRange.After | DateRange.After => DateRange.Before
              | DateRange.Meets => DateRange.MetBy | DateRange.MetBy => DateRange.Meets
              | DateRange.Overlaps => DateRange.OverlappedBy | DateRange.OverlappedBy => DateRange.Overlaps
              | DateRange.Starts => DateRange.StartedBy | DateRange.StartedBy => DateRange.Starts
              | DateRange.During => DateRange.Contains | DateRange.Contains => DateRange.During
              | DateRange.Finishes => DateRange.FinishedBy | DateRange.FinishedBy => DateRange.Finishes
              | DateRange.Equals => DateRange.Equals
            val allenCases = [
              ((0, 3), (5, 8), DateRange.Before),
              ((0, 3), (3, 6), DateRange.Meets),
              ((0, 5), (3, 8), DateRange.Overlaps),
              ((0, 8), (3, 8), DateRange.FinishedBy),
              ((0, 9), (3, 6), DateRange.Contains),
              ((0, 4), (0, 8), DateRange.Starts),
              ((2, 6), (2, 6), DateRange.Equals),
              ((0, 8), (0, 4), DateRange.StartedBy),
              ((3, 6), (0, 9), DateRange.During),
              ((3, 8), (0, 8), DateRange.Finishes),
              ((3, 8), (0, 5), DateRange.OverlappedBy),
              ((3, 6), (0, 3), DateRange.MetBy),
              ((5, 8), (0, 3), DateRange.After)
            ]
            val allenOk =
              List.all (fn ((a1, a2), (b1, b2), exp) =>
                let
                  val ra = DateRange.halfOpen (d a1, d a2)
                  val rb = DateRange.halfOpen (d b1, d b2)
                  fun mkP k = DateTime.makePlain (d 0, TimeOfDay.fromSeconds (k * 60))
                  val pa = DateRange.makePlainInterval (mkP a1, mkP a2)
                  val pb = DateRange.makePlainInterval (mkP b1, mkP b2)
                  val ia = DateRange.makeInstantInterval (DateTime.instantFromUtcPlain (mkP a1), DateTime.instantFromUtcPlain (mkP a2))
                  val ib = DateRange.makeInstantInterval (DateTime.instantFromUtcPlain (mkP b1), DateTime.instantFromUtcPlain (mkP b2))
                in
                  DateRange.allen (ra, rb) = SOME exp
                  andalso DateRange.allen (rb, ra) = SOME (converse exp)
                  andalso DateRange.plainIntervalAllen (pa, pb) = SOME exp
                  andalso DateRange.instantIntervalAllen (ia, ib) = SOME exp
                end) allenCases
            val univ = DateRange.closed (d 0, d 30)
            val sA = DateRange.setFromList [DateRange.closed (d 1, d 5), DateRange.closed (d 6, d 10), DateRange.closed (d 20, d 22)]
            val sB = DateRange.setFromList [DateRange.closed (d 8, d 15), DateRange.closed (d 22, d 25)]
            fun comp s = DateRange.setComplementWithin {universe = univ, exclude = s}
            val setOk =
              Vector.length (DateRange.setRanges sA) = 2
              andalso DateRange.setTotalDays sA = IntInf.fromInt 13
              andalso comp (DateRange.setUnion (sA, sB)) = DateRange.setIntersect (comp sA, comp sB)
              andalso comp (DateRange.setIntersect (sA, sB)) = DateRange.setUnion (comp sA, comp sB)
              andalso DateRange.setDifference (sA, sB) = DateRange.setIntersect (sA, comp sB)
          in
            recordBool (c, "core/daterange-and-allen", allenOk andalso setOk,
              "DateRange.set coalescing & De Morgan laws + all 13 Allen relations across discrete/plain/instant intervals")
          end
    in () end

  fun runCoreSystemsBusinessFormatSeries (c : ctx) : unit =
    let
      (* 1d. All 16 CalendarSystem round-trips & pivot bucket contiguous tiling *)
      val () =
        if not (wantCheck (c, "core/calendar-systems-and-buckets")) then ()
        else
          let
            val systems = [
              CalendarSystem.Gregorian,
              CalendarSystem.Julian,
              CalendarSystem.JulianGregorian (ymd (1582, 10, 15)),
              CalendarSystem.IsoWeek,
              CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 10, labelByEndYear = true}),
              CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {pattern = (4, 4, 5), endMonth = 12, lastWeekday = CivilDate.Fri}),
              CalendarSystem.Hebrew,
              CalendarSystem.IslamicTabularCivil,
              CalendarSystem.IslamicTabularAstro,
              CalendarSystem.IslamicUmmAlQura,
              CalendarSystem.PersianAstro,
              CalendarSystem.PersianArithmetic,
              CalendarSystem.Chinese,
              CalendarSystem.Coptic,
              CalendarSystem.Ethiopic,
              CalendarSystem.IndianCivil,
              CalendarSystem.Japanese
            ]
            val grains = [
              CalendarSystem.GrainEra, CalendarSystem.GrainYear, CalendarSystem.GrainHalfYear,
              CalendarSystem.GrainQuarter, CalendarSystem.GrainMonth, CalendarSystem.GrainWeek,
              CalendarSystem.GrainDay
            ]
            val probes = [ymd (1970, 1, 1), ymd (2000, 3, 20), ymd (2019, 5, 1), ymd (2024, 2, 29), ymd (2025, 7, 25), ymd (2046, 10, 1)]
            val rtAndBucketsOk =
              List.all (fn sys =>
                CalendarSystem.systemFromId (CalendarSystem.systemId sys) = SOME sys
                andalso List.all (fn d =>
                  let val cd = CalendarSystem.fromCivilDate sys d
                  in
                    CalendarSystem.toCivilDate cd = d
                    andalso CalendarSystem.isValidCalDate cd
                    andalso List.all (fn g =>
                      let
                        val b = CalendarSystem.bucketOf (sys, g) d
                        val br = CalendarSystem.bucketRange b
                      in
                        case DateRange.bounds br of
                          NONE => false
                        | SOME {first, last} =>
                            let
                              val fwdOk =
                                if last = CivilDate.maxDate then
                                  raisesCalendarError (fn () => CalendarSystem.stepBucket (b, 1))
                                else
                                  let val bn = CalendarSystem.stepBucket (b, 1)
                                  in
                                    DateRange.adjacent (br, CalendarSystem.bucketRange bn)
                                    andalso CalendarSystem.compareBucket (b, bn) = LESS
                                    andalso CalendarSystem.stepBucket (bn, ~1) = b
                                  end
                              val bwdOk =
                                if first = CivilDate.minDate then
                                  raisesCalendarError (fn () => CalendarSystem.stepBucket (b, ~1))
                                else
                                  let val bp = CalendarSystem.stepBucket (b, ~1)
                                  in
                                    DateRange.adjacent (CalendarSystem.bucketRange bp, br)
                                    andalso CalendarSystem.compareBucket (bp, b) = LESS
                                    andalso CalendarSystem.stepBucket (bp, 1) = b
                                  end
                            in
                              DateRange.contains (br, d)
                              andalso CalendarSystem.bucketOf (sys, g) first = b
                              andalso CalendarSystem.bucketOf (sys, g) last = b
                              andalso fwdOk andalso bwdOk
                            end
                      end) grains
                  end) probes) systems
            val hebrew5807Ok =
              CalendarSystem.toCivilDate {system = CalendarSystem.Hebrew, era = 1, year = 5806, month = 7, isLeapMonth = false, day = 1} = ymd (2045, 9, 12)
              andalso CalendarSystem.toCivilDate {system = CalendarSystem.Hebrew, era = 1, year = 5807, month = 7, isLeapMonth = false, day = 1} = ymd (2046, 10, 1)
            val chinese1987Ok =
              CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (1987, 7, 26))
                = {system = CalendarSystem.Chinese, era = 78, year = 4, month = 6, isLeapMonth = true, day = 1}
              andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (1987, 9, 10))
                = {system = CalendarSystem.Chinese, era = 78, year = 4, month = 7, isLeapMonth = false, day = 18}
          in
            recordBool (c, "core/calendar-systems-and-buckets", rtAndBucketsOk andalso hebrew5807Ok andalso chinese1987Ok,
              "all 16 CalendarSystem variants round-trip & 7-grain pivot bucket tiling + Hebrew 5807 & Chinese 1987 Leap M6")
          end

      (* 1e. BusinessCalendar bitmap vs rule fallback, UK/JP/FX, IMM/schedules, ISDA day counts *)
      val () =
        if not (wantCheck (c, "core/business-calendar-and-isda")) then ()
        else
          let
            val calIn = BusinessCalendar.compile {
              name = "InWin", compiledYears = (2020, 2030),
              weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [],
              rules = [
                BusinessCalendar.FixedDate {name = "NYD", month = 1, day = 1, observed = BusinessCalendar.NearestWeekday, fromYear = NONE, toYear = NONE},
                BusinessCalendar.EasterOffset {name = "GF", kind = BusinessCalendar.WesternGregorian, offsetDays = ~2, fromYear = NONE, toYear = NONE},
                BusinessCalendar.FixedDate {name = "Xmas", month = 12, day = 25, observed = BusinessCalendar.NextMonday, fromYear = NONE, toYear = NONE},
                BusinessCalendar.FixedDate {name = "Box", month = 12, day = 26, observed = BusinessCalendar.NextMonday, fromYear = NONE, toYear = NONE}
              ]
            }
            val calOut = BusinessCalendar.compile {
              name = "OutWin", compiledYears = (2000, 2001),
              weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [],
              rules = [
                BusinessCalendar.FixedDate {name = "NYD", month = 1, day = 1, observed = BusinessCalendar.NearestWeekday, fromYear = NONE, toYear = NONE},
                BusinessCalendar.EasterOffset {name = "GF", kind = BusinessCalendar.WesternGregorian, offsetDays = ~2, fromYear = NONE, toYear = NONE},
                BusinessCalendar.FixedDate {name = "Xmas", month = 12, day = 25, observed = BusinessCalendar.NextMonday, fromYear = NONE, toYear = NONE},
                BusinessCalendar.FixedDate {name = "Box", month = 12, day = 26, observed = BusinessCalendar.NextMonday, fromYear = NONE, toYear = NONE}
              ]
            }
            val eqOk =
              let
                fun loop i =
                  if i >= 730 then true
                  else
                    let val d = CivilDate.addDays (ymd (2025, 1, 1), i)
                    in BusinessCalendar.isBusinessDay (calIn, d) = BusinessCalendar.isBusinessDay (calOut, d) andalso loop (i + 1) end
              in
                loop 0
                andalso BusinessCalendar.businessDaysBetween (calIn, ymd (2025, 1, 1), ymd (2026, 12, 31))
                        = BusinessCalendar.businessDaysBetween (calOut, ymd (2025, 1, 1), ymd (2026, 12, 31))
                andalso BusinessCalendar.addBusinessDays (calIn, ymd (2025, 1, 2), 250)
                        = BusinessCalendar.addBusinessDays (calOut, ymd (2025, 1, 2), 250)
              end
            val ukCascadeOk =
              not (BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2021, 12, 27)))
              andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2021, 12, 28)))
              andalso BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2021, 12, 29))
              andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2022, 12, 26)))
              andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2022, 12, 27)))
            val jpOk =
              not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 3, 20)))
              andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 9, 22)))
              andalso BusinessCalendar.holidayNames (BusinessCalendar.jpTokyo, ymd (2026, 9, 22)) = ["Citizens' Holiday"]
              andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 9, 23)))
            val fxJoint = BusinessCalendar.joinIntersection ("TARGET2+NYSE", BusinessCalendar.target2, BusinessCalendar.usNyse)
            val fxAndSchedOk =
              (* 2026-05-01 Labour Day closed in TARGET2; 2026-07-03 Independence observed closed in NYSE *)
              not (BusinessCalendar.isBusinessDay (fxJoint, ymd (2026, 5, 1)))
              andalso not (BusinessCalendar.isBusinessDay (fxJoint, ymd (2026, 7, 3)))
              andalso BusinessCalendar.immDate (2026, 1) = ymd (2026, 3, 18)
              andalso BusinessCalendar.immDate (2026, 2) = ymd (2026, 6, 17)
              andalso BusinessCalendar.generateSchedule {
                effective = ymd (2026, 1, 15), termination = ymd (2027, 1, 1),
                tenor = BusinessCalendar.TenorMonths 3, calendar = BusinessCalendar.isoWeekends,
                roll = BusinessCalendar.Unadjusted, stub = BusinessCalendar.ShortFront,
                endOfMonth = false, maxPeriods = 10
              } = [ymd (2026, 1, 15), ymd (2026, 4, 1), ymd (2026, 7, 1), ymd (2026, 10, 1), ymd (2027, 1, 1)]
            val icma = BusinessCalendar.ActActIcma {frequency = 2, refStart = ymd (2026, 1, 15), refEnd = ymd (2026, 7, 15)}
            val isdaOk =
              BusinessCalendar.yearFractionRational BusinessCalendar.Act360 (ymd (2026, 1, 1), ymd (2026, 4, 1)) = rat (1, 4)
              andalso BusinessCalendar.yearFractionRational BusinessCalendar.Act365Fixed (ymd (2024, 1, 1), ymd (2025, 1, 1)) = rat (366, 365)
              andalso BusinessCalendar.yearFractionRational BusinessCalendar.ActActIsda (ymd (2024, 7, 1), ymd (2025, 7, 1)) = rat (66703, 66795)
              andalso BusinessCalendar.yearFractionRational icma (ymd (2026, 1, 15), ymd (2026, 4, 15)) = rat (45, 181)
              andalso BusinessCalendar.yearFractionRational BusinessCalendar.Thirty360Us (ymd (2025, 2, 28), ymd (2025, 3, 31)) = rat (1, 12)
              andalso BusinessCalendar.yearFractionRational BusinessCalendar.ThirtyE360Eurobond (ymd (2026, 1, 29), ymd (2026, 3, 31)) = rat (61, 360)
              andalso BusinessCalendar.yearFractionRational (BusinessCalendar.ThirtyE360Isda {isMaturity = false}) (ymd (2026, 1, 31), ymd (2026, 2, 28)) = rat (1, 12)
              andalso BusinessCalendar.yearFractionRational (BusinessCalendar.ThirtyE360Isda {isMaturity = true}) (ymd (2026, 1, 31), ymd (2026, 2, 28)) = rat (7, 90)
              andalso BusinessCalendar.yearFractionRational (BusinessCalendar.Bus252 BusinessCalendar.isoWeekends) (ymd (2026, 1, 5), ymd (2026, 1, 12)) = rat (5, 252)
          in
            recordBool (c, "core/business-calendar-and-isda", eqOk andalso ukCascadeOk andalso jpOk andalso fxAndSchedOk andalso isdaOk,
              "bitmap vs fallback, UK cascade, JP equinox/sandwich, TARGET2+NYSE FX, IMM/schedules, all 8 ISDA day counts")
          end

      (* 1f. RFC 5545 RRULE & CLDR/strftime/ISO 8601/RFC 3339/RFC 9557 IXDTF codecs *)
      val () =
        if not (wantCheck (c, "core/rrule-and-format-codecs")) then ()
        else
          let
            val lim = CalendarRecurrence.defaultLimits
            val rruleStr = "FREQ=MONTHLY;BYMONTH=3,6,9,12;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1"
            val rrule = CalendarRecurrence.parseRrule rruleStr
            val qEnds = CalendarRecurrence.occurrencesBetween lim (
              {dtStart = ymd (2026, 1, 1), rrule = rrule, rDates = [], exDates = []},
              DateRange.closed (ymd (2026, 1, 1), ymd (2026, 12, 31)))
            val rruleOk =
              CalendarRecurrence.toRruleString rrule = rruleStr
              andalso qEnds = [ymd (2026, 3, 31), ymd (2026, 6, 30), ymd (2026, 9, 30), ymd (2026, 12, 31)]
              andalso raisesCalendarError (fn () =>
                CalendarRecurrence.takeOccurrences {maxResults = 10, maxSteps = 500} (
                  {dtStart = ymd (2026, 1, 1), rrule = CalendarRecurrence.parseRrule "FREQ=DAILY;BYMONTH=2;BYMONTHDAY=31", rDates = [], exDates = []}, 1))

            val loc = CalendarFormat.enUsLocale
            val tzCache = TimeZone.defaultCache ()
            val iers = DateTime.defaultIersLeapTable
            val d = ymd (2026, 12, 8)
            val ixStr = "2026-12-08T09:30:00+01:00[Europe/Amsterdam][u-ca=hebrew]"
            val ixVal = CalendarFormat.fromRfc9557 {
              cache = tzCache, leapMode = DateTime.ValidateIersTable, leapTable = iers,
              offsetConflict = TimeZone.OffsetReject, disambiguation = TimeZone.DisambiguateCompatible
            } ixStr
            val fmtOk =
              CalendarFormat.parseCivilDate (loc, CalendarFormat.compileCldr "EEEE, MMMM d, yyyy G") "Tuesday, December 8, 2026 CE" = d
              andalso CalendarFormat.parseCivilDate (loc, CalendarFormat.compileStrftime "%G-W%V-%u") "2020-W53-4" = ymd (2020, 12, 31)
              andalso CalendarFormat.fromIsoDate (CalendarFormat.toIsoDate d) = d
              andalso CalendarFormat.fromRfc3339 {leapMode = DateTime.ValidateIersTable, leapTable = iers} "2016-12-31T23:59:60Z"
                      = DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (2016, 12, 31), TimeOfDay.maxTime))
              andalso raisesCalendarError (fn () =>
                CalendarFormat.fromRfc3339 {leapMode = DateTime.ValidateIersTable, leapTable = iers} "2026-05-10T12:00:60Z")
              andalso TimeZone.name (#zone (#zoned ixVal)) = "Europe/Amsterdam"
              andalso #calendar ixVal = SOME CalendarSystem.Hebrew
              andalso CalendarFormat.toRfc9557 ixVal = ixStr
          in
            recordBool (c, "core/rrule-and-format-codecs", rruleOk andalso fmtOk,
              "RFC 5545 RRULE, CLDR/strftime, ISO 8601, RFC 3339 (:60 IERS validation), RFC 9557 IXDTF round-trip")
          end

      (* 1g. CalendarSeries & PlotCalendar end-to-end SVG 2 + PDF 2.0 + PNG export *)
      val () =
        if not (wantCheck (c, "core/series-and-plot-export")) then ()
        else
          let
            val book = FontBook.default ()
            val loc = CalendarFormat.enUsLocale

            (* CalendarSeries pivot aggregation + gap fill + OHLC + asOfJoin *)
            val obs = Vector.fromList [
              {date = ymd (2026, 1, 5), value = 100.0},
              {date = ymd (2026, 1, 20), value = 108.0},
              {date = ymd (2026, 3, 10), value = 104.0}
            ]
            val agg = CalendarSeries.aggregateByBucket {
              system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainMonth,
              reduce = fn v => Vector.foldl (fn (o1, a) => a + #value o1) 0.0 v
            } obs
            val filled = CalendarSeries.fillMissingBuckets {default = fn _ => 0.0, maxBuckets = 12} agg
            val ohlc = CalendarSeries.ohlcByBucket {
              system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainMonth,
              price = fn x => x, volume = fn _ => 10.0
            } obs
            val seriesOk =
              Vector.length agg = 2
              andalso Vector.length filled = 3
              andalso Vector.length ohlc = 2
              andalso Real.== (#highVal (Vector.sub (ohlc, 0)), 108.0)

            (* PlotCalendar Figure 1: Recession-banded economic time series + step-hold *)
            val d0 = ymd (2020, 1, 1)
            val d1 = ymd (2026, 12, 31)
            val dAx = PlotCalendar.dateAxis {
              system = CalendarSystem.Gregorian, locale = loc, first = d0, last = d1, targetTicks = 6
            }
            val macroLayers =
              PlotCalendar.eventBands2d {
                axis = dAx, yRange = (0.0, 10.0), color = Color.fromRgb8 (180, 180, 195), opacity = 0.5
              } [DateRange.closed (ymd (2020, 2, 1), ymd (2020, 4, 30))]
              @ [
                Plot.withLabel "CPI" (PlotCalendar.timeSeries2d dAx (Vector.fromList [
                  {date = ymd (2020, 1, 15), value = 2.3}, {date = ymd (2022, 6, 15), value = 9.1},
                  {date = ymd (2024, 6, 15), value = 3.0}, {date = ymd (2026, 6, 15), value = 2.2}
                ])),
                Plot.withLabel "Rate" (PlotCalendar.stepHold2d dAx (Vector.fromList [
                  {date = ymd (2020, 1, 1), value = 1.75}, {date = ymd (2020, 3, 15), value = 0.25},
                  {date = ymd (2023, 7, 26), value = 5.50}, {date = ymd (2025, 12, 1), value = 3.75}
                ]))
              ]
            val pMacro =
              PlotCalendar.applyDateXAxis dAx
                (Plot.withSizePt (320.0, 180.0) (Plot.withTitle "Macro Time Series" (Plot.plot2d macroLayers)))

            (* PlotCalendar Figure 2: Business-day gap-compressed NYSE OHLC candlesticks *)
            val bStart = ymd (2026, 1, 5)
            val bEnd = ymd (2026, 1, 23)
            val bAx = PlotCalendar.businessDayAxis {
              calendar = BusinessCalendar.usNyse, locale = loc, first = bStart, last = bEnd, targetTicks = 5
            }
            val bDays = BusinessCalendar.businessDaysInRange {
              calendar = BusinessCalendar.usNyse, range = DateRange.closed (bStart, bEnd), maxDays = 30
            }
            val bars = Vector.fromList (List.tabulate (List.length bDays, fn i =>
              let val base = 150.0 + Real.fromInt i * 0.7
              in {
                date = List.nth (bDays, i),
                openVal = base - 0.8, highVal = base + 1.9,
                lowVal = base - 1.5, closeVal = base + (if i mod 2 = 0 then 1.2 else ~1.1)
              } end))
            val pCandle =
              PlotCalendar.applyBusinessDayXAxis bAx
                (Plot.withSizePt (320.0, 180.0) (Plot.withTitle "NYSE OHLC" (Plot.plot2d (
                  PlotCalendar.candlestick2d {
                    axis = bAx, upColor = Color.fromRgb8 (24, 150, 75),
                    downColor = Color.fromRgb8 (200, 45, 45), bodyWidthRatio = 0.65
                  } bars))))

            val fig = Plot.col 8.0 [Plot.single pMacro, Plot.single pCandle]
            val sc = Plot.toDraw book fig
            val svgDoc = SvgDraw.fromDraw sc
            val svgStr = Svg.toString svgDoc
            val svgOk = SvgValidate.isValid Svg.Svg2 svgDoc andalso ((ignore (Svg.parse svgStr); true) handle _ => false)
            val pdfDoc = PdfDraw.fromDraw (book, PdfDraw.defaultOptions) sc
            val pdfBytes = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) sc
            val pdfOk =
              PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc
              andalso Byte.unpackStringVec (Word8VectorSlice.slice (pdfBytes, 0, SOME 8)) = "%PDF-2.0"
            val img = Plot.toImage (book, {dpi = 72.0}) fig
            val pngDec = Png.decode (Png.encode img)
            val pngOk = Image.width pngDec = Image.width img andalso Image.height pngDec = Image.height img
          in
            recordBool (c, "core/series-and-plot-export", seriesOk andalso svgOk andalso pdfOk andalso pngOk,
              "CalendarSeries pivot/OHLC + PlotCalendar recession-band & candlestick export valid SvgValidate + PdfValidate %PDF-2.0 + PNG")
          end

      (* 1h. DoS / Security bomb guards sanity check *)
      val () =
        if not (wantCheck (c, "core/security-dos-guards")) then ()
        else
          let
            val defCache = TimeZone.defaultCache ()
            val ok =
              raisesTimeZoneError (fn () => TimeZone.load (defCache, "../etc/passwd"))
              andalso raisesTimeZoneError (fn () => TimeZone.fromTzifBytes ("Trunc", Word8Vector.fromList []))
              andalso raisesCalendarError (fn () => CivilDate.fromYmd {year = Option.valOf Int.maxInt, month = 1, day = 1})
              andalso raisesCalendarError (fn () => BusinessCalendar.compile {
                name = "Huge", compiledYears = (1900, 100000000),
                weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [], rules = []
              })
              andalso raisesCalendarError (fn () => DateRange.toList {range = DateRange.closed (CivilDate.minDate, CivilDate.maxDate), maxDays = 100})
              andalso raisesCalendarError (fn () => CalendarFormat.compileCldr "'unterminated")
          in
            recordBool (c, "core/security-dos-guards", ok,
              "path traversal, truncated TZif, Int.maxInt year, compile bitmap, range expansion & format guards active")
          end
    in () end

  (* ---- Section 2: Live Host Differential Oracles ---- *)

  val icuSystems : (string * CalendarSystem.system) list = [
    ("gregorian", CalendarSystem.Gregorian),
    ("julian", CalendarSystem.Julian),
    ("hebrew", CalendarSystem.Hebrew),
    ("islamic-civil", CalendarSystem.IslamicTabularCivil),
    ("islamic-tbla", CalendarSystem.IslamicTabularAstro),
    ("islamic-umalqura", CalendarSystem.IslamicUmmAlQura),
    ("persian-astro", CalendarSystem.PersianAstro),
    ("persian-arith", CalendarSystem.PersianArithmetic),
    ("chinese", CalendarSystem.Chinese),
    ("coptic", CalendarSystem.Coptic),
    ("ethiopic", CalendarSystem.Ethiopic),
    ("indian", CalendarSystem.IndianCivil),
    ("japanese", CalendarSystem.Japanese)
  ]

  val curatedIcuDates : CivilDate.t list = [
    ymd (1900, 1, 1), ymd (1900, 2, 28), ymd (1900, 3, 1),
    ymd (1912, 7, 29), ymd (1912, 7, 30),
    ymd (1926, 3, 21), ymd (1926, 3, 22), ymd (1926, 12, 24), ymd (1926, 12, 25),
    ymd (1954, 2, 3), ymd (1954, 3, 1),
    ymd (1970, 1, 1), ymd (1984, 2, 2),
    ymd (1987, 7, 26), ymd (1987, 9, 10),
    ymd (1989, 1, 7), ymd (1989, 1, 8),
    ymd (2000, 1, 1), ymd (2000, 2, 29), ymd (2000, 3, 20), ymd (2000, 3, 21),
    ymd (2019, 4, 30), ymd (2019, 5, 1),
    ymd (2023, 3, 22), ymd (2023, 9, 11), ymd (2023, 9, 16),
    ymd (2024, 2, 10), ymd (2024, 2, 29), ymd (2024, 3, 11), ymd (2024, 3, 20),
    ymd (2024, 3, 21), ymd (2024, 4, 9), ymd (2024, 9, 10), ymd (2024, 10, 3),
    ymd (2025, 1, 29), ymd (2025, 3, 20), ymd (2025, 3, 21), ymd (2025, 7, 25),
    ymd (2027, 2, 6), ymd (2030, 2, 3), ymd (2033, 12, 22),
    ymd (2045, 9, 12), ymd (2046, 10, 1), ymd (2046, 10, 2), ymd (2046, 11, 30),
    ymd (2057, 10, 3), ymd (2070, 3, 22), ymd (2077, 11, 16),
    ymd (2100, 2, 28), ymd (2100, 3, 1), ymd (2100, 12, 31)
  ]

  fun buildIcuSampleDates () : CivilDate.t list =
    let
      val r0 = CivilDate.toRataDie (ymd (1900, 1, 1))
      val r1 = CivilDate.toRataDie (ymd (2100, 12, 31))
      fun stride (rd, acc) =
        if rd > r1 then List.rev acc
        else stride (rd + 187, CivilDate.fromRataDie rd :: acc)
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: xs, acc) =
            if List.exists (fn y => y = x) acc then dedup (xs, acc)
            else dedup (xs, x :: acc)
    in
      dedup (stride (r0, []) @ curatedIcuDates, [])
    end

  fun runIcu74Oracle (c : ctx) : unit =
    let
      val want11 = wantCheck (c, "oracle/icu74-11-exact-systems")
      val wantHeb = wantCheck (c, "oracle/icu74-hebrew-and-icu22587")
      val wantCn = wantCheck (c, "oracle/icu74-chinese-and-pmo")
    in
      if not (want11 orelse wantHeb orelse wantCn) then ()
      else if not (#oracleEnabled c) then
        (if want11 then recordSkip (c, "oracle/icu74-11-exact-systems", "skipped (--no-oracle)") else ();
         if wantHeb then recordSkip (c, "oracle/icu74-hebrew-and-icu22587", "skipped (--no-oracle)") else ();
         if wantCn then recordSkip (c, "oracle/icu74-chinese-and-pmo", "skipped (--no-oracle)") else ())
      else if not (hasPyCdll "libicui18n.so.74") then
        (if want11 then recordSkip (c, "oracle/icu74-11-exact-systems", "libicui18n.so.74 unavailable") else ();
         if wantHeb then recordSkip (c, "oracle/icu74-hebrew-and-icu22587", "libicui18n.so.74 unavailable") else ();
         if wantCn then recordSkip (c, "oracle/icu74-chinese-and-pmo", "libicui18n.so.74 unavailable") else ())
      else
        withTempDir "calendarconf-icu" (fn dir =>
          let
            val dates = buildIcuSampleDates ()
            val dataPath = joinPath (dir, "rune_dates.txt")
            val pyPath = joinPath (dir, "icu74_oracle.py")
            val outPath = joinPath (dir, "icu74_out.txt")

            fun fmtDateLine d =
              let
                val {year, month, day} = CivilDate.toYmd d
                fun fmtOne (nm, sys) =
                  let val cd = CalendarSystem.fromCivilDate sys d
                  in nm ^ "=" ^ fmtInt (#era cd) ^ ":" ^ fmtInt (#year cd) ^ ":"
                     ^ fmtInt (#month cd) ^ ":" ^ (if #isLeapMonth cd then "1" else "0") ^ ":"
                     ^ fmtInt (#day cd) end
              in
                fmtInt year ^ "-" ^ fmtInt month ^ "-" ^ fmtInt day ^ "|"
                ^ String.concatWith "," (List.map fmtOne icuSystems)
              end
            val () = writeTextFile (dataPath, String.concatWith "\n" (List.map fmtDateLine dates) ^ "\n")

            val pyCode = String.concatWith "\n" [
              "import ctypes, datetime, sys",
              "icu = ctypes.CDLL('libicui18n.so.74')",
              "ucal_open = icu.ucal_open_74",
              "ucal_open.argtypes = [ctypes.c_void_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32)]",
              "ucal_open.restype = ctypes.c_void_p",
              "ucal_close = icu.ucal_close_74",
              "ucal_close.argtypes = [ctypes.c_void_p]",
              "ucal_setMillis = icu.ucal_setMillis_74",
              "ucal_setMillis.argtypes = [ctypes.c_void_p, ctypes.c_double, ctypes.POINTER(ctypes.c_int32)]",
              "ucal_get = icu.ucal_get_74",
              "ucal_get.argtypes = [ctypes.c_void_p, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32)]",
              "ucal_get.restype = ctypes.c_int32",
              "ucal_setGregorianChange = icu.ucal_setGregorianChange_74",
              "ucal_setGregorianChange.argtypes = [ctypes.c_void_p, ctypes.c_double, ctypes.POINTER(ctypes.c_int32)]",
              "tz = 'UTC'.encode('utf-16le')",
              "def mk(loc, julian=False, greg=False):",
              "  st = ctypes.c_int32(0)",
              "  c = ucal_open(tz, 3, loc, 0, ctypes.byref(st))",
              "  assert c and st.value == 0",
              "  if julian: ucal_setGregorianChange(c, 1e300, ctypes.byref(st))",
              "  elif greg: ucal_setGregorianChange(c, -1e300, ctypes.byref(st))",
              "  return c",
              "cals = {",
              "  'gregorian': mk(b'en@calendar=gregorian', greg=True),",
              "  'julian': mk(b'en@calendar=gregorian', julian=True),",
              "  'hebrew': mk(b'en@calendar=hebrew'),",
              "  'islamic-civil': mk(b'en@calendar=islamic-civil'),",
              "  'islamic-tbla': mk(b'en@calendar=islamic-tbla'),",
              "  'islamic-umalqura': mk(b'en@calendar=islamic-umalqura'),",
              "  'persian-astro': mk(b'en@calendar=persian'),",
              "  'persian-arith': mk(b'en@calendar=persian'),",
              "  'chinese': mk(b'en@calendar=chinese'),",
              "  'coptic': mk(b'en@calendar=coptic'),",
              "  'ethiopic': mk(b'en@calendar=ethiopic'),",
              "  'indian': mk(b'en@calendar=indian'),",
              "  'japanese': mk(b'en@calendar=japanese'),",
              "}",
              "def icu_norm(name, cal, ms):",
              "  st = ctypes.c_int32(0)",
              "  ucal_setMillis(cal, ms, ctypes.byref(st))",
              "  e = ucal_get(cal, 0, ctypes.byref(st))",
              "  y = ucal_get(cal, 1, ctypes.byref(st))",
              "  m = ucal_get(cal, 2, ctypes.byref(st))",
              "  lp = ucal_get(cal, 22, ctypes.byref(st))",
              "  d = ucal_get(cal, 5, ctypes.byref(st))",
              "  if name in ('gregorian', 'julian'): return (e, y, m + 1, 0, d)",
              "  if name == 'hebrew':",
              "    leap = ((7 * y + 1) % 19) < 7",
              "    if m <= 4: om, olp = m + 7, 0",
              "    elif m == 5: om, olp = 12, 0",
              "    elif m == 6: om, olp = (13, 1) if leap else (12, 0)",
              "    else: om, olp = m - 6, 0",
              "    return (1, y, om, olp, d)",
              "  if name in ('islamic-civil', 'islamic-tbla', 'islamic-umalqura', 'persian-astro', 'persian-arith', 'indian'):",
              "    return (1, y, m + 1, 0, d)",
              "  if name in ('coptic', 'ethiopic'): return (e, y, m + 1, 0, d)",
              "  if name == 'chinese': return (e, y, m + 1, lp, d)",
              "  if name == 'japanese': return (e - 231, y, m + 1, 0, d)",
              "  raise ValueError(name)",
              "def is_icu22587(dt):",
              "  return datetime.date(2045, 11, 10) <= dt <= datetime.date(2046, 11, 29)",
              "CN_ICU74_SPANS = [",
              "  (datetime.date(1906, 4, 23), datetime.date(1906, 5, 22)),",
              "  (datetime.date(1954, 2, 3), datetime.date(1954, 3, 4)),",
              "  (datetime.date(1955, 2, 22), datetime.date(1955, 3, 23)),",
              "  (datetime.date(1987, 7, 26), datetime.date(1987, 9, 22)),",
              "  (datetime.date(1999, 1, 17), datetime.date(1999, 2, 15)),",
              "  (datetime.date(2012, 8, 17), datetime.date(2012, 9, 15)),",
              "  (datetime.date(2018, 11, 7), datetime.date(2018, 12, 6)),",
              "  (datetime.date(2027, 2, 6), datetime.date(2027, 3, 7)),",
              "  (datetime.date(2030, 2, 2), datetime.date(2030, 3, 3)),",
              "  (datetime.date(2057, 9, 28), datetime.date(2057, 10, 27)),",
              "  (datetime.date(2070, 3, 12), datetime.date(2070, 4, 10)),",
              "]",
              "def is_icu74_cn_quirk(dt):",
              "  return any(a <= dt <= b for (a, b) in CN_ICU74_SPANS)",
              "exact11_ok = 0; exact11_err = []",
              "heb_ok = 0; heb_quirk = 0; heb_err = []",
              "cn_ok = 0; cn_quirk = 0; cn_err = []",
              "icu22587_seen = 0; cn1987_seen = 0",
              "with open(sys.argv[1]) as f:",
              "  for line in f:",
              "    line = line.strip()",
              "    if not line: continue",
              "    dstr, rest = line.split('|')",
              "    yy, mm, dd = map(int, dstr.split('-'))",
              "    dt = datetime.date(yy, mm, dd)",
              "    ms = datetime.datetime(yy, mm, dd, 12, 0, 0, tzinfo=datetime.timezone.utc).timestamp() * 1000.0",
              "    for item in rest.split(','):",
              "      nm, vals = item.split('=')",
              "      got = tuple(map(int, vals.split(':')))",
              "      exp = icu_norm(nm, cals[nm], ms)",
              "      if nm == 'hebrew':",
              "        if dt == datetime.date(2046, 10, 1) and exp == (1, 5806, 6, 0, 29): icu22587_seen = 1",
              "        if got == exp: heb_ok += 1",
              "        elif is_icu22587(dt): heb_quirk += 1",
              "        else: heb_err.append(f'{dstr}: got={got} icu={exp}')",
              "      elif nm == 'chinese':",
              "        if dt == datetime.date(1987, 9, 10) and exp == (78, 4, 7, 1, 18): cn1987_seen = 1",
              "        if got == exp: cn_ok += 1",
              "        elif is_icu74_cn_quirk(dt): cn_quirk += 1",
              "        else: cn_err.append(f'{dstr}: got={got} icu={exp}')",
              "      else:",
              "        if got == exp: exact11_ok += 1",
              "        else: exact11_err.append(f'{nm} {dstr}: got={got} icu={exp}')",
              "for c in cals.values(): ucal_close(c)",
              "with open(sys.argv[2], 'w') as out:",
              "  out.write(f'EXACT11_OK={exact11_ok} EXACT11_ERR={len(exact11_err)}\\n')",
              "  out.write(f'HEB_OK={heb_ok} HEB_QUIRK={heb_quirk} HEB_ERR={len(heb_err)} ICU22587={icu22587_seen}\\n')",
              "  out.write(f'CN_OK={cn_ok} CN_QUIRK={cn_quirk} CN_ERR={len(cn_err)} CN1987={cn1987_seen}\\n')",
              ""
            ]
            val () = writeTextFile (pyPath, pyCode)
            val rc = OS.Process.system (
              "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1")
            val resTxt = if isReadable outPath then trim (readTextFile outPath) else "oracle script failed"
            val lines = String.fields (fn ch => ch = #"\n") resTxt
            val line0 = if List.length lines >= 1 then List.nth (lines, 0) else ""
            val line1 = if List.length lines >= 2 then List.nth (lines, 1) else ""
            val line2 = if List.length lines >= 3 then List.nth (lines, 2) else ""

            val drHebOk =
              CalendarSystem.toCivilDate {system = CalendarSystem.Hebrew, era = 1, year = 5806, month = 7, isLeapMonth = false, day = 1} = ymd (2045, 9, 12)
              andalso CalendarSystem.toCivilDate {system = CalendarSystem.Hebrew, era = 1, year = 5807, month = 7, isLeapMonth = false, day = 1} = ymd (2046, 10, 1)
              andalso CivilDate.weekday (ymd (2046, 10, 1)) = CivilDate.Mon

            val pmoCnOk =
              CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (1987, 7, 26))
                = {system = CalendarSystem.Chinese, era = 78, year = 4, month = 6, isLeapMonth = true, day = 1}
              andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (1987, 9, 10))
                = {system = CalendarSystem.Chinese, era = 78, year = 4, month = 7, isLeapMonth = false, day = 18}
              andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (1954, 3, 1))
                = {system = CalendarSystem.Chinese, era = 77, year = 31, month = 1, isLeapMonth = false, day = 27}
              andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2057, 10, 3))
                = {system = CalendarSystem.Chinese, era = 79, year = 14, month = 9, isLeapMonth = false, day = 6}
              andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2070, 3, 22))
                = {system = CalendarSystem.Chinese, era = 79, year = 27, month = 2, isLeapMonth = false, day = 11}
          in
            if want11 then
              recordBool (c, "oracle/icu74-11-exact-systems",
                OS.Process.isSuccess rc andalso String.isSubstring "EXACT11_ERR=0" line0
                andalso not (String.isSubstring "EXACT11_OK=0 " line0),
                "libicui18n.so.74 100% exact parity across 11 systems 1900..2100 (" ^ line0 ^ ")")
            else ();
            if wantHeb then
              recordBool (c, "oracle/icu74-hebrew-and-icu22587",
                OS.Process.isSuccess rc andalso String.isSubstring "HEB_ERR=0" line1
                andalso String.isSubstring "ICU22587=1" line1 andalso drHebOk,
                "ICU 74 Hebrew parity outside documented ICU-22587 + D&R Mon 2046-10-01 RH 5807 (" ^ line1 ^ ")")
            else ();
            if wantCn then
              recordBool (c, "oracle/icu74-chinese-and-pmo",
                OS.Process.isSuccess rc andalso String.isSubstring "CN_ERR=0" line2
                andalso String.isSubstring "CN1987=1" line2 andalso pmoCnOk,
                "ICU 74 Chinese parity outside Duffett-Smith midnight spans + Meeus/PMO 1987 Leap M6 (" ^ line2 ^ ")")
            else ()
          end)
    end

  val differentialZones : string list = [
    "UTC",
    "Europe/Amsterdam", "Europe/London", "Europe/Paris", "Europe/Berlin",
    "Europe/Dublin", "Europe/Moscow",
    "America/New_York", "America/Chicago", "America/Los_Angeles",
    "America/Sao_Paulo", "America/St_Johns", "America/Phoenix", "America/Nuuk",
    "Asia/Tokyo", "Asia/Shanghai", "Asia/Kolkata", "Asia/Kathmandu",
    "Asia/Tehran", "Asia/Jerusalem", "Asia/Gaza",
    "Australia/Sydney", "Australia/Lord_Howe",
    "Pacific/Auckland", "Pacific/Chatham", "Pacific/Apia", "Pacific/Kiritimati",
    "Africa/Cairo"
  ]

  fun verifyZdumpLines (cache, text) =
    let
      val lines = String.fields (fn c => c = #"\n") text
      fun checkLine (line, (checked, failed)) =
        let
          val toks = String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r") line
        in
          case toks of
            [zone, _, uMon, uDay, uHms, uYear, "UT", "=", _, lMon, lDay, lHms, lYear, abbr, isDstTok, gmtOffTok] =>
              let
                val (uh, um, us) = parseHmsColon uHms
                val (lh, lm, ls) = parseHmsColon lHms
                val inst = utcInst (parseSignedAsciiInt uYear, parseMonthAbbr uMon, parseSignedAsciiInt uDay, uh, um, us)
                val expPlain = mkPlain (parseSignedAsciiInt lYear, parseMonthAbbr lMon, parseSignedAsciiInt lDay, lh, lm, ls)
                val expDst = stripPrefixVal ("isdst=", isDstTok) = "1"
                val expOff = parseSignedAsciiInt (stripPrefixVal ("gmtoff=", gmtOffTok))
                val tz = TimeZone.load (cache, zone)
                val z = TimeZone.fromInstant (tz, inst)
                val ok =
                  #localPlain z = expPlain
                  andalso #offsetSec (#info z) = expOff
                  andalso #isDst (#info z) = expDst
                  andalso #abbr (#info z) = abbr
              in
                if ok then (checked + 1, failed) else (checked + 1, failed + 1)
              end
          | _ => (checked, failed)
        end
    in
      List.foldl checkLine (0, 0) lines
    end

  fun runZdumpAndZoneinfoOracle (c : ctx) : unit =
    let
      val wantZd = wantCheck (c, "oracle/zdump-28-zones")
      val wantPy = wantCheck (c, "oracle/python-zoneinfo-and-sweep")
      val cache = TimeZone.defaultCache ()
    in
      if wantZd then
        if not (#oracleEnabled c) then
          recordSkip (c, "oracle/zdump-28-zones", "skipped (--no-oracle)")
        else if not (isExec "/usr/bin/zdump") then
          recordSkip (c, "oracle/zdump-28-zones", "/usr/bin/zdump unavailable")
        else
          let
            val outputs = [
              runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "1944,1946" :: differentialZones),
              runCommandOutput ("/usr/bin/zdump", ["-v", "-c", "2011,2013", "Pacific/Apia", "Europe/Moscow", "Asia/Tehran", "America/Sao_Paulo"]),
              runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "2024,2028" :: differentialZones),
              runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "2049,2052" :: differentialZones),
              runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "2099,2101" :: differentialZones)
            ]
            val (allExecOk, totalPts, failedPts) =
              List.foldl (fn (optOut, (execOk, tot, fail)) =>
                case optOut of
                  NONE => (false, tot, fail + 1)
                | SOME txt =>
                    let val (cnt, fl) = verifyZdumpLines (cache, txt)
                    in (execOk, tot + cnt, fail + fl) end)
                (true, 0, 0) outputs
          in
            recordBool (c, "oracle/zdump-28-zones",
              allExecOk andalso totalPts >= 600 andalso failedPts = 0,
              "/usr/bin/zdump -v across 28 global IANA zones 1944..2101 ("
              ^ Int.toString totalPts ^ " transition points, " ^ Int.toString failedPts ^ " mismatches)")
          end
      else ();

      if wantPy then
        if not (#oracleEnabled c) then
          recordSkip (c, "oracle/python-zoneinfo-and-sweep", "skipped (--no-oracle)")
        else if not (isExec "/usr/bin/python3" andalso isDir "/usr/share/zoneinfo") then
          recordSkip (c, "oracle/python-zoneinfo-and-sweep", "python3 or /usr/share/zoneinfo unavailable")
        else
          let
            val pyScript = String.concatWith "\n" [
              "import datetime, zoneinfo, sys",
              "zones = sys.argv[1:]",
              "stamps = [",
              "  (1900,1,15,12,0,0), (1945,6,15,12,0,0), (1969,12,31,23,59,59),",
              "  (1970,1,1,0,0,0), (2011,12,30,9,59,59), (2011,12,30,10,0,0),",
              "  (2024,1,15,12,0,0), (2024,7,15,12,0,0), (2025,3,30,1,0,0),",
              "  (2025,10,26,1,0,0), (2026,3,29,0,59,59), (2026,3,29,1,0,0),",
              "  (2026,4,5,15,0,0), (2026,10,4,15,30,0), (2026,10,25,0,59,59),",
              "  (2026,10,25,1,0,0), (2027,6,15,12,0,0), (2038,4,4,12,0,0),",
              "  (2045,1,15,12,0,0), (2045,7,15,12,0,0), (2050,1,15,12,0,0),",
              "  (2050,7,15,12,0,0), (2100,1,15,12,0,0), (2100,7,15,12,0,0)",
              "]",
              "for z in zones:",
              "  zi = zoneinfo.ZoneInfo(z)",
              "  for (y,m,d,hh,mm,ss) in stamps:",
              "    u = datetime.datetime(y,m,d,hh,mm,ss,tzinfo=datetime.timezone.utc)",
              "    l = u.astimezone(zi)",
              "    off = int(l.utcoffset().total_seconds())",
              "    dst = 1 if (l.dst() and l.dst().total_seconds() != 0) else 0",
              "    print(f'{z}|{y}|{m}|{d}|{hh}|{mm}|{ss}|{l.year}|{l.month}|{l.day}|{l.hour}|{l.minute}|{l.second}|{off}|{dst}|{l.tzname()}')"
            ]
            val (pyTotal, pyFailed) =
              case runCommandOutput ("/usr/bin/python3", "-c" :: pyScript :: differentialZones) of
                NONE => (0, 1)
              | SOME txt =>
                  List.foldl (fn (line, (checked, failed)) =>
                    if trim line = "" then (checked, failed)
                    else
                      case String.fields (fn ch => ch = #"|") (trim line) of
                        [zone, uy, um, ud, uh, umin, us, ly, lm, ld, lh, lmin, ls, offS, dstS, abbr] =>
                          let
                            val inst = utcInst (
                              parseSignedAsciiInt uy, parseSignedAsciiInt um, parseSignedAsciiInt ud,
                              parseSignedAsciiInt uh, parseSignedAsciiInt umin, parseSignedAsciiInt us)
                            val expPlain = mkPlain (
                              parseSignedAsciiInt ly, parseSignedAsciiInt lm, parseSignedAsciiInt ld,
                              parseSignedAsciiInt lh, parseSignedAsciiInt lmin, parseSignedAsciiInt ls)
                            val tz = TimeZone.load (cache, zone)
                            val z = TimeZone.fromInstant (tz, inst)
                            val ok =
                              #localPlain z = expPlain
                              andalso #offsetSec (#info z) = parseSignedAsciiInt offS
                              andalso #isDst (#info z) = (dstS = "1")
                              andalso #abbr (#info z) = abbr
                          in
                            if ok then (checked + 1, failed) else (checked + 1, failed + 1)
                          end
                      | _ => (checked + 1, failed + 1)) (0, 0) (String.fields (fn ch => ch = #"\n") txt)

            val pyFoldScript = String.concatWith "\n" [
              "import datetime, zoneinfo",
              "cases = [",
              "  ('Europe/Amsterdam',2026,10,25,2,30,0), ('Europe/Dublin',2026,10,25,1,30,0),",
              "  ('America/New_York',2026,11,1,1,30,0), ('America/Nuuk',2026,10,24,23,30,0),",
              "  ('Australia/Sydney',2026,4,5,2,30,0), ('Australia/Lord_Howe',2026,4,5,1,45,0),",
              "  ('Pacific/Chatham',2026,4,5,3,15,0), ('Africa/Cairo',2026,10,29,23,30,0)",
              "]",
              "for (z,y,m,d,hh,mm,ss) in cases:",
              "  zi = zoneinfo.ZoneInfo(z)",
              "  d0 = datetime.datetime(y,m,d,hh,mm,ss,fold=0,tzinfo=zi)",
              "  d1 = datetime.datetime(y,m,d,hh,mm,ss,fold=1,tzinfo=zi)",
              "  print(f'{z}|{y}|{m}|{d}|{hh}|{mm}|{ss}|{int(d0.timestamp())}|{int(d0.utcoffset().total_seconds())}|{int(d1.timestamp())}|{int(d1.utcoffset().total_seconds())}')"
            ]
            val (foldTotal, foldFailed) =
              case runCommandOutput ("/usr/bin/python3", ["-c", pyFoldScript]) of
                NONE => (0, 1)
              | SOME txt =>
                  List.foldl (fn (line, (checked, failed)) =>
                    if trim line = "" then (checked, failed)
                    else
                      case String.fields (fn ch => ch = #"|") (trim line) of
                        [zone, ys, ms, ds, hs, mins, ss, u0s, o0s, u1s, o1s] =>
                          let
                            val tz = TimeZone.load (cache, zone)
                            val p = mkPlain (
                              parseSignedAsciiInt ys, parseSignedAsciiInt ms, parseSignedAsciiInt ds,
                              parseSignedAsciiInt hs, parseSignedAsciiInt mins, parseSignedAsciiInt ss)
                            val expU0 = DateTime.instantFromEpochSeconds (IntInf.fromInt (parseSignedAsciiInt u0s), 0)
                            val expU1 = DateTime.instantFromEpochSeconds (IntInf.fromInt (parseSignedAsciiInt u1s), 0)
                            val ok =
                              case TimeZone.lookupLocal (tz, p) of
                                TimeZone.AmbiguousFold {earlier, earlierInfo, later, laterInfo} =>
                                  earlier = expU0 andalso #offsetSec earlierInfo = parseSignedAsciiInt o0s
                                  andalso later = expU1 andalso #offsetSec laterInfo = parseSignedAsciiInt o1s
                              | _ => false
                          in
                            if ok then (checked + 1, failed) else (checked + 1, failed + 1)
                          end
                      | _ => (checked + 1, failed + 1)) (0, 0) (String.fields (fn ch => ch = #"\n") txt)

            val sweepCache = TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = 32}
            val allZones = TimeZone.availableZones sweepCache
            val probe1 = utcInst (2026, 7, 1, 12, 0, 0)
            val probe2 = utcInst (2050, 1, 15, 12, 0, 0)
            val sweepOk =
              List.length allZones >= 400
              andalso List.all (fn zId =>
                let
                  val tz = TimeZone.load (sweepCache, zId)
                  val z1 = TimeZone.fromInstant (tz, probe1)
                  val z2 = TimeZone.fromInstant (tz, probe2)
                  val rtOk =
                    case TimeZone.lookupLocal (tz, #localPlain z1) of
                      TimeZone.Unique {instant, ...} => instant = probe1
                    | TimeZone.AmbiguousFold {earlier, later, ...} => earlier = probe1 orelse later = probe1
                    | TimeZone.SkippedGap _ => false
                in
                  TimeZone.name tz = zId
                  andalso #offsetSec (#info z1) >= ~89999 andalso #offsetSec (#info z1) <= 89999
                  andalso #offsetSec (#info z2) >= ~89999 andalso #offsetSec (#info z2) <= 89999
                  andalso rtOk
                end) allZones
          in
            recordBool (c, "oracle/python-zoneinfo-and-sweep",
              pyTotal = 672 andalso pyFailed = 0 andalso foldTotal = 8 andalso foldFailed = 0 andalso sweepOk,
              "Python 3 zoneinfo 28 zones x 24 timestamps (" ^ Int.toString pyTotal ^ " pts, 0 diffs) + 8 folds + full /usr/share/zoneinfo sweep ("
              ^ Int.toString (List.length allZones) ^ " TZif files)")
          end
      else ()
    end

  fun runLeapSecondsOracle (c : ctx) : unit =
    if not (wantCheck (c, "oracle/iers-leap-seconds-list")) then ()
    else if not (#oracleEnabled c) then
      recordSkip (c, "oracle/iers-leap-seconds-list", "skipped (--no-oracle)")
    else if not (isReadable "/usr/share/zoneinfo/leap-seconds.list") then
      recordSkip (c, "oracle/iers-leap-seconds-list", "/usr/share/zoneinfo/leap-seconds.list unavailable")
    else
      let
        val content = readTextFile "/usr/share/zoneinfo/leap-seconds.list"
        val parsed = DateTime.parseLeapSecondsList content
        val hostEntries = DateTime.leapEntries parsed
        val embeddedEntries = DateTime.leapEntries DateTime.defaultIersLeapTable
        val ok = List.length hostEntries = 28 andalso hostEntries = embeddedEntries
      in
        recordBool (c, "oracle/iers-leap-seconds-list", ok,
          "/usr/share/zoneinfo/leap-seconds.list (" ^ Int.toString (List.length hostEntries)
          ^ " entries) matches DateTime.defaultIersLeapTable entry-for-entry")
      end

  fun run (args : string list) : unit =
    let
      val oracleRef = ref true
      val verboseRef = ref false
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      val helpRef = ref false
      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--oracle-check" :: rest) = (oracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (_ :: rest) = parse rest
      val () = parse args
    in
      if !helpRef then
        print "Usage: bin/rune-external calendarconf [--oracle-check|--no-oracle] [--filter SUBSTR] [-v|--verbose]\n"
      else
        let
          val c : ctx = {
            oracleEnabled = !oracleRef,
            verbose = !verboseRef,
            filter = !filterRef,
            passN = ref 0,
            failN = ref 0,
            skipN = ref 0,
            failuresRev = ref []
          }
          val () = runCoreCivilAndDateTime c
          val () = runCoreSystemsBusinessFormatSeries c
          val () = runIcu74Oracle c
          val () = runZdumpAndZoneinfoOracle c
          val () = runLeapSecondsOracle c

          val failures = List.rev (!(#failuresRev c))
          val shown =
            if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef)
            else failures
          val () =
            if not (List.null shown) then
              (print "Failures:\n";
               List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown)
            else ()
          val passN = !(#passN c)
          val failN = !(#failN c)
          val skipN = !(#skipN c)
          val total = passN + failN + skipN
          val status = if failN = 0 then "PASS" else "FAIL"
        in
          print ("SUMMARY calendarconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          print (status ^ " calendarconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          if failN = 0 then () else Posix.Process.exit 0w1
        end
    end
end
