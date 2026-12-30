(* libraries: test/unit calendar *)
(* Unit tests for CalendarSeries: polymorphic pivot-table grouping, missing-bucket
   gap filling across Gregorian/Fiscal/Hebrew/Islamic calendars, OHLC resampling,
   rolling windows, as-of joins, and multi-scale hierarchical calendar ticks
   (docs/plans/lib/calendar.md, M10). *)
structure CalendarSeriesPivotTests =
struct
  val check = Expect.that

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun sumInts (v : int CalendarSeries.timed vector) : int =
    Vector.foldl (fn (obs, acc) => acc + #value obs) 0 v

  fun sumReals (v : real CalendarSeries.timed vector) : real =
    Vector.foldl (fn (obs, acc) => acc + #value obs) 0.0 v

  fun isStrictlyAscendingTicks (tks : CalendarSeries.axis_tick list) : bool =
    let
      fun go [] = true
        | go [_] = true
        | go (a :: (rest as b :: _)) =
            Real.isFinite (#value a)
            andalso Real.isFinite (#value b)
            andalso #value a < #value b
            andalso go rest
    in
      go tks
    end

  fun majorTicks (tks : CalendarSeries.axis_tick list) : CalendarSeries.axis_tick list =
    List.filter #major tks

  fun hasSubstring (needle : string, hay : string) : bool =
    let
      val nLen = String.size needle
      val hLen = String.size hay
      fun loop i =
        if i + nLen > hLen then false
        else if String.substring (hay, i, nLen) = needle then true
        else loop (i + 1)
    in
      if nLen = 0 then true else loop 0
    end

  fun testGroupAndAggregateGregorian () =
    let
      val emptyRes =
        CalendarSeries.groupByBucket
          {system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainMonth}
          (Vector.fromList ([] : int CalendarSeries.timed list))

      (* Unsorted input with duplicate date to test stability within bucket *)
      val obs = Vector.fromList [
        {date = ymd (2026, 3, 10), value = 30},
        {date = ymd (2026, 1, 20), value = 11},
        {date = ymd (2025, 12, 15), value = 1},
        {date = ymd (2026, 1, 5), value = 12},
        {date = ymd (2026, 1, 20), value = 13},
        {date = ymd (2026, 3, 2), value = 31}
      ]
      val grouped =
        CalendarSeries.groupByBucket
          {system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainMonth}
          obs
      val qAgg =
        CalendarSeries.aggregateByBucket
          {system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainQuarter, reduce = sumInts}
          obs
    in
      check ("empty groupByBucket returns empty vector", Vector.length emptyRes = 0);
      check ("groupByBucket emits 3 sorted monthly buckets", Vector.length grouped = 3);
      let
        val (b0, g0) = Vector.sub (grouped, 0)
        val (b1, g1) = Vector.sub (grouped, 1)
        val (b2, g2) = Vector.sub (grouped, 2)
        val p0 = CalendarSystem.bucketParts b0
        val p1 = CalendarSystem.bucketParts b1
        val p2 = CalendarSystem.bucketParts b2
      in
        check ("bucket keys strictly chronologically ordered",
          CalendarSystem.compareBucket (b0, b1) = LESS
          andalso CalendarSystem.compareBucket (b1, b2) = LESS
          andalso #year p0 = 2025 andalso #index p0 = 12
          andalso #year p1 = 2026 andalso #index p1 = 1
          andalso #year p2 = 2026 andalso #index p2 = 3);
        check ("intra-bucket original insertion order preserved stably",
          Vector.length g0 = 1 andalso #value (Vector.sub (g0, 0)) = 1
          andalso Vector.length g1 = 3
          andalso #value (Vector.sub (g1, 0)) = 11
          andalso #value (Vector.sub (g1, 1)) = 12
          andalso #value (Vector.sub (g1, 2)) = 13
          andalso Vector.length g2 = 2
          andalso #value (Vector.sub (g2, 0)) = 30
          andalso #value (Vector.sub (g2, 1)) = 31)
      end;
      check ("aggregateByBucket sums quarterly values",
        Vector.length qAgg = 2
        andalso #2 (Vector.sub (qAgg, 0)) = 1
        andalso #2 (Vector.sub (qAgg, 1)) = 97)
    end

  fun testMultiCalendarBucketsAndFill () =
    let
      (* 1. Gregorian across year boundary *)
      val gregSparse =
        CalendarSeries.aggregateByBucket
          {system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainMonth, reduce = sumInts}
          (Vector.fromList [
            {date = ymd (2025, 11, 10), value = 100},
            {date = ymd (2026, 2, 15), value = 200}
          ])
      val gregFilled =
        CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = 10} gregSparse

      (* 2. Retail Fiscal 4-4-5 calendar *)
      val fiscalSys = CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {
        pattern = (4, 4, 5),
        endMonth = 1,
        lastWeekday = CivilDate.Sat
      })
      val fiscSparse =
        CalendarSeries.aggregateByBucket
          {system = fiscalSys, grain = CalendarSystem.GrainMonth, reduce = sumInts}
          (Vector.fromList [
            {date = ymd (2026, 2, 10), value = 10},
            {date = ymd (2026, 6, 15), value = 50}
          ])
      val fiscFilled =
        CalendarSeries.fillMissingBuckets {default = fn _ => ~1, maxBuckets = 24} fiscSparse
      fun allAdjacent (v : (CalendarSystem.bucket * 'a) vector) : bool =
        let
          val n = Vector.length v
          fun loop i =
            if i + 1 >= n then true
            else
              let
                val r1 = CalendarSystem.bucketRange (#1 (Vector.sub (v, i)))
                val r2 = CalendarSystem.bucketRange (#1 (Vector.sub (v, i + 1)))
              in
                DateRange.adjacent (r1, r2) andalso loop (i + 1)
              end
        in
          loop 0
        end

      (* 3. Hebrew leap year 5784: Shevat -> Adar I -> Adar II -> Nisan *)
      val shevat5784 = CalendarSystem.toCivilDate {
        system = CalendarSystem.Hebrew, era = 1, year = 5784,
        month = 11, isLeapMonth = false, day = 15
      }
      val nisan5784 = CalendarSystem.toCivilDate {
        system = CalendarSystem.Hebrew, era = 1, year = 5784,
        month = 1, isLeapMonth = false, day = 15
      }
      val hebSparse =
        CalendarSeries.aggregateByBucket
          {system = CalendarSystem.Hebrew, grain = CalendarSystem.GrainMonth, reduce = sumInts}
          (Vector.fromList [
            {date = nisan5784, value = 40},
            {date = shevat5784, value = 10}
          ])
      val hebFilled =
        CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = 10} hebSparse

      (* 4. Islamic Tabular Civil: Shaban (8) -> Ramadan (9) -> Shawwal (10) *)
      val shaban = CalendarSystem.toCivilDate {
        system = CalendarSystem.IslamicTabularCivil, era = 1, year = 1447,
        month = 8, isLeapMonth = false, day = 10
      }
      val shawwal = CalendarSystem.toCivilDate {
        system = CalendarSystem.IslamicTabularCivil, era = 1, year = 1447,
        month = 10, isLeapMonth = false, day = 10
      }
      val islSparse =
        CalendarSeries.aggregateByBucket
          {system = CalendarSystem.IslamicTabularCivil, grain = CalendarSystem.GrainMonth, reduce = sumInts}
          (Vector.fromList [
            {date = shaban, value = 8},
            {date = shawwal, value = 10}
          ])
      val islFilled =
        CalendarSeries.fillMissingBuckets {default = fn _ => 99, maxBuckets = 10} islSparse

      (* 5. Bomb / cap tests *)
      val bombSparse = Vector.fromList [
        (CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainDay) (ymd (1, 1, 1)), 1),
        (CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainDay) (ymd (9999, 12, 31)), 2)
      ]
      val mixedSys = Vector.fromList [
        (CalendarSystem.bucketOf (CalendarSystem.Gregorian, CalendarSystem.GrainMonth) (ymd (2026, 1, 1)), 1),
        (CalendarSystem.bucketOf (CalendarSystem.Hebrew, CalendarSystem.GrainMonth) (ymd (2026, 2, 1)), 2)
      ]
    in
      check ("Gregorian gap fill spans 4 months with 0 defaults",
        Vector.length gregFilled = 4
        andalso #2 (Vector.sub (gregFilled, 0)) = 100
        andalso #2 (Vector.sub (gregFilled, 1)) = 0
        andalso #2 (Vector.sub (gregFilled, 2)) = 0
        andalso #2 (Vector.sub (gregFilled, 3)) = 200
        andalso allAdjacent gregFilled);

      check ("Fiscal 4-4-5 gap fill preserves exact contiguous adjacency",
        Vector.length fiscFilled >= 4
        andalso #2 (Vector.sub (fiscFilled, 0)) = 10
        andalso #2 (Vector.sub (fiscFilled, Vector.length fiscFilled - 1)) = 50
        andalso allAdjacent fiscFilled);

      check ("Hebrew leap year 5784 fills Adar I -> Adar II between Shevat and Nisan",
        Vector.length hebFilled = 4
        andalso allAdjacent hebFilled
        andalso #index (CalendarSystem.bucketParts (#1 (Vector.sub (hebFilled, 0)))) = 11
        andalso #index (CalendarSystem.bucketParts (#1 (Vector.sub (hebFilled, 1)))) = 12
        andalso not (#isLeap (CalendarSystem.bucketParts (#1 (Vector.sub (hebFilled, 1)))))
        andalso #index (CalendarSystem.bucketParts (#1 (Vector.sub (hebFilled, 2)))) = 13
        andalso #isLeap (CalendarSystem.bucketParts (#1 (Vector.sub (hebFilled, 2))))
        andalso #index (CalendarSystem.bucketParts (#1 (Vector.sub (hebFilled, 3)))) = 1
        andalso #2 (Vector.sub (hebFilled, 0)) = 10
        andalso #2 (Vector.sub (hebFilled, 1)) = 0
        andalso #2 (Vector.sub (hebFilled, 2)) = 0
        andalso #2 (Vector.sub (hebFilled, 3)) = 40);

      check ("Islamic Tabular Civil fills Ramadan between Shaban and Shawwal",
        Vector.length islFilled = 3
        andalso allAdjacent islFilled
        andalso #index (CalendarSystem.bucketParts (#1 (Vector.sub (islFilled, 1)))) = 9
        andalso #2 (Vector.sub (islFilled, 1)) = 99);

      check ("fillMissingBuckets empty input stays empty",
        Vector.length (CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = 0} (Vector.fromList [])) = 0);

      check ("fillMissingBuckets enforces maxBuckets and DoS caps pre-allocation",
        raisesCalendarError (fn () => CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = ~1} gregSparse)
        andalso raisesCalendarError (fn () => CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = 3} gregSparse)
        andalso raisesCalendarError (fn () => CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = 100} bombSparse)
        andalso raisesCalendarError (fn () => CalendarSeries.fillMissingBuckets {default = fn _ => 0, maxBuckets = 10} mixedSys))
    end

  fun testOhlcByBucket () =
    let
      (* Unsorted trades with same-day ties in Jan, single negative-price bar in Feb *)
      val trades = Vector.fromList [
        {date = ymd (2026, 1, 20), value = (105.0, 40.0)},
        {date = ymd (2026, 1, 5), value = (100.0, 10.0)},
        {date = ymd (2026, 1, 5), value = (112.0, 20.0)},
        {date = ymd (2026, 1, 12), value = (95.0, 30.0)},
        {date = ymd (2026, 1, 20), value = (108.0, 50.0)},
        {date = ymd (2026, 2, 3), value = (~37.5, 5.0)}
      ]
      val bars =
        CalendarSeries.ohlcByBucket {
          system = CalendarSystem.Gregorian,
          grain = CalendarSystem.GrainMonth,
          price = #1,
          volume = #2
        } trades
    in
      check ("ohlcByBucket produces 2 monthly bars", Vector.length bars = 2);
      let
        val b0 = Vector.sub (bars, 0)
        val b1 = Vector.sub (bars, 1)
      in
        check ("Jan OHLCV matches chronological open/high/low/close/volume/count",
          approx (1.0e~12, #openVal b0, 100.0)
          andalso approx (1.0e~12, #highVal b0, 112.0)
          andalso approx (1.0e~12, #lowVal b0, 95.0)
          andalso approx (1.0e~12, #closeVal b0, 108.0)
          andalso approx (1.0e~12, #volume b0, 150.0)
          andalso #count b0 = 5
          andalso #range b0 = CalendarSystem.bucketRange (#bucket b0));
        check ("Feb negative-price single-trade bar exact",
          approx (1.0e~12, #openVal b1, ~37.5)
          andalso approx (1.0e~12, #highVal b1, ~37.5)
          andalso approx (1.0e~12, #lowVal b1, ~37.5)
          andalso approx (1.0e~12, #closeVal b1, ~37.5)
          andalso approx (1.0e~12, #volume b1, 5.0)
          andalso #count b1 = 1)
      end;
      check ("empty ohlcByBucket returns empty vector",
        Vector.length (CalendarSeries.ohlcByBucket {
          system = CalendarSystem.Gregorian,
          grain = CalendarSystem.GrainDay,
          price = fn x => x,
          volume = fn _ => 1.0
        } (Vector.fromList [])) = 0);
      let
        val nanVal = 0.0 / 0.0
        val nanFirst = Vector.fromList [
          {date = ymd (2026, 3, 1), value = (nanVal, 1.0)},
          {date = ymd (2026, 3, 2), value = (10.0, 2.0)},
          {date = ymd (2026, 3, 3), value = (20.0, 3.0)}
        ]
        val nanMid = Vector.fromList [
          {date = ymd (2026, 3, 1), value = (10.0, 2.0)},
          {date = ymd (2026, 3, 2), value = (nanVal, 1.0)},
          {date = ymd (2026, 3, 3), value = (20.0, 3.0)}
        ]
        val bNanFirst = Vector.sub (CalendarSeries.ohlcByBucket {
          system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainMonth,
          price = #1, volume = #2
        } nanFirst, 0)
        val bNanMid = Vector.sub (CalendarSeries.ohlcByBucket {
          system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainMonth,
          price = #1, volume = #2
        } nanMid, 0)
      in
        check ("ohlcByBucket handles NaN symmetrically regardless of position",
          approx (1.0e~12, #highVal bNanFirst, 20.0)
          andalso approx (1.0e~12, #lowVal bNanFirst, 10.0)
          andalso approx (1.0e~12, #highVal bNanMid, 20.0)
          andalso approx (1.0e~12, #lowVal bNanMid, 10.0))
      end
    end

  fun testRollingWindows () =
    let
      (* Dates: Jan 1 (10), Jan 2 (20), Jan 5 (30), Jan 6 (40), Jan 10 (50) *)
      val obs = Vector.fromList [
        {date = ymd (2026, 1, 5), value = 30.0},
        {date = ymd (2026, 1, 1), value = 10.0},
        {date = ymd (2026, 1, 10), value = 50.0},
        {date = ymd (2026, 1, 2), value = 20.0},
        {date = ymd (2026, 1, 6), value = 40.0}
      ]
      val roll5d =
        CalendarSeries.rollingWindowDays {windowDays = 5, reduce = sumReals} obs
      (* Expected 5-day inclusive [d-4..d]:
         Jan 1: [Jan 1] = 10
         Jan 2: [Jan 1, Jan 2] = 30
         Jan 5: [Jan 1, Jan 2, Jan 5] = 60 (diff(Jan 1, Jan 5) = 4 < 5)
         Jan 6: [Jan 2, Jan 5, Jan 6] = 90 (diff(Jan 1, Jan 6) = 5 excluded!)
         Jan 10: [Jan 6, Jan 10] = 90 (diff(Jan 5, Jan 10) = 5 excluded!) *)
      val roll1d =
        CalendarSeries.rollingWindowDays {windowDays = 1, reduce = sumReals}
          (Vector.fromList [
            {date = ymd (2026, 1, 1), value = 3.0},
            {date = ymd (2026, 1, 1), value = 4.0},
            {date = ymd (2026, 1, 2), value = 5.0}
          ])
      val roll3c =
        CalendarSeries.rollingWindowCount {windowSize = 3, reduce = sumReals} obs
      (* Sorted values: 10, 20, 30, 40, 50 -> rolling 3-count sums: 10, 30, 60, 90, 120 *)
    in
      check ("rollingWindowDays 5-day inclusive trailing window exact",
        Vector.length roll5d = 5
        andalso #date (Vector.sub (roll5d, 0)) = ymd (2026, 1, 1) andalso approx (1.0e~12, #value (Vector.sub (roll5d, 0)), 10.0)
        andalso #date (Vector.sub (roll5d, 1)) = ymd (2026, 1, 2) andalso approx (1.0e~12, #value (Vector.sub (roll5d, 1)), 30.0)
        andalso #date (Vector.sub (roll5d, 2)) = ymd (2026, 1, 5) andalso approx (1.0e~12, #value (Vector.sub (roll5d, 2)), 60.0)
        andalso #date (Vector.sub (roll5d, 3)) = ymd (2026, 1, 6) andalso approx (1.0e~12, #value (Vector.sub (roll5d, 3)), 90.0)
        andalso #date (Vector.sub (roll5d, 4)) = ymd (2026, 1, 10) andalso approx (1.0e~12, #value (Vector.sub (roll5d, 4)), 90.0));

      check ("rollingWindowDays windowDays=1 includes earlier same-day obs",
        approx (1.0e~12, #value (Vector.sub (roll1d, 0)), 3.0)
        andalso approx (1.0e~12, #value (Vector.sub (roll1d, 1)), 7.0)
        andalso approx (1.0e~12, #value (Vector.sub (roll1d, 2)), 5.0));

      check ("rollingWindowCount windowSize=3 trailing sums exact",
        Vector.length roll3c = 5
        andalso approx (1.0e~12, #value (Vector.sub (roll3c, 0)), 10.0)
        andalso approx (1.0e~12, #value (Vector.sub (roll3c, 1)), 30.0)
        andalso approx (1.0e~12, #value (Vector.sub (roll3c, 2)), 60.0)
        andalso approx (1.0e~12, #value (Vector.sub (roll3c, 3)), 90.0)
        andalso approx (1.0e~12, #value (Vector.sub (roll3c, 4)), 120.0));

      check ("rolling windows reject non-positive sizes",
        raisesCalendarError (fn () => CalendarSeries.rollingWindowDays {windowDays = 0, reduce = sumReals} obs)
        andalso raisesCalendarError (fn () => CalendarSeries.rollingWindowDays {windowDays = ~2, reduce = sumReals} obs)
        andalso raisesCalendarError (fn () => CalendarSeries.rollingWindowCount {windowSize = 0, reduce = sumReals} obs)
        andalso raisesCalendarError (fn () => CalendarSeries.rollingWindowCount {windowSize = ~1, reduce = sumReals} obs))
    end

  fun testAsOfJoin () =
    let
      val lefts = Vector.fromList [
        {date = ymd (2026, 1, 1), value = "L0"},
        {date = ymd (2026, 1, 5), value = "L1"},
        {date = ymd (2026, 1, 7), value = "L2"},
        {date = ymd (2026, 1, 12), value = "L3"}
      ]
      val rights = Vector.fromList [
        {date = ymd (2026, 1, 5), value = 100},
        {date = ymd (2026, 1, 5), value = 101},
        {date = ymd (2026, 1, 10), value = 200}
      ]
      val jUnbounded = CalendarSeries.asOfJoin {maxStaleDays = NONE} (lefts, rights)
      val jStale2 = CalendarSeries.asOfJoin {maxStaleDays = SOME 2} (lefts, rights)
      val jExact = CalendarSeries.asOfJoin {maxStaleDays = SOME 0} (lefts, rights)

      (* Unsorted lefts and rights preserve left output order *)
      val leftsUnsorted = Vector.fromList [
        {date = ymd (2026, 1, 12), value = "L3"},
        {date = ymd (2026, 1, 1), value = "L0"},
        {date = ymd (2026, 1, 7), value = "L2"}
      ]
      val rightsUnsorted = Vector.fromList [
        {date = ymd (2026, 1, 10), value = 200},
        {date = ymd (2026, 1, 5), value = 101}
      ]
      val jUnsorted = CalendarSeries.asOfJoin {maxStaleDays = SOME 2} (leftsUnsorted, rightsUnsorted)
    in
      check ("asOfJoin unbounded matches latest right <= left date",
        Vector.length jUnbounded = 4
        andalso #right (Vector.sub (jUnbounded, 0)) = NONE
        andalso #right (Vector.sub (jUnbounded, 1)) = SOME 101
        andalso #right (Vector.sub (jUnbounded, 2)) = SOME 101
        andalso #right (Vector.sub (jUnbounded, 3)) = SOME 200);

      check ("asOfJoin respects maxStaleDays = SOME 2 and SOME 0",
        #right (Vector.sub (jStale2, 0)) = NONE
        andalso #right (Vector.sub (jStale2, 1)) = SOME 101
        andalso #right (Vector.sub (jStale2, 2)) = SOME 101
        andalso #right (Vector.sub (jStale2, 3)) = SOME 200
        andalso #right (Vector.sub (jExact, 1)) = SOME 101
        andalso #right (Vector.sub (jExact, 2)) = NONE
        andalso #right (Vector.sub (jExact, 3)) = NONE);

      check ("asOfJoin with unsorted inputs preserves left indices",
        Vector.length jUnsorted = 3
        andalso #left (Vector.sub (jUnsorted, 0)) = "L3" andalso #right (Vector.sub (jUnsorted, 0)) = SOME 200
        andalso #left (Vector.sub (jUnsorted, 1)) = "L0" andalso #right (Vector.sub (jUnsorted, 1)) = NONE
        andalso #left (Vector.sub (jUnsorted, 2)) = "L2" andalso #right (Vector.sub (jUnsorted, 2)) = SOME 101);

      check ("asOfJoin rejects negative maxStaleDays",
        raisesCalendarError (fn () => CalendarSeries.asOfJoin {maxStaleDays = SOME ~1} (lefts, rights)))
    end

  fun testAutoTicks () =
    let
      val loc = CalendarFormat.enUsLocale

      (* Date ticks across scales *)
      val tDecades = CalendarSeries.autoDateTicks {
        system = CalendarSystem.Gregorian, locale = loc,
        first = ymd (1970, 1, 1), last = ymd (2030, 1, 1), targetCount = 6
      }
      val tCrossYearMonth = CalendarSeries.autoDateTicks {
        system = CalendarSystem.Gregorian, locale = loc,
        first = ymd (2025, 10, 1), last = ymd (2026, 4, 1), targetCount = 7
      }
      val tDaily = CalendarSeries.autoDateTicks {
        system = CalendarSystem.Gregorian, locale = loc,
        first = ymd (2026, 1, 28), last = ymd (2026, 2, 6), targetCount = 8
      }
      val tSingle = CalendarSeries.autoDateTicks {
        system = CalendarSystem.Gregorian, locale = loc,
        first = ymd (2026, 6, 15), last = ymd (2026, 6, 15), targetCount = 5
      }
      val tJapanese = CalendarSeries.autoDateTicks {
        system = CalendarSystem.Japanese, locale = loc,
        first = ymd (2018, 1, 1), last = ymd (2022, 12, 31), targetCount = 5
      }
      val tHebrew = CalendarSeries.autoDateTicks {
        system = CalendarSystem.Hebrew, locale = loc,
        first = ymd (2024, 1, 1), last = ymd (2024, 6, 30), targetCount = 6
      }

      val crossMajors = majorTicks tCrossYearMonth
      val has2025 = List.exists (fn tk => hasSubstring ("2025", #label tk)) crossMajors
      val has2026 = List.exists (fn tk => hasSubstring ("2026", #label tk)) crossMajors
      val hasConcise = List.exists (fn tk => not (hasSubstring ("2025", #label tk)) andalso not (hasSubstring ("2026", #label tk))) crossMajors

      (* Instant ticks: intraday and sub-second *)
      val iStart = DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (2026, 3, 1), TimeOfDay.fromHms {hour = 21, minute = 0, second = 0}))
      val iStop = DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (2026, 3, 2), TimeOfDay.fromHms {hour = 6, minute = 0, second = 0}))
      val tIntraday = CalendarSeries.autoInstantTicks {
        zone = TimeZone.fixedOffset 3600, locale = loc,
        start = iStart, stop = iStop, targetCount = 6
      }
      val iSubStart = DateTime.instantFromEpochMillis (IntInf.fromInt 1700000000000)
      val iSubStop = DateTime.instantFromEpochMillis (IntInf.fromInt 1700000001000)
      val tSubSec = CalendarSeries.autoInstantTicks {
        zone = TimeZone.utc, locale = loc,
        start = iSubStart, stop = iSubStop, targetCount = 5
      }

      (* Business-day ticks: short compressed window & full year *)
      val tBizShort = CalendarSeries.autoBusinessDayTicks {
        calendar = BusinessCalendar.isoWeekends, locale = loc,
        first = ymd (2026, 1, 5), last = ymd (2026, 1, 16), targetCount = 10
      }
      val tBizYear = CalendarSeries.autoBusinessDayTicks {
        calendar = BusinessCalendar.target2, locale = loc,
        first = ymd (2026, 1, 1), last = ymd (2026, 12, 31), targetCount = 6
      }
    in
      check ("decade date ticks ascending and non-empty",
        List.length (majorTicks tDecades) >= 4
        andalso isStrictlyAscendingTicks tDecades);

      check ("cross-year monthly ticks emit hierarchical year transitions and concise interior labels",
        List.length crossMajors >= 5
        andalso isStrictlyAscendingTicks tCrossYearMonth
        andalso has2025 andalso has2026 andalso hasConcise);

      check ("daily ticks strictly ascending with >= 5 majors",
        List.length (majorTicks tDaily) >= 5
        andalso isStrictlyAscendingTicks tDaily);

      check ("single-day date tick produces 1 major tick at Unix day coordinate",
        List.length tSingle = 1
        andalso approx (1.0e~9, #value (List.hd tSingle), Real.fromInt (CivilDate.toUnixDays (ymd (2026, 6, 15)))));

      check ("Japanese and Hebrew non-Gregorian autoDateTicks produce valid ticks",
        List.length (majorTicks tJapanese) >= 3
        andalso isStrictlyAscendingTicks tJapanese
        andalso List.exists (fn tk => hasSubstring ("Reiwa", #label tk)) (majorTicks tJapanese)
        andalso List.length (majorTicks tHebrew) >= 4
        andalso isStrictlyAscendingTicks tHebrew);

      check ("instant ticks handle intraday across midnight and sub-second spans",
        List.length (majorTicks tIntraday) >= 3
        andalso isStrictlyAscendingTicks tIntraday
        andalso List.length (majorTicks tSubSec) >= 3
        andalso isStrictlyAscendingTicks tSubSec);

      check ("business-day ticks compress 2 weeks into slots 0..9 and span full year cleanly",
        List.length (majorTicks tBizShort) >= 5
        andalso isStrictlyAscendingTicks tBizShort
        andalso #value (List.last (majorTicks tBizShort)) <= 9.0 + 1.0e~9
        andalso List.length (majorTicks tBizYear) >= 4
        andalso isStrictlyAscendingTicks tBizYear);

      let
        val ams = TimeZone.fromPosixTz ("Europe/Amsterdam", "CET-1CEST,M3.5.0,M10.5.0/3")
        fun utcI (y, m, d, hh, mm, ss) =
          DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (y, m, d), TimeOfDay.fromHms {hour = hh, minute = mm, second = ss}))
        val foldAtSec = Real.fromLargeInt (#1 (DateTime.instantToEpochSeconds (utcI (2026, 10, 25, 1, 0, 0))))
        val foldEndSec = Real.fromLargeInt (#1 (DateTime.instantToEpochSeconds (utcI (2026, 10, 25, 2, 0, 0))))
        (* 1. Spanning both fold hours 00:30Z..02:30Z *)
        val tFoldSpan = CalendarSeries.autoInstantTicks {
          zone = ams, locale = loc,
          start = utcI (2026, 10, 25, 0, 30, 0),
          stop = utcI (2026, 10, 25, 2, 30, 0),
          targetCount = 6
        }
        val foldSpanMajors = majorTicks tFoldSpan
        (* 2. Strictly inside second fold hour 01:05Z..01:55Z *)
        val tFoldSecond = CalendarSeries.autoInstantTicks {
          zone = ams, locale = loc,
          start = utcI (2026, 10, 25, 1, 5, 0),
          stop = utcI (2026, 10, 25, 1, 55, 0),
          targetCount = 5
        }
        val foldSecondMajors = majorTicks tFoldSecond
        (* 3. Straddling the exact fold jump 00:50Z (02:50+02) .. 01:15Z (02:15+01) *)
        val tFoldStraddle = CalendarSeries.autoInstantTicks {
          zone = ams, locale = loc,
          start = utcI (2026, 10, 25, 0, 50, 0),
          stop = utcI (2026, 10, 25, 1, 15, 0),
          targetCount = 4
        }
        val foldStraddleMajors = majorTicks tFoldStraddle
        (* 4. Near CivilDate.maxDate *)
        val tMaxInst = CalendarSeries.autoInstantTicks {
          zone = TimeZone.utc, locale = loc,
          start = DateTime.instantFromUtcPlain (DateTime.makePlain (CivilDate.maxDate, TimeOfDay.fromHms {hour = 23, minute = 55, second = 0})),
          stop = DateTime.instantFromUtcPlain (DateTime.makePlain (CivilDate.maxDate, TimeOfDay.fromHms {hour = 23, minute = 59, second = 59})),
          targetCount = 5
        }
        val tMaxDate = CalendarSeries.autoDateTicks {
          system = CalendarSystem.Gregorian, locale = loc,
          first = CivilDate.addDays (CivilDate.maxDate, ~11),
          last = CivilDate.maxDate,
          targetCount = 2
        }
        (* 5. Multi-year BCE descending era alignment: 47 BCE .. 10 BCE -> 40 BCE, 30 BCE, 20 BCE, 10 BCE *)
        val tBce = CalendarSeries.autoDateTicks {
          system = CalendarSystem.Gregorian, locale = loc,
          first = ymd (~46, 1, 1), last = ymd (~9, 1, 1), targetCount = 4
        }
        val bceLabels = List.map #label (majorTicks tBce)
      in
        check ("autoInstantTicks preserves both occurrences of DST fall-back folds (spanning, interior, straddling)",
          isStrictlyAscendingTicks tFoldSpan
          andalso List.exists (fn tk => #value tk < foldAtSec) foldSpanMajors
          andalso List.exists (fn tk => #value tk >= foldAtSec andalso #value tk < foldEndSec) foldSpanMajors
          andalso isStrictlyAscendingTicks tFoldSecond
          andalso List.length foldSecondMajors >= 3
          andalso List.all (fn tk => #value tk >= foldAtSec andalso #value tk < foldEndSec) foldSecondMajors
          andalso isStrictlyAscendingTicks tFoldStraddle
          andalso List.exists (fn tk => #value tk < foldAtSec) foldStraddleMajors
          andalso List.exists (fn tk => #value tk >= foldAtSec) foldStraddleMajors);
        check ("autoInstantTicks and autoDateTicks survive CivilDate.maxDate boundary cleanly",
          List.length (majorTicks tMaxInst) >= 2
          andalso isStrictlyAscendingTicks tMaxInst
          andalso List.length (majorTicks tMaxDate) >= 2
          andalso isStrictlyAscendingTicks tMaxDate);
        check ("autoDateTicks aligns multi-year BCE ticks to round decade boundaries",
          isStrictlyAscendingTicks tBce
          andalso bceLabels = ["40 BCE", "30 BCE", "20 BCE", "10 BCE"])
      end
    end

  val tests =
    Test.describe "calendar/series_pivot"
      [Test.it "group-and-aggregate-gregorian" testGroupAndAggregateGregorian,
       Test.it "fill-missing-buckets-multi-calendar-and-dos" testMultiCalendarBucketsAndFill,
       Test.it "ohlc-by-bucket" testOhlcByBucket,
       Test.it "rolling-windows" testRollingWindows,
       Test.it "as-of-join" testAsOfJoin,
       Test.it "auto-date-instant-business-ticks" testAutoTicks]
end

structure CalendarSeriesPivotTestsMain =
  Main (struct val name = "calendar/series_pivot" val tests = CalendarSeriesPivotTests.tests end)
val () = CalendarSeriesPivotTestsMain.main ()
