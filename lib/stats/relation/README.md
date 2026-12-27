# Stats Relation

<!-- Area: Numerical computing and statistics -->

Relational DataFrame bridges between `lib/relation` (`Rel.t`),
`lib/calendar` (`CalendarSeries.timed`), and `lib/stats`, providing Wilkinson
formula design-matrix materialization (`modelMatrix`, `mixedModelData`,
`survivalData`, `panelData`), chronological time-series extraction
(`timeSeriesColumn`), formula-driven model wrappers, and `broom`-style
`tidy*`, `glance*`, and `augment*` relational tables.

`lib/stats/relation` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/stats.md` (`D1`, `D11`).
