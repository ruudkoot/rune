(* libraries: test/unit calendar *)
(* CivilDate, TimeOfDay, and DateTime unit tests (docs/plans/lib/calendar.md, M1-M2). *)
structure CalendarCivilTimeTests =
struct
  val check = Expect.that

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun hms (h, m, s) = TimeOfDay.fromHms {hour = h, minute = m, second = s}

  fun hmsn (h, m, s, n) =
    TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = n}

  fun utcInstant (y, m, d, hh, mm, ss, ns) =
    DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (y, m, d), hmsn (hh, mm, ss, ns)))

  fun refIsLeap y =
    (y mod 4 = 0 andalso y mod 100 <> 0) orelse (y mod 400 = 0)

  fun refDaysInMonth (y, m) =
    case m of
      1 => 31
    | 2 => if refIsLeap y then 29 else 28
    | 3 => 31
    | 4 => 30
    | 5 => 31
    | 6 => 30
    | 7 => 31
    | 8 => 31
    | 9 => 30
    | 10 => 31
    | 11 => 30
    | 12 => 31
    | _ => 0

  fun stepYmd (y, m, d) =
    if d < refDaysInMonth (y, m) then (y, m, d + 1)
    else if m < 12 then (y, m + 1, 1)
    else (y + 1, 1, 1)

  (* Exhaustive verification of Neri-Schneider bijection across [-10000 .. +10000]
     plus contiguous brute-force 1-day stepping across BCE/0/CE and century boundaries. *)
  fun civilDateBijection () =
    let
      fun verifyYear y =
        if y > 10000 then true
        else
          let
            val leap = refIsLeap y
            val jan1 = ymd (y, 1, 1)
            val feb28 = ymd (y, 2, 28)
            val mar1 = ymd (y, 3, 1)
            val dec31 = ymd (y, 12, 31)
            val nextJan1 = ymd (y + 1, 1, 1)
            val okBasics =
              CivilDate.isLeapYear y = leap
              andalso CivilDate.daysInYear y = (if leap then 366 else 365)
              andalso CivilDate.daysInMonth (y, 2) = (if leap then 29 else 28)
              andalso CivilDate.toYmd jan1 = {year = y, month = 1, day = 1}
              andalso CivilDate.toYmd feb28 = {year = y, month = 2, day = 28}
              andalso CivilDate.toYmd mar1 = {year = y, month = 3, day = 1}
              andalso CivilDate.toYmd dec31 = {year = y, month = 12, day = 31}
              andalso CivilDate.diffDays (jan1, nextJan1) = (if leap then 366 else 365)
              andalso CivilDate.diffDays (dec31, nextJan1) = 1
              andalso CivilDate.diffDays (feb28, mar1) = (if leap then 2 else 1)
              andalso CivilDate.toOrdinal jan1 = {year = y, dayOfYear = 1}
              andalso CivilDate.toOrdinal dec31 = {year = y, dayOfYear = if leap then 366 else 365}
              andalso CivilDate.fromOrdinal {year = y, dayOfYear = 1} = jan1
              andalso CivilDate.fromOrdinal {year = y, dayOfYear = if leap then 366 else 365} = dec31
            val okFeb29 =
              if leap then
                let
                  val feb29 = ymd (y, 2, 29)
                in
                  CivilDate.toYmd feb29 = {year = y, month = 2, day = 29}
                  andalso CivilDate.diffDays (feb28, feb29) = 1
                  andalso CivilDate.diffDays (feb29, mar1) = 1
                  andalso CivilDate.toOrdinal feb29 = {year = y, dayOfYear = 60}
                  andalso CivilDate.fromOrdinal {year = y, dayOfYear = 60} = feb29
                end
              else
                CivilDate.fromYmdOpt {year = y, month = 2, day = 29} = NONE
          in
            okBasics andalso okFeb29 andalso verifyYear (y + 1)
          end

      (* Contiguous brute-force day-by-day sweep comparing Neri-Schneider, weekday,
         ordinal, and ISO week round-trips against stepYmd. *)
      fun sweepContiguous (startY, startM, startD, count) =
        let
          val rd0 = CivilDate.toRataDie (ymd (startY, startM, startD))
          val w0 = CivilDate.weekdayToIso (CivilDate.weekday (CivilDate.fromRataDie rd0))
          fun go (i, y, m, d) =
            if i >= count then true
            else
              let
                val rd = rd0 + i
                val cd = CivilDate.fromRataDie rd
                val expected = {year = y, month = m, day = d}
                val expectedDow = ((w0 - 1 + i) mod 7) + 1
                val iso = CivilDate.toIsoWeek cd
                val ok =
                  CivilDate.toYmd cd = expected
                  andalso CivilDate.fromYmd expected = cd
                  andalso CivilDate.weekdayToIso (CivilDate.weekday cd) = expectedDow
                  andalso CivilDate.fromOrdinal (CivilDate.toOrdinal cd) = cd
                  andalso CivilDate.fromIsoWeek iso = cd
                  andalso #weekday iso = CivilDate.weekday cd
                val (y', m', d') = stepYmd (y, m, d)
              in
                ok andalso go (i + 1, y', m', d')
              end
        in
          go (0, startY, startM, startD)
        end
    in
      check ("[-10000 .. +10000] year boundaries & leap days", verifyYear ~10000);
      check ("100,000-day contiguous sweep across BCE/0/CE", sweepContiguous (~136, 1, 1, 100000));
      check ("150,000-day contiguous sweep across 1800..2210", sweepContiguous (1800, 1, 1, 150000));
      check ("20,000-day contiguous sweep across 2380..2435", sweepContiguous (2380, 1, 1, 20000));
      check ("RD 0 = 0000-12-31", CivilDate.toYmd (CivilDate.fromRataDie 0) = {year = 0, month = 12, day = 31});
      check ("RD 1 = 0001-01-01", CivilDate.toYmd CivilDate.rataDieEpoch = {year = 1, month = 1, day = 1});
      check ("RD ~306 = 0000-02-29", CivilDate.toYmd (CivilDate.fromRataDie ~306) = {year = 0, month = 2, day = 29});
      check ("RD 719163 = 1970-01-01", CivilDate.toRataDie CivilDate.unixEpoch = 719163);
      check ("invalid dates return NONE",
        CivilDate.fromYmdOpt {year = 2026, month = 0, day = 1} = NONE
        andalso CivilDate.fromYmdOpt {year = 2026, month = 13, day = 1} = NONE
        andalso CivilDate.fromYmdOpt {year = 2026, month = 4, day = 31} = NONE
        andalso CivilDate.fromYmdOpt {year = 2026, month = 1, day = 0} = NONE
        andalso CivilDate.fromYmdOpt {year = 1900, month = 2, day = 29} = NONE);
      check ("fromYmd raises on invalid date",
        raisesCalendarError (fn () => CivilDate.fromYmd {year = 2100, month = 2, day = 29}))
    end

  fun civilDateIsoWeeksEpochsAndBounds () =
    let
      val maxInt = Option.valOf Int.maxInt
      val minInt = Option.valOf Int.minInt
    in
      check ("isoWeeksInYear 2004 = 53", CivilDate.isoWeeksInYear 2004 = 53);
      check ("isoWeeksInYear 2019 = 52", CivilDate.isoWeeksInYear 2019 = 52);
      check ("isoWeeksInYear 2020 = 53", CivilDate.isoWeeksInYear 2020 = 53);
      check ("isoWeeksInYear 2021 = 52", CivilDate.isoWeeksInYear 2021 = 52);
      check ("isoWeeksInYear 2026 = 53", CivilDate.isoWeeksInYear 2026 = 53);
      check ("2004-12-31 = 2004-W53-5",
        CivilDate.toIsoWeek (ymd (2004, 12, 31)) = {weekYear = 2004, week = 53, weekday = CivilDate.Fri});
      check ("2005-01-02 = 2004-W53-7",
        CivilDate.toIsoWeek (ymd (2005, 1, 2)) = {weekYear = 2004, week = 53, weekday = CivilDate.Sun});
      check ("2019-12-30 = 2020-W01-1",
        CivilDate.toIsoWeek (ymd (2019, 12, 30)) = {weekYear = 2020, week = 1, weekday = CivilDate.Mon});
      check ("2020-12-31 = 2020-W53-4",
        CivilDate.toIsoWeek (ymd (2020, 12, 31)) = {weekYear = 2020, week = 53, weekday = CivilDate.Thu});
      check ("2021-01-03 = 2020-W53-7",
        CivilDate.toIsoWeek (ymd (2021, 1, 3)) = {weekYear = 2020, week = 53, weekday = CivilDate.Sun});
      check ("2021-01-04 = 2021-W01-1",
        CivilDate.toIsoWeek (ymd (2021, 1, 4)) = {weekYear = 2021, week = 1, weekday = CivilDate.Mon});
      check ("2026-01-01 = 2026-W01-4",
        CivilDate.toIsoWeek (ymd (2026, 1, 1)) = {weekYear = 2026, week = 1, weekday = CivilDate.Thu});
      check ("2025-12-29 = 2026-W01-1",
        CivilDate.toIsoWeek (ymd (2025, 12, 29)) = {weekYear = 2026, week = 1, weekday = CivilDate.Mon});
      check ("minDate ISO week round-trip",
        CivilDate.fromIsoWeek (CivilDate.toIsoWeek CivilDate.minDate) = CivilDate.minDate);
      check ("maxDate ISO week round-trip",
        CivilDate.fromIsoWeek (CivilDate.toIsoWeek CivilDate.maxDate) = CivilDate.maxDate);
      check ("invalid ISO week 53 in 2021 raises",
        raisesCalendarError (fn () => CivilDate.fromIsoWeek {weekYear = 2021, week = 53, weekday = CivilDate.Mon}));
      check ("invalid ISO week 0 raises",
        raisesCalendarError (fn () => CivilDate.fromIsoWeek {weekYear = 2020, week = 0, weekday = CivilDate.Mon}));

      check ("1970-01-01 JDN = 2440588", CivilDate.toJdn CivilDate.unixEpoch = 2440588);
      check ("fromJdn 2440588 = unixEpoch", CivilDate.fromJdn 2440588 = CivilDate.unixEpoch);
      check ("1970-01-01 MJD = 40587", CivilDate.toMjd CivilDate.unixEpoch = 40587);
      check ("fromMjd 40587 = unixEpoch", CivilDate.fromMjd 40587 = CivilDate.unixEpoch);
      check ("1858-11-17 MJD = 0", CivilDate.toMjd (ymd (1858, 11, 17)) = 0);
      check ("toUnixDays/fromUnixDays",
        CivilDate.toUnixDays CivilDate.unixEpoch = 0
        andalso CivilDate.fromUnixDays ~1 = ymd (1969, 12, 31)
        andalso CivilDate.toUnixDays (ymd (1969, 12, 31)) = ~1);

      check ("minDate ymd", CivilDate.toYmd CivilDate.minDate = {year = ~1000000000, month = 1, day = 1});
      check ("maxDate ymd", CivilDate.toYmd CivilDate.maxDate = {year = 1000000000, month = 12, day = 31});
      check ("out-of-range RD raises CalendarError",
        raisesCalendarError (fn () => CivilDate.fromRataDie (CivilDate.toRataDie CivilDate.maxDate + 1))
        andalso raisesCalendarError (fn () => CivilDate.fromRataDie (CivilDate.toRataDie CivilDate.minDate - 1)));
      check ("extreme int bombs raise CalendarError cleanly",
        raisesCalendarError (fn () => CivilDate.fromRataDie maxInt)
        andalso raisesCalendarError (fn () => CivilDate.fromRataDie minInt)
        andalso raisesCalendarError (fn () => CivilDate.fromUnixDays maxInt)
        andalso raisesCalendarError (fn () => CivilDate.fromUnixDays minInt)
        andalso raisesCalendarError (fn () => CivilDate.fromJdn maxInt)
        andalso raisesCalendarError (fn () => CivilDate.fromJdn minInt)
        andalso raisesCalendarError (fn () => CivilDate.fromMjd maxInt)
        andalso raisesCalendarError (fn () => CivilDate.fromMjd minInt)
        andalso raisesCalendarError (fn () => CivilDate.addDays (CivilDate.unixEpoch, maxInt))
        andalso raisesCalendarError (fn () => CivilDate.addDays (CivilDate.unixEpoch, minInt))
        andalso raisesCalendarError (fn () => CivilDate.fromYmd {year = maxInt, month = 1, day = 1})
        andalso raisesCalendarError (fn () => CivilDate.fromYmd {year = minInt, month = 1, day = 1}));
      check ("weekdayFromIso/weekdayToIso",
        List.all (fn n => CivilDate.weekdayToIso (CivilDate.weekdayFromIso n) = n) [1, 2, 3, 4, 5, 6, 7]
        andalso raisesCalendarError (fn () => CivilDate.weekdayFromIso 0)
        andalso raisesCalendarError (fn () => CivilDate.weekdayFromIso 8))
    end

  fun civilDatePeriodsWeekdaysAndBasis () =
    let
      val d = ymd (2026, 12, 8) (* Tuesday *)
      val oneMonth = {years = 0, months = 1, weeks = 0, days = 0}
      val oneYear = {years = 1, months = 0, weeks = 0, days = 0}
      val maxInt = Option.valOf Int.maxInt
      val minInt = Option.valOf Int.minInt

      val diffPairs = [
        (ymd (2026, 1, 1), ymd (2026, 1, 1)),
        (ymd (2026, 1, 31), ymd (2026, 2, 28)),
        (ymd (2026, 1, 31), ymd (2026, 3, 1)),
        (ymd (2026, 1, 31), ymd (2026, 3, 30)),
        (ymd (2026, 1, 31), ymd (2026, 3, 31)),
        (ymd (2026, 3, 31), ymd (2026, 2, 28)),
        (ymd (2026, 3, 31), ymd (2026, 2, 27)),
        (ymd (2026, 3, 1), ymd (2026, 2, 28)),
        (ymd (2026, 3, 1), ymd (2026, 1, 31)),
        (ymd (2024, 2, 29), ymd (2025, 2, 28)),
        (ymd (2024, 2, 29), ymd (2025, 3, 1)),
        (ymd (2025, 3, 1), ymd (2024, 2, 29)),
        (ymd (~44, 3, 15), ymd (2026, 12, 8)),
        (ymd (2026, 12, 8), ymd (~44, 3, 15))
      ]

      fun checkDiffRoundTrip (a, b) =
        let
          val p = CivilDate.diffPeriod (a, b)
          val sameSign =
            case CivilDate.compare (a, b) of
              EQUAL => p = CivilDate.zeroPeriod
            | LESS => #years p >= 0 andalso #months p >= 0 andalso #weeks p = 0 andalso #days p >= 0
            | GREATER => #years p <= 0 andalso #months p <= 0 andalso #weeks p = 0 andalso #days p <= 0
        in
          sameSign andalso CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (a, p) = b
        end

      val basisDates = [
        CivilDate.minDate,
        ymd (~44, 3, 15),
        ymd (0, 2, 29),
        CivilDate.rataDieEpoch,
        CivilDate.unixEpoch,
        ymd (2026, 12, 8),
        ymd (9999, 12, 31),
        CivilDate.maxDate
      ]
      val westOffsetBasis =
        Date.date {
          year = 2026, month = Date.Dec, day = 8,
          hour = 23, minute = 30, second = 0,
          offset = SOME (Time.fromSeconds (IntInf.fromInt 18000)) (* 5h west of UTC *)
        }
    in
      check ("2026-12-08 is Tue", CivilDate.weekday d = CivilDate.Tue);
      check ("quarter",
        CivilDate.quarter (ymd (2026, 1, 1)) = 1
        andalso CivilDate.quarter (ymd (2026, 3, 31)) = 1
        andalso CivilDate.quarter (ymd (2026, 4, 1)) = 2
        andalso CivilDate.quarter (ymd (2026, 9, 30)) = 3
        andalso CivilDate.quarter d = 4);
      check ("month/quarter/year boundaries",
        CivilDate.startOfMonth d = ymd (2026, 12, 1)
        andalso CivilDate.endOfMonth d = ymd (2026, 12, 31)
        andalso CivilDate.isEndOfMonth (ymd (2024, 2, 29))
        andalso not (CivilDate.isEndOfMonth (ymd (2024, 2, 28)))
        andalso CivilDate.isEndOfMonth (ymd (2026, 2, 28))
        andalso CivilDate.startOfQuarter (ymd (2026, 5, 17)) = ymd (2026, 4, 1)
        andalso CivilDate.endOfQuarter (ymd (2026, 5, 17)) = ymd (2026, 6, 30)
        andalso CivilDate.startOfYear d = ymd (2026, 1, 1)
        andalso CivilDate.endOfYear d = ymd (2026, 12, 31));
      check ("weekday stepping",
        CivilDate.nextWeekday (d, CivilDate.Tue) = ymd (2026, 12, 15)
        andalso CivilDate.nextWeekday (d, CivilDate.Wed) = ymd (2026, 12, 9)
        andalso CivilDate.prevWeekday (d, CivilDate.Tue) = ymd (2026, 12, 1)
        andalso CivilDate.prevWeekday (d, CivilDate.Mon) = ymd (2026, 12, 7)
        andalso CivilDate.onOrAfterWeekday (d, CivilDate.Tue) = d
        andalso CivilDate.onOrAfterWeekday (d, CivilDate.Thu) = ymd (2026, 12, 10)
        andalso CivilDate.onOrBeforeWeekday (d, CivilDate.Tue) = d
        andalso CivilDate.onOrBeforeWeekday (d, CivilDate.Sun) = ymd (2026, 12, 6));
      check ("nthWeekdayOfMonth positive and negative",
        CivilDate.nthWeekdayOfMonth {year = 2026, month = 11, weekday = CivilDate.Thu, nth = 4} = ymd (2026, 11, 26)
        andalso CivilDate.nthWeekdayOfMonth {year = 2026, month = 5, weekday = CivilDate.Mon, nth = ~1} = ymd (2026, 5, 25)
        andalso CivilDate.nthWeekdayOfMonth {year = 2026, month = 8, weekday = CivilDate.Sat, nth = 5} = ymd (2026, 8, 29)
        andalso CivilDate.nthWeekdayOfMonth {year = 2026, month = 8, weekday = CivilDate.Sat, nth = ~5} = ymd (2026, 8, 1)
        andalso raisesCalendarError (fn () =>
          CivilDate.nthWeekdayOfMonth {year = 2026, month = 2, weekday = CivilDate.Mon, nth = 5})
        andalso raisesCalendarError (fn () =>
          CivilDate.nthWeekdayOfMonth {year = 2026, month = 2, weekday = CivilDate.Mon, nth = 0})
        andalso raisesCalendarError (fn () =>
          CivilDate.nthWeekdayOfMonth {year = 2026, month = 2, weekday = CivilDate.Mon, nth = ~6}));

      check ("roll_month_mode ConstrainEndOfMonth",
        CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (ymd (2026, 1, 31), oneMonth) = ymd (2026, 2, 28)
        andalso CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (ymd (2024, 1, 31), oneMonth) = ymd (2024, 2, 29)
        andalso CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (ymd (2024, 2, 29), oneYear) = ymd (2025, 2, 28));
      check ("roll_month_mode OverflowMonth",
        CivilDate.addPeriod CivilDate.OverflowMonth (ymd (2026, 1, 31), oneMonth) = ymd (2026, 3, 3)
        andalso CivilDate.addPeriod CivilDate.OverflowMonth (ymd (2024, 1, 31), oneMonth) = ymd (2024, 3, 2));
      check ("roll_month_mode PreserveEndOfMonth",
        CivilDate.addPeriod CivilDate.PreserveEndOfMonth (ymd (2026, 2, 28), oneMonth) = ymd (2026, 3, 31)
        andalso CivilDate.addPeriod CivilDate.PreserveEndOfMonth (ymd (2024, 2, 28), oneMonth) = ymd (2024, 3, 28)
        andalso CivilDate.addPeriod CivilDate.PreserveEndOfMonth (ymd (2024, 2, 29), oneMonth) = ymd (2024, 3, 31)
        andalso CivilDate.addPeriod CivilDate.PreserveEndOfMonth (ymd (2026, 1, 31), oneMonth) = ymd (2026, 2, 28)
        andalso CivilDate.addPeriod CivilDate.PreserveEndOfMonth (ymd (2026, 1, 30), oneMonth) = ymd (2026, 2, 28));
      check ("roll_month_mode RejectInvalidDay",
        raisesCalendarError (fn () =>
          CivilDate.addPeriod CivilDate.RejectInvalidDay (ymd (2026, 1, 31), oneMonth))
        andalso raisesCalendarError (fn () =>
          CivilDate.addPeriod CivilDate.RejectInvalidDay (ymd (2024, 2, 29), oneYear))
        andalso CivilDate.addPeriod CivilDate.RejectInvalidDay (ymd (2024, 2, 29), {years = 4, months = 0, weeks = 0, days = 0}) = ymd (2028, 2, 29)
        andalso CivilDate.addPeriod CivilDate.RejectInvalidDay (ymd (2026, 1, 28), oneMonth) = ymd (2026, 2, 28));
      check ("addPeriod weeks and days + overflow bombs",
        CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (ymd (2026, 1, 1), {years = 0, months = 0, weeks = 2, days = 3}) = ymd (2026, 1, 18)
        andalso raisesCalendarError (fn () =>
          CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (ymd (2026, 1, 1), {years = maxInt, months = 0, weeks = 0, days = 0}))
        andalso raisesCalendarError (fn () =>
          CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (ymd (2026, 1, 1), {years = 0, months = minInt, weeks = 0, days = 0})));
      check ("negatePeriod",
        CivilDate.negatePeriod {years = 1, months = ~2, weeks = 3, days = ~4} = {years = ~1, months = 2, weeks = ~3, days = 4}
        andalso raisesCalendarError (fn () => CivilDate.negatePeriod {years = minInt, months = 0, weeks = 0, days = 0}));
      check ("diffPeriod round-trip and uniform sign", List.all checkDiffRoundTrip diffPairs);
      check ("min/max/compare",
        CivilDate.min (ymd (2026, 1, 1), ymd (2026, 12, 31)) = ymd (2026, 1, 1)
        andalso CivilDate.max (ymd (2026, 1, 1), ymd (2026, 12, 31)) = ymd (2026, 12, 31)
        andalso CivilDate.compare (ymd (2026, 1, 1), ymd (2026, 12, 31)) = LESS);
      check ("Basis Date round-trip across entire range",
        List.all (fn x =>
          let
            val bd = CivilDate.toBasisDateUtc x
          in
            Date.offset bd = SOME Time.zeroTime
            andalso CivilDate.fromBasisDate bd = x
          end) basisDates);
      check ("Basis Date west-of-UTC offset keeps calendar reading",
        CivilDate.fromBasisDate westOffsetBasis = ymd (2026, 12, 8))
    end

  fun timeOfDayTests () =
    let
      val t = hmsn (14, 35, 49, 123456789)
      val grains = [
        (TimeOfDay.Hour, TimeOfDay.nanosPerHour),
        (TimeOfDay.Minute, TimeOfDay.nanosPerMinute),
        (TimeOfDay.Second, TimeOfDay.nanosPerSecond),
        (TimeOfDay.Millisecond, 1000000),
        (TimeOfDay.Microsecond, 1000),
        (TimeOfDay.Nanosecond, 1)
      ]
      val modes = [
        TimeOfDay.Trunc,
        TimeOfDay.Floor,
        TimeOfDay.Ceil,
        TimeOfDay.HalfEven,
        TimeOfDay.HalfExpand
      ]

      fun expectedRound (u, mode, ns) =
        let
          val q = ns div u
          val r = ns mod u
          val up =
            if r = 0 then false
            else
              case mode of
                TimeOfDay.Trunc => false
              | TimeOfDay.Floor => false
              | TimeOfDay.Ceil => true
              | TimeOfDay.HalfExpand => 2 * r >= u
              | TimeOfDay.HalfEven => 2 * r > u orelse (2 * r = u andalso q mod 2 = 1)
          val total = if up then (q + 1) * u else q * u
        in
          if total >= TimeOfDay.nanosPerDay then {time = TimeOfDay.midnight, dayCarry = 1}
          else {time = TimeOfDay.fromNanos total, dayCarry = 0}
        end

      fun testGrainMode ((g, u), m) =
        let
          (* Test exact multiple, even-halfway, odd-halfway, <half, >half, and midnight rollover! *)
          val half = u div 2
          val samples =
            if u = 1 then [0, 1, 123456789, TimeOfDay.nanosPerDay - 1]
            else
              [
                0,
                2 * u,
                2 * u + half,
                3 * u + half,
                2 * u + (if half > 1 then half - 1 else 0),
                2 * u + half + (if half > 0 then 1 else 0),
                TimeOfDay.nanosPerDay - u + half,
                TimeOfDay.nanosPerDay - 1
              ]
        in
          List.all (fn ns =>
            let
              val tod = TimeOfDay.fromNanos ns
              val res = TimeOfDay.round (g, m) tod
              val exp = expectedRound (u, m, ns)
            in
              res = exp
            end) samples
        end
    in
      check ("constants",
        TimeOfDay.nanosPerSecond = 1000000000
        andalso TimeOfDay.nanosPerMinute = 60000000000
        andalso TimeOfDay.nanosPerHour = 3600000000000
        andalso TimeOfDay.nanosPerDay = 86400000000000
        andalso TimeOfDay.toNanos TimeOfDay.midnight = 0
        andalso TimeOfDay.toNanos TimeOfDay.noon = 43200000000000
        andalso TimeOfDay.toNanos TimeOfDay.maxTime = 86399999999999);
      check ("fields & decomposition",
        TimeOfDay.hour t = 14
        andalso TimeOfDay.minute t = 35
        andalso TimeOfDay.second t = 49
        andalso TimeOfDay.millisecond t = 123
        andalso TimeOfDay.microsecond t = 123456
        andalso TimeOfDay.nanosecond t = 123456789
        andalso TimeOfDay.toHmsNano t = {hour = 14, minute = 35, second = 49, nanosecond = 123456789}
        andalso TimeOfDay.fromSeconds 43200 = TimeOfDay.noon);
      check ("validation & options",
        TimeOfDay.fromNanosOpt ~1 = NONE
        andalso TimeOfDay.fromNanosOpt TimeOfDay.nanosPerDay = NONE
        andalso raisesCalendarError (fn () => TimeOfDay.fromNanos ~1)
        andalso raisesCalendarError (fn () => TimeOfDay.fromNanos TimeOfDay.nanosPerDay)
        andalso raisesCalendarError (fn () => TimeOfDay.fromSeconds 86400)
        andalso raisesCalendarError (fn () => TimeOfDay.fromHms {hour = 23, minute = 60, second = 0})
        andalso raisesCalendarError (fn () => TimeOfDay.fromHmsNano {hour = 0, minute = 0, second = 60, nanosecond = 0})
        andalso TimeOfDay.fromHmsNanoOpt {hour = 0, minute = 0, second = 0, nanosecond = 1000000000} = NONE);
      check ("addNanosWrap positive and negative carries",
        TimeOfDay.addNanosWrap (TimeOfDay.midnight, IntInf.fromInt ~1) = {time = TimeOfDay.maxTime, dayCarry = ~1}
        andalso TimeOfDay.addNanosWrap (TimeOfDay.midnight, IntInf.fromInt (~TimeOfDay.nanosPerDay)) = {time = TimeOfDay.midnight, dayCarry = ~1}
        andalso TimeOfDay.addNanosWrap (TimeOfDay.midnight, IntInf.fromInt (~TimeOfDay.nanosPerDay - 1)) = {time = TimeOfDay.maxTime, dayCarry = ~2}
        andalso TimeOfDay.addNanosWrap (TimeOfDay.maxTime, IntInf.fromInt 1) = {time = TimeOfDay.midnight, dayCarry = 1}
        andalso TimeOfDay.addNanosWrap (TimeOfDay.noon, IntInf.* (IntInf.fromInt 5, IntInf.fromInt TimeOfDay.nanosPerDay)) = {time = TimeOfDay.noon, dayCarry = 5});
      check ("diffNanos and compare/min/max",
        TimeOfDay.diffNanos (TimeOfDay.midnight, TimeOfDay.noon) = TimeOfDay.nanosPerDay div 2
        andalso TimeOfDay.diffNanos (TimeOfDay.noon, TimeOfDay.midnight) = ~(TimeOfDay.nanosPerDay div 2)
        andalso TimeOfDay.compare (TimeOfDay.midnight, TimeOfDay.noon) = LESS
        andalso TimeOfDay.min (TimeOfDay.noon, TimeOfDay.maxTime) = TimeOfDay.noon
        andalso TimeOfDay.max (TimeOfDay.noon, TimeOfDay.maxTime) = TimeOfDay.maxTime);
      check ("truncate across all 6 grains",
        TimeOfDay.truncate TimeOfDay.Hour t = hms (14, 0, 0)
        andalso TimeOfDay.truncate TimeOfDay.Minute t = hms (14, 35, 0)
        andalso TimeOfDay.truncate TimeOfDay.Second t = hms (14, 35, 49)
        andalso TimeOfDay.truncate TimeOfDay.Millisecond t = hmsn (14, 35, 49, 123000000)
        andalso TimeOfDay.truncate TimeOfDay.Microsecond t = hmsn (14, 35, 49, 123456000)
        andalso TimeOfDay.truncate TimeOfDay.Nanosecond t = t);
      check ("round across all 6 grains x 5 modes including midnight carry",
        List.all (fn gu => List.all (fn m => testGrainMode (gu, m)) modes) grains);
      check ("explicit HalfEven vs HalfExpand tie-breaking",
        TimeOfDay.round (TimeOfDay.Hour, TimeOfDay.HalfEven) (hms (22, 30, 0)) = {time = hms (22, 0, 0), dayCarry = 0}
        andalso TimeOfDay.round (TimeOfDay.Hour, TimeOfDay.HalfExpand) (hms (22, 30, 0)) = {time = hms (23, 0, 0), dayCarry = 0}
        andalso TimeOfDay.round (TimeOfDay.Hour, TimeOfDay.HalfEven) (hms (23, 30, 0)) = {time = TimeOfDay.midnight, dayCarry = 1}
        andalso TimeOfDay.round (TimeOfDay.Second, TimeOfDay.Ceil) (hmsn (23, 59, 59, 1)) = {time = TimeOfDay.midnight, dayCarry = 1})
    end

  fun dateTimeDurationPlainAndInstant () =
    let
      val a = DateTime.durationFromDaysNanos (2, 123456789)
      val b = DateTime.durationFromNanos (IntInf.fromInt ~1)
      val c = DateTime.durationFromSeconds (IntInf.fromInt 90061)
      val z = DateTime.zeroDuration
      val bigBomb = IntInf.* (IntInf.fromInt (Option.valOf Int.maxInt), IntInf.fromInt TimeOfDay.nanosPerDay)

      val p1 = DateTime.makePlain (ymd (2026, 12, 31), hmsn (23, 59, 59, 500000000))
      val p2 = DateTime.plainAddDuration (p1, DateTime.durationFromMillis (IntInf.fromInt 1500))

      val j2000 = utcInstant (2000, 1, 1, 12, 0, 0, 0)
      val preEpoch = utcInstant (1969, 12, 31, 23, 59, 59, 500000000)
      val bt = Time.fromMicroseconds (IntInf.fromInt 1700000000123456)
      val instNow = DateTime.now ()
    in
      check ("duration Abelian group laws",
        DateTime.durationAdd (a, z) = a
        andalso DateTime.durationAdd (z, a) = a
        andalso DateTime.durationAdd (a, b) = DateTime.durationAdd (b, a)
        andalso DateTime.durationAdd (DateTime.durationAdd (a, b), c) = DateTime.durationAdd (a, DateTime.durationAdd (b, c))
        andalso DateTime.durationAdd (a, DateTime.durationNeg a) = z
        andalso DateTime.durationAdd (b, DateTime.durationNeg b) = z
        andalso DateTime.durationSub (a, b) = DateTime.durationAdd (a, DateTime.durationNeg b)
        andalso DateTime.durationToDaysNanos b = (~1, TimeOfDay.nanosPerDay - 1)
        andalso DateTime.durationToTotalNanos b = IntInf.fromInt ~1
        andalso DateTime.durationAbs b = DateTime.durationFromNanos (IntInf.fromInt 1)
        andalso DateTime.durationScale (c, ~3) = DateTime.durationNeg (DateTime.durationAdd (c, DateTime.durationAdd (c, c)))
        andalso DateTime.compareDuration (b, z) = LESS
        andalso Real.== (DateTime.durationToSecondsReal (DateTime.durationFromMillis (IntInf.fromInt 1500)), 1.5));
      check ("duration overflow bombs raise CalendarError",
        raisesCalendarError (fn () => DateTime.durationFromNanos (IntInf.* (bigBomb, IntInf.fromInt 2)))
        andalso raisesCalendarError (fn () => DateTime.durationScale (DateTime.durationFromDaysNanos (Option.valOf Int.maxInt, 0), 2)));
      check ("duration Basis Time round-trip",
        DateTime.durationToBasisTime (DateTime.durationFromBasisTime bt) = bt);

      check ("plain zero-division projection and duration arithmetic",
        DateTime.plainDate p1 = ymd (2026, 12, 31)
        andalso DateTime.plainTime p1 = hmsn (23, 59, 59, 500000000)
        andalso DateTime.plainDate p2 = ymd (2027, 1, 1)
        andalso DateTime.plainTime p2 = hms (0, 0, 1)
        andalso DateTime.plainDiff (p1, p2) = DateTime.durationFromMillis (IntInf.fromInt 1500)
        andalso DateTime.plainDiff (p2, p1) = DateTime.durationFromMillis (IntInf.fromInt ~1500)
        andalso DateTime.plainAddDuration (p2, DateTime.plainDiff (p2, p1)) = p1
        andalso DateTime.comparePlain (p1, p2) = LESS
        andalso DateTime.plainAddPeriod CivilDate.ConstrainEndOfMonth (
          DateTime.makePlain (ymd (2026, 1, 31), hms (9, 30, 0)),
          {years = 0, months = 1, weeks = 0, days = 0}) = DateTime.makePlain (ymd (2026, 2, 28), hms (9, 30, 0)));

      check ("instant epoch conversions (positive and negative)",
        DateTime.instantToEpochNanos DateTime.unixEpochInstant = IntInf.fromInt 0
        andalso DateTime.instantToEpochSeconds DateTime.unixEpochInstant = (IntInf.fromInt 0, 0)
        andalso DateTime.instantToEpochMillis DateTime.unixEpochInstant = IntInf.fromInt 0
        andalso DateTime.instantToEpochSeconds preEpoch = (IntInf.fromInt ~1, 500000000)
        andalso DateTime.instantFromEpochSeconds (IntInf.fromInt ~1, 500000000) = preEpoch
        andalso DateTime.instantToEpochMillis preEpoch = IntInf.fromInt ~500
        andalso DateTime.instantFromEpochMillis (IntInf.fromInt ~500) = preEpoch
        andalso DateTime.instantFromEpochNanos (DateTime.instantToEpochNanos preEpoch) = preEpoch);
      check ("instant ISO east-of-UTC offset conversions",
        DateTime.instantFromOffsetPlain (DateTime.makePlain (ymd (2026, 12, 8), hms (10, 30, 0)), 3600)
          = utcInstant (2026, 12, 8, 9, 30, 0, 0)
        andalso DateTime.instantFromOffsetPlain (DateTime.makePlain (ymd (2026, 12, 8), hms (4, 30, 0)), ~18000)
          = utcInstant (2026, 12, 8, 9, 30, 0, 0)
        andalso DateTime.instantToOffsetPlain (utcInstant (2026, 12, 8, 9, 30, 0, 0), 3600)
          = DateTime.makePlain (ymd (2026, 12, 8), hms (10, 30, 0)));
      check ("instant JD and MJD (J2000.0 and Unix epoch)",
        Real.== (DateTime.instantToJulianDate j2000, 2451545.0)
        andalso DateTime.instantFromJulianDate 2451545.0 = j2000
        andalso Real.== (DateTime.instantToJulianDate DateTime.unixEpochInstant, 2440587.5)
        andalso DateTime.instantFromJulianDate 2440587.5 = DateTime.unixEpochInstant
        andalso Real.== (DateTime.instantToModifiedJulianDate DateTime.unixEpochInstant, 40587.0)
        andalso DateTime.instantFromModifiedJulianDate 40587.0 = DateTime.unixEpochInstant
        andalso raisesCalendarError (fn () => DateTime.instantFromJulianDate (0.0 / 0.0))
        andalso raisesCalendarError (fn () => DateTime.instantFromJulianDate Real.posInf)
        andalso raisesCalendarError (fn () => DateTime.instantFromJulianDate 1.0e300)
        andalso raisesCalendarError (fn () => DateTime.instantFromModifiedJulianDate ~1.0e300));
      check ("instant Basis Time and now ()",
        DateTime.instantToBasisTime (DateTime.instantFromBasisTime bt) = bt
        andalso DateTime.compareInstant (DateTime.unixEpochInstant, instNow) = LESS)
    end

  fun leapSecondTableTests () =
    let
      val path = "/usr/share/zoneinfo/leap-seconds.list"
      val content =
        let
          val ins = TextIO.openIn path
          val text = TextIO.inputAll ins
          val () = TextIO.closeIn ins
        in
          text
        end
      val hostTable = DateTime.parseLeapSecondsList content
      val hostEntries = DateTime.leapEntries hostTable
      val embeddedEntries = DateTime.leapEntries DateTime.defaultIersLeapTable
      val tbl = DateTime.defaultIersLeapTable

      val beforeLeap = utcInstant (2016, 12, 31, 23, 59, 59, 0)
      val atLeapEnd = utcInstant (2017, 1, 1, 0, 0, 0, 0)
      val afterLeap = utcInstant (2017, 1, 1, 0, 0, 1, 0)
      val y1970 = utcInstant (1970, 1, 1, 0, 0, 0, 0)
      val y1971End = utcInstant (1971, 12, 31, 23, 59, 59, 0)
      val y1972Start = utcInstant (1972, 1, 1, 0, 0, 0, 0)
      val y1972After = utcInstant (1972, 1, 1, 0, 0, 1, 0)
      val y2000 = utcInstant (2000, 1, 1, 0, 0, 0, 0)
      val y2026 = utcInstant (2026, 12, 8, 0, 0, 0, 0)

      val leapDays =
        List.map (fn e => CivilDate.addDays (#effectiveDate e, ~1)) (List.tl embeddedEntries)
    in
      check ("embedded table has 28 entries (1972-01-01 base + 27 leap seconds)",
        List.length embeddedEntries = 28);
      check ("embedded table matches /usr/share/zoneinfo/leap-seconds.list entry-for-entry",
        embeddedEntries = hostEntries);
      check ("isLeapSecondUtc true on all 27 historical leap days",
        List.all (fn d => DateTime.isLeapSecondUtc (tbl, d)) leapDays);
      check ("isLeapSecondUtc false on 1971-12-31 and non-leap days",
        not (DateTime.isLeapSecondUtc (tbl, ymd (1971, 12, 31)))
        andalso not (DateTime.isLeapSecondUtc (tbl, ymd (1972, 7, 1)))
        andalso not (DateTime.isLeapSecondUtc (tbl, ymd (2017, 1, 1)))
        andalso not (DateTime.isLeapSecondUtc (tbl, ymd (2026, 12, 31))));
      check ("taiMinusUtcSeconds across history",
        DateTime.taiMinusUtcSeconds (tbl, y1970) = 0
        andalso DateTime.taiMinusUtcSeconds (tbl, y1971End) = 0
        andalso DateTime.taiMinusUtcSeconds (tbl, y1972Start) = 10
        andalso DateTime.taiMinusUtcSeconds (tbl, utcInstant (1972, 6, 30, 23, 59, 59, 0)) = 10
        andalso DateTime.taiMinusUtcSeconds (tbl, utcInstant (1972, 7, 1, 0, 0, 0, 0)) = 11
        andalso DateTime.taiMinusUtcSeconds (tbl, beforeLeap) = 36
        andalso DateTime.taiMinusUtcSeconds (tbl, atLeapEnd) = 37
        andalso DateTime.taiMinusUtcSeconds (tbl, y2026) = 37);
      check ("elapsedSiNanos across 2016-12-31 leap second (3s SI vs 2s civil)",
        DateTime.elapsedSiNanos tbl (beforeLeap, afterLeap) = IntInf.fromInt 3000000000
        andalso DateTime.elapsedSiNanos tbl (afterLeap, beforeLeap) = IntInf.fromInt ~3000000000
        andalso DateTime.elapsedSiNanos tbl (beforeLeap, atLeapEnd) = IntInf.fromInt 2000000000
        andalso DateTime.elapsedSiNanos tbl (atLeapEnd, afterLeap) = IntInf.fromInt 1000000000
        andalso DateTime.durationToTotalNanos (DateTime.instantDiff (beforeLeap, afterLeap)) = IntInf.fromInt 2000000000);
      check ("elapsedSiNanos across 1972-01-01 base has no bogus 10s jump",
        DateTime.elapsedSiNanos tbl (y1971End, y1972After) = IntInf.fromInt 2000000000);
      check ("elapsedSiNanos across 1972..2017 adds exactly 27 leap seconds",
        IntInf.- (
          DateTime.elapsedSiNanos tbl (y1972Start, atLeapEnd),
          DateTime.durationToTotalNanos (DateTime.instantDiff (y1972Start, atLeapEnd)))
          = IntInf.fromInt 27000000000);
      check ("elapsedSiNanos additivity across 1970 -> 1972 -> 2000 -> 2017 -> 2026",
        IntInf.+ (
          IntInf.+ (DateTime.elapsedSiNanos tbl (y1970, y1972Start), DateTime.elapsedSiNanos tbl (y1972Start, y2000)),
          IntInf.+ (DateTime.elapsedSiNanos tbl (y2000, atLeapEnd), DateTime.elapsedSiNanos tbl (atLeapEnd, y2026)))
          = DateTime.elapsedSiNanos tbl (y1970, y2026));
      check ("parseLeapSecondsList rejects invalid inputs and DoS-length tokens",
        raisesCalendarError (fn () => DateTime.parseLeapSecondsList "# comments only\n")
        andalso raisesCalendarError (fn () => DateTime.parseLeapSecondsList "2272060801 10\n")
        andalso raisesCalendarError (fn () => DateTime.parseLeapSecondsList "2287785600 11\n2272060800 10\n")
        andalso raisesCalendarError (fn () => DateTime.parseLeapSecondsList "notanumber 10\n")
        andalso raisesCalendarError (fn () =>
          DateTime.parseLeapSecondsList (CharVector.tabulate (200, fn _ => #"9") ^ " 10\n"))
        andalso raisesCalendarError (fn () =>
          DateTime.parseLeapSecondsList ("2272060800 " ^ CharVector.tabulate (200, fn _ => #"9") ^ "\n")));
      let
        val minI = Option.valOf Int.minInt
        val maxI = Option.valOf Int.maxInt
        val minIStr = "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt minI))
        val maxIStr = IntInf.toString (IntInf.fromInt maxI)
        val extremeTbl = DateTime.parseLeapSecondsList (
          "2272060800 " ^ minIStr ^ "\n2287785600 " ^ maxIStr ^ "\n")
        val tBefore = utcInstant (1972, 6, 30, 23, 59, 59, 999999999)
        val tExact = utcInstant (1972, 7, 1, 0, 0, 0, 0)
        val tAfter = utcInstant (1972, 7, 1, 0, 0, 1, 0)
        val expectedExtremeDelta =
          IntInf.+ (
            IntInf.fromInt 1,
            IntInf.* (IntInf.- (IntInf.fromInt maxI, IntInf.fromInt minI), IntInf.fromInt 1000000000))
      in
        check ("elapsedSiNanos exact O(log n) boundaries and IntInf delta without Overflow",
          DateTime.elapsedSiNanos tbl (utcInstant (1970, 1, 1, 0, 0, 0, 0), utcInstant (1971, 1, 1, 0, 0, 0, 0))
            = DateTime.durationToTotalNanos (DateTime.instantDiff (utcInstant (1970, 1, 1, 0, 0, 0, 0), utcInstant (1971, 1, 1, 0, 0, 0, 0)))
          andalso DateTime.elapsedSiNanos tbl (tBefore, tExact) = IntInf.fromInt 1000000001
          andalso DateTime.elapsedSiNanos tbl (tExact, tAfter) = IntInf.fromInt 1000000000
          andalso DateTime.elapsedSiNanos extremeTbl (tBefore, tExact) = expectedExtremeDelta)
      end
    end

  fun calAstroTests () =
    let
      fun approx (eps, a, b) = Real.abs (a - b) <= eps
      val dt2000 = CalAstro.deltaTSeconds 2000.0
      val dt1900 = CalAstro.deltaTSeconds 1900.0
      val dt1950 = CalAstro.deltaTSeconds 1950.0
      val dt2050 = CalAstro.deltaTSeconds 2050.0
      val dtNeg600 = CalAstro.deltaTSeconds ~600.0
      val dt2200 = CalAstro.deltaTSeconds 2200.0
      val jde2000 = CalAstro.utToJde CalAstro.j2000
      val utBack = CalAstro.jdeToUt jde2000
      val nm0 = CalAstro.newMoonJdeForK 0
      val eq2024 = CalAstro.solarLongitudeNear (CalAstro.rdToJdUt (CivilDate.toRataDie (ymd (2024, 3, 20))), 0.0)
      val lonAtEq = CalAstro.solarLongitudeDeg eq2024
      val rd2000 = CivilDate.toRataDie (ymd (2000, 1, 1))
    in
      check ("CalAstro.deltaTSeconds reference values",
        approx (1.0e~9, dt2000, 63.86)
        andalso approx (1.0e~9, dt1900, ~2.79)
        andalso approx (1.0e~9, dt1950, 29.07)
        andalso Real.isFinite dt2050
        andalso Real.isFinite dtNeg600
        andalso Real.isFinite dt2200);
      check ("CalAstro.utToJde / jdeToUt round-trip",
        approx (1.0e~6, utBack, CalAstro.j2000)
        andalso approx (1.0e~9, jde2000 - CalAstro.j2000, dt2000 / 86400.0));
      check ("CalAstro.rdToJdUt / jdUtToRdFloor",
        CalAstro.jdUtToRdFloor (CalAstro.rdToJdUt rd2000 + 0.5) = rd2000);
      check ("CalAstro.solarLongitudeNear / newMoonJdeForK",
        (lonAtEq < 1.0e~6 orelse lonAtEq > 360.0 - 1.0e~6)
        andalso approx (1.0, nm0, CalAstro.newMoonEpochJde)
        andalso approx (1.0e~9, CalAstro.newMoonAtOrAfter (nm0 - 1.0), nm0)
        andalso approx (1.0e~9, CalAstro.newMoonBefore (nm0 + 1.0), nm0)
        andalso CalAstro.newMoonBefore nm0 < nm0);
      let
        val mTiny = CalAstro.modPos (~1.0e~20, 360.0)
        val m360Tiny = CalAstro.mod360 (~1.0e~20)
        val mNegZero = CalAstro.modPos (~0.0, 360.0)
        val mNan = CalAstro.modPos (0.0 / 0.0, 360.0)
      in
        check ("CalAstro.modPos / mod360 IEEE-754 strict [0, m) and canonical +0.0",
          Real.== (mTiny, 0.0)
          andalso not (Real.signBit mTiny)
          andalso mTiny < 360.0
          andalso Real.== (m360Tiny, 0.0)
          andalso Real.== (mNegZero, 0.0)
          andalso not (Real.signBit mNegZero)
          andalso Real.isNan mNan)
      end
    end

  val tests =
    Test.describe "calendar/civil_time"
      [Test.it "civil-date-bijection" civilDateBijection,
       Test.it "civil-date-iso-weeks-epochs-bounds" civilDateIsoWeeksEpochsAndBounds,
       Test.it "civil-date-periods-weekdays-basis" civilDatePeriodsWeekdaysAndBasis,
       Test.it "time-of-day" timeOfDayTests,
       Test.it "date-time-duration-plain-instant" dateTimeDurationPlainAndInstant,
       Test.it "iers-leap-seconds" leapSecondTableTests,
       Test.it "cal-astro" calAstroTests]
end

structure CalendarCivilTimeTestsMain =
  Main (struct val name = "calendar/civil_time" val tests = CalendarCivilTimeTests.tests end)
val () = CalendarCivilTimeTestsMain.main ()
