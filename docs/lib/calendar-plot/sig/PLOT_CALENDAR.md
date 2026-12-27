# signature PLOT_CALENDAR

[Calendar and financial time-series plotting](../README.md) &rsaquo; Time and finance &rsaquo; **PLOT_CALENDAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/calendar/plot/plot\_calendar\_sig.sml](../../../../lib/calendar/plot/plot_calendar_sig.sml) |

## Synopsis

```sml
signature PLOT_CALENDAR
structure PlotCalendar :> PLOT_CALENDAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlotCalendar`](../str/PlotCalendar.md) |  | [lib/calendar/plot/plot\_calendar.sml](../../../../lib/calendar/plot/plot_calendar.sml) |

Demand-loaded economic and financial time-series plotting bridge over
`lib/calendar` and `lib/plot`: multi-scale hierarchical calendar axes,
business-day gap-compressed axes, step-hold policy-rate curves, OHLC
candlesticks, and NBER-style recession/event shading bands.

## Interface

<pre>
signature PLOT_CALENDAR =
sig
  type <a href="#type-date_axis">date_axis</a>
  type <a href="#type-instant_axis">instant_axis</a>
  type <a href="#type-business_day_axis">business_day_axis</a>
  type <a href="#type-ohlc_bar">ohlc_bar</a> = {
    <a href="#fld-ohlc_bar.date">date</a> : CivilDate.t,
    <a href="#fld-ohlc_bar.openval">openVal</a> : real,
    <a href="#fld-ohlc_bar.highval">highVal</a> : real,
    <a href="#fld-ohlc_bar.lowval">lowVal</a> : real,
    <a href="#fld-ohlc_bar.closeval">closeVal</a> : real
  }
  val <a href="#val-dateaxis">dateAxis</a> : {
    <a href="#fld-dateaxis.system">system</a> : CalendarSystem.system,
    <a href="#fld-dateaxis.locale">locale</a> : CalendarFormat.locale,
    <a href="#fld-dateaxis.first">first</a> : CivilDate.t,
    <a href="#fld-dateaxis.last">last</a> : CivilDate.t,
    <a href="#fld-dateaxis.targetticks">targetTicks</a> : int
  } -&gt; date_axis
  val <a href="#val-instantaxis">instantAxis</a> : {
    <a href="#fld-instantaxis.zone">zone</a> : TimeZone.t,
    <a href="#fld-instantaxis.locale">locale</a> : CalendarFormat.locale,
    <a href="#fld-instantaxis.start">start</a> : DateTime.instant,
    <a href="#fld-instantaxis.stop">stop</a> : DateTime.instant,
    <a href="#fld-instantaxis.targetticks">targetTicks</a> : int
  } -&gt; instant_axis
  val <a href="#val-businessdayaxis">businessDayAxis</a> : {
    <a href="#fld-businessdayaxis.calendar">calendar</a> : BusinessCalendar.t,
    <a href="#fld-businessdayaxis.locale">locale</a> : CalendarFormat.locale,
    <a href="#fld-businessdayaxis.first">first</a> : CivilDate.t,
    <a href="#fld-businessdayaxis.last">last</a> : CivilDate.t,
    <a href="#fld-businessdayaxis.targetticks">targetTicks</a> : int
  } -&gt; business_day_axis
  val <a href="#val-datetox">dateToX</a> : date_axis -&gt; CivilDate.t -&gt; real
  val <a href="#val-xtodate">xToDate</a> : date_axis -&gt; real -&gt; CivilDate.t
  val <a href="#val-instanttox">instantToX</a> : instant_axis -&gt; DateTime.instant -&gt; real
  val <a href="#val-xtoinstant">xToInstant</a> : instant_axis -&gt; real -&gt; DateTime.instant
  val <a href="#val-businessdatetox">businessDateToX</a> : business_day_axis -&gt; CivilDate.t -&gt; real
  val <a href="#val-xtobusinessdate">xToBusinessDate</a> : business_day_axis -&gt; real -&gt; CivilDate.t
  val <a href="#val-timeseries2d">timeSeries2d</a> : date_axis -&gt; real CalendarSeries.timed vector -&gt; Plot.layer2d
  val <a href="#val-instantseries2d">instantSeries2d</a> : instant_axis -&gt; real CalendarSeries.instant_obs vector -&gt; Plot.layer2d
  val <a href="#val-businessseries2d">businessSeries2d</a> : business_day_axis -&gt; real CalendarSeries.timed vector -&gt; Plot.layer2d
  val <a href="#val-stephold2d">stepHold2d</a> : date_axis -&gt; real CalendarSeries.timed vector -&gt; Plot.layer2d
  val <a href="#val-candlestick2d">candlestick2d</a> : {
    <a href="#fld-candlestick2d.axis">axis</a> : business_day_axis,
    <a href="#fld-candlestick2d.upcolor">upColor</a> : Color.t,
    <a href="#fld-candlestick2d.downcolor">downColor</a> : Color.t,
    <a href="#fld-candlestick2d.bodywidthratio">bodyWidthRatio</a> : real
  } -&gt; ohlc_bar vector -&gt; Plot.layer2d list
  val <a href="#val-ohlcbars2d">ohlcBars2d</a> : {
    <a href="#fld-ohlcbars2d.axis">axis</a> : business_day_axis,
    <a href="#fld-ohlcbars2d.upcolor">upColor</a> : Color.t,
    <a href="#fld-ohlcbars2d.downcolor">downColor</a> : Color.t
  } -&gt; ohlc_bar vector -&gt; Plot.layer2d list
  val <a href="#val-eventbands2d">eventBands2d</a> : {
    <a href="#fld-eventbands2d.axis">axis</a> : date_axis,
    <a href="#fld-eventbands2d.yrange">yRange</a> : real * real,
    <a href="#fld-eventbands2d.color">color</a> : Color.t,
    <a href="#fld-eventbands2d.opacity">opacity</a> : real
  } -&gt; DateRange.t list -&gt; Plot.layer2d list
  val <a href="#val-verticalevents2d">verticalEvents2d</a> : {
    <a href="#fld-verticalevents2d.axis">axis</a> : date_axis,
    <a href="#fld-verticalevents2d.color">color</a> : Color.t,
    <a href="#fld-verticalevents2d.dash">dash</a> : real list
  } -&gt; (CivilDate.t * string) list -&gt; Plot.layer2d list
  val <a href="#val-applydatexaxis">applyDateXAxis</a> : date_axis -&gt; Plot.plot2d -&gt; Plot.plot2d
  val <a href="#val-applyinstantxaxis">applyInstantXAxis</a> : instant_axis -&gt; Plot.plot2d -&gt; Plot.plot2d
  val <a href="#val-applybusinessdayxaxis">applyBusinessDayXAxis</a> : business_day_axis -&gt; Plot.plot2d -&gt; Plot.plot2d
end
</pre>

### <a name="type-date_axis"></a>`date_axis`

```sml
type date_axis
```

Calendar x-axis coordinate mapping between [`CivilDate.t`](../../calendar/sig/CIVIL_DATE.md#type-t) and plot X [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="type-instant_axis"></a>`instant_axis`

```sml
type instant_axis
```

Instant x-axis coordinate mapping between [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) and plot X [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="type-business_day_axis"></a>`business_day_axis`

```sml
type business_day_axis
```

Business-day compressed x-axis collapsing weekends and holidays into
uniform contiguous integer slots (`businessDaysBetween(origin, d)`).

### <a name="type-ohlc_bar"></a>`ohlc_bar`

```sml
type ohlc_bar = {
  date : CivilDate.t,
  openVal : real,
  highVal : real,
  lowVal : real,
  closeVal : real
}
```

OHLC bar rendered by [`candlestick2d`](#val-candlestick2d) and [`ohlcBars2d`](#val-ohlcbars2d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ohlc_bar.date"></a>`date` | `CivilDate.t` |  |
| <a name="fld-ohlc_bar.openval"></a>`openVal` | `real` |  |
| <a name="fld-ohlc_bar.highval"></a>`highVal` | `real` |  |
| <a name="fld-ohlc_bar.lowval"></a>`lowVal` | `real` |  |
| <a name="fld-ohlc_bar.closeval"></a>`closeVal` | `real` |  |

### <a name="val-dateaxis"></a>`dateAxis`

```sml
val dateAxis : {
  system : CalendarSystem.system,
  locale : CalendarFormat.locale,
  first : CivilDate.t,
  last : CivilDate.t,
  targetTicks : int
} -> date_axis
```

`dateAxis cfg` builds a calendar [`date_axis`](#type-date_axis) spanning `[#first cfg .. #last cfg]` with hierarchical ticks in `#system cfg`.

**Example** `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val d1 = CivilDate.fromYmd {year = 2026, month = 12, day = 31} val ax = dateAxis {system = CalendarSystem.Gregorian, locale = CalendarFormat.enUsLocale, first = d0, last = d1, targetTicks = 6} in xToDate ax (dateToX ax d0) = d0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dateaxis.system"></a>`system` | `CalendarSystem.system` |  |
| <a name="fld-dateaxis.locale"></a>`locale` | `CalendarFormat.locale` |  |
| <a name="fld-dateaxis.first"></a>`first` | `CivilDate.t` |  |
| <a name="fld-dateaxis.last"></a>`last` | `CivilDate.t` |  |
| <a name="fld-dateaxis.targetticks"></a>`targetTicks` | `int` |  |

### <a name="val-instantaxis"></a>`instantAxis`

```sml
val instantAxis : {
  zone : TimeZone.t,
  locale : CalendarFormat.locale,
  start : DateTime.instant,
  stop : DateTime.instant,
  targetTicks : int
} -> instant_axis
```

`instantAxis cfg` builds a timezone-aware [`instant_axis`](#type-instant_axis) spanning `[#start cfg, #stop cfg]` with hierarchical ticks in `#zone cfg`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-instantaxis.zone"></a>`zone` | `TimeZone.t` |  |
| <a name="fld-instantaxis.locale"></a>`locale` | `CalendarFormat.locale` |  |
| <a name="fld-instantaxis.start"></a>`start` | `DateTime.instant` |  |
| <a name="fld-instantaxis.stop"></a>`stop` | `DateTime.instant` |  |
| <a name="fld-instantaxis.targetticks"></a>`targetTicks` | `int` |  |

### <a name="val-businessdayaxis"></a>`businessDayAxis`

```sml
val businessDayAxis : {
  calendar : BusinessCalendar.t,
  locale : CalendarFormat.locale,
  first : CivilDate.t,
  last : CivilDate.t,
  targetTicks : int
} -> business_day_axis
```

`businessDayAxis cfg` builds a gap-compressed [`business_day_axis`](#type-business_day_axis) collapsing non-business days in `#calendar cfg`.

**Example** `let val fri = CivilDate.fromYmd {year = 2026, month = 1, day = 9} val mon = CivilDate.fromYmd {year = 2026, month = 1, day = 12} val ax = businessDayAxis {calendar = BusinessCalendar.isoWeekends, locale = CalendarFormat.enUsLocale, first = fri, last = mon, targetTicks = 4} in Real.== (businessDateToX ax mon - businessDateToX ax fri, 1.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-businessdayaxis.calendar"></a>`calendar` | `BusinessCalendar.t` |  |
| <a name="fld-businessdayaxis.locale"></a>`locale` | `CalendarFormat.locale` |  |
| <a name="fld-businessdayaxis.first"></a>`first` | `CivilDate.t` |  |
| <a name="fld-businessdayaxis.last"></a>`last` | `CivilDate.t` |  |
| <a name="fld-businessdayaxis.targetticks"></a>`targetTicks` | `int` |  |

### <a name="val-datetox"></a>`dateToX`

```sml
val dateToX : date_axis -> CivilDate.t -> real
```

`dateToX axis d` maps civil date `d` to its horizontal plot coordinate along `axis`.

### <a name="val-xtodate"></a>`xToDate`

```sml
val xToDate : date_axis -> real -> CivilDate.t
```

`xToDate axis x` maps finite plot coordinate `x` back to the nearest [`CivilDate.t`](../../calendar/sig/CIVIL_DATE.md#type-t) on `axis`.

**Raises** [`CivilDate.CalendarError`](../../calendar/sig/CIVIL_DATE.md#exn-calendarerror) if `x` is non-finite or out of range.

### <a name="val-instanttox"></a>`instantToX`

```sml
val instantToX : instant_axis -> DateTime.instant -> real
```

`instantToX axis inst` maps UTC instant `inst` to its horizontal plot coordinate along `axis`.

### <a name="val-xtoinstant"></a>`xToInstant`

```sml
val xToInstant : instant_axis -> real -> DateTime.instant
```

`xToInstant axis x` maps finite plot coordinate `x` back to a UTC [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) on `axis`.

**Raises** [`CivilDate.CalendarError`](../../calendar/sig/CIVIL_DATE.md#exn-calendarerror) if `x` is non-finite or out of range.

### <a name="val-businessdatetox"></a>`businessDateToX`

```sml
val businessDateToX : business_day_axis -> CivilDate.t -> real
```

`businessDateToX axis d` maps civil date `d` to its compressed business-day slot index on `axis`.

### <a name="val-xtobusinessdate"></a>`xToBusinessDate`

```sml
val xToBusinessDate : business_day_axis -> real -> CivilDate.t
```

`xToBusinessDate axis x` maps finite slot coordinate `x` back to the nearest business day on `axis`.

**Raises** [`CivilDate.CalendarError`](../../calendar/sig/CIVIL_DATE.md#exn-calendarerror) if `x` is non-finite or out of range.

### <a name="val-timeseries2d"></a>`timeSeries2d`

```sml
val timeSeries2d : date_axis -> real CalendarSeries.timed vector -> Plot.layer2d
```

`timeSeries2d axis obs` builds a 2D line layer plotting date-stamped observations `obs` along `axis`.

![Two-year daily temperature and baseline series with hierarchical Gregorian ticks via applyDateXAxis.](../fig/PLOT_CALENDAR-val-timeseries2d.svg)

<details><summary>Code</summary>

```sml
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
end
```

</details>

### <a name="val-instantseries2d"></a>`instantSeries2d`

```sml
val instantSeries2d : instant_axis -> real CalendarSeries.instant_obs vector -> Plot.layer2d
```

`instantSeries2d axis obs` builds a 2D line layer plotting instant-stamped observations `obs` along `axis`.

![Intraday UTC instant series formatted in UTC-5 via applyInstantXAxis.](../fig/PLOT_CALENDAR-val-instantseries2d.svg)

<details><summary>Code</summary>

```sml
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
end
```

</details>

### <a name="val-businessseries2d"></a>`businessSeries2d`

```sml
val businessSeries2d : business_day_axis -> real CalendarSeries.timed vector -> Plot.layer2d
```

`businessSeries2d axis obs` builds a 2D line layer plotting observations `obs` on gap-compressed `axis`.

### <a name="val-stephold2d"></a>`stepHold2d`

```sml
val stepHold2d : date_axis -> real CalendarSeries.timed vector -> Plot.layer2d
```

`stepHold2d axis obs` builds a zero-order-hold post-step layer along `axis` for policy rates and discrete schedules.

![Zero-order-hold policy rate overlaid with NBER recession shading (eventBands2d) and event markers (verticalEvents2d).](../fig/PLOT_CALENDAR-val-stephold2d.svg)

<details><summary>Code</summary>

```sml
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
end
```

</details>

### <a name="val-candlestick2d"></a>`candlestick2d`

```sml
val candlestick2d : {
  axis : business_day_axis,
  upColor : Color.t,
  downColor : Color.t,
  bodyWidthRatio : real
} -> ohlc_bar vector -> Plot.layer2d list
```

`candlestick2d cfg bars` builds 2D candlestick wick and body layers for OHLC `bars` on `#axis cfg`.

![Gap-compressed NYSE business-day OHLC candlesticks with moving-average overlay via applyBusinessDayXAxis.](../fig/PLOT_CALENDAR-val-candlestick2d.svg)

<details><summary>Code</summary>

```sml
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
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-candlestick2d.axis"></a>`axis` | `business_day_axis` |  |
| <a name="fld-candlestick2d.upcolor"></a>`upColor` | `Color.t` |  |
| <a name="fld-candlestick2d.downcolor"></a>`downColor` | `Color.t` |  |
| <a name="fld-candlestick2d.bodywidthratio"></a>`bodyWidthRatio` | `real` |  |

### <a name="val-ohlcbars2d"></a>`ohlcBars2d`

```sml
val ohlcBars2d : {
  axis : business_day_axis,
  upColor : Color.t,
  downColor : Color.t
} -> ohlc_bar vector -> Plot.layer2d list
```

`ohlcBars2d cfg bars` builds 2D high-low range bars with open/close ticks for `bars` on `#axis cfg`.

![High-low OHLC range bars with open (left) and close (right) ticks on a business-day axis.](../fig/PLOT_CALENDAR-val-ohlcbars2d.svg)

<details><summary>Code</summary>

```sml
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
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ohlcbars2d.axis"></a>`axis` | `business_day_axis` |  |
| <a name="fld-ohlcbars2d.upcolor"></a>`upColor` | `Color.t` |  |
| <a name="fld-ohlcbars2d.downcolor"></a>`downColor` | `Color.t` |  |

### <a name="val-eventbands2d"></a>`eventBands2d`

```sml
val eventBands2d : {
  axis : date_axis,
  yRange : real * real,
  color : Color.t,
  opacity : real
} -> DateRange.t list -> Plot.layer2d list
```

`eventBands2d cfg ranges` builds translucent vertical shading bands across `#yRange cfg` for each date range in `ranges`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eventbands2d.axis"></a>`axis` | `date_axis` |  |
| <a name="fld-eventbands2d.yrange"></a>`yRange` | `real * real` |  |
| <a name="fld-eventbands2d.color"></a>`color` | `Color.t` |  |
| <a name="fld-eventbands2d.opacity"></a>`opacity` | `real` |  |

### <a name="val-verticalevents2d"></a>`verticalEvents2d`

```sml
val verticalEvents2d : {
  axis : date_axis,
  color : Color.t,
  dash : real list
} -> (CivilDate.t * string) list -> Plot.layer2d list
```

`verticalEvents2d cfg events` builds vertical dashed marker lines with optional legend labels for `(date, label)` entries in `events`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verticalevents2d.axis"></a>`axis` | `date_axis` |  |
| <a name="fld-verticalevents2d.color"></a>`color` | `Color.t` |  |
| <a name="fld-verticalevents2d.dash"></a>`dash` | `real list` |  |

### <a name="val-applydatexaxis"></a>`applyDateXAxis`

```sml
val applyDateXAxis : date_axis -> Plot.plot2d -> Plot.plot2d
```

`applyDateXAxis axis plot` locks X limits and installs the hierarchical calendar ticks of `axis` onto `plot`.

### <a name="val-applyinstantxaxis"></a>`applyInstantXAxis`

```sml
val applyInstantXAxis : instant_axis -> Plot.plot2d -> Plot.plot2d
```

`applyInstantXAxis axis plot` locks X limits and installs the zoned instant ticks of `axis` onto `plot`.

### <a name="val-applybusinessdayxaxis"></a>`applyBusinessDayXAxis`

```sml
val applyBusinessDayXAxis : business_day_axis -> Plot.plot2d -> Plot.plot2d
```

`applyBusinessDayXAxis axis plot` locks X limits and installs the gap-compressed business-day ticks of `axis` onto `plot`.

---

<sub>Generated by runedoc from lib/calendar/plot/plot\_calendar\_sig.sml; do not edit.</sub>
