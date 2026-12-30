(* libraries: test/unit rational calendar *)
(* Security, DoS hardening, and resource-bound negative tests across all six
   adversarial bomb classes of lib/calendar (docs/plans/lib/calendar.md,
   Security & M11), designed to pass cleanly inside a 16 MiB fixed heap
   (bin/runevm --heap-limit 16777216):
     1. Malformed/gigantic TZif binaries, invalid POSIX TZ rules, and
        path-traversal zone identifiers (TimeZone.TimeZoneError).
     2. Extreme Int.minInt / Int.maxInt year, period, duration, JD/MJD, and
        multi-calendar overflow bombs without unhandled Overflow.
     3. Pathological RFC 5545 RRULE starvation and expansion bombs bounded by
        limits.maxSteps / limits.maxResults.
     4. Unterminated/giant CLDR & strftime patterns, giant fractional seconds,
        bogus :60 leap seconds, and hostile RFC 9557 annotations.
     5. Oversized BusinessCalendar.compile (> maxCompiledYears), degenerate
        all-closed calendars, and generateSchedule / businessDaysInRange caps.
     6. DateRange.splitEveryDays / toList, CalendarSystem.bucketsInRange, and
        CalendarSeries.fillMissingBuckets pre-allocation cap enforcement. *)
structure CalendarSecurityTests =
struct
  val check = Expect.that

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun raisesTimeZoneError f =
    (ignore (f ()); false) handle TimeZone.TimeZoneError _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  (* ---- Binary TZif encoding helpers for synthetic adversarial payloads ---- *)

  fun u32Bytes n =
    [Word8.fromInt ((n div 16777216) mod 256),
     Word8.fromInt ((n div 65536) mod 256),
     Word8.fromInt ((n div 256) mod 256),
     Word8.fromInt (n mod 256)]

  fun strBytes s =
    List.tabulate (String.size s, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))

  fun zeroBytes n =
    List.tabulate (n, fn _ => 0wx00 : Word8.word)

  fun tzifHeader (verByte, isut, isstd, leap, timec, typec, charc) =
    strBytes "TZif"
    @ [Word8.fromInt verByte]
    @ zeroBytes 15
    @ u32Bytes isut
    @ u32Bytes isstd
    @ u32Bytes leap
    @ u32Bytes timec
    @ u32Bytes typec
    @ u32Bytes charc

  (* ---- Bomb Class 1: Malformed/Gigantic TZif, POSIX TZ, & Path Traversal ---- *)

  fun bombClass1TzifPosixAndPathTraversal () =
    let
      val defCache = TimeZone.defaultCache ()
      val emptyBytes = Word8Vector.fromList []
      val shortHdr = Word8Vector.fromList (strBytes "TZif2" @ zeroBytes 10)
      val badMagic = Word8Vector.fromList (strBytes "NOPE2" @ zeroBytes 39)
      val badVer = Word8Vector.fromList (tzifHeader (Char.ord #"9", 0, 0, 0, 0, 1, 4))
      (* Billion-transition timecnt bomb (0x3B9ACA00 = 1,000,000,000) in a 44-byte header *)
      val billionTrans = Word8Vector.fromList (tzifHeader (0, 0, 0, 0, 1000000000, 1, 4))
      val zeroTypes = Word8Vector.fromList (tzifHeader (0, 0, 0, 0, 0, 0, 4))
      val hugeLeapCnt = Word8Vector.fromList (tzifHeader (0, 0, 0, 5000000, 0, 1, 4))
      val hugeCharCnt = Word8Vector.fromList (tzifHeader (0, 0, 0, 0, 0, 1, 5000000))
      (* Unsorted transitions (t0 = 100, t1 = 100) *)
      val unsortedV1 =
        Word8Vector.fromList (
          tzifHeader (0, 0, 0, 0, 2, 1, 4)
          @ u32Bytes 100 @ u32Bytes 100
          @ [0wx00, 0wx00]
          @ u32Bytes 0 @ [0wx00, 0wx00]
          @ strBytes "UTC" @ [0wx00])
      (* Out-of-bounds type index (idx = 5 with typecnt = 1) *)
      val badTypeIdx =
        Word8Vector.fromList (
          tzifHeader (0, 0, 0, 0, 1, 1, 4)
          @ u32Bytes 100
          @ [0wx05]
          @ u32Bytes 0 @ [0wx00, 0wx00]
          @ strBytes "UTC" @ [0wx00])
      (* Out-of-bounds abbreviation offset (desigidx = 99 with charcnt = 4) *)
      val badAbbrIdx =
        Word8Vector.fromList (
          tzifHeader (0, 0, 0, 0, 0, 1, 4)
          @ u32Bytes 0 @ [0wx00, 0wx63]
          @ strBytes "UTC" @ [0wx00])
      (* Unterminated abbreviation string (no NUL byte) *)
      val untermAbbr =
        Word8Vector.fromList (
          tzifHeader (0, 0, 0, 0, 0, 1, 3)
          @ u32Bytes 0 @ [0wx00, 0wx00]
          @ strBytes "UTC")
      (* Invalid isdst flag = 2 *)
      val badIsDst =
        Word8Vector.fromList (
          tzifHeader (0, 0, 0, 0, 0, 1, 4)
          @ u32Bytes 0 @ [0wx02, 0wx00]
          @ strBytes "UTC" @ [0wx00])
      (* TZif v2 missing POSIX footer *)
      val missingFooterV2 =
        Word8Vector.fromList (
          tzifHeader (Char.ord #"2", 0, 0, 0, 0, 1, 4)
          @ u32Bytes 0 @ [0wx00, 0wx00] @ strBytes "UTC" @ [0wx00]
          @ tzifHeader (Char.ord #"2", 0, 0, 0, 0, 1, 4)
          @ u32Bytes 0 @ [0wx00, 0wx00] @ strBytes "UTC" @ [0wx00])

      val longPosix = "EST5EDT," ^ CharVector.tabulate (4096, fn _ => #"M")
      val badPosixRules = [
        "",
        "AB",
        "EST",
        "<UNTERMINATED0",
        "<>0",
        "EST5EDT",
        "EST5EDT,M3.2.0",
        "EST5EDT,M13.1.0,M10.1.0",
        "EST5EDT,M3.6.0,M10.1.0",
        "EST5EDT,M3.1.7,M10.1.0",
        "EST5EDT,J0/2,J300/2",
        "EST5EDT,J366/2,J300/2",
        "EST5EDT,M3.2.0/+168:00:00,M11.1.0",
        "EST5EDT,M3.2.0,M11.1.0,EXTRA",
        "EST999",
        longPosix
      ]

      val hugeZoneName = CharVector.tabulate (1024, fn _ => #"A")
      val badZoneIds = [
        "",
        "/",
        "/etc/passwd",
        "../etc/passwd",
        "../../etc/shadow",
        "Europe/../UTC",
        "./UTC",
        "Europe//Amsterdam",
        "Europe/Amsterdam/",
        "Europe\\Amsterdam",
        "UTC\000extra",
        "Europe",
        "No/Such/Zone/999",
        hugeZoneName
      ]
      val tzDir = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove tzDir handle _ => ())
      val () = OS.FileSys.mkDir tzDir
      val bigZonePath = OS.Path.concat (tzDir, "BigZone")
      val out = BinIO.openOut bigZonePath
      val () = (BinIO.output (out, Word8Vector.tabulate (1100000, fn _ => 0w0)); BinIO.closeOut out)
               handle e => (BinIO.closeOut out handle _ => (); raise e)
      val dirCache = TimeZone.createCache {zoneinfoDir = tzDir, maxEntries = 8}
      val tzBoundedRej = raisesTimeZoneError (fn () => TimeZone.load (dirCache, "BigZone"))
      val () = ((OS.FileSys.remove bigZonePath handle _ => ()); (OS.FileSys.rmDir tzDir handle _ => ()))
    in
      check ("Class 1a: malformed/truncated/billion-transition TZif payloads rejected pre-allocation",
        List.all (fn bs => raisesTimeZoneError (fn () => TimeZone.fromTzifBytes ("Bomb", bs))) [
          emptyBytes, shortHdr, badMagic, badVer, billionTrans,
          zeroTypes, hugeLeapCnt, hugeCharCnt, unsortedV1,
          badTypeIdx, badAbbrIdx, untermAbbr, badIsDst, missingFooterV2
        ]);
      check ("Class 1b: malformed and oversized POSIX TZ rules rejected",
        List.all (fn r => raisesTimeZoneError (fn () => TimeZone.fromPosixTz ("BadPosix", r))) badPosixRules);
      check ("Class 1c: path traversal, control bytes, oversized zone IDs, and bad cache sizes rejected",
        List.all (fn z => raisesTimeZoneError (fn () => TimeZone.load (defCache, z))) badZoneIds
        andalso raisesTimeZoneError (fn () => TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = 0})
        andalso raisesTimeZoneError (fn () => TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = ~5})
        andalso raisesTimeZoneError (fn () => TimeZone.fixedOffset 86400)
        andalso raisesTimeZoneError (fn () => TimeZone.fixedOffset ~86400)
        andalso tzBoundedRej)
    end

  (* ---- Bomb Class 2: Extreme Year, Period, Duration & Overflow Bombs ---- *)

  fun bombClass2ExtremeYearAndOverflow () =
    let
      val maxI = Option.valOf Int.maxInt
      val minI = Option.valOf Int.minInt
      val hugeInf = IntInf.pow (IntInf.fromInt 10, 40)
      val allSys = [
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
      val extActAct = BusinessCalendar.yearFractionRational BusinessCalendar.ActActIsda (CivilDate.minDate, CivilDate.maxDate)
    in
      check ("Class 2a: Int.minInt / Int.maxInt civil dates, periods, and step overflows raise CalendarError cleanly",
        raisesCalendarError (fn () => CivilDate.fromRataDie maxI)
        andalso raisesCalendarError (fn () => CivilDate.fromRataDie minI)
        andalso raisesCalendarError (fn () => CivilDate.fromUnixDays maxI)
        andalso raisesCalendarError (fn () => CivilDate.fromJdn maxI)
        andalso raisesCalendarError (fn () => CivilDate.fromMjd minI)
        andalso raisesCalendarError (fn () => CivilDate.fromYmd {year = maxI, month = 1, day = 1})
        andalso raisesCalendarError (fn () => CivilDate.fromYmd {year = minI, month = 1, day = 1})
        andalso raisesCalendarError (fn () => CivilDate.fromOrdinal {year = maxI, dayOfYear = 1})
        andalso raisesCalendarError (fn () => CivilDate.fromIsoWeek {weekYear = maxI, week = 1, weekday = CivilDate.Mon})
        andalso raisesCalendarError (fn () => CivilDate.addDays (CivilDate.maxDate, 1))
        andalso raisesCalendarError (fn () => CivilDate.addDays (CivilDate.minDate, ~1))
        andalso raisesCalendarError (fn () => CivilDate.negatePeriod {years = minI, months = 0, weeks = 0, days = 0})
        andalso raisesCalendarError (fn () =>
          CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
            (CivilDate.unixEpoch, {years = maxI, months = maxI, weeks = 0, days = 0}))
        andalso raisesCalendarError (fn () =>
          CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
            (CivilDate.unixEpoch, {years = minI, months = 0, weeks = 0, days = 0})));

      check ("Class 2b: TimeOfDay, DateTime duration/instant/JD/MJD extreme values fail cleanly",
        raisesCalendarError (fn () => TimeOfDay.fromNanos ~1)
        andalso raisesCalendarError (fn () => TimeOfDay.fromNanos TimeOfDay.nanosPerDay)
        andalso raisesCalendarError (fn () => TimeOfDay.addNanosWrap (TimeOfDay.midnight, hugeInf))
        andalso raisesCalendarError (fn () => DateTime.durationFromNanos hugeInf)
        andalso raisesCalendarError (fn () => DateTime.durationFromSeconds hugeInf)
        andalso raisesCalendarError (fn () => DateTime.durationScale (DateTime.durationFromDaysNanos (maxI, 0), 2))
        andalso raisesCalendarError (fn () => DateTime.durationNeg (DateTime.durationFromDaysNanos (minI, 0)))
        andalso raisesCalendarError (fn () => DateTime.instantFromEpochNanos hugeInf)
        andalso raisesCalendarError (fn () => DateTime.instantFromJulianDate (0.0 / 0.0))
        andalso raisesCalendarError (fn () => DateTime.instantFromJulianDate Real.posInf)
        andalso raisesCalendarError (fn () => DateTime.instantFromJulianDate Real.negInf)
        andalso raisesCalendarError (fn () => DateTime.instantFromJulianDate 1.0e300)
        andalso raisesCalendarError (fn () => DateTime.instantFromModifiedJulianDate ~1.0e300));

      check ("Class 2c: all 16 CalendarSystem variants & extreme Act/Act ISDA handle Int.minInt/Int.maxInt without Overflow",
        List.all (fn sys =>
          not (CalendarSystem.isValidCalDate {system = sys, era = 1, year = maxI, month = 1, isLeapMonth = false, day = 1})
          andalso not (CalendarSystem.isValidCalDate {system = sys, era = 0, year = minI, month = 1, isLeapMonth = false, day = 1})
          andalso raisesCalendarError (fn () =>
            CalendarSystem.toCivilDate {system = sys, era = 1, year = maxI, month = 1, isLeapMonth = false, day = 1})
          andalso (ignore (CalendarSystem.isLeapYear (sys, 1, maxI));
                   ignore (CalendarSystem.isLeapYear (sys, 0, minI));
                   true)) allSys
        andalso IntInf.> (Rational.num extActAct, IntInf.fromInt 1999999999)
        andalso IntInf.> (Rational.den extActAct, IntInf.fromInt 0)
        andalso Real.isFinite (BusinessCalendar.yearFraction BusinessCalendar.ActActIsda (CivilDate.minDate, CivilDate.maxDate))
        andalso BusinessCalendar.yearFraction BusinessCalendar.ActActIsda (CivilDate.minDate, CivilDate.maxDate) > 1.9e9)
    end

  (* ---- Bomb Class 3: Pathological RFC 5545 RRULE Starvation & Expansion Bombs ---- *)

  fun bombClass3RruleStarvationAndExpansion () =
    let
      val tightLim : CalendarRecurrence.limits = {maxResults = 250, maxSteps = 2000}
      val unsatDaily = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=DAILY;BYMONTH=2;BYMONTHDAY=31",
        rDates = [],
        exDates = []
      }
      val unsatMonthly = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=MONTHLY;BYMONTH=4;BYMONTHDAY=31",
        rDates = [],
        exDates = []
      }
      val unsatYearly = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=30",
        rDates = [],
        exDates = []
      }
      val hugeCount = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=DAILY;COUNT=100000000",
        rDates = [],
        exDates = []
      }
      val badRrules = [
        "",
        "FREQ=HOURLY",
        "FREQ=DAILY;INTERVAL=0",
        "FREQ=DAILY;COUNT=5;UNTIL=20261231",
        "FREQ=DAILY;BYMONTH=13",
        "FREQ=DAILY;BYMONTHDAY=0",
        "FREQ=DAILY;FOO=BAR",
        "FREQ=DAILY;BYMONTH=" ^ String.concatWith "," (List.tabulate (2500, fn _ => "1"))
      ]
    in
      check ("Class 3a: unsatisfiable RRULE starvation bombs halt cleanly at limits.maxSteps",
        raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences tightLim (unsatDaily, 1))
        andalso raisesCalendarError (fn () => CalendarRecurrence.nextAfter tightLim (unsatDaily, ymd (2026, 1, 1)))
        andalso raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences tightLim (unsatMonthly, 1))
        andalso raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences tightLim (unsatYearly, 1))
        andalso raisesCalendarError (fn () =>
          CalendarRecurrence.occurrencesBetween tightLim (unsatDaily, DateRange.closed (ymd (2026, 1, 1), ymd (2100, 12, 31)))));

      check ("Class 3b: huge COUNT=100000000, full-range expansion bombs, and malformed RRULEs rejected",
        raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences tightLim (hugeCount, 1000000))
        andalso raisesCalendarError (fn () =>
          CalendarRecurrence.occurrencesBetween tightLim (hugeCount, DateRange.closed (CivilDate.minDate, CivilDate.maxDate)))
        andalso List.length (CalendarRecurrence.takeOccurrences tightLim (hugeCount, 5)) = 5
        andalso raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences {maxResults = ~1, maxSteps = 100} (hugeCount, 1))
        andalso raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences {maxResults = 10, maxSteps = 0} (hugeCount, 1))
        andalso raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences tightLim (hugeCount, ~1))
        andalso List.all (fn s => raisesCalendarError (fn () => CalendarRecurrence.parseRrule s)) badRrules)
    end

  (* ---- Bomb Class 4: Format, Fractional-Second, :60 Leap-Second & RFC 9557 Bombs ---- *)

  fun bombClass4FormatAndTimestampBombs () =
    let
      val tzCache = TimeZone.defaultCache ()
      val iers = DateTime.defaultIersLeapTable
      val hugePat = CharVector.tabulate (8192, fn _ => #"y")
      val manyTokensCldr = String.concat (List.tabulate (600, fn _ => "y-"))
      val manyTokensStrf = String.concat (List.tabulate (600, fn _ => "%Y-"))
      val fracBomb200 = "12:34:56." ^ CharVector.tabulate (200, fn _ => #"9")
      val fracBomb16k = "12:34:56." ^ CharVector.tabulate (16384, fn _ => #"1")
      val rfc3339Bomb = "2026-12-08T12:34:56." ^ CharVector.tabulate (16384, fn _ => #"7") ^ "Z"
      val manyAnnotations =
        "2026-12-08T09:30:00+00:00[UTC]" ^ String.concat (List.tabulate (40, fn _ => "[x-a=1]"))
      val hugeAnnotation =
        "2026-12-08T09:30:00+00:00[UTC][u-ca=" ^ CharVector.tabulate (512, fn _ => #"a") ^ "]"
      fun parse9557 (lm, oc) s =
        CalendarFormat.fromRfc9557 {
          cache = tzCache,
          leapMode = lm,
          leapTable = iers,
          offsetConflict = oc,
          disambiguation = TimeZone.DisambiguateCompatible
        } s
    in
      check ("Class 4a: unterminated quotes, dangling %, and giant CLDR/strftime patterns rejected",
        raisesCalendarError (fn () => CalendarFormat.compileCldr "'unterminated")
        andalso raisesCalendarError (fn () => CalendarFormat.compileCldr "yyyy-'abc")
        andalso raisesCalendarError (fn () => CalendarFormat.compileCldr hugePat)
        andalso raisesCalendarError (fn () => CalendarFormat.compileCldr manyTokensCldr)
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime "%")
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime "%Y-%")
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime "%:")
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime hugePat)
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime manyTokensStrf));

      check ("Class 4b: huge fractional-second bombs and bogus :60 leap seconds rejected",
        raisesCalendarError (fn () => CalendarFormat.fromIsoTime DateTime.RejectLeapSecond fracBomb200)
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoTime DateTime.RejectLeapSecond fracBomb16k)
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond ("2026-12-08T" ^ fracBomb16k))
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = iers} rfc3339Bomb)
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc3339 {leapMode = DateTime.ValidateIersTable, leapTable = iers} "2026-05-10T12:00:60Z")
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc3339 {leapMode = DateTime.ValidateIersTable, leapTable = iers} "2026-12-31T23:59:60Z")
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc3339 {leapMode = DateTime.ValidateIersTable, leapTable = iers} "1971-12-31T23:59:60Z")
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = iers} "2016-12-31T23:59:60Z"));

      check ("Class 4c: hostile RFC 9557 annotations, path traversal, critical unknown tags, and bad leap-seconds.list rejected",
        raisesCalendarError (fn () => parse9557 (DateTime.RejectLeapSecond, TimeZone.OffsetReject) manyAnnotations)
        andalso raisesCalendarError (fn () => parse9557 (DateTime.RejectLeapSecond, TimeZone.OffsetReject) hugeAnnotation)
        andalso raisesTimeZoneError (fn () => parse9557 (DateTime.RejectLeapSecond, TimeZone.OffsetReject) "2026-12-08T09:30:00+00:00[../../etc/passwd]")
        andalso raisesCalendarError (fn () => parse9557 (DateTime.RejectLeapSecond, TimeZone.OffsetReject) "2026-12-08T09:30:00+00:00[UTC][!x-unknown=1]")
        andalso raisesCalendarError (fn () => parse9557 (DateTime.RejectLeapSecond, TimeZone.OffsetReject) "2026-12-08T09:30:00+00:00[UTC][!u-ca=boguscal]")
        andalso raisesTimeZoneError (fn () => parse9557 (DateTime.RejectLeapSecond, TimeZone.OffsetReject) "2026-12-08T09:30:00+05:00[Europe/Amsterdam]")
        andalso raisesCalendarError (fn () => DateTime.parseLeapSecondsList "")
        andalso raisesCalendarError (fn () => DateTime.parseLeapSecondsList "2287785600 11\n2272060800 10\n")
        andalso raisesCalendarError (fn () =>
          DateTime.parseLeapSecondsList (CharVector.tabulate (50000, fn _ => #"9") ^ " 10\n"))
        andalso raisesCalendarError (fn () =>
          DateTime.parseLeapSecondsList (CharVector.tabulate (1100000, fn _ => #"#")))
        andalso raisesCalendarError (fn () =>
          CalendarFormat.parseZoned {
            locale = CalendarFormat.enUsLocale,
            pattern = CalendarFormat.compileCldr "VV-VV-VV-VV-VV-VV-VV-VV-VV-VV-VV-VV",
            cache = tzCache,
            leapMode = DateTime.RejectLeapSecond,
            leapTable = iers,
            disambiguation = TimeZone.DisambiguateCompatible
          } "a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a!")
        andalso CalendarFormat.fromHttpDate (CharVector.tabulate (8192, fn _ => #" ") ^ "Sun, 06 Nov 1994 08:49:37 GMT") = NONE)
    end

  (* ---- Bomb Class 5: Oversized BusinessCalendar.compile & generateSchedule ---- *)

  fun bombClass5BusinessCalendarAndSchedule () =
    let
      val allClosed =
        BusinessCalendar.compile {
          name = "AllClosed",
          compiledYears = (2026, 2026),
          weekends = [CivilDate.Mon, CivilDate.Tue, CivilDate.Wed, CivilDate.Thu, CivilDate.Fri, CivilDate.Sat, CivilDate.Sun],
          weekendRegimes = [],
          rules = []
        }
    in
      check ("Class 5a: BusinessCalendar.compile enforces maxCompiledYears pre-allocation and rejects invalid specs",
        BusinessCalendar.maxCompiledYears = 1000
        andalso raisesCalendarError (fn () => BusinessCalendar.compile {
          name = "Over1000", compiledYears = (1900, 2900),
          weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [], rules = []
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.compile {
          name = "HundredMillionYears", compiledYears = (1900, 100000000),
          weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [], rules = []
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.compile {
          name = "Inverted", compiledYears = (2030, 2020),
          weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [], rules = []
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.nextBusinessDay (allClosed, ymd (2026, 1, 1)))
        andalso raisesCalendarError (fn () => BusinessCalendar.prevBusinessDay (allClosed, ymd (2026, 1, 1)))
        andalso raisesCalendarError (fn () => BusinessCalendar.addBusinessDays (allClosed, ymd (2026, 1, 1), 1)));

      check ("Class 5b: generateSchedule maxPeriods and businessDaysInRange maxDays caps enforced pre-allocation",
        raisesCalendarError (fn () => BusinessCalendar.generateSchedule {
          effective = ymd (1900, 1, 1), termination = ymd (3000, 1, 1),
          tenor = BusinessCalendar.TenorDays 1, calendar = BusinessCalendar.isoWeekends,
          roll = BusinessCalendar.Unadjusted, stub = BusinessCalendar.ShortBack,
          endOfMonth = false, maxPeriods = 200
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.generateSchedule {
          effective = ymd (2026, 1, 1), termination = ymd (2027, 1, 1),
          tenor = BusinessCalendar.TenorMonths 3, calendar = BusinessCalendar.isoWeekends,
          roll = BusinessCalendar.Following, stub = BusinessCalendar.ShortBack,
          endOfMonth = false, maxPeriods = 0
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.generateSchedule {
          effective = ymd (2026, 1, 1), termination = ymd (2027, 1, 1),
          tenor = BusinessCalendar.TenorDays 0, calendar = BusinessCalendar.isoWeekends,
          roll = BusinessCalendar.Following, stub = BusinessCalendar.ShortBack,
          endOfMonth = false, maxPeriods = 100
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.businessDaysInRange {
          calendar = BusinessCalendar.isoWeekends,
          range = DateRange.closed (ymd (1900, 1, 1), ymd (2200, 12, 31)),
          maxDays = 100
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.businessDaysInRange {
          calendar = BusinessCalendar.isoWeekends,
          range = DateRange.singleton (ymd (2026, 1, 5)),
          maxDays = ~1
        }))
    end

  (* ---- Bomb Class 6: Range-Expansion & Pivot-Gap Cap Enforcement ---- *)

  fun bombClass6RangeAndPivotGapCaps () =
    let
      val hugeSpan = DateRange.closed (CivilDate.minDate, CivilDate.maxDate)
      val wideFill = Vector.fromList [
        (CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainDay) (ymd (1, 1, 1)), 1),
        (CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainDay) (ymd (9999, 12, 31)), 2)
      ]
      val mixedSys = Vector.fromList [
        (CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainMonth) (ymd (2026, 1, 1)), 1),
        (CalendarSystem.bucketOf (CalendarSystem.Hebrew, CalendarSystem.GrainMonth) (ymd (2026, 2, 1)), 2)
      ]
      val smallSeries = Vector.fromList [{date = ymd (2026, 1, 1), value = 1.0}]
    in
      check ("Class 6a: DateRange.splitEveryDays and DateRange.toList enforce caps pre-allocation",
        raisesCalendarError (fn () => DateRange.splitEveryDays {range = hugeSpan, stepDays = 365, maxChunks = 500})
        andalso raisesCalendarError (fn () => DateRange.splitEveryDays {range = DateRange.singleton (ymd (2026, 1, 1)), stepDays = 0, maxChunks = 10})
        andalso raisesCalendarError (fn () => DateRange.splitEveryDays {range = DateRange.singleton (ymd (2026, 1, 1)), stepDays = 1, maxChunks = ~1})
        andalso raisesCalendarError (fn () => DateRange.toList {range = hugeSpan, maxDays = 500})
        andalso raisesCalendarError (fn () => DateRange.toList {range = DateRange.empty, maxDays = ~1}));

      check ("Class 6b: CalendarSystem.bucketsInRange and CalendarSeries.fillMissingBuckets enforce caps pre-allocation",
        raisesCalendarError (fn () => CalendarSystem.bucketsInRange {
          system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainDay,
          range = hugeSpan, maxBuckets = 500
        })
        andalso raisesCalendarError (fn () => CalendarSystem.bucketsInRange {
          system = CalendarSystem.Hebrew, grain = CalendarSystem.GrainMonth,
          range = DateRange.closed (ymd (1900, 1, 1), ymd (2100, 12, 31)), maxBuckets = 100
        })
        andalso raisesCalendarError (fn () => CalendarSystem.bucketsInRange {
          system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainDay,
          range = DateRange.empty, maxBuckets = ~1
        })
        andalso raisesCalendarError (fn () =>
          CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = 500} wideFill)
        andalso raisesCalendarError (fn () =>
          CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = ~1} wideFill)
        andalso raisesCalendarError (fn () =>
          CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = 10} mixedSys)
        andalso raisesCalendarError (fn () =>
          CalendarSeries.rollingWindowDays {windowDays = 0, reduce = Vector.length} smallSeries)
        andalso raisesCalendarError (fn () =>
          CalendarSeries.rollingWindowCount {windowSize = 0, reduce = Vector.length} smallSeries))
    end

  val tests =
    Test.describe "calendar/security"
      [Test.it "class1-tzif-posix-and-path-traversal" bombClass1TzifPosixAndPathTraversal,
       Test.it "class2-extreme-year-and-overflow" bombClass2ExtremeYearAndOverflow,
       Test.it "class3-rrule-starvation-and-expansion" bombClass3RruleStarvationAndExpansion,
       Test.it "class4-format-and-timestamp-bombs" bombClass4FormatAndTimestampBombs,
       Test.it "class5-business-calendar-and-schedule" bombClass5BusinessCalendarAndSchedule,
       Test.it "class6-range-and-pivot-gap-caps" bombClass6RangeAndPivotGapCaps]
end

structure CalendarSecurityTestsMain =
  Main (struct val name = "calendar/security" val tests = CalendarSecurityTests.tests end)
val () = CalendarSecurityTestsMain.main ()
