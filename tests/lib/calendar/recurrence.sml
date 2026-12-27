(* libraries: test/unit calendar *)
(* Bounded RFC 5545 RRULE parser, serializer, and schedule iterator tests
   (docs/plans/lib/calendar.md, M8). *)
structure CalendarRecurrenceTests =
struct
  val check = Expect.that

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun parseFormatRoundTrip () =
    let
      val sampleStrings = [
        "FREQ=DAILY",
        "FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE,FR;WKST=SU",
        "FREQ=MONTHLY;BYMONTH=3,6,9,12;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1",
        "FREQ=MONTHLY;COUNT=12;BYDAY=3MO,-1FR",
        "FREQ=MONTHLY;UNTIL=20271231;BYMONTHDAY=1,-1",
        "FREQ=YEARLY;BYMONTH=11;BYDAY=4TH",
        "FREQ=YEARLY;INTERVAL=2;BYDAY=1MO,-1FR;BYSETPOS=1,-1",
        "FREQ=DAILY;COUNT=0"
      ]

      val reordered =
        CalendarRecurrence.parseRrule "BYDAY=3MO,-1FR;COUNT=12;FREQ=MONTHLY"

      val roundTripsOk =
        List.all (fn s =>
          let
            val r1 = CalendarRecurrence.parseRrule s
            val fmt = CalendarRecurrence.toRruleString r1
            val r2 = CalendarRecurrence.parseRrule fmt
          in
            r1 = r2 andalso fmt = s
          end) sampleStrings

      val rWithPrefix = CalendarRecurrence.parseRrule "  rrule:freq=monthly;byday=+2tu,-1fr;until=2026-12-31  "
      val rWithUntilDt = CalendarRecurrence.parseRrule "RRULE:FREQ=DAILY;UNTIL=20260615T235959Z"

      val invalidStrings = [
        "",
        "   ",
        "RRULE:",
        "INTERVAL=2",
        "FREQ=HOURLY",
        "FREQ=DAILY;",
        "FREQ=DAILY;;INTERVAL=2",
        "FREQ=DAILY;FREQ=WEEKLY",
        "FREQ=DAILY;INTERVAL=0",
        "FREQ=DAILY;INTERVAL=-1",
        "FREQ=DAILY;COUNT=-1",
        "FREQ=DAILY;COUNT=5;UNTIL=20261231",
        "FREQ=DAILY;UNTIL=20260229",
        "FREQ=DAILY;UNTIL=notadate",
        "FREQ=DAILY;BYMONTH=0",
        "FREQ=DAILY;BYMONTH=13",
        "FREQ=MONTHLY;BYMONTHDAY=0",
        "FREQ=MONTHLY;BYMONTHDAY=32",
        "FREQ=MONTHLY;BYMONTHDAY=-32",
        "FREQ=MONTHLY;BYDAY=0MO",
        "FREQ=MONTHLY;BYDAY=54MO",
        "FREQ=DAILY;BYDAY=1MO",
        "FREQ=WEEKLY;BYDAY=-1FR",
        "FREQ=MONTHLY;BYSETPOS=0",
        "FREQ=MONTHLY;BYSETPOS=367",
        "FREQ=DAILY;WKST=XX",
        "FREQ=DAILY;FOO=BAR"
      ]
    in
      check ("Canonical parseRrule/toRruleString round-trips and reordered key normalization",
        roundTripsOk
        andalso CalendarRecurrence.toRruleString reordered = "FREQ=MONTHLY;COUNT=12;BYDAY=3MO,-1FR");
      check ("Optional RRULE: prefix, case-insensitivity, +ordinal, ISO and DATE-TIME UNTIL",
        #freq rWithPrefix = CalendarRecurrence.Monthly
        andalso #byDay rWithPrefix = [
          {nth = SOME 2, weekday = CivilDate.Tue},
          {nth = SOME ~1, weekday = CivilDate.Fri}
        ]
        andalso #until rWithPrefix = SOME (ymd (2026, 12, 31))
        andalso #until rWithUntilDt = SOME (ymd (2026, 6, 15)));
      check ("Malformed and invalid RRULE inputs are rejected",
        List.all (fn s => raisesCalendarError (fn () => CalendarRecurrence.parseRrule s)) invalidStrings)
    end

  fun rfc5545ExpansionAndFiltering () =
    let
      val lim = CalendarRecurrence.defaultLimits

      (* 1. Last weekday of every quarter across 2024..2026. *)
      val quarterLastWdRule =
        CalendarRecurrence.parseRrule "FREQ=MONTHLY;BYMONTH=3,6,9,12;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1"
      val quarterSched = {
        dtStart = ymd (2024, 1, 1),
        rrule = quarterLastWdRule,
        rDates = [],
        exDates = []
      }
      val quarterDates =
        CalendarRecurrence.occurrencesBetween lim (
          quarterSched,
          DateRange.closed (ymd (2024, 1, 1), ymd (2026, 12, 31)))

      (* 2. 3rd Monday and last Friday of each month (3MO,-1FR). *)
      val nthDaySched = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=MONTHLY;BYDAY=3MO,-1FR",
        rDates = [],
        exDates = []
      }
      val nthDayDates = CalendarRecurrence.takeOccurrences lim (nthDaySched, 6)

      (* 3. BYMONTHDAY=-1 across leap 2024 and non-leap 2025 February. *)
      val eomSched = {
        dtStart = ymd (2024, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=MONTHLY;BYMONTHDAY=-1",
        rDates = [],
        exDates = []
      }
      val eomDates =
        CalendarRecurrence.occurrencesBetween lim (
          eomSched,
          DateRange.closed (ymd (2024, 1, 1), ymd (2025, 3, 31)))

      (* 4. Monthly starting on Jan 31 skips months without 31 days (RFC 5545). *)
      val jan31Sched = {
        dtStart = ymd (2026, 1, 31),
        rrule = CalendarRecurrence.defaultRrule CalendarRecurrence.Monthly,
        rDates = [],
        exDates = []
      }
      val jan31Dates = CalendarRecurrence.takeOccurrences lim (jan31Sched, 5)

      (* 5. Friday the 13th in 2026 via Monthly BYMONTHDAY=13;BYDAY=FR. *)
      val fri13Sched = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=MONTHLY;BYMONTHDAY=13;BYDAY=FR",
        rDates = [],
        exDates = []
      }
      val fri13Dates =
        CalendarRecurrence.occurrencesBetween lim (
          fri13Sched,
          DateRange.closed (ymd (2026, 1, 1), ymd (2026, 12, 31)))

      (* 6. Classic RFC 5545 WKST=SU vs WKST=MO divergence on WEEKLY INTERVAL=2. *)
      val wkstSuDates =
        CalendarRecurrence.takeOccurrences lim ({
          dtStart = ymd (1997, 8, 5),
          rrule = CalendarRecurrence.parseRrule "FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,SU;WKST=SU",
          rDates = [],
          exDates = []
        }, 4)
      val wkstMoDates =
        CalendarRecurrence.takeOccurrences lim ({
          dtStart = ymd (1997, 8, 5),
          rrule = CalendarRecurrence.parseRrule "FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,SU;WKST=MO",
          rDates = [],
          exDates = []
        }, 4)

      (* 7. Yearly BYDAY: month-scoped (with BYMONTH) vs year-scoped (without BYMONTH). *)
      val thanksgivingDates =
        CalendarRecurrence.takeOccurrences lim ({
          dtStart = ymd (2024, 1, 1),
          rrule = CalendarRecurrence.parseRrule "FREQ=YEARLY;BYMONTH=11;BYDAY=4TH",
          rDates = [],
          exDates = []
        }, 3)
      val yearScopedDates =
        CalendarRecurrence.takeOccurrences lim ({
          dtStart = ymd (2026, 1, 1),
          rrule = CalendarRecurrence.parseRrule "FREQ=YEARLY;BYDAY=1MO,-1FR",
          rDates = [],
          exDates = []
        }, 4)
      val yearlySetPosDates =
        CalendarRecurrence.takeOccurrences lim ({
          dtStart = ymd (2026, 1, 1),
          rrule = CalendarRecurrence.parseRrule "FREQ=YEARLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1,-1",
          rDates = [],
          exDates = []
        }, 4)
    in
      check ("Last weekday of every quarter 2024..2026 (BYMONTH + BYDAY + BYSETPOS=-1)",
        quarterDates = [
          ymd (2024, 3, 29), ymd (2024, 6, 28), ymd (2024, 9, 30), ymd (2024, 12, 31),
          ymd (2025, 3, 31), ymd (2025, 6, 30), ymd (2025, 9, 30), ymd (2025, 12, 31),
          ymd (2026, 3, 31), ymd (2026, 6, 30), ymd (2026, 9, 30), ymd (2026, 12, 31)
        ]);

      check ("Monthly BYDAY=3MO,-1FR chronological expansion",
        nthDayDates = [
          ymd (2026, 1, 19), ymd (2026, 1, 30),
          ymd (2026, 2, 16), ymd (2026, 2, 27),
          ymd (2026, 3, 16), ymd (2026, 3, 27)
        ]);

      check ("BYMONTHDAY=-1 handles leap 2024-02-29 and non-leap 2025-02-28",
        List.nth (eomDates, 1) = ymd (2024, 2, 29)
        andalso List.nth (eomDates, 13) = ymd (2025, 2, 28)
        andalso List.length eomDates = 15);

      check ("Monthly dtStart=Jan 31 skips shorter months",
        jan31Dates = [
          ymd (2026, 1, 31), ymd (2026, 3, 31), ymd (2026, 5, 31),
          ymd (2026, 7, 31), ymd (2026, 8, 31)
        ]);

      check ("Friday the 13th in 2026 via BYMONTHDAY=13;BYDAY=FR",
        fri13Dates = [ymd (2026, 2, 13), ymd (2026, 3, 13), ymd (2026, 11, 13)]);

      check ("WKST=SU vs WKST=MO divergence on WEEKLY INTERVAL=2",
        wkstSuDates = [ymd (1997, 8, 5), ymd (1997, 8, 17), ymd (1997, 8, 19), ymd (1997, 8, 31)]
        andalso wkstMoDates = [ymd (1997, 8, 5), ymd (1997, 8, 10), ymd (1997, 8, 19), ymd (1997, 8, 24)]);

      check ("Yearly month-scoped vs year-scoped BYDAY and BYSETPOS",
        thanksgivingDates = [ymd (2024, 11, 28), ymd (2025, 11, 27), ymd (2026, 11, 26)]
        andalso yearScopedDates = [
          ymd (2026, 1, 5), ymd (2026, 12, 25),
          ymd (2027, 1, 4), ymd (2027, 12, 31)
        ]
        andalso yearlySetPosDates = [
          ymd (2026, 1, 1), ymd (2026, 12, 31),
          ymd (2027, 1, 1), ymd (2027, 12, 31)
        ])
    end

  fun rdateExdateCountUntilAndQueries () =
    let
      val lim = CalendarRecurrence.defaultLimits

      (* COUNT=5 with EXDATE on 3rd occurrence yields 4 RRULE dates, plus RDATE merged & deduped,
         with EXDATE suppressing both RRULE and RDATE. *)
      val schedCount = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=DAILY;COUNT=5",
        rDates = [ymd (2026, 1, 2), ymd (2026, 1, 3), ymd (2026, 1, 10)],
        exDates = [ymd (2026, 1, 3)]
      }
      val allCount = CalendarRecurrence.takeOccurrences lim (schedCount, 20)

      val schedUntil = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=DAILY;INTERVAL=2;UNTIL=20260107",
        rDates = [ymd (2026, 1, 4), ymd (2026, 1, 20)],
        exDates = [ymd (2026, 1, 5)]
      }
      val allUntil = CalendarRecurrence.takeOccurrences lim (schedUntil, 20)
      val subRange =
        CalendarRecurrence.occurrencesBetween lim (
          schedUntil,
          DateRange.closed (ymd (2026, 1, 3), ymd (2026, 1, 15)))
    in
      check ("COUNT enforced before EXDATE, RDATE merged/deduped, EXDATE overrides RDATE",
        allCount = [
          ymd (2026, 1, 1), ymd (2026, 1, 2), ymd (2026, 1, 4),
          ymd (2026, 1, 5), ymd (2026, 1, 10)
        ]);

      check ("Inclusive UNTIL with RDATE/EXDATE and occurrencesBetween filtering",
        allUntil = [
          ymd (2026, 1, 1), ymd (2026, 1, 3), ymd (2026, 1, 4),
          ymd (2026, 1, 7), ymd (2026, 1, 20)
        ]
        andalso subRange = [ymd (2026, 1, 3), ymd (2026, 1, 4), ymd (2026, 1, 7)]
        andalso CalendarRecurrence.occurrencesBetween lim (schedUntil, DateRange.empty) = []
        andalso CalendarRecurrence.occurrencesBetween lim (
          schedUntil, DateRange.closed (ymd (2025, 1, 1), ymd (2025, 12, 31))) = []);

      check ("nextAfter handles before-start, exact-match, RDATE priority, and exhaustion",
        CalendarRecurrence.nextAfter lim (schedUntil, ymd (2025, 12, 31)) = SOME (ymd (2026, 1, 1))
        andalso CalendarRecurrence.nextAfter lim (schedUntil, ymd (2026, 1, 1)) = SOME (ymd (2026, 1, 3))
        andalso CalendarRecurrence.nextAfter lim (schedUntil, ymd (2026, 1, 3)) = SOME (ymd (2026, 1, 4))
        andalso CalendarRecurrence.nextAfter lim (schedUntil, ymd (2026, 1, 4)) = SOME (ymd (2026, 1, 7))
        andalso CalendarRecurrence.nextAfter lim (schedUntil, ymd (2026, 1, 7)) = SOME (ymd (2026, 1, 20))
        andalso CalendarRecurrence.nextAfter lim (schedUntil, ymd (2026, 1, 20)) = NONE)
    end

  fun starvationBombsAndLimits () =
    let
      val starvationSched = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=DAILY;BYMONTH=2;BYMONTHDAY=31",
        rDates = [],
        exDates = []
      }
      val tightLim = {maxResults = 25, maxSteps = 400}

      val hugeCountSched = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=DAILY;COUNT=100000000",
        rDates = [],
        exDates = []
      }

      (* Starvation RRULE with an explicit RDATE still finds the RDATE before hitting maxSteps! *)
      val starvationWithRDate = {
        dtStart = ymd (2026, 1, 1),
        rrule = CalendarRecurrence.parseRrule "FREQ=DAILY;BYMONTH=2;BYMONTHDAY=31",
        rDates = [ymd (2026, 3, 15)],
        exDates = []
      }
    in
      check ("Starvation bomb FREQ=DAILY;BYMONTH=2;BYMONTHDAY=31 terminates cleanly at maxSteps",
        raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences tightLim (starvationSched, 1))
        andalso raisesCalendarError (fn () => CalendarRecurrence.nextAfter tightLim (starvationSched, ymd (2026, 1, 1)))
        andalso raisesCalendarError (fn () => CalendarRecurrence.occurrencesBetween tightLim (
          starvationSched, DateRange.closed (ymd (2026, 1, 1), ymd (2030, 12, 31))))
        (* Within 365 days <= maxSteps 400, returns [] cleanly without error *)
        andalso CalendarRecurrence.occurrencesBetween tightLim (
          starvationSched, DateRange.closed (ymd (2026, 1, 1), ymd (2026, 12, 31))) = []
        (* RDATE reached before step limit succeeds cleanly *)
        andalso CalendarRecurrence.takeOccurrences tightLim (starvationWithRDate, 1) = [ymd (2026, 3, 15)]
        andalso CalendarRecurrence.nextAfter tightLim (starvationWithRDate, ymd (2026, 1, 1)) = SOME (ymd (2026, 3, 15)));

      check ("COUNT=100000000 expansion bomb bounded by maxResults",
        raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences tightLim (hugeCountSched, 30))
        andalso raisesCalendarError (fn () => CalendarRecurrence.occurrencesBetween tightLim (
          hugeCountSched, DateRange.closed (ymd (2026, 1, 1), ymd (2026, 12, 31))))
        andalso List.length (CalendarRecurrence.takeOccurrences tightLim (hugeCountSched, 25)) = 25);

      check ("Invalid limits and negative n rejected cleanly",
        raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences {maxResults = ~1, maxSteps = 10} (hugeCountSched, 1))
        andalso raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences {maxResults = 10, maxSteps = 0} (hugeCountSched, 1))
        andalso raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences tightLim (hugeCountSched, ~1))
        andalso CalendarRecurrence.takeOccurrences tightLim (hugeCountSched, 0) = []);

      let
        val bothCountAndUntil : CalendarRecurrence.rrule = {
          freq = CalendarRecurrence.Daily,
          interval = 1,
          count = SOME 5,
          until = SOME (ymd (2026, 12, 31)),
          wkst = CivilDate.Mon,
          byMonth = [],
          byMonthDay = [],
          byDay = [],
          bySetPos = []
        }
        val bothSched = {dtStart = ymd (2026, 1, 1), rrule = bothCountAndUntil, rDates = [], exDates = []}
        val fastLim = {maxResults = 25, maxSteps = 20}
        val dailyCenturies = {
          dtStart = ymd (1600, 1, 1),
          rrule = CalendarRecurrence.parseRrule "FREQ=DAILY;INTERVAL=3",
          rDates = [], exDates = []
        }
        val weeklyCenturies = {
          dtStart = ymd (1600, 1, 1),
          rrule = CalendarRecurrence.parseRrule "FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,FR",
          rDates = [], exDates = []
        }
        val monthlyCenturies = {
          dtStart = ymd (1600, 1, 15),
          rrule = CalendarRecurrence.parseRrule "FREQ=MONTHLY;INTERVAL=3",
          rDates = [], exDates = []
        }
        val yearlyCenturies = {
          dtStart = ymd (1600, 2, 29),
          rrule = CalendarRecurrence.parseRrule "FREQ=YEARLY",
          rDates = [], exDates = []
        }
        val dupByRule = CalendarRecurrence.parseRrule
          "FREQ=YEARLY;BYMONTH=1,1,1,1,1,2,2,2;BYMONTHDAY=15,15,15,15"
        val dupSched = {dtStart = ymd (2026, 1, 1), rrule = dupByRule, rDates = [], exDates = []}
        val hugeRruleStr = "FREQ=DAILY;BYMONTH=" ^ String.concatWith "," (List.tabulate (1500, fn _ => "1"))
      in
        check ("Programmatic COUNT+UNTIL rejected by serializer and iterators (RFC 5545 sec. 3.3.10)",
          raisesCalendarError (fn () => CalendarRecurrence.toRruleString bothCountAndUntil)
          andalso raisesCalendarError (fn () => CalendarRecurrence.takeOccurrences tightLim (bothSched, 1))
          andalso raisesCalendarError (fn () => CalendarRecurrence.nextAfter tightLim (bothSched, ymd (2026, 1, 1))));
        check ("O(1) period fast-forward centuries after dtStart (count = NONE) and nextAfter at maxDate",
          CalendarRecurrence.occurrencesBetween fastLim (
            dailyCenturies, DateRange.closed (ymd (2300, 1, 1), ymd (2300, 1, 10)))
            = [ymd (2300, 1, 3), ymd (2300, 1, 6), ymd (2300, 1, 9)]
          andalso CalendarRecurrence.nextAfter fastLim (weeklyCenturies, ymd (2300, 1, 1))
                  = SOME (ymd (2300, 1, 8))
          andalso CalendarRecurrence.occurrencesBetween fastLim (
            monthlyCenturies, DateRange.closed (ymd (2300, 1, 1), ymd (2300, 12, 31)))
            = [ymd (2300, 1, 15), ymd (2300, 4, 15), ymd (2300, 7, 15), ymd (2300, 10, 15)]
          andalso CalendarRecurrence.nextAfter fastLim (yearlyCenturies, ymd (2299, 12, 31))
                  = SOME (ymd (2304, 2, 29))
          andalso CalendarRecurrence.nextAfter fastLim (dailyCenturies, CivilDate.maxDate) = NONE);
        check ("Duplicate BYMONTH/BYMONTHDAY deduplicated and oversized RRULE string rejected",
          CalendarRecurrence.takeOccurrences fastLim (dupSched, 2) = [ymd (2026, 1, 15), ymd (2026, 2, 15)]
          andalso raisesCalendarError (fn () => CalendarRecurrence.parseRrule hugeRruleStr))
      end;

      check ("Signature Example claims hold verbatim",
        #freq (CalendarRecurrence.defaultRrule CalendarRecurrence.Daily) = CalendarRecurrence.Daily
        andalso #interval (CalendarRecurrence.defaultRrule CalendarRecurrence.Daily) = 1
        andalso List.length (CalendarRecurrence.takeOccurrences CalendarRecurrence.defaultLimits (
          {
            dtStart = CivilDate.fromYmd {year = 2026, month = 1, day = 1},
            rrule = CalendarRecurrence.defaultRrule CalendarRecurrence.Daily,
            rDates = [],
            exDates = []
          }, 3)) = 3)
    end

  val tests =
    Test.describe "calendar/recurrence"
      [Test.it "parse-format-roundtrip" parseFormatRoundTrip,
       Test.it "rfc5545-expansion-and-filtering" rfc5545ExpansionAndFiltering,
       Test.it "rdate-exdate-count-until-and-queries" rdateExdateCountUntilAndQueries,
       Test.it "starvation-bombs-and-limits" starvationBombsAndLimits]
end

structure CalendarRecurrenceTestsMain =
  Main (struct val name = "calendar/recurrence" val tests = CalendarRecurrenceTests.tests end)
val () = CalendarRecurrenceTestsMain.main ()
