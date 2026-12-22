# Mathematical and statistical plotting

<!-- Area: Graphics -->

Pure native Standard ML 2D and 3D mathematical function plotting, statistical
graphics, and typed Grammar-of-Graphics faceting over `lib/math/float`, `lib/math/stats`,
`lib/font`, `lib/draw`, and `lib/viz`.

Uses `VizScale` from `lib/viz` for continuous, logarithmic, symlog, square-root,
and perceptual colormap scales with Talbot-Lin-Hanrahan (2010) Extended Wilkinson
tick placement; `PlotTheme` extending `VizTheme.t` for publication and scientific
visual themes backed by `FontBook.latinModernPair` optical typography and inline
LaTeX math; `Plot` for delayed adaptive SML closure sampling with automatic pole
and jump discontinuity splitting, asymptotic-decider Marching Squares contours,
Jobard-Lefer streamlines, ODE phase portraits, `Oklch` complex domain coloring,
3D surfaces and attractors, R and ggplot2 statistical layers, multi-panel
heterogeneous figures unified with `VizFigure.t`, and interaction-ready
`Plot.compile` with inverse transforms and geometric `hitTestFigure`; `PlotStat`
for polymorphic record-projected aesthetics and `facetWrap`/`facetGrid` small
multiples; and demand-loaded `PlotCalendar` over `lib/calendar` for civil-date,
instant, and gap-compressed business-day axes, recession bands, step-hold series,
and OHLC candlesticks. Pure native with zero external file format dependencies
and Rune-only (see `docs/plans/lib/plot.md`, decisions D2, D3, D6-D9, and D11).
