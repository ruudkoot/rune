# Visualization Primitives

<!-- Area: Graphics -->

Shared pure-SML visualization scales, visual themes, legends, and
heterogeneous multi-panel figure composition for plotting and graph diagrams.

Provides `VizScale` for continuous (`Linear`, `Log10`, `LogBase`, `Symlog`,
`Sqrt`, `Reverse`), perceptual Oklab color (`Sequential`, `Diverging`,
`Categorical`), and size (`AreaLinear`, `RadiusLinear`, `LogSize`) scales
with Talbot-Lin-Hanrahan (2010) Extended Wilkinson tick placement; `VizTheme`
for shared typography, palettes, and curated presets (`publication`, `classic`,
`minimal`, `ggplotGray`, `dark`, `tufte`, `tikz`); `VizLegend` for discrete
swatch/shape/line legends, continuous vertical/horizontal Oklab colorbars, and
nested bubble/node-size legends; and `VizFigure` for heterogeneous multi-panel
figure composition (`grid`, `row`, `col`, `inset`) with extensible payloads.
Pure native with zero external file format dependencies and Rune-only.
