# structure PlotCalendar

[Calendar and financial time-series plotting](../README.md) &rsaquo; Time and finance &rsaquo; [Structures](../structures.md) &rsaquo; **PlotCalendar**

|  |  |
| --- | --- |
| Signature | [`PLOT_CALENDAR`](../sig/PLOT_CALENDAR.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/calendar/plot/plot\_calendar.sml](../../../../lib/calendar/plot/plot_calendar.sml) |

## Synopsis

```sml
structure PlotCalendar :> PLOT_CALENDAR
```

## Members

What each means is on [`PLOT_CALENDAR`](../sig/PLOT_CALENDAR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`business_day_axis`](../sig/PLOT_CALENDAR.md#type-business_day_axis) | *a type of its own* |
| type | [`date_axis`](../sig/PLOT_CALENDAR.md#type-date_axis) | *a type of its own* |
| type | [`instant_axis`](../sig/PLOT_CALENDAR.md#type-instant_axis) | *a type of its own* |
| type | [`ohlc_bar`](../sig/PLOT_CALENDAR.md#type-ohlc_bar) | `{closeVal : real, date : CivilDate.t, highVal : real, lowVal : real, openVal : real}` |
| val | [`applyBusinessDayXAxis`](../sig/PLOT_CALENDAR.md#val-applybusinessdayxaxis) | `business_day_axis -> Plot.plot2d -> Plot.plot2d` |
| val | [`applyDateXAxis`](../sig/PLOT_CALENDAR.md#val-applydatexaxis) | `date_axis -> Plot.plot2d -> Plot.plot2d` |
| val | [`applyInstantXAxis`](../sig/PLOT_CALENDAR.md#val-applyinstantxaxis) | `instant_axis -> Plot.plot2d -> Plot.plot2d` |
| val | [`businessDateToX`](../sig/PLOT_CALENDAR.md#val-businessdatetox) | `business_day_axis -> CivilDate.t -> real` |
| val | [`businessDayAxis`](../sig/PLOT_CALENDAR.md#val-businessdayaxis) | `{calendar : BusinessCalendar.t, first : CivilDate.t, last : CivilDate.t, locale : {amPm : string * string, eraName : CalendarSystem.system * int -> string, leapMonthPrefix : string, monthsAbbr : CalendarSystem.system -> string vector, monthsWide : CalendarSystem.system -> string vector, quartersAbbr : string vector, quartersWide : string vector, tag : string, weekdaysAbbr : string vector, weekdaysNarrow : string vector, weekdaysWide : string vector}, targetTicks : int} -> business_day_axis` |
| val | [`businessSeries2d`](../sig/PLOT_CALENDAR.md#val-businessseries2d) | `business_day_axis -> {date : CivilDate.t, value : real} vector -> Plot.layer2d` |
| val | [`candlestick2d`](../sig/PLOT_CALENDAR.md#val-candlestick2d) | `{axis : business_day_axis, bodyWidthRatio : real, downColor : Color.t, upColor : Color.t} -> ohlc_bar vector -> Plot.layer2d list` |
| val | [`dateAxis`](../sig/PLOT_CALENDAR.md#val-dateaxis) | `{first : CivilDate.t, last : CivilDate.t, locale : {amPm : string * string, eraName : CalendarSystem.system * int -> string, leapMonthPrefix : string, monthsAbbr : CalendarSystem.system -> string vector, monthsWide : CalendarSystem.system -> string vector, quartersAbbr : string vector, quartersWide : string vector, tag : string, weekdaysAbbr : string vector, weekdaysNarrow : string vector, weekdaysWide : string vector}, system : CalendarSystem.system, targetTicks : int} -> date_axis` |
| val | [`dateToX`](../sig/PLOT_CALENDAR.md#val-datetox) | `date_axis -> CivilDate.t -> real` |
| val | [`eventBands2d`](../sig/PLOT_CALENDAR.md#val-eventbands2d) | `{axis : date_axis, color : Color.t, opacity : real, yRange : real * real} -> DateRange.t list -> Plot.layer2d list` |
| val | [`instantAxis`](../sig/PLOT_CALENDAR.md#val-instantaxis) | `{locale : {amPm : string * string, eraName : CalendarSystem.system * int -> string, leapMonthPrefix : string, monthsAbbr : CalendarSystem.system -> string vector, monthsWide : CalendarSystem.system -> string vector, quartersAbbr : string vector, quartersWide : string vector, tag : string, weekdaysAbbr : string vector, weekdaysNarrow : string vector, weekdaysWide : string vector}, start : DateTime.instant, stop : DateTime.instant, targetTicks : int, zone : TimeZone.t} -> instant_axis` |
| val | [`instantSeries2d`](../sig/PLOT_CALENDAR.md#val-instantseries2d) | `instant_axis -> {instant : DateTime.instant, value : real} vector -> Plot.layer2d` |
| val | [`instantToX`](../sig/PLOT_CALENDAR.md#val-instanttox) | `instant_axis -> DateTime.instant -> real` |
| val | [`ohlcBars2d`](../sig/PLOT_CALENDAR.md#val-ohlcbars2d) | `{axis : business_day_axis, downColor : Color.t, upColor : Color.t} -> ohlc_bar vector -> Plot.layer2d list` |
| val | [`stepHold2d`](../sig/PLOT_CALENDAR.md#val-stephold2d) | `date_axis -> {date : CivilDate.t, value : real} vector -> Plot.layer2d` |
| val | [`timeSeries2d`](../sig/PLOT_CALENDAR.md#val-timeseries2d) | `date_axis -> {date : CivilDate.t, value : real} vector -> Plot.layer2d` |
| val | [`verticalEvents2d`](../sig/PLOT_CALENDAR.md#val-verticalevents2d) | `{axis : date_axis, color : Color.t, dash : real list} -> (CivilDate.t * string) list -> Plot.layer2d list` |
| val | [`xToBusinessDate`](../sig/PLOT_CALENDAR.md#val-xtobusinessdate) | `business_day_axis -> real -> CivilDate.t` |
| val | [`xToDate`](../sig/PLOT_CALENDAR.md#val-xtodate) | `date_axis -> real -> CivilDate.t` |
| val | [`xToInstant`](../sig/PLOT_CALENDAR.md#val-xtoinstant) | `instant_axis -> real -> DateTime.instant` |

---

<sub>Generated by runedoc from lib/calendar/plot/plot\_calendar.sml; do not edit.</sub>
