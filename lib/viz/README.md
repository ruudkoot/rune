# Visualization Primitives

<!-- Area: Graphics -->

Shared pure-SML visualization scales, themes, text/halo helpers, legends,
2D label placement, and heterogeneous multi-panel figure composition.

Provides `VizTheme` for shared typography, palettes, and curated presets
(`publication`, `classic`, `minimal`, `ggplotGray`, `dark`, `tufte`, `tikz`);
`VizText` for shared mixed-math/prose `layoutText`, anchored `drawText`,
stroked `haloNode` outlines, canonical `legend_pos`, and `image_options`;
`VizScale` for continuous (`Linear`, `Log10`, `LogBase`, `Symlog`, `Sqrt`,
`Reverse`), perceptual Oklab color (`Sequential`, `Diverging`, `Categorical`,
`Binned`), and size (`AreaLinear`, `RadiusLinear`, `LogSize`) scales with
Talbot-Lin-Hanrahan (2010) Extended Wilkinson tick placement; `VizLegend` for
discrete swatch/shape/line legends, continuous vertical/horizontal Oklab
colorbars, nested bubble/node-size legends, and classified binned legends;
`VizFigure` for heterogeneous multi-panel figure composition (`grid`, `row`,
`col`, `inset`) with extensible payloads and supersampled rasterization; and
`VizLabel` for deterministic `Geom2dSpatial` R-tree + simulated-annealing 2D
collision-free label placement. Pure native with zero external file format
dependencies and Rune-only.
