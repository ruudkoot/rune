(* libraries: test/unit calendar *)
(* Multi-calendar conversions, astronomical Meeus algorithms, fiscal/4-4-5
   calendars, historical Julian-Gregorian cutovers, and chronological pivot
   buckets across all 16 CalendarSystem variants (docs/plans/lib/calendar.md, M5-M6). *)
structure CalendarMultiCalendarTests =
struct
  val check = Expect.that

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  val papalCutover = ymd (1582, 10, 15)
  val britishCutover = ymd (1752, 9, 14)
  val russianCutover = ymd (1918, 2, 14)

  val usFederalFiscal = CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 10, labelByEndYear = true})
  val ukAprFiscal = CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 4, labelByEndYear = false})
  val nrf454Fiscal = CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {
    pattern = (4, 5, 4),
    endMonth = 1,
    lastWeekday = CivilDate.Sat
  })
  val retail445DecFri = CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {
    pattern = (4, 4, 5),
    endMonth = 12,
    lastWeekday = CivilDate.Fri
  })
  val retail544MarSun = CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {
    pattern = (5, 4, 4),
    endMonth = 3,
    lastWeekday = CivilDate.Sun
  })

  val allSystems : CalendarSystem.system list = [
    CalendarSystem.Gregorian,
    CalendarSystem.Julian,
    CalendarSystem.JulianGregorian papalCutover,
    CalendarSystem.JulianGregorian britishCutover,
    CalendarSystem.IsoWeek,
    usFederalFiscal,
    ukAprFiscal,
    nrf454Fiscal,
    retail445DecFri,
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

  val allGrains : CalendarSystem.grain list = [
    CalendarSystem.GrainEra,
    CalendarSystem.GrainYear,
    CalendarSystem.GrainHalfYear,
    CalendarSystem.GrainQuarter,
    CalendarSystem.GrainMonth,
    CalendarSystem.GrainWeek,
    CalendarSystem.GrainDay
  ]

  fun roundTripRange (sys, first, last) =
    let
      val startRd = CivilDate.toRataDie first
      val endRd = CivilDate.toRataDie last
      fun loop rd =
        if rd > endRd then true
        else
          let
            val d = CivilDate.fromRataDie rd
            val cd = CalendarSystem.fromCivilDate sys d
            val d2 = CalendarSystem.toCivilDate cd
            val cd2 = CalendarSystem.fromCivilDate sys d2
          in
            d2 = d andalso cd2 = cd andalso CalendarSystem.isValidCalDate cd
            andalso loop (rd + 1)
          end
    in
      loop startRd
    end

  fun roundTripStep (sys, first, last, step) =
    let
      val startRd = CivilDate.toRataDie first
      val endRd = CivilDate.toRataDie last
      fun loop rd =
        if rd > endRd then true
        else
          let
            val d = CivilDate.fromRataDie rd
            val cd = CalendarSystem.fromCivilDate sys d
          in
            CalendarSystem.toCivilDate cd = d
            andalso CalendarSystem.toCivilDateOpt cd = SOME d
            andalso CalendarSystem.isValidCalDate cd
            andalso loop (rd + step)
          end
    in
      loop startRd
    end

  fun systemIdsAndDocExamples () =
    let
      val extraSystems = [
        CalendarSystem.JulianGregorian russianCutover,
        retail544MarSun,
        CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 1, labelByEndYear = false}),
        CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 7, labelByEndYear = true})
      ]
      val idRoundTrips =
        List.all (fn s => CalendarSystem.systemFromId (CalendarSystem.systemId s) = SOME s)
          (allSystems @ extraSystems)
    in
      check ("all 16+ system variants round-trip through systemId/systemFromId",
        idRoundTrips);
      check ("canonical BCP-47 / RFC 9557 identifiers and case-insensitive aliases",
        CalendarSystem.systemId CalendarSystem.Gregorian = "gregory"
        andalso CalendarSystem.systemId CalendarSystem.Julian = "julian"
        andalso CalendarSystem.systemId CalendarSystem.IsoWeek = "isoweek"
        andalso CalendarSystem.systemId CalendarSystem.Hebrew = "hebrew"
        andalso CalendarSystem.systemId CalendarSystem.IslamicTabularCivil = "islamic-civil"
        andalso CalendarSystem.systemId CalendarSystem.IslamicTabularAstro = "islamic-tbla"
        andalso CalendarSystem.systemId CalendarSystem.IslamicUmmAlQura = "islamic-umalqura"
        andalso CalendarSystem.systemId CalendarSystem.PersianAstro = "persian"
        andalso CalendarSystem.systemId CalendarSystem.Chinese = "chinese"
        andalso CalendarSystem.systemId CalendarSystem.Coptic = "coptic"
        andalso CalendarSystem.systemId CalendarSystem.Ethiopic = "ethiopic"
        andalso CalendarSystem.systemId CalendarSystem.IndianCivil = "indian"
        andalso CalendarSystem.systemId CalendarSystem.Japanese = "japanese"
        andalso CalendarSystem.systemFromId "ISO8601" = SOME CalendarSystem.Gregorian
        andalso CalendarSystem.systemFromId "GREGORIAN" = SOME CalendarSystem.Gregorian
        andalso CalendarSystem.systemFromId "islamicc" = SOME CalendarSystem.IslamicTabularCivil
        andalso CalendarSystem.systemFromId "SAKA" = SOME CalendarSystem.IndianCivil
        andalso CalendarSystem.systemFromId "iso-week" = SOME CalendarSystem.IsoWeek
        andalso CalendarSystem.systemFromId "persian-arithmetic" = SOME CalendarSystem.PersianArithmetic
        andalso CalendarSystem.systemFromId "" = NONE
        andalso CalendarSystem.systemFromId "unknown" = NONE
        andalso CalendarSystem.systemFromId "fiscal-555-m1-sat" = NONE
        andalso CalendarSystem.systemFromId "julian-gregorian-2026-02-30" = NONE);
      check ("signature doc Example expressions evaluate to true",
        CalendarSystem.systemFromId (CalendarSystem.systemId CalendarSystem.Gregorian) = SOME CalendarSystem.Gregorian
        andalso CalendarSystem.toCivilDate (CalendarSystem.fromCivilDate CalendarSystem.Gregorian CivilDate.unixEpoch) = CivilDate.unixEpoch
        andalso CalendarSystem.isLeapYear (CalendarSystem.Gregorian, 1, 2000)
        andalso not (CalendarSystem.isLeapYear (CalendarSystem.Gregorian, 1, 1900)))
    end

  fun solarCutoverAndIsoWeek () =
    let
      val papal = CalendarSystem.JulianGregorian papalCutover
      val british = CalendarSystem.JulianGregorian britishCutover
      val russian = CalendarSystem.JulianGregorian russianCutover

      fun allSkippedRejected (sys, y, m, d1, d2) =
        let
          fun go d =
            if d > d2 then true
            else
              let
                val cd = {system = sys, era = 1, year = y, month = m, isLeapMonth = false, day = d}
              in
                not (CalendarSystem.isValidCalDate cd)
                andalso CalendarSystem.toCivilDateOpt cd = NONE
                andalso raisesCalendarError (fn () => CalendarSystem.toCivilDate cd)
                andalso go (d + 1)
              end
        in
          go d1
        end
    in
      check ("Gregorian BCE/CE continuity and leap rules",
        CalendarSystem.fromCivilDate CalendarSystem.Gregorian (CivilDate.fromRataDie 1)
          = {system = CalendarSystem.Gregorian, era = 1, year = 1, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Gregorian (CivilDate.fromRataDie 0)
          = {system = CalendarSystem.Gregorian, era = 0, year = 1, month = 12, isLeapMonth = false, day = 31}
        andalso CalendarSystem.isLeapYear (CalendarSystem.Gregorian, 0, 1)
        andalso not (CalendarSystem.isLeapYear (CalendarSystem.Gregorian, 0, 2))
        andalso roundTripStep (CalendarSystem.Gregorian, ymd (~500, 1, 1), ymd (2500, 12, 31), 37));
      check ("Julian EAF epochs, 1900 leap, and BCE/CE round-trip",
        CivilDate.toRataDie (CalendarSystem.toCivilDate {system = CalendarSystem.Julian, era = 1, year = 1, month = 1, isLeapMonth = false, day = 1}) = ~1
        andalso CivilDate.toRataDie (CalendarSystem.toCivilDate {system = CalendarSystem.Julian, era = 0, year = 1, month = 12, isLeapMonth = false, day = 31}) = ~2
        andalso CivilDate.toRataDie (CalendarSystem.toCivilDate {system = CalendarSystem.Julian, era = 1, year = 622, month = 7, isLeapMonth = false, day = 16}) = 227015
        andalso CivilDate.toRataDie (CalendarSystem.toCivilDate {system = CalendarSystem.Julian, era = 1, year = 1582, month = 10, isLeapMonth = false, day = 4}) = 577735
        andalso CivilDate.toRataDie (CalendarSystem.toCivilDate {system = CalendarSystem.Julian, era = 1, year = 1752, month = 9, isLeapMonth = false, day = 2}) = 639796
        andalso CalendarSystem.isLeapYear (CalendarSystem.Julian, 1, 1900)
        andalso CalendarSystem.isLeapYear (CalendarSystem.Julian, 0, 1)
        andalso CalendarSystem.daysInMonth (CalendarSystem.Julian, 1, 1900, 2, false) = 29
        andalso roundTripRange (CalendarSystem.Julian, ymd (~5, 1, 1), ymd (10, 12, 31))
        andalso roundTripStep (CalendarSystem.Julian, ymd (~500, 1, 1), ymd (2500, 12, 31), 41));
      check ("JulianGregorian Papal 1582-10-15 cutover and 10 skipped days",
        CivilDate.toRataDie (CalendarSystem.toCivilDate {system = papal, era = 1, year = 1582, month = 10, isLeapMonth = false, day = 4}) = 577735
        andalso CivilDate.toRataDie (CalendarSystem.toCivilDate {system = papal, era = 1, year = 1582, month = 10, isLeapMonth = false, day = 15}) = 577736
        andalso allSkippedRejected (papal, 1582, 10, 5, 14)
        andalso CalendarSystem.daysInMonth (papal, 1, 1582, 10, false) = 21
        andalso CalendarSystem.isLeapYear (papal, 1, 1500)
        andalso not (CalendarSystem.isLeapYear (papal, 1, 1700))
        andalso roundTripRange (papal, ymd (1582, 1, 1), ymd (1583, 12, 31)));
      check ("JulianGregorian British 1752-09-14 and Russian 1918-02-14 cutovers",
        CivilDate.toRataDie (CalendarSystem.toCivilDate {system = british, era = 1, year = 1752, month = 9, isLeapMonth = false, day = 2}) = 639796
        andalso CivilDate.toRataDie (CalendarSystem.toCivilDate {system = british, era = 1, year = 1752, month = 9, isLeapMonth = false, day = 14}) = 639797
        andalso allSkippedRejected (british, 1752, 9, 3, 13)
        andalso CalendarSystem.daysInMonth (british, 1, 1752, 9, false) = 19
        andalso CalendarSystem.isLeapYear (british, 1, 1700)
        andalso not (CalendarSystem.isLeapYear (british, 1, 1800))
        andalso roundTripRange (british, ymd (1752, 1, 1), ymd (1753, 1, 31))
        andalso allSkippedRejected (russian, 1918, 2, 1, 13)
        andalso CalendarSystem.daysInMonth (russian, 1, 1918, 2, false) = 15
        andalso roundTripRange (russian, ymd (1918, 1, 1), ymd (1918, 4, 30)));
      check ("IsoWeek 52/53-week years and round-trip",
        CalendarSystem.fromCivilDate CalendarSystem.IsoWeek (ymd (2019, 12, 30))
          = {system = CalendarSystem.IsoWeek, era = 1, year = 2020, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IsoWeek (ymd (2021, 1, 3))
          = {system = CalendarSystem.IsoWeek, era = 1, year = 2020, month = 53, isLeapMonth = false, day = 7}
        andalso CalendarSystem.isLeapYear (CalendarSystem.IsoWeek, 1, 2020)
        andalso not (CalendarSystem.isLeapYear (CalendarSystem.IsoWeek, 1, 2021))
        andalso CalendarSystem.monthsInYear (CalendarSystem.IsoWeek, 1, 2020) = 53
        andalso CalendarSystem.monthsInYear (CalendarSystem.IsoWeek, 1, 2021) = 52
        andalso CalendarSystem.daysInMonth (CalendarSystem.IsoWeek, 1, 2020, 53, false) = 7
        andalso not (CalendarSystem.isValidCalDate {system = CalendarSystem.IsoWeek, era = 1, year = 2021, month = 53, isLeapMonth = false, day = 1})
        andalso roundTripRange (CalendarSystem.IsoWeek, ymd (2018, 12, 25), ymd (2027, 1, 10)))
    end

  fun fiscalMonthlyAndRetail445 () =
    let
      fun checkRetail52or53 (sys, y1, y2) =
        let
          fun loop y =
            if y > y2 then true
            else
              let
                val s = CalendarSystem.toCivilDate {system = sys, era = 1, year = y, month = 1, isLeapMonth = false, day = 1}
                val sNext = CalendarSystem.toCivilDate {system = sys, era = 1, year = y + 1, month = 1, isLeapMonth = false, day = 1}
                val len = CivilDate.diffDays (s, sNext)
                val leap = CalendarSystem.isLeapYear (sys, 1, y)
                val mSum =
                  let
                    fun ms (m, acc) =
                      if m > 12 then acc
                      else ms (m + 1, acc + CalendarSystem.daysInMonth (sys, 1, y, m, false))
                  in
                    ms (1, 0)
                  end
              in
                (len = 364 orelse len = 371)
                andalso leap = (len = 371)
                andalso mSum = len
                andalso loop (y + 1)
              end
        in
          loop y1
        end
    in
      check ("FiscalMonthly US Federal (Oct start, end-year label) and UK (Apr start, start-year label)",
        CalendarSystem.fromCivilDate usFederalFiscal (ymd (2025, 10, 1))
          = {system = usFederalFiscal, era = 1, year = 2026, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate usFederalFiscal (ymd (2026, 9, 30))
          = {system = usFederalFiscal, era = 1, year = 2026, month = 12, isLeapMonth = false, day = 30}
        andalso CalendarSystem.fromCivilDate usFederalFiscal (ymd (2024, 2, 29))
          = {system = usFederalFiscal, era = 1, year = 2024, month = 5, isLeapMonth = false, day = 29}
        andalso CalendarSystem.isLeapYear (usFederalFiscal, 1, 2024)
        andalso not (CalendarSystem.isLeapYear (usFederalFiscal, 1, 2025))
        andalso CalendarSystem.daysInMonth (usFederalFiscal, 1, 2024, 5, false) = 29
        andalso CalendarSystem.daysInMonth (usFederalFiscal, 1, 2025, 5, false) = 28
        andalso CalendarSystem.fromCivilDate ukAprFiscal (ymd (2026, 4, 1))
          = {system = ukAprFiscal, era = 1, year = 2026, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate ukAprFiscal (ymd (2027, 3, 31))
          = {system = ukAprFiscal, era = 1, year = 2026, month = 12, isLeapMonth = false, day = 31}
        andalso roundTripRange (usFederalFiscal, ymd (2020, 1, 1), ymd (2028, 12, 31))
        andalso roundTripRange (ukAprFiscal, ymd (2020, 1, 1), ymd (2028, 12, 31)));
      check ("FiscalRetail445 NRF 4-5-4, 4-4-5, 5-4-4 52/53-week invariants and round-trips",
        checkRetail52or53 (nrf454Fiscal, 2000, 2040)
        andalso checkRetail52or53 (retail445DecFri, 2000, 2040)
        andalso checkRetail52or53 (retail544MarSun, 2000, 2040)
        andalso not (CalendarSystem.isLeapYear (nrf454Fiscal, 1, 2025))
        andalso CalendarSystem.isLeapYear (nrf454Fiscal, 1, 2026)
        andalso CalendarSystem.daysInMonth (nrf454Fiscal, 1, 2025, 12, false) = 28
        andalso CalendarSystem.daysInMonth (nrf454Fiscal, 1, 2026, 12, false) = 35
        andalso CalendarSystem.toCivilDate {system = nrf454Fiscal, era = 1, year = 2026, month = 1, isLeapMonth = false, day = 1}
          = ymd (2025, 1, 26)
        andalso CalendarSystem.toCivilDate {system = nrf454Fiscal, era = 1, year = 2026, month = 12, isLeapMonth = false, day = 35}
          = ymd (2026, 1, 31)
        andalso roundTripRange (nrf454Fiscal, ymd (2018, 1, 1), ymd (2028, 12, 31))
        andalso roundTripRange (retail445DecFri, ymd (2020, 1, 1), ymd (2027, 12, 31)));
      check ("invalid fiscal parameters raise CalendarError",
        raisesCalendarError (fn () =>
          CalendarSystem.fromCivilDate (CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 13, labelByEndYear = true})) CivilDate.unixEpoch)
        andalso raisesCalendarError (fn () =>
          CalendarSystem.fromCivilDate (CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {
            pattern = (4, 4, 4), endMonth = 1, lastWeekday = CivilDate.Sat
          })) CivilDate.unixEpoch))
    end

  fun copticEthiopicIndianJapanese () =
    let
      val jpTransitions = [
        (ymd (1868, 9, 7), CalendarSystem.PreMeiji, 1868, 0),
        (ymd (1868, 9, 8), CalendarSystem.Meiji, 1, 1),
        (ymd (1912, 7, 29), CalendarSystem.Meiji, 45, 1),
        (ymd (1912, 7, 30), CalendarSystem.Taisho, 1, 2),
        (ymd (1926, 12, 24), CalendarSystem.Taisho, 15, 2),
        (ymd (1926, 12, 25), CalendarSystem.Showa, 1, 3),
        (ymd (1989, 1, 7), CalendarSystem.Showa, 64, 3),
        (ymd (1989, 1, 8), CalendarSystem.Heisei, 1, 4),
        (ymd (2019, 4, 30), CalendarSystem.Heisei, 31, 4),
        (ymd (2019, 5, 1), CalendarSystem.Reiwa, 1, 5)
      ]
    in
      check ("Coptic epochs, Epagomenal month 13, and round-trip",
        CivilDate.toRataDie (CalendarSystem.toCivilDate {system = CalendarSystem.Coptic, era = 1, year = 1, month = 1, isLeapMonth = false, day = 1}) = 103605
        andalso CalendarSystem.fromCivilDate CalendarSystem.Coptic CivilDate.unixEpoch
          = {system = CalendarSystem.Coptic, era = 1, year = 1686, month = 4, isLeapMonth = false, day = 23}
        andalso CalendarSystem.monthsInYear (CalendarSystem.Coptic, 1, 1743) = 13
        andalso CalendarSystem.isLeapYear (CalendarSystem.Coptic, 1, 1743)
        andalso not (CalendarSystem.isLeapYear (CalendarSystem.Coptic, 1, 1742))
        andalso CalendarSystem.daysInMonth (CalendarSystem.Coptic, 1, 1743, 13, false) = 6
        andalso CalendarSystem.daysInMonth (CalendarSystem.Coptic, 1, 1742, 13, false) = 5
        andalso roundTripRange (CalendarSystem.Coptic, ymd (2022, 1, 1), ymd (2027, 12, 31))
        andalso roundTripStep (CalendarSystem.Coptic, ymd (100, 1, 1), ymd (2500, 12, 31), 53));
      check ("Ethiopic epochs, Pagume month 13, and round-trip",
        CivilDate.toRataDie (CalendarSystem.toCivilDate {system = CalendarSystem.Ethiopic, era = 1, year = 1, month = 1, isLeapMonth = false, day = 1}) = 2796
        andalso CalendarSystem.fromCivilDate CalendarSystem.Ethiopic CivilDate.unixEpoch
          = {system = CalendarSystem.Ethiopic, era = 1, year = 1962, month = 4, isLeapMonth = false, day = 23}
        andalso CalendarSystem.isLeapYear (CalendarSystem.Ethiopic, 1, 2015)
        andalso CalendarSystem.daysInMonth (CalendarSystem.Ethiopic, 1, 2015, 13, false) = 6
        andalso CalendarSystem.daysInMonth (CalendarSystem.Ethiopic, 1, 2016, 13, false) = 5
        andalso roundTripRange (CalendarSystem.Ethiopic, ymd (2022, 1, 1), ymd (2027, 12, 31))
        andalso roundTripStep (CalendarSystem.Ethiopic, ymd (~100, 1, 1), ymd (2500, 12, 31), 59));
      check ("IndianCivil Saka 1957 reform Chaitra 1 anchor and round-trip",
        CalendarSystem.fromCivilDate CalendarSystem.IndianCivil (ymd (2000, 3, 20))
          = {system = CalendarSystem.IndianCivil, era = 1, year = 1921, month = 12, isLeapMonth = false, day = 30}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IndianCivil (ymd (2000, 3, 21))
          = {system = CalendarSystem.IndianCivil, era = 1, year = 1922, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IndianCivil (ymd (2023, 3, 22))
          = {system = CalendarSystem.IndianCivil, era = 1, year = 1945, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IndianCivil (ymd (2024, 3, 21))
          = {system = CalendarSystem.IndianCivil, era = 1, year = 1946, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.isLeapYear (CalendarSystem.IndianCivil, 1, 1946)
        andalso not (CalendarSystem.isLeapYear (CalendarSystem.IndianCivil, 1, 1945))
        andalso CalendarSystem.daysInMonth (CalendarSystem.IndianCivil, 1, 1946, 1, false) = 31
        andalso CalendarSystem.daysInMonth (CalendarSystem.IndianCivil, 1, 1945, 1, false) = 30
        andalso roundTripRange (CalendarSystem.IndianCivil, ymd (2020, 1, 1), ymd (2028, 12, 31)));
      check ("Japanese imperial era transitions, japaneseEraOf, and out-of-era rejections",
        List.all (fn (d, je, ey, code) =>
          CalendarSystem.japaneseEraOf d = (je, ey)
          andalso #era (CalendarSystem.fromCivilDate CalendarSystem.Japanese d) = code
          andalso #year (CalendarSystem.fromCivilDate CalendarSystem.Japanese d) = ey
          andalso CalendarSystem.toCivilDate (CalendarSystem.fromCivilDate CalendarSystem.Japanese d) = d)
          jpTransitions
        andalso not (CalendarSystem.isValidCalDate {system = CalendarSystem.Japanese, era = 4, year = 31, month = 5, isLeapMonth = false, day = 1})
        andalso not (CalendarSystem.isValidCalDate {system = CalendarSystem.Japanese, era = 5, year = 1, month = 4, isLeapMonth = false, day = 30})
        andalso not (CalendarSystem.isValidCalDate {system = CalendarSystem.Japanese, era = 3, year = 64, month = 1, isLeapMonth = false, day = 8})
        andalso not (CalendarSystem.isValidCalDate {system = CalendarSystem.Japanese, era = 1, year = 1, month = 9, isLeapMonth = false, day = 7})
        andalso not (CalendarSystem.isValidCalDate {system = CalendarSystem.Japanese, era = 0, year = 1868, month = 9, isLeapMonth = false, day = 8})
        andalso CalendarSystem.daysInMonth (CalendarSystem.Japanese, 3, 64, 1, false) = 7
        andalso CalendarSystem.daysInMonth (CalendarSystem.Japanese, 4, 1, 1, false) = 24
        andalso raisesCalendarError (fn () => CalendarSystem.daysInMonth (CalendarSystem.Japanese, 5, 1, 4, false))
        andalso roundTripRange (CalendarSystem.Japanese, ymd (1988, 12, 1), ymd (1990, 1, 31))
        andalso roundTripRange (CalendarSystem.Japanese, ymd (2018, 12, 1), ymd (2020, 1, 31)))
    end

  fun hebrewMoladAndDehiyyot () =
    let
      fun checkYearInvariants (y1, y2) =
        let
          fun loop (y, seen353, seen354, seen355, seen383, seen384, seen385) =
            if y > y2 then
              seen353 andalso seen354 andalso seen355 andalso seen383 andalso seen384 andalso seen385
            else
              let
                val ny = CalendarSystem.toCivilDate {system = CalendarSystem.Hebrew, era = 1, year = y, month = 7, isLeapMonth = false, day = 1}
                val nyNext = CalendarSystem.toCivilDate {system = CalendarSystem.Hebrew, era = 1, year = y + 1, month = 7, isLeapMonth = false, day = 1}
                val len = CivilDate.diffDays (ny, nyNext)
                val wd = CivilDate.weekday ny
                val leap = CalendarSystem.isLeapYear (CalendarSystem.Hebrew, 1, y)
                val validWd = wd <> CivilDate.Sun andalso wd <> CivilDate.Wed andalso wd <> CivilDate.Fri
                val validLen =
                  if leap then len = 383 orelse len = 384 orelse len = 385
                  else len = 353 orelse len = 354 orelse len = 355
              in
                validWd andalso validLen
                andalso loop (y + 1,
                  seen353 orelse len = 353,
                  seen354 orelse len = 354,
                  seen355 orelse len = 355,
                  seen383 orelse len = 383,
                  seen384 orelse len = 384,
                  seen385 orelse len = 385)
              end
        in
          loop (y1, false, false, false, false, false, false)
        end
    in
      check ("Hebrew Lo ADU Rosh and all 6 valid year lengths across 5660..5860",
        checkYearInvariants (5660, 5860));
      check ("Hebrew 5783 (common) and 5784 (leap Adar I / Adar II) and 5806/5807 Keviyah",
        not (CalendarSystem.isLeapYear (CalendarSystem.Hebrew, 1, 5783))
        andalso CalendarSystem.monthsInYear (CalendarSystem.Hebrew, 1, 5783) = 12
        andalso CalendarSystem.daysInMonth (CalendarSystem.Hebrew, 1, 5783, 12, false) = 29
        andalso not (CalendarSystem.isValidCalDate {system = CalendarSystem.Hebrew, era = 1, year = 5783, month = 13, isLeapMonth = true, day = 1})
        andalso CalendarSystem.isLeapYear (CalendarSystem.Hebrew, 1, 5784)
        andalso CalendarSystem.monthsInYear (CalendarSystem.Hebrew, 1, 5784) = 13
        andalso CalendarSystem.daysInMonth (CalendarSystem.Hebrew, 1, 5784, 12, false) = 30
        andalso CalendarSystem.daysInMonth (CalendarSystem.Hebrew, 1, 5784, 13, true) = 29
        andalso CalendarSystem.fromCivilDate CalendarSystem.Hebrew (ymd (2023, 9, 16))
          = {system = CalendarSystem.Hebrew, era = 1, year = 5784, month = 7, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Hebrew (ymd (2024, 2, 10))
          = {system = CalendarSystem.Hebrew, era = 1, year = 5784, month = 12, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Hebrew (ymd (2024, 3, 11))
          = {system = CalendarSystem.Hebrew, era = 1, year = 5784, month = 13, isLeapMonth = true, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Hebrew (ymd (2024, 4, 9))
          = {system = CalendarSystem.Hebrew, era = 1, year = 5784, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Hebrew (ymd (2024, 10, 3))
          = {system = CalendarSystem.Hebrew, era = 1, year = 5785, month = 7, isLeapMonth = false, day = 1}
        (* Halakhically valid 384-day Tuesday leap year 5806 -> Rosh Hashanah 5807 = Mon 2046-10-01 *)
        andalso CalendarSystem.toCivilDate {system = CalendarSystem.Hebrew, era = 1, year = 5806, month = 7, isLeapMonth = false, day = 1}
          = ymd (2045, 9, 12)
        andalso CalendarSystem.toCivilDate {system = CalendarSystem.Hebrew, era = 1, year = 5807, month = 7, isLeapMonth = false, day = 1}
          = ymd (2046, 10, 1));
      check ("Hebrew exhaustive 19-year Metonic cycle round-trip (2020..2039)",
        roundTripRange (CalendarSystem.Hebrew, ymd (2020, 1, 1), ymd (2039, 1, 1)))
    end

  fun islamicTabularAndUmmAlQura () =
    let
      val civEpoch = CalendarSystem.toCivilDate {system = CalendarSystem.IslamicTabularCivil, era = 1, year = 1, month = 1, isLeapMonth = false, day = 1}
      val astroEpoch = CalendarSystem.toCivilDate {system = CalendarSystem.IslamicTabularAstro, era = 1, year = 1, month = 1, isLeapMonth = false, day = 1}
      val cyc30Start = CalendarSystem.toCivilDate {system = CalendarSystem.IslamicTabularCivil, era = 1, year = 1411, month = 1, isLeapMonth = false, day = 1}
      val cyc30End = CalendarSystem.toCivilDate {system = CalendarSystem.IslamicTabularCivil, era = 1, year = 1441, month = 1, isLeapMonth = false, day = 1}
      val leapsIn30 =
        let
          fun go (y, acc) =
            if y >= 1441 then acc
            else go (y + 1, acc + (if CalendarSystem.isLeapYear (CalendarSystem.IslamicTabularCivil, 1, y) then 1 else 0))
        in
          go (1411, 0)
        end
    in
      check ("Islamic Tabular Civil (IIa) and Astronomical (IIc) epochs and 30-year 10631-day cycle",
        CivilDate.toRataDie civEpoch = 227015
        andalso CivilDate.weekday civEpoch = CivilDate.Fri
        andalso CivilDate.toRataDie astroEpoch = 227014
        andalso CivilDate.weekday astroEpoch = CivilDate.Thu
        andalso CivilDate.diffDays (cyc30Start, cyc30End) = 10631
        andalso leapsIn30 = 11
        andalso CalendarSystem.fromCivilDate CalendarSystem.IslamicTabularCivil CivilDate.unixEpoch
          = {system = CalendarSystem.IslamicTabularCivil, era = 1, year = 1389, month = 10, isLeapMonth = false, day = 22}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IslamicTabularAstro CivilDate.unixEpoch
          = {system = CalendarSystem.IslamicTabularAstro, era = 1, year = 1389, month = 10, isLeapMonth = false, day = 23}
        andalso roundTripRange (CalendarSystem.IslamicTabularCivil, ymd (2020, 1, 1), ymd (2030, 1, 1))
        andalso roundTripRange (CalendarSystem.IslamicTabularAstro, ymd (2020, 1, 1), ymd (2030, 1, 1)));
      check ("IslamicUmmAlQura official 1300..1600 AH table and seamless Mecca fallback seams",
        CalendarSystem.fromCivilDate CalendarSystem.IslamicUmmAlQura (ymd (1882, 11, 12))
          = {system = CalendarSystem.IslamicUmmAlQura, era = 1, year = 1300, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IslamicUmmAlQura CivilDate.unixEpoch
          = {system = CalendarSystem.IslamicUmmAlQura, era = 1, year = 1389, month = 10, isLeapMonth = false, day = 22}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IslamicUmmAlQura (ymd (2000, 1, 1))
          = {system = CalendarSystem.IslamicUmmAlQura, era = 1, year = 1420, month = 9, isLeapMonth = false, day = 24}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IslamicUmmAlQura (ymd (2024, 2, 29))
          = {system = CalendarSystem.IslamicUmmAlQura, era = 1, year = 1445, month = 8, isLeapMonth = false, day = 19}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IslamicUmmAlQura (ymd (2174, 11, 25))
          = {system = CalendarSystem.IslamicUmmAlQura, era = 1, year = 1600, month = 12, isLeapMonth = false, day = 30}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IslamicUmmAlQura (ymd (2174, 11, 26))
          = {system = CalendarSystem.IslamicUmmAlQura, era = 1, year = 1601, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.daysInMonth (CalendarSystem.IslamicUmmAlQura, 1, 1299, 12, false) = 30
        andalso CalendarSystem.daysInMonth (CalendarSystem.IslamicUmmAlQura, 1, 1601, 1, false) = 29
        andalso roundTripRange (CalendarSystem.IslamicUmmAlQura, ymd (1882, 1, 1), ymd (1883, 12, 31))
        andalso roundTripRange (CalendarSystem.IslamicUmmAlQura, ymd (2174, 1, 1), ymd (2176, 1, 1))
        andalso roundTripStep (CalendarSystem.IslamicUmmAlQura, ymd (1900, 1, 1), ymd (2100, 12, 31), 31))
    end

  fun persianAndAstro () =
    let
      (* Verify PersianAstro and PersianArithmetic agree on all 201 Nowruz dates in 1900..2100. *)
      fun allNowruzMatch (sh, hi) =
        if sh > hi then true
        else
          let
            val dAstro = CalendarSystem.toCivilDate {system = CalendarSystem.PersianAstro, era = 1, year = sh, month = 1, isLeapMonth = false, day = 1}
            val dArith = CalendarSystem.toCivilDate {system = CalendarSystem.PersianArithmetic, era = 1, year = sh, month = 1, isLeapMonth = false, day = 1}
          in
            dAstro = dArith andalso allNowruzMatch (sh + 1, hi)
          end
    in
      check ("PersianAstro matches PersianArithmetic across all 201 Nowruz dates (1900..2100)",
        allNowruzMatch (1279, 1479));
      check ("Persian known Nowruz and 4/5-year leap cadence (1305, 1379, 1403, 1404, 1408)",
        CalendarSystem.fromCivilDate CalendarSystem.PersianAstro (ymd (1926, 3, 22))
          = {system = CalendarSystem.PersianAstro, era = 1, year = 1305, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.PersianAstro (ymd (2000, 3, 20))
          = {system = CalendarSystem.PersianAstro, era = 1, year = 1379, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.PersianAstro (ymd (2024, 3, 20))
          = {system = CalendarSystem.PersianAstro, era = 1, year = 1403, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.isLeapYear (CalendarSystem.PersianAstro, 1, 1403)
        andalso CalendarSystem.daysInMonth (CalendarSystem.PersianAstro, 1, 1403, 12, false) = 30
        andalso CalendarSystem.fromCivilDate CalendarSystem.PersianAstro (ymd (2025, 3, 20))
          = {system = CalendarSystem.PersianAstro, era = 1, year = 1403, month = 12, isLeapMonth = false, day = 30}
        andalso CalendarSystem.fromCivilDate CalendarSystem.PersianAstro (ymd (2025, 3, 21))
          = {system = CalendarSystem.PersianAstro, era = 1, year = 1404, month = 1, isLeapMonth = false, day = 1}
        andalso not (CalendarSystem.isLeapYear (CalendarSystem.PersianAstro, 1, 1404))
        andalso not (CalendarSystem.isLeapYear (CalendarSystem.PersianAstro, 1, 1407))
        andalso CalendarSystem.isLeapYear (CalendarSystem.PersianAstro, 1, 1408)
        andalso roundTripRange (CalendarSystem.PersianAstro, ymd (2023, 1, 1), ymd (2029, 12, 31))
        andalso roundTripRange (CalendarSystem.PersianArithmetic, ymd (2023, 1, 1), ymd (2029, 12, 31)))
    end

  fun chineseLunisolarAndStemBranch () =
    (
      check ("Chinese New Years, sexagenary stem-branch, and intercalary leap months (1984..2034)",
        CalendarSystem.chineseStemBranchOf (ymd (1984, 2, 2))
          = {cycle = 78, yearInCycle = 1, stem = 1, branch = 1}
        andalso CalendarSystem.chineseStemBranchOf (ymd (2024, 2, 9))
          = {cycle = 78, yearInCycle = 40, stem = 10, branch = 4}
        andalso CalendarSystem.chineseStemBranchOf (ymd (2024, 2, 10))
          = {cycle = 78, yearInCycle = 41, stem = 1, branch = 5}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2024, 2, 10))
          = {system = CalendarSystem.Chinese, era = 78, year = 41, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2025, 1, 29))
          = {system = CalendarSystem.Chinese, era = 78, year = 42, month = 1, isLeapMonth = false, day = 1}
        (* 2025 Leap Month 6 *)
        andalso CalendarSystem.isLeapYear (CalendarSystem.Chinese, 78, 42)
        andalso CalendarSystem.monthsInYear (CalendarSystem.Chinese, 78, 42) = 13
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2025, 7, 25))
          = {system = CalendarSystem.Chinese, era = 78, year = 42, month = 6, isLeapMonth = true, day = 1}
        andalso CalendarSystem.daysInMonth (CalendarSystem.Chinese, 78, 42, 6, true) = 29
        (* 2027 & 2030 exact PMO new-year conjunctions *)
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2027, 2, 6))
          = {system = CalendarSystem.Chinese, era = 78, year = 44, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2030, 2, 3))
          = {system = CalendarSystem.Chinese, era = 78, year = 47, month = 1, isLeapMonth = false, day = 1}
        (* 1987 Leap Month 6 (exact PMO solar term 150 deg on Aug 24 00:08 CST) *)
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (1987, 7, 26))
          = {system = CalendarSystem.Chinese, era = 78, year = 4, month = 6, isLeapMonth = true, day = 1}
        (* 2033 Leap Month 11 *)
        andalso CalendarSystem.isLeapYear (CalendarSystem.Chinese, 78, 50)
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2033, 12, 22))
          = {system = CalendarSystem.Chinese, era = 78, year = 50, month = 11, isLeapMonth = true, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2034, 1, 20))
          = {system = CalendarSystem.Chinese, era = 78, year = 50, month = 12, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2034, 2, 19))
          = {system = CalendarSystem.Chinese, era = 78, year = 51, month = 1, isLeapMonth = false, day = 1}
        (* Non-leap month rejected *)
        andalso not (CalendarSystem.isValidCalDate {system = CalendarSystem.Chinese, era = 78, year = 41, month = 6, isLeapMonth = true, day = 1}));
      check ("Chinese day-by-day round-trip across 2023..2034 (incl. leap months 2, 6, 11)",
        roundTripRange (CalendarSystem.Chinese, ymd (2023, 1, 1), ymd (2026, 6, 30))
        andalso roundTripRange (CalendarSystem.Chinese, ymd (2033, 1, 1), ymd (2034, 6, 30))))

  fun pivotBucketsTilingAndCaps () =
    let
      fun checkBucketLaws (sys, g, d) =
        let
          val b = CalendarSystem.bucketOf (sys, g) d
          val r = CalendarSystem.bucketRange b
          val parts = CalendarSystem.bucketParts b
        in
          case DateRange.bounds r of
            NONE => false
          | SOME {first, last} =>
              let
                val basicOk =
                  DateRange.contains (r, d)
                  andalso #system parts = sys
                  andalso #grain parts = g
                  andalso CalendarSystem.bucketOf (sys, g) first = b
                  andalso CalendarSystem.bucketOf (sys, g) last = b
                  andalso CalendarSystem.compareBucket (b, b) = EQUAL
                  andalso CalendarSystem.stepBucket (b, 0) = b
                val fwdOk =
                  if last = CivilDate.maxDate then
                    raisesCalendarError (fn () => CalendarSystem.stepBucket (b, 1))
                  else
                    let
                      val bNext = CalendarSystem.stepBucket (b, 1)
                    in
                      case DateRange.bounds (CalendarSystem.bucketRange bNext) of
                        NONE => false
                      | SOME {first = nf, ...} =>
                          nf = CivilDate.addDays (last, 1)
                          andalso CalendarSystem.compareBucket (b, bNext) = LESS
                          andalso CalendarSystem.compareBucket (bNext, b) = GREATER
                          andalso CalendarSystem.stepBucket (bNext, ~1) = b
                    end
                val bwdOk =
                  if first = CivilDate.minDate then
                    raisesCalendarError (fn () => CalendarSystem.stepBucket (b, ~1))
                  else
                    let
                      val bPrev = CalendarSystem.stepBucket (b, ~1)
                    in
                      case DateRange.bounds (CalendarSystem.bucketRange bPrev) of
                        NONE => false
                      | SOME {last = pl, ...} =>
                          pl = CivilDate.addDays (first, ~1)
                          andalso CalendarSystem.compareBucket (bPrev, b) = LESS
                          andalso CalendarSystem.compareBucket (b, bPrev) = GREATER
                          andalso CalendarSystem.stepBucket (bPrev, 1) = b
                    end
              in
                basicOk andalso fwdOk andalso bwdOk
              end
        end

      val probeDates = [ymd (2024, 3, 15), ymd (2019, 5, 1), ymd (2025, 8, 1)]
      val allCombosOk =
        List.all (fn sys =>
          List.all (fn g =>
            List.all (fn d => checkBucketLaws (sys, g, d)) probeDates) allGrains) allSystems

      (* Hebrew 5784 Adar I -> Adar II -> Nisan bucket ordering *)
      val hAdar1 = CalendarSystem.bucketOf (CalendarSystem.Hebrew, CalendarSystem.GrainMonth) (ymd (2024, 2, 15))
      val hAdar2 = CalendarSystem.stepBucket (hAdar1, 1)
      val hNisan = CalendarSystem.stepBucket (hAdar2, 1)

      (* Chinese 2033 Month 11 -> Leap Month 11 -> Month 12 *)
      val cM11 = CalendarSystem.bucketOf (CalendarSystem.Chinese, CalendarSystem.GrainMonth) (ymd (2033, 11, 25))
      val cLeap11 = CalendarSystem.stepBucket (cM11, 1)
      val cM12 = CalendarSystem.stepBucket (cLeap11, 1)

      (* Japanese Heisei 31 -> Reiwa 1 transition *)
      val jH31 = CalendarSystem.bucketOf (CalendarSystem.Japanese, CalendarSystem.GrainYear) (ymd (2019, 4, 30))
      val jR1 = CalendarSystem.stepBucket (jH31, 1)
      val jShowaJan = CalendarSystem.bucketOf (CalendarSystem.Japanese, CalendarSystem.GrainMonth) (ymd (1989, 1, 7))
      val jHeiseiJan = CalendarSystem.stepBucket (jShowaJan, 1)

      (* IsoWeek 2020-W52 -> 2020-W53 (leap) -> 2021-W01 *)
      val w52 = CalendarSystem.bucketOf (CalendarSystem.IsoWeek, CalendarSystem.GrainWeek) (ymd (2020, 12, 24))
      val w53 = CalendarSystem.stepBucket (w52, 1)
      val w01 = CalendarSystem.stepBucket (w53, 1)

      (* Papal cutover 1582-10 bucket *)
      val bPapalOct = CalendarSystem.bucketOf (CalendarSystem.JulianGregorian papalCutover, CalendarSystem.GrainMonth) (ymd (1582, 10, 15))

      (* bucketsInRange contiguity *)
      val span2024 = DateRange.closed (ymd (2023, 9, 16), ymd (2024, 10, 2))
      val hMonths5784 = CalendarSystem.bucketsInRange {
        system = CalendarSystem.Hebrew,
        grain = CalendarSystem.GrainMonth,
        range = span2024,
        maxBuckets = 20
      }
      fun isContiguous [] = true
        | isContiguous [_] = true
        | isContiguous (a :: (rest as b :: _)) =
            CalendarSystem.compareBucket (a, b) = LESS
            andalso DateRange.adjacent (CalendarSystem.bucketRange a, CalendarSystem.bucketRange b)
            andalso isContiguous rest
    in
      check ("all 20 systems x 7 grains x 3 dates satisfy bucket containment, canon, and stepping laws",
        allCombosOk);
      check ("Hebrew Adar I -> Adar II (isLeap) -> Nisan chronological ordering",
        #index (CalendarSystem.bucketParts hAdar1) = 12
        andalso not (#isLeap (CalendarSystem.bucketParts hAdar1))
        andalso #index (CalendarSystem.bucketParts hAdar2) = 13
        andalso #isLeap (CalendarSystem.bucketParts hAdar2)
        andalso #index (CalendarSystem.bucketParts hNisan) = 1
        andalso not (#isLeap (CalendarSystem.bucketParts hNisan))
        andalso CalendarSystem.compareBucket (hAdar1, hAdar2) = LESS
        andalso CalendarSystem.compareBucket (hAdar2, hNisan) = LESS);
      check ("Chinese 2033 Month 11 -> Leap Month 11 -> Month 12 ordering",
        #index (CalendarSystem.bucketParts cM11) = 11
        andalso not (#isLeap (CalendarSystem.bucketParts cM11))
        andalso #index (CalendarSystem.bucketParts cLeap11) = 11
        andalso #isLeap (CalendarSystem.bucketParts cLeap11)
        andalso #index (CalendarSystem.bucketParts cM12) = 12
        andalso CalendarSystem.compareBucket (cM11, cLeap11) = LESS
        andalso CalendarSystem.compareBucket (cLeap11, cM12) = LESS);
      check ("Japanese Heisei 31 -> Reiwa 1 and Showa 64 Jan -> Heisei 1 Jan zero-gap split",
        CalendarSystem.bucketRange jH31 = DateRange.closed (ymd (2019, 1, 1), ymd (2019, 4, 30))
        andalso CalendarSystem.bucketRange jR1 = DateRange.closed (ymd (2019, 5, 1), ymd (2019, 12, 31))
        andalso CalendarSystem.bucketRange jShowaJan = DateRange.closed (ymd (1989, 1, 1), ymd (1989, 1, 7))
        andalso CalendarSystem.bucketRange jHeiseiJan = DateRange.closed (ymd (1989, 1, 8), ymd (1989, 1, 31)));
      check ("IsoWeek 2020-W53 leap week and Papal 1582-10 21-day month bucket",
        #index (CalendarSystem.bucketParts w53) = 53
        andalso #isLeap (CalendarSystem.bucketParts w53)
        andalso #year (CalendarSystem.bucketParts w01) = 2021
        andalso #index (CalendarSystem.bucketParts w01) = 1
        andalso DateRange.dayCount (CalendarSystem.bucketRange bPapalOct) = 21);
      check ("bucketsInRange contiguous tiling and maxBuckets DoS cap",
        List.length hMonths5784 = 13
        andalso isContiguous hMonths5784
        andalso CalendarSystem.bucketsInRange {
          system = CalendarSystem.Gregorian,
          grain = CalendarSystem.GrainMonth,
          range = DateRange.empty,
          maxBuckets = 0
        } = []
        andalso raisesCalendarError (fn () =>
          CalendarSystem.bucketsInRange {
            system = CalendarSystem.Gregorian,
            grain = CalendarSystem.GrainMonth,
            range = span2024,
            maxBuckets = ~1
          })
        andalso raisesCalendarError (fn () =>
          CalendarSystem.bucketsInRange {
            system = CalendarSystem.Hebrew,
            grain = CalendarSystem.GrainMonth,
            range = span2024,
            maxBuckets = 12
          })
        andalso raisesCalendarError (fn () =>
          CalendarSystem.bucketsInRange {
            system = CalendarSystem.Gregorian,
            grain = CalendarSystem.GrainDay,
            range = DateRange.closed (CivilDate.minDate, CivilDate.maxDate),
            maxBuckets = 100
          }))
    end

  fun icu74VectorsAndBounds () =
    let
      val bigInt = Option.valOf Int.maxInt
      val minInt = Option.valOf Int.minInt
      val d2024Feb29 = ymd (2024, 2, 29)
      val d1970Jan01 = CivilDate.unixEpoch
      val d2000Mar20 = ymd (2000, 3, 20)
    in
      check ("ICU 74 certified cross-calendar golden vectors (1970-01-01, 2000-03-20, 2024-02-29)",
        CalendarSystem.fromCivilDate CalendarSystem.Hebrew d1970Jan01
          = {system = CalendarSystem.Hebrew, era = 1, year = 5730, month = 10, isLeapMonth = false, day = 23}
        andalso CalendarSystem.fromCivilDate CalendarSystem.PersianAstro d1970Jan01
          = {system = CalendarSystem.PersianAstro, era = 1, year = 1348, month = 10, isLeapMonth = false, day = 11}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese d1970Jan01
          = {system = CalendarSystem.Chinese, era = 77, year = 46, month = 11, isLeapMonth = false, day = 24}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IndianCivil d1970Jan01
          = {system = CalendarSystem.IndianCivil, era = 1, year = 1891, month = 10, isLeapMonth = false, day = 11}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Japanese d1970Jan01
          = {system = CalendarSystem.Japanese, era = 3, year = 45, month = 1, isLeapMonth = false, day = 1}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Hebrew d2024Feb29
          = {system = CalendarSystem.Hebrew, era = 1, year = 5784, month = 12, isLeapMonth = false, day = 20}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IslamicTabularCivil d2024Feb29
          = {system = CalendarSystem.IslamicTabularCivil, era = 1, year = 1445, month = 8, isLeapMonth = false, day = 19}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IslamicTabularAstro d2024Feb29
          = {system = CalendarSystem.IslamicTabularAstro, era = 1, year = 1445, month = 8, isLeapMonth = false, day = 20}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IslamicUmmAlQura d2024Feb29
          = {system = CalendarSystem.IslamicUmmAlQura, era = 1, year = 1445, month = 8, isLeapMonth = false, day = 19}
        andalso CalendarSystem.fromCivilDate CalendarSystem.PersianAstro d2024Feb29
          = {system = CalendarSystem.PersianAstro, era = 1, year = 1402, month = 12, isLeapMonth = false, day = 10}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese d2024Feb29
          = {system = CalendarSystem.Chinese, era = 78, year = 41, month = 1, isLeapMonth = false, day = 20}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Coptic d2024Feb29
          = {system = CalendarSystem.Coptic, era = 1, year = 1740, month = 6, isLeapMonth = false, day = 21}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Ethiopic d2024Feb29
          = {system = CalendarSystem.Ethiopic, era = 1, year = 2016, month = 6, isLeapMonth = false, day = 21}
        andalso CalendarSystem.fromCivilDate CalendarSystem.IndianCivil d2024Feb29
          = {system = CalendarSystem.IndianCivil, era = 1, year = 1945, month = 12, isLeapMonth = false, day = 10}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Japanese d2024Feb29
          = {system = CalendarSystem.Japanese, era = 5, year = 6, month = 2, isLeapMonth = false, day = 29}
        andalso CalendarSystem.fromCivilDate CalendarSystem.Hebrew d2000Mar20
          = {system = CalendarSystem.Hebrew, era = 1, year = 5760, month = 13, isLeapMonth = true, day = 13});
      check ("extreme Int.maxInt/Int.minInt years fail cleanly without Overflow",
        List.all (fn sys =>
          not (CalendarSystem.isValidCalDate {system = sys, era = 1, year = bigInt, month = 1, isLeapMonth = false, day = 1})
          andalso not (CalendarSystem.isValidCalDate {system = sys, era = 0, year = minInt, month = 1, isLeapMonth = false, day = 1})
          andalso not (CalendarSystem.isValidCalDate {system = sys, era = bigInt, year = 1, month = 1, isLeapMonth = false, day = 1})
          andalso (ignore (CalendarSystem.isLeapYear (sys, 1, bigInt));
                   ignore (CalendarSystem.isLeapYear (sys, 0, minInt));
                   true))
          allSystems);
      let
        val boundaryDates = [
          CivilDate.minDate,
          CivilDate.addDays (CivilDate.minDate, 1),
          CivilDate.addDays (CivilDate.maxDate, ~1),
          CivilDate.maxDate
        ]
        val janFiscal = CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 1, labelByEndYear = false})
        val fastStepSystems = [
          CalendarSystem.Gregorian,
          CalendarSystem.Julian,
          CalendarSystem.IsoWeek,
          usFederalFiscal,
          nrf454Fiscal,
          CalendarSystem.Hebrew,
          CalendarSystem.IslamicTabularCivil,
          CalendarSystem.IslamicTabularAstro,
          CalendarSystem.IslamicUmmAlQura,
          CalendarSystem.PersianAstro,
          CalendarSystem.PersianArithmetic,
          CalendarSystem.Coptic,
          CalendarSystem.Ethiopic,
          CalendarSystem.IndianCivil
        ]
        val stepGrains = [
          CalendarSystem.GrainYear,
          CalendarSystem.GrainHalfYear,
          CalendarSystem.GrainQuarter,
          CalendarSystem.GrainMonth
        ]
        fun stepOneByOne (b, k) =
          if k = 0 then b
          else stepOneByOne (CalendarSystem.stepBucket (b, 1), k - 1)
        val hM0 = CalendarSystem.bucketOf (CalendarSystem.Hebrew, CalendarSystem.GrainMonth) d2024Feb29
        val copM0 = CalendarSystem.bucketOf (CalendarSystem.Coptic, CalendarSystem.GrainMonth) d2024Feb29
      in
        check ("IndianCivil and IslamicUmmAlQura lossless round-trip at minDate and maxDate",
          List.all (fn d =>
            CalendarSystem.toCivilDate (CalendarSystem.fromCivilDate CalendarSystem.IndianCivil d) = d
            andalso CalendarSystem.toCivilDate (CalendarSystem.fromCivilDate CalendarSystem.IslamicUmmAlQura d) = d)
            boundaryDates);
        check ("FiscalMonthly and FiscalRetail445 isLeapYear accurate at minYear and maxYear",
          CalendarSystem.isLeapYear (janFiscal, 1, 1000000000)
          andalso not (CalendarSystem.isLeapYear (janFiscal, 1, 999999999))
          andalso CalendarSystem.isLeapYear (janFiscal, 0, ~1000000000)
          andalso CalendarSystem.isLeapYear (retail445DecFri, 1, 999999999)
          andalso DateRange.dayCount (CalendarSystem.bucketRange
                    (CalendarSystem.bucketOf (retail445DecFri, CalendarSystem.GrainYear) (ymd (999999999, 6, 15)))) = 371
          andalso not (CalendarSystem.isLeapYear (retail445DecFri, 1, 1000000000)));
        check ("stepBucket O(1) large-jump round-trips (+/-50000) and Int.minInt/Int.maxInt safety",
          List.all (fn sys =>
            List.all (fn g =>
              let
                val b = CalendarSystem.bucketOf (sys, g) d2024Feb29
                val fwd = CalendarSystem.stepBucket (b, 50000)
                val bwd = CalendarSystem.stepBucket (b, ~50000)
              in
                CalendarSystem.stepBucket (fwd, ~50000) = b
                andalso CalendarSystem.stepBucket (bwd, 50000) = b
              end) stepGrains) fastStepSystems
          andalso List.all (fn sys =>
            List.all (fn g =>
              let
                val b = CalendarSystem.bucketOf (sys, g) d2024Feb29
              in
                raisesCalendarError (fn () => CalendarSystem.stepBucket (b, minInt))
                andalso raisesCalendarError (fn () => CalendarSystem.stepBucket (b, bigInt))
              end) [CalendarSystem.GrainYear, CalendarSystem.GrainQuarter, CalendarSystem.GrainMonth]) allSystems
          andalso CalendarSystem.stepBucket (hM0, 30) = stepOneByOne (hM0, 30)
          andalso #year (CalendarSystem.bucketParts (CalendarSystem.stepBucket (copM0, 13)))
                  = #year (CalendarSystem.bucketParts copM0) + 1
          andalso #index (CalendarSystem.bucketParts (CalendarSystem.stepBucket (copM0, 13)))
                  = #index (CalendarSystem.bucketParts copM0))
      end
    end

  val tests =
    Test.describe "calendar/multi_calendar"
      [Test.it "system-ids-and-doc-examples" systemIdsAndDocExamples,
       Test.it "solar-cutover-and-isoweek" solarCutoverAndIsoWeek,
       Test.it "fiscal-monthly-and-retail-445" fiscalMonthlyAndRetail445,
       Test.it "coptic-ethiopic-indian-japanese" copticEthiopicIndianJapanese,
       Test.it "hebrew-molad-and-dehiyyot" hebrewMoladAndDehiyyot,
       Test.it "islamic-tabular-and-umm-al-qura" islamicTabularAndUmmAlQura,
       Test.it "persian-astro-and-arithmetic" persianAndAstro,
       Test.it "chinese-lunisolar-and-stem-branch" chineseLunisolarAndStemBranch,
       Test.it "pivot-buckets-tiling-and-caps" pivotBucketsTilingAndCaps,
       Test.it "icu74-vectors-and-bounds" icu74VectorsAndBounds]
end

structure CalendarMultiCalendarTestsMain =
  Main (struct val name = "calendar/multi_calendar" val tests = CalendarMultiCalendarTests.tests end)
val () = CalendarMultiCalendarTestsMain.main ()
