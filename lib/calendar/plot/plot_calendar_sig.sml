(* Demand-loaded economic and financial time-series plotting bridge over
   `lib/calendar` and `lib/plot`: multi-scale hierarchical calendar axes,
   business-day gap-compressed axes, step-hold policy-rate curves, OHLC
   candlesticks, and NBER-style recession/event shading bands.

   Area: Time and finance *)
signature PLOT_CALENDAR =
sig
  (* Calendar x-axis coordinate mapping between `CivilDate.t` and plot X `real`. *)
  type date_axis

  (* Instant x-axis coordinate mapping between `DateTime.instant` and plot X `real`. *)
  type instant_axis

  (* Business-day compressed x-axis collapsing weekends and holidays into
     uniform contiguous integer slots (`businessDaysBetween(origin, d)`). *)
  type business_day_axis

  (* OHLC bar rendered by `candlestick2d` and `ohlcBars2d`. *)
  type ohlc_bar = {
    date : CivilDate.t,
    openVal : real,
    highVal : real,
    lowVal : real,
    closeVal : real
  }

  (* `dateAxis cfg` builds a calendar `date_axis` spanning `[#first cfg .. #last cfg]` with hierarchical ticks in `#system cfg`.

     Example: `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val d1 = CivilDate.fromYmd {year = 2026, month = 12, day = 31} val ax = dateAxis {system = CalendarSystem.Gregorian, locale = CalendarFormat.enUsLocale, first = d0, last = d1, targetTicks = 6} in xToDate ax (dateToX ax d0) = d0 end` *)
  val dateAxis : {
    system : CalendarSystem.system,
    locale : CalendarFormat.locale,
    first : CivilDate.t,
    last : CivilDate.t,
    targetTicks : int
  } -> date_axis

  (* `instantAxis cfg` builds a timezone-aware `instant_axis` spanning `[#start cfg, #stop cfg]` with hierarchical ticks in `#zone cfg`. *)
  val instantAxis : {
    zone : TimeZone.t,
    locale : CalendarFormat.locale,
    start : DateTime.instant,
    stop : DateTime.instant,
    targetTicks : int
  } -> instant_axis

  (* `businessDayAxis cfg` builds a gap-compressed `business_day_axis` collapsing non-business days in `#calendar cfg`.

     Example: `let val fri = CivilDate.fromYmd {year = 2026, month = 1, day = 9} val mon = CivilDate.fromYmd {year = 2026, month = 1, day = 12} val ax = businessDayAxis {calendar = BusinessCalendar.isoWeekends, locale = CalendarFormat.enUsLocale, first = fri, last = mon, targetTicks = 4} in Real.== (businessDateToX ax mon - businessDateToX ax fri, 1.0) end` *)
  val businessDayAxis : {
    calendar : BusinessCalendar.t,
    locale : CalendarFormat.locale,
    first : CivilDate.t,
    last : CivilDate.t,
    targetTicks : int
  } -> business_day_axis

  (* `dateToX axis d` maps civil date `d` to its horizontal plot coordinate along `axis`. *)
  val dateToX : date_axis -> CivilDate.t -> real

  (* `xToDate axis x` maps finite plot coordinate `x` back to the nearest `CivilDate.t` on `axis`.

     Raises: `CivilDate.CalendarError` if `x` is non-finite or out of range. *)
  val xToDate : date_axis -> real -> CivilDate.t

  (* `instantToX axis inst` maps UTC instant `inst` to its horizontal plot coordinate along `axis`. *)
  val instantToX : instant_axis -> DateTime.instant -> real

  (* `xToInstant axis x` maps finite plot coordinate `x` back to a UTC `DateTime.instant` on `axis`.

     Raises: `CivilDate.CalendarError` if `x` is non-finite or out of range. *)
  val xToInstant : instant_axis -> real -> DateTime.instant

  (* `businessDateToX axis d` maps civil date `d` to its compressed business-day slot index on `axis`. *)
  val businessDateToX : business_day_axis -> CivilDate.t -> real

  (* `xToBusinessDate axis x` maps finite slot coordinate `x` back to the nearest business day on `axis`.

     Raises: `CivilDate.CalendarError` if `x` is non-finite or out of range. *)
  val xToBusinessDate : business_day_axis -> real -> CivilDate.t

  (* `timeSeries2d axis obs` builds a 2D line layer plotting date-stamped observations `obs` along `axis`.

     Figure: Two-year daily temperature and baseline series with hierarchical Gregorian ticks via `applyDateXAxis`.

         let
           val d0 = CivilDate.fromYmd {year = 2024, month = 1, day = 1}
           val d1 = CivilDate.fromYmd {year = 2025, month = 12, day = 31}
           val ax = dateAxis {
             system = CalendarSystem.Gregorian,
             locale = CalendarFormat.enUsLocale,
             first = d0, last = d1, targetTicks = 6
           }
           val temp = Vector.tabulate (25, fn m =>
             let val t = Real.fromInt m
             in {date = CivilDate.addDays (d0, m * 30),
                 value = 13.0 + 9.5 * Math.sin (0.5236 * t - 1.4)} end)
           val norm = Vector.tabulate (25, fn m =>
             {date = CivilDate.addDays (d0, m * 30), value = 13.0})
         in
           Plot.toDraw (FontBook.default ())
             (Plot.single
               (applyDateXAxis ax
                 (Plot.withSizePt (420.0, 240.0)
                   (Plot.withTitle "Monthly Mean Temperature"
                     (Plot.withYLabel "Temp (C)"
                       (Plot.plot2d [
                         Plot.withLabel "Observed" (timeSeries2d ax temp),
                         Plot.withLabel "Normal" (Plot.withDash [4.0, 3.0] (timeSeries2d ax norm))
                       ]))))))
         end *)
  val timeSeries2d : date_axis -> real CalendarSeries.timed vector -> Plot.layer2d

  (* `instantSeries2d axis obs` builds a 2D line layer plotting instant-stamped observations `obs` along `axis`.

     Figure: Intraday UTC instant series formatted in UTC-5 via `applyInstantXAxis`.

         let
           fun utc (h, m) =
             DateTime.instantFromUtcPlain
               (DateTime.makePlain (CivilDate.fromYmd {year = 2026, month = 6, day = 1},
                                    TimeOfDay.fromHms {hour = h, minute = m, second = 0}))
           val t0 = utc (13, 30)
           val t1 = utc (20, 0)
           val ax = instantAxis {
             zone = TimeZone.fixedOffset ~18000,
             locale = CalendarFormat.enUsLocale,
             start = t0, stop = t1, targetTicks = 6
           }
           val obs = Vector.tabulate (20, fn k =>
             let
               val inst = DateTime.instantAdd (t0, DateTime.durationFromSeconds (IntInf.fromInt (k * 1200)))
               val x = Real.fromInt k
             in {instant = inst, value = 100.0 + 0.35 * x + 1.4 * Math.sin (0.55 * x)} end)
         in
           Plot.toDraw (FontBook.default ())
             (Plot.single
               (applyInstantXAxis ax
                 (Plot.withSizePt (420.0, 240.0)
                   (Plot.withTitle "Intraday Session (UTC-5)"
                     (Plot.withYLabel "Index"
                       (Plot.plot2d [Plot.withLabel "Composite" (instantSeries2d ax obs)]))))))
         end *)
  val instantSeries2d : instant_axis -> real CalendarSeries.instant_obs vector -> Plot.layer2d

  (* `businessSeries2d axis obs` builds a 2D line layer plotting observations `obs` on gap-compressed `axis`. *)
  val businessSeries2d : business_day_axis -> real CalendarSeries.timed vector -> Plot.layer2d

  (* `stepHold2d axis obs` builds a zero-order-hold post-step layer along `axis` for policy rates and discrete schedules.

     Figure: Zero-order-hold policy rate overlaid with NBER recession shading (`eventBands2d`) and event markers (`verticalEvents2d`).

         let
           fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}
           val ax = dateAxis {
             system = CalendarSystem.Gregorian,
             locale = CalendarFormat.enUsLocale,
             first = ymd (2020, 1, 1), last = ymd (2025, 12, 31), targetTicks = 6
           }
           val policyObs = Vector.fromList [
             {date = ymd (2020, 1, 1), value = 1.75},
             {date = ymd (2020, 3, 15), value = 0.25},
             {date = ymd (2022, 3, 16), value = 0.50},
             {date = ymd (2022, 11, 2), value = 4.00},
             {date = ymd (2023, 7, 26), value = 5.50},
             {date = ymd (2024, 9, 18), value = 5.00},
             {date = ymd (2025, 12, 1), value = 3.75}
           ]
           val cpiObs = Vector.fromList [
             {date = ymd (2020, 1, 15), value = 2.3},
             {date = ymd (2020, 6, 15), value = 0.6},
             {date = ymd (2021, 6, 15), value = 5.4},
             {date = ymd (2022, 6, 15), value = 9.1},
             {date = ymd (2023, 6, 15), value = 3.0},
             {date = ymd (2024, 6, 15), value = 3.0},
             {date = ymd (2025, 6, 15), value = 2.4}
           ]
           val bands = eventBands2d {
             axis = ax, yRange = (0.0, 10.0),
             color = Color.fromRgb8 (145, 152, 168), opacity = 0.6
           } [DateRange.closed (ymd (2020, 2, 1), ymd (2020, 4, 30))]
           val events = verticalEvents2d {
             axis = ax, color = Color.fromRgb8 (185, 55, 55), dash = [4.0, 3.0]
           } [(ymd (2020, 3, 15), "Emergency Cut"), (ymd (2022, 3, 16), "Tightening")]
           val layers =
             bands
             @ [Plot.withLabel "US CPI YoY" (Plot.withColor (Color.fromRgb8 (30, 100, 190)) (timeSeries2d ax cpiObs)),
                Plot.withLabel "Policy Rate" (Plot.withColor (Color.fromRgb8 (215, 95, 20)) (stepHold2d ax policyObs))]
             @ events
         in
           Plot.toDraw (FontBook.default ())
             (Plot.single
               (applyDateXAxis ax
                 (Plot.withSizePt (440.0, 250.0)
                   (Plot.withTitle "Policy Rate, CPI & Recession Shading"
                     (Plot.withYLabel "Percent (%)"
                       (Plot.withLegend Plot.LegendOutsideRight (Plot.plot2d layers)))))))
         end *)
  val stepHold2d : date_axis -> real CalendarSeries.timed vector -> Plot.layer2d

  (* `candlestick2d cfg bars` builds 2D candlestick wick and body layers for OHLC `bars` on `#axis cfg`.

     Figure: Gap-compressed NYSE business-day OHLC candlesticks with moving-average overlay via `applyBusinessDayXAxis`.

         let
           fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}
           val d0 = ymd (2026, 1, 5)
           val d1 = ymd (2026, 1, 26)
           val cal = BusinessCalendar.usNyse
           val ax = businessDayAxis {
             calendar = cal, locale = CalendarFormat.enUsLocale,
             first = d0, last = d1, targetTicks = 6
           }
           val days = BusinessCalendar.businessDaysInRange {
             calendar = cal, range = DateRange.closed (d0, d1), maxDays = 30
           }
           val bars = Vector.fromList (List.tabulate (List.length days, fn i =>
             let
               val base = 150.0 + Real.fromInt i * 0.8 + 1.8 * Math.sin (0.6 * Real.fromInt i)
               val (oV, cV) =
                 if i = 5 then (base, base)
                 else if i mod 2 = 0 then (base - 1.1, base + 1.7)
                 else (base + 1.4, base - 1.2)
             in
               {date = List.nth (days, i), openVal = oV,
                highVal = Real.max (oV, cV) + 1.2,
                lowVal = Real.min (oV, cV) - 1.0, closeVal = cV}
             end))
           val mid = Vector.map (fn b => {date = #date b, value = 0.5 * (#openVal b + #closeVal b)}) bars
           val layers =
             candlestick2d {
               axis = ax, upColor = Color.fromRgb8 (24, 150, 75),
               downColor = Color.fromRgb8 (200, 45, 45), bodyWidthRatio = 0.65
             } bars
             @ [Plot.withLabel "Mid" (Plot.withColor (Color.fromRgb8 (35, 80, 170)) (businessSeries2d ax mid))]
         in
           Plot.toDraw (FontBook.default ())
             (Plot.single
               (applyBusinessDayXAxis ax
                 (Plot.withSizePt (440.0, 250.0)
                   (Plot.withTitle "NYSE Business-Day Candlesticks"
                     (Plot.withYLabel "Price ($)" (Plot.plot2d layers))))))
         end *)
  val candlestick2d : {
    axis : business_day_axis,
    upColor : Color.t,
    downColor : Color.t,
    bodyWidthRatio : real
  } -> ohlc_bar vector -> Plot.layer2d list

  (* `ohlcBars2d cfg bars` builds 2D high-low range bars with open/close ticks for `bars` on `#axis cfg`.

     Figure: High-low OHLC range bars with open (left) and close (right) ticks on a business-day axis.

         let
           fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}
           val d0 = ymd (2026, 1, 5)
           val d1 = ymd (2026, 1, 26)
           val cal = BusinessCalendar.usNyse
           val ax = businessDayAxis {
             calendar = cal, locale = CalendarFormat.enUsLocale,
             first = d0, last = d1, targetTicks = 6
           }
           val days = BusinessCalendar.businessDaysInRange {
             calendar = cal, range = DateRange.closed (d0, d1), maxDays = 30
           }
           val bars = Vector.fromList (List.tabulate (List.length days, fn i =>
             let
               val base = 150.0 + Real.fromInt i * 0.8 + 1.8 * Math.sin (0.6 * Real.fromInt i)
               val (oV, cV) =
                 if i mod 3 = 0 then (base + 1.4, base - 1.2)
                 else (base - 1.1, base + 1.7)
             in
               {date = List.nth (days, i), openVal = oV,
                highVal = Real.max (oV, cV) + 1.3,
                lowVal = Real.min (oV, cV) - 1.1, closeVal = cV}
             end))
           val layers = ohlcBars2d {
             axis = ax, upColor = Color.fromRgb8 (24, 150, 75),
             downColor = Color.fromRgb8 (200, 45, 45)
           } bars
         in
           Plot.toDraw (FontBook.default ())
             (Plot.single
               (applyBusinessDayXAxis ax
                 (Plot.withSizePt (440.0, 240.0)
                   (Plot.withTitle "NYSE OHLC Range Bars"
                     (Plot.withYLabel "Price ($)" (Plot.plot2d layers))))))
         end *)
  val ohlcBars2d : {
    axis : business_day_axis,
    upColor : Color.t,
    downColor : Color.t
  } -> ohlc_bar vector -> Plot.layer2d list

  (* `eventBands2d cfg ranges` builds translucent vertical shading bands across `#yRange cfg` for each date range in `ranges`. *)
  val eventBands2d : {
    axis : date_axis,
    yRange : real * real,
    color : Color.t,
    opacity : real
  } -> DateRange.t list -> Plot.layer2d list

  (* `verticalEvents2d cfg events` builds vertical dashed marker lines with optional legend labels for `(date, label)` entries in `events`. *)
  val verticalEvents2d : {
    axis : date_axis,
    color : Color.t,
    dash : real list
  } -> (CivilDate.t * string) list -> Plot.layer2d list

  (* `applyDateXAxis axis plot` locks X limits and installs the hierarchical calendar ticks of `axis` onto `plot`. *)
  val applyDateXAxis : date_axis -> Plot.plot2d -> Plot.plot2d

  (* `applyInstantXAxis axis plot` locks X limits and installs the zoned instant ticks of `axis` onto `plot`. *)
  val applyInstantXAxis : instant_axis -> Plot.plot2d -> Plot.plot2d

  (* `applyBusinessDayXAxis axis plot` locks X limits and installs the gap-compressed business-day ticks of `axis` onto `plot`. *)
  val applyBusinessDayXAxis : business_day_axis -> Plot.plot2d -> Plot.plot2d
end
