(* Demand-loaded economic and financial time-series plotting bridge over
   `lib/calendar` and `lib/plot`: multi-scale hierarchical calendar axes,
   business-day gap-compressed axes, step-hold policy-rate curves, OHLC
   candlesticks, and NBER-style recession/event shading bands.

   Area: Graphics *)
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

  (* `timeSeries2d axis obs` builds a 2D line layer plotting date-stamped observations `obs` along `axis`. *)
  val timeSeries2d : date_axis -> real CalendarSeries.timed vector -> Plot.layer2d

  (* `instantSeries2d axis obs` builds a 2D line layer plotting instant-stamped observations `obs` along `axis`. *)
  val instantSeries2d : instant_axis -> real CalendarSeries.instant_obs vector -> Plot.layer2d

  (* `businessSeries2d axis obs` builds a 2D line layer plotting observations `obs` on gap-compressed `axis`. *)
  val businessSeries2d : business_day_axis -> real CalendarSeries.timed vector -> Plot.layer2d

  (* `stepHold2d axis obs` builds a zero-order-hold post-step layer along `axis` for policy rates and discrete schedules. *)
  val stepHold2d : date_axis -> real CalendarSeries.timed vector -> Plot.layer2d

  (* `candlestick2d cfg bars` builds 2D candlestick wick and body layers for OHLC `bars` on `#axis cfg`. *)
  val candlestick2d : {
    axis : business_day_axis,
    upColor : Color.t,
    downColor : Color.t,
    bodyWidthRatio : real
  } -> ohlc_bar vector -> Plot.layer2d list

  (* `ohlcBars2d cfg bars` builds 2D high-low range bars with open/close ticks for `bars` on `#axis cfg`. *)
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
