# Font shaping, LaTeX math, and rasterization

<!-- Area: Graphics -->

Pure Standard ML font discovery, Unicode UAX #9/14/24 segmentation, OpenType
`GDEF`/`GSUB`/`GPOS` shaping, LaTeX math and OpenType `MATH` typesetting,
Knuth-Plass paragraph layout, and analytical glyph rasterization.

Provides `FontBook` for CSS Fonts Level 4 font resolution, optical-size
matching, matched text-and-math typeface pairs (`latinModernPair`,
`dejaVuPair`), and an embedded pure-SML vector text and math fallback font;
`FontBidi` for UAX #9 bidirectional reordering, UAX #24 script itemization,
and UAX #14 line break opportunities; `FontShape` for full OpenType `GDEF`,
`GSUB` (Lookups 1..8), and `GPOS` (Lookups 1..9) shaping with `kern` fallback
and Arabic contextual joining; `FontMath` for LaTeX math parsing and ISO/IEC
14496-22 OpenType `MATH` plus Knuth Appendix G layout; `FontLayout` for
greedy and Knuth-Plass optimal line breaking with mixed prose and inline math
on a shared baseline; and `FontRaster` for stem and blue-zone auto-hinting,
analytical signed-trapezoid grayscale, 5-tap FIR LCD subpixel, and signed
distance field rasterization with a bounded LRU cache. This is a Rune-only
library (see `docs/plans/lib/plot.md`, decision D9).
