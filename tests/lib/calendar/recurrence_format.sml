(* libraries: test/unit calendar *)
(* CalendarFormat unit tests: CLDR & strftime compilation, multi-calendar
   formatting & pivot buckets, bidirectional parsing, ISO 8601 / RFC 3339 /
   RFC 9557 IXDTF codecs, :60 leap-second policies, and DoS hardening
   (docs/plans/lib/calendar.md, M9). *)
structure CalendarFormatTests =
struct
  val check = Expect.that

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun raisesTimeZoneError f =
    (ignore (f ()); false) handle TimeZone.TimeZoneError _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun hms (h, m, s) = TimeOfDay.fromHms {hour = h, minute = m, second = s}

  fun hmsn (h, m, s, n) =
    TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = n}

  fun plain (y, mo, d, hh, mm, ss, ns) =
    DateTime.makePlain (ymd (y, mo, d), hmsn (hh, mm, ss, ns))

  fun utcInst (y, mo, d, hh, mm, ss, ns) =
    DateTime.instantFromUtcPlain (plain (y, mo, d, hh, mm, ss, ns))

  val tzCache = TimeZone.defaultCache ()
  val tzAms = TimeZone.load (tzCache, "Europe/Amsterdam")
  val tzNy = TimeZone.load (tzCache, "America/New_York")
  val tzTok = TimeZone.load (tzCache, "Asia/Tokyo")
  val iers = DateTime.defaultIersLeapTable

  (* 1. Built-in locales & multi-calendar tables *)
  fun localeTablesTests () =
    let
      val en = CalendarFormat.enUsLocale
      val iso = CalendarFormat.isoLocale
      val fiscalM = CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 10, labelByEndYear = true})
      val jg = CalendarSystem.JulianGregorian (ymd (1582, 10, 15))
    in
      check ("weekdays wide/abbr/narrow have 7 entries Mon..Sun",
        Vector.length (#weekdaysWide en) = 7
        andalso Vector.length (#weekdaysAbbr en) = 7
        andalso Vector.length (#weekdaysNarrow en) = 7
        andalso Vector.sub (#weekdaysWide en, 0) = "Monday"
        andalso Vector.sub (#weekdaysWide en, 6) = "Sunday"
        andalso Vector.sub (#weekdaysAbbr en, 1) = "Tue"
        andalso Vector.sub (#weekdaysNarrow en, 0) = "M"
        andalso Vector.sub (#weekdaysNarrow en, 6) = "S"
        andalso Vector.length (#weekdaysWide iso) = 7);
      check ("quarters, leapMonthPrefix, amPm populated",
        Vector.length (#quartersWide en) = 4
        andalso Vector.sub (#quartersWide en, 0) = "1st quarter"
        andalso Vector.sub (#quartersWide en, 3) = "4th quarter"
        andalso Vector.sub (#quartersAbbr en, 0) = "Q1"
        andalso Vector.sub (#quartersAbbr en, 3) = "Q4"
        andalso #leapMonthPrefix en = "Leap "
        andalso #amPm en = ("AM", "PM"));
      check ("month tables cover all 12 calendar families",
        Vector.length (#monthsWide en CalendarSystem.Gregorian) = 12
        andalso Vector.sub (#monthsWide en CalendarSystem.Gregorian, 0) = "January"
        andalso Vector.sub (#monthsWide en CalendarSystem.Gregorian, 11) = "December"
        andalso Vector.sub (#monthsAbbr en CalendarSystem.Julian, 2) = "Mar"
        andalso Vector.sub (#monthsWide en jg, 9) = "October"
        andalso Vector.sub (#monthsWide en fiscalM, 0) = "January"
        andalso Vector.length (#monthsWide en CalendarSystem.Hebrew) = 13
        andalso Vector.sub (#monthsWide en CalendarSystem.Hebrew, 0) = "Nisan"
        andalso Vector.sub (#monthsWide en CalendarSystem.Hebrew, 6) = "Tishrei"
        andalso Vector.sub (#monthsWide en CalendarSystem.Hebrew, 11) = "Adar"
        andalso Vector.sub (#monthsWide en CalendarSystem.Hebrew, 12) = "Adar II"
        andalso Vector.length (#monthsWide en CalendarSystem.IslamicTabularCivil) = 12
        andalso Vector.sub (#monthsWide en CalendarSystem.IslamicTabularCivil, 0) = "Muharram"
        andalso Vector.sub (#monthsWide en CalendarSystem.IslamicUmmAlQura, 8) = "Ramadan"
        andalso Vector.sub (#monthsWide en CalendarSystem.IslamicTabularAstro, 11) = "Dhu al-Hijjah"
        andalso Vector.sub (#monthsWide en CalendarSystem.PersianAstro, 0) = "Farvardin"
        andalso Vector.sub (#monthsWide en CalendarSystem.PersianArithmetic, 11) = "Esfand"
        andalso Vector.sub (#monthsWide en CalendarSystem.Chinese, 0) = "Month 1"
        andalso Vector.sub (#monthsWide en CalendarSystem.Chinese, 11) = "Month 12"
        andalso Vector.length (#monthsWide en CalendarSystem.Coptic) = 13
        andalso Vector.sub (#monthsWide en CalendarSystem.Coptic, 0) = "Tout"
        andalso Vector.sub (#monthsWide en CalendarSystem.Coptic, 12) = "Nasie"
        andalso Vector.length (#monthsWide en CalendarSystem.Ethiopic) = 13
        andalso Vector.sub (#monthsWide en CalendarSystem.Ethiopic, 0) = "Meskerem"
        andalso Vector.sub (#monthsWide en CalendarSystem.Ethiopic, 12) = "Pagume"
        andalso Vector.sub (#monthsWide en CalendarSystem.IndianCivil, 0) = "Chaitra"
        andalso Vector.sub (#monthsWide en CalendarSystem.IndianCivil, 11) = "Phalguna"
        andalso Vector.length (#monthsWide en CalendarSystem.IsoWeek) = 53
        andalso Vector.sub (#monthsWide en CalendarSystem.IsoWeek, 0) = "W01"
        andalso Vector.sub (#monthsWide en CalendarSystem.IsoWeek, 52) = "W53");
      check ("eraName covers every calendar system",
        #eraName en (CalendarSystem.Gregorian, 0) = "BCE"
        andalso #eraName en (CalendarSystem.Gregorian, 1) = "CE"
        andalso #eraName en (CalendarSystem.Hebrew, 1) = "AM"
        andalso #eraName en (CalendarSystem.IslamicTabularCivil, 1) = "AH"
        andalso #eraName en (CalendarSystem.PersianAstro, 1) = "SH"
        andalso #eraName en (CalendarSystem.IndianCivil, 1) = "SE"
        andalso #eraName en (CalendarSystem.Coptic, 1) = "AM"
        andalso #eraName en (CalendarSystem.Ethiopic, 1) = "AM"
        andalso #eraName en (CalendarSystem.Chinese, 78) = "Cycle 78"
        andalso #eraName en (CalendarSystem.Japanese, 0) = "Pre-Meiji"
        andalso #eraName en (CalendarSystem.Japanese, 1) = "Meiji"
        andalso #eraName en (CalendarSystem.Japanese, 2) = "Taisho"
        andalso #eraName en (CalendarSystem.Japanese, 3) = "Showa"
        andalso #eraName en (CalendarSystem.Japanese, 4) = "Heisei"
        andalso #eraName en (CalendarSystem.Japanese, 5) = "Reiwa")
    end

  (* 2. CLDR & strftime formatting and bidirectional round-trips *)
  fun cldrAndStrftimeTests () =
    let
      val loc = CalendarFormat.enUsLocale
      val d = ymd (2026, 12, 8) (* Tuesday, Q4, day 342, ISO 2026-W50-2 *)
      val dBce = ymd (~43, 3, 15) (* 44 BCE *)
      val dZero = ymd (0, 1, 1) (* 1 BCE *)
      val dWeek53 = ymd (2020, 12, 31) (* 2020-W53-4 *)
      val t = hmsn (14, 5, 9, 123456789)
      val tMidnight = hms (0, 0, 0)
      val tNoon = hms (12, 30, 0)
      val p = DateTime.makePlain (d, t)
      val inst = utcInst (2026, 12, 8, 9, 30, 45, 500000000)
      val zAms = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (tzAms, plain (2026, 12, 8, 9, 30, 0, 250000000))
      val zNy = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (tzNy, plain (2026, 7, 4, 18, 15, 30, 0))
      val zTok = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (tzTok, plain (2026, 1, 1, 0, 0, 1, 0))

      fun cldr s = CalendarFormat.compileCldr s
      fun strf s = CalendarFormat.compileStrftime s
    in
      check ("CLDR date tokens format accurately",
        CalendarFormat.formatCivilDate (loc, cldr "yyyy-MM-dd") d = "2026-12-08"
        andalso CalendarFormat.formatCivilDate (loc, cldr "yyyyMMdd") d = "20261208"
        andalso CalendarFormat.formatCivilDate (loc, cldr "yy-M-d") d = "26-12-8"
        andalso CalendarFormat.formatCivilDate (loc, cldr "EEEE, MMMM d, yyyy G") d = "Tuesday, December 8, 2026 CE"
        andalso CalendarFormat.formatCivilDate (loc, cldr "EEE MMM d, yy (EEEEE)") d = "Tue Dec 8, 26 (T)"
        andalso CalendarFormat.formatCivilDate (loc, cldr "yyyy-'Q'Q / QQQ / QQQQ") d = "2026-Q4 / Q4 / 4th quarter"
        andalso CalendarFormat.formatCivilDate (loc, cldr "yyyy-DDD (e)") d = "2026-342 (2)"
        andalso CalendarFormat.formatCivilDate (loc, cldr "YYYY-'W'ww-e") dWeek53 = "2020-W53-4"
        andalso CalendarFormat.formatCivilDate (loc, cldr "'It''s' yyyy''MM") d = "It's 2026'12");
      check ("CLDR signed uuuu vs era G y on BCE and year 0",
        CalendarFormat.formatCivilDate (loc, cldr "G y-MM-dd") dBce = "BCE 44-03-15"
        andalso CalendarFormat.formatCivilDate (loc, cldr "uuuu-MM-dd") dBce = "-0043-03-15"
        andalso CalendarFormat.formatCivilDate (loc, cldr "G y-MM-dd") dZero = "BCE 1-01-01"
        andalso CalendarFormat.formatCivilDate (loc, cldr "uuuu-MM-dd") dZero = "0000-01-01");
      check ("CLDR time tokens format accurately",
        CalendarFormat.formatTimeOfDay (loc, cldr "HH:mm:ss.SSS") t = "14:05:09.123"
        andalso CalendarFormat.formatTimeOfDay (loc, cldr "HH:mm:ss.SSSSSS") t = "14:05:09.123456"
        andalso CalendarFormat.formatTimeOfDay (loc, cldr "HH:mm:ss.SSSSSSSSS") t = "14:05:09.123456789"
        andalso CalendarFormat.formatTimeOfDay (loc, cldr "h:mm:ss a") t = "2:05:09 PM"
        andalso CalendarFormat.formatTimeOfDay (loc, cldr "hh:mm a") tMidnight = "12:00 AM"
        andalso CalendarFormat.formatTimeOfDay (loc, cldr "hh:mm a") tNoon = "12:30 PM"
        andalso CalendarFormat.formatTimeOfDay (loc, cldr "HH:mm:ss.n") (hmsn (1, 2, 3, 42)) = "01:02:03.42"
        andalso CalendarFormat.formatTimeOfDay (loc, cldr "HH:mm:ss.nnnnnnnnn") (hmsn (1, 2, 3, 42)) = "01:02:03.000000042");
      check ("CLDR plain, instant, and zoned offset/zone tokens",
        CalendarFormat.formatPlainDateTime (loc, cldr "yyyy-MM-dd'T'HH:mm:ss.SSS") p = "2026-12-08T14:05:09.123"
        andalso CalendarFormat.formatInstant (loc, cldr "yyyy-MM-dd'T'HH:mm:ss.SSSX (xxx z VV)") inst
          = "2026-12-08T09:30:45.500Z (+00:00 UTC UTC)"
        andalso CalendarFormat.formatZoned (loc, cldr "yyyy-MM-dd'T'HH:mm:ss.SSSXXX '['VV']' z Z") zAms
          = "2026-12-08T09:30:00.250+01:00 [Europe/Amsterdam] CET +0100"
        andalso CalendarFormat.formatZoned (loc, cldr "yyyy-MM-dd HH:mm:ss x xx xxx z VV") zNy
          = "2026-07-04 18:15:30 -04 -0400 -04:00 EDT America/New_York"
        andalso CalendarFormat.formatZoned (loc, cldr "yyyy-MM-dd HH:mm:ss XXX z VV") zTok
          = "2026-01-01 00:00:01 +09:00 JST Asia/Tokyo");
      check ("strftime directives compile to identical AST and format accurately",
        CalendarFormat.formatCivilDate (loc, strf "%Y-%m-%d") d = "2026-12-08"
        andalso CalendarFormat.formatCivilDate (loc, strf "%F") d = "2026-12-08"
        andalso CalendarFormat.formatCivilDate (loc, strf "%y/%m/%e %a %A %b %B") d = "26/12/ 8 Tue Tuesday Dec December"
        andalso CalendarFormat.formatCivilDate (loc, strf "%Y-%j %u %w Q%q %%") d = "2026-342 2 2 Q4 %"
        andalso CalendarFormat.formatCivilDate (loc, strf "%G-W%V-%u") dWeek53 = "2020-W53-4"
        andalso CalendarFormat.formatTimeOfDay (loc, strf "%T.%f") t = "14:05:09.123456"
        andalso CalendarFormat.formatTimeOfDay (loc, strf "%H:%M:%S.%N") t = "14:05:09.123456789"
        andalso CalendarFormat.formatTimeOfDay (loc, strf "%I:%M:%S %p") t = "02:05:09 PM"
        andalso CalendarFormat.formatZoned (loc, strf "%F%t%T %z %:z %Z%n") zAms = "2026-12-08\t09:30:00 +0100 +01:00 CET\n"
        andalso CalendarFormat.formatCivilDate (loc, strf "%w") (ymd (2026, 12, 6)) = "0");
      check ("CLDR & strftime date round-trip parsing",
        CalendarFormat.parseCivilDate (loc, cldr "yyyy-MM-dd") "2026-12-08" = d
        andalso CalendarFormat.parseCivilDate (loc, cldr "yyyyMMdd") "20261208" = d
        andalso CalendarFormat.parseCivilDate (loc, cldr "EEEE, MMMM d, yyyy G") "Tuesday, December 8, 2026 CE" = d
        andalso CalendarFormat.parseCivilDate (loc, cldr "EEE MMM d, yy (EEEEE)") "Tue Dec 8, 26 (T)" = d
        andalso CalendarFormat.parseCivilDate (loc, cldr "G y-MM-dd") "BCE 44-03-15" = dBce
        andalso CalendarFormat.parseCivilDate (loc, cldr "uuuu-MM-dd") "-0043-03-15" = dBce
        andalso CalendarFormat.parseCivilDate (loc, cldr "uuuu-MM-dd") "0000-01-01" = dZero
        andalso CalendarFormat.parseCivilDate (loc, cldr "yyyy-DDD") "2026-342" = d
        andalso CalendarFormat.parseCivilDate (loc, cldr "YYYY-'W'ww-e") "2020-W53-4" = dWeek53
        andalso CalendarFormat.parseCivilDate (loc, strf "%G-W%V-%u") "2020-W53-4" = dWeek53
        andalso CalendarFormat.parseCivilDate (loc, strf "%Y/%m/%e") "2026/12/ 8" = d
        andalso CalendarFormat.parseCivilDate (loc, strf "%y-%m-%d") "70-01-01" = CivilDate.unixEpoch
        andalso CalendarFormat.parseCivilDate (loc, strf "%F (Q%q)") "2026-12-08 (Q4)" = d);
      check ("CLDR & strftime time and plain date-time round-trip parsing",
        CalendarFormat.parseTimeOfDay (loc, cldr "HH:mm:ss.SSSSSSSSS", DateTime.RejectLeapSecond) "14:05:09.123456789" = t
        andalso CalendarFormat.parseTimeOfDay (loc, cldr "h:mm:ss a", DateTime.RejectLeapSecond) "2:05:09 PM" = hms (14, 5, 9)
        andalso CalendarFormat.parseTimeOfDay (loc, cldr "hh:mm a", DateTime.RejectLeapSecond) "12:00 AM" = tMidnight
        andalso CalendarFormat.parseTimeOfDay (loc, cldr "hh:mm a", DateTime.RejectLeapSecond) "12:30 PM" = tNoon
        andalso CalendarFormat.parseTimeOfDay (loc, strf "%T.%f", DateTime.RejectLeapSecond) "14:05:09.123456" = hmsn (14, 5, 9, 123456000)
        andalso CalendarFormat.parseTimeOfDay (loc, cldr "HH:mm:ss.n", DateTime.RejectLeapSecond) "01:02:03.42" = hmsn (1, 2, 3, 42)
        andalso CalendarFormat.parsePlainDateTime (loc, cldr "yyyy-MM-dd'T'HH:mm:ss.SSSSSSSSS", DateTime.RejectLeapSecond) "2026-12-08T14:05:09.123456789" = p
        andalso CalendarFormat.parsePlainDateTime (loc, strf "%F %T.%N", DateTime.RejectLeapSecond) "2026-12-08 14:05:09.123456789" = p);
      check ("parseZoned round-trips IANA zone, fixed offset, and UTC",
        let
          val patFull = cldr "yyyy-MM-dd'T'HH:mm:ss.SSSXXX'['VV']'"
          val sAms = CalendarFormat.formatZoned (loc, patFull) zAms
          val zParsed = CalendarFormat.parseZoned {
            locale = loc, pattern = patFull, cache = tzCache,
            leapMode = DateTime.ClampTo59_999999999, leapTable = iers,
            disambiguation = TimeZone.DisambiguateCompatible
          } sAms
          val patZoneOnly = cldr "yyyy-MM-dd HH:mm:ss VV"
          val zFoldEarlier = CalendarFormat.parseZoned {
            locale = loc, pattern = patZoneOnly, cache = tzCache,
            leapMode = DateTime.ClampTo59_999999999, leapTable = iers,
            disambiguation = TimeZone.DisambiguateEarlier
          } "2026-10-25 02:30:00 Europe/Amsterdam"
          val zFoldLater = CalendarFormat.parseZoned {
            locale = loc, pattern = patZoneOnly, cache = tzCache,
            leapMode = DateTime.ClampTo59_999999999, leapTable = iers,
            disambiguation = TimeZone.DisambiguateLater
          } "2026-10-25 02:30:00 Europe/Amsterdam"
          val patStrf = strf "%F %T %:z"
          val zOff = CalendarFormat.parseZoned {
            locale = loc, pattern = patStrf, cache = tzCache,
            leapMode = DateTime.ClampTo59_999999999, leapTable = iers,
            disambiguation = TimeZone.DisambiguateCompatible
          } "2026-12-08 15:00:00 +05:30"
          val zUtc = CalendarFormat.parseZoned {
            locale = loc, pattern = cldr "yyyy-MM-dd'T'HH:mm:ssXXX", cache = tzCache,
            leapMode = DateTime.ClampTo59_999999999, leapTable = iers,
            disambiguation = TimeZone.DisambiguateCompatible
          } "2026-12-08T08:30:00Z"
          val zHyphen = CalendarFormat.parseZoned {
            locale = loc, pattern = cldr "VV-yyyy-MM-dd HH:mm:ss", cache = tzCache,
            leapMode = DateTime.ClampTo59_999999999, leapTable = iers,
            disambiguation = TimeZone.DisambiguateCompatible
          } "Europe/Amsterdam-2026-12-08 09:30:00"
          val zShortX = CalendarFormat.parseZoned {
            locale = loc, pattern = cldr "yyyy-MM-dd HH:mm:ss X", cache = tzCache,
            leapMode = DateTime.ClampTo59_999999999, leapTable = iers,
            disambiguation = TimeZone.DisambiguateCompatible
          } "2026-12-08 09:30:00 +01"
          val zGmt = CalendarFormat.parseZoned {
            locale = loc, pattern = cldr "yyyy-MM-dd HH:mm:ss ZZZZ", cache = tzCache,
            leapMode = DateTime.ClampTo59_999999999, leapTable = iers,
            disambiguation = TimeZone.DisambiguateCompatible
          } "2026-12-08 09:30:00 GMT+01:00"
          val zLmt = TimeZone.fromInstant (TimeZone.fixedOffset 1172, utcInst (1909, 1, 1, 12, 0, 0, 0))
          val sLmt9557 = CalendarFormat.toRfc9557 {zoned = zLmt, calendar = NONE}
          val zLmtParsed = CalendarFormat.fromRfc9557 {
            cache = tzCache, leapMode = DateTime.RejectLeapSecond, leapTable = iers,
            offsetConflict = TimeZone.OffsetReject, disambiguation = TimeZone.DisambiguateCompatible
          } sLmt9557
        in
          #instant zParsed = #instant zAms
          andalso TimeZone.name (#zone zParsed) = "Europe/Amsterdam"
          andalso #offsetSec (#info zFoldEarlier) = 7200
          andalso #offsetSec (#info zFoldLater) = 3600
          andalso #offsetSec (#info zOff) = 19800
          andalso TimeZone.name (#zone zUtc) = "UTC"
          andalso #instant zUtc = utcInst (2026, 12, 8, 8, 30, 0, 0)
          andalso #localPlain zHyphen = plain (2026, 12, 8, 9, 30, 0, 0)
          andalso TimeZone.name (#zone zHyphen) = "Europe/Amsterdam"
          andalso #offsetSec (#info zShortX) = 3600
          andalso #offsetSec (#info zGmt) = 3600
          andalso sLmt9557 = "1909-01-01T12:19:32+00:19:32[+00:19:32]"
          andalso #instant (#zoned zLmtParsed) = #instant zLmt
          andalso #offsetSec (#info (#zoned zLmtParsed)) = 1172
        end)
    end

  (* 3. All 12 calendar systems & pivot-table bucket formatting *)
  fun multiCalendarAndBucketTests () =
    let
      val loc = CalendarFormat.enUsLocale
      fun cldr s = CalendarFormat.compileCldr s
      fun strf s = CalendarFormat.compileStrftime s
      val refDate = ymd (2026, 12, 8)

      (* Hebrew 5784 is a leap year (Adar I = month 12, Adar II = month 13);
         Hebrew 5786 is a common year (Adar = month 12). *)
      val hebAdar1 : CalendarSystem.cal_date =
        {system = CalendarSystem.Hebrew, era = 1, year = 5784, month = 12, isLeapMonth = false, day = 14}
      val hebAdar2 : CalendarSystem.cal_date =
        {system = CalendarSystem.Hebrew, era = 1, year = 5784, month = 13, isLeapMonth = true, day = 14}
      val hebAdarCommon : CalendarSystem.cal_date =
        {system = CalendarSystem.Hebrew, era = 1, year = 5786, month = 12, isLeapMonth = false, day = 14}

      (* Japanese Reiwa 1 accession day: 2019-05-01 *)
      val jpReiwa1 = CalendarSystem.fromCivilDate CalendarSystem.Japanese (ymd (2019, 5, 1))
      val jpHeisei1 = CalendarSystem.fromCivilDate CalendarSystem.Japanese (ymd (1989, 1, 8))
      val jpPre = CalendarSystem.fromCivilDate CalendarSystem.Japanese (ymd (1868, 9, 7))

      (* Chinese 2023 leap month 2: 2023-03-22 is Leap Month 2 Day 1 *)
      val cnLeap = CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2023, 3, 22))
      val cnReg = CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2023, 2, 20))

      (* Corporate FiscalMonthly (Oct 1 start, labelByEndYear = true): 2026-08-15 is FY 2026 month 11 = Q4 *)
      val fiscalSys = CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 10, labelByEndYear = true})
      val fiscalCd = CalendarSystem.fromCivilDate fiscalSys (ymd (2026, 8, 15))

      (* Remaining calendar systems *)
      val julBce = CalendarSystem.fromCivilDate CalendarSystem.Julian (ymd (~43, 3, 13))
      val jgSys = CalendarSystem.JulianGregorian (ymd (1582, 10, 15))
      val jgPre = CalendarSystem.fromCivilDate jgSys (ymd (1582, 10, 14))
      val isoWeekCd = CalendarSystem.fromCivilDate CalendarSystem.IsoWeek (ymd (2020, 12, 31))
      val islCivil : CalendarSystem.cal_date =
        {system = CalendarSystem.IslamicTabularCivil, era = 1, year = 1447, month = 9, isLeapMonth = false, day = 1}
      val islUaq = CalendarSystem.fromCivilDate CalendarSystem.IslamicUmmAlQura refDate
      val perAstro : CalendarSystem.cal_date =
        {system = CalendarSystem.PersianAstro, era = 1, year = 1405, month = 1, isLeapMonth = false, day = 1}
      val copEp : CalendarSystem.cal_date =
        {system = CalendarSystem.Coptic, era = 1, year = 1742, month = 13, isLeapMonth = false, day = 5}
      val ethPag : CalendarSystem.cal_date =
        {system = CalendarSystem.Ethiopic, era = 1, year = 2018, month = 13, isLeapMonth = false, day = 5}
      val indChaitra : CalendarSystem.cal_date =
        {system = CalendarSystem.IndianCivil, era = 1, year = 1948, month = 1, isLeapMonth = false, day = 1}

      (* Pivot buckets across all 7 grains *)
      val bEraJp = CalendarSystem.bucketOf (CalendarSystem.Japanese, CalendarSystem.GrainEra) (ymd (2019, 5, 1))
      val bYearGreg = CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainYear) refDate
      val bHalf1 = CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainHalfYear) (ymd (2026, 3, 1))
      val bHalf2 = CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainHalfYear) (ymd (2026, 9, 1))
      val bQ4Fiscal = CalendarSystem.bucketOf (fiscalSys, CalendarSystem.GrainQuarter) (ymd (2026, 8, 15))
      val bHebAdar1 = CalendarSystem.bucketOf (CalendarSystem.Hebrew, CalendarSystem.GrainMonth) (CalendarSystem.toCivilDate hebAdar1)
      val bHebAdar2 = CalendarSystem.bucketOf (CalendarSystem.Hebrew, CalendarSystem.GrainMonth) (CalendarSystem.toCivilDate hebAdar2)
      val bCnLeap = CalendarSystem.bucketOf (CalendarSystem.Chinese, CalendarSystem.GrainMonth) (ymd (2023, 3, 22))
      val bIsoW53 = CalendarSystem.bucketOf (CalendarSystem.IsoWeek, CalendarSystem.GrainWeek) (ymd (2020, 12, 31))
      val bDayGreg = CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainDay) refDate

      (* Custom German-like locale proving extensibility *)
      val customLoc : CalendarFormat.locale = {
        tag = "de-DE",
        weekdaysWide = Vector.fromList ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"],
        weekdaysAbbr = Vector.fromList ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"],
        weekdaysNarrow = Vector.fromList ["M", "D", "M", "D", "F", "S", "S"],
        monthsWide = fn _ => Vector.fromList ["Januar", "Februar", "Maerz", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"],
        monthsAbbr = fn _ => Vector.fromList ["Jan", "Feb", "Mrz", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"],
        quartersWide = Vector.fromList ["1. Quartal", "2. Quartal", "3. Quartal", "4. Quartal"],
        quartersAbbr = Vector.fromList ["Q1", "Q2", "Q3", "Q4"],
        eraName = fn (_, e) => if e = 0 then "v. Chr." else "n. Chr.",
        leapMonthPrefix = "Schalt-",
        amPm = ("vorm.", "nachm.")
      }
    in
      check ("Hebrew Adar I / Adar II (leap) vs Adar (common)",
        CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") hebAdar1 = "14 Adar I 5784 AM"
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") hebAdar2 = "14 Adar II 5784 AM"
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMM y G") hebAdar1 = "14 Adar I 5784 AM"
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMM y G") hebAdar2 = "14 Adar II 5784 AM"
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") hebAdarCommon = "14 Adar 5786 AM");
      check ("Japanese imperial eras including Reiwa 1",
        CalendarFormat.formatCalDate (loc, cldr "G y MMMM d") jpReiwa1 = "Reiwa 1 May 1"
        andalso CalendarFormat.formatCalDate (loc, cldr "GGGG y-MM-dd") jpHeisei1 = "Heisei 1-01-08"
        andalso CalendarFormat.formatCalDate (loc, cldr "G y-MM-dd") jpPre = "Pre-Meiji 1868-09-07");
      check ("Chinese lunisolar regular and leap months",
        #isLeapMonth cnLeap
        andalso not (#isLeapMonth cnReg)
        andalso CalendarFormat.formatCalDate (loc, cldr "G y, MMMM d") cnLeap = "Cycle 78 40, Leap Month 2 1"
        andalso CalendarFormat.formatCalDate (loc, cldr "G y, MMM d") cnLeap = "Cycle 78 40, Leap M2 1"
        andalso CalendarFormat.formatCalDate (loc, cldr "G y, MMMM d") cnReg = "Cycle 78 40, Month 2 1");
      check ("Fiscal, Julian, JulianGregorian, IsoWeek, Islamic, Persian, Coptic, Ethiopic, IndianCivil",
        CalendarFormat.formatCalDate (loc, cldr "G y-'Q'Q (M)") fiscalCd = "FY 2026-Q4 (11)"
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") julBce = "15 March 44 BCE"
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") jgPre = "4 October 1582 CE"
        andalso CalendarFormat.formatCalDate (loc, cldr "YYYY-'W'ww-e (MMMM)") isoWeekCd = "2020-W53-4 (W53)"
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") islCivil = "1 Ramadan 1447 AH"
        andalso String.isSuffix " AH" (CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") islUaq)
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") perAstro = "1 Farvardin 1405 SH"
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") copEp = "5 Nasie 1742 AM"
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") ethPag = "5 Pagume 2018 AM"
        andalso CalendarFormat.formatCalDate (loc, cldr "d MMMM y G") indChaitra = "1 Chaitra 1948 SE");
      check ("formatBucket covers all 7 grains and multi-calendar leap keys",
        CalendarFormat.formatBucket (loc, cldr "GGGG") bEraJp = "Reiwa"
        andalso CalendarFormat.formatBucket (loc, cldr "yyyy") bYearGreg = "2026"
        andalso CalendarFormat.formatBucket (loc, cldr "yyyy-'H'Q") bHalf1 = "2026-H1"
        andalso CalendarFormat.formatBucket (loc, cldr "yyyy-'H'Q") bHalf2 = "2026-H2"
        andalso CalendarFormat.formatBucket (loc, cldr "G y-'Q'Q") bQ4Fiscal = "FY 2026-Q4"
        andalso CalendarFormat.formatBucket (loc, strf "%Y-Q%q") bQ4Fiscal = "2026-Q4"
        andalso CalendarFormat.formatBucket (loc, cldr "MMMM y G") bHebAdar1 = "Adar I 5784 AM"
        andalso CalendarFormat.formatBucket (loc, cldr "MMMM y G") bHebAdar2 = "Adar II 5784 AM"
        andalso CalendarFormat.formatBucket (loc, cldr "G y MMMM") bCnLeap = "Cycle 78 40 Leap Month 2"
        andalso CalendarFormat.formatBucket (loc, strf "%G-W%V") bIsoW53 = "2020-W53"
        andalso CalendarFormat.formatBucket (loc, cldr "yyyy-MM-dd (DDD)") bDayGreg = "2026-12-08 (342)");
      check ("extensible custom locale formats and parses cleanly",
        CalendarFormat.formatCivilDate (customLoc, cldr "EEEE, d. MMMM yyyy G") refDate = "Dienstag, 8. Dezember 2026 n. Chr."
        andalso CalendarFormat.parseCivilDate (customLoc, cldr "EEEE, d. MMMM yyyy G") "Dienstag, 8. Dezember 2026 n. Chr." = refDate
        andalso CalendarFormat.formatCalDate (customLoc, cldr "MMMM") cnLeap = "Schalt-Februar")
    end

  (* 4. ISO 8601 Date, Time, Plain, Duration & Period Codecs + Doc Examples *)
  fun iso8601CodecTests () =
    let
      val d0 = ymd (0, 1, 1)
      val dBce = ymd (~43, 3, 15)
      val dBig = ymd (10000, 1, 1)
      val t0 = hms (9, 30, 0)
      val tHalf = hmsn (9, 30, 0, 500000000)
      val tMs = hmsn (9, 30, 0, 123000000)
      val tUs = hmsn (9, 30, 0, 123456000)
      val tNs = hmsn (9, 30, 0, 123456789)
      val tOneNs = hmsn (0, 0, 0, 1)

      val durComplex =
        DateTime.durationFromNanos (
          IntInf.+ (
            IntInf.* (IntInf.fromInt (3 * 86400 + 4 * 3600 + 5 * 60 + 6), IntInf.fromInt 1000000000),
            IntInf.fromInt 123456789))
      val durNeg = DateTime.durationFromSeconds (IntInf.fromInt ~5400) (* -PT1H30M *)
      val durNegSub = DateTime.durationFromMillis (IntInf.fromInt ~500) (* -PT0.5S *)
      val durDays = DateTime.durationFromDaysNanos (2, 0)

      val perFull : CivilDate.period = {years = 1, months = 2, weeks = 3, days = 4}
      val perNeg : CivilDate.period = {years = 0, months = ~6, weeks = 0, days = 0}
      val perMixed : CivilDate.period = {years = 1, months = ~2, weeks = 0, days = 3}
    in
      check ("signature doc Example claims hold",
        CalendarFormat.toIsoDate CivilDate.unixEpoch = "1970-01-01"
        andalso CalendarFormat.fromIsoDate "2026-12-08" = CivilDate.fromYmd {year = 2026, month = 12, day = 8});
      check ("ISO 8601 date round-trips including BCE, year 0, 5-digit, and bounds",
        CalendarFormat.toIsoDate d0 = "0000-01-01"
        andalso CalendarFormat.fromIsoDate "0000-01-01" = d0
        andalso CalendarFormat.toIsoDate dBce = "-000043-03-15"
        andalso CalendarFormat.fromIsoDate "-000043-03-15" = dBce
        andalso CalendarFormat.fromIsoDate "-0043-03-15" = dBce
        andalso CalendarFormat.toIsoDate dBig = "+010000-01-01"
        andalso CalendarFormat.fromIsoDate "+010000-01-01" = dBig
        andalso CalendarFormat.fromIsoDate "+10000-01-01" = dBig
        andalso CalendarFormat.fromIsoDate (CalendarFormat.toIsoDate CivilDate.minDate) = CivilDate.minDate
        andalso CalendarFormat.fromIsoDate (CalendarFormat.toIsoDate CivilDate.maxDate) = CivilDate.maxDate);
      check ("ISO 8601 date rejects invalid syntax and dates",
        raisesCalendarError (fn () => CalendarFormat.fromIsoDate "-0000-01-01")
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoDate "10000-01-01")
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoDate "2026-02-29")
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoDate "2026-12-08extra")
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoDate "2026-1-8"));
      check ("ISO 8601 time formatting and sub-nanosecond truncation round-trips",
        CalendarFormat.toIsoTime t0 = "09:30:00"
        andalso CalendarFormat.toIsoTime tHalf = "09:30:00.5"
        andalso CalendarFormat.toIsoTime tMs = "09:30:00.123"
        andalso CalendarFormat.toIsoTime tUs = "09:30:00.123456"
        andalso CalendarFormat.toIsoTime tNs = "09:30:00.123456789"
        andalso CalendarFormat.toIsoTime tOneNs = "00:00:00.000000001"
        andalso CalendarFormat.fromIsoTime DateTime.RejectLeapSecond "09:30" = t0
        andalso CalendarFormat.fromIsoTime DateTime.RejectLeapSecond "09:30:00,5" = tHalf
        andalso CalendarFormat.fromIsoTime DateTime.RejectLeapSecond "09:30:00.123456789987654321" = tNs
        andalso CalendarFormat.fromIsoTime DateTime.RejectLeapSecond "00:00:00.000000001" = tOneNs
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoTime DateTime.RejectLeapSecond "09:30:00.")
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoTime DateTime.RejectLeapSecond "24:00:00"));
      check ("ISO 8601 plain date-time round-trips",
        let
          val p1 = plain (2026, 12, 8, 9, 30, 0, 123456789)
          val p2 = plain (~43, 3, 15, 12, 0, 0, 0)
        in
          CalendarFormat.toIsoPlain p1 = "2026-12-08T09:30:00.123456789"
          andalso CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond "2026-12-08T09:30:00.123456789" = p1
          andalso CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond "2026-12-08 09:30:00.123456789" = p1
          andalso CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond "2026-12-08t09:30:00.123456789" = p1
          andalso CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond (CalendarFormat.toIsoPlain p2) = p2
        end);
      check ("ISO 8601 duration round-trips including negative and sub-ns",
        CalendarFormat.durationToIso8601 DateTime.zeroDuration = "PT0S"
        andalso CalendarFormat.durationToIso8601 durComplex = "P3DT4H5M6.123456789S"
        andalso CalendarFormat.durationToIso8601 durNeg = "-PT1H30M"
        andalso CalendarFormat.durationToIso8601 durNegSub = "-PT0.5S"
        andalso CalendarFormat.durationToIso8601 durDays = "P2D"
        andalso CalendarFormat.durationFromIso8601 "PT0S" = DateTime.zeroDuration
        andalso CalendarFormat.durationFromIso8601 "-PT0S" = DateTime.zeroDuration
        andalso CalendarFormat.durationFromIso8601 "P3DT4H5M6.123456789999S" = durComplex
        andalso CalendarFormat.durationFromIso8601 "-PT1H30M" = durNeg
        andalso CalendarFormat.durationFromIso8601 "-PT0.5S" = durNegSub
        andalso CalendarFormat.durationFromIso8601 "P1W2D" = DateTime.durationFromDaysNanos (9, 0)
        andalso raisesCalendarError (fn () => CalendarFormat.durationFromIso8601 "P1Y")
        andalso raisesCalendarError (fn () => CalendarFormat.durationFromIso8601 "P2M")
        andalso raisesCalendarError (fn () => CalendarFormat.durationFromIso8601 "P")
        andalso raisesCalendarError (fn () => CalendarFormat.durationFromIso8601 "PT")
        andalso raisesCalendarError (fn () => CalendarFormat.durationFromIso8601 "P1DT")
        andalso raisesCalendarError (fn () => CalendarFormat.durationFromIso8601 "PT1S2M"));
      check ("ISO 8601 period round-trips including negative and mixed signs",
        CalendarFormat.periodToIso8601 CivilDate.zeroPeriod = "P0D"
        andalso CalendarFormat.periodToIso8601 perFull = "P1Y2M3W4D"
        andalso CalendarFormat.periodToIso8601 perNeg = "-P6M"
        andalso CalendarFormat.periodToIso8601 perMixed = "P1Y-2M3D"
        andalso CalendarFormat.periodFromIso8601 "P0D" = CivilDate.zeroPeriod
        andalso CalendarFormat.periodFromIso8601 "P1Y2M3W4D" = perFull
        andalso CalendarFormat.periodFromIso8601 "-P6M" = perNeg
        andalso CalendarFormat.periodFromIso8601 "P1Y-2M3D" = perMixed
        andalso raisesCalendarError (fn () => CalendarFormat.periodFromIso8601 "PT1H")
        andalso raisesCalendarError (fn () => CalendarFormat.periodFromIso8601 "P")
        andalso raisesCalendarError (fn () => CalendarFormat.periodFromIso8601 "P1D2Y")
        andalso raisesCalendarError (fn () => CalendarFormat.periodFromIso8601 "P99999999999999999999Y"))
    end

  (* 5. RFC 3339 & RFC 9557 IXDTF codecs, critical tags, and all 4 offset_conflict modes *)
  fun rfc3339And9557Tests () =
    let
      val zAms = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (tzAms, plain (2026, 12, 8, 9, 30, 0, 0))
      val instAms = #instant zAms (* 2026-12-08T08:30:00Z *)
      val r3339Cfg = {leapMode = DateTime.RejectLeapSecond, leapTable = iers}

      fun parse9557 (conflict, disamb) text =
        CalendarFormat.fromRfc9557 {
          cache = tzCache,
          leapMode = DateTime.ClampTo59_999999999,
          leapTable = iers,
          offsetConflict = conflict,
          disambiguation = disamb
        } text

      val ixdtfHebrew = CalendarFormat.toRfc9557 {zoned = zAms, calendar = SOME CalendarSystem.Hebrew}
      val parsedHebrew = parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible) ixdtfHebrew

      val fiscal445 = CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {
        pattern = (4, 4, 5), endMonth = 1, lastWeekday = CivilDate.Sat
      })
      val jgCut = CalendarSystem.JulianGregorian (ymd (1582, 10, 15))
      val systemsToRoundTrip = [
        CalendarSystem.Gregorian, CalendarSystem.Julian, jgCut, CalendarSystem.IsoWeek,
        fiscal445, CalendarSystem.Hebrew, CalendarSystem.IslamicTabularCivil,
        CalendarSystem.IslamicTabularAstro, CalendarSystem.IslamicUmmAlQura,
        CalendarSystem.PersianAstro, CalendarSystem.PersianArithmetic,
        CalendarSystem.Chinese, CalendarSystem.Coptic, CalendarSystem.Ethiopic,
        CalendarSystem.IndianCivil, CalendarSystem.Japanese
      ]

      (* Conflicting offset: +02:00 in December when Europe/Amsterdam is +01:00 *)
      val conflictStr = "2026-12-08T09:30:00+02:00[Europe/Amsterdam]"
      val resUseInst = parse9557 (TimeZone.OffsetUseInstant, TimeZone.DisambiguateCompatible) conflictStr
      val resPrefWall = parse9557 (TimeZone.OffsetPreferWall, TimeZone.DisambiguateCompatible) conflictStr
      val resClipValid = parse9557 (TimeZone.OffsetClip, TimeZone.DisambiguateCompatible) conflictStr
      (* Spring-forward gap 2026-03-29T02:30:00 does not exist in Europe/Amsterdam *)
      val gapConflictStr = "2026-03-29T02:30:00+01:00[Europe/Amsterdam]"
      val resClipGap = parse9557 (TimeZone.OffsetClip, TimeZone.DisambiguateCompatible) gapConflictStr
      val resPrefWallGap = parse9557 (TimeZone.OffsetPreferWall, TimeZone.DisambiguateEarlier) gapConflictStr
      (* Fall-back fold 2026-10-25T02:30:00 with bogus offset +03:00 *)
      val foldConflictStr = "2026-10-25T02:30:00+03:00[Europe/Amsterdam]"
      val resClipFoldLater = parse9557 (TimeZone.OffsetClip, TimeZone.DisambiguateLater) foldConflictStr
      (* Z[Europe/Amsterdam] means UTC instant projected into Europe/Amsterdam *)
      val resZWithZone = parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible) "2026-12-08T08:30:00Z[Europe/Amsterdam]"
    in
      check ("RFC 3339 UTC & zoned formatting and parsing",
        CalendarFormat.toRfc3339Utc instAms = "2026-12-08T08:30:00Z"
        andalso CalendarFormat.toRfc3339Zoned zAms = "2026-12-08T09:30:00+01:00"
        andalso CalendarFormat.fromRfc3339 r3339Cfg "2026-12-08T08:30:00Z" = instAms
        andalso CalendarFormat.fromRfc3339 r3339Cfg "2026-12-08t08:30:00z" = instAms
        andalso CalendarFormat.fromRfc3339 r3339Cfg "2026-12-08 09:30:00+01:00" = instAms
        andalso CalendarFormat.fromRfc3339 r3339Cfg "2026-12-08T08:30:00-00:00" = instAms
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc3339 r3339Cfg "2026-12-08T08:30:00")
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc3339 r3339Cfg "2026-12-08T08:30:00,5Z")
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc3339 r3339Cfg "2026-12-08T08:30Z"));
      check ("RFC 9557 IXDTF exact serialization & round-trip for [Europe/Amsterdam][u-ca=hebrew]",
        ixdtfHebrew = "2026-12-08T09:30:00+01:00[Europe/Amsterdam][u-ca=hebrew]"
        andalso #instant (#zoned parsedHebrew) = instAms
        andalso #localPlain (#zoned parsedHebrew) = #localPlain zAms
        andalso TimeZone.name (#zone (#zoned parsedHebrew)) = "Europe/Amsterdam"
        andalso #calendar parsedHebrew = SOME CalendarSystem.Hebrew);
      check ("RFC 9557 round-trips every CalendarSystem.system variant",
        List.all
          (fn sys =>
            let
              val s = CalendarFormat.toRfc9557 {zoned = zAms, calendar = SOME sys}
              val v = parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible) s
            in
              #instant (#zoned v) = instAms andalso #calendar v = SOME sys
            end)
          systemsToRoundTrip);
      check ("RFC 9557 critical '!' tags and unknown non-critical tags",
        let
          val vCrit =
            parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible)
              "2026-12-08T09:30:00+01:00[!Europe/Amsterdam][!u-ca=hebrew][x-custom=hello-world][foo_1=bar]"
          val vNoZone =
            parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible)
              "2026-12-08T09:30:00+01:00[u-ca=persian]"
          val vFixedBracket =
            parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible)
              "2026-12-08T09:30:00+01:00[+01:00]"
        in
          #instant (#zoned vCrit) = instAms
          andalso TimeZone.name (#zone (#zoned vCrit)) = "Europe/Amsterdam"
          andalso #calendar vCrit = SOME CalendarSystem.Hebrew
          andalso #instant (#zoned vNoZone) = instAms
          andalso #calendar vNoZone = SOME CalendarSystem.PersianAstro
          andalso #offsetSec (#info (#zoned vFixedBracket)) = 3600
        end);
      check ("RFC 9557 rejects unknown critical tags, unknown u-ca, and malformed brackets",
        raisesCalendarError (fn () =>
          parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible)
            "2026-12-08T09:30:00+01:00[Europe/Amsterdam][!foo=bar]")
        andalso raisesCalendarError (fn () =>
          parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible)
            "2026-12-08T09:30:00+01:00[Europe/Amsterdam][!u-ca=bogus]")
        andalso raisesCalendarError (fn () =>
          parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible)
            "2026-12-08T09:30:00+01:00[Europe/Amsterdam][u-ca=bogus]")
        andalso raisesCalendarError (fn () =>
          parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible)
            "2026-12-08T09:30:00+01:00[u-ca=hebrew][Europe/Amsterdam]")
        andalso raisesCalendarError (fn () =>
          parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible)
            "2026-12-08T09:30:00+01:00[Europe/Amsterdam][America/New_York]")
        andalso raisesCalendarError (fn () =>
          parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible)
            "2026-12-08T09:30:00+01:00[Europe/Amsterdam][u-ca=hebrew][!u-ca=chinese]"));
      check ("RFC 9557 all 4 offset_conflict modes & Z projection",
        raisesTimeZoneError (fn () =>
          parse9557 (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible) conflictStr)
        (* OffsetUseInstant: 09:30+02:00 = 07:30Z -> 08:30+01:00 in Amsterdam *)
        andalso #instant (#zoned resUseInst) = utcInst (2026, 12, 8, 7, 30, 0, 0)
        andalso #localPlain (#zoned resUseInst) = plain (2026, 12, 8, 8, 30, 0, 0)
        (* OffsetPreferWall: 09:30 local in Amsterdam -> 08:30Z *)
        andalso #instant (#zoned resPrefWall) = instAms
        andalso #localPlain (#zoned resPrefWall) = plain (2026, 12, 8, 9, 30, 0, 0)
        (* OffsetClip on valid wall: preserves wall 09:30+01:00 *)
        andalso #instant (#zoned resClipValid) = instAms
        (* OffsetClip on DST gap: falls back to explicit offset instant 02:30+01:00 = 01:30Z -> 03:30+02:00 *)
        andalso #instant (#zoned resClipGap) = utcInst (2026, 3, 29, 1, 30, 0, 0)
        andalso #localPlain (#zoned resClipGap) = plain (2026, 3, 29, 3, 30, 0, 0)
        (* OffsetPreferWall + DisambiguateEarlier on DST gap -> 01:30+01:00 *)
        andalso #localPlain (#zoned resPrefWallGap) = plain (2026, 3, 29, 1, 30, 0, 0)
        (* OffsetClip + DisambiguateLater on DST fold -> 02:30+01:00 (later) *)
        andalso #offsetSec (#info (#zoned resClipFoldLater)) = 3600
        (* Z with [Europe/Amsterdam] projects 08:30Z -> 09:30+01:00 *)
        andalso #instant (#zoned resZWithZone) = instAms
        andalso #localPlain (#zoned resZWithZone) = plain (2026, 12, 8, 9, 30, 0, 0))
    end

  (* 6. All 4 :60 leap-second modes on real UTC, non-UTC offset, and bogus :60 *)
  fun leapSecondModeTests () =
    let
      val realUtcStr = "2016-12-31T23:59:60Z"
      val realAmsStr = "2017-01-01T00:59:60+01:00"
      val realAms9557 = "2017-01-01T00:59:60+01:00[Europe/Amsterdam]"
      val realNyStr = "2016-12-31T18:59:60-05:00"
      val realIstStr = "2017-01-01T05:29:60+05:30"
      val real1972Str = "1972-06-30T23:59:60Z"
      val bogusMidday = "2026-05-10T12:00:60Z"
      val bogusDec31 = "2026-12-31T23:59:60Z"
      val bogus2016Noon = "2016-12-31T12:59:60Z"
      val bogusAms9557 = "2026-05-10T14:00:60+02:00[Europe/Amsterdam]"

      val expectedClamp = utcInst (2016, 12, 31, 23, 59, 59, 999999999)
      val expectedRoll = utcInst (2017, 1, 1, 0, 0, 0, 0)
      val expected1972Clamp = utcInst (1972, 6, 30, 23, 59, 59, 999999999)

      fun r3339 mode s = CalendarFormat.fromRfc3339 {leapMode = mode, leapTable = iers} s
      fun r9557 mode s =
        CalendarFormat.fromRfc9557 {
          cache = tzCache, leapMode = mode, leapTable = iers,
          offsetConflict = TimeZone.OffsetReject,
          disambiguation = TimeZone.DisambiguateCompatible
        } s
    in
      check ("RFC 3339 real leap second 2016-12-31T23:59:60Z across all 4 modes",
        r3339 DateTime.ClampTo59_999999999 realUtcStr = expectedClamp
        andalso r3339 DateTime.RollToNextSecond realUtcStr = expectedRoll
        andalso r3339 DateTime.ValidateIersTable realUtcStr = expectedClamp
        andalso raisesCalendarError (fn () => r3339 DateTime.RejectLeapSecond realUtcStr)
        andalso r3339 DateTime.ValidateIersTable real1972Str = expected1972Clamp);
      check ("RFC 3339 real leap second in non-UTC offsets (+01:00, -05:00, +05:30)",
        r3339 DateTime.ValidateIersTable realAmsStr = expectedClamp
        andalso r3339 DateTime.RollToNextSecond realAmsStr = expectedRoll
        andalso r3339 DateTime.ClampTo59_999999999 realAmsStr = expectedClamp
        andalso raisesCalendarError (fn () => r3339 DateTime.RejectLeapSecond realAmsStr)
        andalso r3339 DateTime.ValidateIersTable realNyStr = expectedClamp
        andalso r3339 DateTime.ValidateIersTable realIstStr = expectedClamp);
      check ("RFC 3339 bogus :60 rejected by ValidateIersTable and RejectLeapSecond",
        r3339 DateTime.ClampTo59_999999999 bogusMidday = utcInst (2026, 5, 10, 12, 0, 59, 999999999)
        andalso r3339 DateTime.RollToNextSecond bogusMidday = utcInst (2026, 5, 10, 12, 1, 0, 0)
        andalso raisesCalendarError (fn () => r3339 DateTime.ValidateIersTable bogusMidday)
        andalso raisesCalendarError (fn () => r3339 DateTime.ValidateIersTable bogusDec31)
        andalso raisesCalendarError (fn () => r3339 DateTime.ValidateIersTable bogus2016Noon)
        andalso raisesCalendarError (fn () => r3339 DateTime.RejectLeapSecond bogusMidday));
      check ("RFC 9557 real and bogus :60 across all 4 modes and offsetConflict",
        #instant (#zoned (r9557 DateTime.ValidateIersTable realAms9557)) = expectedClamp
        andalso #localPlain (#zoned (r9557 DateTime.ValidateIersTable realAms9557)) = plain (2017, 1, 1, 0, 59, 59, 999999999)
        andalso #instant (#zoned (r9557 DateTime.RollToNextSecond realAms9557)) = expectedRoll
        andalso #localPlain (#zoned (r9557 DateTime.RollToNextSecond realAms9557)) = plain (2017, 1, 1, 1, 0, 0, 0)
        andalso #instant (#zoned (r9557 DateTime.ClampTo59_999999999 realAms9557)) = expectedClamp
        andalso #instant (#zoned (r9557 DateTime.ValidateIersTable "2016-12-31T23:59:60Z[Europe/Amsterdam]")) = expectedClamp
        andalso #localPlain (#zoned (r9557 DateTime.ValidateIersTable "2016-12-31T23:59:60Z[Europe/Amsterdam]")) = plain (2017, 1, 1, 0, 59, 59, 999999999)
        andalso #instant (#zoned (CalendarFormat.fromRfc9557 {
          cache = tzCache, leapMode = DateTime.ValidateIersTable, leapTable = iers,
          offsetConflict = TimeZone.OffsetUseInstant,
          disambiguation = TimeZone.DisambiguateCompatible
        } "2017-01-01T01:59:60+02:00[Europe/Amsterdam]")) = expectedClamp
        andalso raisesTimeZoneError (fn () => r9557 DateTime.ValidateIersTable "2017-01-01T01:59:60+02:00[Europe/Amsterdam]")
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc9557 {
          cache = tzCache, leapMode = DateTime.ValidateIersTable, leapTable = iers,
          offsetConflict = TimeZone.OffsetClip,
          disambiguation = TimeZone.DisambiguateCompatible
        } "2017-01-01T01:59:60+02:00[Europe/Amsterdam]")
        andalso raisesCalendarError (fn () => r9557 DateTime.RejectLeapSecond realAms9557)
        andalso raisesCalendarError (fn () => r9557 DateTime.ValidateIersTable bogusAms9557));
      check ("parseTimeOfDay, fromIsoTime, parsePlainDateTime, fromIsoPlain, parseZoned on :60",
        CalendarFormat.fromIsoTime DateTime.ClampTo59_999999999 "23:59:60" = TimeOfDay.maxTime
        andalso CalendarFormat.fromIsoTime DateTime.RollToNextSecond "23:59:60" = TimeOfDay.midnight
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoTime DateTime.ValidateIersTable "23:59:60")
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoTime DateTime.RejectLeapSecond "23:59:60")
        andalso CalendarFormat.fromIsoPlain DateTime.RollToNextSecond "2016-12-31T23:59:60" = plain (2017, 1, 1, 0, 0, 0, 0)
        andalso CalendarFormat.fromIsoPlain DateTime.ClampTo59_999999999 "2016-12-31T23:59:60" = plain (2016, 12, 31, 23, 59, 59, 999999999)
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoPlain DateTime.ValidateIersTable "2016-12-31T23:59:60")
        andalso #instant (CalendarFormat.parseZoned {
          locale = CalendarFormat.isoLocale,
          pattern = CalendarFormat.compileCldr "yyyy-MM-dd'T'HH:mm:ssXXX",
          cache = tzCache,
          leapMode = DateTime.ValidateIersTable,
          leapTable = iers,
          disambiguation = TimeZone.DisambiguateCompatible
        } realAmsStr) = expectedClamp
        andalso raisesCalendarError (fn () => CalendarFormat.parseZoned {
          locale = CalendarFormat.isoLocale,
          pattern = CalendarFormat.compileCldr "yyyy-MM-dd'T'HH:mm:ssXXX",
          cache = tzCache,
          leapMode = DateTime.ValidateIersTable,
          leapTable = iers,
          disambiguation = TimeZone.DisambiguateCompatible
        } bogusMidday))
    end

  (* 7. Format & parser DoS hardening and strict conflict rejection *)
  fun securityAndStrictnessTests () =
    let
      val loc = CalendarFormat.enUsLocale
      val hugePat = CharVector.tabulate (5000, fn _ => #"y")
      val manyTokensCldr = String.concat (List.tabulate (600, fn _ => "y-")) (* 1200 tokens, 1200 chars *)
      val manyTokensStrf = String.concat (List.tabulate (600, fn _ => "%Y-"))
      val fracBomb = "12:34:56." ^ CharVector.tabulate (200, fn _ => #"1")
      val hugeFracBomb = "12:34:56." ^ CharVector.tabulate (10000, fn _ => #"1")
      val hugeRfc3339 = "2026-12-08T12:34:56." ^ CharVector.tabulate (10000, fn _ => #"1") ^ "Z"
      val manyAnnotations =
        "2026-12-08T09:30:00+01:00[UTC]" ^ String.concat (List.tabulate (40, fn _ => "[x-a=1]"))
      val longAnnotationVal =
        "2026-12-08T09:30:00+01:00[UTC][u-ca=" ^ CharVector.tabulate (200, fn _ => #"a") ^ "]"
    in
      check ("CLDR & strftime reject unterminated quotes, unknown directives, and huge patterns",
        raisesCalendarError (fn () => CalendarFormat.compileCldr "'unterminated")
        andalso raisesCalendarError (fn () => CalendarFormat.compileCldr "yyyy-'abc")
        andalso raisesCalendarError (fn () => CalendarFormat.compileCldr "yyyy-P-dd")
        andalso raisesCalendarError (fn () => CalendarFormat.compileCldr "V")
        andalso raisesCalendarError (fn () => CalendarFormat.compileCldr "VVV")
        andalso raisesCalendarError (fn () => CalendarFormat.compileCldr "yyyyyyyyyy")
        andalso raisesCalendarError (fn () => CalendarFormat.compileCldr hugePat)
        andalso raisesCalendarError (fn () => CalendarFormat.compileCldr manyTokensCldr)
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime "%")
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime "%Y-%")
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime "%:")
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime "%:x")
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime "%Q")
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime hugePat)
        andalso raisesCalendarError (fn () => CalendarFormat.compileStrftime manyTokensStrf));
      check ("fractional-second and huge-input bombs rejected cleanly",
        raisesCalendarError (fn () => CalendarFormat.fromIsoTime DateTime.RejectLeapSecond fracBomb)
        andalso raisesCalendarError (fn () => CalendarFormat.fromIsoTime DateTime.RejectLeapSecond hugeFracBomb)
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = iers} hugeRfc3339)
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc9557 {
          cache = tzCache, leapMode = DateTime.RejectLeapSecond, leapTable = iers,
          offsetConflict = TimeZone.OffsetReject, disambiguation = TimeZone.DisambiguateCompatible
        } manyAnnotations)
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc9557 {
          cache = tzCache, leapMode = DateTime.RejectLeapSecond, leapTable = iers,
          offsetConflict = TimeZone.OffsetReject, disambiguation = TimeZone.DisambiguateCompatible
        } longAnnotationVal)
        andalso raisesTimeZoneError (fn () => CalendarFormat.fromRfc9557 {
          cache = tzCache, leapMode = DateTime.RejectLeapSecond, leapTable = iers,
          offsetConflict = TimeZone.OffsetReject, disambiguation = TimeZone.DisambiguateCompatible
        } "2026-12-08T09:30:00+01:00[../../etc/passwd]")
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc9557 {
          cache = tzCache, leapMode = DateTime.RejectLeapSecond, leapTable = iers,
          offsetConflict = TimeZone.OffsetReject, disambiguation = TimeZone.DisambiguateCompatible
        } "2026-12-08T09:30:00+01:00[UTC][BADKEY=val]")
        andalso raisesCalendarError (fn () => CalendarFormat.fromRfc9557 {
          cache = tzCache, leapMode = DateTime.RejectLeapSecond, leapTable = iers,
          offsetConflict = TimeZone.OffsetReject, disambiguation = TimeZone.DisambiguateCompatible
        } "2026-12-08T09:30:00+01:00[UTC][]"));
      check ("strict parser rejects inconsistent fields, missing fields, and trailing garbage",
        raisesCalendarError (fn () =>
          CalendarFormat.parseCivilDate (loc, CalendarFormat.compileCldr "yyyy-MM-dd (EEE)") "2026-12-08 (Mon)")
        andalso raisesCalendarError (fn () =>
          CalendarFormat.parseCivilDate (loc, CalendarFormat.compileCldr "yyyy-MM-dd QQQ") "2026-12-08 Q1")
        andalso raisesCalendarError (fn () =>
          CalendarFormat.parseCivilDate (loc, CalendarFormat.compileCldr "yyyy-MM-dd yyyy") "2026-12-08 2025")
        andalso raisesCalendarError (fn () =>
          CalendarFormat.parseCivilDate (loc, CalendarFormat.compileCldr "yyyy-MM-dd") "2026-12-08 trailing")
        andalso raisesCalendarError (fn () =>
          CalendarFormat.parseTimeOfDay (loc, CalendarFormat.compileCldr "HH:mm a", DateTime.RejectLeapSecond) "13:00 AM")
        andalso raisesCalendarError (fn () =>
          CalendarFormat.parseTimeOfDay (loc, CalendarFormat.compileCldr "yyyy-MM-dd", DateTime.RejectLeapSecond) "2026-12-08")
        andalso raisesCalendarError (fn () =>
          CalendarFormat.parseZoned {
            locale = loc, pattern = CalendarFormat.compileCldr "yyyy-MM-dd HH:mm:ss",
            cache = tzCache, leapMode = DateTime.RejectLeapSecond, leapTable = iers,
            disambiguation = TimeZone.DisambiguateCompatible
          } "2026-12-08 09:30:00"));
      let
        val bombPat = CalendarFormat.compileCldr "VV-VV-VV-VV-VV-VV-VV-VV-VV-VV-VV-VV"
        val bombText = "a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a!"
        val adjPat = CalendarFormat.compileCldr "VVyyyy-MM-dd HH:mm:ss"
        val parsedAdj = CalendarFormat.parseZoned {
          locale = loc, pattern = adjPat, cache = tzCache,
          leapMode = DateTime.RejectLeapSecond, leapTable = iers,
          disambiguation = TimeZone.DisambiguateCompatible
        } "UTC2026-12-08 09:30:00"
      in
        check ("ZoneId backtracking bomb halts at step budget and VVyyyy adjacent token parses cleanly",
          raisesCalendarError (fn () =>
            CalendarFormat.parseZoned {
              locale = loc, pattern = bombPat, cache = tzCache,
              leapMode = DateTime.RejectLeapSecond, leapTable = iers,
              disambiguation = TimeZone.DisambiguateCompatible
            } bombText)
          andalso TimeZone.name (#zone parsedAdj) = "UTC"
          andalso #instant parsedAdj = utcInst (2026, 12, 8, 9, 30, 0, 0))
      end
    end

  (* 8. RFC 9110 §5.6.7 HTTP-date formatting and parsing (IMF-fixdate, RFC 850, asctime) *)
  fun httpDateTests () =
    let
      val inst = utcInst (1994, 11, 6, 8, 49, 37, 0)
      val formatted = CalendarFormat.toHttpDate inst
      val p1 = CalendarFormat.fromHttpDate "Sun, 06 Nov 1994 08:49:37 GMT"
      val p2 = CalendarFormat.fromHttpDate "Sunday, 06-Nov-94 08:49:37 GMT"
      val p3 = CalendarFormat.fromHttpDate "Sun Nov  6 08:49:37 1994"
      val bad1 = CalendarFormat.fromHttpDate "Sun, 06 Nov 1994 08:49:37 UTC"
      val bad2 = CalendarFormat.fromHttpDate "not-a-date"
      val hugeHttp = CharVector.tabulate (5000, fn _ => #" ") ^ "Sun, 06 Nov 1994 08:49:37 GMT"
      val y0Inst = utcInst (0, 1, 1, 0, 0, 0, 0)
      val y9999Inst = utcInst (9999, 12, 31, 23, 59, 59, 0)
      val yNegInst = utcInst (~1, 12, 31, 23, 59, 59, 0)
      val y10000Inst = utcInst (10000, 1, 1, 0, 0, 0, 0)
    in
      check ("RFC 9110 IMF-fixdate format", formatted = "Sun, 06 Nov 1994 08:49:37 GMT");
      check ("RFC 9110 fromHttpDate parses IMF-fixdate, RFC 850, and asctime",
             p1 = SOME inst andalso p2 = SOME inst andalso p3 = SOME inst);
      check ("RFC 9110 fromHttpDate rejects non-GMT, malformed, and oversized headers",
             bad1 = NONE andalso bad2 = NONE andalso CalendarFormat.fromHttpDate hugeHttp = NONE);
      check ("RFC 9110 toHttpDate accepts 0000..9999 and rejects out-of-range years",
             CalendarFormat.fromHttpDate (CalendarFormat.toHttpDate y0Inst) = SOME y0Inst
             andalso CalendarFormat.fromHttpDate (CalendarFormat.toHttpDate y9999Inst) = SOME y9999Inst
             andalso raisesCalendarError (fn () => CalendarFormat.toHttpDate yNegInst)
             andalso raisesCalendarError (fn () => CalendarFormat.toHttpDate y10000Inst))
    end

  val tests =
    Test.describe "calendar/recurrence_format"
      [Test.it "locale-tables" localeTablesTests,
       Test.it "cldr-and-strftime-roundtrips" cldrAndStrftimeTests,
       Test.it "multi-calendar-and-buckets" multiCalendarAndBucketTests,
       Test.it "iso8601-codecs-and-examples" iso8601CodecTests,
       Test.it "rfc3339-and-rfc9557-ixdtf" rfc3339And9557Tests,
       Test.it "http-date-rfc9110" httpDateTests,
       Test.it "leap-second-modes" leapSecondModeTests,
       Test.it "security-and-strictness" securityAndStrictnessTests]
end

structure CalendarFormatTestsMain =
  Main (struct val name = "calendar/recurrence_format" val tests = CalendarFormatTests.tests end)
val () = CalendarFormatTestsMain.main ()
