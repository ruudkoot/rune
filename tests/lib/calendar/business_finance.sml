(* libraries: test/unit rational calendar *)
(* BusinessCalendar compiled bitmap, declarative holiday/regime rules, joint FX
   calendars, ISDA roll conventions, tenors, coupon schedules, and exact ISDA/ICMA
   day-count fractions (docs/plans/lib/calendar.md, M7). *)
structure CalendarBusinessFinanceTests =
struct
  val check = Expect.that

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun rat (n, d) = Rational.make (IntInf.fromInt n, IntInf.fromInt d)

  fun approxEq (a : real, b : real, eps : real) : bool =
    Real.abs (a - b) <= eps

  fun bitmapVsOutOfWindowEquivalence () =
    let
      val rules = [
        BusinessCalendar.FixedDate {
          name = "New Year", month = 1, day = 1,
          observed = BusinessCalendar.NearestWeekday,
          fromYear = NONE, toYear = NONE
        },
        BusinessCalendar.EasterOffset {
          name = "Good Friday", kind = BusinessCalendar.WesternGregorian,
          offsetDays = ~2, fromYear = NONE, toYear = NONE
        },
        BusinessCalendar.FixedDate {
          name = "Independence", month = 7, day = 4,
          observed = BusinessCalendar.NearestWeekday,
          fromYear = NONE, toYear = NONE
        },
        BusinessCalendar.NthWeekday {
          name = "Thanksgiving", month = 11, weekday = CivilDate.Thu, nth = 4,
          fromYear = NONE, toYear = NONE
        },
        BusinessCalendar.FixedDate {
          name = "Christmas", month = 12, day = 25,
          observed = BusinessCalendar.NextMonday,
          fromYear = NONE, toYear = NONE
        },
        BusinessCalendar.FixedDate {
          name = "Boxing", month = 12, day = 26,
          observed = BusinessCalendar.NextMonday,
          fromYear = NONE, toYear = NONE
        },
        BusinessCalendar.IncidentalHoliday {name = "AdHoc Closure", date = ymd (2025, 3, 19)},
        BusinessCalendar.ExtraWorkingDay {name = "Makeup Saturday", date = ymd (2025, 3, 22)}
      ]
      fun mkCal (lbl, y1, y2) =
        BusinessCalendar.compile {
          name = lbl,
          compiledYears = (y1, y2),
          weekends = [CivilDate.Sat, CivilDate.Sun],
          weekendRegimes = [],
          rules = rules
        }
      (* calFull covers 2024..2026 entirely in-window; calTiny is entirely out-of-window;
         calSplit straddles window entry (2025-01-01) and window exit (2025-12-31). *)
      val calFull = mkCal ("Full", 2020, 2030)
      val calTiny = mkCal ("Tiny", 2000, 2001)
      val calSplit = mkCal ("Split", 2025, 2025)

      val startD = ymd (2024, 1, 1)
      val endD = ymd (2026, 12, 31)
      val span = CivilDate.diffDays (startD, endD)

      fun checkAllDays i =
        if i > span then true
        else
          let
            val d = CivilDate.addDays (startD, i)
            val bF = BusinessCalendar.isBusinessDay (calFull, d)
            val bT = BusinessCalendar.isBusinessDay (calTiny, d)
            val bS = BusinessCalendar.isBusinessDay (calSplit, d)
            val wF = BusinessCalendar.isWeekend (calFull, d)
            val wT = BusinessCalendar.isWeekend (calTiny, d)
            val hF = BusinessCalendar.isHoliday (calFull, d)
            val hT = BusinessCalendar.isHoliday (calTiny, d)
            val nF = BusinessCalendar.holidayNames (calFull, d)
            val nT = BusinessCalendar.holidayNames (calTiny, d)
          in
            bF = bT andalso bF = bS
            andalso wF = wT andalso hF = hT andalso nF = nT
            andalso checkAllDays (i + 1)
          end

      (* Brute-force business day count in [d1, d2) for verification. *)
      fun bruteBetween (cal, d1, d2) =
        case CivilDate.compare (d1, d2) of
          EQUAL => 0
        | GREATER => ~(bruteBetween (cal, d2, d1))
        | LESS =>
            let
              fun go (cur, acc) =
                if CivilDate.compare (cur, d2) <> LESS then acc
                else go (CivilDate.addDays (cur, 1),
                  if BusinessCalendar.isBusinessDay (cal, cur) then acc + 1 else acc)
            in
              go (d1, 0)
            end

      val sampleDates = [
        ymd (2024, 1, 1), ymd (2024, 3, 4), ymd (2024, 3, 5), ymd (2024, 6, 15),
        ymd (2024, 12, 31), ymd (2025, 1, 1), ymd (2025, 3, 19), ymd (2025, 3, 22),
        ymd (2025, 7, 4), ymd (2025, 12, 31), ymd (2026, 1, 1), ymd (2026, 7, 3),
        ymd (2026, 12, 25), ymd (2026, 12, 31)
      ]

      val betweenOk =
        List.all (fn d1 =>
          List.all (fn d2 =>
            let
              val cF = BusinessCalendar.businessDaysBetween (calFull, d1, d2)
              val cT = BusinessCalendar.businessDaysBetween (calTiny, d1, d2)
              val cS = BusinessCalendar.businessDaysBetween (calSplit, d1, d2)
              val cB = bruteBetween (calFull, d1, d2)
            in
              cF = cT andalso cF = cS andalso cF = cB
            end) sampleDates) sampleDates

      val steps = [~260, ~100, ~65, ~64, ~63, ~5, ~2, ~1, 0, 1, 2, 5, 63, 64, 65, 100, 260]
      val addOk =
        List.all (fn d =>
          List.all (fn n =>
            let
              val rF = BusinessCalendar.addBusinessDays (calFull, d, n)
              val rT = BusinessCalendar.addBusinessDays (calTiny, d, n)
              val rS = BusinessCalendar.addBusinessDays (calSplit, d, n)
              val eqAll = (rF = rT) andalso (rF = rS)
              val bizLaw =
                if n = 0 then rF = d
                else
                  BusinessCalendar.isBusinessDay (calFull, rF)
                  andalso (if BusinessCalendar.isBusinessDay (calFull, d) then
                             BusinessCalendar.businessDaysBetween (calFull, d, rF) = n
                             andalso BusinessCalendar.addBusinessDays (calFull, rF, ~n) = d
                           else true)
            in
              eqAll andalso bizLaw
            end) steps) sampleDates

      (* Test 64-bit word-boundary offsets specifically (days 62, 63, 64, 65, 127, 128 from base). *)
      val winBase = ymd (2025, 1, 1)
      val wordBoundaryOk =
        List.all (fn off =>
          let
            val d = CivilDate.addDays (winBase, off)
          in
            BusinessCalendar.businessDaysBetween (calSplit, winBase, d)
              = bruteBetween (calFull, winBase, d)
            andalso BusinessCalendar.addBusinessDays (calSplit, d, 1)
              = BusinessCalendar.addBusinessDays (calFull, d, 1)
            andalso BusinessCalendar.addBusinessDays (calSplit, d, ~1)
              = BusinessCalendar.addBusinessDays (calFull, d, ~1)
          end) [0, 1, 62, 63, 64, 65, 127, 128, 129, 364, 365]

      val janRange = DateRange.closed (ymd (2025, 1, 1), ymd (2025, 1, 10))
      val janBiz = BusinessCalendar.businessDaysInRange {calendar = calFull, range = janRange, maxDays = 10}
    in
      check ("1096-day equivalence across in-window, out-of-window, and straddling calendars",
        checkAllDays 0);
      check ("businessDaysBetween matches brute force across all sample pairs and modes",
        betweenOk);
      check ("addBusinessDays matches across in/out/straddling windows and satisfies inverse laws",
        addOk);
      check ("64-bit word boundary rank and select exactness",
        wordBoundaryOk);
      check ("businessDaysInRange exactness and maxDays cap enforcement",
        List.length janBiz = 7
        andalso BusinessCalendar.businessDaysInRange {
          calendar = calFull, range = DateRange.empty, maxDays = 0
        } = []
        andalso raisesCalendarError (fn () =>
          BusinessCalendar.businessDaysInRange {calendar = calFull, range = janRange, maxDays = 6})
        andalso raisesCalendarError (fn () =>
          BusinessCalendar.businessDaysInRange {calendar = calFull, range = DateRange.empty, maxDays = ~1}))
    end

  fun rulesRegimesAndJointFx () =
    let
      (* 1. Saudi Arabia historical weekend regime shift on 2013-06-29. *)
      val saudi =
        BusinessCalendar.compile {
          name = "Saudi-Tadawul",
          compiledYears = (2010, 2020),
          weekends = [CivilDate.Thu, CivilDate.Fri],
          weekendRegimes = [
            {fromDate = NONE, weekends = [CivilDate.Thu, CivilDate.Fri]},
            {fromDate = SOME (ymd (2013, 6, 29)), weekends = [CivilDate.Fri, CivilDate.Sat]}
          ],
          rules = []
        }

      (* 2. Movable cross-calendar holidays (Hebrew, Islamic, Chinese). *)
      val multiCal =
        BusinessCalendar.compile {
          name = "Multi-Calendar",
          compiledYears = (2024, 2028),
          weekends = [CivilDate.Sat, CivilDate.Sun],
          weekendRegimes = [],
          rules = [
            BusinessCalendar.CalendarHoliday {
              name = "Rosh Hashanah",
              system = CalendarSystem.Hebrew,
              month = 7, isLeapMonth = false, day = 1,
              observed = BusinessCalendar.Unobserved,
              fromYear = NONE, toYear = NONE
            },
            BusinessCalendar.CalendarHoliday {
              name = "Eid al-Fitr",
              system = CalendarSystem.IslamicTabularCivil,
              month = 10, isLeapMonth = false, day = 1,
              observed = BusinessCalendar.Unobserved,
              fromYear = NONE, toYear = NONE
            },
            BusinessCalendar.CalendarHoliday {
              name = "Chinese New Year",
              system = CalendarSystem.Chinese,
              month = 1, isLeapMonth = false, day = 1,
              observed = BusinessCalendar.Unobserved,
              fromYear = NONE, toYear = NONE
            }
          ]
        }

      val rh2025 = CalendarSystem.toCivilDate {
        system = CalendarSystem.Hebrew, era = 1, year = 5786, month = 7, isLeapMonth = false, day = 1
      }
      val eid2026 = CalendarSystem.toCivilDate {
        system = CalendarSystem.IslamicTabularCivil, era = 1, year = 1447, month = 10, isLeapMonth = false, day = 1
      }
      val cny2026 = ymd (2026, 2, 17)

      (* 3. Incidental closures and extra working days (in-window & out-of-window). *)
      val ukExtra =
        BusinessCalendar.withExtraWorkingDays (
          BusinessCalendar.withExtraHolidays (
            BusinessCalendar.ukLondon,
            [(ymd (2022, 9, 19), "State Funeral of Queen Elizabeth II"),
             (ymd (2205, 5, 14), "Future Closure")]),
          [(ymd (2026, 6, 6), "Makeup Saturday"),
           (ymd (2205, 5, 17), "Future Makeup Saturday")])

      (* 4. Joint FX calendars: TARGET2 + US NYSE (intersection and union). *)
      val fxInter = BusinessCalendar.joinIntersection ("TARGET2+NYSE", BusinessCalendar.target2, BusinessCalendar.usNyse)
      val fxUnion = BusinessCalendar.joinUnion ("TARGET2|NYSE", BusinessCalendar.target2, BusinessCalendar.usNyse)

      (* Disjoint-window join test to exercise fallback path. *)
      val winA = BusinessCalendar.compile {
        name = "A", compiledYears = (2020, 2022),
        weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [],
        rules = [BusinessCalendar.IncidentalHoliday {name = "HolA", date = ymd (2026, 4, 15)}]
      }
      val winB = BusinessCalendar.compile {
        name = "B", compiledYears = (2024, 2025),
        weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [],
        rules = [BusinessCalendar.IncidentalHoliday {name = "HolB", date = ymd (2026, 4, 16)}]
      }
      val winInter = BusinessCalendar.joinIntersection ("A+B", winA, winB)
      val winUnion = BusinessCalendar.joinUnion ("A|B", winA, winB)

      (* Orthodox Easter calendar test. *)
      val greekCal =
        BusinessCalendar.compile {
          name = "Orthodox",
          compiledYears = (2024, 2027),
          weekends = [CivilDate.Sat, CivilDate.Sun],
          weekendRegimes = [],
          rules = [
            BusinessCalendar.EasterOffset {
              name = "Orthodox Good Friday",
              kind = BusinessCalendar.EasternOrthodox,
              offsetDays = ~2, fromYear = NONE, toYear = NONE
            },
            BusinessCalendar.EasterOffset {
              name = "Orthodox Easter Monday",
              kind = BusinessCalendar.EasternOrthodox,
              offsetDays = 1, fromYear = NONE, toYear = NONE
            }
          ]
        }
    in
      check ("Saudi historical weekend regime shift on 2013-06-29",
        BusinessCalendar.isBusinessDay (saudi, ymd (2013, 6, 22)) (* Sat before shift: open *)
        andalso not (BusinessCalendar.isBusinessDay (saudi, ymd (2013, 6, 27))) (* Thu before shift: weekend *)
        andalso not (BusinessCalendar.isBusinessDay (saudi, ymd (2013, 6, 28))) (* Fri: weekend *)
        andalso not (BusinessCalendar.isBusinessDay (saudi, ymd (2013, 6, 29))) (* Sat on shift: weekend *)
        andalso BusinessCalendar.isBusinessDay (saudi, ymd (2013, 6, 30)) (* Sun: open *)
        andalso BusinessCalendar.isBusinessDay (saudi, ymd (2013, 7, 4))  (* Thu after shift: open *)
        andalso not (BusinessCalendar.isBusinessDay (saudi, ymd (2013, 7, 5)))
        andalso not (BusinessCalendar.isBusinessDay (saudi, ymd (2013, 7, 6))));

      check ("UK London Dec 25/26 NextMonday double cascade (2021, 2022, 2026)",
        (* 2021: Sat Dec 25 + Sun Dec 26 -> Mon Dec 27 & Tue Dec 28 closed *)
        not (BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2021, 12, 27)))
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2021, 12, 28)))
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2021, 12, 29))
        andalso BusinessCalendar.holidayNames (BusinessCalendar.ukLondon, ymd (2021, 12, 27)) = ["Christmas Day"]
        andalso BusinessCalendar.holidayNames (BusinessCalendar.ukLondon, ymd (2021, 12, 28)) = ["Boxing Day"]
        (* 2022: Sun Dec 25 + Mon Dec 26 -> Mon Dec 26 (Boxing) & Tue Dec 27 (Christmas) closed *)
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2022, 12, 26)))
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2022, 12, 27)))
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2022, 12, 28))
        (* 2026: Fri Dec 25 + Sat Dec 26 -> Fri Dec 25 & Mon Dec 28 closed *)
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2026, 12, 25)))
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2026, 12, 28)))
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.ukLondon, ymd (2026, 12, 29)));

      check ("Western Gregorian and Eastern Orthodox Easter golden years 2024..2027",
        BusinessCalendar.easterDate (BusinessCalendar.WesternGregorian, 2024) = ymd (2024, 3, 31)
        andalso BusinessCalendar.easterDate (BusinessCalendar.WesternGregorian, 2025) = ymd (2025, 4, 20)
        andalso BusinessCalendar.easterDate (BusinessCalendar.WesternGregorian, 2026) = ymd (2026, 4, 5)
        andalso BusinessCalendar.easterDate (BusinessCalendar.WesternGregorian, 2027) = ymd (2027, 3, 28)
        andalso BusinessCalendar.easterDate (BusinessCalendar.EasternOrthodox, 2024) = ymd (2024, 5, 5)
        andalso BusinessCalendar.easterDate (BusinessCalendar.EasternOrthodox, 2025) = ymd (2025, 4, 20)
        andalso BusinessCalendar.easterDate (BusinessCalendar.EasternOrthodox, 2026) = ymd (2026, 4, 12)
        andalso BusinessCalendar.easterDate (BusinessCalendar.EasternOrthodox, 2027) = ymd (2027, 5, 2)
        andalso not (BusinessCalendar.isBusinessDay (greekCal, ymd (2026, 4, 10)))
        andalso not (BusinessCalendar.isBusinessDay (greekCal, ymd (2026, 4, 13)))
        andalso BusinessCalendar.isBusinessDay (greekCal, ymd (2026, 4, 3)));

      check ("JP Tokyo equinoxes, Golden Week NextBusinessDay cascade, and 2026 Silver Week Citizens' Sandwich",
        (* 2026 Vernal Equinox Fri Mar 20, Autumnal Equinox Wed Sep 23 *)
        not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 3, 20)))
        andalso BusinessCalendar.holidayNames (BusinessCalendar.jpTokyo, ymd (2026, 3, 20)) = ["Vernal Equinox Day"]
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 9, 21)))
        (* 2026-09-22 Tue sandwiched between Respect for the Aged Mon Sep 21 and Autumnal Equinox Wed Sep 23! *)
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 9, 22)))
        andalso BusinessCalendar.holidayNames (BusinessCalendar.jpTokyo, ymd (2026, 9, 22)) = ["Citizens' Holiday"]
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 9, 23)))
        andalso BusinessCalendar.holidayNames (BusinessCalendar.jpTokyo, ymd (2026, 9, 23)) = ["Autumnal Equinox Day"]
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 9, 24))
        (* 2026 Golden Week: Sun May 3 Constitution Day cascades past Mon May 4 & Tue May 5 to Wed May 6! *)
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 5, 4)))
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 5, 5)))
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 5, 6)))
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 5, 7))
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.jpTokyo, ymd (2026, 12, 31))));

      check ("Movable Hebrew, Islamic, and Chinese CalendarHoliday resolution",
        not (BusinessCalendar.isBusinessDay (multiCal, rh2025))
        andalso BusinessCalendar.holidayNames (multiCal, rh2025) = ["Rosh Hashanah"]
        andalso BusinessCalendar.isHoliday (multiCal, eid2026)
        andalso BusinessCalendar.holidayNames (multiCal, eid2026) = ["Eid al-Fitr"]
        andalso not (BusinessCalendar.isBusinessDay (multiCal, cny2026))
        andalso BusinessCalendar.holidayNames (multiCal, cny2026) = ["Chinese New Year"]);

      check ("withExtraHolidays and withExtraWorkingDays both in-window and out-of-window",
        not (BusinessCalendar.isBusinessDay (ukExtra, ymd (2022, 9, 19)))
        andalso BusinessCalendar.holidayNames (ukExtra, ymd (2022, 9, 19)) = ["State Funeral of Queen Elizabeth II"]
        andalso BusinessCalendar.isBusinessDay (ukExtra, ymd (2026, 6, 6))
        andalso BusinessCalendar.isWeekend (ukExtra, ymd (2026, 6, 6))
        andalso not (BusinessCalendar.isHoliday (ukExtra, ymd (2026, 6, 6)))
        andalso not (BusinessCalendar.isBusinessDay (ukExtra, ymd (2205, 5, 14)))
        andalso BusinessCalendar.isBusinessDay (ukExtra, ymd (2205, 5, 17)));

      check ("Joint FX TARGET2+NYSE intersection, union, and disjoint-window joins",
        BusinessCalendar.name fxInter = "TARGET2+NYSE"
        andalso BusinessCalendar.name fxUnion = "TARGET2|NYSE"
        (* 2026-05-01 Labour Day: TARGET2 closed, NYSE open *)
        andalso not (BusinessCalendar.isBusinessDay (fxInter, ymd (2026, 5, 1)))
        andalso BusinessCalendar.isBusinessDay (fxUnion, ymd (2026, 5, 1))
        andalso not (BusinessCalendar.isHoliday (fxUnion, ymd (2026, 5, 1)))
        (* 2026-07-03 Independence Day observed: NYSE closed, TARGET2 open *)
        andalso not (BusinessCalendar.isBusinessDay (fxInter, ymd (2026, 7, 3)))
        andalso BusinessCalendar.isBusinessDay (fxUnion, ymd (2026, 7, 3))
        (* 2026-04-03 Good Friday: BOTH closed *)
        andalso not (BusinessCalendar.isBusinessDay (fxInter, ymd (2026, 4, 3)))
        andalso not (BusinessCalendar.isBusinessDay (fxUnion, ymd (2026, 4, 3)))
        andalso BusinessCalendar.isHoliday (fxUnion, ymd (2026, 4, 3))
        (* 2026-04-06 Easter Monday: TARGET2 closed, NYSE open *)
        andalso not (BusinessCalendar.isBusinessDay (fxInter, ymd (2026, 4, 6)))
        andalso BusinessCalendar.isBusinessDay (fxUnion, ymd (2026, 4, 6))
        (* 2026-04-07 Tue: BOTH open *)
        andalso BusinessCalendar.isBusinessDay (fxInter, ymd (2026, 4, 7))
        (* Disjoint windows *)
        andalso not (BusinessCalendar.isBusinessDay (winInter, ymd (2026, 4, 15)))
        andalso not (BusinessCalendar.isBusinessDay (winInter, ymd (2026, 4, 16)))
        andalso BusinessCalendar.isBusinessDay (winUnion, ymd (2026, 4, 15))
        andalso BusinessCalendar.isBusinessDay (winUnion, ymd (2026, 4, 16)));

      check ("US NYSE vs US Federal preset differences (MLK, Juneteenth, Good Friday, Columbus, Veterans)",
        (* MLK Day: Federal from 1986, NYSE from 1998 *)
        not (BusinessCalendar.isBusinessDay (BusinessCalendar.usFederal, ymd (1990, 1, 15)))
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.usNyse, ymd (1990, 1, 15))
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.usNyse, ymd (1998, 1, 19)))
        (* Juneteenth: Federal from 2021 (Jun 19 Sat -> Fri Jun 18), NYSE from 2022 (Jun 19 Sun -> Mon Jun 20) *)
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.usFederal, ymd (2021, 6, 18)))
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.usNyse, ymd (2021, 6, 18))
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.usNyse, ymd (2022, 6, 20)))
        (* Good Friday: NYSE closed, Federal open *)
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.usNyse, ymd (2026, 4, 3)))
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.usFederal, ymd (2026, 4, 3))
        (* Columbus Day & Veterans Day: Federal closed, NYSE open *)
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.usFederal, ymd (2026, 10, 12)))
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.usNyse, ymd (2026, 10, 12))
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.usFederal, ymd (2026, 11, 11)))
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.usNyse, ymd (2026, 11, 11)))
    end

  fun rollsTenorsAndSchedules () =
    let
      val cal = BusinessCalendar.isoWeekends
      val satEndOfMonth = ymd (2026, 1, 31)   (* Sat Jan 31 -> Following Feb 2, ModFollowing Fri Jan 30 *)
      val sunStartOfMonth = ymd (2026, 2, 1)  (* Sun Feb 1 -> Preceding Fri Jan 30, ModPreceding Mon Feb 2 *)
      val satMidMonth = ymd (2026, 3, 14)     (* Sat Mar 14 -> Following Mon Mar 16, Preceding Fri Mar 13 *)

      (* Bond schedules with all 4 stub rules on 2026-01-15 .. 2027-01-01 quarterly. *)
      fun mkSched stub =
        BusinessCalendar.generateSchedule {
          effective = ymd (2026, 1, 15),
          termination = ymd (2027, 1, 1),
          tenor = BusinessCalendar.TenorMonths 3,
          calendar = cal,
          roll = BusinessCalendar.Unadjusted,
          stub = stub,
          endOfMonth = false,
          maxPeriods = 20
        }

      (* End-of-month preservation across leap year 2028-02-29. *)
      val eomSched =
        BusinessCalendar.generateSchedule {
          effective = ymd (2026, 2, 28),
          termination = ymd (2028, 2, 29),
          tenor = BusinessCalendar.TenorMonths 6,
          calendar = cal,
          roll = BusinessCalendar.Unadjusted,
          stub = BusinessCalendar.ShortBack,
          endOfMonth = true,
          maxPeriods = 10
        }

      val nonEomSched =
        BusinessCalendar.generateSchedule {
          effective = ymd (2026, 2, 28),
          termination = ymd (2027, 2, 28),
          tenor = BusinessCalendar.TenorMonths 6,
          calendar = cal,
          roll = BusinessCalendar.Unadjusted,
          stub = BusinessCalendar.ShortBack,
          endOfMonth = false,
          maxPeriods = 10
        }

      val immSched =
        BusinessCalendar.generateSchedule {
          effective = ymd (2026, 1, 10),
          termination = ymd (2026, 12, 16),
          tenor = BusinessCalendar.ImmQuarterly 1,
          calendar = cal,
          roll = BusinessCalendar.ModifiedFollowing,
          stub = BusinessCalendar.ShortFront,
          endOfMonth = false,
          maxPeriods = 10
        }
    in
      check ("All 6 ISDA roll conventions",
        BusinessCalendar.adjust BusinessCalendar.Unadjusted (cal, satEndOfMonth) = satEndOfMonth
        andalso BusinessCalendar.adjust BusinessCalendar.Following (cal, satEndOfMonth) = ymd (2026, 2, 2)
        andalso BusinessCalendar.adjust BusinessCalendar.ModifiedFollowing (cal, satEndOfMonth) = ymd (2026, 1, 30)
        andalso BusinessCalendar.adjust BusinessCalendar.EndOfMonthModifiedFollowing (cal, satEndOfMonth) = ymd (2026, 1, 30)
        andalso BusinessCalendar.adjust BusinessCalendar.Preceding (cal, sunStartOfMonth) = ymd (2026, 1, 30)
        andalso BusinessCalendar.adjust BusinessCalendar.ModifiedPreceding (cal, sunStartOfMonth) = ymd (2026, 2, 2)
        andalso BusinessCalendar.adjust BusinessCalendar.ModifiedFollowing (cal, satMidMonth) = ymd (2026, 3, 16)
        andalso BusinessCalendar.adjust BusinessCalendar.ModifiedPreceding (cal, satMidMonth) = ymd (2026, 3, 13));

      check ("IMM quarterly dates and nextImmDate",
        BusinessCalendar.immDate (2026, 1) = ymd (2026, 3, 18)
        andalso BusinessCalendar.immDate (2026, 2) = ymd (2026, 6, 17)
        andalso BusinessCalendar.immDate (2026, 3) = ymd (2026, 9, 16)
        andalso BusinessCalendar.immDate (2026, 4) = ymd (2026, 12, 16)
        andalso BusinessCalendar.nextImmDate (ymd (2026, 3, 17)) = ymd (2026, 3, 18)
        andalso BusinessCalendar.nextImmDate (ymd (2026, 3, 18)) = ymd (2026, 6, 17)
        andalso BusinessCalendar.nextImmDate (ymd (2026, 12, 16)) = ymd (2027, 3, 17)
        andalso raisesCalendarError (fn () => BusinessCalendar.immDate (2026, 0))
        andalso raisesCalendarError (fn () => BusinessCalendar.immDate (2026, 5)));

      check ("advanceTenor across Spot, Days, Weeks, Months, Years, EOM, and ImmQuarterly",
        BusinessCalendar.advanceTenor (BusinessCalendar.target2, BusinessCalendar.Following)
          (ymd (2026, 4, 2), BusinessCalendar.Spot 2) = ymd (2026, 4, 8)
        andalso BusinessCalendar.advanceTenor (cal, BusinessCalendar.Following)
          (ymd (2026, 1, 1), BusinessCalendar.TenorDays 3) = ymd (2026, 1, 5)
        andalso BusinessCalendar.advanceTenor (cal, BusinessCalendar.Unadjusted)
          (ymd (2026, 1, 1), BusinessCalendar.TenorWeeks 2) = ymd (2026, 1, 15)
        andalso BusinessCalendar.advanceTenor (cal, BusinessCalendar.EndOfMonthModifiedFollowing)
          (ymd (2026, 2, 28), BusinessCalendar.TenorMonths 1) = ymd (2026, 3, 31)
        andalso BusinessCalendar.advanceTenor (cal, BusinessCalendar.ModifiedFollowing)
          (ymd (2026, 1, 31), BusinessCalendar.TenorYears 1) = ymd (2027, 1, 29)
        andalso BusinessCalendar.advanceTenor (cal, BusinessCalendar.Unadjusted)
          (ymd (2026, 1, 1), BusinessCalendar.ImmQuarterly 2) = ymd (2026, 6, 17)
        andalso BusinessCalendar.advanceTenor (cal, BusinessCalendar.Unadjusted)
          (ymd (2026, 12, 16), BusinessCalendar.ImmQuarterly ~2) = ymd (2026, 6, 17));

      check ("generateSchedule all 4 stub modes (ShortFront, LongFront, ShortBack, LongBack)",
        mkSched BusinessCalendar.ShortFront = [
          ymd (2026, 1, 15), ymd (2026, 4, 1), ymd (2026, 7, 1), ymd (2026, 10, 1), ymd (2027, 1, 1)
        ]
        andalso mkSched BusinessCalendar.LongFront = [
          ymd (2026, 1, 15), ymd (2026, 7, 1), ymd (2026, 10, 1), ymd (2027, 1, 1)
        ]
        andalso mkSched BusinessCalendar.ShortBack = [
          ymd (2026, 1, 15), ymd (2026, 4, 15), ymd (2026, 7, 15), ymd (2026, 10, 15), ymd (2027, 1, 1)
        ]
        andalso mkSched BusinessCalendar.LongBack = [
          ymd (2026, 1, 15), ymd (2026, 4, 15), ymd (2026, 7, 15), ymd (2027, 1, 1)
        ]);

      check ("generateSchedule endOfMonth preservation vs non-EOM and IMM schedule",
        eomSched = [
          ymd (2026, 2, 28), ymd (2026, 8, 31), ymd (2027, 2, 28), ymd (2027, 8, 31), ymd (2028, 2, 29)
        ]
        andalso nonEomSched = [
          ymd (2026, 2, 28), ymd (2026, 8, 28), ymd (2027, 2, 28)
        ]
        andalso immSched = [
          ymd (2026, 1, 12), ymd (2026, 3, 18), ymd (2026, 6, 17), ymd (2026, 9, 16), ymd (2026, 12, 16)
        ]);

      check ("generateSchedule rejects invalid bounds, non-positive tenor, and maxPeriods DoS bomb",
        raisesCalendarError (fn () => BusinessCalendar.generateSchedule {
          effective = ymd (2026, 5, 1), termination = ymd (2026, 5, 1),
          tenor = BusinessCalendar.TenorMonths 3, calendar = cal,
          roll = BusinessCalendar.Unadjusted, stub = BusinessCalendar.ShortBack,
          endOfMonth = false, maxPeriods = 10
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.generateSchedule {
          effective = ymd (2026, 1, 1), termination = ymd (2027, 1, 1),
          tenor = BusinessCalendar.TenorMonths 0, calendar = cal,
          roll = BusinessCalendar.Unadjusted, stub = BusinessCalendar.ShortBack,
          endOfMonth = false, maxPeriods = 10
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.generateSchedule {
          effective = ymd (1900, 1, 1), termination = ymd (2900, 1, 1),
          tenor = BusinessCalendar.TenorDays 1, calendar = cal,
          roll = BusinessCalendar.Unadjusted, stub = BusinessCalendar.ShortBack,
          endOfMonth = false, maxPeriods = 100
        }));

      let
        val minEnd = CivilDate.addDays (CivilDate.minDate, 10)
        val maxStart = CivilDate.addDays (CivilDate.maxDate, ~10)
        fun mkBoundSched (eff, term, stubMode) =
          BusinessCalendar.generateSchedule {
            effective = eff, termination = term,
            tenor = BusinessCalendar.TenorMonths 6, calendar = cal,
            roll = BusinessCalendar.Unadjusted, stub = stubMode,
            endOfMonth = false, maxPeriods = 10
          }
      in
        check ("generateSchedule handles stubs near minDate and maxDate without CalendarError",
          mkBoundSched (CivilDate.minDate, minEnd, BusinessCalendar.ShortFront) = [CivilDate.minDate, minEnd]
          andalso mkBoundSched (CivilDate.minDate, minEnd, BusinessCalendar.LongFront) = [CivilDate.minDate, minEnd]
          andalso mkBoundSched (maxStart, CivilDate.maxDate, BusinessCalendar.ShortBack) = [maxStart, CivilDate.maxDate]
          andalso mkBoundSched (maxStart, CivilDate.maxDate, BusinessCalendar.LongBack) = [maxStart, CivilDate.maxDate])
      end
    end

  fun dayCountsAndDosBounds () =
    let
      val rAct360 = BusinessCalendar.yearFractionRational BusinessCalendar.Act360 (ymd (2026, 1, 1), ymd (2026, 4, 1))
      val rAct360Neg = BusinessCalendar.yearFractionRational BusinessCalendar.Act360 (ymd (2026, 4, 1), ymd (2026, 1, 1))
      val rAct365Leap = BusinessCalendar.yearFractionRational BusinessCalendar.Act365Fixed (ymd (2024, 1, 1), ymd (2025, 1, 1))
      val rActActLeap = BusinessCalendar.yearFractionRational BusinessCalendar.ActActIsda (ymd (2024, 1, 1), ymd (2025, 1, 1))
      val rActActCross = BusinessCalendar.yearFractionRational BusinessCalendar.ActActIsda (ymd (2024, 7, 1), ymd (2025, 7, 1))
      val rActActMulti = BusinessCalendar.yearFractionRational BusinessCalendar.ActActIsda (ymd (2023, 12, 30), ymd (2025, 1, 3))
      val rActActExtreme = BusinessCalendar.yearFractionRational BusinessCalendar.ActActIsda (CivilDate.minDate, CivilDate.maxDate)

      val icma = BusinessCalendar.ActActIcma {
        frequency = 2,
        refStart = ymd (2026, 1, 15),
        refEnd = ymd (2026, 7, 15)
      }
      val rIcma = BusinessCalendar.yearFractionRational icma (ymd (2026, 1, 15), ymd (2026, 4, 15))
      val rIcmaFull = BusinessCalendar.yearFractionRational icma (ymd (2026, 1, 15), ymd (2026, 7, 15))

      (* 30/360 US (NASD) Feb 28/29 and 31st edge cases *)
      val r30UsFebMar = BusinessCalendar.yearFractionRational BusinessCalendar.Thirty360Us (ymd (2025, 2, 28), ymd (2025, 3, 31))
      val r30UsLeapFeb = BusinessCalendar.yearFractionRational BusinessCalendar.Thirty360Us (ymd (2024, 2, 29), ymd (2025, 2, 28))
      val r30UsJanFeb = BusinessCalendar.yearFractionRational BusinessCalendar.Thirty360Us (ymd (2026, 1, 31), ymd (2026, 2, 28))
      val r30Us29To31 = BusinessCalendar.yearFractionRational BusinessCalendar.Thirty360Us (ymd (2026, 1, 29), ymd (2026, 3, 31))
      val r30Us30To31 = BusinessCalendar.yearFractionRational BusinessCalendar.Thirty360Us (ymd (2026, 1, 30), ymd (2026, 3, 31))

      (* 30E/360 Eurobond *)
      val r30Euro29To31 = BusinessCalendar.yearFractionRational BusinessCalendar.ThirtyE360Eurobond (ymd (2026, 1, 29), ymd (2026, 3, 31))
      val r30EuroFebMar = BusinessCalendar.yearFractionRational BusinessCalendar.ThirtyE360Eurobond (ymd (2025, 2, 28), ymd (2025, 3, 31))

      (* 30E/360 ISDA (maturity vs non-maturity end-of-Feb) *)
      val r30IsdaNonMat = BusinessCalendar.yearFractionRational (BusinessCalendar.ThirtyE360Isda {isMaturity = false}) (ymd (2026, 1, 31), ymd (2026, 2, 28))
      val r30IsdaMat = BusinessCalendar.yearFractionRational (BusinessCalendar.ThirtyE360Isda {isMaturity = true}) (ymd (2026, 1, 31), ymd (2026, 2, 28))
      val r30IsdaLeap = BusinessCalendar.yearFractionRational (BusinessCalendar.ThirtyE360Isda {isMaturity = false}) (ymd (2024, 2, 29), ymd (2024, 5, 31))

      (* Bus/252 *)
      val rBus252 = BusinessCalendar.yearFractionRational (BusinessCalendar.Bus252 BusinessCalendar.isoWeekends) (ymd (2026, 1, 5), ymd (2026, 1, 12))

      val allClosed =
        BusinessCalendar.compile {
          name = "AllClosed",
          compiledYears = (2026, 2026),
          weekends = [CivilDate.Mon, CivilDate.Tue, CivilDate.Wed, CivilDate.Thu, CivilDate.Fri, CivilDate.Sat, CivilDate.Sun],
          weekendRegimes = [],
          rules = []
        }
    in
      check ("Act/360, Act/365F, Act/Act ISDA (incl. cross-leap and extreme span), and Act/Act ICMA exact rationals",
        rAct360 = rat (1, 4)
        andalso rAct360Neg = rat (~1, 4)
        andalso BusinessCalendar.yearFractionRational BusinessCalendar.Act360 (ymd (2026, 1, 1), ymd (2026, 1, 1)) = rat (0, 1)
        andalso rAct365Leap = rat (366, 365)
        andalso rActActLeap = rat (1, 1)
        andalso rActActCross = rat (66703, 66795)
        andalso rActActMulti = rat (369, 365)
        andalso IntInf.> (Rational.num rActActExtreme, IntInf.fromInt 1999999999)
        andalso IntInf.> (Rational.den rActActExtreme, IntInf.fromInt 0)
        andalso Real.isFinite (BusinessCalendar.yearFraction BusinessCalendar.ActActIsda (CivilDate.minDate, CivilDate.maxDate))
        andalso BusinessCalendar.yearFraction BusinessCalendar.ActActIsda (CivilDate.minDate, CivilDate.maxDate) > 1.9e9
        andalso Real.isFinite (BusinessCalendar.yearFraction BusinessCalendar.Act360 (CivilDate.minDate, CivilDate.maxDate))
        andalso Real.isFinite (BusinessCalendar.yearFraction BusinessCalendar.Thirty360Us (CivilDate.minDate, CivilDate.maxDate))
        andalso rIcma = rat (45, 181)
        andalso rIcmaFull = rat (1, 2)
        andalso raisesCalendarError (fn () =>
          BusinessCalendar.yearFractionRational
            (BusinessCalendar.ActActIcma {frequency = 0, refStart = ymd (2026, 1, 1), refEnd = ymd (2026, 7, 1)})
            (ymd (2026, 1, 1), ymd (2026, 2, 1)))
        andalso raisesCalendarError (fn () =>
          BusinessCalendar.yearFractionRational
            (BusinessCalendar.ActActIcma {frequency = 2, refStart = ymd (2026, 7, 1), refEnd = ymd (2026, 1, 1)})
            (ymd (2026, 1, 1), ymd (2026, 2, 1))));

      check ("30/360 US (Feb 28/29), 30E/360 Eurobond, 30E/360 ISDA, and Bus/252 exact rationals",
        r30UsFebMar = rat (1, 12)
        andalso r30UsLeapFeb = rat (1, 1)
        andalso r30UsJanFeb = rat (7, 90)
        andalso r30Us29To31 = rat (31, 180)
        andalso r30Us30To31 = rat (1, 6)
        andalso r30Euro29To31 = rat (61, 360)
        andalso r30EuroFebMar = rat (4, 45)
        andalso r30IsdaNonMat = rat (1, 12)
        andalso r30IsdaMat = rat (7, 90)
        andalso r30IsdaLeap = rat (1, 4)
        andalso rBus252 = rat (5, 252));

      check ("yearFraction floating-point agreement with exact rationals",
        approxEq (BusinessCalendar.yearFraction BusinessCalendar.Act360 (ymd (2026, 1, 1), ymd (2026, 4, 1)), 0.25, 1.0E~12)
        andalso approxEq (BusinessCalendar.yearFraction BusinessCalendar.ActActIsda (ymd (2024, 7, 1), ymd (2025, 7, 1)), 66703.0 / 66795.0, 1.0E~12)
        andalso approxEq (BusinessCalendar.yearFraction icma (ymd (2026, 1, 15), ymd (2026, 4, 15)), 45.0 / 181.0, 1.0E~12)
        andalso approxEq (BusinessCalendar.yearFraction (BusinessCalendar.Bus252 BusinessCalendar.isoWeekends) (ymd (2026, 1, 5), ymd (2026, 1, 12)), 5.0 / 252.0, 1.0E~12));

      check ("maxCompiledYears pre-allocation DoS rejection and degenerate calendar guard",
        BusinessCalendar.maxCompiledYears = 1000
        andalso raisesCalendarError (fn () => BusinessCalendar.compile {
          name = "TooBig", compiledYears = (1900, 2900),
          weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [], rules = []
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.compile {
          name = "HugeBomb", compiledYears = (1900, 100000000),
          weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [], rules = []
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.compile {
          name = "Inverted", compiledYears = (2026, 2025),
          weekends = [CivilDate.Sat, CivilDate.Sun], weekendRegimes = [], rules = []
        })
        andalso raisesCalendarError (fn () => BusinessCalendar.nextBusinessDay (allClosed, ymd (2026, 1, 1))));

      check ("O(1) pure-weekly fast path across centuries and full 2-billion-year span",
        BusinessCalendar.businessDaysBetween (BusinessCalendar.isoWeekends, ymd (1, 1, 1), ymd (1800, 1, 1)) = 469337
        andalso BusinessCalendar.addBusinessDays (BusinessCalendar.isoWeekends, ymd (1, 1, 1), 469337) = ymd (1800, 1, 1)
        andalso BusinessCalendar.addBusinessDays (BusinessCalendar.isoWeekends, ymd (1800, 1, 1), ~469337) = ymd (1, 1, 1)
        andalso BusinessCalendar.businessDaysBetween (BusinessCalendar.isoWeekends, CivilDate.minDate, CivilDate.maxDate)
                = 521775000260);

      check ("Signature Example claims hold verbatim",
        BusinessCalendar.easterDate (BusinessCalendar.WesternGregorian, 2026)
          = CivilDate.fromYmd {year = 2026, month = 4, day = 5}
        andalso BusinessCalendar.isBusinessDay (BusinessCalendar.isoWeekends, CivilDate.fromYmd {year = 2026, month = 12, day = 8})
        andalso not (BusinessCalendar.isBusinessDay (BusinessCalendar.isoWeekends, CivilDate.fromYmd {year = 2026, month = 12, day = 6}))
        andalso BusinessCalendar.yearFractionRational BusinessCalendar.Act360
                  (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 4, day = 1})
                = rat (1, 4)
        andalso BusinessCalendar.yearFractionRational BusinessCalendar.Act360
                  (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 4, day = 1})
                = BusinessCalendar.yearFractionRational BusinessCalendar.Thirty360Us
                    (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 4, day = 1}))
    end

  val tests =
    Test.describe "calendar/business_finance"
      [Test.it "bitmap-vs-out-of-window-equivalence" bitmapVsOutOfWindowEquivalence,
       Test.it "rules-regimes-and-joint-fx" rulesRegimesAndJointFx,
       Test.it "rolls-tenors-and-schedules" rollsTenorsAndSchedules,
       Test.it "day-counts-and-dos-bounds" dayCountsAndDosBounds]
end

structure CalendarBusinessFinanceTestsMain =
  Main (struct val name = "calendar/business_finance" val tests = CalendarBusinessFinanceTests.tests end)
val () = CalendarBusinessFinanceTestsMain.main ()
