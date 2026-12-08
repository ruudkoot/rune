(* M13 capped-heap bomb-resistance proof: verifies all six lib/calendar
   adversarial bomb classes are cleanly rejected or bounded inside a hard
   16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. tzif-and-posix-bombs: truncated TZif, billion-transition timecnt,
        out-of-bounds typecnt/charcnt/desigidx, unsorted transitions,
        malformed/unterminated POSIX TZ strings, path-traversal zone names
     2. year-period-overflow-bombs: Int.minInt/Int.maxInt years/RD/offsets,
        massive addPeriod multipliers, durationScale overflow, extreme
        yearFractionRational spans
     3. rrule-starvation-bombs: unsatisfiable BYMONTH=2;BYMONTHDAY=31,
        COUNT=100000000, huge INTERVAL, malformed RRULE strings
     4. format-parser-leap-bombs: unterminated CLDR quote, 100k-char pattern,
        50k-digit fractional seconds, bogus :60 leap second under
        ValidateIersTable, malformed RFC 9557 critical/unknown annotations
     5. business-bitmap-schedule-bombs: compile over 100M years (> maxCompiledYears),
        inverted compiledYears, generateSchedule maxPeriods, businessDaysInRange maxDays
     6. range-and-pivot-expansion-bombs: DateRange.splitEveryDays maxChunks,
        DateRange.toList maxDays, CalendarSystem.bucketsInRange maxBuckets,
        CalendarSeries.fillMissingBuckets 1M-bucket gap cap *)
structure CalendarBombBound =
struct
  (* ---- Compact byte & exception helpers ---- *)

  fun raisesTzError (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle TimeZone.TimeZoneError _ => true

  fun raisesCalError (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle CivilDate.CalendarError _ => true

  fun ymd (y, m, d) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun u32Bytes (n : int) : Word8.word list =
    [Word8.fromInt ((n div 16777216) mod 256),
     Word8.fromInt ((n div 65536) mod 256),
     Word8.fromInt ((n div 256) mod 256),
     Word8.fromInt (n mod 256)]

  fun i32Bytes (n : int) : Word8.word list =
    u32Bytes (if n < 0 then n + 4294967296 else n)

  fun i64BytesBig (n : IntInf.int) : Word8.word list =
    let
      val pow64 = IntInf.pow (IntInf.fromInt 2, 64)
      val pow32 = IntInf.fromInt 4294967296
      val u = if IntInf.< (n, IntInf.fromInt 0) then IntInf.+ (n, pow64) else n
      val (hi, lo) = IntInf.divMod (u, pow32)
    in
      u32Bytes (IntInf.toInt hi) @ u32Bytes (IntInf.toInt lo)
    end

  fun strBytes (s : string) : Word8.word list =
    List.tabulate (String.size s, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))

  fun zeroBytes (n : int) : Word8.word list =
    List.tabulate (n, fn _ => 0wx00 : Word8.word)

  fun tzifHeader (verByte, isut, isstd, leap, timec, typec, charc) : Word8.word list =
    strBytes "TZif"
    @ [Word8.fromInt verByte]
    @ zeroBytes 15
    @ u32Bytes isut
    @ u32Bytes isstd
    @ u32Bytes leap
    @ u32Bytes timec
    @ u32Bytes typec
    @ u32Bytes charc

  fun ttinfoBytes (utoff, isdst, desig) : Word8.word list =
    i32Bytes utoff @ [Word8.fromInt isdst, Word8.fromInt desig]

  fun minimalV1Block (verByte : int) : Word8.word list =
    tzifHeader (verByte, 0, 0, 0, 0, 1, 4)
    @ ttinfoBytes (0, 0, 0)
    @ strBytes "UTC" @ [0wx00]

  (* ---- Bomb 1: Malformed TZif & POSIX TZ Bombs ---- *)

  fun testBomb1TzifAndPosixBombs () : bool =
    let
      val hugeCnt = 1073741823 (* 0x3FFFFFFF *)

      (* 1a. Truncated headers, bad magic, unknown version *)
      val truncOk =
        raisesTzError (fn () => TimeZone.fromTzifBytes ("empty", Word8Vector.fromList []))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("magic-only", Word8Vector.fromList (strBytes "TZif")))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("short-43", Word8Vector.fromList (strBytes "TZif" @ zeroBytes 39)))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("bad-magic", Word8Vector.fromList (strBytes "NOTZ" @ zeroBytes 40)))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("bad-ver", Word8Vector.fromList (tzifHeader (57, 0, 0, 0, 0, 1, 4))))

      (* 1b. Billion-transition tzh_timecnt = 0x3FFFFFFF allocation bombs (v1 & v2) *)
      val v1TimeBomb = Word8Vector.fromList (tzifHeader (0, 0, 0, 0, hugeCnt, 1, 4))
      val v2TimeBomb = Word8Vector.fromList (minimalV1Block 50 @ tzifHeader (50, 0, 0, 0, hugeCnt, 1, 4))
      val v2LeapBomb = Word8Vector.fromList (minimalV1Block 50 @ tzifHeader (50, 0, 0, hugeCnt, 0, 1, 4))
      val timeBombOk =
        raisesTzError (fn () => TimeZone.fromTzifBytes ("v1-timecnt-bomb", v1TimeBomb))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("v2-timecnt-bomb", v2TimeBomb))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("v2-leapcnt-bomb", v2LeapBomb))

      (* 1c. Out-of-bounds typecnt, charcnt, desigidx, typeIndex, unterminated abbrev *)
      val zeroType = Word8Vector.fromList (tzifHeader (0, 0, 0, 0, 0, 0, 4) @ strBytes "UTC" @ [0wx00])
      val hugeType = Word8Vector.fromList (tzifHeader (0, 0, 0, 0, 0, hugeCnt, 4))
      val hugeChar = Word8Vector.fromList (tzifHeader (0, 0, 0, 0, 0, 1, hugeCnt))
      val badDesigIdx = Word8Vector.fromList (
        tzifHeader (0, 0, 0, 0, 0, 1, 4)
        @ ttinfoBytes (0, 0, 99)
        @ strBytes "UTC" @ [0wx00])
      val badTypeIdx = Word8Vector.fromList (
        tzifHeader (0, 0, 0, 0, 1, 1, 4)
        @ i32Bytes 1000
        @ [0wx05]
        @ ttinfoBytes (0, 0, 0)
        @ strBytes "UTC" @ [0wx00])
      val unterminatedAbbr = Word8Vector.fromList (
        tzifHeader (0, 0, 0, 0, 0, 1, 3)
        @ ttinfoBytes (0, 0, 0)
        @ strBytes "UTC")
      val oobOk =
        raisesTzError (fn () => TimeZone.fromTzifBytes ("zero-typecnt", zeroType))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("huge-typecnt", hugeType))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("huge-charcnt", hugeChar))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("bad-desigidx", badDesigIdx))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("bad-typeidx", badTypeIdx))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("no-nul-abbr", unterminatedAbbr))

      (* 1d. Unsorted and duplicate transitions (v1 & v2) *)
      val unsortedV1 = Word8Vector.fromList (
        tzifHeader (0, 0, 0, 0, 2, 1, 4)
        @ i32Bytes 2000 @ i32Bytes 1000
        @ [0wx00, 0wx00]
        @ ttinfoBytes (0, 0, 0)
        @ strBytes "UTC" @ [0wx00])
      val dupV1 = Word8Vector.fromList (
        tzifHeader (0, 0, 0, 0, 2, 1, 4)
        @ i32Bytes 1000 @ i32Bytes 1000
        @ [0wx00, 0wx00]
        @ ttinfoBytes (0, 0, 0)
        @ strBytes "UTC" @ [0wx00])
      val unsortedV2 = Word8Vector.fromList (
        minimalV1Block 50
        @ tzifHeader (50, 0, 0, 0, 2, 1, 4)
        @ i64BytesBig (IntInf.fromInt 5000000) @ i64BytesBig (IntInf.fromInt 1000000)
        @ [0wx00, 0wx00]
        @ ttinfoBytes (0, 0, 0)
        @ strBytes "UTC" @ [0wx00]
        @ [0wx0A, 0wx0A])
      val unsortedOk =
        raisesTzError (fn () => TimeZone.fromTzifBytes ("unsorted-v1", unsortedV1))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("dup-v1", dupV1))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("unsorted-v2", unsortedV2))

      (* 1e. Non-terminated and malformed POSIX TZ strings and TZif footers *)
      val longQuoted = "<" ^ CharVector.tabulate (200, fn _ => #"A") ^ ">0"
      val longGarbage = "UTC0" ^ CharVector.tabulate (5000, fn _ => #"X")
      val noNewlineFooterV2 = Word8Vector.fromList (
        minimalV1Block 50
        @ tzifHeader (50, 0, 0, 0, 0, 1, 4)
        @ ttinfoBytes (0, 0, 0)
        @ strBytes "UTC" @ [0wx00]
        @ [0wx0A] @ strBytes "CET-1CEST,M3.5.0,M10.5.0/3")
      val badFooterV2 = Word8Vector.fromList (
        minimalV1Block 50
        @ tzifHeader (50, 0, 0, 0, 0, 1, 4)
        @ ttinfoBytes (0, 0, 0)
        @ strBytes "UTC" @ [0wx00]
        @ [0wx0A] @ strBytes "CET-1CEST,M13.9.9,BAD" @ [0wx0A])
      val posixOk =
        raisesTzError (fn () => TimeZone.fromPosixTz ("empty", ""))
        andalso raisesTzError (fn () => TimeZone.fromPosixTz ("unterm", "<UNTERM"))
        andalso raisesTzError (fn () => TimeZone.fromPosixTz ("long-q", longQuoted))
        andalso raisesTzError (fn () => TimeZone.fromPosixTz ("bad-mon", "CET-1CEST,M13.5.0,M10.5.0/3"))
        andalso raisesTzError (fn () => TimeZone.fromPosixTz ("bad-wk", "CET-1CEST,M3.6.0,M10.5.0/3"))
        andalso raisesTzError (fn () => TimeZone.fromPosixTz ("bad-hr", "CET-1CEST,M3.5.0/999:00:00,M10.5.0/3"))
        andalso raisesTzError (fn () => TimeZone.fromPosixTz ("no-end", "CET-1CEST,M3.5.0"))
        andalso raisesTzError (fn () => TimeZone.fromPosixTz ("long-trail", longGarbage))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("unterm-footer", noNewlineFooterV2))
        andalso raisesTzError (fn () => TimeZone.fromTzifBytes ("bad-footer", badFooterV2))

      (* 1f. Path-traversal zone names, cache bounds, fixedOffset bounds *)
      val cache = TimeZone.defaultCache ()
      val longZone = CharVector.tabulate (300, fn _ => #"A")
      val minI = Option.valOf Int.minInt
      val maxI = Option.valOf Int.maxInt
      val pathOk =
        raisesTzError (fn () => TimeZone.load (cache, "../etc/passwd"))
        andalso raisesTzError (fn () => TimeZone.load (cache, "/etc/passwd"))
        andalso raisesTzError (fn () => TimeZone.load (cache, "Europe/../../etc/passwd"))
        andalso raisesTzError (fn () => TimeZone.load (cache, "UTC\000evil"))
        andalso raisesTzError (fn () => TimeZone.load (cache, ""))
        andalso raisesTzError (fn () => TimeZone.load (cache, longZone))
        andalso raisesTzError (fn () => TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = 0})
        andalso raisesTzError (fn () => TimeZone.fixedOffset 86400)
        andalso raisesTzError (fn () => TimeZone.fixedOffset ~86400)
        andalso raisesTzError (fn () => TimeZone.fixedOffset maxI)
        andalso raisesTzError (fn () => TimeZone.fixedOffset minI)
    in
      truncOk andalso timeBombOk andalso oobOk andalso unsortedOk andalso posixOk andalso pathOk
    end

  (* ---- Bomb 2: Year / Period / Duration / Day-Count Overflow Bombs ---- *)

  fun testBomb2YearPeriodOverflowBombs () : bool =
    let
      val minI = Option.valOf Int.minInt
      val maxI = Option.valOf Int.maxInt
      val ep = CivilDate.unixEpoch

      (* 2a. Extreme Int.minInt / Int.maxInt inputs to CivilDate, TimeOfDay, DateTime *)
      val extBoundsOk =
        raisesCalError (fn () => CivilDate.fromYmd {year = minI, month = 1, day = 1})
        andalso raisesCalError (fn () => CivilDate.fromYmd {year = maxI, month = 12, day = 31})
        andalso raisesCalError (fn () => CivilDate.fromYmd {year = 1000000001, month = 1, day = 1})
        andalso raisesCalError (fn () => CivilDate.fromYmd {year = ~1000000001, month = 1, day = 1})
        andalso raisesCalError (fn () => CivilDate.fromRataDie minI)
        andalso raisesCalError (fn () => CivilDate.fromRataDie maxI)
        andalso raisesCalError (fn () => CivilDate.fromUnixDays minI)
        andalso raisesCalError (fn () => CivilDate.fromUnixDays maxI)
        andalso raisesCalError (fn () => CivilDate.fromJdn minI)
        andalso raisesCalError (fn () => CivilDate.fromJdn maxI)
        andalso raisesCalError (fn () => CivilDate.fromMjd minI)
        andalso raisesCalError (fn () => CivilDate.fromMjd maxI)
        andalso raisesCalError (fn () => CivilDate.addDays (CivilDate.maxDate, 1))
        andalso raisesCalError (fn () => CivilDate.addDays (CivilDate.minDate, ~1))
        andalso raisesCalError (fn () => CivilDate.addDays (ep, maxI))
        andalso raisesCalError (fn () => CivilDate.addDays (ep, minI))
        andalso raisesCalError (fn () => CivilDate.negatePeriod {years = minI, months = 0, weeks = 0, days = 0})
        andalso raisesCalError (fn () => TimeOfDay.fromNanos minI)
        andalso raisesCalError (fn () => TimeOfDay.fromNanos maxI)
        andalso raisesCalError (fn () =>
          DateTime.instantFromOffsetPlain (DateTime.makePlain (CivilDate.maxDate, TimeOfDay.maxTime), ~86399))
        andalso raisesCalError (fn () => DateTime.instantFromJulianDate (1.0 / 0.0))
        andalso raisesCalError (fn () => DateTime.instantFromJulianDate (0.0 / 0.0))
        andalso raisesCalError (fn () => DateTime.instantFromJulianDate 1.0e30)

      (* 2b. Massive CivilDate.addPeriod multipliers (exact bounded result or CalendarError, never Overflow) *)
      val p1BMonths = CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
        (ep, {years = 0, months = 1000000000, weeks = 0, days = 0})
      val p1BMonthsYmd = CivilDate.toYmd p1BMonths
      val periodOk =
        #year p1BMonthsYmd = 83335303 andalso #month p1BMonthsYmd = 5 andalso #day p1BMonthsYmd = 1
        andalso raisesCalError (fn () =>
          CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
            (ep, {years = 1000000000, months = 0, weeks = 0, days = 0}))
        andalso raisesCalError (fn () =>
          CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
            (ep, {years = 0, months = 13000000000, weeks = 0, days = 0}))
        andalso raisesCalError (fn () =>
          CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
            (ep, {years = maxI, months = maxI, weeks = maxI, days = maxI}))
        andalso raisesCalError (fn () =>
          CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
            (ep, {years = minI, months = minI, weeks = minI, days = minI}))

      (* 2c. DateTime.durationScale / durationAdd / durationNeg overflow *)
      val bigDur = DateTime.durationFromDaysNanos (1000000000000, 123456789)
      val durOk =
        raisesCalError (fn () => DateTime.durationScale (bigDur, maxI))
        andalso raisesCalError (fn () => DateTime.durationScale (bigDur, minI))
        andalso raisesCalError (fn () => DateTime.durationFromDaysNanos (minI, ~1))
        andalso raisesCalError (fn () => DateTime.durationNeg (DateTime.durationFromDaysNanos (minI, 0)))
        andalso raisesCalError (fn () =>
          DateTime.durationAdd (DateTime.durationFromDaysNanos (maxI, 0), DateTime.durationFromDaysNanos (1, 0)))
        andalso raisesCalError (fn () => DateTime.durationFromNanos (IntInf.pow (IntInf.fromInt 10, 40)))

      (* 2d. Extreme yearFractionRational spans across full 2-billion-year [minDate, maxDate] *)
      val zeroBig = IntInf.fromInt 0
      fun posRat {num, den} = IntInf.> (num, zeroBig) andalso IntInf.> (den, zeroBig)
      val span = (CivilDate.minDate, CivilDate.maxDate)
      val q360 = BusinessCalendar.yearFractionRational BusinessCalendar.Act360 span
      val q365 = BusinessCalendar.yearFractionRational BusinessCalendar.Act365Fixed span
      val qIsda = BusinessCalendar.yearFractionRational BusinessCalendar.ActActIsda span
      val q30Us = BusinessCalendar.yearFractionRational BusinessCalendar.Thirty360Us span
      val q30Eu = BusinessCalendar.yearFractionRational BusinessCalendar.ThirtyE360Eurobond span
      val q30Is = BusinessCalendar.yearFractionRational (BusinessCalendar.ThirtyE360Isda {isMaturity = true}) span
      val ratOk =
        posRat q360 andalso posRat q365 andalso posRat qIsda
        andalso posRat q30Us andalso posRat q30Eu andalso posRat q30Is
        andalso raisesCalError (fn () =>
          BusinessCalendar.yearFractionRational
            (BusinessCalendar.ActActIcma {frequency = 0, refStart = ymd (2026, 1, 1), refEnd = ymd (2026, 7, 1)})
            (ymd (2026, 1, 1), ymd (2026, 4, 1)))
    in
      extBoundsOk andalso periodOk andalso durOk andalso ratOk
    end

  (* ---- Bomb 3: Pathological RFC 5545 RRULE Starvation & Expansion Bombs ---- *)

  fun testBomb3RruleStarvationBombs () : bool =
    let
      val lim : CalendarRecurrence.limits = {maxResults = 100, maxSteps = 2000}
      val dStart = ymd (2026, 1, 1)
      val wideRange = DateRange.closed (ymd (2026, 1, 1), ymd (3000, 12, 31))

      (* 3a. Unsatisfiable filters: Feb 31 and Apr 31 *)
      val unsatFeb31 = CalendarRecurrence.parseRrule "FREQ=DAILY;BYMONTH=2;BYMONTHDAY=31"
      val schedFeb31 : CalendarRecurrence.schedule = {
        dtStart = dStart, rrule = unsatFeb31, rDates = [], exDates = []
      }
      val unsatApr31 = CalendarRecurrence.parseRrule "FREQ=YEARLY;BYMONTH=4;BYMONTHDAY=31"
      val schedApr31 : CalendarRecurrence.schedule = {
        dtStart = dStart, rrule = unsatApr31, rDates = [], exDates = []
      }
      val unsatOk =
        raisesCalError (fn () => CalendarRecurrence.takeOccurrences lim (schedFeb31, 5))
        andalso raisesCalError (fn () => CalendarRecurrence.occurrencesBetween lim (schedFeb31, wideRange))
        andalso raisesCalError (fn () => CalendarRecurrence.nextAfter lim (schedFeb31, dStart))
        andalso raisesCalError (fn () => CalendarRecurrence.takeOccurrences lim (schedApr31, 1))

      (* 3b. Huge COUNT=100000000 expansion bomb capped by maxResults *)
      val hugeCountRule = CalendarRecurrence.parseRrule "FREQ=DAILY;COUNT=100000000"
      val schedHugeCount : CalendarRecurrence.schedule = {
        dtStart = dStart, rrule = hugeCountRule, rDates = [], exDates = []
      }
      val smallTake = CalendarRecurrence.takeOccurrences lim (schedHugeCount, 10)
      val countOk =
        List.length smallTake = 10
        andalso raisesCalError (fn () => CalendarRecurrence.takeOccurrences lim (schedHugeCount, 100000000))
        andalso raisesCalError (fn () => CalendarRecurrence.occurrencesBetween lim (schedHugeCount, wideRange))

      (* 3c. Huge INTERVAL terminates cleanly within bounds or raises CalendarError *)
      val hugeIntOk =
        let
          val r = CalendarRecurrence.parseRrule "FREQ=YEARLY;INTERVAL=1000000000"
          val s : CalendarRecurrence.schedule = {dtStart = dStart, rrule = r, rDates = [], exDates = []}
          val res = CalendarRecurrence.takeOccurrences lim (s, 5)
        in
          List.length res <= 5
        end
        handle CivilDate.CalendarError _ => true

      val hugeIntDailyOk =
        let
          val r = CalendarRecurrence.parseRrule "FREQ=DAILY;INTERVAL=1000000000000"
          val s : CalendarRecurrence.schedule = {dtStart = dStart, rrule = r, rDates = [], exDates = []}
          val res = CalendarRecurrence.takeOccurrences lim (s, 5)
        in
          List.length res <= 5
        end
        handle CivilDate.CalendarError _ => true

      (* 3d. Malformed RRULE strings and invalid limits *)
      val malformedOk =
        raisesCalError (fn () => CalendarRecurrence.parseRrule "")
        andalso raisesCalError (fn () => CalendarRecurrence.parseRrule "INTERVAL=2")
        andalso raisesCalError (fn () => CalendarRecurrence.parseRrule "FREQ=DAILY;INTERVAL=0")
        andalso raisesCalError (fn () => CalendarRecurrence.parseRrule "FREQ=SECONDLY")
        andalso raisesCalError (fn () => CalendarRecurrence.parseRrule "FREQ=DAILY;BYMONTH=13")
        andalso raisesCalError (fn () => CalendarRecurrence.parseRrule "FREQ=DAILY;BYMONTHDAY=0")
        andalso raisesCalError (fn () => CalendarRecurrence.parseRrule "FREQ=DAILY;BOGUS=1")
        andalso raisesCalError (fn () => CalendarRecurrence.parseRrule "FREQ=DAILY;FREQ=WEEKLY")
        andalso raisesCalError (fn () =>
          CalendarRecurrence.takeOccurrences {maxResults = ~1, maxSteps = 10} (schedHugeCount, 1))
        andalso raisesCalError (fn () =>
          CalendarRecurrence.takeOccurrences {maxResults = 10, maxSteps = 0} (schedHugeCount, 1))
    in
      unsatOk andalso countOk andalso hugeIntOk andalso hugeIntDailyOk andalso malformedOk
    end

  (* ---- Bomb 4: Format, Timestamp Parser & Leap-Second Bombs ---- *)

  fun testBomb4FormatParserLeapBombs () : bool =
    let
      val cache = TimeZone.defaultCache ()
      val tbl = DateTime.defaultIersLeapTable

      (* 4a. Unterminated CLDR quote & 100,000-character pattern bombs *)
      val pat100k = CharVector.tabulate (100000, fn i => if i mod 2 = 0 then #"y" else #"-")
      val strf100k = CharVector.tabulate (100000, fn i => if i mod 2 = 0 then #"%" else #"Y")
      val patOk =
        raisesCalError (fn () => CalendarFormat.compileCldr "yyyy-'unterminated")
        andalso raisesCalError (fn () => CalendarFormat.compileCldr pat100k)
        andalso raisesCalError (fn () => CalendarFormat.compileStrftime strf100k)
        andalso raisesCalError (fn () => CalendarFormat.compileStrftime "%Y-%")

      (* 4b. 50,000-digit and >64-digit fractional second timestamp bombs *)
      val frac50k = "2026-12-08T12:00:00." ^ CharVector.tabulate (50000, fn _ => #"5") ^ "Z"
      val frac200 = "2026-12-08T12:00:00." ^ CharVector.tabulate (200, fn _ => #"5") ^ "Z"
      val rfcCfg = {leapMode = DateTime.ClampTo59_999999999, leapTable = tbl}
      val fracOk =
        raisesCalError (fn () => CalendarFormat.fromRfc3339 rfcCfg frac50k)
        andalso raisesCalError (fn () => CalendarFormat.fromRfc3339 rfcCfg frac200)
        andalso raisesCalError (fn () => CalendarFormat.fromIsoPlain DateTime.ClampTo59_999999999
          ("2026-12-08T12:00:00." ^ CharVector.tabulate (50000, fn _ => #"1")))
        andalso raisesCalError (fn () => CalendarFormat.fromIsoTime DateTime.ClampTo59_999999999
          ("12:00:00." ^ CharVector.tabulate (200, fn _ => #"9")))

      (* 4c. Bogus :60 leap second rejected by ValidateIersTable & RejectLeapSecond; valid 2016-12-31T23:59:60Z accepted *)
      val iersCfg = {leapMode = DateTime.ValidateIersTable, leapTable = tbl}
      val rejCfg = {leapMode = DateTime.RejectLeapSecond, leapTable = tbl}
      val validLeap = CalendarFormat.fromRfc3339 iersCfg "2016-12-31T23:59:60Z"
      val leapOk =
        DateTime.plainDate (DateTime.instantToUtcPlain validLeap) = ymd (2016, 12, 31)
        andalso raisesCalError (fn () => CalendarFormat.fromRfc3339 iersCfg "2026-05-10T12:00:60Z")
        andalso raisesCalError (fn () => CalendarFormat.fromRfc3339 iersCfg "2026-06-30T23:59:60Z")
        andalso raisesCalError (fn () => CalendarFormat.fromRfc3339 rejCfg "2016-12-31T23:59:60Z")

      (* 4d. Malformed RFC 9557 critical tags, unknown calendar [u-ca=bogus], and >32 annotation flood *)
      val cfg9557 = {
        cache = cache,
        leapMode = DateTime.ValidateIersTable,
        leapTable = tbl,
        offsetConflict = TimeZone.OffsetReject,
        disambiguation = TimeZone.DisambiguateCompatible
      }
      val manyAnns =
        "2026-12-08T12:00:00Z[UTC]"
        ^ String.concat (List.tabulate (40, fn i => "[k" ^ Int.toString i ^ "=v]"))
      val rfc9557Ok =
        raisesCalError (fn () => CalendarFormat.fromRfc9557 cfg9557 "2026-12-08T12:00:00Z[!unknown=1]")
        andalso raisesCalError (fn () => CalendarFormat.fromRfc9557 cfg9557 "2026-12-08T12:00:00Z[u-ca=bogus]")
        andalso raisesCalError (fn () => CalendarFormat.fromRfc9557 cfg9557 "2026-12-08T12:00:00Z[!u-ca=gregory][!u-ca=hebrew]")
        andalso raisesCalError (fn () => CalendarFormat.fromRfc9557 cfg9557 manyAnns)
        andalso raisesCalError (fn () => CalendarFormat.fromRfc9557 cfg9557 "2026-05-10T12:00:60Z[UTC]")
    in
      patOk andalso fracOk andalso leapOk andalso rfc9557Ok
    end

  (* ---- Bomb 5: BusinessCalendar Bitmap & Schedule Bombs ---- *)

  fun testBomb5BusinessBitmapScheduleBombs () : bool =
    let
      fun mkSpec (y0, y1) : BusinessCalendar.spec = {
        name = "bomb-cal",
        compiledYears = (y0, y1),
        weekends = [CivilDate.Sat, CivilDate.Sun],
        weekendRegimes = [],
        rules = []
      }
      val compileOk =
        BusinessCalendar.maxCompiledYears = 1000
        andalso raisesCalError (fn () => BusinessCalendar.compile (mkSpec (1900, 100000000)))
        andalso raisesCalError (fn () => BusinessCalendar.compile (mkSpec (1900, 2900)))
        andalso raisesCalError (fn () => BusinessCalendar.compile (mkSpec (2200, 1900)))

      val schedOk =
        raisesCalError (fn () =>
          BusinessCalendar.generateSchedule {
            effective = ymd (2000, 1, 1),
            termination = ymd (2500, 1, 1),
            tenor = BusinessCalendar.TenorMonths 1,
            calendar = BusinessCalendar.target2,
            roll = BusinessCalendar.ModifiedFollowing,
            stub = BusinessCalendar.ShortFront,
            endOfMonth = false,
            maxPeriods = 100
          })
        andalso raisesCalError (fn () =>
          BusinessCalendar.generateSchedule {
            effective = ymd (2026, 1, 1),
            termination = ymd (2027, 1, 1),
            tenor = BusinessCalendar.TenorDays 0,
            calendar = BusinessCalendar.target2,
            roll = BusinessCalendar.Following,
            stub = BusinessCalendar.ShortFront,
            endOfMonth = false,
            maxPeriods = 100
          })

      val rangeDaysOk =
        raisesCalError (fn () =>
          BusinessCalendar.businessDaysInRange {
            calendar = BusinessCalendar.target2,
            range = DateRange.closed (ymd (1900, 1, 1), ymd (2200, 12, 31)),
            maxDays = 500
          })
        andalso raisesCalError (fn () =>
          BusinessCalendar.businessDaysInRange {
            calendar = BusinessCalendar.target2,
            range = DateRange.closed (ymd (2026, 1, 1), ymd (2026, 1, 10)),
            maxDays = ~1
          })
    in
      compileOk andalso schedOk andalso rangeDaysOk
    end

  (* ---- Bomb 6: Range-Expansion & Pivot-Gap Bombs ---- *)

  fun testBomb6RangeAndPivotExpansionBombs () : bool =
    let
      val hugeRange = DateRange.closed (ymd (1, 1, 1), ymd (100000, 12, 31))

      (* 6a. DateRange.splitEveryDays maxChunks & DateRange.toList maxDays *)
      val rangeOk =
        raisesCalError (fn () => DateRange.splitEveryDays {range = hugeRange, stepDays = 1, maxChunks = 500})
        andalso raisesCalError (fn () => DateRange.splitEveryDays {range = hugeRange, stepDays = 0, maxChunks = 500})
        andalso raisesCalError (fn () => DateRange.toList {range = hugeRange, maxDays = 500})
        andalso raisesCalError (fn () => DateRange.toList {range = DateRange.singleton (ymd (2026, 1, 1)), maxDays = ~1})

      (* 6b. CalendarSystem.bucketsInRange maxBuckets *)
      val bucketsOk =
        raisesCalError (fn () =>
          CalendarSystem.bucketsInRange {
            system = CalendarSystem.Gregorian,
            grain = CalendarSystem.GrainDay,
            range = hugeRange,
            maxBuckets = 500
          })
        andalso raisesCalError (fn () =>
          CalendarSystem.bucketsInRange {
            system = CalendarSystem.Gregorian,
            grain = CalendarSystem.GrainMonth,
            range = hugeRange,
            maxBuckets = 500
          })

      (* 6c. CalendarSeries.fillMissingBuckets 1,000,000-bucket gap with maxBuckets = 500 *)
      val d0 = ymd (2000, 1, 1)
      val d1M = CivilDate.addDays (d0, 1000000)
      val bDay0 = CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainDay) d0
      val bDay1M = CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainDay) d1M
      val sparseDays = Vector.fromList [(bDay0, 1), (bDay1M, 2)]

      val bMon0 = CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainMonth) (ymd (1, 1, 1))
      val bMon1M = CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainMonth) (ymd (100000, 1, 1))
      val sparseMonths = Vector.fromList [(bMon0, 1), (bMon1M, 2)]

      val fillOk =
        raisesCalError (fn () =>
          CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = 500} sparseDays)
        andalso raisesCalError (fn () =>
          CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = 500} sparseMonths)
    in
      rangeOk andalso bucketsOk andalso fillOk
    end

  fun main () : unit =
    let
      val b1 = testBomb1TzifAndPosixBombs ()
      val b2 = testBomb2YearPeriodOverflowBombs ()
      val b3 = testBomb3RruleStarvationBombs ()
      val b4 = testBomb4FormatParserLeapBombs ()
      val b5 = testBomb5BusinessBitmapScheduleBombs ()
      val b6 = testBomb6RangeAndPivotExpansionBombs ()
      val passed =
        (if b1 then 1 else 0)
        + (if b2 then 1 else 0)
        + (if b3 then 1 else 0)
        + (if b4 then 1 else 0)
        + (if b5 then 1 else 0)
        + (if b6 then 1 else 0)
    in
      if passed = 6 then
        print "PASS calendar-bomb-bound: 6/6 bombs rejected cleanly under 16 MiB heap limit\n"
      else (
        print ("FAIL calendar-bomb-bound: " ^ Int.toString passed ^ "/6 bombs rejected"
               ^ " (tzif-and-posix=" ^ Bool.toString b1
               ^ " year-period-overflow=" ^ Bool.toString b2
               ^ " rrule-starvation=" ^ Bool.toString b3
               ^ " format-parser-leap=" ^ Bool.toString b4
               ^ " business-bitmap-schedule=" ^ Bool.toString b5
               ^ " range-and-pivot-expansion=" ^ Bool.toString b6 ^ ")\n");
        OS.Process.exit OS.Process.failure
      )
    end
end

val () = CalendarBombBound.main ()
