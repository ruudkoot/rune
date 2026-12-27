(* libraries: test/unit rational color font calendar plot calendar/plot *)
(* M13 performance benchmark suite for lib/calendar and PlotCalendar
   (docs/plans/lib/calendar.md).

   Default invocation (no --bench argument) runs a fast (< 2s) unit-test suite
   under Test.describe "calendar/bench" + Main so `make test-lib` stays fast.
   Passing `--bench` runs the full -O2 benchmark workloads across all five stack
   layers and prints a Markdown-ready results table suitable for `bin/runevm --count`. *)
structure CalendarBench =
struct
  val check = Expect.that

  (* ---- Formatting, timing, and date helpers ---- *)

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun fmtRate (opsPerSec : real, unitLabel : string) : string =
    if opsPerSec >= 1.0e6 then
      fmt 2 (opsPerSec / 1.0e6) ^ " M " ^ unitLabel ^ "/s"
    else if opsPerSec >= 1.0e3 then
      fmt 1 (opsPerSec / 1.0e3) ^ " k " ^ unitLabel ^ "/s"
    else
      fmt 1 opsPerSec ^ " " ^ unitLabel ^ "/s"

  fun printMdHeader () : unit = (
    print "Calendar & PlotCalendar M13 Benchmark Suite\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (20, "Scope") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (18, "Throughput") ^ " | "
           ^ "Output / Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (22, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (19, fn _ => #"-") ^ ":"
           ^ "|------------------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (42, workload) ^ " | " ^ padR (20, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (18, throughput) ^ " | "
           ^ details ^ " |\n")

  fun ymd (y, m, d) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun hms (h, m, s) : TimeOfDay.t =
    TimeOfDay.fromHms {hour = h, minute = m, second = s}

  (* ---- Shared Fixtures ---- *)

  val rd1900 = CivilDate.toRataDie (ymd (1900, 1, 1))
  val rd2200End = CivilDate.toRataDie (ymd (2200, 12, 31))
  val span1900To2200 = rd2200End - rd1900 + 1

  val fiscal445 : CalendarSystem.system =
    CalendarSystem.Fiscal
      (CalendarSystem.FiscalRetail445 {
         pattern = (4, 4, 5),
         endMonth = 1,
         lastWeekday = CivilDate.Sat
       })

  val allTwelveSystems : CalendarSystem.system vector =
    Vector.fromList [
      CalendarSystem.Gregorian,
      CalendarSystem.Julian,
      CalendarSystem.Hebrew,
      CalendarSystem.IslamicTabularCivil,
      CalendarSystem.IslamicUmmAlQura,
      CalendarSystem.PersianAstro,
      CalendarSystem.Chinese,
      CalendarSystem.Coptic,
      CalendarSystem.Ethiopic,
      CalendarSystem.IndianCivil,
      CalendarSystem.Japanese,
      fiscal445
    ]

  fun loadFourZones (cache : TimeZone.tz_cache) : TimeZone.t vector =
    Vector.fromList [
      TimeZone.load (cache, "Europe/Amsterdam"),
      TimeZone.load (cache, "America/New_York"),
      TimeZone.load (cache, "Asia/Tokyo"),
      TimeZone.load (cache, "Australia/Lord_Howe")
    ]

  fun makeJointFx () : BusinessCalendar.t =
    BusinessCalendar.joinIntersection ("TARGET2+US-NYSE", BusinessCalendar.target2, BusinessCalendar.usNyse)

  type price_tick = {price : real, volume : real}

  fun makeDailyPriceSeries (startDate : CivilDate.t, nDays : int) : price_tick CalendarSeries.timed vector =
    let
      val st = ref (Word64.fromInt 20261208)
      val px = ref 100.0
      fun nextStep () =
        let
          val s = Word64.+ (Word64.* (!st, 0wx5851f42d4c957f2d), 0wx14057b7ef767814f)
          val () = st := s
          val hi = Word64.toInt (Word64.>> (s, 0w33))
          val u = (Real.fromInt hi / 2147483648.0) - 0.5
          val nextPx = Real.max (10.0, !px * (1.0 + 0.018 * u + 0.00015))
          val () = px := nextPx
          val vol = 1.0e5 + Real.fromInt (hi mod 900000)
        in
          {price = nextPx, volume = vol}
        end
    in
      Vector.tabulate (nDays, fn i => {
        date = CivilDate.addDays (startDate, i),
        value = nextStep ()
      })
    end

  fun makeMacroRateSeries (startDate : CivilDate.t, nPoints : int, stepDays : int) : real CalendarSeries.timed vector =
    Vector.tabulate (nPoints, fn i => {
      date = CivilDate.addDays (startDate, i * stepDays),
      value = 2.5 + 1.75 * Math.sin (Real.fromInt i * 0.17)
    })

  (* ---- Workload 1: CivilDate Neri-Schneider EAF & ISO-8601 Week ---- *)

  fun runCivilEafWork (n : int) : int * int =
    let
      fun loop (i, acc, okCount) =
        if i >= n then (acc, okCount)
        else
          let
            val rd = rd1900 + (i * 19) mod span1900To2200
            val d = CivilDate.fromRataDie rd
            val ym = CivilDate.toYmd d
            val d2 = CivilDate.fromYmd ym
            val iw = CivilDate.toIsoWeek d2
            val ok = if d2 = d andalso #week iw >= 1 andalso #week iw <= 53 then 1 else 0
            val delta = (#year ym + #month ym * 31 + #day ym + #week iw + CivilDate.weekdayToIso (#weekday iw)) mod 997
          in
            loop (i + 1, acc + delta, okCount + ok)
          end
    in
      loop (0, 0, 0)
    end

  fun runCivilYmdOnlyWork (n : int) : int * int =
    let
      fun loop (i, acc, okCount) =
        if i >= n then (acc, okCount)
        else
          let
            val rd = rd1900 + (i * 19) mod span1900To2200
            val d = CivilDate.fromRataDie rd
            val ym = CivilDate.toYmd d
            val d2 = CivilDate.fromYmd ym
            val ok = if d2 = d then 1 else 0
          in
            loop (i + 1, acc + (#year ym + #month ym + #day ym) mod 251, okCount + ok)
          end
    in
      loop (0, 0, 0)
    end

  (* ---- Workload 2: TimeZone TZif Lookup & DST Disambiguation ---- *)

  fun buildTzInstants (count : int) : DateTime.instant vector =
    let
      val baseSec = IntInf.fromInt 0 (* 1970-01-01T00:00:00Z *)
      (* Step ~15.4 hours across 1970..2060 covering TZif table & POSIX footer rules *)
      val stepSec = IntInf.fromInt 55447
      val spanMod = 51000 (* ~89.7 years -> 1970..2059 *)
    in
      Vector.tabulate (count, fn i =>
        let
          val sec = IntInf.+ (baseSec, IntInf.* (IntInf.fromInt (i mod spanMod), stepSec))
        in
          DateTime.instantFromEpochSeconds (sec, 0)
        end)
    end

  fun runTzWork (zones : TimeZone.t vector, instants : DateTime.instant vector, n : int) : int * int =
    let
      val zLen = Vector.length zones
      val iLen = Vector.length instants
      fun loop (i, acc, okCount) =
        if i >= n then (acc, okCount)
        else
          let
            val tz = Vector.sub (zones, i mod zLen)
            val inst = Vector.sub (instants, i mod iLen)
            val info = TimeZone.offsetAt (tz, inst)
            val z = TimeZone.fromInstant (tz, inst)
            val z2 = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (tz, #localPlain z)
            val ok =
              if #offsetSec (#info z) = #offsetSec info
                 andalso DateTime.plainDate (#localPlain z2) = DateTime.plainDate (#localPlain z) then 1
              else 0
            val delta = (#offsetSec info + #offsetSec (#info z2)) div 60
          in
            loop (i + 1, acc + delta, okCount + ok)
          end
    in
      loop (0, 0, 0)
    end

  fun runTzOffsetOnlyWork (zones : TimeZone.t vector, instants : DateTime.instant vector, n : int) : int =
    let
      val zLen = Vector.length zones
      val iLen = Vector.length instants
      fun loop (i, acc) =
        if i >= n then acc
        else
          let
            val tz = Vector.sub (zones, i mod zLen)
            val inst = Vector.sub (instants, i mod iLen)
            val info = TimeZone.offsetAt (tz, inst)
          in
            loop (i + 1, acc + #offsetSec info)
          end
    in
      loop (0, 0)
    end

  (* ---- Workload 3: Multi-Calendar 12 Systems + Pivot bucketOf ---- *)

  (* 1900..2099 lies safely within Umm al-Qura table and Meeus Chinese/Persian span. *)
  val rd1900Start = CivilDate.toRataDie (ymd (1900, 1, 1))
  val rd2099End = CivilDate.toRataDie (ymd (2099, 12, 31))
  val span1900To2099 = rd2099End - rd1900Start + 1

  fun runMultiCalWork (n : int) : int * int =
    let
      val nSys = Vector.length allTwelveSystems
      fun loop (i, acc, okCount) =
        if i >= n then (acc, okCount)
        else
          let
            val sys = Vector.sub (allTwelveSystems, i mod nSys)
            val rd = rd1900Start + (i * 73) mod span1900To2099
            val d = CivilDate.fromRataDie rd
            val cd = CalendarSystem.fromCivilDate sys d
            val d2 = CalendarSystem.toCivilDate cd
            val b = CalendarSystem.bucketOf (sys, CalendarSystem.GrainMonth) d
            val bp = CalendarSystem.bucketParts b
            val ok = if d2 = d andalso #year bp = #year cd then 1 else 0
            val delta = (#year cd + #month cd + #day cd + #index bp) mod 1009
          in
            loop (i + 1, acc + delta, okCount + ok)
          end
    in
      loop (0, 0, 0)
    end

  (* ---- Workload 4: BusinessCalendar Bitmap vs Out-of-Window + Bond Schedules ---- *)

  fun runBizIsBusinessDay (cal : BusinessCalendar.t, baseRd : int, span : int, n : int) : int =
    let
      fun loop (i, bizCount) =
        if i >= n then bizCount
        else
          let
            val d = CivilDate.fromRataDie (baseRd + (i * 13) mod span)
          in
            loop (i + 1, if BusinessCalendar.isBusinessDay (cal, d) then bizCount + 1 else bizCount)
          end
    in
      loop (0, 0)
    end

  fun runBizDaysBetween20y (cal : BusinessCalendar.t, startBaseRd : int, jitterSpan : int, n : int) : int =
    let
      val span20y = 7305 (* 20 years *)
      fun loop (i, acc) =
        if i >= n then acc
        else
          let
            val rd1 = startBaseRd + (i * 31) mod jitterSpan
            val d1 = CivilDate.fromRataDie rd1
            val d2 = CivilDate.fromRataDie (rd1 + span20y)
          in
            loop (i + 1, acc + BusinessCalendar.businessDaysBetween (cal, d1, d2))
          end
    in
      loop (0, 0)
    end

  fun runBizAdd250 (cal : BusinessCalendar.t, startBaseRd : int, jitterSpan : int, n : int) : int =
    let
      fun loop (i, acc) =
        if i >= n then acc
        else
          let
            val d0 = CivilDate.fromRataDie (startBaseRd + (i * 29) mod jitterSpan)
            val d1 = BusinessCalendar.addBusinessDays (cal, d0, 250)
          in
            loop (i + 1, acc + CivilDate.diffDays (d0, d1))
          end
    in
      loop (0, 0)
    end

  fun runBondSchedulesWork (cal : BusinessCalendar.t, nSchedules : int) : int * int =
    let
      val baseDate = ymd (2000, 1, 15)
      fun sumCoupons (dates : CivilDate.t list, accNum : IntInf.int, cnt : int) : IntInf.int * int =
        case dates of
          d1 :: (rest as d2 :: _) =>
            let
              val qIsda = BusinessCalendar.yearFractionRational BusinessCalendar.ActActIsda (d1, d2)
              val q360 = BusinessCalendar.yearFractionRational BusinessCalendar.Act360 (d1, d2)
              val q30 = BusinessCalendar.yearFractionRational BusinessCalendar.Thirty360Us (d1, d2)
              val stepHash =
                IntInf.mod (IntInf.+ (Rational.num qIsda, IntInf.+ (Rational.num q360, Rational.num q30)), IntInf.fromInt 1000003)
            in
              sumCoupons (rest, IntInf.+ (accNum, stepHash), cnt + 3)
            end
        | _ => (accNum, cnt)

      fun loop (i, hashAcc, fracCount) =
        if i >= nSchedules then (IntInf.toInt (IntInf.mod (hashAcc, IntInf.fromInt 1000003)), fracCount)
        else
          let
            val eff = CivilDate.addDays (baseDate, (i * 11) mod 7300)
            val term = CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (eff, {years = 10, months = 0, weeks = 0, days = 0})
            val sched = BusinessCalendar.generateSchedule {
              effective = eff,
              termination = term,
              tenor = BusinessCalendar.TenorMonths 6,
              calendar = cal,
              roll = BusinessCalendar.ModifiedFollowing,
              stub = BusinessCalendar.ShortFront,
              endOfMonth = false,
              maxPeriods = 40
            }
            val (h, fc) = sumCoupons (sched, hashAcc, fracCount)
          in
            loop (i + 1, h, fc)
          end
    in
      loop (0, IntInf.fromInt 0, 0)
    end

  (* ---- Workload 5: Format, RRULE, CalendarSeries & PlotCalendar ---- *)

  fun runFormatRoundTrips (cache : TimeZone.tz_cache, tzAms : TimeZone.t, n : int) : int * int =
    let
      val loc = CalendarFormat.enUsLocale
      val cldrPat = CalendarFormat.compileCldr "yyyy-MM-dd'T'HH:mm:ss"
      val strfPat = CalendarFormat.compileStrftime "%Y-%m-%d %H:%M:%S"
      val baseDate = ymd (2020, 1, 1)
      val cfg9557 = {
        cache = cache,
        leapMode = DateTime.ClampTo59_999999999,
        leapTable = DateTime.defaultIersLeapTable,
        offsetConflict = TimeZone.OffsetReject,
        disambiguation = TimeZone.DisambiguateCompatible
      }
      fun loop (i, bytesAcc, okCount) =
        if i >= n then (bytesAcc, okCount)
        else
          let
            val d = CivilDate.addDays (baseDate, i mod 3650)
            val t = hms ((i * 7) mod 24, (i * 13) mod 60, (i * 19) mod 60)
            val p = DateTime.makePlain (d, t)
            val z = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (tzAms, p)
            val calTag = if i mod 2 = 0 then SOME CalendarSystem.Hebrew else SOME CalendarSystem.Gregorian
            val s9557 = CalendarFormat.toRfc9557 {zoned = z, calendar = calTag}
            val parsed9557 = CalendarFormat.fromRfc9557 cfg9557 s9557
            val sCldr = CalendarFormat.formatPlainDateTime (loc, cldrPat) p
            val pCldr = CalendarFormat.parsePlainDateTime (loc, cldrPat, DateTime.ClampTo59_999999999) sCldr
            val sStrf = CalendarFormat.formatPlainDateTime (loc, strfPat) p
            val pStrf = CalendarFormat.parsePlainDateTime (loc, strfPat, DateTime.ClampTo59_999999999) sStrf
            val ok =
              if #instant (#zoned parsed9557) = #instant z
                 andalso #calendar parsed9557 = calTag
                 andalso pCldr = p
                 andalso pStrf = p then 1
              else 0
          in
            loop (i + 1, bytesAcc + String.size s9557 + String.size sCldr + String.size sStrf, okCount + ok)
          end
    in
      loop (0, 0, 0)
    end

  fun runRruleQuarterlyWork (nExpansions : int) : int * int =
    let
      val ruleText = "FREQ=MONTHLY;INTERVAL=3;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1"
      val lim : CalendarRecurrence.limits = {maxResults = 256, maxSteps = 2048}
      fun loop (i, totalDates, okCount) =
        if i >= nExpansions then (totalDates, okCount)
        else
          let
            val startYr = 2000 + (i mod 30)
            val dtStart = ymd (startYr, 1, 1)
            val rangeEnd = ymd (startYr + 9, 12, 31)
            val rrule = CalendarRecurrence.parseRrule ruleText
            val sched : CalendarRecurrence.schedule = {
              dtStart = dtStart,
              rrule = rrule,
              rDates = [],
              exDates = []
            }
            val occs = CalendarRecurrence.occurrencesBetween lim (sched, DateRange.closed (dtStart, rangeEnd))
            val len = List.length occs
            val ok = if len = 40 then 1 else 0
          in
            loop (i + 1, totalDates + len, okCount + ok)
          end
    in
      loop (0, 0, 0)
    end

  fun meanPrice (vs : price_tick CalendarSeries.timed vector) : real =
    let
      val n = Vector.length vs
      fun sum (i, acc) =
        if i >= n then acc
        else sum (i + 1, acc + #price (#value (Vector.sub (vs, i))))
    in
      if n = 0 then 0.0 else sum (0, 0.0) / Real.fromInt n
    end

  fun runSeriesWork (nDays : int) : int * int * int =
    let
      val startDate = ymd (2000, 1, 1)
      val prices = makeDailyPriceSeries (startDate, nDays)
      val nMacro = Int.max (10, nDays div 80)
      val macro = makeMacroRateSeries (startDate, nMacro, 80)
      val ohlcBars = CalendarSeries.ohlcByBucket {
        system = CalendarSystem.Gregorian,
        grain = CalendarSystem.GrainMonth,
        price = #price,
        volume = #volume
      } prices
      val rolling = CalendarSeries.rollingWindowDays {
        windowDays = 20,
        reduce = meanPrice
      } prices
      val joined = CalendarSeries.asOfJoin {maxStaleDays = SOME 90} (prices, macro)
    in
      (Vector.length ohlcBars, Vector.length rolling, Vector.length joined)
    end

  fun runPlotCandlestickWork (book : FontBook.t, cal : BusinessCalendar.t, nBars : int) : real * real * int =
    let
      val bStart = ymd (2025, 1, 2)
      val bEnd = BusinessCalendar.addBusinessDays (cal, bStart, nBars - 1)
      val bAx = PlotCalendar.businessDayAxis {
        calendar = cal,
        locale = CalendarFormat.enUsLocale,
        first = bStart,
        last = bEnd,
        targetTicks = 6
      }
      val bizDays = BusinessCalendar.businessDaysInRange {
        calendar = cal,
        range = DateRange.closed (bStart, bEnd),
        maxDays = nBars + 10
      }
      val bars = Vector.fromList (List.tabulate (List.length bizDays, fn i =>
        let
          val d = List.nth (bizDays, i)
          val base = 150.0 + Real.fromInt i * 0.45 + 3.0 * Math.sin (Real.fromInt i * 0.25)
          val (oV, cV) =
            if i mod 3 = 0 then (base - 1.1, base + 1.6)
            else if i mod 3 = 1 then (base + 1.4, base - 1.2)
            else (base - 0.4, base + 0.5)
        in
          {
            date = d,
            openVal = oV,
            highVal = Real.max (oV, cV) + 1.2,
            lowVal = Real.min (oV, cV) - 1.0,
            closeVal = cV
          }
        end))
      val upCol = Color.fromRgb8 (24, 150, 75)
      val dnCol = Color.fromRgb8 (200, 45, 45)
      val layers = PlotCalendar.candlestick2d {
        axis = bAx,
        upColor = upCol,
        downColor = dnCol,
        bodyWidthRatio = 0.65
      } bars
      val p = PlotCalendar.applyBusinessDayXAxis bAx
        (Plot.withSizePt (420.0, 240.0)
          (Plot.withTitle "TARGET2+NYSE Compressed Candlesticks"
            (Plot.plot2d layers)))
      val sc = Plot.toDraw book (Plot.single p)
    in
      (#widthPt sc, #heightPt sc, Vector.length bars)
    end

  (* ---- Fast Smoke Tests (Default Mode for `make test-lib`) ---- *)

  fun smokeCivil () : unit =
    let
      val (acc, okCount) = runCivilEafWork 1000
    in
      check ("civil/neri-schneider-eaf 1000 smoke round-trips exact",
        okCount = 1000 andalso acc > 0)
    end

  fun smokeTz () : unit =
    let
      val cache = TimeZone.defaultCache ()
      val zones = loadFourZones cache
      val instants = buildTzInstants 400
      val (acc, okCount) = runTzWork (zones, instants, 400)
      val lh = Vector.sub (zones, 3)
      val winterLh = TimeZone.offsetAt (lh, DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (2026, 7, 1), hms (0, 0, 0))))
      val summerLh = TimeZone.offsetAt (lh, DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (2026, 1, 1), hms (0, 0, 0))))
    in
      check ("tz/tzif-lookup-dst 400 smoke lookups + Lord Howe 30m DST",
        okCount = 400 andalso acc <> 0
        andalso #offsetSec winterLh = 37800
        andalso #offsetSec summerLh = 39600)
    end

  fun smokeMultiCal () : unit =
    let
      val (acc, okCount) = runMultiCalWork 120
    in
      check ("multical/12-systems 120 smoke round-trips + bucketOf exact",
        okCount = 120 andalso acc > 0)
    end

  fun smokeBusiness () : unit =
    let
      val fx = makeJointFx ()
      val bizIn = runBizIsBusinessDay (fx, rd1900, span1900To2200, 500)
      val outBase = CivilDate.toRataDie (ymd (2250, 1, 1))
      val bizOut = runBizIsBusinessDay (fx, outBase, 3650, 100)
      val btIn = runBizDaysBetween20y (fx, CivilDate.toRataDie (ymd (1950, 1, 1)), 20000, 100)
      val btOut = runBizDaysBetween20y (fx, outBase, 500, 2)
      val addIn = runBizAdd250 (fx, CivilDate.toRataDie (ymd (1950, 1, 1)), 20000, 50)
      val (hBond, fracs) = runBondSchedulesWork (fx, 20)
    in
      check ("business/bitmap-vs-naive + bond schedules smoke",
        bizIn > 250 andalso bizOut > 40
        andalso btIn > 450000 andalso btOut > 9000
        andalso addIn > 15000
        andalso hBond >= 0 andalso fracs >= 1000)
    end

  fun smokeFormatRruleSeries () : unit =
    let
      val cache = TimeZone.defaultCache ()
      val tzAms = TimeZone.load (cache, "Europe/Amsterdam")
      val (fmtBytes, fmtOk) = runFormatRoundTrips (cache, tzAms, 100)
      val (rDates, rOk) = runRruleQuarterlyWork 10
      val (nOhlc, nRoll, nJoin) = runSeriesWork 300
      val book = FontBook.default ()
      val fx = makeJointFx ()
      val (wPt, hPt, nBars) = runPlotCandlestickWork (book, fx, 15)
    in
      check ("format-rrule-series + PlotCalendar candlestick2d smoke",
        fmtOk = 100 andalso fmtBytes > 5000
        andalso rOk = 10 andalso rDates = 400
        andalso nOhlc >= 10 andalso nRoll = 300 andalso nJoin = 300
        andalso wPt > 300.0 andalso hPt > 180.0 andalso nBars = 15)
    end

  val tests =
    Test.describe "calendar/bench"
      [Test.it "civil/neri-schneider-eaf" smokeCivil,
       Test.it "tz/tzif-lookup-dst" smokeTz,
       Test.it "multical/12-systems" smokeMultiCal,
       Test.it "business/bitmap-vs-naive" smokeBusiness,
       Test.it "format-rrule-series" smokeFormatRruleSeries]

  (* ---- Full -O2 Benchmark Mode (`--bench`) ---- *)

  fun benchCivil () : real =
    let
      val n = 100000
      val ((accYmd, okYmd), ymdMs) = timeMs (fn () => runCivilYmdOnlyWork n)
      val () = if okYmd = n andalso accYmd > 0 then () else raise Fail "civil/ymd checksum mismatch"
      val ((accAll, okAll), allMs) = timeMs (fn () => runCivilEafWork n)
      val () = if okAll = n andalso accAll > 0 then () else raise Fail "civil/eaf+isoweek checksum mismatch"
    in
      printMdRow ("civil/neri-schneider-eaf (toYmd+fromYmd)", "100,000 rt 1900-2200", ymdMs,
                  fmtRate (ratePerSec (Real.fromInt n, ymdMs), "rt"),
                  "100% exact, chk=" ^ Int.toString accYmd);
      printMdRow ("civil/neri-schneider-eaf (+toIsoWeek)", "100,000 rt 1900-2200", allMs,
                  fmtRate (ratePerSec (Real.fromInt n, allMs), "rt"),
                  "toYmd+fromYmd+toIsoWeek, chk=" ^ Int.toString accAll);
      ymdMs + allMs
    end

  fun benchTz () : real =
    let
      val cache = TimeZone.defaultCache ()
      val zones = loadFourZones cache
      val n = 50000
      val instants = buildTzInstants n
      val (offAcc, offMs) = timeMs (fn () => runTzOffsetOnlyWork (zones, instants, n))
      val () = if offAcc <> 0 then () else raise Fail "tz/offsetAt checksum zero"
      val ((acc, okCount), fullMs) = timeMs (fn () => runTzWork (zones, instants, n))
      val () = if okCount = n andalso acc <> 0 then () else raise Fail "tz/full lookup mismatch"
    in
      printMdRow ("tz/tzif-offsetAt (4 IANA zones)", "50,000 lookups", offMs,
                  fmtRate (ratePerSec (Real.fromInt n, offMs), "op"),
                  "Ams/NY/Tyo/LordHowe, chk=" ^ Int.toString (Int.abs offAcc mod 100000));
      printMdRow ("tz/tzif-lookup-dst (off+fromInst+resLoc)", "50,000 triples", fullMs,
                  fmtRate (ratePerSec (Real.fromInt n, fullMs), "op"),
                  "150k zone ops 1970-2059, 100% ok");
      offMs + fullMs
    end

  fun benchMultiCal () : real =
    let
      val n = 10000
      val ((acc, okCount), ms) = timeMs (fn () => runMultiCalWork n)
      val () = if okCount = n andalso acc > 0 then () else raise Fail "multical/12-systems mismatch"
    in
      printMdRow ("multical/12-systems (rt + bucketOf)", "10,000 rt (12 sys)", ms,
                  fmtRate (ratePerSec (Real.fromInt n, ms), "rt"),
                  "Greg..Chinese+4-4-5, chk=" ^ Int.toString acc);
      ms
    end

  fun benchBusiness () : real =
    let
      val (fx, compMs) = timeMs makeJointFx
      val outBase = CivilDate.toRataDie (ymd (2250, 1, 1))
      val inBase = CivilDate.toRataDie (ymd (1950, 1, 1))

      (* 1. isBusinessDay: 200,000 O(1) bitmap vs 2,000 out-of-window rule eval *)
      val nIsBizFast = 200000
      val nIsBizSlow = 2000
      val (fastBizCnt, isBizFastMs) = timeMs (fn () => runBizIsBusinessDay (fx, rd1900, span1900To2200, nIsBizFast))
      val (slowBizCnt, isBizSlowMs) = timeMs (fn () => runBizIsBusinessDay (fx, outBase, 36500, nIsBizSlow))
      val () = if fastBizCnt > 100000 andalso slowBizCnt > 1000 then () else raise Fail "isBusinessDay count error"
      val rFast1 = ratePerSec (Real.fromInt nIsBizFast, isBizFastMs)
      val rSlow1 = ratePerSec (Real.fromInt nIsBizSlow, isBizSlowMs)
      val sp1 = if rSlow1 > 0.0 then rFast1 / rSlow1 else 0.0

      (* 2. businessDaysBetween (20-year span): 100,000 O(1) popcount vs 200 out-of-window scan *)
      val nBtFast = 100000
      val nBtSlow = 200
      val (btFastAcc, btFastMs) = timeMs (fn () => runBizDaysBetween20y (fx, inBase, 60000, nBtFast))
      val (btSlowAcc, btSlowMs) = timeMs (fn () => runBizDaysBetween20y (fx, outBase, 5000, nBtSlow))
      val () = if btFastAcc > 400000000 andalso btSlowAcc > 800000 then () else raise Fail "businessDaysBetween error"
      val rFast2 = ratePerSec (Real.fromInt nBtFast, btFastMs)
      val rSlow2 = ratePerSec (Real.fromInt nBtSlow, btSlowMs)
      val sp2 = if rSlow2 > 0.0 then rFast2 / rSlow2 else 0.0

      (* 3. addBusinessDays (+250): 50,000 O(log W) rank select vs 200 out-of-window scan *)
      val nAddFast = 50000
      val nAddSlow = 200
      val (addFastAcc, addFastMs) = timeMs (fn () => runBizAdd250 (fx, inBase, 60000, nAddFast))
      val (addSlowAcc, addSlowMs) = timeMs (fn () => runBizAdd250 (fx, outBase, 5000, nAddSlow))
      val () = if addFastAcc > 15000000 andalso addSlowAcc > 60000 then () else raise Fail "addBusinessDays error"
      val rFast3 = ratePerSec (Real.fromInt nAddFast, addFastMs)
      val rSlow3 = ratePerSec (Real.fromInt nAddSlow, addSlowMs)
      val sp3 = if rSlow3 > 0.0 then rFast3 / rSlow3 else 0.0

      (* 4. 2,000 10-year semi-annual bond schedules + ISDA yearFractionRational *)
      val nBonds = 2000
      val ((hBond, nFracs), bondMs) = timeMs (fn () => runBondSchedulesWork (fx, nBonds))
      val () = if hBond >= 0 andalso nFracs >= 100000 then () else raise Fail "bond schedule error"
    in
      printMdRow ("business/joinIntersection TARGET2+NYSE", "1900-2200 (110k d)", compMs,
                  fmtRate (ratePerSec (Real.fromInt span1900To2200, compMs), "d"),
                  "~16 KiB bitset + popcount rank");
      printMdRow ("business/isBusinessDay (O(1) bitmap)", "200,000 lookups", isBizFastMs,
                  fmtRate (rFast1, "op"),
                  fmt 1 sp1 ^ "x speedup vs out-of-window");
      printMdRow ("business/isBusinessDay (out-of-window)", "2,000 lookups", isBizSlowMs,
                  fmtRate (rSlow1, "op"),
                  "exact rule eval baseline (2250+)");
      printMdRow ("business/bizDaysBetween 20y (O(1) rank)", "100,000 spans", btFastMs,
                  fmtRate (rFast2, "op"),
                  fmt 1 sp2 ^ "x speedup vs out-of-window");
      printMdRow ("business/bizDaysBetween 20y (out-of-win)", "200 spans", btSlowMs,
                  fmtRate (rSlow2, "op"),
                  "year-array rule scan baseline");
      printMdRow ("business/addBusinessDays +250 (O(log W))", "50,000 adds", addFastMs,
                  fmtRate (rFast3, "op"),
                  fmt 1 sp3 ^ "x speedup vs out-of-window");
      printMdRow ("business/addBusinessDays +250 (out-of-win)", "200 adds", addSlowMs,
                  fmtRate (rSlow3, "op"),
                  "out-of-window scan baseline");
      printMdRow ("business/10y bond schedules + ISDA rat", "2,000 bonds", bondMs,
                  fmtRate (ratePerSec (Real.fromInt nBonds, bondMs), "sch"),
                  Int.toString nFracs ^ " exact IntInf fractions");
      compMs + isBizFastMs + isBizSlowMs + btFastMs + btSlowMs + addFastMs + addSlowMs + bondMs
    end

  fun benchFormatRruleSeries (book : FontBook.t) : real =
    let
      val cache = TimeZone.defaultCache ()
      val tzAms = TimeZone.load (cache, "Europe/Amsterdam")
      val fx = makeJointFx ()

      (* 1. 20,000 RFC 9557 IXDTF + CLDR + strftime round-trips *)
      val nFmt = 20000
      val ((fmtBytes, fmtOk), fmtMs) = timeMs (fn () => runFormatRoundTrips (cache, tzAms, nFmt))
      val () = if fmtOk = nFmt andalso fmtBytes > 0 then () else raise Fail "format round-trip error"

      (* 2. 500 RFC 5545 RRULE quarterly business-day expansions *)
      val nRrule = 500
      val ((rDates, rOk), rruleMs) = timeMs (fn () => runRruleQuarterlyWork nRrule)
      val () = if rOk = nRrule andalso rDates = 20000 then () else raise Fail "rrule expansion error"

      (* 3. CalendarSeries ohlcByBucket + rollingWindowDays + asOfJoin on 10,000-day series *)
      val nDays = 10000
      val ((nOhlc, nRoll, nJoin), seriesMs) = timeMs (fn () => runSeriesWork nDays)
      val () = if nOhlc > 300 andalso nRoll = nDays andalso nJoin = nDays then () else raise Fail "series error"

      (* 4. PlotCalendar.candlestick2d + Plot.toDraw *)
      val ((wPt, hPt, nBars), plotMs) = timeMs (fn () => runPlotCandlestickWork (book, fx, 60))
      val () = if wPt > 300.0 andalso hPt > 180.0 andalso nBars = 60 then () else raise Fail "plot candlestick error"
    in
      printMdRow ("format/rfc9557 + cldr + strftime rt", "20,000 triples", fmtMs,
                  fmtRate (ratePerSec (Real.fromInt nFmt, fmtMs), "op"),
                  "60k fmt+parse, " ^ Int.toString (fmtBytes div 1024) ^ " KiB");
      printMdRow ("rrule/quarterly-bizday expansions", "500 x 10y (20k d)", rruleMs,
                  fmtRate (ratePerSec (Real.fromInt nRrule, rruleMs), "exp"),
                  Int.toString rDates ^ " dates emitted");
      printMdRow ("series/ohlc+rolling20d+asOfJoin", "10,000-day series", seriesMs,
                  fmtRate (ratePerSec (Real.fromInt nDays, seriesMs), "d"),
                  Int.toString nOhlc ^ " OHLC bars, 10k rolling+join");
      printMdRow ("plot/candlestick2d + Plot.toDraw", "60 NYSE bars", plotMs,
                  fmtRate (ratePerSec (Real.fromInt nBars, plotMs), "bar"),
                  fmt 0 wPt ^ "x" ^ fmt 0 hPt ^ " pt Draw.scene");
      fmtMs + rruleMs + seriesMs + plotMs
    end

  fun runBench (args : string list) : unit =
    let
      fun has s = List.exists (fn a => a = s) args
      val wantCat = has "civil" orelse has "tz" orelse has "multical" orelse has "business" orelse has "series"
      fun doCat c = not wantCat orelse has c
      val book = FontBook.default ()
      val () = printMdHeader ()
      val t1 = if doCat "civil" then benchCivil () else 0.0
      val t2 = if doCat "tz" then benchTz () else 0.0
      val t3 = if doCat "multical" then benchMultiCal () else 0.0
      val t4 = if doCat "business" then benchBusiness () else 0.0
      val t5 = if doCat "series" then benchFormatRruleSeries book else 0.0
      val total = t1 + t2 + t3 + t4 + t5
    in
      printMdRow ("TOTAL (all selected workloads)", "M13 suite", total,
                  "-", "deterministic lib/calendar + PlotCalendar")
    end
end

structure CalendarBenchMain =
  Main (struct val name = "calendar/bench" val tests = CalendarBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then CalendarBench.runBench args
    else CalendarBenchMain.main ()
  end
