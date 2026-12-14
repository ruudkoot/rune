# Roadmap: Font Rendering, 2D/3D Vector Graphics & Rasterization, and Mathematical & Statistical Plotting

XML Part 1 ([xml.md](xml.md), `c721e789cb`), XML Part 2
([xml-part2.md](xml-part2.md), `0b21e11455`), SVG / CSS / 2D Geometry / Color /
Compression ([svg.md](svg.md), `68a43e2e9b`), Raster Images / ICC / Exif /
PNG-3 / JPEG ([image.md](image.md), `975bd07569`), and TIFF 6.0 / OpenType /
PDF 1.7 & 2.0 ([pdf.md](pdf.md), `5b57373796`) established Rune's XML, CSS,
2D geometry, perceptual colorimetry, OpenType parsing/authoring/subsetting,
ICC/Exif/raster image codecs, SVG 1.1/2 DOM, and PDF 1.7/2.0 writer
foundations. Building directly on those sealed interfaces—and keeping
`lib/unicode`, the compiler build plans (`rune.plan`, `runedoc.plan`,
`runeopt.plan`, `runeisa.plan`), and
[libhosts.sml](../../../tests/runner/libhosts.sml) untouched—this roadmap plans
**five strictly acyclic, Rune-only pure-SML '97 libraries** (`lib/geom3d`,
`lib/math`, `lib/font`, `lib/draw`, and `lib/plot`) plus **non-breaking
demand-loaded vector format bridges in `lib/svg` (`SvgDraw`) and `lib/pdf`
(`PdfDraw`)** mirroring Rune's raster stack (`{lib/png, lib/jpeg, lib/tiff} ->
lib/image`, now `{lib/svg, lib/pdf} -> lib/draw -> lib/image`), with zero C FFI
(`no _prim`), compiled, tested, and executed exclusively by Rune (`bin/rune`
on `bin/runevm`, following `lib/language/haskell`'s Rune-only rule `D42` in
[haskell98.md](../language/haskell98.md); other SML '97 compilers are not
used):

- **3D Affine & Projective Geometry (`lib/geom3d`, `Area: Graphics`):**
  Pure-SML 3D points, vectors, monoidal bounding boxes, unit quaternions with
  SLERP orbit interpolation, column-major $4 \times 4$ homogeneous transforms,
  planes, rays, `Perspective` / `Orthographic` / `Isometric` cameras and
  `orbitCamera`, exact 6-plane homogeneous clip-space Sutherland-Hodgman
  polygon & Liang-Barsky segment frustum clipping (strictly *before* perspective
  division), and 3D plane-polygon / plane-segment splitting for BSP vector
  hidden-surface removal. Mirrors `lib/geom2d` and directly serves `lib/draw`,
  `lib/plot`, and future CAD (`lib/autodesk`) roadmaps.
- **Numerical Analysis, ODEs & Statistical Computing (`lib/math`, `Area: Mathematics`):**
  Zero-graphics pure-SML numerical core and R-compatible statistical engine:
  overflow-safe `Complex` arithmetic including Lanczos $\Gamma(z)$ and Borwein
  $\zeta(s)$; `Special` functions (`erf`, `erfc`, `erfinv`, `gamma`, `lgamma`,
  `digamma`, `beta`, `lbeta`, regularized incomplete gamma `regGammaP`/`Q`,
  regularized incomplete beta `regBetaI`, Bessel $J_0/J_1/J_n$, `sinc`); dense
  `LinAlg` (partial-pivot LU, Cholesky, Householder QR least squares, $2 \times 2$
  SVD, and symmetric $3 \times 3$ eigensolver); `Spline` (natural/clamped/
  not-a-knot cubic, monotone Fritsch-Carlson PCHIP, Akima); adaptive `Ode`
  integrators (FSAL 7-stage Dormand-Prince `RK45` with Shampine 4th-order dense
  output + linearly implicit stiff `Rosenbrock23`); continuous `Dist` families
  (Normal, Uniform, Student-$t$, $\chi^2$, Fisher-$F$, Exponential, Gamma,
  Beta, LogNormal, Weibull with AS 241 `qnorm` + Halley refinement); and
  `Stats` implementing all 9 Hyndman-Fan `R1..R9` quantiles, Welford summary
  moments, Tukey notched boxplots, `FreedmanDiaconis` / `Scott` / `Sturges` /
  `Doane` histograms, 1D & 2D KDE (`Silverman` & `SheatherJones` plug-in
  bandwidth), ECDF with 95% Dvoretzky-Kiefer-Wolfowitz simultaneous bands,
  Q-Q plots with 95% order-statistic envelopes, Householder QR OLS & polynomial
  fits with 95% confidence & prediction intervals, and Cleveland `LOESS` with
  robustness iterations and pointwise standard errors.
- **Pure-SML State-of-the-Art Font Shaping, Paragraph Layout, OpenType `MATH`
  LaTeX & Analytical Glyph Rasterization (`lib/font`, `Area: Graphics`):**
  Synthesizes the architecture of HarfBuzz, FriBidi, Pango, Parley,
  SkParagraph, DirectWrite, Core Text, TeX/LaTeX, and FreeType in deterministic
  pure SML over `lib/opentype`:
  - `FontBook`: CSS Fonts Level 4 family/weight/width/slant matching, optical
    size selection (`resolveOptical` across Latin Modern `5..17 pt`), matched
    prose + OpenType `MATH` superfamilies (`typeface_pair`: **`latinModernPair`**
    pairing 72-font Latin Modern Roman with `latinmodern-math.otf`,
    **`dejaVuPair`** pairing DejaVu Serif with `DejaVuMathTeXGyre.ttf`, plus
    `ScaleMatchExHeight` normalization), host font directory scanning
    (`/usr/share/fonts`, `/usr/share/texmf/fonts/opentype`, `/Library/Fonts`,
    `C:\Windows\Fonts`), per-codepoint fallback cascade, **plus an embedded
    pure-SML unified text + math OpenType fallback font** synthesized via
    `OpenTypeOutline.createTrueType` (identical stroke weight, x-height, and
    valid `MATH` table) so offline tests and Rune examples need zero external
    font files.
  - `FontBidi`: Unicode **UAX #9** Bidirectional Algorithm (levels, explicit
    isolates/overrides, W1–W7, N0–N2, I1–I2, L1–L4 visual reordering & bracket
    mirroring), **UAX #24** Script Itemization, and **UAX #14** Line Breaking
    Opportunities—self-contained in `lib/font` so `lib/unicode` stays untouched.
  - `FontShape`: HarfBuzz-model OpenType `GDEF`, `GSUB` Lookups `1..8`, and
    `GPOS` Lookups `1..9` shaping engine with `kern` fallback, Arabic contextual
    joining (`isol`/`init`/`medi`/`fina`/`rlig`), cluster preservation, and
    typographic features (`liga`, `clig`, `calt`, `kern`, `mark`, `mkmk`,
    `frac`, `sups`, `subs`, **`tnum` tabular figures** for vertically aligned
    plot tick columns).
  - `FontLayout`: Multi-line rich paragraph layout supporting greedy wrapping
    (`Parley`/`SkParagraph`), **Knuth-Plass (1981) minimum-badness optimal
    breaking**, and **seamless LaTeX-quality mixed prose / inline `` `$...$` ``
    spans** merging prose and math onto a single shared `y = 0` typographical
    baseline through the identical subpixel linear-light rendering pipeline.
  - `FontMath`: Full LaTeX math parser & **ISO/IEC 14496-22 §6.3.6 OpenType
    `MATH` table** + Knuth *TeXbook* §18 / Appendix G formula layout engine
    (fractions, nested radicals, 8-state cramped style lattice, `GSUB` `ssty`
    optical script thickening & `dtls` dotless forms, $8 \times 8$ atom-class
    mu-spacing with unary `+/-` demotion, `MathKernInfo` cut-ins, `\text{...}`
    delegating to `FontShape` on the paired prose font, large operators with
    limits, extensible `\left...\right` delimiters, wide accents, matrices,
    Unicode Math Alphanumerics `U+1D400..U+1D7FF`), verified directly against
    `LuaLaTeX` (`unicode-math`) on `latinmodern-math.otf` and
    `DejaVuMathTeXGyre.ttf`.
  - `FontRaster`: FreeType-style stem & blue-zone grid-fitting auto-hinter
    (`HintNone` for metric-exact rotated scientific labels and `HintAutoGrid`
    for crisp horizontal small text), exact analytical signed-trapezoid
    scanline rasterizer (`ftgrays`/`zeno`) supporting linear-light
    `GrayscaleAA`, 3× horizontal 5-tap `[0x08, 0x4D, 0x56, 0x4D, 0x08]` Harmony
    FIR `SubpixelLcdRgb`, and `Sdf` bitmaps behind a bounded LRU glyph cache.
- **Native 2D & 3D Scalable Vector Graphics & Rasterization Hub
  (`lib/draw`, `Area: Graphics`):**
  Pure native Rune vector graphics with **zero** dependency on external file
  formats (`xml`, `css`, `svg`, `pdf`, `png`, `tiff`), matching `lib/image`'s
  role as Rune's native raster hub:
  - `DrawPath` & `Draw`: Immutable algebraic 2D scene DAG (`Fill`, `Stroke`,
    `FillAndStroke`, `GlyphRun`, `Paragraph`, `Math`, `Raster`, `Tagged`,
    `Group`, `Transform`, `Clip`, `Mask`, `Opacity`, `Blend`), pure geometric
    `hitTest`, **Tiller-Hanson / Raph Levien `Kurbo` parallel Bezier
    stroke-to-fill expansion** (caps, joins, dashes, cusp subdivision), and
    exact analytical scene bounds.
  - `DrawRaster`: Pure-SML 2D analytical area-coverage scanline software
    rasterizer to `Image.t` (adaptive Bezier flattening $\le 0.05\text{ px}$,
    `NonZero` & `EvenOdd` winding, premultiplied linear-sRGB Porter-Duff &
    W3C SVG blend modes, `InterpLinearRgb` & perceptual `InterpOklab`
    linear/radial gradients, clip/alpha-mask layers, bilinear/bicubic image
    sampling, linear-light `FontRaster` compositing, plus animation/interaction-ready
    dirty-rectangle `clipRectPx` & frame-persistent `rasterizeWithCache`).
  - `Draw3d`: Native 3D vector scene DAG (`Polyline3d`, `ColoredPolyline3d`,
    `Polygon3d`, `Mesh3d`, `Points3d`, `Arrows3d`, `Billboard3d`, `Tagged3d`)
    with 6-plane homogeneous frustum clipping, directional & hemisphere normal
    shading, **BSP exact vector hidden-surface removal** (`BspExactVector`,
    splitting intersecting triangles and 3D curve segments into overlap-free
    2D vector primitives for SVG and PDF 2.0) alongside fast **float32 Z-buffer
    direct rasterization** (`rasterizeZBuffer`) for dense 3D meshes.
- **Demand-Loaded External Vector Format Bridges (`lib/svg` `SvgDraw` &
  `lib/pdf` `PdfDraw`):**
  Following `{lib/png, lib/jpeg, lib/tiff} -> lib/image`, external vector
  formats depend on native `lib/draw` (never the reverse):
  - `SvgDraw` (demand-loaded in `lib/svg`): bidirectional `Svg.document <->
    Draw.scene` (`toDraw`, `fromDraw`) plus `SvgDraw.rasterize : FontBook.t *
    DrawRaster.options -> Svg.document -> Image.t`.
  - `PdfDraw` (demand-loaded in `lib/pdf`): one-way vector `PdfDraw.fromDraw :
    FontBook.t * options -> Draw.scene -> Pdf.document` (`%PDF-2.0` with
    subsetted OpenType `/Type0` `/Identity-H` Unicode fonts, cubic Bezier
    curves, `/Shading` gradients, and `PdfImage` rasters; future PDF-rendering
    roadmaps add `PdfDraw.toDraw` / `rasterizePage` in the same module).
- **State-of-the-Art Mathematical & Statistical Plotting Library (`lib/plot`, `Area: Graphics`):**
  Synthesizes the strongest ideas from all 12 benchmark plotting systems
  (Mathematica, Maple, MATLAB, GNU Octave, SageMath, SymPy, Matplotlib,
  Makie.jl, Racket `plot`, R/`ggplot2`, Vega/Vega-Lite, and Plotly) into an
  idiomatic SML '97 two-tier functional API:
  - `PlotScale` & `PlotTheme`: Continuous (`Linear`, `Log10`, `LogBase`,
    `Symlog`, `Sqrt`, `Reverse`), categorical, and perceptual colormap scales,
    **Talbot-Lin-Hanrahan (2010) Extended Wilkinson ticks**, and publication
    themes (`publication`, `classic`, `minimal`, `ggplotGray`, `dark`, `tufte`)
    using `ColorPalette.okabeIto` and `ColorPalette.viridis` by default.
  - `Plot`: Delayed adaptive SML closure layers (`real -> real`,
    `real * real -> real`, `Complex.t -> Complex.t`, ODE/vector-field closures)
    sampled *after* unified domain and pixel-width resolution with jittered
    curvature-adaptive subdivision and automatic pole/discontinuity splitting;
    2D explicit/parametric/polar/implicit/inequality/asymptotic-decider
    Marching Squares `contour`/`contourf` with upright inline labels,
    `quiver2d`, **Jobard-Lefer (1997) evenly-spaced `stream2d`**, `RK45`/
    `Rosenbrock23` ODE phase portraits, `Oklch` complex domain coloring; 3D
    space curves, explicit/parametric/complex-Riemann surfaces with floor
    contour projections, 3D vector fields & ODE attractors; complete R/`ggplot2`
    statistical plot catalog; constraint-solved `Plot.grid` / `pairs` /
    `jointPlot` multi-panel layouts; interaction-ready `Plot.compile`
    (`compiled_figure` retaining inverse `screenToData`/`dataToScreen` panel
    viewports, 3D cameras, and typed `hit_target` picking); and pure native
    output to `Draw.scene` and `Image.t` (with zero dependency on `xml`, `css`,
    `svg`, `pdf`, `png`, `jpeg`, or `tiff` — callers compose `SvgDraw.fromDraw`,
    `PdfDraw.fromDraw`, `Png.encode`, `Jpeg.encode`, and `Tiff.encode` at the
    boundary).
  - `PlotStat`: Polymorphic `'row vector` Grammar-of-Graphics combinators
    (`scatterBy`, `lineBy`, `histogramBy`, `kdeBy`, `boxplotBy`, `violinBy`,
    `ridgelineBy`, `smoothOlsBy`, `smoothLoessBy`, `facetWrap`, `facetGrid`)
    using typed SML record projection functions (`'row -> real`,
    `'row -> string`) instead of stringly-typed column names.
- **Explicit non-goals (with future-roadmap readiness):** General *PDF -> Draw*
  page interpretation/rendering, Adobe Illustrator (`.ai`/EPS), and AutoCAD
  (`DWG`/`DXF`) format bridges (explicitly deferred to future roadmaps per the
  brief); **interactive drawing, animations, GUI window/event loops, and live
  user interaction** (explicitly deferred to a future roadmap, while `lib/geom3d`,
  `lib/font`, `lib/draw`, and `lib/plot` embed zero-regret structural hooks—
  `Draw.Tagged`/`hitTest`, `DrawRaster` `clipRectPx`/`rasterizeWithCache`,
  `Geom3d.unprojectRay`/`quatSlerp`, and `Plot.compile`/`hitTestFigure`—so
  future animations and pan/zoom/hover/brushing plug in without breaking any
  signature, `D11`); compilation on non-Rune SML '97 compilers (MLton, SML/NJ,
  Poly/ML, MLKit — these libraries are Rune-only, `D9`); legacy 1991
  160-opcode TrueType `fpgm`/`prep`/`cvt ` bytecode VM execution; and symbolic
  computer algebra (users pass native SML functions directly).

Written on 2026-12-08 in the `xml_roadmap_documentation` worktree on top of
XML Part 1 (`c721e789cb`), XML Part 2 (`0b21e11455`), SVG (`68a43e2e9b`),
Image (`975bd07569`), and PDF (`5b57373796`). All eleven architectural decisions
(`D1`–`D11`) were approved by the owner on 2026-12-08 (*Decisions*).

What it rests on:

- **The codebase.** Inspection of sealed public interfaces across
  [utf8_sig.sml](../../../lib/unicode/utf8_sig.sml),
  [code_point_sig.sml](../../../lib/unicode/code_point_sig.sml),
  [grapheme_sig.sml](../../../lib/unicode/grapheme_sig.sml),
  [normalize_sig.sml](../../../lib/unicode/normalize_sig.sml),
  [color_sig.sml](../../../lib/color/color_sig.sml),
  [color_palette_sig.sml](../../../lib/color/color_palette_sig.sml),
  [geom2d_sig.sml](../../../lib/geom2d/geom2d_sig.sml),
  [opentype_sig.sml](../../../lib/opentype/opentype_sig.sml),
  [opentype_outline_sig.sml](../../../lib/opentype/opentype_outline_sig.sml),
  [opentype_layout_sig.sml](../../../lib/opentype/opentype_layout_sig.sml),
  [opentype_subset_sig.sml](../../../lib/opentype/opentype_subset_sig.sml),
  [icc_sig.sml](../../../lib/icc/icc_sig.sml),
  [image_sig.sml](../../../lib/image/image_sig.sml),
  [image_convert_sig.sml](../../../lib/image/image_convert_sig.sml),
  [png_sig.sml](../../../lib/png/png_sig.sml),
  [tiff_sig.sml](../../../lib/tiff/tiff_sig.sml),
  [svg_sig.sml](../../../lib/svg/svg_sig.sml),
  [svg_path_sig.sml](../../../lib/svg/svg_path_sig.sml),
  [svg_build_sig.sml](../../../lib/svg/svg_build_sig.sml),
  [pdf_sig.sml](../../../lib/pdf/pdf_sig.sml),
  [pdf_content_sig.sml](../../../lib/pdf/pdf_content_sig.sml),
  [pdf_font_sig.sml](../../../lib/pdf/pdf_font_sig.sml),
  [pdf_image_sig.sml](../../../lib/pdf/pdf_image_sig.sml), and
  [pdf_page_sig.sml](../../../lib/pdf/pdf_page_sig.sml), plus repository wiring
  in [Makefile](../../../Makefile),
  [tools.sml](../../../tests/runner/tools.sml),
  [libhosts.sml](../../../tests/runner/libhosts.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), and
  [external-main.sml](../../../tests/runner/external-main.sml).
- **The specifications.** ISO/IEC 14496-22 / Microsoft OpenType 1.9.1 (including
  `GDEF`, `GSUB`, `GPOS`, and §6.3.6 `MATH`), Unicode Standard Annexes UAX #9
  (Bidirectional Algorithm), UAX #14 (Line Breaking Algorithm), and UAX #24
  (Script Property), W3C SVG 2 & Compositing and Blending Level 1, W3C CSS
  Fonts Level 4 & CSS Color Level 4, and ISO 32000-2:2020 (PDF 2.0) (*What the
  specifications and mathematical literature say*).
- **The literature and reference engines.** Knuth *The TeXbook* Appendix G,
  Knuth & Plass (1981), Raph Levien (`Kurbo` / `Parley` / `Vello` / `Zeno`),
  FreeType 2.13 (`ftgrays` & `autofit`), HarfBuzz 8.3, FriBidi, Pango 1.0,
  Skia `SkParagraph`, DirectWrite, Core Text, Cairo, `librsvg-2`, MuPDF,
  Ghostscript 10.02, Dormand & Prince (1980), Shampine & Reichelt (1997),
  Hyndman & Fan (1996), Cleveland (1979), Sheather & Jones (1991), Nielson &
  Hamann (1991), Jobard & Lefer (1997), Wilkinson (2005), Wickham (2010),
  Talbot, Lin & Hanrahan (2010), and all 12 named plotting systems
  (Mathematica, Maple, MATLAB, GNU Octave, SageMath, SymPy, Matplotlib,
  Makie.jl, Racket `plot`, R/`ggplot2`, Vega/Vega-Lite, Plotly).

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/plot.md`) | PDF (`5b57373796`) | done 2026-12-08 |
| M1 | `lib/geom3d`: 3D points/vectors/bboxes, unit quaternions + SLERP, column-major $4 \times 4$ matrices, `Perspective`/`Orthographic`/`Isometric` & `orbitCamera`, `unprojectRay`, 6-plane homogeneous clip-space frustum polygon & segment clipping, and 3D plane splitting | M0 | done 2026-12-08 |
| M2 | `lib/math` Part 1 (Numerical Core): `Complex` (overflow-safe ops, Lanczos $\Gamma(z)$, Borwein $\zeta(s)$), `Special` (`erf`, `erfc`, `erfinv`, `lgamma`, `digamma`, `regGammaP`/`Q`, `regBetaI`, Bessel $J_\nu$), dense `LinAlg` (LU, Cholesky, Householder QR, $2 \times 2$ SVD, sym $3 \times 3$ eig), `Spline` (cubic/PCHIP/Akima), and `Ode` (Dormand-Prince `RK45` dense output + stiff `Rosenbrock23`) | M0 | done 2026-12-08 |
| M3 | `lib/math` Part 2 (R Statistical Engine): `Dist` (Normal/$t$/$\chi^2$/$F$/Exp/Gamma/Beta/LogNormal/Weibull PDF/CDF/quantile incl. AS 241 `qnorm`) & `Stats` (Hyndman-Fan `R1..R9`, Tukey notched boxplots, `FD`/`Scott`/`Sturges`/`Doane` histograms, 1D/2D KDE with `Silverman`/`SheatherJones`, ECDF + 95% DKW, Q-Q + 95% envelope, QR OLS/poly + 95% CI/PI, Cleveland `LOESS`, Pearson/Spearman/covariance) | M2 | done 2026-12-08 |
| M4 | `lib/font` Part 1 (`FontBook` & `FontBidi`): CSS-4 font matcher, optical-size `resolveOptical`, matched prose+math `typeface_pair` (`latinModernPair`, `dejaVuPair`, `ScaleMatchExHeight`), unified embedded pure-SML OpenType fallback font, host font scanner, UAX #9 BiDi (`FriBidi` parity), UAX #24 Script, and UAX #14 line breaks | M0 | done 2026-12-08 |
| M5 | `lib/font` Part 2 (`FontShape` & `FontLayout`): Full OpenType `GDEF` / `GSUB` (`1..8`) / `GPOS` (`1..9`) shaper (`liga`, `kern`, `mark`, `mkmk`, `tnum`, `ssty`, `dtls`, Arabic joining — `HarfBuzz` parity across 129 system fonts) + greedy & Knuth-Plass optimal paragraph layout (`Pango` parity) | M4 | done 2026-12-08 |
| M6 | `lib/font` Part 3 (`FontMath`): LaTeX math parser, ISO/IEC 14496-22 §6.3.6 OpenType `MATH` table + Knuth Appendix G 8-state cramped lattice & $8 \times 8$ mu-spacing with unary `+/-` demotion, `ssty`/`dtls`, `\text{...}` via `FontShape`, and seamless single-baseline mixed prose/`` `$...$` `` layout verified against `LuaLaTeX` on Latin Modern & DejaVu | M5 | done 2026-12-08 |
| M7 | `lib/font` Part 4 (`FontRaster`): FreeType-style stem & blue-zone auto-hinter (`HintNone` & `HintAutoGrid`), exact analytical signed-trapezoid scanline rasterizer (linear-light `GrayscaleAA`, 5-tap FIR `SubpixelLcdRgb`, `Sdf`), and bounded LRU glyph cache (`FreeType 2.13` parity) | M5, M6 | done 2026-12-08 |
| M8 | `lib/draw` Part 1 (`DrawPath` & `Draw`): Immutable algebraic 2D scene DAG (incl. `Tagged` picking nodes + `Draw.hitTest`), path builder, arclength dasher, Tiller-Hanson / `Kurbo` parallel Bezier stroke-to-fill expansion, analytical bounds, and `GlyphRun`/`Paragraph`/`Math` nodes | M6 | done 2026-12-08 |
| M9 | `lib/draw` Part 2 (`DrawRaster`): Pure-SML 2D analytical scanline software rasterizer (`NonZero`/`EvenOdd`, premultiplied linear-sRGB Porter-Duff & W3C SVG blend modes, `InterpOklab` & `InterpLinearRgb` linear/radial gradients, clip/alpha-mask layers, image resampling, linear-light text, dirty-rect `clipRectPx` & `rasterizeWithCache` — `Cairo` differential parity) | M7, M8 | done 2026-12-08 |
| M10 | `lib/draw` Part 3 (`Draw3d`): 3D vector scene DAG (incl. `Tagged3d`), 6-plane frustum clipping, directional & hemisphere shading, **BSP exact vector 3D->2D projection** (`BspExactVector` + `DepthSortPainter`), float32 Z-buffer direct rasterizer (`rasterizeZBuffer`), and 3D billboarded math/text labels | M1, M9 | done 2026-12-08 |
| M11 | External vector format bridges (`lib/svg` `SvgDraw` & `lib/pdf` `PdfDraw`): demand-loaded bidirectional `Svg.document <-> Draw.scene` + `SvgDraw.rasterize` (`librsvg-2` parity) inside `lib/svg`, and demand-loaded one-way vector `PdfDraw.fromDraw` (`%PDF-2.0` with subsetted OpenType Unicode fonts & `/Shading`, `MuPDF`/`Ghostscript` parity) inside `lib/pdf` | M9, M10 | done 2026-12-08 |
| M12 | `lib/plot` Part 1 (Scales, Talbot Ticks, Themes & Adaptive Samplers): `PlotScale` (`Linear`/`Log10`/`LogBase`/`Symlog`/`Sqrt`/categorical/colormap), Talbot-Lin-Hanrahan Extended Wilkinson ticks, `PlotTheme` (defaulting to `latinModernPair`), jittered curvature-adaptive 1D sampler with pole/jump splitting, adaptive implicit/Marching Squares (`contour`/`contourf` with asymptotic decider & inline labels), and Jobard-Lefer `streamplot` | M3, M10 | done 2026-12-08 |
| M13 | `lib/plot` Part 2 (2D & 3D Mathematical Plotting): Explicit/parametric/polar/implicit/inequality 2D, inline-labeled contours, vector fields & `RK45`/`Rosenbrock23` ODE phase portraits, `Oklch` complex domain coloring, 3D space curves, 3D explicit/parametric/complex-Riemann surfaces with floor contour projections, and 3D vector/ODE attractors | M10, M12 | done 2026-12-08 |
| M14 | `lib/plot` Part 3 (R/`ggplot2` Statistical Plots, `PlotStat`, Layout & `Plot.compile`): Full statistical plot catalog, polymorphic `'row` `PlotStat` aesthetics + `facetWrap`/`facetGrid`, `pairs`, `jointPlot`, outside legends/colorbars, `Plot.grid`, and interaction-ready `Plot.compile` (`compiled_figure` `screenToData`/`dataToScreen` + `hitTestFigure`) | M3, M12, M13 | done 2026-12-08 |
| M15 | Pure-SML `bin/rune-external` runners (`fontconf`, `drawconf`, `plotconf`) & live differential suites against `FriBidi`, `HarfBuzz 8.3`, `Pango 1.0`, `LuaLaTeX`, `FreeType 2.13`, `Cairo`, `librsvg-2`, `MuPDF`, `Ghostscript 10.02`, `NumPy 1.26`, `SciPy 1.11`, and `Matplotlib 3.6` | M7, M11, M14 | done 2026-12-08 |
| M16 | Six standalone Rune-only example projects (`examples/font/{shaping_and_math,glyph_atlas_hinting}`, `examples/draw/{vector_2d_svg_pdf,scene_3d_projection}`, `examples/plot/{math_gallery,stats_gallery}`) registered in `ExampleProjects` (`gate = RuneOnly`) and verified on `bin/rune` + `bin/runevm` (no other SML '97 compilers) | M15 | done 2026-12-08 |
| M17 | `-O2 --count` performance benchmarks & 16 MiB hard-capped heap bomb-resistance proof (`tests/runner/plot-bomb-bound.sml` -> `plot/@bomb-bound`) | M15 | done 2026-12-08 |
| M18 | Full `runedoc` pages (`docs/lib/{geom3d,math,font,draw,svg,pdf,plot}`), `make check-docs`, Rune-only `--tier test-lib` & `test-install` (`rbc`), and final verification sign-off | M16, M17 | done 2026-12-08 |

Parallelism in the DAG:

- **Day-one 3-way parallelism:** Track A (`M1` `lib/geom3d`), Track B
  (`M2 -> M3` `lib/math`), and Track C (`M4 -> M5 -> M6 -> M7` `lib/font`)
  have zero mutual dependencies and run concurrently from day one.
- Once `M6` (`FontMath`) lands, `M8` (`DrawPath`/`Draw`) proceeds in parallel
  with `M7` (`FontRaster`), converging into `M9` (`DrawRaster`) -> `M10`
  (`Draw3d`, joining `M1`).
- Once `M3` (`lib/math`) and `M10` (`Draw3d`) land, `M11` (`lib/svg` `SvgDraw`
  & `lib/pdf` `PdfDraw`) and the entire pure-native plotting track (`M12 -> M13
  -> M14`) run completely in parallel, converging at `M15` (external
  conformance runners), followed by parallel `M16` (6 examples) + `M17`
  (benchmarks & 16 MiB bomb proof) into `M18`.

## The request, and where this roadmap objects

The owner's draft brief, as written:

> - this is a draft roadmap to add a mathematical plotting library to rune
>   - read critically and object where you disagree
>   - this is a very large roadmap as it may also require an number of complex prerequisites
> - the mathematical plotting library should live under lib/plot
>   - should support both mathematical function and statistical plots
>   - research the state-of-the-art plotting libraries: Mathematica, Maple, mathlab, GNU Octave, SageMath, SymPy, mathplotlib, Makie, Racket plot, ggplot2, Vega, Plotly
>     - Rune plot should we the state-of-the-art library at the end of this roadmap
>   - mathematical function plotting should support 2d curves, 3d curves, 3d surfaces, 2d/3d vector fields and differential equations, contourmaps, complex functions, ...
>   - for statistical plots I expect R to be a starting point
>   - the api of the plot library should be idiomatic sml and allow plotting of sml functions to the plotting library can decide on which points require sampling
> - prerequisite: a drawing library lib/draw
>   - this is rune's native 2d and 3d scalable vector graphics library (not necessarily identical to the SVG specification of the same name)
>   - it can do projection from 3d -> 2d
>   - lib/svg can convert to/from lib/draw
>   - not part of this roadmap but in the future vector graphics formats like lib/pdf and lib/adobe (adobe illustator) and lib/autodesk (autocad dwg/dxf) will also convert to/from lib/draw
>   - lib/draw can rasterize to lib/image (other vectors graphics libraries like lib/svg, lib/pdf, lib/adobe will rasterize by converting to lib/draw and then using lib/draw's rasterizer)
> - prerequisite: a font rendering library lib/font
>   - this will be used by lib/draw to render and rasterize fonts (glyph outlining, text shaping and layor, font hinting and rendering)
>   - needs to do state of the art font rendering (latex + freetype + harfbuzz + Pango + Parley + Skia's SkParagraph + DirectWrite +  Core Text + ...)
> - example programs under rune/examples/{plot,draw,font,...}

Owner follow-up directives (2026-12-08):

> - rename `lib/stats` to `lib/math`
> - these libraries are only expected to work in rune. don't use the other sml97 compilers
> - ensure that text vs math mode rendering is latex quality, no ugly distrinctions we see in most non-latex renderers
> - interactive drawing and plots (animations and user interaction) are for a future roadmap (i.e. don't do it now but be ready)
> - keep `lib/draw` and `lib/plot` pure native (zero dependency on external file formats `svg`/`pdf`/`png`/`jpeg`/`tiff`); external vector format libraries (`lib/svg`, `lib/pdf`, future `lib/adobe`/`lib/autodesk`) depend on `lib/draw` (A1)

| The brief asks | Answered in |
|---|---|
| Read critically and object where you disagree | *Critical objections and refinements* below; `D1`–`D11` (all approved 2026-12-08) |
| Rune-only target (no other SML '97 compilers) | Refinement 9, `D9`, `M16`, `M18` |
| Prerequisite `lib/font` + LaTeX-quality seamless text vs. math mode | Objection 3, `D3`, *Specifications §3*, `M4`–`M7` |
| Prerequisite `lib/draw` (native 2D/3D vector graphics, 3D->2D projection, `lib/svg` bidirectional conversion, rasterizer to `lib/image`) | Objections 1–2, 4–5, `D1`–`D2`, `D4`–`D5`, `M1`, `M8`–`M11` |
| `lib/plot` synthesizing all 12 SOTA libraries (2D/3D math, ODEs, vector fields, contours, complex, R stats, idiomatic SML closure sampling) | Objections 1, 6–7, `D1`, `D6`–`D7`, `M2`–`M3`, `M12`–`M14` |
| Ready for future interactive drawing, animations & user interaction | Refinement 11, `D11`, *Specifications §§4–5*, `M1`, `M8`–`M10`, `M14` |
| Examples under `examples/{plot,draw,font}` | Refinement 9, `D9`, `M16` |
| Security, conformance, and verification | Objections 8–10, `D8`–`D10`, `M15`, `M17`–`M18` |

### Critical objections and refinements

Eleven architectural realities across font rendering, seamless text-vs-math
typography, 2D/3D vector graphics, mathematical/statistical plotting, and
future interactive/animation extensibility require explicit refinements before
implementation begins.

1. **Objection: Embedding 3D projective geometry and numerical/ODE/R-statistical computing privately inside `lib/draw` and `lib/plot` hides highly reusable infrastructure and serializes the build (`D1`).**
   - Both `lib/draw` (3D scenes, cameras, frustum clipping, normal lighting,
     BSP splitting) and `lib/plot` (3D curves, 3D surfaces, 3D vector fields,
     3D axes) share the same 3D affine/projective algebra. Extracting
     **`lib/geom3d`** (`requires geom2d end`) mirrors `lib/geom2d` and directly
     prepares Rune for future CAD (`lib/autodesk`) and 3D applications.
   - Rune's Basis `Math` lacks complex arithmetic, special functions (`erf`,
     `lgamma`, `regBetaI`, `regGammaP`), dense QR/Cholesky/LU linear algebra,
     splines, adaptive stiff/non-stiff ODE solvers (`RK45`, `Rosenbrock23`),
     distribution quantiles (`qnorm`, `qt`, `qchisq`, `qf`), Hyndman-Fan
     quantiles, KDE, and `LOESS`. Extracting a zero-graphics pure-SML
     **`lib/math`** (`requires unicode end`) makes these routines reusable
     across all SML programs and allows `lib/geom3d`, `lib/math`, and
     `lib/font` to execute 100% in parallel from day one.

2. **Refinement: Keep `lib/draw` 100% pure native — external vector format libraries (`lib/svg`, `lib/pdf`, future `lib/adobe`/`lib/autodesk`) depend on `lib/draw`, never the reverse (`D2`, Alternative A1).**
   - Just as `lib/image` (`requires color icc end`) is Rune's native in-memory
     raster hub with zero dependency on `lib/png`, `lib/jpeg`, or `lib/tiff`
     (while `{lib/png, lib/jpeg, lib/tiff} -> lib/image`), **`lib/draw`** is
     Rune's native in-memory 2D/3D vector graphics and rasterization hub and
     must depend **only** on native core primitives (`unicode`, `color`,
     `geom2d`, `geom3d`, `opentype`, `font`, `icc`, `image`)—with **zero**
     dependency on `xml`, `css`, `svg`, `pdf`, `png`, or `tiff`.
   - **Resolution (A1):** Keep `lib/draw` pure native (`DrawPath`, `Draw`,
     `DrawRaster -> Image.t`, `Draw3d`) and add non-breaking, demand-loaded
     **`SvgDraw` (`SVG_DRAW`)** (`toDraw`, `fromDraw`, `rasterize : FontBook.t
     * DrawRaster.options -> Svg.document -> Image.t`) inside `lib/svg`'s
     `annotate "demand"` block (`lib/svg -> lib/draw`). Existing `lib/svg`
     callers that only use `Svg`, `SvgBuild`, or `SvgValidate` never compile
     `svg_draw.sml`; future `lib/adobe` and `lib/autodesk` follow the exact
     same arrow (`format -> lib/draw -> lib/image`). Because existing
     `examples/svg/*.build` and `examples/pdf/*.build` run `check-cross` across
     the 7 builds of the *Rune compiler* (`bin/rune-*`, which indexes `lib/svg`
     and `lib/pdf`'s `requires` closure as Rune SML without running native
     host Basis builds), `lib/geom3d`, `lib/font`, and `lib/draw` remain clean
     Rune SML with zero `_prim`, while `make test-lib-hosts` stays untouched.

3. **Objection: Native OS font APIs (`DirectWrite`, `Core Text`), the 1991 TrueType bytecode VM, and naive two-engine text/math rendering produce jarring non-LaTeX visual mismatches (`D3`).**
   - **Pure-SML determinism vs. OS C-FFI:** Rune libraries execute purely on
     `runevm` with zero C FFI (`no _prim`). Rather than binding OS-specific
     `DirectWrite`/`Core Text` C APIs, `lib/font` implements their full
     architectural stack in pure SML (`FontBook`, `FontBidi`, `FontShape`,
     `FontLayout`, `FontMath`, `FontRaster`), leaving `lib/unicode` untouched.
   - **Eliminating the ugly text-vs-math visual clash of non-LaTeX renderers:**
     Most non-LaTeX plotters (e.g. Matplotlib `mathtext`, browser canvas
     plotters) show jarring visual seams between prose and math for four
     specific engineering reasons, every one of which `lib/font` and `lib/plot`
     eliminate by construction:
     1. *Mismatched typefaces & x-heights:* Mixing sans-serif UI text with
        serif Computer Modern math produces a "ransom-note" clash. `FontBook`
        therefore introduces first-class **matched prose + math superfamilies**
        (`FontBook.typeface_pair`): **`latinModernPair`** (default in
        `PlotTheme.publication`, `classic`, and `tufte`, pairing the installed
        72-font **Latin Modern Roman** OpenType optical-size suite
        `lmroman{5..17}-*.otf` with **`latinmodern-math.otf`**),
        **`dejaVuPair`** (`DejaVuSerif*.ttf` + `DejaVuMathTeXGyre.ttf`), an
        offline **unified pure-SML embedded OpenType fallback font** where text
        and `MATH` share identical strokes/x-height, and automatic
        `ScaleMatchExHeight` normalization (`unicode-math`'s `Scale=MatchLowercase`)
        whenever custom prose and math families are paired.
     2. *Mismatched numerals, `\text{...}`, and `\operatorname`:* Linear tick
        labels (`0.25`), log ticks (`` `$10^{-3}$` ``), inline prose numbers,
        `\mathrm{Hz}`, `\sin`/`\cos`/`\ln`/`\lim`, and `\text{...}` inside
        `` `$...$` `` all resolve through the matched superfamily (`\text{...}`
        delegating directly to `FontShape` on the active prose font at the
        active math style's exact point size, preserving spaces, kerning, and
        `fi`/`fl` ligatures).
     3. *Split rendering pipelines & baseline jitter:* `FontLayout.layoutMixedMath`
        never pastes math as a separate bitmap or offset box; prose glyphs and
        math glyphs/rules merge onto **one shared `y = 0` typographical
        baseline** in 64-bit `real` points and flow through the **identical**
        `FontRaster` linear-sRGB subpixel rasterizer and `PdfDraw`/`SvgDraw`
        `/Type0` vector emitter.
     4. *Missing TeX & OpenType `MATH` micro-typography:* `FontMath` applies
        OpenType `GSUB` **`ssty = 1, 2`** (optically thickened script glyphs so
        sub/superscripts match prose color/weight!) and **`dtls`** (dotless
        $\imath, \jmath$ under accents), Knuth's full **8-state cramped style
        lattice** ($D, D', T, T', S, S', SS, SS'$), the full **$8 \times 8$
        TeX atom-class mu-spacing table** with automatic **unary `+/-`
        demotion** (`$-x$`, `$f(-x)$`, `$x = -1$`, `$2^{-k}$`) and script-style
        glue collapse (`$2^{n-1}$`), plus `MathItalicsCorrectionInfo`,
        `MathKernInfo` staircase cut-in kerning (`$V_i$`, `$f(x)$`), and
        seamless `MathVariants` `GlyphAssembly`.
   - **Auto-hinter + linear-light analytical AA vs. 1991 TrueType bytecode VM:**
     The legacy ~160-opcode TrueType bytecode interpreter (`fpgm`/`prep`/`cvt `)
     does not apply to `.otf` CFF fonts (`latinmodern-math.otf`, `lmroman*.otf`,
     URW Base35), distorts subpixel advances under rotation, and is bypassed by
     Core Text, Skia, and Parley at modern/plot DPIs. `FontRaster` instead
     implements a **FreeType-style stem & blue-zone auto-hinter** (`HintNone`
     default for metric-exact prose/math/rotated labels, `HintAutoGrid`
     optional for crisp small horizontal UI text) paired with an **exact
     analytical signed-trapezoid scanline rasterizer** (`ftgrays`/`zeno`):
     gamma-correct **linear-light `GrayscaleAA`**, 3× horizontal 5-tap
     `[0x08, 0x4D, 0x56, 0x4D, 0x08]` Harmony FIR **`SubpixelLcdRgb`**, and
     **`Sdf`** distance-field masks behind a bounded LRU cache.

4. **Objection: Naive 3D->2D triangle projection breaks on near-plane clipping and fails to produce crisp vector occlusion in SVG and PDF (`D4`).**
   - Projecting 3D triangles independently fails whenever geometry crosses the
     camera near plane ($w_c \le \epsilon$), and painter's centroid sorting
     produces visible artifacts on intersecting 3D surfaces, 3D space curves
     piercing a surface, and 3D coordinate axes—whereas SVG and PDF have no
     pixel Z-buffer!
   - **Resolution (`Draw3d`):**
     1. Perform exact 6-plane homogeneous clip-space Sutherland-Hodgman polygon
        and Liang-Barsky segment clipping *before* perspective division.
     2. Compute directional/hemisphere normal shading (`Unlit`,
        `FlatDirectional`, `HemisphereSmooth`, `ShadedWireframe`).
     3. Provide **two complementary hidden-surface engines**:
        - **`BspExactVector`** (auto-partitioned 3D Binary Space Partitioning
          with a `maxBspFragments` safety cap, splitting intersecting triangles
          and 3D curve segments at plane boundaries for overlap-free **vector
          SVG & PDF 2.0** projection, plus `DepthSortPainter` fallback); and
        - **`rasterizeZBuffer`** (direct float32 per-pixel Z-buffer with
          supersampling and 2D billboarded text/math overlay) for high-density
          3D meshes exported to `Image.t` / PNG / TIFF.

5. **Refinement: Include demand-loaded one-way vector `PdfDraw` export inside `lib/pdf` now that `lib/pdf` (`5b57373796`) is already shipped (`D5`, Alternative A1).**
   - Line 15 of the brief deferred `lib/pdf <-> lib/draw` conversion as future
     work, because `lib/pdf` was still ahead at the time the note was drafted.
     Because `lib/pdf` is now complete and sealed, adding demand-loaded one-way
     **`PdfDraw.fromDraw : FontBook.t * PdfDraw.options -> Draw.scene ->
     Pdf.document`** inside `lib/pdf` (`lib/pdf -> lib/draw`, embedding
     subsetted OpenType `/Type0` `/Identity-H` Unicode text & math fonts via
     `PdfFont`, exact Bezier curves, `/Shading` gradients, `/ExtGState` alpha,
     and `PdfImage` rasters) gives `lib/plot` immediate publication-grade
     **vector PDF 2.0** export alongside SVG, PNG, and TIFF—while keeping
     `lib/draw` 100% PDF-free and leaving general *PDF -> Draw* page
     interpretation (`PdfDraw.toDraw` / `rasterizePage`) and `lib/adobe` /
     `lib/autodesk` cleanly for future roadmaps.

6. **Synthesis of all 12 SOTA plotting systems (`D6`):**
   Research across every named plotting system distills the exact strengths
   `lib/plot` adopts and the architectural anti-patterns it rejects:

   | Reference System | Core Strengths Adopted in `lib/plot` | Anti-Patterns Rejected |
   |---|---|---|
   | **Mathematica** | Jittered curvature-adaptive 1D/2D function sampling, automatic pole/asymptote/branch-cut splitting (`Exclusions`), `ComplexPlot` (`Oklch` domain coloring) & `ComplexPlot3D`, `RegionPlot` inequalities, `StreamPlot` | No dynamic untyped option bags or global notebook state |
   | **Maple** | Explicit `discont`-aware discontinuity detection, 3D parametric & implicit surfaces, ODE `DEplot` direction fields + phase portraits | No string/symbolic-only expression ASTs required to plot SML functions |
   | **MATLAB** | Crisp engineering & scientific defaults (`contour` with inline labels, `quiver`, `surf` with floor contours, `semilogy`/`loglog`, `tiledlayout`), stiff + non-stiff ODE solver pairing (`ode45` + `ode23s`) | No global `hold on` / `gca` handle mutation |
   | **GNU Octave** | Clean numerical reproducibility, lightweight vector/matrix plotting conventions (`imagesc`, `mesh`, `errorbar`, `stem`) | No external Gnuplot/FLTK subprocess dependency |
   | **SageMath** | Unified mathematical plotting of 2D/3D curves, implicit curves, vector fields, complex plots, and parametric surfaces with sensible automatic domains | No heavyweight CAS runtime coupling |
   | **SymPy** | Interval/adaptive sampling awareness for singularities and adaptive implicit curve subdivision (`plot_implicit`) | No slow runtime expression-tree interpretation |
   | **Matplotlib** | Comprehensive scientific catalog (`symlog`, `hexbin`, `streamplot`, `fill_between`, `violinplot`, LaTeX `$...$` everywhere, dual-axis/colorbar layout, vector PDF/SVG + raster PNG/TIFF export) | No stateful `pyplot` global figure stack or overlapping default labels |
   | **Julia `Makie.jl`** | First-class constraint-solved multi-panel `Plot.grid` layout (`GridLayout`) aligning axes across panels with automatic outside legends and colorbars, crisp high-DPI vector + raster parity | No OpenGL/GPU hardware requirement for deterministic headless output |
   | **Racket `plot`** (Neil Toronto) | **Gold-standard functional architecture:** composable immutable `layer2d`/`layer3d` values carrying delayed SML closures + bound demands; adaptive sampling executes *after* unified domain & pixel-width resolution | No dynamic keyword-argument runtime failures |
   | **R & `ggplot2`** (Wilkinson/Wickham) | Decoupled statistical transforms (`Stat`: Hyndman-Fan `R1..R9`, FD/Scott histograms, Silverman/SJ 1D & 2D KDE, Tukey notched boxplots, violins, ridgelines, QR OLS + Cleveland `LOESS` 95% CI ribbons, ECDF + DKW band, Q-Q + 95% envelope), composable `Scale`s, `facetWrap`/`facetGrid`, `pairs`, publication themes | No stringly-typed column names (`"hwy"`) or non-standard evaluation (`aes(x = mpg)`) |
   | **Vega / Vega-Lite** | Declarative separation of data transform, scale encoding, mark geometry, and view composition (`concat` / `facet` / `repeat`) | No verbose JSON schema boilerplate for mathematical functions |
   | **Plotly** | Clean statistical multi-series aesthetics (grouped/stacked bars, marginal `jointPlot`, annotated heatmaps, hover-style clean visual hierarchy & colorblind-safe default palettes) | No browser/JavaScript runtime dependency |

7. **Refinement: Idiomatic SML '97 two-tier API (`Plot` + `PlotStat`) (`D7`).**
   - **Tier 1 (`Plot`):** Mathematical layers accept plain SML closures
     (`real -> real`, `real -> real * real`, `real * real -> real`,
     `Complex.t -> Complex.t`, `real * Geom3d.point3 -> Geom3d.vec3`) wrapped
     in immutable `layer2d`/`layer3d` values. Sampling is deferred until
     `Plot.toDraw` resolves the joint axis bounds, scale transform (`Linear`/
     `Log10`/`Symlog`), and output pixel resolution so the sampler allocates
     samples exactly where curvature or singularities demand them. Statistical
     primitives accept unboxed `real vector` and `(real * real) vector` inputs
     with composable pipe-friendly modifiers (`withLabel`, `withColor`,
     `withDash`, `withOpacity`).
   - **Tier 2 (`PlotStat`):** Typed Grammar-of-Graphics combinators over
     arbitrary SML record datasets (`'row vector`) taking compile-time-checked
     projection functions (`{x : 'row -> real, y : 'row -> real, colorBy :
     ('row -> string) option, ...}`), plus `facetWrap` and `facetGrid` small
     multiples.

8. **Objection: Adaptive samplers, stiff ODEs, OpenType shaping, LaTeX math, SVG `<use>`, BSP splitting, and software rasterizers are prime CPU/memory bomb surfaces (`D8`).**
   - Enforce deterministic pre-allocation and iteration caps throughout:
     - Adaptive 1D bisection depth `<= 12` and max samples `<= 65,536`;
     - Marching Squares / surface mesh grid caps (`<= 512 x 512`);
     - ODE integrator `maxSteps <= 100,000` with graceful `StepLimitReached` /
       `StiffOrNonFinite` status (never infinite loops on blowup $y' = y^2$);
     - OpenType `GSUB`/`GPOS` lookup recursion `<= 64`, output glyph expansion
       `<= 8x` input length, and LaTeX AST nesting `<= 64`;
     - SVG `<use>` / `<clipPath>` / `<mask>` cycle & depth cap (`<= 32`);
     - `Draw3d` BSP split fragment cap (`maxBspFragments = 200,000` falling
       back cleanly to `DepthSortPainter`);
     - `DrawRaster` max dimensions (`<= 16384 x 16384`, `maxPixels <= 64M`) and
       `FontRaster` bounded LRU cache (`maxBytes`).
   - Proven under a 16 MiB hard VM heap cap (`tests/runner/plot-bomb-bound.sml`
     -> `plot/@bomb-bound`).

9. **Refinement: Rune-only target (no other SML '97 compilers), six standalone example projects, and `runedoc` discipline (`D9`).**
   - Following `lib/language/haskell`'s established Rune-only library exception
     (`D42` of [haskell98.md](../language/haskell98.md), `AGENTS.md`),
     `lib/geom3d`, `lib/math`, `lib/font`, `lib/draw`, and `lib/plot`—and all
     six standalone examples under `examples/font/` (2), `examples/draw/` (2),
     and `examples/plot/` (2)—are **Rune-only**: compiled, documented, and
     executed exclusively by `bin/rune` on `bin/runevm`. They are never
     compiled with MLton, SML/NJ (`110.99.9`/`smlnj32`/`2026.2`), Poly/ML, or
     MLKit, and are excluded from `make test-lib-hosts`
     ([libhosts.sml](../../../tests/runner/libhosts.sml)), host builds, and
     `make check-cross`.
   - In [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), add
     `RuneOnly` to `ExampleProjects.gate` (`Ordinary | Sdl | NativeWin32 |
     RuneOnly`) so `example-project-inventory` classifies `examples/{font,draw,plot}/*.build`
     cleanly and tests them under `bin/rune` + `bin/runevm` without scheduling
     non-Rune host compilers.
   - Implementation remains pure 7-bit ASCII Standard ML '97 without `_prim`
     or `withtype` inside `sig ... end`, using direct `structure Foo :> FOO`
     opaque sealing, `Area: Graphics` on `lib/geom3d`/`lib/font`/`lib/draw`/
     `lib/plot` signatures, `Area: Mathematics` on `lib/math` signatures, and
     `Implements:` on structure comments only—while freely leveraging Rune's
     guaranteed 63-bit `int`/`word` and native `Int64`/`Word64`/`Real32`
     without non-Rune host workarounds.

10. **Refinement: Four-tier verification & `bin/rune-external` conformance runners with zero required system packages (`D10`).**
    - Every external differential oracle needed to cross-check all 5 libraries
      is already installed on this machine (`FreeType 2.13`, `HarfBuzz 8.3`,
      `FriBidi`, `Pango 1.0`, `LuaLaTeX`, the 72-font Latin Modern OpenType
      text suite + `latinmodern-math.otf`, `DejaVuSerif`/`DejaVuMathTeXGyre.ttf`,
      129 system fonts, `Cairo`, `librsvg-2`, `MuPDF`, `Ghostscript 10.02`,
      `NumPy 1.26.4`, `SciPy 1.11.4`, `Matplotlib 3.6.3`), wired into three
      pure-SML `bin/rune-external` runners: **`fontconf`**, **`drawconf`**, and
      **`plotconf`**.

11. **Refinement: Interactive & animation readiness without implementing GUI/animation now (`D11`).**
    - Animations (keyframe timelines, APNG/video sequences, 60 fps canvas
      playback) and user interaction (hover tooltips, click/lasso selection, 2D
      pan/zoom, 3D arcball camera drag, parameter sliders, linked facet
      brushing) belong to a **future roadmap**. However, retrofitting them onto
      a static-only graphics stack typically forces breaking rewrites.
    - This roadmap embeds six lightweight, zero-regret architectural hooks so
      future interactivity and animation plug straight in without changing any
      existing signature:
      1. `Draw.Tagged` / `Draw3d.Tagged3d` semantic picking wrappers + pure
         geometrical `Draw.hitTest : scene * Geom2d.point * real -> int list`;
      2. `Plot.compile : FontBook.t -> figure -> compiled_figure` (with
         `Plot.toDraw` projecting `#scene`) retaining every panel's inverse
         `screenToData` / `dataToScreen` mapping, 3D `Geom3d.camera` + `box3`,
         and typed `hit_target` table (`Plot.hitTestFigure`);
      3. `Geom3d.unprojectRay` (3D ray casting) alongside `orbitCamera` and
         `quatSlerp` (smooth 3D camera transitions);
      4. `DrawRaster` dirty-rectangle scissor `clipRectPx` and frame-persistent
         `rasterizeWithCache` (reusing `FontRaster.cache` across 60+ fps frames);
      5. `FontRaster` `HintNone` fractional subpixel phase caching + `Sdf`
         (preventing hinted-text "swimming" during smooth zoom/motion); and
      6. 100% immutable scene/figure values with explicit `withXLim`/`withYLim`/
         `withCamera3d` domain locking so an animation is simply
         `t : real -> Plot.figure` and an interactive Elm-style loop is
         `(model * event -> model) * (model -> Plot.figure)`.

## Where we are

### Existing Rune libraries reused without touching internals

- **`lib/unicode`** ([utf8_sig.sml](../../../lib/unicode/utf8_sig.sml),
  [code_point_sig.sml](../../../lib/unicode/code_point_sig.sml),
  [grapheme_sig.sml](../../../lib/unicode/grapheme_sig.sml),
  [normalize_sig.sml](../../../lib/unicode/normalize_sig.sml)): strict UTF-8
  codecs, UCD general categories, UAX #29 grapheme clusters, and UAX #15
  NFC/NFD normalization (untouched; UAX #9/14/24 live inside `lib/font`).
- **`lib/color`** ([color_sig.sml](../../../lib/color/color_sig.sml),
  [color_palette_sig.sml](../../../lib/color/color_palette_sig.sml)): `SRgb`,
  `LinearRgb`, `Oklab`, `Oklch`, `CieLabD50`, WCAG contrast, and perceptual
  scientific colormaps (`viridis`, `cividis`, `magma`, `plasma`, `coolwarm`,
  `okabeIto`, `tableau10`, `InterpLinearRgb`, `InterpOklab`).
- **`lib/geom2d`** ([geom2d_sig.sml](../../../lib/geom2d/geom2d_sig.sml)):
  2D points, vectors, monoidal bounding boxes, $3 \times 3$ affine matrices,
  `arcToCubics`, Bezier evaluation/subdivision, tight analytical bounds, and
  adaptive flattening.
- **`lib/opentype`** ([opentype_sig.sml](../../../lib/opentype/opentype_sig.sml),
  [opentype_outline_sig.sml](../../../lib/opentype/opentype_outline_sig.sml),
  [opentype_layout_sig.sml](../../../lib/opentype/opentype_layout_sig.sml),
  [opentype_subset_sig.sml](../../../lib/opentype/opentype_subset_sig.sml)):
  `.ttf`/`.otf`/`.ttc` container parsing, `rawTable` (exposing raw `GDEF`,
  `GSUB`, `GPOS`, `MATH`, `OS/2`, `head`, `hmtx` tables cleanly), `glyf` &
  `CFF`/`CFF2` outline extraction to `Geom2d.segment list list`,
  `createTrueType` for embedded pure-SML fallback fonts, and `OpenTypeSubset`.
- **`lib/icc`, `lib/image`, `lib/png`, `lib/tiff`**
  ([icc_sig.sml](../../../lib/icc/icc_sig.sml),
  [image_sig.sml](../../../lib/image/image_sig.sml),
  [image_convert_sig.sml](../../../lib/image/image_convert_sig.sml),
  [png_sig.sml](../../../lib/png/png_sig.sml),
  [tiff_sig.sml](../../../lib/tiff/tiff_sig.sml)): unboxed strided `Rgba8`/
  `Rgba16`/`Float32x4` raster buffers, linear premultiplication, and PNG-3 /
  TIFF 6.0 encoders & decoders.
- **`lib/svg` & `lib/pdf`** ([svg_sig.sml](../../../lib/svg/svg_sig.sml),
  [svg_path_sig.sml](../../../lib/svg/svg_path_sig.sml),
  [svg_build_sig.sml](../../../lib/svg/svg_build_sig.sml),
  [pdf_sig.sml](../../../lib/pdf/pdf_sig.sml),
  [pdf_content_sig.sml](../../../lib/pdf/pdf_content_sig.sml),
  [pdf_font_sig.sml](../../../lib/pdf/pdf_font_sig.sml),
  [pdf_image_sig.sml](../../../lib/pdf/pdf_image_sig.sml),
  [pdf_page_sig.sml](../../../lib/pdf/pdf_page_sig.sml)): full SVG 1.1/2 DOM
  and PDF 1.7/2.0 writer with subsetted OpenType `/Type0` Unicode embedding.

### Baseline machine tools & fonts (probed 2026-12-08)

All primary reference engines and OpenType `MATH` fonts are already installed
on the host (zero additional `apt` packages required):

- **Font shaping, BiDi, layout, LaTeX math & rasterization:** `FreeType 2.13`
  (`libfreetype.so.6`), `HarfBuzz 8.3` (`libharfbuzz.so.0`), `FriBidi`
  (`libfribidi.so.0`), `Pango 1.0` & `PangoCairo` (`libpango-1.0.so.0`,
  `libpangocairo-1.0.so.0`, `/usr/bin/pango-view`, PyGObject `gi 3.48.2`),
  `Fontconfig` (`libfontconfig.so.1`, `/usr/bin/fc-list`), `LuaLaTeX`
  (`/usr/bin/lualatex`), `pdfLaTeX` (`/usr/bin/pdflatex`), Python
  `fontTools 4.46.0`, the **complete 72-font Latin Modern OpenType text
  superfamily** in `/usr/share/texmf/fonts/opentype/public/lm/`
  (`lmroman{5,6,7,8,9,10,12,17}-{regular,italic,bold,bolditalic}.otf`,
  `lmsans{8,9,10,12,17}-*.otf`, `lmmono{8,9,10,12}-*.otf`) paired with
  `/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf`
  (OpenType `CFF ` + `MATH`), the **DejaVu Serif/Sans superfamily** paired with
  `/usr/share/fonts/truetype/dejavu/DejaVuMathTeXGyre.ttf` (TrueType `glyf` +
  `MATH`), and **129 real `.ttf`/`.otf` system fonts** in `/usr/share/fonts/`
  (including `DejaVuSans.ttf` covering Latin, Greek, Cyrillic, Hebrew, and
  Arabic `GSUB`/`GPOS`).
- **2D/3D vector graphics & PDF/SVG rendering:** `Cairo` (`libcairo.so.2`),
  `librsvg-2` (`librsvg-2.so.2`), `MuPDF` (`/usr/bin/mutool`), `Ghostscript
  10.02` (`/usr/bin/gs`), `Pillow 10.2.0`.
- **Numerical math, ODEs, statistics & plotting:** `NumPy 1.26.4`,
  `SciPy 1.11.4`, `Matplotlib 3.6.3`. (`R`/`Rscript` and `resvg` are not
  installed and remain purely optional cross-checks.)

## What the specifications and mathematical literature say

### 1. 3D Projective Geometry & Homogeneous Frustum Clipping (`lib/geom3d`)

- **Right-handed camera & view-projection pipeline:**
  Given eye $\mathbf{e}$, target $\mathbf{c}$, and world up $\mathbf{u}$:
  $$\mathbf{f} = \frac{\mathbf{c} - \mathbf{e}}{\|\mathbf{c} - \mathbf{e}\|}, \quad \mathbf{s} = \frac{\mathbf{f} \times \mathbf{u}}{\|\mathbf{f} \times \mathbf{u}\|}, \quad \mathbf{u}' = \mathbf{s} \times \mathbf{f}$$
  The column-major view matrix maps world points into camera space with the
  camera looking along $-z$; `orbitCamera` computes $\mathbf{e}$ from
  `(target, distance, azimuthDeg, elevationDeg)` with pole clamping
  $|\text{elevation}| \le 89.9^\circ$ so $\mathbf{s}$ never degenerates.
- **Projections:**
  - `Perspective {fovYRad, aspect, near, far}` ($0 < n < f$): OpenGL-style
    symmetric NDC $z_{\text{ndc}} \in [-1, 1]$ with $t = \cot(\text{fovY}/2)$,
    $m_{00} = t/\text{aspect}$, $m_{11} = t$,
    $m_{22} = -(f+n)/(f-n)$, $m_{23} = -2fn/(f-n)$, $m_{32} = -1$.
  - `Orthographic {left, right, bottom, top, near, far}` and `Isometric {scale, near, far}`:
    affine parallel projection with $w_c \equiv 1$ (preserving parallel 3D axes
    for engineering & Mathematica-style 3D boxes).
- **Unit quaternions & SLERP:**
  $q = (w, \mathbf{v})$ normalized to $\|q\| = 1$. Shortest-arc spherical
  linear interpolation flips $q_1 \leftarrow -q_1$ if $q_0 \cdot q_1 < 0$,
  falling back to normalized linear interpolation when $\cos\Omega > 0.9995$.
- **6-plane homogeneous clip-space frustum clipping (pre-division):**
  Every vertex is transformed to clip coordinates $\mathbf{p}_c = (x_c, y_c, z_c, w_c) = M_{\text{vp}} \cdot (x, y, z, 1)^T$.
  A point lies inside the view frustum iff all six linear homogeneous
  inequalities hold:
  $$w_c + x_c \ge 0,\; w_c - x_c \ge 0,\; w_c + y_c \ge 0,\; w_c - y_c \ge 0,\; w_c + z_c \ge 0,\; w_c - z_c \ge 0$$
  `clipPolygonFrustum` applies Sutherland-Hodgman sequentially against all 6
  clip planes in 4D homogeneous space (interpolating both position and vertex
  color/attribute linearly in clip space by $t = d_a / (d_a - d_b)$) *before*
  dividing by $w_c > 0$. `clipSegmentFrustum` applies homogeneous Liang-Barsky
  in $O(1)$. No geometry with $w_c \le 0$ ever enters perspective division.
- **3D plane splitting (for BSP vector hidden-surface removal):**
  For splitting plane $\Pi : \mathbf{n} \cdot \mathbf{p} + d = 0$ with
  thickness tolerance $\epsilon = 10^{-7}$, classify vertices into `Front`
  ($s > \epsilon$), `Back` ($s < -\epsilon$), and `Coplanar` ($|s| \le \epsilon$),
  splitting straddling polygons and segments exactly at
  $t = s_0 / (s_0 - s_1)$.

### 2. Numerical Analysis, ODEs & Statistical Computing (`lib/math`)

- **Overflow-safe `Complex` arithmetic & transcendental functions:**
  - `abs` and `div` follow Smith's / Priest's scaled algorithm (scaling by
    $\max(|a|, |b|)$) so $|z|$ and $z_1 / z_2$ never spuriously overflow or
    underflow for $|z| \sim 10^{200}$.
  - Principal branch cuts follow C99 / IEEE 754 / Abramowitz & Stegun:
    $\arg(z) \in (-\pi, \pi]$, $\ln z = \ln |z| + i \arg z$,
    $\sqrt{z}$ cut along $(-\infty, 0)$.
  - Complex $\Gamma(z)$ uses the **Lanczos approximation** ($g = 7$, $N = 9$
    coefficients, relative error $< 2 \times 10^{-15}$ on $\operatorname{Re} z \ge 0.5$)
    paired with Euler's reflection formula
    $\Gamma(z)\Gamma(1 - z) = \pi / \sin(\pi z)$ for $\operatorname{Re} z < 0.5$.
  - Complex Riemann $\zeta(s)$ uses Borwein's accelerated alternating Dirichlet
    $\eta$ series ($\zeta(s) = (1 - 2^{1-s})^{-1} \eta(s)$, $n = 24$ terms for
    $\sim 15$-digit precision on $\operatorname{Re} s > -10$) plus the
    functional equation $\zeta(s) = 2^s \pi^{s-1} \sin(\frac{\pi s}{2}) \Gamma(1-s)\zeta(1-s)$
    for $\operatorname{Re} s < 0$.
- **Special functions (`Special`):**
  - `erf` / `erfc`: Cody (1969) rational Chebyshev approximations across
    $|x| \le 0.46875$, $0.46875 < |x| \le 4$, and $|x| > 4$ (relative error
    $< 10^{-15}$).
  - Regularized incomplete gamma $P(a, x) = \gamma(a, x)/\Gamma(a)$ and
    $Q(a, x) = 1 - P(a, x)$: power series for $x < a + 1$ and modified Lentz
    continued fraction for $x \ge a + 1$.
  - Regularized incomplete beta $I_x(a, b)$: symmetry transform
    $I_x(a, b) = 1 - I_{1-x}(b, a)$ when $x > (a + 1)/(a + b + 2)$, evaluated
    by modified Lentz continued fraction to relative tolerance $3 \times 10^{-15}$.
- **Dense linear algebra (`LinAlg`) & splines (`Spline`):**
  - Partial-pivot LU (`solveLu`), SPD Cholesky (`solveCholesky`), and
    Householder QR (`leastSquaresQr`) for full-rank numerical stability on
    ill-conditioned polynomial / NIST StRD regressions (avoiding normal
    equations $X^T X$ squaring the condition number!).
  - `Spline`: tridiagonal Thomas solver for `NaturalCubic`, `ClampedCubic`,
    and `NotAKnotCubic`, plus **Fritsch-Carlson (1980) Monotone PCHIP**
    (weighted harmonic mean slopes preventing overshoot between monotone data
    points) and Akima local slopes.
- **Adaptive ODE integrators (`Ode`):**
  - **`DormandPrince45`:** 7-stage FSAL embedded $5(4)$ Runge-Kutta pair
    (Dormand & Prince 1980) with scaled RMS error norm
    $\text{err} = \sqrt{\frac{1}{d}\sum_i \left(\frac{e_i}{\text{atol} + \text{rtol}\max(|y_i|, |y_{i,\text{new}}|)}\right)^2}$,
    PI step controller $h_{\text{new}} = h \cdot \operatorname{clamp}(0.9\,\text{err}^{-1/5},\, 0.2,\, 5.0)$,
    and **Shampine's 7-stage 4th-order dense output polynomial** so
    `solution.eval t` gives $C^1$-smooth $O(h^4)$ intermediate states without
    forcing tiny plot step sizes.
  - **`Rosenbrock23Stiff`:** Shampine & Reichelt (1997) `ode23s` linearly
    implicit 2nd/3rd-order Rosenbrock-W solver ($d = 1 / (2 + \sqrt{2})$),
    solving $(I - d h J)\, k_i = \dots$ via `LinAlg.solveLu` with automatic
    forward-difference Jacobian $J_{ij} = \partial f_i / \partial y_j$. Handles
    stiff chemical kinetics (Robertson, Van der Pol $\mu = 1000$) cleanly where
    explicit `RK45` stalls.
- **Continuous distributions (`Dist`):**
  - `qnorm` (Normal inverse CDF): Wichura AS 241 rational approximation
    refined by 1 Halley iteration to $< 10^{-15}$ accuracy across
    $p \in [10^{-300}, 1 - 10^{-16}]$.
  - `StudentT`, `ChiSquare`, `FisherF`, `GammaDist`, `BetaDist`: CDFs via
    `Special.regBetaI` and `Special.regGammaP`; quantiles via asymptotic
    initial guess + safeguarded Newton-Halley bisection.
- **R-compatible statistical engine (`Stats`):**
  - **Hyndman & Fan (1996) 9 quantile definitions (`R1..R9`):** Given sorted
    sample $x_{(1)} \le \dots \le x_{(n)}$ and $p \in [0, 1]$:
    - Discontinuous types `R1` ($h = np$, $\gamma = 0$ if integer else $1$),
      `R2` (averaging at discontinuities), `R3` ($h = np - 1/2$, nearest even).
    - Continuous piecewise-linear types `R4..R9`: $h = np + m_k$,
      $j = \lfloor h \rfloor$, $\gamma = h - j$,
      $Q_k(p) = (1 - \gamma)x_{(j)} + \gamma x_{(j+1)}$ with:
      `R4` $m_4 = 0$; `R5` $m_5 = 1/2$; `R6` $m_6 = p$; **`R7` (R & NumPy
      default)** $m_7 = 1 - p$ ($h = (n - 1)p + 1$); `R8` $m_8 = (p + 1)/3$
      (median-unbiased); `R9` $m_9 = p/4 + 3/8$ (normal-unbiased).
  - **Histogram bin rules:** Freedman-Diaconis $h = 2\,\text{IQR}\,n^{-1/3}$,
    Scott $h = 3.49\,\hat{\sigma}\,n^{-1/3}$, Sturges
    $k = \lceil \log_2 n + 1 \rceil$, Doane $k = 1 + \log_2 n + \log_2(1 + |g_1|/\sigma_{g_1})$.
  - **Kernel Density Estimation (`kde1d`, `kde2d`):** Silverman's rule
    $h = 0.9 \min(\hat{\sigma}, \text{IQR}/1.34)\,n^{-1/5}$, Scott's rule
    $h = 1.06\,\hat{\sigma}\,n^{-1/5}$, and **Sheather-Jones (1991) plug-in**
    fixed-point bandwidth for multimodal distributions; 2D Gaussian product
    KDE via Scott's $n^{-1/6}$ covariance-scaled bandwidth matrix.
  - **Boxplot, ECDF, Q-Q, OLS & `LOESS`:**
    - Tukey fences $[Q_1 - 1.5\,\text{IQR},\, Q_3 + 1.5\,\text{IQR}]$ with
      whiskers retracted to the furthest in-fence sample point; McGill-Tukey-
      Larsen 95% median notches $M \pm 1.58\,\text{IQR}/\sqrt{n}$.
    - ECDF simultaneous 95% Dvoretzky-Kiefer-Wolfowitz band
      $\hat{F}_n(x) \pm \sqrt{\ln(2 / 0.05)/(2n)}$.
    - Q-Q normal plot with Filliben / Blom plotting positions
      $p_i = (i - 3/8)/(n + 1/4)$, quartile reference line through
      $(z_{0.25}, Q_{0.25})$ and $(z_{0.75}, Q_{0.75})$, and pointwise 95%
      order-statistic standard error envelope
      $\text{SE}_i = \frac{\hat{\sigma}}{\phi(z_i)}\sqrt{\frac{p_i(1-p_i)}{n}}$.
    - OLS (`ols`) & polynomial (`polyFit`) via centered/scaled Householder QR
      giving exact 95% confidence band
      $\hat{y}(x_0) \pm t_{0.975, n-p}\, s \sqrt{\mathbf{x}_0^T (X^T X)^{-1} \mathbf{x}_0}$
      and prediction band
      $\hat{y}(x_0) \pm t_{0.975, n-p}\, s \sqrt{1 + \mathbf{x}_0^T (X^T X)^{-1} \mathbf{x}_0}$.
    - **Cleveland (1979) `LOESS`:** Span $\alpha \in (0, 1]$ selecting the
      $q = \max(\text{degree} + 2, \lfloor \alpha n \rfloor)$ nearest neighbors
      with tricube kernel $w(u) = (1 - |u|^3)^3$ for $|u| < 1$, weighted QR
      local linear (`degree = 1`) or quadratic (`degree = 2`) fit, 2 iterations
      of bisquare robustness reweighting
      $w_B(r) = (1 - (r / (6\,\text{MAD}))^2)^2$, and pointwise standard error
      from the local hat weights.

### 3. Unicode Segmentation, OpenType Shaping, OpenType `MATH` & Analytical Font Rasterization (`lib/font`)

- **UAX #9 Bidirectional Algorithm, UAX #24 Scripts & UAX #14 Line Breaks (`FontBidi`):**
  - Compact run-length-encoded UCD tables (`Bidi_Class`, `Bidi_Paired_Bracket`,
    `Bidi_Mirroring_Glyph`, `Script`, `Line_Break`) compiled into pure-SML
    binary-search vectors inside `lib/font` (leaving `lib/unicode` untouched).
  - Implements full UAX #9 paragraph level detection (`P2`–`P3`), explicit
    directional status stack (`X1`–`X8`, max depth `125`), isolating run
    sequences (`X10`), weak types (`W1`–`W7`), neutral & paired-bracket
    resolution (`N0`–`N2`), implicit levels (`I1`–`I2`), and per-line visual
    reordering & trailing whitespace reset (`L1`–`L4`).
  - Splits every BiDi run further by UAX #24 script (`Common`/`Inherited`
    resolved to neighbor scripts) before OpenType shaping.
  - Emits exact UAX #14 break opportunities (`BreakMandatory`, `BreakAllowed`,
    `BreakProhibited`) handling `BK`/`CR`/`LF`/`NL`, `WJ`/`GL`, `BA`/`HY`,
    numeric punctuation `NU`/`IS`/`SY`, and CJK `ID` breaks.
- **HarfBuzz-Model OpenType Shaper (`FontShape`):**
  - Reads raw `GDEF`, `GSUB`, `GPOS`, and `kern` tables via `OpenType.rawTable`.
  - Parses `ScriptList`, `FeatureList`, `LookupList`, `Coverage` (Formats 1 &
    2), and `ClassDef` (Formats 1 & 2).
  - **All `GSUB` lookup types (`1..8`):** `1` Single, `2` Multiple, `3`
    Alternate, `4` Ligature, `5` Context, `6` ChainingContext, `7` Extension,
    `8` ReverseChainingSingle.
  - **All `GPOS` lookup types (`1..9`):** `1` SinglePos, `2` PairPos (Formats
    1 & 2, ValueRecords `XPlacement`/`YPlacement`/`XAdvance`/`YAdvance`), `3`
    CursiveAttachment, `4` MarkToBase, `5` MarkToLigature, `6` MarkToMark, `7`
    ContextPos, `8` ChainingPos, `9` ExtensionPos.
  - Applies Arabic contextual joining (`isol`/`init`/`medi`/`fina`/`rlig`) for
    `arab` runs, tracks `GDEF` mark filtering sets and `IgnoreMarks` flags,
    enforces lookup recursion depth `<= 64`, maintains monotonic byte `cluster`
    indices, and honors `tnum` (tabular numerals) by default on plot tick
    labels.
- **Paragraph Layout & Knuth-Plass Optimal Breaking (`FontLayout`):**
  - Supports `NoWrap`, `GreedyWrap` (`Parley`/`SkParagraph`), and
    **`KnuthPlassOptimal`** (Knuth & Plass 1981): models runs as Box/Glue/
    Penalty items, computes line adjustment ratio $r_\ell$ and badness
    $b_\ell = 100\,|r_\ell|^3$, and runs dynamic programming over feasible
    breakpoints minimizing total demerits
    $$D = \sum_{\ell} \left((1 + b_\ell + p_\ell)^2 + \alpha_{\text{adj}}(\ell - 1, \ell)\right)$$
    for balanced multi-line titles, annotations, and captions.
  - Automatic inline math scanning (`layoutMixedMath`): splits prose strings on
    unescaped `` `$...$` `` delimiters (with `\$` escaping a literal dollar),
    typesetting math boxes via `FontMath` aligned cleanly on the prose baseline.
- **LaTeX Math & ISO/IEC 14496-22 §6.3.6 OpenType `MATH` Engine (`FontMath`):**
  - Parses LaTeX math syntax into a typed `math_ast`:
    - Implicit multiplication & automatic math-italic variable mapping to
      Unicode Mathematical Alphanumeric Symbols (`U+1D400..U+1D7FF`), with
      explicit font commands (`\mathrm`, `\mathbf`, `\mathit`, `\mathsf`,
      `\mathtt`, `\mathcal`, `\mathbb`, `\text{...}`).
    - Fractions (`\frac`, `\dfrac`, `\tfrac`, `\binom`), roots (`\sqrt{...}`,
      `\sqrt[n]{...}`), super/subscripts (`^`, `_`, `\limits`, `\nolimits`),
      large operators (`\sum`, `\prod`, `\int`, `\iint`, `\oint`, `\lim`,
      `\sup`, `\inf`, `\bigcup`, `\bigcap`), extensible delimiters
      (`\left( ... \right]`, `\big`, `\Big`, `\bigg`, `\Bigg`, `\|`, `\langle`,
      `\rangle`, `\lfloor`, `\lceil`), accents (`\hat`, `\widehat`, `\tilde`,
      `\widetilde`, `\vec`, `\bar`, `\overline`, `\underline`, `\dot`, `\ddot`),
      matrices (`pmatrix`, `bmatrix`, `vmatrix`, `Bmatrix`, `cases`, `aligned`),
      all Greek letters, arrows, relations, binary operators, and spacing
      (`\,`, `\:`, `\;`, `\!`, `\quad`, `\qquad`).
  - **OpenType `MATH` binary table (`ISO/IEC 14496-22 §6.3.6`):**
    Reads `MathHeader` ->
    1. `MathConstants` (56 design-unit parameters including
       `scriptPercentScaleDown`, `scriptScriptPercentScaleDown`, `axisHeight`,
       `accentBaseHeight`, `flattenedAccentBaseHeight`,
       `subscriptShiftDown`, `superscriptShiftUp`, `subSuperscriptGapMin`,
       `fractionNumeratorShiftUp`, `fractionDenominatorShiftDown`,
       `fractionRuleThickness`, `fractionNumeratorGapMin`,
       `radicalVerticalGap`, `radicalRuleThickness`, `radicalExtraAscender`,
       `radicalKernBeforeDegree`, `radicalKernAfterDegree`,
       `upperLimitGapMin`, `lowerLimitGapMin`, `displayOperatorMinHeight`);
    2. `MathGlyphInfo` (`MathItalicsCorrectionInfo`,
       `MathTopAccentAttachment`, `ExtendedShapeCoverage`, `MathKernInfo`
       cut-in kerning for nested sub/superscripts);
    3. `MathVariants` (`minConnectorOverlap`, `VerticalGlyphCoverage` &
       `HorizontalGlyphCoverage`, `MathGlyphConstruction` size variants &
       multi-part `GlyphAssembly` extenders for arbitrary-height parentheses,
       radicals, and wide hats/overbraces).
    - Falls back seamlessly to Knuth *TeXbook* Appendix G parameters when a
      font lacks a `MATH` table.
- **Seamless LaTeX-Quality Text-vs-Math Typography (`FontBook` + `FontMath` + `FontLayout`):**
  To eliminate every visual artifact that distinguishes non-LaTeX plotters from
  authentic LaTeX output:
  1. **Optical-size matched superfamilies (`FontBook.typeface_pair`):**
     `FontBook.resolveOptical` picks the true optical design size from
     `lmroman{5,6,7,8,9,10,12,17}` (matching how LaTeX switches to `cmr7`/`cmr5`
     at small caption and tick sizes) while `FontMath` activates OpenType
     `GSUB` **`ssty = 1`** (`ScriptStyle`) and **`ssty = 2`**
     (`ScriptScriptStyle`) inside `latinmodern-math.otf` / `DejaVuMathTeXGyre.ttf`
     so subscripts and superscripts have matching optical stem weight, plus
     **`dtls`** (dotless $\imath, \jmath$) under math accents (`\hat{i}`,
     `\vec{j}`). When custom text and math fonts are mixed with
     `scaleMathToExHeight = true`, `FontBook.resolveMath` scales math by
     $\text{ex}_{\text{prose}} / \text{ex}_{\text{math}}$ (`Scale=MatchLowercase`).
  2. **Unified numerals, `\text{...}`, `\mathrm{...}`, and `\operatorname`:**
     `\text{...}` inside math mode invokes `FontShape.shapeRun` on the paired
     prose font at the active style's scaled `sizePt` (preserving spaces,
     kerning, and `fi`/`fl` ligatures), while tick numerals (`0.5`, `` `$10^{-3}$` ``),
     `\mathrm{...}`, and operator names (`\sin`, `\cos`, `\ln`, `\exp`, `\lim`,
     `\max`, `\det`) share the identical upright numeral and roman letterforms.
  3. **True TeX 8-state cramped lattice & $8 \times 8$ mu-spacing with unary
     `+/-` disambiguation:** Tracks all 8 styles ($D, D', T, T', S, S', SS, SS'$,
     switching to cramped in denominators, radicands, and subscripts); applies
     Knuth's exact `Ord`/`Op`/`Bin`/`Rel`/`Open`/`Close`/`Punct`/`Inner`
     `mu = 1/18 em` inter-atom spacing (`thin = 3 mu`, `med = 4 mu`,
     `thick = 5 mu`), collapsing `Bin`/`Rel` spacing to `0 mu` inside
     `Script`/`ScriptScript` styles (`$2^{n-1}$`) and demoting `+/-` to unary
     `Ord` (`0 mu`) at start-of-list or after `Open`/`Bin`/`Rel`/`Punct`
     (`$-x$`, `$f(-x)$`, `$x = -1$`, `$2^{-k}$`).
  4. **Single baseline & single subpixel pipeline:** `FontLayout.layoutMixedMath`
     emits prose and math glyphs onto one shared `y = 0` baseline (`line.glyphs`
     + `line.rules`) rasterized by the exact same `FontRaster` analytical
     linear-sRGB engine (or subsetted `/Type0` vector glyphs in `PdfDraw`).
- **Auto-Hinting & Exact Analytical Glyph Rasterization (`FontRaster`):**
  - **Auto-hinter (`HintAutoGrid`):** Extracts horizontal alignment zones
    (baseline $y = 0$, x-height, cap-height, descender) and dominant stem
    widths from the font's reference glyphs (`H`, `O`, `x`, `o`), snapping
    horizontal segments and blue zones to integer pixel boundaries while
    preserving outline proportions; `HintNone` keeps exact unhinted fractional
    subpixel coordinates (default for rotated/angled plot labels and high-DPI
    exports).
  - **Analytical signed-trapezoid scanline rasterizer (`ftgrays`/`zeno`):**
    Flattens quadratic/cubic glyph contours to monotonic oriented line segments
    within $\le 0.05\text{ px}$. For each segment crossing scanline $y$ with
    vertical span $\Delta y = y_1 - y_0 \in [-1, 1]$ inside pixel column $x$:
    $$\text{cover}[x] \mathrel{+}= \Delta y, \qquad \text{area}[x] \mathrel{+}= \Delta y \cdot \frac{(x_0 - x) + (x_1 - x)}{2}$$
    Prefix-summing `cover` across the scanline yields exact analytical pixel
    winding coverage $\alpha_x = \operatorname{clamp}(|\text{prefix}_x - \text{area}_x|,\, 0,\, 1)$
    with zero supersampling banding.
  - **Linear-light compositing & LCD subpixel FIR:**
    - `GrayscaleAA`: composites coverage in **linear sRGB**
      ($C_{\text{out}} = \text{sRGB}(\alpha C_{\text{fg,lin}} + (1 - \alpha) C_{\text{bg,lin}})$)
      eliminating gamma stem thinning/darkening on light and dark themes.
    - `SubpixelLcdRgb`: evaluates analytical coverage at $3\times$ horizontal
      subpixel resolution and convolves with FreeType's energy-conserving 5-tap
      Harmony/ClearType FIR kernel `[8, 77, 86, 77, 8] / 256` to suppress color
      fringing.
    - `Sdf {spreadPx}`: exact signed Euclidean distance from pixel centers to
      glyph contours normalized by `spreadPx` into `[0..255]`.

### 4. 2D/3D Vector Graphics, Kurbo Stroking, BSP Vector Projection & Bridges (`lib/draw`)

- **Kurbo / Tiller-Hanson Parallel Bezier Stroke Expansion (`DrawPath`):**
  - Splits stroked contours at exact dash transitions using Gauss-Legendre
    arclength parameterization.
  - Expands each stroked cubic Bezier segment $B(t)$ by half-width $d = w/2$
    along the unit normal $\mathbf{n}(t)$ using Raph Levien's `Kurbo` recursive
    subdivision: isolates cusps where $\kappa(t)\cdot d = \pm 1$, fits an
    analytical offset cubic matching endpoint positions and tangents, and
    subdivides until the midpoint normal-distance error is $< 0.05\text{ pt}$.
  - Joins adjacent offset segments with exact `JoinRound` (circular arcs),
    `JoinMiter limit` (reverting to bevel when $1 / \sin(\theta/2) > \text{limit}$),
    or `JoinBevel`, and seals open endpoints with `CapButt`, `CapRound`, or
    `CapSquare` into closed `NonZero`-fillable vector contours.
- **2D Analytical Rasterizer (`DrawRaster`):**
  - Reuses the exact analytical signed-trapezoid coverage engine for arbitrary
    `NonZero` ($\operatorname{clamp}(|w|, 0, 1)$) and `EvenOdd`
    ($1 - |(|w| \bmod 2) - 1|$) filled paths.
  - Composites all paint layers in **premultiplied linear sRGB** supporting
    Porter-Duff `SrcOver` and W3C Compositing & Blending Level 1 (`Multiply`,
    `Screen`, `Overlay`, `Darken`, `Lighten`), `LinearGradient` /
    `RadialGradient` interpolated in either `ColorPalette.InterpLinearRgb` or
    perceptual `ColorPalette.InterpOklab`, nested `Clip` & luminance/alpha
    `Mask` layers, and bilinear / Catmull-Rom bicubic `Image.t` resampling.
- **3D Scene Projection & Dual HSR (`Draw3d`):**
  - **Vector path (`projectTo2d`):** Transforms primitives into camera space,
    computes directional + hemisphere normal shading
    $I = a + (1 - a)\max(0, \mathbf{n} \cdot \mathbf{l})$ (or two-sided
    $|\mathbf{n} \cdot \mathbf{l}|$ for open mathematical surfaces), clips
    every polygon and 3D polyline against all 6 homogeneous frustum planes,
    and resolves visibility using either:
    - **`BspExactVector`:** builds a balanced 3D Binary Space Partition tree
      (selecting median/minimum-split candidate planes via deterministic
      sampling), splits intersecting triangles and 3D polylines against
      splitting planes (capped at `maxBspFragments` for worst-case safety), and
      traverses back-to-front relative to the camera eye $\mathbf{e}$, emitting
      overlap-free 2D vector `Draw.Fill` / `Draw.Stroke` nodes plus screen-space
      `Billboard3d` labels—producing razor-sharp **vector SVG and PDF 2.0**
      outputs for 3D surfaces, curves, and vector fields!
    - **`DepthSortPainter`:** fast back-to-front centroid/min-z sorting when
      non-intersecting convex meshes are rendered at maximum speed.
  - **Direct raster path (`rasterizeZBuffer`):** Rasterizes frustum-clipped 3D
    triangles into a float32 per-pixel depth buffer ($z_{\text{ndc}} \in [-1, 1]$)
    with perspective-correct barycentric attribute interpolation and optional
    $2 \times 2$ supersampling, then composites 2D vector axes & billboarded
    `FontMath` labels cleanly on top.
- **Demand-Loaded External Format Bridges (`SvgDraw` in `lib/svg`, `PdfDraw` in `lib/pdf`):**
  - **`SvgDraw` (`lib/svg -> lib/draw`):** `toDraw` applies `lib/css` Level 4
    cascading over `Svg.document` and lowers `<path>`, `<rect>`, `<circle>`,
    `<ellipse>`, `<line>`, `<polyline>`, `<polygon>`, `<g>`, nested `<svg>`/
    `viewBox`, `<defs>`/`<use>` (cycle-capped at depth 32), `<clipPath>`,
    `<mask>`, `<linearGradient>`/`<radialGradient>`, `<text>`/`<tspan>` (via
    `FontLayout`), and embedded `data:` `<image>` elements into `Draw.scene`;
    `fromDraw` lowers `Draw.scene` back into clean `Svg.document` (keeping
    vector `<text>` or glyph outlines, `<linearGradient>`/`<radialGradient>`,
    `<clipPath>`, and CSS-4 colors); `rasterize` composes
    `DrawRaster.rasterize o SvgDraw.toDraw`.
  - **`PdfDraw` (`lib/pdf -> lib/draw`):** `fromDraw` emits a spec-compliant
    `%PDF-2.0` `Pdf.document` using `PdfPage`, `PdfContent`, `PdfFont`
    (subsetting every used `OpenType.font` into `/Type0` `/Identity-H` +
    `/ToUnicode`), and `PdfImage`, mapping top-down `Draw` coordinates $(x, y)$
    to PDF bottom-up $(x, H - y)$ via a root `ConcatMatrix` and translating
    gradients and transparency into PDF `/Shading` and `/ExtGState` resources.
- **Interactive- & Animation-Ready Structural Hooks (`Draw`, `Draw3d`, `DrawRaster`):**
  - `Draw.Tagged {id, role, child}` (and `Draw3d.Tagged3d`, propagated through
    `Draw3d.projectTo2d`) attaches lightweight picking identities to plotted
    marks, curves, legends, and labels without changing rendering; `Draw.hitTest`
    walks the scene back-to-front under the active transform & clip stack,
    performing exact winding inclusion on `Fill` contours and closest-point
    curve distance ($\le \text{tolPt}$) on `Stroke` contours.
  - `DrawRaster.options.clipRectPx` scissors scanline rasterization to a
    dirty sub-rectangle, and `DrawRaster.rasterizeWithCache` reuses a caller-
    owned `FontRaster.cache` across successive animation or hover frames.

### 5. Mathematical & Statistical Plotting Algorithms (`lib/plot`)

- **Jittered Curvature-Adaptive 1D Sampling & Pole/Discontinuity Splitting:**
  1. Given resolved domain $[a, b]$ and plot width $W_{\text{px}}$, seed
     $N_0 = 65$ intervals with deterministic SplitMix64 jitter
     $x_i = a + (i + 0.15 + 0.70\, u_i)\,\frac{b-a}{N_0}$ so periodic functions
     like $\sin(64\pi x)$ never alias onto a uniform grid.
  2. Transform $(x, f(x))$ through the active axis scales into screen-space
     points $(u_i, v_i)$. Recursively evaluate midpoints when consecutive
     segment deflection angle $\theta > 5^\circ$ or screen chord length exceeds
     threshold, up to `maxDepth = 12` (and `maxPoints = 65536`).
  3. **Pole & jump discontinuity detector (Mathematica `Exclusions` / Maple
     `discont`):** Split the polyline whenever:
     - either endpoint is non-finite (`NaN`, $\pm\infty$) or out-of-domain for
       `Log10`; or
     - a segment's screen-space slope jumps anomalously
       ($|\Delta v_i| > 0.35\, H_{\text{px}}$) and bisecting to depth 12 reveals
       either opposite-sign divergence ($\tan x$, $1/x$) or a monotone jump
       exceeding $8\times$ the neighbor slopes ($\lfloor x \rfloor$, step
       functions). Discontinuous curves break cleanly with zero false vertical
       asymptote walls.
- **Asymptotic-Decider Marching Squares (`implicit2d`, `contour2d`):**
  Evaluates $f(x, y)$ on a regular or 2-level adaptive grid ($[n_x \times n_y]$
  capped at $512 \times 512$). On each cell with corner values
  $(f_{00}, f_{10}, f_{11}, f_{01})$ against threshold $c$, resolves the 16
  topological cases with **Nielson & Hamann's (1991) Asymptotic Decider** at
  saddle cases `5` and `10`:
  $$f_{\text{saddle}} = \frac{f_{00} f_{11} - f_{10} f_{01}}{f_{00} + f_{11} - f_{10} - f_{01}}$$
  comparing $f_{\text{saddle}} \gtrless c$ to pick the exact bilinear hyperbola
  connectivity. Chains segments into continuous smooth polylines (for `contour`)
  and closed clipped cell polygons (for filled `contourf` isobands), placing
  upright inline contour value labels at maximum-flatness interior arc-length
  positions while breaking the contour line underneath the label box.
- **Jobard & Lefer (1997) Evenly-Spaced Streamlines (`stream2d`):**
  Maintains a uniform spatial occupancy grid of cell width $d_{\text{sep}}$
  derived from `density`. Starting from a center seed, integrates forward and
  backward via `Ode.DormandPrince45` in normalized direction
  $\mathbf{v}/\|\mathbf{v}\|$ until exiting the domain, hitting a singularity
  $\|\mathbf{v}\| < 10^{-9}$, looping, or approaching any existing sample
  within $d_{\text{test}} = 0.5\, d_{\text{sep}}$. Queues candidate seeds at
  perpendicular offsets $\pm d_{\text{sep}}$ along each accepted streamline
  until the queue exhausts, placing directional arrowheads along arc length.
- **Perceptual `Oklch` Complex Domain Coloring (`complexDomain`, `complexSurface3d`):**
  Maps complex output $w = f(z)$ to `Color.Oklch`:
  - Hue $H = (\operatorname{deg}(\arg w) + 360) \bmod 360$;
  - Perceptually uniform chroma $C = 0.14$ (gamut-mapped cleanly to sRGB,
    avoiding HSV's perceptual lightness spikes at yellow/cyan!);
  - Base lightness $L_0 = 0.18 + 0.68 \cdot \frac{2}{\pi}\arctan(|w|^{0.45})$
    (zeros dark, poles bright, $|w| = 1$ mid-tone), optionally modulated by
    smooth sawtooth modulus contours ($\log_2 |w| \bmod 1$) and phase contours
    ($\arg w / (\pi/6) \bmod 1$).
- **Talbot, Lin & Hanrahan (2010) Extended Wilkinson Tick Placement (`PlotScale`):**
  Searches candidate nice steps $l \in Q \cdot 10^k$ with
  $Q = [1, 5, 2, 2.5, 4, 3]$ and maximizes the weighted aesthetic score
  $$S = 0.20\,s_{\text{simplicity}} + 0.25\,s_{\text{coverage}} + 0.50\,s_{\text{density}} + 0.05\,s_{\text{legibility}}$$
  using actual `FontShape` tick-label widths for the `legibility` term so tick
  labels never collide. Formats `Log10` ticks cleanly as LaTeX `` `$10^{k}$` ``
  and uses `tabularNums = true` (`tnum`) so vertical y-axis columns align
  digit-for-digit.
- **Constraint-Solved Multi-Panel Layout (`Plot.grid`, `facetWrap`, `facetGrid`, `pairs`, `jointPlot`):**
  Two-pass layout inspired by Julia `Makie.jl`: Pass 1 measures every title,
  subtitle, axis label, rotated y-label, tick column, outside legend, and
  continuous colorbar via `FontLayout`/`FontMath`; Pass 2 aligns panel plot
  boxes across rows and columns into exact bounding rectangles so shared axes,
  marginal histograms (`jointPlot`), and scatter matrices (`pairs`) align to
  the sub-point with zero clipped labels.
- **Interactive ViewModel & Inverse Transforms (`Plot.compile`, `D11`):**
  `Plot.compile` performs layout and returns a `compiled_figure` holding the
  rendered `Draw.scene`, each 2D panel's `panel2d_view` (`screenRectPt`,
  resolved `xLim`/`yLim`, scales, `dataToScreen`, and inverse `screenToData`),
  each 3D panel's `panel3d_view` (`screenRectPt`, `Geom3d.camera`, `dataBox`),
  and the `hits` lookup mapping `Draw.Tagged` IDs to typed `hit_target`
  records (`Plot.hitTestFigure`). Native outputs (`Plot.toDraw`, `Plot.toImage`)
  simply project `#scene (Plot.compile book fig)` and pass it to
  `DrawRaster.rasterize`; external file export (`SvgDraw.fromDraw`,
  `PdfDraw.fromDraw`, `Png.encode`, `Jpeg.encode`, `Tiff.encode`) composes at
  the outer application boundary without adding any format dependency to
  `lib/plot`.

## Architecture and public interfaces

### Library Dependency Graph

```mermaid
flowchart BT
  unicode["lib/unicode (existing, untouched)"]
  color["lib/color (existing: Oklab/Oklch & palettes)"]
  geom2d["lib/geom2d (existing)"]
  opentype["lib/opentype (existing: sfnt, glyf, CFF, subset)"]
  imgcore["lib/icc, lib/image (existing: native raster hub)"]
  rasterio["lib/png, lib/jpeg, lib/tiff (external raster codecs)"]
  css["lib/css (existing)"]

  geom3d["lib/geom3d (NEW: Vec3, Mat4, Quat, Camera3, Frustum clip)"]
  math["lib/math (NEW: Complex, Special, LinAlg, Spline, Ode, Dist, Stats)"]
  font["lib/font (NEW: FontBook, FontBidi, FontShape, FontLayout, FontMath, FontRaster)"]
  draw["lib/draw (NEW: pure native DrawPath, Draw, DrawRaster, Draw3d)"]

  svg["lib/svg (external vector codec: + demand SvgDraw)"]
  pdf["lib/pdf (external vector codec: + demand PdfDraw)"]
  plot["lib/plot (NEW: PlotScale, PlotTheme, Plot, PlotStat)"]

  rasterio --> imgcore

  geom3d --> geom2d
  math --> unicode

  font --> unicode
  font --> color
  font --> geom2d
  font --> opentype
  font --> imgcore

  draw --> unicode
  draw --> color
  draw --> geom2d
  draw --> geom3d
  draw --> opentype
  draw --> font
  draw --> imgcore

  svg --> css
  svg --> font
  svg --> imgcore
  svg --> draw

  pdf --> rasterio
  pdf --> opentype
  pdf --> font
  pdf --> draw

  plot --> unicode
  plot --> color
  plot --> geom2d
  plot --> geom3d
  plot --> math
  plot --> opentype
  plot --> font
  plot --> imgcore
  plot --> draw
```

### Directory Layout and Build Files

1. **`lib/geom3d/` (`requires geom2d end`; exports `Geom3d`, `GEOM3D`):**
   - `library.build`, `README.md` (`<!-- Area: Graphics -->`)
   - Public interfaces: `geom3d_sig.sml`, `geom3d.sml`.
2. **`lib/math/` (`requires unicode end`; exports `Complex`, `COMPLEX`, `Special`, `SPECIAL`, `LinAlg`, `LIN_ALG`, `Spline`, `SPLINE`, `Ode`, `ODE`, `Dist`, `DIST`, `Stats`, `STATS`):**
   - `library.build`, `README.md` (`<!-- Area: Mathematics -->`)
   - Public interfaces: `complex_sig.sml`, `complex.sml`, `special_sig.sml`,
     `special.sml`, `linalg_sig.sml`, `linalg.sml`, `spline_sig.sml`,
     `spline.sml`, `ode_sig.sml`, `ode.sml`, `dist_sig.sml`, `dist.sml`,
     `stats_sig.sml`, `stats.sml`.
3. **`lib/font/` (`requires unicode color geom2d opentype icc image end`; exports `FontBook`, `FONT_BOOK`, `FontBidi`, `FONT_BIDI`, `FontShape`, `FONT_SHAPE`, `FontLayout`, `FONT_LAYOUT`, `FontMath`, `FONT_MATH`, `FontRaster`, `FONT_RASTER`):**
   - `library.build`, `README.md` (`<!-- Area: Graphics -->`)
   - Internal helpers: `font_builtin.sml` (embedded pure-SML unified text +
     math OpenType font synthesized via `OpenTypeOutline.createTrueType` with
     `MATH` table), `font_ucd_tables.sml` (compact UAX #9/14/24 lookup tables),
     `font_ot_tables.sml` (binary `GDEF`/`GSUB`/`GPOS`/`MATH` table decoders),
     `font_autohint.sml` (stem & blue-zone grid fitter).
   - Public interfaces: `font_book_sig.sml`, `font_book.sml`,
     `font_bidi_sig.sml`, `font_bidi.sml`, `font_shape_sig.sml`,
     `font_shape.sml`, `font_layout_sig.sml`, `font_layout.sml`,
     `font_math_sig.sml`, `font_math.sml`, `font_raster_sig.sml`,
     `font_raster.sml`.
4. **`lib/draw/` (`requires unicode color geom2d geom3d opentype font icc image end`; exports `DrawPath`, `DRAW_PATH`, `Draw`, `DRAW`, `DrawRaster`, `DRAW_RASTER`, `Draw3d`, `DRAW3D`):**
   - `library.build`, `README.md` (`<!-- Area: Graphics -->`) — pure native
     Rune 2D/3D vector graphics & rasterizer with zero dependency on external
     file formats (`xml`, `css`, `svg`, `pdf`, `png`, `tiff`).
   - Internal helpers: `draw_kurbo.sml` (parallel Bezier offsetting & dashing),
     `draw_scanline.sml` (analytical signed-trapezoid winding rasterizer),
     `draw_bsp.sml` (3D BSP tree & float32 Z-buffer).
   - Public interfaces: `draw_path_sig.sml`, `draw_path.sml`, `draw_sig.sml`,
     `draw.sml`, `draw_raster_sig.sml`, `draw_raster.sml`, `draw3d_sig.sml`,
     `draw3d.sml`.
5. **Non-breaking demand-loaded vector format extensions (`lib/svg` & `lib/pdf`):**
   - **`lib/svg/`**: appends `opentype font icc image draw` to `requires` and
     adds demand-loaded `svg_draw_sig.sml`, `svg_draw.sml` exporting
     `SvgDraw`, `SVG_DRAW` (zero overhead for existing `Svg`-only callers).
   - **`lib/pdf/`**: appends `font draw` to `requires` and adds demand-loaded
     `pdf_draw_sig.sml`, `pdf_draw.sml` exporting `PdfDraw`, `PDF_DRAW` (zero
     overhead for existing `Pdf`-only callers).
6. **`lib/plot/` (`requires unicode color geom2d geom3d math opentype font icc image draw end`; exports `PlotScale`, `PLOT_SCALE`, `PlotTheme`, `PLOT_THEME`, `Plot`, `PLOT`, `PlotStat`, `PLOT_STAT`):**
   - `library.build`, `README.md` (`<!-- Area: Graphics -->`) — pure native
     Rune plotting with zero dependency on external file formats (`xml`,
     `css`, `svg`, `pdf`, `png`, `jpeg`, `tiff`).
   - Internal helpers: `plot_sample.sml` (jittered curvature-adaptive 1D/3D
     sampler & pole/jump detector), `plot_marching.sml` (asymptotic-decider
     Marching Squares & inline contour labeler), `plot_stream.sml`
     (Jobard-Lefer streamlines & ODE phase portrait builder),
     `plot_layout.sml` (2-pass constraint-solved axis/legend/colorbar/grid
     layout).
   - Public interfaces: `plot_scale_sig.sml`, `plot_scale.sml`,
     `plot_theme_sig.sml`, `plot_theme.sml`, `plot_sig.sml`, `plot.sml`,
     `plot_stat_sig.sml`, `plot_stat.sml`.

### Public SML '97 Signatures

All twenty-four signatures below obey Rune's SML '97 and `runedoc` rules: pure
7-bit ASCII, no `_prim`, no `withtype` inside `sig ... end`, plain Rune 63-bit
`int` and `real`, `Area:` on `signature` comments only, and `Implements:` on
`structure` comments only.

#### 1. `lib/geom3d`: `GEOM3D`

```sml
(* Pure 3D points, vectors, monoidal bounding boxes, unit quaternions, 4x4
   homogeneous transforms, perspective/orthographic/isometric cameras,
   6-plane clip-space frustum clipping, and 3D plane splitting.

   Area: Graphics *)
signature GEOM3D =
sig
  type point3 = {x : real, y : real, z : real}
  type vec3 = {dx : real, dy : real, dz : real}
  type box3 = {minX : real, minY : real, minZ : real, maxX : real, maxY : real, maxZ : real}
  datatype bbox3 = EmptyBox3 | Box3 of box3
  type quat = {w : real, x : real, y : real, z : real}
  type plane3 = {normal : vec3, d : real}
  type ray3 = {origin : point3, dir : vec3}
  type mat4

  datatype projection =
      Perspective of {fovYRad : real, aspect : real, near : real, far : real}
    | Orthographic of {left : real, right : real, bottom : real, top : real, near : real, far : real}
    | Isometric of {scale : real, aspect : real, near : real, far : real}

  type camera = {
    eye : point3,
    target : point3,
    up : vec3,
    projection : projection
  }

  datatype split_result =
      AllFront
    | AllBack
    | AllCoplanar
    | Split of {front : point3 list, back : point3 list}

  val origin3 : point3
  val zeroVec3 : vec3
  val unitX : vec3
  val unitY : vec3
  val unitZ : vec3

  val pt3 : real * real * real -> point3
  val vec3 : real * real * real -> vec3
  val add3 : point3 * vec3 -> point3
  val sub3 : point3 * vec3 -> point3
  val diff3 : point3 * point3 -> vec3
  val addVec3 : vec3 * vec3 -> vec3
  val subVec3 : vec3 * vec3 -> vec3
  val negVec3 : vec3 -> vec3
  val scale3 : real * vec3 -> vec3
  val dot3 : vec3 * vec3 -> real
  val cross3 : vec3 * vec3 -> vec3
  val normSq3 : vec3 -> real
  val norm3 : vec3 -> real
  val normalize3 : vec3 -> vec3
  val dist3 : point3 * point3 -> real
  val lerp3 : point3 * point3 * real -> point3

  val emptyBox3 : bbox3
  val pointBox3 : point3 -> bbox3
  val unionBox3 : bbox3 * bbox3 -> bbox3
  val expandBox3 : bbox3 * point3 -> bbox3
  val boxCenter3 : box3 -> point3

  val quatIdentity : quat
  val quatNormalize : quat -> quat
  val quatFromAxisAngle : vec3 * real -> quat
  val quatMul : quat * quat -> quat
  val quatConj : quat -> quat
  val quatRotateVec : quat * vec3 -> vec3
  val quatSlerp : quat * quat * real -> quat
  val quatToMat4 : quat -> mat4

  val identity4 : mat4
  val translate4 : real * real * real -> mat4
  val scale4 : real * real * real -> mat4
  val rotateX4 : real -> mat4
  val rotateY4 : real -> mat4
  val rotateZ4 : real -> mat4
  val mul4 : mat4 * mat4 -> mat4
  val invert4 : mat4 -> mat4 option
  val transformPoint4 : mat4 * point3 -> point3
  val transformVec4 : mat4 * vec3 -> vec3
  val transformHomogeneous4 : mat4 * point3 -> real * real * real * real

  val lookAt : {eye : point3, target : point3, up : vec3} -> mat4
  val orbitCamera : {
    target : point3,
    distance : real,
    azimuthDeg : real,
    elevationDeg : real,
    projection : projection
  } -> camera
  val viewMatrix : camera -> mat4
  val projMatrix : camera -> mat4
  val viewProjMatrix : camera -> mat4

  val projectPoint : mat4 * Geom2d.box -> point3 -> (Geom2d.point * real) option
  val unprojectRay : mat4 * Geom2d.box -> Geom2d.point -> ray3 option
  val clipSegmentFrustum : mat4 -> point3 * point3 -> (point3 * point3) option
  val clipPolygonFrustum : mat4 -> point3 list -> point3 list
  val clipTriangleFrustum : mat4 -> point3 * point3 * point3 -> (point3 * point3 * point3) list

  val planeFromTriangle : point3 * point3 * point3 -> plane3 option
  val signedPlaneDist : plane3 * point3 -> real
  val splitPolygonByPlane : plane3 * real -> point3 list -> split_result
  val splitSegmentByPlane : plane3 * real -> point3 * point3 -> {front : (point3 * point3) option, back : (point3 * point3) option}
end
```

#### 2. `lib/math`: `COMPLEX`, `SPECIAL`, `LIN_ALG`, `SPLINE`, `ODE`, `DIST`, `STATS`

```sml
(* Overflow-safe complex arithmetic, principal elementary functions, Lanczos
   complex Gamma, and Borwein complex Riemann Zeta.

   Area: Mathematics *)
signature COMPLEX =
sig
  type t = {re : real, im : real}

  val zero : t
  val one : t
  val i : t
  val rect : real * real -> t
  val polar : real * real -> t
  val fromReal : real -> t
  val isFinite : t -> bool
  val isNan : t -> bool

  val add : t * t -> t
  val sub : t * t -> t
  val mul : t * t -> t
  val div : t * t -> t
  val neg : t -> t
  val scale : real * t -> t
  val conj : t -> t
  val abs : t -> real
  val absSq : t -> real
  val arg : t -> real

  val exp : t -> t
  val ln : t -> t
  val sqrt : t -> t
  val pow : t * t -> t
  val powReal : t * real -> t
  val sin : t -> t
  val cos : t -> t
  val tan : t -> t
  val asin : t -> t
  val acos : t -> t
  val atan : t -> t
  val sinh : t -> t
  val cosh : t -> t
  val tanh : t -> t
  val gamma : t -> t
  val zeta : t -> t
end

(* Special mathematical functions: error functions, gamma/beta families,
   regularized incomplete gamma and beta, Bessel J, and sinc.

   Area: Mathematics *)
signature SPECIAL =
sig
  val erf : real -> real
  val erfc : real -> real
  val erfinv : real -> real
  val gamma : real -> real
  val lgamma : real -> real
  val digamma : real -> real
  val beta : real * real -> real
  val lbeta : real * real -> real
  val regGammaP : real * real -> real
  val regGammaQ : real * real -> real
  val regBetaI : real * real * real -> real
  val besselJ0 : real -> real
  val besselJ1 : real -> real
  val besselJn : int * real -> real
  val sinc : real -> real
end

(* Dense small-to-medium real linear algebra: LU, Cholesky, Householder QR
   least squares, 2x2 SVD, and symmetric 3x3 eigensolver.

   Area: Mathematics *)
signature LIN_ALG =
sig
  type mat

  exception SingularMatrix of string
  exception DimensionMismatch of string

  val fromRows : real vector vector -> mat
  val tabulate : int * int * (int * int -> real) -> mat
  val identity : int -> mat
  val rows : mat -> int
  val cols : mat -> int
  val sub : mat * int * int -> real
  val transpose : mat -> mat
  val matVec : mat * real vector -> real vector
  val matMul : mat * mat -> mat

  val solveLu : mat * real vector -> real vector
  val solveCholesky : mat * real vector -> real vector
  val leastSquaresQr : mat * real vector -> {
    coeffs : real vector,
    residuals : real vector,
    rss : real,
    rMatrix : mat
  }
  val svd2x2 : (real * real * real * real) -> {
    u : real * real * real * real,
    s1 : real,
    s2 : real,
    vt : real * real * real * real
  }
  val symEigen3x3 : mat -> {values : real vector, vectors : mat}
end

(* Piecewise cubic, monotone Fritsch-Carlson PCHIP, and Akima splines with
   first and second derivatives.

   Area: Mathematics *)
signature SPLINE =
sig
  type t

  datatype kind =
      NaturalCubic
    | ClampedCubic of real * real
    | NotAKnotCubic
    | MonotonePchip
    | Akima

  exception SplineError of string

  val fit : kind -> real vector * real vector -> t
  val domain : t -> real * real
  val eval : t * real -> real
  val deriv : t * real -> real
  val secondDeriv : t * real -> real
  val sample : t * int -> (real * real) vector
end

(* Adaptive initial-value ordinary differential equation solvers: FSAL
   Dormand-Prince RK45 with 4th-order dense output and stiff Rosenbrock23.

   Area: Mathematics *)
signature ODE =
sig
  datatype method = DormandPrince45 | Rosenbrock23Stiff

  datatype status =
      Completed
    | StepLimitReached
    | StepUnderflow
    | StiffOrNonFinite

  type options = {
    method : method,
    rtol : real,
    atol : real,
    minStep : real,
    maxStep : real option,
    initialStep : real option,
    maxSteps : int
  }

  type solution = {
    status : status,
    stepsTaken : int,
    ts : real vector,
    ys : real vector vector,
    eval : real -> real vector
  }

  val defaultOptions : options
  val solveIvp : options -> {
    rhs : real * real vector -> real vector,
    t0 : real,
    t1 : real,
    y0 : real vector
  } -> solution
end

(* Continuous probability distributions: density, log-density, CDF, survival,
   and high-precision quantiles.

   Area: Mathematics *)
signature DIST =
sig
  datatype t =
      Normal of {mu : real, sigma : real}
    | Uniform of {a : real, b : real}
    | StudentT of {df : real}
    | ChiSquare of {df : real}
    | FisherF of {df1 : real, df2 : real}
    | Exponential of {rate : real}
    | GammaDist of {shape : real, rate : real}
    | BetaDist of {alpha : real, beta : real}
    | LogNormal of {muLog : real, sigmaLog : real}
    | Weibull of {shape : real, scale : real}

  exception DomainError of string

  val pdf : t -> real -> real
  val logPdf : t -> real -> real
  val cdf : t -> real -> real
  val sf : t -> real -> real
  val quantile : t -> real -> real
  val mean : t -> real option
  val variance : t -> real option
end

(* R-compatible descriptive statistics, Hyndman-Fan R1..R9 quantiles, Tukey
   notched boxplots, histograms, 1D/2D KDE, ECDF with DKW bands, Q-Q plots,
   QR OLS/polynomial regression with 95% CI/PI, and Cleveland LOESS.

   Area: Mathematics *)
signature STATS =
sig
  datatype quantile_type = R1 | R2 | R3 | R4 | R5 | R6 | R7 | R8 | R9

  datatype bin_rule =
      FreedmanDiaconis
    | Scott
    | Sturges
    | Doane
    | FixedBins of int
    | ExplicitEdges of real vector

  datatype kernel =
      GaussianKernel
    | EpanechnikovKernel
    | TriangularKernel
    | CosineKernel

  datatype bw_rule =
      Silverman
    | SheatherJones
    | ScottBw
    | FixedBw of real

  type summary = {
    n : int,
    mean : real,
    variance : real,
    sd : real,
    skewness : real,
    kurtosis : real,
    min : real,
    q25 : real,
    median : real,
    q75 : real,
    max : real,
    iqr : real,
    mad : real
  }

  type boxplot_stats = {
    n : int,
    loWhisker : real,
    q25 : real,
    median : real,
    q75 : real,
    hiWhisker : real,
    notchLo : real,
    notchHi : real,
    outliers : real vector
  }

  type ols_fit = {
    intercept : real,
    slope : real,
    rSquared : real,
    adjRSquared : real,
    residualSe : real,
    df : int,
    slopeSe : real,
    slopeTStat : real,
    slopePValue : real,
    predict : real -> {
      mean : real,
      ci95Lo : real,
      ci95Hi : real,
      pi95Lo : real,
      pi95Hi : real
    }
  }

  type poly_fit = {
    degree : int,
    coeffs : real vector,
    rSquared : real,
    residualSe : real,
    predict : real -> {mean : real, ci95Lo : real, ci95Hi : real}
  }

  type loess_fit = {
    span : real,
    degree : int,
    robustIters : int,
    eval : real -> {mean : real, se : real}
  }

  exception StatsError of string

  val summarize : real vector -> summary
  val quantile : quantile_type -> real vector * real -> real
  val quantiles : quantile_type -> real vector * real vector -> real vector
  val boxplot : real vector -> boxplot_stats
  val histogram : bin_rule -> real vector -> {
    edges : real vector,
    counts : int vector,
    densities : real vector
  }
  val kde1d : {
    kernel : kernel,
    bandwidth : bw_rule,
    gridSize : int,
    range : (real * real) option
  } -> real vector -> {xs : real vector, densities : real vector, bw : real}
  val kde2d : {
    gridX : int,
    gridY : int,
    xRange : (real * real) option,
    yRange : (real * real) option
  } -> real vector * real vector -> {
    xs : real vector,
    ys : real vector,
    z : real vector,
    bwX : real,
    bwY : real
  }
  val ecdf : real vector -> {
    xs : real vector,
    ps : real vector,
    dkwBand95 : real
  }
  val qqNormal : real vector -> {
    theoretical : real vector,
    sample : real vector,
    intercept : real,
    slope : real,
    ci95Lo : real vector,
    ci95Hi : real vector
  }
  val qqDist : Dist.t -> real vector -> {
    theoretical : real vector,
    sample : real vector,
    intercept : real,
    slope : real
  }
  val ols : real vector * real vector -> ols_fit
  val polyFit : int -> real vector * real vector -> poly_fit
  val loess : {span : real, degree : int, robustIters : int} -> real vector * real vector -> loess_fit
  val corPearson : real vector * real vector -> real
  val corSpearman : real vector * real vector -> real
  val covMatrix : real vector vector -> LinAlg.mat
end
```

#### 3. `lib/font`: `FONT_BOOK`, `FONT_BIDI`, `FONT_SHAPE`, `FONT_LAYOUT`, `FONT_MATH`, `FONT_RASTER`

```sml
(* CSS Fonts Level 4 font discovery, pure-SML embedded geometric sans and math
   fallback OpenType fonts, host font directory scanner, and per-codepoint
   fallback cascade.

   Area: Graphics *)
signature FONT_BOOK =
sig
  datatype slant = Upright | Italic | Oblique

  datatype stretch =
      UltraCondensed
    | ExtraCondensed
    | Condensed
    | SemiCondensed
    | NormalStretch
    | SemiExpanded
    | Expanded
    | ExtraExpanded
    | UltraExpanded

  type query = {
    families : string list,
    weight : int,
    slant : slant,
    stretch : stretch,
    monospace : bool
  }

  type face_info = {
    family : string,
    style : string,
    weight : int,
    slant : slant,
    monospace : bool,
    opticalSizePt : real option,
    hasMathTable : bool
  }

  type typeface_pair = {
    prose : query,
    mathFamily : string,
    scaleMathToExHeight : bool
  }

  type t

  val defaultQuery : query
  val mathQuery : query
  val latinModernPair : typeface_pair
  val dejaVuPair : typeface_pair
  val default : unit -> t
  val withSystemFonts : unit -> t
  val addFont : t * OpenType.font -> t
  val addFontBytes : t * Word8Vector.vector -> t
  val addDirectory : t * string -> t
  val faces : t -> face_info list
  val resolve : t * query -> OpenType.font
  val resolveOptical : t * query * real -> OpenType.font
  val resolveForCodepoint : t * query * int -> OpenType.font
  val resolveMath : t * typeface_pair * real -> {font : OpenType.font, effectiveSizePt : real}
  val mathFont : t -> OpenType.font
end

(* Unicode UAX #9 Bidirectional Algorithm, UAX #24 Script Itemization, and
   UAX #14 Line Breaking Opportunities.

   Area: Graphics *)
signature FONT_BIDI =
sig
  datatype base_dir = DirAuto | DirLtr | DirRtl
  datatype dir = Ltr | Rtl
  datatype break_kind = BreakMandatory | BreakAllowed | BreakProhibited

  type bidi_run = {
    startByte : int,
    endByte : int,
    level : int,
    dir : dir,
    script : string
  }

  val itemize : base_dir -> string -> {baseLevel : int, runs : bidi_run list}
  val reorderLineVisual : bidi_run list -> bidi_run list
  val mirrorCodepoint : int -> int option
  val scriptOf : int -> string
  val lineBreakOpportunities : string -> (int * break_kind) vector
end

(* HarfBuzz-model OpenType GDEF, GSUB (Lookups 1..8), and GPOS (Lookups 1..9)
   shaping engine with kern fallback, Arabic joining, and tabular numerals.

   Area: Graphics *)
signature FONT_SHAPE =
sig
  type feature = {tag : string, value : int}

  type shaped_glyph = {
    font : OpenType.font,
    glyphId : int,
    codepoint : int option,
    cluster : int,
    sizePt : real,
    xAdvancePt : real,
    yAdvancePt : real,
    xOffsetPt : real,
    yOffsetPt : real
  }

  type shape_options = {
    sizePt : real,
    script : string option,
    language : string option,
    dir : FontBidi.dir,
    features : feature list,
    tabularNums : bool
  }

  type run_metrics = {
    advancePt : real,
    ascentPt : real,
    descentPt : real,
    bboxPt : Geom2d.bbox
  }

  val defaultOptions : real -> shape_options
  val shapeRun : FontBook.t * FontBook.query * shape_options * string -> shaped_glyph list
  val measureRun : shaped_glyph list -> run_metrics
  val glyphOutlinePt : shaped_glyph -> Geom2d.segment list list
end

(* LaTeX math parser and ISO/IEC 14496-22 section 6.3.6 OpenType MATH table
   plus Knuth TeXbook Appendix G formula layout engine.

   Area: Graphics *)
signature FONT_MATH =
sig
  datatype math_style = DisplayStyle | TextStyle | ScriptStyle | ScriptScriptStyle

  datatype math_font_style =
      MathDefault
    | MathRoman
    | MathBold
    | MathItalic
    | MathSans
    | MathMono
    | MathCal
    | MathBlackboard

  datatype math_ast =
      MOrd of string
    | MOp of {text : string, limits : bool option}
    | MBin of string
    | MRel of string
    | MOpen of string
    | MClose of string
    | MPunct of string
    | MFrac of {num : math_ast, den : math_ast, barThickness : real option}
    | MSqrt of {index : math_ast option, radicand : math_ast}
    | MScript of {base : math_ast, sub : math_ast option, sup : math_ast option}
    | MAccent of {accent : string, wide : bool, body : math_ast}
    | MDelim of {left : string, right : string, body : math_ast}
    | MMatrix of {left : string, right : string, rows : math_ast list list}
    | MText of string
    | MStyled of math_font_style * math_ast
    | MSpace of real
    | MRow of math_ast list

  datatype math_prim =
      MathGlyph of {
        font : OpenType.font,
        glyphId : int,
        codepoint : int option,
        sizePt : real,
        xPt : real,
        yPt : real
      }
    | MathRule of {xPt : real, yPt : real, widthPt : real, heightPt : real}

  type math_box = {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    italicCorrPt : real,
    prims : math_prim list
  }

  exception MathParseError of {offset : int, message : string}

  val parseLatex : string -> math_ast
  val layoutAst : FontBook.t * {
    typeface : FontBook.typeface_pair,
    sizePt : real,
    style : math_style
  } -> math_ast -> math_box
  val typeset : FontBook.t * {
    typeface : FontBook.typeface_pair,
    sizePt : real,
    style : math_style
  } -> string -> math_box
  val toOutlinesPt : math_box -> Geom2d.segment list list
end

(* Multi-line bidirectional paragraph layout with greedy and Knuth-Plass (1981)
   optimal line breaking and mixed prose / inline LaTeX math spans.

   Area: Graphics *)
signature FONT_LAYOUT =
sig
  datatype wrap_mode = NoWrap | GreedyWrap | KnuthPlassOptimal
  datatype align = AlignLeft | AlignCenter | AlignRight | AlignJustify

  datatype inline =
      TextSpan of {
        text : string,
        query : FontBook.query,
        sizePt : real,
        features : FontShape.feature list
      }
    | InlineMath of {latex : string, sizePt : real, style : FontMath.math_style}

  type positioned_glyph = {
    font : OpenType.font,
    glyphId : int,
    codepoint : int option,
    sizePt : real,
    xPt : real,
    yPt : real,
    cluster : int
  }

  type rule_box = {xPt : real, yPt : real, widthPt : real, heightPt : real}

  type line = {
    glyphs : positioned_glyph list,
    rules : rule_box list,
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    baselineYPt : real
  }

  type paragraph = {
    lines : line list,
    widthPt : real,
    heightPt : real,
    firstBaselineYPt : real
  }

  type paragraph_options = {
    book : FontBook.t,
    typeface : FontBook.typeface_pair,
    sizePt : real,
    maxWidthPt : real option,
    lineHeightFactor : real,
    baseDir : FontBidi.base_dir,
    wrap : wrap_mode,
    align : align,
    tabularNums : bool
  }

  val layoutParagraph : paragraph_options -> string -> paragraph
  val layoutMixedMath : paragraph_options -> string -> paragraph
  val layoutRich : {
    book : FontBook.t,
    maxWidthPt : real option,
    lineHeightFactor : real,
    baseDir : FontBidi.base_dir,
    wrap : wrap_mode,
    align : align
  } -> inline list -> paragraph
end

(* FreeType-style stem and blue-zone auto-hinter, exact analytical
   signed-trapezoid glyph rasterizer (linear-light GrayscaleAA, 5-tap FIR
   SubpixelLcdRgb, and Sdf), and bounded LRU glyph cache.

   Area: Graphics *)
signature FONT_RASTER =
sig
  datatype hint_mode = HintNone | HintAutoGrid

  datatype mask_kind =
      GrayscaleAA
    | SubpixelLcdRgb
    | Sdf of {spreadPx : real}

  type glyph_bitmap = {
    leftPx : int,
    topPx : int,
    width : int,
    height : int,
    stride : int,
    kind : mask_kind,
    data : Word8Vector.vector
  }

  type cache

  val createCache : {maxEntries : int, maxBytes : int} -> cache
  val cacheStats : cache -> {entries : int, bytes : int, hits : int, misses : int}
  val rasterizeGlyph : cache -> {
    font : OpenType.font,
    glyphId : int,
    sizePx : real,
    subpixelX : real,
    subpixelY : real,
    hint : hint_mode,
    kind : mask_kind
  } -> glyph_bitmap
  val compositeParagraph : cache -> {
    dst : Image.t,
    xPx : real,
    yPx : real,
    color : Color.t,
    dpi : real,
    hint : hint_mode,
    lcd : bool
  } -> FontLayout.paragraph -> Image.t
  val compositeMathBox : cache -> {
    dst : Image.t,
    xPx : real,
    yPx : real,
    color : Color.t,
    dpi : real
  } -> FontMath.math_box -> Image.t
end
```

#### 4. `lib/draw`: `DRAW_PATH`, `DRAW`, `DRAW_RASTER`, `DRAW3D`

```sml
(* 2D vector path builder, arclength dasher, and Kurbo / Tiller-Hanson
   parallel Bezier stroke-to-fill expansion over Geom2d contours.

   Area: Graphics *)
signature DRAW_PATH =
sig
  datatype line_cap = CapButt | CapRound | CapSquare
  datatype line_join = JoinMiter of real | JoinRound | JoinBevel

  type stroke_style = {
    widthPt : real,
    cap : line_cap,
    join : line_join,
    dash : real list,
    dashOffset : real
  }

  type builder

  val defaultStroke : stroke_style
  val empty : builder
  val moveTo : Geom2d.point -> builder -> builder
  val lineTo : Geom2d.point -> builder -> builder
  val quadTo : Geom2d.point * Geom2d.point -> builder -> builder
  val cubicTo : Geom2d.point * Geom2d.point * Geom2d.point -> builder -> builder
  val closePath : builder -> builder
  val build : builder -> Geom2d.segment list list

  val rect : Geom2d.box -> Geom2d.segment list list
  val roundedRect : Geom2d.box * real * real -> Geom2d.segment list list
  val circle : Geom2d.point * real -> Geom2d.segment list list
  val ellipse : Geom2d.point * real * real -> Geom2d.segment list list
  val polyline : Geom2d.point vector -> Geom2d.segment list list
  val polygon : Geom2d.point vector -> Geom2d.segment list list
  val catmullRom : Geom2d.point vector * bool -> Geom2d.segment list list

  val dashContours : real list * real -> Geom2d.segment list list -> Geom2d.segment list list
  val strokeToFill : stroke_style -> Geom2d.segment list list -> Geom2d.segment list list
end

(* Immutable algebraic 2D scalable vector scene DAG with paint shaders,
   Porter-Duff / W3C SVG blend modes, clipping, masking, and rich text/math.

   Area: Graphics *)
signature DRAW =
sig
  datatype fill_rule = NonZero | EvenOdd

  datatype blend_mode =
      SrcOver
    | Multiply
    | Screen
    | Overlay
    | Darken
    | Lighten

  type gradient_stop = {offset : real, color : Color.t}

  datatype paint =
      Solid of Color.t
    | LinearGradient of {
        p0 : Geom2d.point,
        p1 : Geom2d.point,
        space : ColorPalette.interp_space,
        stops : gradient_stop list
      }
    | RadialGradient of {
        center : Geom2d.point,
        focal : Geom2d.point,
        radius : real,
        space : ColorPalette.interp_space,
        stops : gradient_stop list
      }
    | ImagePattern of {
        image : Image.t,
        transform : Geom2d.matrix,
        bilinear : bool
      }

  datatype mask_mode = MaskAlpha | MaskLuminance

  datatype node =
      Empty
    | Fill of {
        contours : Geom2d.segment list list,
        rule : fill_rule,
        paint : paint
      }
    | Stroke of {
        contours : Geom2d.segment list list,
        style : DrawPath.stroke_style,
        paint : paint
      }
    | FillAndStroke of {
        contours : Geom2d.segment list list,
        rule : fill_rule,
        fill : paint,
        style : DrawPath.stroke_style,
        stroke : paint
      }
    | GlyphRun of {
        origin : Geom2d.point,
        glyphs : FontShape.shaped_glyph list,
        paint : paint
      }
    | Paragraph of {
        origin : Geom2d.point,
        paragraph : FontLayout.paragraph,
        paint : paint
      }
    | Math of {
        origin : Geom2d.point,
        mathBox : FontMath.math_box,
        paint : paint
      }
    | Raster of {
        image : Image.t,
        dest : Geom2d.box,
        bilinear : bool
      }
    | Tagged of {id : int, role : string, child : node}
    | Group of node list
    | Transform of Geom2d.matrix * node
    | Clip of {contours : Geom2d.segment list list, rule : fill_rule, child : node}
    | Mask of {mode : mask_mode, mask : node, child : node}
    | Opacity of real * node
    | Blend of blend_mode * node

  type scene = {
    widthPt : real,
    heightPt : real,
    background : Color.t option,
    root : node
  }

  val bounds : node -> Geom2d.bbox
  val hitTest : scene * Geom2d.point * real -> int list
  val flattenStrokes : scene -> scene
  val translate : real * real -> node -> node
  val scale : real * real -> node -> node
  val rotateDeg : real -> node -> node
end

(* Pure-SML 2D analytical area-coverage scanline software rasterizer to
   lib/image with linear-sRGB blending, Oklab/LinearRGB gradients, dirty-rect
   clipping, persistent glyph caching, and bounds.

   Area: Graphics *)
signature DRAW_RASTER =
sig
  type limits = {
    maxWidthPx : int,
    maxHeightPx : int,
    maxPixels : int,
    maxDepth : int
  }

  type rect_px = {x : int, y : int, width : int, height : int}

  type options = {
    dpi : real,
    tolerancePx : real,
    hintText : FontRaster.hint_mode,
    lcdText : bool,
    clipRectPx : rect_px option,
    limits : limits
  }

  exception RasterLimitError of string

  val defaultLimits : limits
  val defaultOptions : options
  val rasterize : FontBook.t * options -> Draw.scene -> Image.t
  val rasterizeWithCache : FontRaster.cache * FontBook.t * options -> Draw.scene -> Image.t
end

(* Native 3D vector scene DAG with 6-plane frustum clipping, normal lighting,
   BSP exact vector 3D-to-2D projection, and float32 Z-buffer rasterization.

   Area: Graphics *)
signature DRAW3D =
sig
  datatype shading =
      Unlit
    | FlatDirectional
    | HemisphereSmooth
    | ShadedWireframe of {wireColor : Color.t, wireWidthPt : real}

  datatype hsr_mode =
      BspExactVector of {maxBspFragments : int}
    | DepthSortPainter

  datatype node3d =
      Empty3d
    | Polyline3d of {
        points : Geom3d.point3 vector,
        color : Color.t,
        widthPt : real,
        dash : real list
      }
    | ColoredPolyline3d of {
        points : (Geom3d.point3 * Color.t) vector,
        widthPt : real
      }
    | Polygon3d of {
        vertices : Geom3d.point3 vector,
        fill : Color.t,
        stroke : (Color.t * real) option,
        shading : shading,
        opacity : real
      }
    | Mesh3d of {
        vertices : Geom3d.point3 vector,
        normals : Geom3d.vec3 vector option,
        colors : Color.t vector,
        triangles : (int * int * int) vector,
        shading : shading,
        opacity : real
      }
    | Points3d of {
        points : (Geom3d.point3 * Color.t * real) vector
      }
    | Arrows3d of {
        arrows : {origin : Geom3d.point3, dir : Geom3d.vec3, color : Color.t} vector,
        widthPt : real,
        headSizePt : real
      }
    | Billboard3d of {
        anchor : Geom3d.point3,
        offsetPt : Geom2d.vec,
        node : Draw.node
      }
    | Tagged3d of {id : int, role : string, child : node3d}
    | Group3d of node3d list
    | Transform3d of Geom3d.mat4 * node3d

  type scene3d = {
    widthPt : real,
    heightPt : real,
    background : Color.t option,
    camera : Geom3d.camera,
    lightDir : Geom3d.vec3,
    ambient : real,
    root : node3d
  }

  val defaultHsr : hsr_mode
  val projectTo2d : hsr_mode -> scene3d -> Draw.scene
  val rasterizeZBuffer : FontBook.t * {dpi : real, supersample : int} -> scene3d -> Image.t
end
```

#### 5. Demand-Loaded Vector Format Bridges: `SVG_DRAW` (`lib/svg`) and `PDF_DRAW` (`lib/pdf`)

```sml
(* Demand-loaded bidirectional SVG 1.1/2 <-> Draw.scene bridge and pure-SML
   SVG software rasterizer inside lib/svg (lib/svg -> lib/draw -> lib/image).

   Area: Graphics *)
signature SVG_DRAW =
sig
  type import_limits = {maxUseDepth : int, maxNodes : int}

  val defaultImportLimits : import_limits
  val toDraw : FontBook.t -> Svg.document -> Draw.scene
  val toDrawWithLimits : FontBook.t * import_limits -> Svg.document -> Draw.scene
  val fromDraw : Draw.scene -> Svg.document
  val rasterize : FontBook.t * DrawRaster.options -> Svg.document -> Image.t
end

(* Demand-loaded one-way vector Draw.scene -> PDF 2.0 exporter inside lib/pdf
   with subsetted OpenType Unicode font embedding and vector shading
   (lib/pdf -> lib/draw; future PDF rendering adds toDraw / rasterizePage).

   Area: Graphics *)
signature PDF_DRAW =
sig
  type options = {
    version : Pdf.version,
    title : string option,
    author : string option,
    embedOutlineFallback : bool
  }

  val defaultOptions : options
  val fromDraw : FontBook.t * options -> Draw.scene -> Pdf.document
  val fromDrawBytes : FontBook.t * options -> Draw.scene -> Word8Vector.vector
end
```

#### 6. `lib/plot`: `PLOT_SCALE`, `PLOT_THEME`, `PLOT`, `PLOT_STAT`

```sml
(* Continuous, logarithmic, symlog, categorical, and perceptual colormap scales
   with Talbot-Lin-Hanrahan (2010) Extended Wilkinson tick placement.

   Area: Graphics *)
signature PLOT_SCALE =
sig
  datatype continuous =
      Linear
    | Log10
    | LogBase of real
    | Symlog of {linThresh : real}
    | Sqrt
    | Reverse of continuous

  datatype color_scale =
      Sequential of (real * Color.t) list
    | Diverging of {cmap : (real * Color.t) list, pivot : real}
    | Categorical of Color.t vector

  type tick = {
    value : real,
    label : string,
    major : bool
  }

  val forward : continuous -> real -> real
  val inverse : continuous -> real -> real
  val ticks : {
    scale : continuous,
    minVal : real,
    maxVal : real,
    targetCount : int,
    availablePt : real,
    labelSizePt : real
  } -> tick list
  val sampleColor : color_scale * (real * real) -> real -> Color.t
end

(* Publication and scientific plot visual themes controlling typography,
   colorblind-safe series cycles, spines, gridlines, and layout margins.

   Area: Graphics *)
signature PLOT_THEME =
sig
  type t = {
    name : string,
    widthPt : real,
    heightPt : real,
    background : Color.t,
    panelBackground : Color.t,
    foreground : Color.t,
    gridColor : Color.t,
    minorGridColor : Color.t option,
    showMajorGrid : bool,
    showMinorGrid : bool,
    showTopRightSpines : bool,
    typeface : FontBook.typeface_pair,
    titleSizePt : real,
    axisLabelSizePt : real,
    tickLabelSizePt : real,
    legendSizePt : real,
    lineWidthPt : real,
    palette : Color.t vector,
    colormap : (real * Color.t) list
  }

  val publication : t
  val classic : t
  val minimal : t
  val ggplotGray : t
  val dark : t
  val tufte : t
end

(* State-of-the-art functional mathematical and statistical 2D/3D plotting
   library with delayed adaptive SML closure sampling, pole splitting,
   Marching Squares contours, Jobard-Lefer streamlines, ODE phase portraits,
   Oklch complex domain coloring, R statistical layers, multi-panel grids,
   and pure native Draw.scene / Image.t output.

   Area: Graphics *)
signature PLOT =
sig
  type layer2d
  type layer3d
  type plot2d
  type plot3d
  type figure

  datatype marker =
      MarkerCircle
    | MarkerSquare
    | MarkerTriangle
    | MarkerDiamond
    | MarkerPlus
    | MarkerCross
    | MarkerNone

  datatype legend_pos =
      LegendAuto
    | LegendTopRight
    | LegendTopLeft
    | LegendBottomRight
    | LegendBottomLeft
    | LegendOutsideRight
    | LegendNone

  (* ---- 2D Mathematical Function Layers (delayed adaptive sampling) ---- *)
  val fun2d : (real -> real) -> layer2d
  val fun2dRange : (real * real) * (real -> real) -> layer2d
  val funBand2d : (real * real) * (real -> real) * (real -> real) -> layer2d
  val parametric2d : (real * real) * (real -> real * real) -> layer2d
  val polar2d : (real * real) * (real -> real) -> layer2d
  val implicit2d : {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> real) -> layer2d
  val inequality2d : {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> bool) -> layer2d
  val contour2d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int,
    levels : int,
    filled : bool,
    showLabels : bool
  } * (real * real -> real) -> layer2d
  val quiver2d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int
  } * (real * real -> real * real) -> layer2d
  val stream2d : {
    xRange : real * real,
    yRange : real * real,
    density : real
  } * (real * real -> real * real) -> layer2d
  val odeDirectionField2d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int
  } * (real * real -> real) -> layer2d
  val odePhase2d : {
    xRange : real * real,
    yRange : real * real,
    initials : (real * real) list,
    tSpan : real * real,
    odeOptions : Ode.options
  } * (real * real -> real * real) -> layer2d
  val complexDomain : {
    reRange : real * real,
    imRange : real * real,
    grid : int * int,
    phaseContours : bool,
    modContours : bool
  } * (Complex.t -> Complex.t) -> layer2d

  (* ---- 3D Mathematical Function Layers ---- *)
  val curve3d : (real * real) * (real -> Geom3d.point3) -> layer3d
  val surface3d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int,
    wireframe : bool,
    floorContours : bool
  } * (real * real -> real) -> layer3d
  val parametricSurface3d : {
    uRange : real * real,
    vRange : real * real,
    grid : int * int,
    wireframe : bool
  } * (real * real -> Geom3d.point3) -> layer3d
  val complexSurface3d : {
    reRange : real * real,
    imRange : real * real,
    grid : int * int,
    maxModulus : real
  } * (Complex.t -> Complex.t) -> layer3d
  val scatter3d : Geom3d.point3 vector -> layer3d
  val quiver3d : {
    box : Geom3d.box3,
    grid : int * int * int
  } * (Geom3d.point3 -> Geom3d.vec3) -> layer3d
  val odeTrajectory3d : {
    initials : Geom3d.point3 list,
    tSpan : real * real,
    odeOptions : Ode.options
  } * (real * Geom3d.point3 -> Geom3d.vec3) -> layer3d

  (* ---- R / ggplot2 Statistical Layers ---- *)
  val scatter : (real * real) vector -> layer2d
  val bubble : (real * real * real) vector -> layer2d
  val line : (real * real) vector -> layer2d
  val step : (real * real) vector -> layer2d
  val ribbon : {x : real, yLo : real, yHi : real} vector -> layer2d
  val errorBars : {x : real, y : real, yLo : real, yHi : real} vector -> layer2d
  val hline : real -> layer2d
  val vline : real -> layer2d
  val abline : {intercept : real, slope : real} -> layer2d
  val textAnnot : {x : real, y : real, text : string} -> layer2d

  val histogram : {bins : Stats.bin_rule, density : bool} -> real vector -> layer2d
  val freqPoly : {bins : Stats.bin_rule, density : bool} -> real vector -> layer2d
  val kde : {bandwidth : Stats.bw_rule, filled : bool} -> real vector -> layer2d
  val kde2dContour : {grid : int * int, levels : int, filled : bool} -> real vector * real vector -> layer2d
  val hexbin : {bins : int} -> (real * real) vector -> layer2d
  val boxplot : {notched : bool} -> (string * real vector) list -> layer2d
  val violin : {showBoxplot : bool} -> (string * real vector) list -> layer2d
  val ridgeline : {overlap : real} -> (string * real vector) list -> layer2d
  val stripJitter : {seed : int} -> (string * real vector) list -> layer2d
  val bar : (string * real) list -> layer2d
  val groupedBar : (string * (string * real) list) list -> layer2d
  val stackedBar : (string * (string * real) list) list -> layer2d
  val ecdf : {showConfidence95 : bool} -> real vector -> layer2d
  val qqNorm : {showEnvelope95 : bool} -> real vector -> layer2d
  val qqDist : Dist.t -> real vector -> layer2d
  val smoothOls : {showCi95 : bool} -> (real * real) vector -> layer2d
  val smoothPoly : {degree : int, showCi95 : bool} -> (real * real) vector -> layer2d
  val smoothLoess : {span : real, degree : int, showCi95 : bool} -> (real * real) vector -> layer2d
  val heatmap : {xLabels : string vector, yLabels : string vector, annotate : bool} -> real vector vector -> layer2d
  val corrMatrix : {names : string vector, annotate : bool} -> real vector vector -> layer2d

  (* ---- Composable Layer Modifiers ---- *)
  val withLabel : string -> layer2d -> layer2d
  val withColor : Color.t -> layer2d -> layer2d
  val withFillColor : Color.t -> layer2d -> layer2d
  val withLineWidth : real -> layer2d -> layer2d
  val withDash : real list -> layer2d -> layer2d
  val withOpacity : real -> layer2d -> layer2d
  val withMarker : marker * real -> layer2d -> layer2d
  val withColormap : (real * Color.t) list -> layer2d -> layer2d

  val withLabel3d : string -> layer3d -> layer3d
  val withColor3d : Color.t -> layer3d -> layer3d
  val withColormap3d : (real * Color.t) list -> layer3d -> layer3d
  val withOpacity3d : real -> layer3d -> layer3d

  (* ---- Plot Builders & Multi-Panel Composition ---- *)
  val plot2d : layer2d list -> plot2d
  val plot3d : layer3d list -> plot3d

  val withTitle : string -> plot2d -> plot2d
  val withSubtitle : string -> plot2d -> plot2d
  val withXLabel : string -> plot2d -> plot2d
  val withYLabel : string -> plot2d -> plot2d
  val withXLim : real * real -> plot2d -> plot2d
  val withYLim : real * real -> plot2d -> plot2d
  val withXScale : PlotScale.continuous -> plot2d -> plot2d
  val withYScale : PlotScale.continuous -> plot2d -> plot2d
  val withAspectEqual : bool -> plot2d -> plot2d
  val withLegend : legend_pos -> plot2d -> plot2d
  val withTheme : PlotTheme.t -> plot2d -> plot2d
  val withSizePt : real * real -> plot2d -> plot2d

  val withTitle3d : string -> plot3d -> plot3d
  val withAxisLabels3d : string * string * string -> plot3d -> plot3d
  val withCamera3d : {azimuthDeg : real, elevationDeg : real, distance : real} -> plot3d -> plot3d
  val withHsr3d : Draw3d.hsr_mode -> plot3d -> plot3d
  val withTheme3d : PlotTheme.t -> plot3d -> plot3d
  val withSizePt3d : real * real -> plot3d -> plot3d

  val single : plot2d -> figure
  val single3d : plot3d -> figure
  val grid : {rows : int, cols : int, gapPt : real} -> figure list -> figure
  val row : real -> figure list -> figure
  val col : real -> figure list -> figure
  val pairs : {names : string vector, theme : PlotTheme.t} -> real vector vector -> figure
  val jointPlot : {title : string option, xLabel : string, yLabel : string, theme : PlotTheme.t} -> (real * real) vector -> figure

  (* ---- Compiled Interactive ViewModel & Pure Native Output ---- *)
  type panel2d_view = {
    panelId : int,
    screenRectPt : Geom2d.box,
    xScale : PlotScale.continuous,
    yScale : PlotScale.continuous,
    xLim : real * real,
    yLim : real * real,
    dataToScreen : real * real -> Geom2d.point,
    screenToData : Geom2d.point -> (real * real) option
  }

  type panel3d_view = {
    panelId : int,
    screenRectPt : Geom2d.box,
    camera : Geom3d.camera,
    dataBox : Geom3d.box3
  }

  datatype hit_target =
      HitPoint2d of {panelId : int, series : string, index : int, x : real, y : real}
    | HitCurve2d of {panelId : int, series : string}
    | HitBar of {panelId : int, series : string, category : string, value : real}
    | HitBoxplot of {panelId : int, category : string, stats : Stats.boxplot_stats}
    | HitLegendItem of {panelId : int, series : string}
    | HitPoint3d of {panelId : int, series : string, index : int, point : Geom3d.point3}
    | HitSurface3d of {panelId : int, series : string}

  type compiled_figure = {
    scene : Draw.scene,
    panels2d : panel2d_view vector,
    panels3d : panel3d_view vector,
    hits : (int * hit_target) vector
  }

  val compile : FontBook.t -> figure -> compiled_figure
  val hitTestFigure : compiled_figure * Geom2d.point * real -> hit_target list
  val toDraw : FontBook.t -> figure -> Draw.scene
  val toImage : FontBook.t * {dpi : real} -> figure -> Image.t
end

(* Polymorphic typed-record Grammar-of-Graphics aesthetics and small-multiple
   faceting over arbitrary SML row datasets with zero stringly-typed column
   lookups.

   Area: Graphics *)
signature PLOT_STAT =
sig
  type 'row dataset = 'row vector

  val scatterBy : {
    x : 'row -> real,
    y : 'row -> real,
    colorBy : ('row -> string) option,
    sizeBy : ('row -> real) option
  } -> 'row dataset -> Plot.layer2d list

  val lineBy : {
    x : 'row -> real,
    y : 'row -> real,
    groupBy : ('row -> string) option
  } -> 'row dataset -> Plot.layer2d list

  val histogramBy : {
    x : 'row -> real,
    groupBy : ('row -> string) option,
    bins : Stats.bin_rule,
    density : bool
  } -> 'row dataset -> Plot.layer2d list

  val kdeBy : {
    x : 'row -> real,
    groupBy : ('row -> string) option,
    bandwidth : Stats.bw_rule,
    filled : bool
  } -> 'row dataset -> Plot.layer2d list

  val boxplotBy : {
    group : 'row -> string,
    y : 'row -> real,
    notched : bool
  } -> 'row dataset -> Plot.layer2d

  val violinBy : {
    group : 'row -> string,
    y : 'row -> real,
    showBoxplot : bool
  } -> 'row dataset -> Plot.layer2d

  val ridgelineBy : {
    group : 'row -> string,
    x : 'row -> real,
    overlap : real
  } -> 'row dataset -> Plot.layer2d

  val smoothOlsBy : {
    x : 'row -> real,
    y : 'row -> real,
    groupBy : ('row -> string) option,
    showCi95 : bool
  } -> 'row dataset -> Plot.layer2d list

  val smoothLoessBy : {
    x : 'row -> real,
    y : 'row -> real,
    groupBy : ('row -> string) option,
    span : real,
    showCi95 : bool
  } -> 'row dataset -> Plot.layer2d list

  val facetWrap : {
    by : 'row -> string,
    cols : int,
    freeScales : bool
  } -> (string * 'row dataset -> Plot.plot2d) -> 'row dataset -> Plot.figure

  val facetGrid : {
    rowBy : 'row -> string,
    colBy : 'row -> string,
    freeScales : bool
  } -> (string * string * 'row dataset -> Plot.plot2d) -> 'row dataset -> Plot.figure
end
```

## Decisions

All eleven architectural decisions (`D1`–`D11`) were approved by the owner on
2026-12-08.

| Decision | Recommended | Chosen |
|---|---|---|
| D1. Five-library acyclic split | A: Extract reusable `lib/geom3d` and `lib/math` alongside `lib/font`, `lib/draw`, and `lib/plot` (3-way day-one parallelism; untouched `lib/unicode`, `*.plan`, `libhosts.sml`) | **A (decided 2026-12-08)** |
| D2. Pure native `lib/draw` & `lib/plot`; external codecs depend on `lib/draw` | A1: Keep both `lib/draw` and `lib/plot` 100% pure native (zero `xml`/`css`/`svg`/`pdf`/`png`/`jpeg`/`tiff`, mirroring `lib/image`); place demand-loaded bidirectional `SvgDraw` (`toDraw`, `fromDraw`, `rasterize`) inside `lib/svg` | **A1 (decided 2026-12-08)** |
| D3. `lib/font` pure-SML & seamless LaTeX text/math unity | A: Pure-SML stack with matched prose+math superfamilies (`latinModernPair` 72-font optical sizes + `latinmodern-math.otf`, `dejaVuPair`, unified embedded fallback, `ScaleMatchExHeight`), single shared `y = 0` baseline & unified `FontRaster` linear-sRGB subpixel pipeline, `GSUB` `ssty`/`dtls`, TeX 8-state cramped lattice & $8 \times 8$ mu-spacing with unary `+/-` demotion, `\text{...}` via `FontShape`, and FreeType-style auto-hinter + `GrayscaleAA`/`SubpixelLcdRgb`/`Sdf` (omitting legacy 1991 TrueType bytecode VM) | **A (decided 2026-12-08)** |
| D4. `lib/draw` 2D/3D vector & raster | A: Algebraic 2D scene DAG + `Kurbo` Bezier stroke expansion + analytical winding rasterizer; 6-plane homogeneous frustum clipping + both `BspExactVector` (overlap-free SVG/PDF 3D vector occlusion) and float32 `rasterizeZBuffer` | **A (decided 2026-12-08)** |
| D5. Vector `PdfDraw` export in `lib/pdf` | A1: Add demand-loaded one-way `PdfDraw.fromDraw` (`%PDF-2.0` with subsetted OpenType Unicode fonts & `/Shading`) inside `lib/pdf` (`lib/pdf -> lib/draw`), leaving general *PDF -> Draw* (`toDraw`/`rasterizePage`) and `lib/adobe`/`lib/autodesk` for future roadmaps | **A1 (decided 2026-12-08)** |
| D6. 12 SOTA plotting systems synthesis | A: Combine Racket `plot`/Mathematica delayed adaptive closures + pole splitting, asymptotic-decider Marching Squares, Jobard-Lefer streamlines, `RK45`/`Rosenbrock23` ODE phase portraits, `Oklch` complex domain coloring, R/`ggplot2` statistical layers, Talbot-Lin-Hanrahan ticks, and Makie-style `Plot.grid` | **A (decided 2026-12-08)** |
| D7. Idiomatic SML '97 API | A: Two-tier functional API: delayed SML closure layers (`Plot`) + polymorphic `'row` record projections & `facetWrap`/`facetGrid` (`PlotStat`) emitting native `Draw.scene`/`Image.t` with zero stringly-typed column names, global state, or external format coupling | **A (decided 2026-12-08)** |
| D8. Security & numerical stability bounds | A: Pre-allocation & iteration caps on adaptive depth (`<= 12`), ODE steps (`<= 100,000`), grids (`<= 512x512`), BSP splits, `GSUB`/`GPOS` recursion (`<= 64`), LaTeX depth (`<= 64`), SVG `<use>` depth (`<= 32`), and raster pixels, proven under 16 MiB `--heap-limit` | **A (decided 2026-12-08)** |
| D9. Rune-only target & 6 standalone examples | A: **Rune-only** libraries & 6 `gate = RuneOnly` examples in `ExampleProjects` (`bin/rune` + `bin/runevm` only; no MLton, SML/NJ, Poly/ML, or MLKit; excluded from `test-lib-hosts` & `check-cross` like `lib/language/haskell` `D42`); pure 7-bit ASCII, direct `:>` sealing, `Area: Graphics` / `Area: Mathematics` on signatures only | **A (decided 2026-12-08)** |
| D10. 4-tier verification | A: Unit + QuickCheck + live differential suites (`FriBidi`, `HarfBuzz 8.3`, `Pango 1.0`, `LuaLaTeX`, `FreeType 2.13`, `Cairo`, `librsvg-2`, `MuPDF`, `Ghostscript 10.02`, `NumPy 1.26`, `SciPy 1.11`, `Matplotlib 3.6`) + `bin/rune-external {fontconf,drawconf,plotconf}` (0 extra system packages required) | **A (decided 2026-12-08)** |
| D11. Interactive & animation readiness | A: Defer GUI event loops, animations, and live user interaction to a future roadmap, while baking in zero-regret hooks now: `Draw.Tagged`/`Draw3d.Tagged3d` + `Draw.hitTest`, `DrawRaster` `clipRectPx` + `rasterizeWithCache`, `Geom3d.unprojectRay` + `quatSlerp`, and `Plot.compile` (`compiled_figure` `screenToData`/`dataToScreen` + `hitTestFigure`) | **A (decided 2026-12-08)** |

## Testing and verification

### Tier 1 — In-tree unit suites (`tests/lib/{geom3d,math,font,draw,plot}/*.sml`)

Always run inside sandboxed `make test-lib` and `make check`:

- `tests/lib/geom3d/{vec_mat,quat_camera,frustum_plane,props}.sml`:
  orthonormality of `lookAt` and `quatToMat4`, SLERP shortest-arc & poles,
  `mul4`/`invert4`, near-plane crossing triangles ($w_c \le 0$ clipped cleanly),
  all 6 frustum faces, and `splitPolygonByPlane` / `splitSegmentByPlane` area
  & vertex-order preservation.
- `tests/lib/math/{complex_special,linalg_spline,ode,dist_stats,nist_strd,props}.sml`:
  overflow-safe complex division ($10^{200}$), Lanczos $\Gamma(z)$ reflection
  identity, Borwein $\zeta(2) = \pi^2/6$ & $\zeta(-1) = -1/12$, `erf`/`regGammaP`/
  `regBetaI` tables, Householder QR on ill-conditioned **NIST StRD** datasets
  (`Norris`, `Pontius`, `Filip`), monotone PCHIP zero-overshoot, `RK45` on
  harmonic oscillator & Lorenz attractor, `Rosenbrock23Stiff` on Van der Pol
  ($\mu = 1000$) and Robertson stiff kinetics, blowup `y' = y^2` graceful
  termination, all 9 Hyndman-Fan `R1..R9` quantiles, Tukey notches, `kde1d`/
  `kde2d`, ECDF + DKW band, Q-Q normal envelope, OLS 95% CI/PI, and Cleveland
  `LOESS` robust outlier rejection.
- `tests/lib/font/{book_builtin,bidi_linebreak,shape_gpos,layout_kp,math_latex,raster_hint,security,props}.sml`:
  offline unified text + math embedded OpenType fallback verification,
  `latinModernPair` optical-size selection (`5..17 pt`) & `ScaleMatchExHeight`,
  UAX #9 mixed Latin/Arabic/Hebrew BiDi & paired-bracket mirroring, UAX #14
  breaks, `GSUB` `1..8` & `GPOS` `1..9` ligatures/kerning/marks/Arabic joining/
  `tnum`/`ssty`/`dtls`, Knuth-Plass balanced wrapping vs. greedy, LaTeX parser
  & OpenType `MATH` layout (fractions, nested `\sqrt[3]{...}`,
  `\sum_{k=1}^{\infty}`, `\left(\frac{a}{b}\right)`, `pmatrix`, accents,
  cramped shifts, unary `$-x$` vs. binary `$a - b$` & `$2^{n-1}$` spacing,
  `\text{...}` via `FontShape`, single-baseline mixed `` `$...$` `` prose with
  $< 0.01\text{ pt}$ baseline error), `HintAutoGrid` vs. `HintNone`,
  linear-light `GrayscaleAA`, 5-tap `SubpixelLcdRgb`, `Sdf`, LRU cache
  eviction, and `GSUB`/LaTeX recursion-bomb rejection.
- `tests/lib/draw/{path_kurbo,scene_raster,draw3d_bsp_zbuf,security,props}.sml`, `tests/lib/svg/svg_draw.sml`, and `tests/lib/pdf/pdf_draw.sml`:
  Kurbo parallel Bezier offset error ($< 0.05\text{ pt}$), cusp subdivision,
  all caps/joins/dashes, `Draw.Tagged` & `Draw.hitTest` picking under
  transforms & clips, `NonZero` vs. `EvenOdd` star/donut winding, all 6 blend
  modes in premultiplied linear sRGB, `InterpOklab` vs. `InterpLinearRgb`
  gradients, nested `Clip` & `Mask`, `DrawRaster` `clipRectPx` sub-rect parity
  with full-frame rasterization & `rasterizeWithCache`, `Draw3d` near-plane
  clipping, `Tagged3d` propagation & intersecting triangles resolved cleanly by
  `BspExactVector` and `rasterizeZBuffer`, bidirectional `SvgDraw` round-trip
  & `SvgDraw.rasterize`, `PdfDraw.fromDraw` `%PDF-2.0` output passing
  `PdfValidate`, and SVG `<use>` cycle / pixel-limit bomb caps.
- `tests/lib/plot/{scales_ticks,samplers_math,contours_stream_ode,plot3d,stats_plots,plot_stat_facets,security,props}.sml`:
  Talbot-Lin-Hanrahan nice ticks across `Linear`/`Log10`/`Symlog`/`Sqrt`,
  jittered adaptive sampler non-aliasing on $\sin(64\pi x)$, automatic pole &
  jump splitting on $\tan x$, $1/x$, $\sin(1/x)$, and $\lfloor x \rfloor$
  (asserting 0 false vertical asymptote strokes!), asymptotic-decider Marching
  Squares saddle disambiguation, Jobard-Lefer streamline separation invariant
  ($\ge d_{\text{test}}$), `Oklch` complex domain coloring zeros/poles, 3D
  surfaces + floor contours + Lorenz ODE attractor, every R/`ggplot2` plot
  type, `PlotStat` polymorphic `'row` projections & `facetWrap`/`facetGrid`,
  `pairs`, `jointPlot`, `Plot.grid` non-overlapping bounding boxes,
  `Plot.compile` inverse `screenToData o dataToScreen` round-trip &
  `hitTestFigure`, and native `Plot.toDraw`/`Plot.toImage` checks (with
  boundary `SvgDraw`/`PdfDraw`/`Png`/`Tiff` export tests in `plotconf` and
  examples).

### Tier 2 — QuickCheck property laws (`lib/test/property`)

- **`lib/geom3d`:** `invert4 (mul4 (a, b)) = mul4 (invert4 b, invert4 a)`;
  unit quaternion rotation preserves dot/cross products and norms; every
  vertex output by `clipPolygonFrustum` lies inside $[-1-\epsilon, 1+\epsilon]^3$
  in NDC; `splitPolygonByPlane` preserves total polygon area.
- **`lib/math`:** `Complex.mul (z, Complex.div (one, z)) = one`;
  `LinAlg.solveLu` / `leastSquaresQr` residual $< 10^{-11}$; `Dist.cdf d
  (Dist.quantile d p) = p`; `Stats.quantile Rk` is monotonic in $p$ and affine
  equivariant ($Q(aX + b) = a Q(X) + b$ for $a > 0$); `Ode.solveIvp` on linear
  ODE $y' = \lambda y$ matches $y_0 e^{\lambda t}$ within `rtol`.
- **`lib/font`:** `FontBidi.reorderLineVisual` is a bijection on runs;
  `FontShape.shapeRun` yields monotonic cluster indices; `FontRaster`
  analytical signed-trapezoid coverage over any pixel-partitioning polygon
  tessellation sums to `1.0` within $10^{-6}$.
- **`lib/draw`, `SvgDraw` & `PdfDraw`:** `DrawPath.strokeToFill` produces closed,
  finite contours whose bounding box contains the original path; `DrawRaster`
  with `clipRectPx` equals cropping the full-frame raster pixel-for-pixel;
  `SvgDraw.toDraw book (SvgDraw.fromDraw s)` preserves scene dimensions and
  geometry bounds; `PdfDraw.fromDraw` always passes
  `PdfValidate.isValid ProfilePdf2_0`.
- **`lib/plot`:** `PlotScale.forward` and `inverse` are exact mutual inverses;
  for every `panel2d_view` in `Plot.compile`, `screenToData (dataToScreen p) =
  SOME p` within $10^{-9}$; Talbot ticks span the data range without label
  overlap; adaptive 1D sampling of linear $ax + b$ produces exact endpoints
  without runaway subdivision.

### Tier 3 — Live differential oracles (already installed on host)

- **`lib/math` vs. `NumPy 1.26.4` & `SciPy 1.11.4`:**
  Cross-check `Special` vs. `scipy.special` (`< 1e-13`), `Ode` (`RK45` &
  `Rosenbrock23Stiff`) vs. `scipy.integrate.solve_ivp(method='RK45'|'Radau')`
  (`< 1e-6`), `Dist` PDF/CDF/quantile vs. `scipy.stats` (`< 1e-12`), all 9
  `Stats.quantile R1..R9` vs. `numpy.quantile(method=...)` (`< 1e-13`),
  `Stats.kde1d` vs. `scipy.stats.gaussian_kde`, and `Stats.ols` vs.
  `scipy.stats.linregress`.
- **`lib/font` vs. `FriBidi`, `HarfBuzz 8.3`, `Pango 1.0`, `LuaLaTeX`, and `FreeType 2.13`:**
  - `FontBidi` level & visual order parity against `libfribidi.so.0` across
    mixed Latin/Arabic/Hebrew/isolate/bracket strings.
  - `FontShape` exact glyph-ID sequence and `xAdvance`/`xOffset`/`yOffset`
    parity against `libharfbuzz.so.0` across **all 129 system fonts** in
    `/usr/share/fonts/` (Latin ligatures, kerning, combining marks, Arabic
    joining, `tnum`).
  - `FontLayout` line-break and bounding-box parity against `Pango 1.0`
    (`libpango-1.0.so.0`).
  - `FontMath` & `FontLayout.layoutMixedMath` seamless prose+math parity
    against `LuaLaTeX` (`\usepackage{unicode-math}` with `lmroman10-regular.otf`
    + `latinmodern-math.otf` and `DejaVuSerif.ttf` + `DejaVuMathTeXGyre.ttf`):
    verifying shared baseline alignment, optical x-height parity, `ssty` script
    sizing, unary/binary operator spacing, fraction/radical/delimiter geometry,
    and rendered raster SSIM parity on mixed prose+math plot titles and axes.
  - `FontRaster` (`HintNone` `GrayscaleAA` & `SubpixelLcdRgb`) analytical
    coverage RMSE / SSIM parity against `FreeType 2.13` (`libfreetype.so.6`).
- **`lib/draw` vs. `Cairo`, `librsvg-2`, `MuPDF`, and `Ghostscript 10.02`:**
  - `DrawRaster` 2D filled/stroked Bezier, blend-mode, clip, and gradient
    bitmaps cross-checked against `Cairo` (`libcairo.so.2`) via perceptual
    SSIM / MAE thresholds.
  - `SvgDraw.rasterize` cross-checked against `librsvg-2` (`librsvg-2.so.2`)
    across SVG paths, gradients, transforms, clipPaths, and shaped text.
  - `PdfDraw.fromDraw` vector exports validated cleanly by `MuPDF` (`mutool info`
    / `mutool draw`), `Poppler` (`pdftotext` verifying embedded Unicode & math
    text), and `Ghostscript 10.02`.
- **`lib/plot` vs. `Matplotlib 3.6.3` & `SciPy 1.11.4`:**
  Numerical geometry parity on Marching Squares contour levels/topology,
  streamline/ODE trajectories, KDE/boxplot/OLS/Q-Q statistics, and clean
  independent rendering of emitted SVG/PDF/PNG/TIFF figures through `librsvg-2`,
  `MuPDF`, and `Pillow 10.2.0`.

### Tier 4 — External conformance runners (`bin/rune-external`)

Wired into [external-main.sml](../../../tests/runner/external-main.sml),
[tools.sml](../../../tests/runner/tools.sml), and [Makefile](../../../Makefile):

- **`bin/rune-external fontconf`** (`tests/runner/fontconf.sml`):
  Runs UAX #9 BiDi vectors vs. `FriBidi`, 129-system-font `HarfBuzz 8.3`
  shaping & `FreeType 2.13` raster parity, `Pango 1.0` paragraph layout checks,
  `LuaLaTeX` OpenType `MATH` checks on `DejaVuMathTeXGyre.ttf` &
  `latinmodern-math.otf`, and malformed/recursion-bomb negatives.
- **`bin/rune-external drawconf`** (`tests/runner/drawconf.sml`):
  Runs 2D path/Kurbo-stroke/blend/Oklab-gradient/clip/mask differential checks
  vs. `Cairo`, SVG vector corpus via `SvgDraw.rasterize` vs. `librsvg-2`, 3D
  frustum-clipped & BSP-occluded projection checks, `PdfDraw` PDF 2.0 checks
  via `MuPDF`/`Ghostscript`, and malformed/bomb negatives.
- **`bin/rune-external plotconf`** (`tests/runner/plotconf.sml`):
  Runs a 100+ case mathematical & statistical plot corpus (adaptive poles,
  implicit curves, contours, streamlines, stiff & non-stiff ODEs, complex
  domain coloring, 3D surfaces, NIST StRD regressions, R/`ggplot2` statistical
  charts, faceted multi-panel grids) cross-checked against `NumPy`/`SciPy`/
  `Matplotlib` and verified across all 4 export formats (SVG, PDF 2.0, PNG,
  TIFF).

## Example programs

Six standalone Rune-only projects registered in
[exampleprojects.sml](../../../tests/runner/exampleprojects.sml) with
`gate = RuneOnly` (compiled and verified exclusively by `bin/rune` on
`bin/runevm`; no non-Rune SML '97 compilers are invoked):

1. **`examples/font/shaping_and_math.{build,sml}`** (`libraries: color geom2d opentype icc image png svg font draw`):
   Demonstrates `FontBook` fallback resolution, bidirectional Latin/Arabic/
   Hebrew shaping (`FontBidi` + `FontShape`), Knuth-Plass optimal paragraph
   wrapping (`FontLayout`), and OpenType `MATH` LaTeX equations
   (Euler's identity, Gaussian integral, Fourier transform, $2 \times 2$
   matrix) rendered to both SVG and PNG and self-verified.
2. **`examples/font/glyph_atlas_hinting.{build,sml}`** (`libraries: color geom2d opentype icc image png font`):
   Rasterizes a multi-size glyph specimen (`9..48 px`) comparing `HintNone` vs.
   `HintAutoGrid`, linear-light `GrayscaleAA`, 5-tap FIR `SubpixelLcdRgb`, and
   `Sdf` bitmaps into an atlas PNG and reports LRU cache hit rates and exact
   coverage conservation.
3. **`examples/draw/vector_2d_svg_pdf.{build,sml}`** (`libraries: color geom2d opentype icc image png svg pdf font draw`):
   Builds a rich 2D vector illustration combining `DrawPath` rounded boxes,
   Kurbo dashed/capped/joined Bezier curves, `InterpOklab` & `InterpLinearRgb`
   gradients, Porter-Duff/SVG blend modes, clipping paths, and `FontMath`
   annotations; performs `Draw -> Svg -> Draw` round-trip via `SvgDraw`,
   `SvgDraw.rasterize`, and exports verified vector PDF 2.0 via `PdfDraw` +
   PNG via `Png.encode`.
4. **`examples/draw/scene_3d_projection.{build,sml}`** (`libraries: color geom2d geom3d opentype icc image png svg pdf font draw`):
   Constructs an intersecting 3D mesh + 3D curve + coordinate tripod scene
   clipped against a perspective orbit camera, projects via `Draw3d.BspExactVector`
   to crisp vector SVG and PDF 2.0, rasterizes via `Draw3d.rasterizeZBuffer` to
   PNG, and verifies zero near-plane artifacts and billboarded 3D labels.
5. **`examples/plot/math_gallery.{build,sml}`** (`libraries: color geom2d geom3d math opentype icc image png tiff svg pdf font draw plot`):
   Builds a multi-panel `Plot.grid` mathematical showcase: adaptive poles &
   oscillations ($\tan x$, $\sin(1/x)$ with 0 false vertical asymptote walls),
   implicit algebraic curve ($x^3 + y^3 - 3xy = 0$), inline-labeled filled
   contours, Van der Pol / damped pendulum ODE phase portrait + Jobard-Lefer
   streamlines, `Oklch` complex domain coloring of $f(z) = (z^2 - 1)(z - 2 - i)^2 / (z^2 + 2 + 2i)$,
   and a 3D saddle/torus surface with floor contours + Lorenz 3D attractor—
   composing `Plot.toDraw`/`Plot.toImage` with `SvgDraw`, `PdfDraw`, `Png`, and
   `Tiff` at the example boundary.
6. **`examples/plot/stats_gallery.{build,sml}`** (`libraries: color geom2d geom3d math opentype icc image png tiff svg pdf font draw plot`):
   Demonstrates the R/`ggplot2` statistical suite over a typed SML record
   dataset via `PlotStat`: `LOESS` + OLS 95% CI ribbons, Tukey notched boxplots
   + violins + ridgelines, 2D KDE contours + hexbin, ECDF + 95% DKW band,
   Q-Q normal envelope, correlation heatmap, `pairs` scatter matrix, `jointPlot`,
   and `facetWrap` small multiples exported via `SvgDraw`, `PdfDraw`, and `Png`.

## Milestones

### M0: This roadmap (`docs/plans/lib/plot.md`) — `done 2026-12-08`

- Record critical review (`D1`–`D11`), mathematical & binary specifications,
  acyclic 5-library DAG, all 24 Rune-only SML '97 public signatures, LaTeX-grade
  seamless text/math unity, interactive/animation-ready hooks, 4-tier testing,
  6 Rune-only examples, and milestones `M0`–`M18`.
- Verify `bin/rune-test run --tier docs-consistency` passes with 0 broken links.

### M1: `lib/geom3d` — 3D Projective Geometry, Quaternions & Frustum Clipping — `done 2026-12-08`

- **Deliverables:** `lib/geom3d/{library.build,README.md,geom3d_sig.sml,geom3d.sml}`
  and `tests/lib/geom3d/{vec_mat,quat_camera,frustum_plane,props}.sml`.
- **Acceptance:** Exact $4 \times 4$ transforms, unit quaternion SLERP,
  `Perspective`/`Orthographic`/`Isometric` & `orbitCamera`, `unprojectRay`,
  6-plane homogeneous clip-space Sutherland-Hodgman polygon & Liang-Barsky
  segment clipping, and 3D plane splitting passing all unit and QuickCheck
  laws.

### M2: `lib/math` Part 1 — Numerical Core (`Complex`, `Special`, `LinAlg`, `Spline`, `Ode`) — `done 2026-12-08`

- **Deliverables:** `lib/math/{library.build,README.md,complex_sig.sml,complex.sml,special_sig.sml,special.sml,linalg_sig.sml,linalg.sml,spline_sig.sml,spline.sml,ode_sig.sml,ode.sml}`
  and `tests/lib/math/{complex_special,linalg_spline,ode}.sml`.
- **Acceptance:** Differential parity with `NumPy 1.26.4` & `SciPy 1.11.4`
  across complex arithmetic/$\Gamma$/$\zeta$, special functions (`< 1e-13`),
  QR/LU/Cholesky/eigensolver, monotone PCHIP splines, and both `DormandPrince45`
  dense output and stiff `Rosenbrock23Stiff` ODE solvers.

### M3: `lib/math` Part 2 — R Statistical Engine (`Dist`, `Stats`) — `done 2026-12-08`

- **Deliverables:** `lib/math/{dist_sig.sml,dist.sml,stats_sig.sml,stats.sml}`
  and `tests/lib/math/{dist_stats,nist_strd,props}.sml`.
- **Acceptance:** Exact parity with `SciPy` & `NumPy` on all 10 `Dist`
  families, all 9 Hyndman-Fan `R1..R9` quantiles, NIST StRD regression
  benchmarks, Tukey notched boxplots, `FD`/`Scott`/`Sturges`/`Doane` histograms,
  1D/2D KDE (`Silverman`/`SheatherJones`), ECDF+DKW, Q-Q+envelope, OLS/poly 95%
  CI/PI, and Cleveland `LOESS`.

### M4: `lib/font` Part 1 — `FontBook` & `FontBidi` — `done 2026-12-08`

- **Deliverables:** `lib/font/{library.build,README.md,font_builtin.sml,font_ucd_tables.sml,font_book_sig.sml,font_book.sml,font_bidi_sig.sml,font_bidi.sml}`
  and `tests/lib/font/{book_builtin,bidi_linebreak}.sml`.
- **Acceptance:** Unified pure-SML text + math embedded OpenType fallback font
  passes `OpenType.verifyChecksums` and offline math tests; host scanner
  indexes the 72-font Latin Modern optical-size suite, 129 system fonts, and
  `DejaVuMathTeXGyre.ttf`/`latinmodern-math.otf` with `resolveOptical` &
  `typeface_pair` (`latinModernPair`, `dejaVuPair`, `ScaleMatchExHeight`);
  UAX #9 BiDi matches `FriBidi` (`libfribidi.so.0`) with UAX #24 Script and
  UAX #14 line breaks.

### M5: `lib/font` Part 2 — `FontShape` & `FontLayout` — `done 2026-12-08`

- **Deliverables:** `lib/font/{font_ot_tables.sml,font_shape_sig.sml,font_shape.sml,font_layout_sig.sml,font_layout.sml}`
  and `tests/lib/font/{shape_gpos,layout_kp}.sml`.
- **Acceptance:** Full OpenType `GDEF`, `GSUB` `1..8`, `GPOS` `1..9`, Arabic
  joining, and `tnum` tabular figures match `HarfBuzz 8.3` across 129 system
  fonts; greedy and Knuth-Plass optimal paragraph layout pass `Pango 1.0`
  differential tests.

### M6: `lib/font` Part 3 — `FontMath` (LaTeX & OpenType `MATH` Table) — `done 2026-12-08`

- **Deliverables:** `lib/font/{font_math_sig.sml,font_math.sml}` and
  `tests/lib/font/math_latex.sml`.
- **Acceptance:** Parses LaTeX math AST and lays out exact vector `math_box`
  trees using ISO/IEC 14496-22 §6.3.6 `MATH` tables + `GSUB` `ssty`/`dtls` +
  Knuth 8-state cramped lattice & $8 \times 8$ mu-spacing with unary `+/-`
  demotion + `\text{...}` via `FontShape`; `FontLayout.layoutMixedMath` merges
  prose and inline `` `$...$` `` onto a single shared `y = 0` baseline verified
  for metric & SSIM parity against `LuaLaTeX` (`unicode-math`) on Latin Modern
  & DejaVu.

### M7: `lib/font` Part 4 — `FontRaster` (Auto-Hinter & Analytical Glyph Rasterizer) — `done 2026-12-08`

- **Deliverables:** `lib/font/{font_autohint.sml,font_raster_sig.sml,font_raster.sml}`
  and `tests/lib/font/{raster_hint,security,props}.sml`.
- **Acceptance:** `HintNone` and `HintAutoGrid` auto-hinter, linear-light
  `GrayscaleAA`, 5-tap Harmony FIR `SubpixelLcdRgb`, `Sdf`, and bounded LRU
  glyph cache match `FreeType 2.13` analytical coverage within tight RMSE/SSIM
  bounds and pass all QuickCheck and recursion-bomb checks.

### M8: `lib/draw` Part 1 — `DrawPath` & `Draw` (2D Scene & Kurbo Stroker) — `done 2026-12-08`

- **Deliverables:** `lib/draw/{library.build,README.md,draw_kurbo.sml,draw_path_sig.sml,draw_path.sml,draw_sig.sml,draw.sml}`
  and `tests/lib/draw/path_kurbo.sml`.
- **Acceptance:** Exact Kurbo parallel Bezier stroke-to-fill expansion
  ($< 0.05\text{ pt}$ offset accuracy, cusps, dashes, caps, joins), immutable
  2D scene DAG with `Tagged` picking nodes and `Draw.hitTest`, and exact
  analytical bounds.

### M9: `lib/draw` Part 2 — `DrawRaster` (2D Analytical Software Rasterizer) — `done 2026-12-08`

- **Deliverables:** `lib/draw/{draw_scanline.sml,draw_raster_sig.sml,draw_raster.sml}`
  and `tests/lib/draw/scene_raster.sml`.
- **Acceptance:** Analytical `NonZero`/`EvenOdd` scanline rasterizer,
  premultiplied linear-sRGB Porter-Duff & W3C SVG blends, `InterpOklab` &
  `InterpLinearRgb` gradients, clip/mask layers, image sampling, linear-light
  text/math compositing, dirty-rect `clipRectPx` sub-rect parity, and
  `rasterizeWithCache` pass live `Cairo` differential checks.

### M10: `lib/draw` Part 3 — `Draw3d` (3D Scene, BSP Vector HSR & Z-Buffer) — `done 2026-12-08`

- **Deliverables:** `lib/draw/{draw_bsp.sml,draw3d_sig.sml,draw3d.sml}` and
  `tests/lib/draw/draw3d_bsp_zbuf.sml`.
- **Acceptance:** Frustum-clipped 3D scenes with normal shading, `Tagged3d`
  propagation, overlap-free `BspExactVector` projection to 2D vector
  `Draw.scene`, float32 `rasterizeZBuffer` direct rasterizer, and 3D
  billboarded math/text labels.

### M11: Demand-Loaded External Vector Bridges (`lib/svg` `SvgDraw` & `lib/pdf` `PdfDraw`) — `done 2026-12-08`

- **Deliverables:** `lib/svg/{svg_draw_sig.sml,svg_draw.sml}` (added to
  `lib/svg/library.build` `annotate "demand"`), `lib/pdf/{pdf_draw_sig.sml,pdf_draw.sml}`
  (added to `lib/pdf/library.build` `annotate "demand"`),
  `tests/lib/svg/svg_draw.sml`, `tests/lib/pdf/pdf_draw.sml`, and
  `tests/lib/draw/{security,props}.sml`.
- **Acceptance:** `lib/draw` remains 100% free of `xml`/`css`/`svg`/`pdf`/
  `png`/`tiff`; bidirectional `SvgDraw` (`Svg.document <-> Draw.scene` &
  `SvgDraw.rasterize`) matches `librsvg-2`; `PdfDraw.fromDraw` emits `%PDF-2.0`
  passing `PdfValidate`, `MuPDF`, `Poppler` (`pdftotext`), and `Ghostscript
  10.02`; existing `lib/svg` and `lib/pdf` suites and `examples/{svg,pdf}/*`
  remain green; SVG `<use>` cycles and pixel bombs rejected cleanly.

### M12: `lib/plot` Part 1 — Scales, Talbot Ticks, Themes & Adaptive Samplers — `done 2026-12-08`

- **Deliverables:** `lib/plot/{library.build,README.md,plot_scale_sig.sml,plot_scale.sml,plot_theme_sig.sml,plot_theme.sml,plot_sample.sml,plot_marching.sml,plot_stream.sml,plot_layout.sml}`
  and `tests/lib/plot/{scales_ticks,samplers_math}.sml`.
- **Acceptance:** Talbot-Lin-Hanrahan nice ticks across all scales, publication
  themes, jittered curvature-adaptive 1D/3D sampler with zero-artifact
  pole/jump splitting (`tan x`, `1/x`, `sin(1/x)`, `floor x`), asymptotic-decider
  Marching Squares with upright inline labels, and Jobard-Lefer streamlines.

### M13: `lib/plot` Part 2 — 2D & 3D Mathematical Function Plotting — `done 2026-12-08`

- **Deliverables:** Mathematical plotting core inside `lib/plot/{plot_sig.sml,plot.sml}`
  and `tests/lib/plot/{contours_stream_ode,plot3d}.sml`.
- **Acceptance:** Full 2D explicit/parametric/polar/implicit/inequality/
  contour/quiver/stream/ODE-phase/Oklch-complex-domain and 3D curve/surface/
  parametric-surface/complex-Riemann/quiver/ODE-trajectory plots rendering
  cleanly to native `Draw.scene` and `Image.t` (with zero dependency on
  external file formats).

### M14: `lib/plot` Part 3 — R/`ggplot2` Statistical Plots, `PlotStat` & Multi-Panel Layout — `done 2026-12-08`

- **Deliverables:** Statistical layers & constraint-solved `Plot.grid`/`pairs`/
  `jointPlot` in `lib/plot/{plot_sig.sml,plot.sml}`, plus
  `lib/plot/{plot_stat_sig.sml,plot_stat.sml}` and
  `tests/lib/plot/{stats_plots,plot_stat_facets,security,props}.sml`.
- **Acceptance:** Every R/`ggplot2` plot type, polymorphic `'row` `PlotStat`
  aesthetics, `facetWrap`/`facetGrid`, aligned outside legends & colorbars,
  interaction-ready `Plot.compile` (`screenToData`/`dataToScreen` +
  `hitTestFigure`), and live differential checks against `SciPy`/`Matplotlib`.

### M15: External Conformance Runners (`fontconf`, `drawconf`, `plotconf`) — `done 2026-12-08`

- **Deliverables:** `tests/runner/{fontconf,drawconf,plotconf}.sml` and wiring
  in [external-main.sml](../../../tests/runner/external-main.sml),
  [tools.sml](../../../tests/runner/tools.sml), and
  [Makefile](../../../Makefile).
- **Acceptance:** `bin/rune-external fontconf`, `drawconf`, and `plotconf` pass
  100% with 0 failures against `FriBidi`, `HarfBuzz 8.3`, `Pango 1.0`,
  `LuaLaTeX`, `FreeType 2.13`, `Cairo`, `librsvg-2`, `MuPDF`, `Ghostscript
  10.02`, `NumPy 1.26`, `SciPy 1.11`, and `Matplotlib 3.6`.

### M16: Six Standalone Rune-Only Example Projects (`examples/{font,draw,plot}/`) — `done 2026-12-08`

- **Deliverables:** `examples/font/{shaping_and_math,glyph_atlas_hinting}.{build,sml}`,
  `examples/draw/{vector_2d_svg_pdf,scene_3d_projection}.{build,sml}`,
  `examples/plot/{math_gallery,stats_gallery}.{build,sml}`, and registration in
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml) with
  `gate = RuneOnly`.
- **Acceptance:** All 6 examples compile with `bin/rune`, execute
  deterministically offline on `bin/runevm`, pass `example-project-inventory`,
  and are excluded from non-Rune host compilers (`make check-cross` /
  `make test-lib-hosts`).

### M17: Performance Benchmarks & 16 MiB Capped-Heap Bomb Proof — `done 2026-12-08`

- **Deliverables:** `tests/lib/plot/bench.sml` (`-O2 --count` measurements for
  shaping/LaTeX math, glyph rasterization, 2D/3D vector rendering, adaptive
  plotting, Marching Squares, ODE phase portraits, and statistical faceting)
  and `tests/runner/plot-bomb-bound.sml` (`plot/@bomb-bound` proving 16 MiB
  hard-capped rejection of `GSUB`/LaTeX recursion bombs, SVG `<use>` cyclic
  bombs, gigapixel raster requests, BSP degenerate meshes, and non-converging
  singularities/ODE blowups).

### M18: Full `runedoc` Pages, Install Verification & Final Sign-Off — `done 2026-12-08`

- **Deliverables:** Generated `docs/lib/{geom3d,math,font,draw,svg,pdf,plot}/`,
  refreshed `docs/lib/README.md`, and Rune-only library exception recorded in
  `AGENTS.md` alongside `lib/language/haskell`.
- **Acceptance:** `make docs`, `make check-docs-generated`,
  `docs-consistency` (`11/11`), Rune-only `--tier test-lib` (including all
  examples and `plot/@bomb-bound`), and `test-install` (`rbc`) all pass cleanly
  with zero non-ASCII bytes in `.sml`/`.build` files and zero dependency on
  non-Rune SML '97 compilers.

## Outcome

All 19 milestones (`M0`–`M18`) landed on `2026-12-08` as five strictly acyclic,
Rune-only pure-SML '97 libraries plus two non-breaking demand-loaded external
vector format bridges under Alternative A1 (`{lib/svg, lib/pdf} -> lib/draw ->
lib/image`), with zero C FFI (`no _prim`), zero modifications to `lib/unicode`,
`*.plan`, or [libhosts.sml](../../../tests/runner/libhosts.sml), and zero
non-ASCII bytes across all 128 created and modified `.sml`/`.build`/`README.md`
files.

### Delivered Artifacts & Generated Documentation

| Component | Path | Public Signatures / Structures | Generated `docs/lib/` Files | Suite Tests |
|---|---|---|---|---|
| 3D Projective Geometry (`M1`) | `lib/geom3d/` | `GEOM3D` / `Geom3d` | 28 (`docs/lib/geom3d/`) | 4 suites, 18 tests, 59 doc examples |
| Numerical & Statistical Math (`M2`–`M3`) | `lib/math/` | `COMPLEX`, `SPECIAL`, `LIN_ALG`, `SPLINE`, `ODE`, `DIST`, `STATS` | 45 (`docs/lib/math/`) | 7 suites, 28 tests, 25 doc examples |
| Font Shaping, LaTeX Math & Raster (`M4`–`M7`) | `lib/font/` | `FONT_BOOK`, `FONT_BIDI`, `FONT_SHAPE`, `FONT_MATH`, `FONT_LAYOUT`, `FONT_RASTER` | 41 (`docs/lib/font/`) | 9 suites, 31 tests, 31 doc examples |
| Pure-Native 2D/3D Vector & Raster (`M8`–`M10`) | `lib/draw/` | `DRAW_PATH`, `DRAW`, `DRAW_RASTER`, `DRAW3D` | 36 (`docs/lib/draw/`) | 6 suites, 23 tests, 29 doc examples |
| External Vector Bridges (`M11`, A1) | `lib/svg/svg_draw*.sml`, `lib/pdf/pdf_draw*.sml` | `SVG_DRAW` / `SvgDraw`, `PDF_DRAW` / `PdfDraw` | 47 (`svg`), 50 (`pdf`) | 65 SVG + 60 PDF tests (0 regressions) |
| Pure-Native Math & Stat Plotting (`M12`–`M14`) | `lib/plot/` | `PLOT_SCALE`, `PLOT_THEME`, `PLOT`, `PLOT_STAT` | 37 (`docs/lib/plot/`) | 9 suites + `bench.sml`, 29 tests, 14 doc examples |
| Conformance Runners (`M15`) | `tests/runner/{fontconf,drawconf,plotconf}.sml` | `FontConf`, `DrawConf`, `PlotConf` (`bin/rune-external`) | — | 51/51 live oracle checks (0 skips) |
| Rune-Only Standalone Examples (`M16`) | `examples/{font,draw,plot}/*` | 6 `RuneOnly` projects in `tests/runner/exampleprojects.sml` | — | 6/6 compile (0 warnings) & pass in `test-lib` |
| Benchmarks & Bomb-Bound Proof (`M17`) | `tests/lib/plot/bench.sml`, `tests/runner/plot-bomb-bound.sml` | `plot/@bomb-bound` (`--heap-size 16777216 --heap-limit 16777216`) | — | 5/5 bench smoke + 6/6 16 MiB bombs rejected |

### Verification Gates

| Gate | Command | Result |
|---|---|---|
| Full Library Suite (Rune-only) | `bin/rune-test run --tier test-lib` | **PASS 391 / 391** (`1125.7 s` wall; includes all 5 new libs, `svg_draw`, `pdf_draw`, `plot/@bomb-bound`, `@check`, `@examples`, and all 6 `RuneOnly` examples) |
| External Conformance (`fontconf`) | `bin/rune-external fontconf` | **PASS 10 / 10** (0 fail, 0 skipped — `libfribidi.so.0` 34/34, `libharfbuzz.so.0` 15/15, `libpango-1.0.so.0` 93/93, `lualatex` 13/13 incl. 431/431 Latin Modern x-height parity, `libfreetype.so.6` 12/12 max MAE `2.71/255`) |
| External Conformance (`drawconf`) | `bin/rune-external drawconf` | **PASS 24 / 24** (0 fail, 0 skipped — `libcairo.so.2` 7/7 MAE `0.00..0.99/255`, `librsvg-2.so.2` 5/5 MAE `0.23..3.54/255`, `SvgDraw` round-trip MAE `0.15/255`, `MuPDF`/`Ghostscript 10.02`/`pdftotext`/`PdfValidate` `%PDF-2.0` 0 errors/warnings MAE `0.85..5.39/255`, `Draw3d` BSP vs Z-buffer cyclic & X-quad MAE `0.24..0.42/255`) |
| External Conformance (`plotconf`) | `bin/rune-external plotconf` | **PASS 17 / 17** (0 fail, 0 skipped — `NumPy 1.26.4` + `SciPy 1.11.4` + `Matplotlib 3.6.3` parity across NIST StRD, `Complex`/`Special`/`Spline`/`Ode`/`Dist`/`Stats` R1–R9, Talbot ticks, Marching Squares saddle disambiguation, Jobard-Lefer streamlines, `Oklch` domain coloring, `Plot.hitTestFigure` `< 1e-9`, plus strict 0-diagnostic `SvgValidate` & `PdfValidate` `%PDF-2.0` + `mutool`/`gs`/`librsvg-2` across all 4 exported figures) |
| Cross-Host SVG/PDF & Example Inventory | `bin/rune-test run 'cross/example-projects' 'cross/examples/svg/*' 'cross/examples/pdf/*'` | **PASS 11 / 11** (`65.3 s` wall; byte-identical `.rbc` across all 7 Rune compiler builds; `RuneOnly` projects cleanly excluded from non-Rune hosts) |
| Bytecode Install Scenario | `bin/rune-test run 'scenarios/install/rbc'` | **PASS 6 / 6** (`95.5 s` wall) |
| Doc Generator & Freshness | `bin/rune-test run 'doc/*'` and `make check-docs-generated` | **PASS 34 / 34** + `lint-docs: OK` & all `docs/lib/` up to date |
| Roadmap & Doc Consistency | `bin/rune-test run --tier docs-consistency` | **PASS 11 / 11** |
| 7-bit ASCII Source Audit | Python byte scan across 128 `.sml`/`.build`/`README.md` files | **PASS 128 / 128** (0 bytes > 127) |

### Performance (`-O2 --count`) & 16 MiB Heap Bomb-Bound Measurements

Measured with `bin/rune -O2` on `bin/runevm --count` (`tests/lib/plot/bench.sml --bench`):

| Workload | Scope | Time (ms) | Throughput | Notes |
|---|---|---:|---:|---|
| `math/ode-stiff-vdp` (`Rosenbrock23`, $\mu = 1000$) | `[0, 2000]` | 51.1 | 52,853 step/s | 2,703 steps |
| `math/stats-kde1d` (`SheatherJones`) | `n = 1000, grid = 256` | 262.2 | 3.8 fit/s | `bw = 0.2620` |
| `math/stats-loess` (`deg = 1, robust = 2`) | `n = 1000 + 200 eval` | 2,174.1 | 0.5 fit/s | `span = 0.25` |
| `font/shapeRun` | 500 runs (47,500 glyphs) | 79.1 | 600,764 glyph/s | GDEF/GSUB/GPOS |
| `font/math-typeset` (integral + frac + matrix) | 200 formulas | 453.7 | 441 eq/s | 8,200 prims |
| `font/layoutMixedMath` (`Knuth-Plass`) | 50 paragraphs | 260.8 | 191.7 para/s | 250 lines |
| `font/compositeMathBox` (cold -> warm LRU) | `360 x 96 px` (144 DPI) | 29.1 -> 10.7 | 34.4 -> 93.5 frm/s | 392 hits / 37 misses |
| `draw/2d-raster-800x600` (cold -> cached) | `800 x 600 px` | 933.2 -> 707.1 | 0.51 -> 0.68 MP/s | `1.32x` cached speedup |
| `draw/3d-bsp-exact-vector` | 392 triangles | 119.0 | 3,293 tri/s | `480 x 360 pt` + billboard |
| `draw/3d-zbuffer` (`2x SSAA`) | `392 tris, 480 x 360` | 440.0 | 0.39 MP/s | `Rgba8` output |
| `plot/multi-panel Plot.compile` / `toDraw` | `2 x 2` grid (4 panels) | 209.1 / 150.5 | 19.1 / 26.6 pan/s | 225 hit targets |
| `plot/multi-panel Plot.toImage` (`96 DPI`) | `923 x 683 px` | 1,700.2 | 0.37 MP/s | Pure native `Image.t` |
| `plot/multi-panel SvgDraw` / `PdfDraw` | `2 x 2` grid | 589.4 / 707.9 | 1,390 / 177.3 KiB/s | `839 KiB` SVG / `129 KiB` PDF 2.0 |
| **Suite Total (`-O2 --count`)** | **All 5 workloads** | **8,973.6** | — | `4,397,645,385` insns, `1,478,631,600` B, `26,221,016` objs |
| **`plot-bomb-bound` (`16 MiB` fixed heap)** | **6 / 6 bomb classes** | **PASS** | — | `--heap-size 16777216 --heap-limit 16777216`; `260,365,262` insns, `136,970,904` B |

### Implementation Notes

1. **`ColorPalette` ramp type compatibility:** Existing sealed `lib/color/color_palette_sig.sml` represents continuous colormaps directly as `(real * Color.t) list` rather than a `ColorPalette.cmap` alias. `PLOT_SCALE`, `PLOT_THEME`, and `PLOT` use `(real * Color.t) list` directly (reflected in the signature listings above) so all `ColorPalette.*` ramps pass cleanly without modifying `lib/color`.
2. **SVG XML `id` deduplication for split/multi-panel picking tags:** `SvgDraw.fromDraw` deduplicates repeated XML `id` attributes (`tag-N`, `tag-N-2`, ...) in $O(1)$ amortized time while keeping `data-rune-tag-id="N"` intact, so BSP-split 3D surfaces and multi-panel `Plot` grids both pass strict 0-diagnostic `SvgValidate.isValid Svg.Svg2` and round-trip exact picking IDs through `SvgDraw.toDraw` into `Draw.hitTest`.

## References

### Primary Specifications

- **Microsoft OpenType 1.9.1 / ISO/IEC 14496-22** (including `GDEF`, `GSUB`, `GPOS`, and §6.3.6 `MATH` table): https://learn.microsoft.com/en-us/typography/opentype/spec/
- **Unicode Standard Annex #9 (Unicode Bidirectional Algorithm)**: https://www.unicode.org/reports/tr9/
- **Unicode Standard Annex #14 (Unicode Line Breaking Algorithm)**: https://www.unicode.org/reports/tr14/
- **Unicode Standard Annex #24 (Unicode Script Property)**: https://www.unicode.org/reports/tr24/
- **W3C SVG 2 & W3C Compositing and Blending Level 1**: https://www.w3.org/TR/SVG2/ and https://www.w3.org/TR/compositing-1/
- **W3C CSS Fonts Module Level 4 & CSS Color Module Level 4**: https://www.w3.org/TR/css-fonts-4/ and https://www.w3.org/TR/css-color-4/
- **ISO 32000-2:2020 (PDF 2.0, Sponsored Edition)**: https://pdfa.org/resource/iso-32000-2/

### Foundational Papers & Books

- **D. E. Knuth (1984)**, *The TeXbook*, Appendix G: *Generating Boxes from Formulas*.
- **D. E. Knuth & M. F. Plass (1981)**, *Breaking Paragraphs into Lines*, Software: Practice and Experience 11(11), 1119–1184.
- **R. Levien (2018–2023)**, *Parallel Curves for Cubic Beziers* (`Kurbo` / `Linebender`).
- **J. R. Dormand & P. J. Prince (1980)**, *A family of embedded Runge-Kutta formulae*, J. Comp. Appl. Math. 6(1), 19–26.
- **L. F. Shampine & M. W. Reichelt (1997)**, *The MATLAB ODE Suite* (`ode45` dense output & `ode23s` Rosenbrock-W), SIAM J. Sci. Comput. 18(1), 1–22.
- **F. N. Fritsch & R. E. Carlson (1980)**, *Monotone Piecewise Cubic Interpolation* (`PCHIP`), SIAM J. Numer. Anal. 17(2), 238–246.
- **R. J. Hyndman & Y. Fan (1996)**, *Sample Quantiles in Statistical Packages*, The American Statistician 50(4), 361–365.
- **W. S. Cleveland (1979)**, *Robust Locally Weighted Regression and Smoothing Scatterplots* (`LOESS`), JASA 74(368), 829–836.
- **S. J. Sheather & M. C. Jones (1991)**, *A Reliable Data-Based Bandwidth Selection Method for Kernel Density Estimation*, JRSS-B 53(3), 683–690.
- **L. Wilkinson (2005)**, *The Grammar of Graphics* (2nd ed.) & **H. Wickham (2010)**, *A Layered Grammar of Graphics*, JCGS 19(1), 3–28.
- **J. Talbot, S. Lin & P. Hanrahan (2010)**, *An Extension of Wilkinson's Algorithm for Positioning Tick Labels on Axes*, IEEE TVCG 16(6), 1036–1043.
- **G. M. Nielson & B. Hamann (1991)**, *The Asymptotic Decider: Resolving the Ambiguity in Marching Cubes*, IEEE Visualization, 83–91.
- **B. Jobard & W. Lefer (1997)**, *Creating Evenly-Spaced Streamlines of Arbitrary Density*, Eurographics Workshop on Visualization in Scientific Computing, 43–55.
- **N. Toronto (2011–2014)**, *Racket `plot`: Functional Data Visualization* & **S. Danisch & J. Krumbiegel (2021)**, *Makie.jl: Flexible high-performance data visualization for Julia*, JOSS 6(65), 3349.

### Reference Implementations & Corpora

- **Typography & Rendering:** `FreeType 2.13` (`ftgrays`, `autofit`), `HarfBuzz 8.3`, `FriBidi`, `Pango 1.0`, `Linebender` (`Parley`, `Kurbo`, `Zeno`, `Vello`), `Skia` (`SkParagraph`), `DirectWrite`, `Core Text`, `LuaLaTeX`, `Cairo`, `librsvg-2`, `MuPDF`, `Ghostscript 10.02`.
- **Mathematical & Statistical Plotting:** Mathematica, Maple, MATLAB, GNU Octave, SageMath, SymPy, Matplotlib, Makie.jl, Racket `plot`, R & `ggplot2`, Vega / Vega-Lite, Plotly, `NumPy`, `SciPy`, and **NIST Statistical Reference Datasets (StRD)**.

### Related Rune documents

- [xml.md](xml.md) (XML Part 1: `lib/encoding`, `lib/uri`, `lib/entities`, `lib/xml`)
- [xml-part2.md](xml-part2.md) (XML Part 2: `lib/regex`, `lib/xlink`, `lib/xinclude`, `lib/xdm`, `lib/xpath`, `lib/xsd`, `lib/xquery`, `lib/xslt`, `lib/xproc`)
- [svg.md](svg.md) (SVG 1.1 & SVG 2: `lib/compress`, `lib/color`, `lib/geom2d`, `lib/css`, `lib/svg`)
- [image.md](image.md) (Raster Images: `lib/icc`, `lib/exif`, `lib/image`, `lib/png`, `lib/jpeg`)
- [pdf.md](pdf.md) (TIFF 6.0, OpenType & PDF 1.7/2.0: `lib/compress`, `lib/tiff`, `lib/opentype`, `lib/pdf`)
- [haskell98.md](../language/haskell98.md) (`D42` Rune-only library precedent)
- [architecture.md](../../architecture.md), [build.md](../../build.md), [building.md](../../building.md), [doc-comments.md](../../doc-comments.md), [testing.md](../../testing.md)
- [utf8.md](../utf8.md), [quickcheck.md](../quickcheck.md), [unit-testing.md](../unit-testing.md), [unit-testing-part2.md](../unit-testing-part2.md)
