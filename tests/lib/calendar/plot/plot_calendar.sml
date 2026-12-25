(* libraries: test/unit color image font calendar plot calendar/plot *)
(* Unit tests for additive Plot.withXTicks/withYTicks and demand-loaded
   PlotCalendar: coordinate round-trips, macroeconomic recession-banded time
   series, step-hold policy rates, vertical events, instant axes, and
   business-day gap-compressed OHLC candlesticks (docs/plans/lib/calendar.md, M10). *)
structure PlotCalendarTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun countNonBgPixels (img : Image.t, bg : Color.t) : int =
    let
      val w = Image.width img
      val h = Image.height img
      val bg8 = Color.toSrgb8 bg
      val br = Word8.toInt (#r bg8)
      val bgc = Word8.toInt (#g bg8)
      val bb = Word8.toInt (#b bg8)
      fun loopY (y, acc) =
        if y >= h then acc
        else
          let
            fun loopX (x, a) =
              if x >= w then a
              else
                let
                  val (pr, pg, pb, _) = Image.getRgba8 (img, x, y)
                  val diff =
                    Int.abs (Word8.toInt pr - br)
                    + Int.abs (Word8.toInt pg - bgc)
                    + Int.abs (Word8.toInt pb - bb)
                in
                  loopX (x + 1, if diff > 12 then a + 1 else a)
                end
          in
            loopY (y + 1, loopX (0, acc))
          end
    in
      loopY (0, 0)
    end

  fun testCoordinateRoundTrips () =
    let
      val loc = CalendarFormat.enUsLocale
      val dAx = PlotCalendar.dateAxis {
        system = CalendarSystem.Gregorian,
        locale = loc,
        first = ymd (2020, 1, 1),
        last = ymd (2026, 12, 31),
        targetTicks = 6
      }
      val testDates = [
        ymd (~44, 3, 15),
        ymd (1969, 7, 20),
        CivilDate.unixEpoch,
        ymd (2024, 2, 29),
        ymd (2026, 12, 8),
        ymd (2400, 1, 1)
      ]

      val i0 = DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (2026, 3, 1), TimeOfDay.fromHms {hour = 9, minute = 30, second = 0}))
      val i1 = DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (2026, 3, 1), TimeOfDay.fromHms {hour = 16, minute = 0, second = 0}))
      val iMid = DateTime.instantFromEpochMillis (IntInf.+ (DateTime.instantToEpochMillis i0, IntInf.fromInt 1234500))
      val iAx = PlotCalendar.instantAxis {
        zone = TimeZone.utc,
        locale = loc,
        start = i0,
        stop = i1,
        targetTicks = 6
      }

      (* Business-day axis on US NYSE starting on a Saturday (2026-01-03 -> origin Mon 2026-01-05) *)
      val bAx = PlotCalendar.businessDayAxis {
        calendar = BusinessCalendar.usNyse,
        locale = loc,
        first = ymd (2026, 1, 3),
        last = ymd (2026, 1, 30),
        targetTicks = 6
      }
      val fri1 = ymd (2026, 1, 9)
      val mon1 = ymd (2026, 1, 12)
      (* 2026-01-19 is MLK Day (NYSE holiday): Fri Jan 16 -> Tue Jan 20 must also be 1.0 slot! *)
      val friMlk = ymd (2026, 1, 16)
      val tueMlk = ymd (2026, 1, 20)
      val priorBiz = ymd (2026, 1, 2)
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
    in
      check ("dateToX / xToDate exact round-trip across BCE to 2400 CE",
        List.all (fn d => PlotCalendar.xToDate dAx (PlotCalendar.dateToX dAx d) = d) testDates);

      check ("instantToX / xToInstant exact round-trip",
        PlotCalendar.xToInstant iAx (PlotCalendar.instantToX iAx i0) = i0
        andalso PlotCalendar.xToInstant iAx (PlotCalendar.instantToX iAx i1) = i1
        andalso IntInf.abs (IntInf.- (
          DateTime.instantToEpochMillis (PlotCalendar.xToInstant iAx (PlotCalendar.instantToX iAx iMid)),
          DateTime.instantToEpochMillis iMid)) <= IntInf.fromInt 1);

      check ("businessDateToX / xToBusinessDate exact round-trip and weekend/holiday gap compression",
        PlotCalendar.xToBusinessDate bAx (PlotCalendar.businessDateToX bAx (ymd (2026, 1, 5))) = ymd (2026, 1, 5)
        andalso PlotCalendar.xToBusinessDate bAx (PlotCalendar.businessDateToX bAx fri1) = fri1
        andalso PlotCalendar.xToBusinessDate bAx (PlotCalendar.businessDateToX bAx mon1) = mon1
        andalso PlotCalendar.xToBusinessDate bAx (PlotCalendar.businessDateToX bAx priorBiz) = priorBiz
        andalso approx (1.0e~12, PlotCalendar.businessDateToX bAx mon1 - PlotCalendar.businessDateToX bAx fri1, 1.0)
        andalso approx (1.0e~12, PlotCalendar.businessDateToX bAx tueMlk - PlotCalendar.businessDateToX bAx friMlk, 1.0));

      check ("non-finite coordinates raise CivilDate.CalendarError",
        raisesCalendarError (fn () => PlotCalendar.xToDate dAx nanVal)
        andalso raisesCalendarError (fn () => PlotCalendar.xToDate dAx infVal)
        andalso raisesCalendarError (fn () => PlotCalendar.xToInstant iAx nanVal)
        andalso raisesCalendarError (fn () => PlotCalendar.xToBusinessDate bAx nanVal))
    end

  fun testPlotCustomTicks () =
    let
      val book = FontBook.default ()
      val pts = Vector.fromList [(0.0, 1.0), (1.0, 2.0), (2.0, 3.0)]
      val pAuto = Plot.withSizePt (240.0, 160.0) (Plot.plot2d [Plot.line pts])
      val pWideY =
        Plot.withYTicks (SOME [
          {value = 1.0, label = "Low Baseline 1.0%", major = true},
          {value = 2.0, label = "Midpoint 2.0%", major = true},
          {value = 3.0, label = "Upper Target 3.0%", major = true}
        ]) (Plot.withXTicks (SOME [
          {value = 0.0, label = "Start", major = true},
          {value = 1.0, label = "Mid", major = true},
          {value = 2.0, label = "End", major = true}
        ]) pAuto)
      val cfAuto = Plot.compile book (Plot.single pAuto)
      val cfWide = Plot.compile book (Plot.single pWideY)
      val rAuto = #screenRectPt (Vector.sub (#panels2d cfAuto, 0))
      val rWide = #screenRectPt (Vector.sub (#panels2d cfWide, 0))
      val img = Plot.toImage (book, {dpi = 72.0, supersample = 1}) (Plot.single pWideY)
    in
      check ("Plot.withYTicks widens left margin for longer custom Y tick labels",
        #minX rWide > #minX rAuto);
      check ("Plot.withXTicks / withYTicks renders cleanly to image",
        Image.width img > 100 andalso Image.height img > 80
        andalso countNonBgPixels (img, Color.white) > 100)
    end

  fun testEconomicTimeSeriesPlot () =
    let
      val book = FontBook.default ()
      val d0 = ymd (2020, 1, 1)
      val d1 = ymd (2025, 12, 31)
      val ax = PlotCalendar.dateAxis {
        system = CalendarSystem.Gregorian,
        locale = CalendarFormat.enUsLocale,
        first = d0,
        last = d1,
        targetTicks = 6
      }
      val cpiObs = Vector.fromList [
        {date = ymd (2020, 1, 15), value = 2.3},
        {date = ymd (2020, 6, 15), value = 0.6},
        {date = ymd (2021, 6, 15), value = 5.4},
        {date = ymd (2022, 6, 15), value = 9.1},
        {date = ymd (2023, 6, 15), value = 3.0},
        {date = ymd (2024, 6, 15), value = 3.0},
        {date = ymd (2025, 6, 15), value = 2.4}
      ]
      val policyObs = Vector.fromList [
        {date = ymd (2020, 1, 1), value = 1.75},
        {date = ymd (2020, 3, 15), value = 0.25},
        {date = ymd (2022, 3, 16), value = 0.50},
        {date = ymd (2023, 7, 26), value = 5.50},
        {date = ymd (2024, 9, 18), value = 5.00},
        {date = ymd (2025, 12, 1), value = 3.75}
      ]
      val bands = PlotCalendar.eventBands2d {
        axis = ax,
        yRange = (0.0, 10.0),
        color = Color.fromRgb8 (150, 150, 165),
        opacity = 0.6
      } [
        DateRange.closed (ymd (2020, 2, 1), ymd (2020, 4, 30)),
        DateRange.empty
      ]
      val vEvents = PlotCalendar.verticalEvents2d {
        axis = ax,
        color = Color.fromRgb8 (180, 60, 60),
        dash = [4.0, 3.0]
      } [
        (ymd (2020, 3, 15), "Emergency Cut"),
        (ymd (2022, 3, 16), "Tightening")
      ]
      val layers =
        bands
        @ [
          Plot.withLabel "US CPI YoY" (Plot.withColor (Color.fromRgb8 (30, 100, 190)) (PlotCalendar.timeSeries2d ax cpiObs)),
          Plot.withLabel "Policy Rate" (Plot.withColor (Color.fromRgb8 (210, 90, 20)) (PlotCalendar.stepHold2d ax policyObs))
        ]
        @ vEvents
      val p =
        PlotCalendar.applyDateXAxis ax
          (Plot.withSizePt (360.0, 220.0)
            (Plot.withTitle "US Inflation and Policy Rate"
              (Plot.withYLabel "Percent (%)"
                (Plot.plot2d layers))))
      val fig = Plot.single p
      val cf = Plot.compile book fig
      val sc = Plot.toDraw book fig
      val img = Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig
      val pv = Vector.sub (#panels2d cf, 0)
      val (xLo, xHi) = #xLim pv
      val probePt = #dataToScreen pv (PlotCalendar.dateToX ax (ymd (2022, 6, 15)), 9.1)
      val hits = Plot.hitTestFigure (cf, probePt, 6.0)
      val hitCpi =
        List.exists (fn Plot.HitCurve2d {series, ...} => series = "US CPI YoY" | _ => false) hits
    in
      check ("economic time series compiles with exact date X limits",
        Vector.length (#panels2d cf) = 1
        andalso approx (1.0e~6, xLo, PlotCalendar.dateToX ax d0)
        andalso approx (1.0e~6, xHi, PlotCalendar.dateToX ax d1)
        andalso #widthPt sc > 300.0 andalso #heightPt sc > 180.0);

      check ("hitTestFigure identifies timeSeries2d curve at data point",
        hitCpi);

      check ("economic plot rasterizes with substantial non-background ink",
        Image.width img > 200 andalso Image.height img > 140
        andalso countNonBgPixels (img, Color.white) > 500)
    end

  fun testInstantAndBusinessDayCandlesticks () =
    let
      val book = FontBook.default ()
      val loc = CalendarFormat.enUsLocale

      (* Intraday instant plot *)
      val t0 = DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (2026, 6, 1), TimeOfDay.fromHms {hour = 9, minute = 30, second = 0}))
      val t1 = DateTime.instantFromUtcPlain (DateTime.makePlain (ymd (2026, 6, 1), TimeOfDay.fromHms {hour = 16, minute = 0, second = 0}))
      val iAx = PlotCalendar.instantAxis {
        zone = TimeZone.fixedOffset ~14400,
        locale = loc,
        start = t0,
        stop = t1,
        targetTicks = 6
      }
      val iObs = Vector.tabulate (14, fn k =>
        let
          val inst = DateTime.instantAdd (t0, DateTime.durationFromSeconds (IntInf.fromInt (k * 1800)))
          val v = 100.0 + Real.fromInt k * 0.4 + Math.sin (Real.fromInt k)
        in {instant = inst, value = v} end)
      val pInst =
        PlotCalendar.applyInstantXAxis iAx
          (Plot.withSizePt (320.0, 180.0)
            (Plot.withTitle "Intraday Session"
              (Plot.plot2d [Plot.withLabel "Price" (PlotCalendar.instantSeries2d iAx iObs)])))
      val imgInst = Plot.toImage (book, {dpi = 72.0, supersample = 1}) (Plot.single pInst)

      (* Business-day compressed OHLC candlestick + OHLC bar multi-panel figure *)
      val bStart = ymd (2026, 1, 5)
      val bEnd = ymd (2026, 1, 26)
      val cal = BusinessCalendar.usNyse
      val bAx = PlotCalendar.businessDayAxis {
        calendar = cal,
        locale = loc,
        first = bStart,
        last = bEnd,
        targetTicks = 6
      }
      val bizDays = BusinessCalendar.businessDaysInRange {
        calendar = cal,
        range = DateRange.closed (bStart, bEnd),
        maxDays = 30
      }
      val bars = Vector.fromList (List.tabulate (List.length bizDays, fn i =>
        let
          val d = List.nth (bizDays, i)
          val base = 150.0 + Real.fromInt i * 0.8
          val (oV, cV) =
            if i = 5 then (base, base) (* Doji bar *)
            else if i mod 2 = 0 then (base - 1.2, base + 1.8) (* Up bar *)
            else (base + 1.5, base - 1.4) (* Down bar *)
        in
          {
            date = d,
            openVal = oV,
            highVal = Real.max (oV, cV) + 1.3,
            lowVal = Real.min (oV, cV) - 1.1,
            closeVal = cV
          }
        end))
      val avgSeries = Vector.map (fn b => {date = #date b, value = 0.5 * (#openVal b + #closeVal b)}) bars
      val upCol = Color.fromRgb8 (24, 150, 75)
      val dnCol = Color.fromRgb8 (200, 45, 45)
      val candleLayers =
        PlotCalendar.candlestick2d {
          axis = bAx, upColor = upCol, downColor = dnCol, bodyWidthRatio = 0.65
        } bars
        @ [Plot.withLabel "Mid" (Plot.withColor (Color.fromRgb8 (35, 80, 170)) (PlotCalendar.businessSeries2d bAx avgSeries))]
      val ohlcLayers =
        PlotCalendar.ohlcBars2d {
          axis = bAx, upColor = upCol, downColor = dnCol
        } bars
      val pCandle =
        PlotCalendar.applyBusinessDayXAxis bAx
          (Plot.withSizePt (340.0, 180.0) (Plot.withTitle "Candlesticks (NYSE)" (Plot.plot2d candleLayers)))
      val pOhlc =
        PlotCalendar.applyBusinessDayXAxis bAx
          (Plot.withSizePt (340.0, 160.0) (Plot.withTitle "OHLC Bars (NYSE)" (Plot.plot2d ohlcLayers)))
      val figFin = Plot.col 8.0 [Plot.single pCandle, Plot.single pOhlc]
      val cfFin = Plot.compile book figFin
      val imgFin = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figFin
      val pv0 = Vector.sub (#panels2d cfFin, 0)
      val (bxLo, bxHi) = #xLim pv0
      val expectedMaxSlot = Real.fromInt (List.length bizDays - 1)
    in
      check ("instantSeries2d plot rasterizes cleanly",
        Image.width imgInst > 200 andalso countNonBgPixels (imgInst, Color.white) > 300);

      check ("business-day candlestick + OHLC multi-panel figure compiles with padded slot limits",
        Vector.length (#panels2d cfFin) = 2
        andalso approx (1.0e~9, bxLo, ~0.5)
        andalso approx (1.0e~9, bxHi, expectedMaxSlot + 0.5)
        andalso List.length bizDays = 15);

      check ("financial candlestick + OHLC figure renders non-empty ink pixels",
        Image.width imgFin > 200 andalso Image.height imgFin > 250
        andalso countNonBgPixels (imgFin, Color.white) > 800)
    end

  fun testNonGregorianCalendarPlot () =
    let
      val book = FontBook.default ()
      val d0 = ymd (2024, 1, 1)
      val d1 = ymd (2024, 6, 30)
      val hebAx = PlotCalendar.dateAxis {
        system = CalendarSystem.Hebrew,
        locale = CalendarFormat.enUsLocale,
        first = d0,
        last = d1,
        targetTicks = 6
      }
      val obs = Vector.tabulate (12, fn i =>
        {date = CivilDate.addDays (d0, i * 15), value = 10.0 + Real.fromInt i * 1.5})
      val p =
        PlotCalendar.applyDateXAxis hebAx
          (Plot.withSizePt (320.0, 180.0)
            (Plot.withTitle "Hebrew 5784 Series"
              (Plot.plot2d [PlotCalendar.timeSeries2d hebAx obs])))
      val sc = Plot.toDraw book (Plot.single p)
    in
      check ("Hebrew calendar axis compiles cleanly to Draw.scene",
        #widthPt sc > 250.0 andalso #heightPt sc > 140.0)
    end

  val tests =
    Test.describe "calendar/plot"
      [Test.it "coordinate-round-trips-and-gap-compression" testCoordinateRoundTrips,
       Test.it "plot-with-custom-ticks" testPlotCustomTicks,
       Test.it "economic-time-series-and-recession-bands" testEconomicTimeSeriesPlot,
       Test.it "instant-and-business-day-candlesticks" testInstantAndBusinessDayCandlesticks,
       Test.it "non-gregorian-calendar-plot" testNonGregorianCalendarPlot]
end

structure PlotCalendarTestsMain =
  Main (struct val name = "calendar/plot" val tests = PlotCalendarTests.tests end)
val () = PlotCalendarTestsMain.main ()
