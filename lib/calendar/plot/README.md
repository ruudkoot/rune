# Calendar and financial time-series plotting

<!-- Area: Time and finance -->

Demand-loaded economic and financial time-series plotting bridge over
`lib/calendar`, `lib/viz`, and `lib/plot`.

Provides `PlotCalendar` for hierarchical multi-scale Gregorian, non-Gregorian,
and fiscal `dateAxis` mappings; timezone-aware `instantAxis` mappings;
gap-compressed `businessDayAxis` mappings collapsing weekends and exchange
holidays into contiguous integer slots; `timeSeries2d`, `instantSeries2d`,
`businessSeries2d`, and zero-order-hold `stepHold2d` layers; `candlestick2d`
and `ohlcBars2d` financial OHLC layers; `eventBands2d` recession shading and
`verticalEvents2d` markers; and `applyDateXAxis`, `applyInstantXAxis`, and
`applyBusinessDayXAxis` helpers.

`lib/calendar/plot` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/calendar.md` (`D9`) and
`docs/plans/lib/lib-refactor4.md` (`D7`, `M7`).

## Modules

- `PlotCalendar` -- calendar, UTC instant, and gap-compressed business-day axes, financial OHLC candlesticks, step-hold series, and event bands over `Plot`.
