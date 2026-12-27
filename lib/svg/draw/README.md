# SVG Drawing and Rasterization

<!-- Area: Graphics -->

Bidirectional SVG 1.1 / SVG 2 <-> `Draw.scene` bridge and pure-SML SVG
software rasterizer (`SvgDraw`), split out of `lib/svg` so core SVG DOM,
parsing, styling, editing, and validation remain Tier B without `font`,
`draw`, `opentype`, `image`, or `png` dependencies.
