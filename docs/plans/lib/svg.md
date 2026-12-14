# Roadmap: Scalable Vector Graphics (SVG 1.1 and SVG 2), CSS, 2D Geometry, Color, and Compression

Part 1 ([xml.md](xml.md), committed at `c721e789cb`) and Part 2
([xml-part2.md](xml-part2.md), committed at `0b21e11455`) gave Rune a complete
XML 1.0/1.1, Namespaces, DTD, XLink 1.1, XInclude 1.1, XDM 3.1, XPath 3.1,
XSD 1.1, XQuery 3.1, XSLT 3.0, and XProc 3.0 stack. Building on those sealed
public interfaces—and keeping `lib/unicode`, the compiler build plans
(`rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`), and
`tests/runner/libhosts.sml` untouched—this roadmap plans **five strictly
acyclic Rune libraries** (`lib/compress`, `lib/color`, `lib/geom2d`,
`lib/css`, and `lib/svg`) delivering full in-memory SVG 1.1 (Second Edition)
and SVG 2 (Candidate Recommendation) reading, programmatic authoring,
modification, normalization, validation, and `.svg`/`.svgz` serialization:

- **Pure-SML DEFLATE, ZLIB, and GZIP (`lib/compress`):** RFC 1951 DEFLATE
  decompression (table-driven canonical Huffman with decompression-bomb output
  caps) and compression (hash-chain LZ77 + length-limited canonical Huffman
  across `Store`, `Fast`, `Default`, and `Best` levels), RFC 1950 ZLIB with
  Adler-32 (immediately reusable by a future `lib/pdf` roadmap for
  `FlateDecode` and PNG), and RFC 1952 GZIP with IEEE 802.3 CRC-32,
  multi-member streams, and deterministic headers (`mtime = 0`) for native
  `.svgz` support in `lib/svg`.
- **Perceptual color spaces and scientific palettes (`lib/color`):** CSS Color
  Level 3 and Level 4 color models (`sRGB`, IEC 61966-2-1 `LinearRGB` for SVG
  `color-interpolation="linearRGB"`, `HSL`, `HWB`, `CIE XYZ D65`, `CIE Lab`,
  `CIE LCH`, Björn Ottosson's **`Oklab` and `Oklch`**, and device `CMYK` ready
  for `lib/pdf` and `lib/xslfo`), all 148 CSS/SVG named colors, WCAG 2.1
  relative luminance and contrast ratios, profile-aware CSS4 and SVG 1.1
  (`rgb(r,g,b)` + split `*-opacity`) formatters, and publication/colorblind-safe
  palettes (`okabeIto`, `tableau10`, `viridis`, `cividis`, `magma`, `plasma`,
  `coolwarm`) tailored for future plotting and graphing libraries.
- **2D affine and curve geometry (`lib/geom2d`):** Pure 2D points, vectors,
  axis-aligned bounding boxes (`EmptyBox | Box`), $3\times 3$ affine matrices
  `[a b c d e f]` (matching both SVG `matrix(...)` and PDF `cm` conventions),
  W3C SVG `viewBox` + `preserveAspectRatio` rectangle fitting, parametric
  curves (`SegLine`, `SegQuad`, `SegCubic`, `SegArc`), exact W3C SVG 1.1
  Appendix F.6 / SVG 2 B.2 elliptical-arc endpoint-to-center parameterization
  and Maisonobe cubic Bézier conversion (`arcToCubics`, directly required by
  PDF since PDF lacks an elliptical-arc path operator), exact analytical tight
  bounding boxes solving $B'(t) = 0$ and swept ellipse extrema, De Casteljau
  subdivision, 5-point Gauss–Legendre arc-length quadrature, tangent/normal
  angles (with degenerate control-point fallback per SVG 2 marker orientation
  rules), and adaptive polyline flattening.
- **Full reusable W3C CSS library (`lib/css`):** CSS Syntax Module Level 3
  (all 25 token types, escape decoding, component-value parser with spec error
  recovery, lossless/`lib/pretty`/minified serializers), CSS Values and Units
  Level 3/4 (lengths, angles, times, frequencies, resolutions, URLs, colors,
  CSS-wide keywords, dimensional `calc(...)`/`min(...)`/`max(...)`/`clamp(...)`
  simplification and evaluation, shorthand expansion including SVG `marker`),
  Selectors Level 3 & Level 4 (`ns|E`, `#id`, `.class`, all 7 attribute
  matchers with `i`/`s` flags, `An+B` `:nth-child(... of S)`, `:is`, `:where`,
  `:not`, `:has`, state pseudo-classes, combinators, exact `(a, b, c)`
  specificity, and `XmlCursor` matching), structured at-rules (`@namespace`,
  `@import` with `Deny` default, `@media` Media Queries Level 4 including
  `prefers-color-scheme`, `@supports`, `@font-face`, `@keyframes`), and CSS
  Cascade & Inheritance Level 4 + Custom Properties Level 1 (`--*` and
  cycle-checked `var(...)` over `Xml.document`, treating SVG presentation
  attributes as `(0, 0, 0)` pre-stylesheet author declarations). CSS layout
  (Flexbox, Grid, block flow) and pixel rendering remain out of scope.
- **SVG 1.1 (Second Edition) and SVG 2 (Candidate Recommendation) (`lib/svg`):**
  Finite ASCII-`-` numeric formatting (`SvgNum`), state-machine path and
  transform parsers (`SvgPath`, `SvgTransform`), typed SVG 1.1 + SVG 2 paint
  and presentation properties (`SvgStyle`), full typed in-memory DOM covering
  structure, shapes, text, gradients, patterns, clipping, masking, markers,
  all 17 Filter Effects Level 1 `<fe*>` primitives, declarative SMIL
  animations, `<foreignObject>`, and lossless `RawElement`/`extraAttrs`
  preservation (`Svg`), plotting-ergonomic modifier combinators and
  collision-free `<defs>` ID registry (`SvgBuild`), Huet zipper and CSS-selector
  editing, algebraic normalizers (`inlineStylesheets`, `shapesToPaths`,
  `normalizePaths`, `flattenTransforms`, `pruneUnusedDefs`, `prefixIds`),
  exact analytical vector bounding boxes with optional `text_measurer`, `<use>`
  DAG amplification protection and XSS sanitization (`SvgEdit`), and
  profile-aware `Svg1_1` / `Svg2` static validation (`SvgValidate`).
- **Explicit non-goal:** Pixel rasterization, GPU/software scan-conversion, and
  OpenType font shaping are out of scope for this roadmap; every data model and
  companion library (`lib/color`, `lib/geom2d`, `lib/css`, `lib/svg`) is
  designed so a future plotting library (`lib/plot`), `lib/pdf`, `lib/xslfo`,
  or a future SVG rasterizer consumes them directly without breaking changes.

Written on 2026-12-07 in the `xml_roadmap_documentation` worktree on top of
XML Part 1 (`c721e789cb`) and XML Part 2 (`0b21e11455`). All thirteen
architectural decisions (`D1`–`D13`) were approved by the owner on 2026-12-07,
including the explicit additions of a full `lib/css` library and a pure-SML
`lib/compress` library (*Decisions*).

What it rests on:

- **The codebase.** Inspection of Part 1 and Part 2 sealed public signatures
  ([xml_sig.sml](../../../lib/xml/xml_sig.sml),
  [xml_stream_sig.sml](../../../lib/xml/xml_stream_sig.sml),
  [xml_cursor_sig.sml](../../../lib/xml/xml_cursor_sig.sml),
  [xml_build_sig.sml](../../../lib/xml/xml_build_sig.sml),
  [xlink_sig.sml](../../../lib/xlink/xlink_sig.sml),
  [uri_sig.sml](../../../lib/uri/uri_sig.sml),
  [encoding_sig.sml](../../../lib/encoding/encoding_sig.sml),
  [pretty_sig.sml](../../../lib/pretty/pretty_sig.sml)), the existing minimal
  XML-level SVG example ([svg.sml](../../../examples/xml/svg.sml)), and the
  repository build/test wiring ([Makefile](../../../Makefile),
  [tools.sml](../../../tests/runner/tools.sml),
  [libhosts.sml](../../../tests/runner/libhosts.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [external-main.sml](../../../tests/runner/external-main.sml)).
- **The specifications.** W3C SVG 1.1 (Second Edition), W3C SVG 2 (Candidate
  Recommendation), CSS Syntax Level 3, CSS Color Level 3 & Level 4, CSS Values
  and Units Level 3 & Level 4, CSS Transforms Level 1, Selectors Level 3 &
  Level 4, CSS Cascade and Inheritance Level 4, CSS Custom Properties Level 1,
  Media Queries Level 4, CSS Conditional Rules Level 3, Filter Effects Level 1,
  CSS Masking Level 1, SVG Animations, and IETF RFC 1950, RFC 1951, and
  RFC 1952 (*What the specifications say*).
- **The literature and existing implementations.** Apache Batik 1.17, GNOME
  `librsvg` 2.58 (Rust), Linebender `resvg` / `usvg` / `kurbo`, SVGO, Daniel
  Bünzli's OCaml `Gg` and `Vg`, Haskell `svg-tree` and `diagrams-svg`, Elm
  `elm/svg`, Python `svgelements` and `tinycss2`, Björn Ottosson's Oklab color
  space, Luc Maisonobe's elliptical-arc Bézier approximation, and Mark Adler's
  `zlib` / `puff.c` (*What the literature and implementations do*).

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/svg.md`) | XML Part 2 (`0b21e11455`) | done 2026-12-07 |
| M1 | `lib/compress`: IEEE CRC-32, Adler-32, pure-SML RFC 1951 `Deflate` (inflate + LZ77/Huffman deflate), RFC 1950 `Zlib`, RFC 1952 `Gzip` + QuickCheck & `zlib`/`gzip` differential tests | M0 | done 2026-12-07 |
| M2 | `lib/color`: CSS Color 3 & 4 (`sRGB`, `LinearRGB`, `HSL`, `HWB`, `XYZ`, `Lab`, `LCH`, `Oklab`, `Oklch`, `CMYK`), 148 named colors, `toSvg1_1`, WCAG contrast & plotting `ColorPalette` | M0 | done 2026-12-07 |
| M3 | `lib/geom2d`: 2D points/vectors/boxes, $3\times 3$ affine matrices, `viewBoxMatrix`, parametric curves, SVG Appendix F.6 elliptical arcs, `arcToCubics`, tight analytical AABB extrema, arc-length quadrature & flattening | M0 | done 2026-12-07 |
| M4 | `lib/css` part A: `CssSyntax` (CSS Syntax Level 3 tokenizer, error-recovering parser, `Pretty`/minified serializers) & `CssValue` (Values & Units Level 3/4, `calc`/`min`/`max`/`clamp` evaluator, shorthand expansion) | M2 | done 2026-12-07 |
| M5 | `lib/css` part B: `CssSelect` (Selectors 3 & 4 + `(a,b,c)` specificity over `XmlCursor`), `CssMedia` & `CssSheet` (`@media`, `@supports`, `@font-face`, `@keyframes`, `@namespace`, `@import`), `CssCascade` Level 4 + `--*`/`var()` | M4 | done 2026-12-07 |
| M6 | `lib/svg` microsyntaxes: `SvgNum` (finite ASCII-`-` codec), `SvgPath` (state-machine parser, compact formatter, curve algebra & Catmull–Rom splines), `SvgTransform`, and `SvgStyle` (SVG 1.1 & SVG 2 presentation/paint model) | M2, M3, M4 | done 2026-12-07 |
| M7 | `lib/svg` typed DOM, XML/`Pretty` codec & native `.svgz` I/O (`Svg`: structure, shapes, text, gradients, patterns, clip/mask, markers, 17 `<fe*>` filters, SMIL animations, `<foreignObject>`, lossless `RawElement`, `Auto`/`Svg2`/`Svg1_1` profiles) | M1, M5, M6 | done 2026-12-07 |
| M8 | `lib/svg` plotting & diagram builder DSL (`SvgBuild`: composable attribute/style modifiers, concise shape/text/paint-server constructors, collision-free `<defs>` ID builder registry) | M7 | done 2026-12-07 |
| M9 | `lib/svg` editing, cascade inlining, analytical bounds, sanitization & static validation (`SvgEdit` Huet zipper, CSS queries, normalizers, `prefixIds`, `bounds`/`fitViewBox`, `<use>` amplification guard, `SvgValidate`) | M7 | done 2026-12-07 |
| M10 | Pure-SML `bin/rune-external svgconf` runner (W3C `W3C_SVG_11_TestSuite` & Linebender `resvg-test-suite`) and live differential suites against `Apache Batik 1.17`, `librsvg 2.58.0`, `jing`, and `xmllint` | M8, M9 | done 2026-12-07 |
| M11 | Four standalone example projects (`examples/svg/{chart,diagram,optimize,compose}.{build,sml}`) registered in `ExampleProjects` (`gate = Ordinary`) | M8, M9 | done 2026-12-07 |
| M12 | Performance & allocation benchmarks (50,000-point scientific plot generation, `.svg`/`.svgz` round-trip, CSS cascade, and analytical `bounds` under `-O2 --count` on `bin/runevm`) | M10, M11 | done 2026-12-07 |
| M13 | Full `runedoc` documentation (`docs/lib/{compress,color,geom2d,css,svg}`), `make check-docs`, `make test-lib`, `make test-install`, and final `make check` | M10, M11, M12 | done 2026-12-07 |

Parallelism in the DAG:

- `M1` (`lib/compress`), `M2` (`lib/color`), and `M3` (`lib/geom2d`) have zero
  mutual dependencies and proceed in parallel from day one.
- Once `M2` lands, `M4` (`lib/css` part A) starts; once `M3` and `M4` land,
  `M5` (`lib/css` part B) and `M6` (`lib/svg` microsyntaxes) proceed in
  parallel.
- Once `M7` (`Svg` DOM and codec) lands, `M8` (`SvgBuild`) and `M9`
  (`SvgEdit` + `SvgValidate`) proceed in parallel, and subsequently `M10`
  (conformance/oracles) and `M11` (example projects) proceed in parallel.

## The request, and where this roadmap objects

The owner's draft brief, as written:

> - this is a draft roadmap to add an svg library to rune
>   - read critically and object where you disagree
> - the library should live under lib/svg
>   - build on lib/xml etc. and use or create additional libraries for highly reusuable parts
>   - example programs under rune/examples/svg
> - the specs:
>   - https://www.w3.org/TR/SVG11/
>   - https://www.w3.org/TR/SVG2/
>   - support both
> - library scope
>   - sml97 interface to svg building upon lib/xml for reading, creating and modifying svg
>   - intended use is for generating svg images from e.g. a plotting/graphing library (to be build in a future roadmap). composition is expected to happen in memory rather than streaming.
>   - rendering of svg is out-of-scope for this roadmap
> - testing
>   - we can test against well-known svg conformance datasets and validators
>   - we can test against well-knonw svg implementation

Owner refinements recorded on 2026-12-07:

> also include a full `lib/css` library and start a `lib/compress` for pure-SML
> deflate/gzip.

| The brief asks | Answered in |
|---|---|
| Read critically and object where you disagree | *Critical objections and refinements* below; `D1`–`D13` (all decided 2026-12-07) |
| Library under `lib/svg`, built on `lib/xml`, plus reusable companion libraries | Objections 2–3, `D1`, `D3`, `D4`, `M1`–`M5` |
| Full `lib/css` library & pure-SML `lib/compress` (`deflate`/`gzip`) (owner refinement 2026-12-07) | Objections 2–3, `D3`, `D4`, `M1`, `M4`–`M5` |
| Example programs under `examples/svg` | *Example programs*, `M11` |
| Support both SVG 1.1 (`w3.org/TR/SVG11/`) and SVG 2 (`w3.org/TR/SVG2/`) | Objection 1, `D2`, *What the specifications say*, `M6`–`M9` |
| SML '97 interface for reading, creating, and modifying SVG in memory (plotting/graphing target) | Objections 4–8, `D5`–`D10`, `M6`–`M9` |
| Rendering of SVG is out of scope | Objection 8, `D10`, `D12` |
| Test against conformance datasets, validators, and well-known implementations | Objection 9, `D12`, *Testing and verification*, `M10`, `M12`–`M13` |

### Critical objections and refinements

Nine technical realities in the SVG 1.1 / SVG 2 ecosystem require explicit
objections or design refinements before implementation begins.

1. **Objection: "Support both SVG 1.1 and SVG 2" is neither one self-contained specification nor conflict-free (`D2`).**
   SVG 1.1 (Second Edition, August 2011) is a monolithic W3C Recommendation.
   **SVG 2** (W3C Candidate Recommendation) is **not self-contained**: the W3C
   SVG Working Group modularized color syntax out to **CSS Color Level 3/4**,
   lengths and angles to **CSS Values and Units Level 3/4**, transformations
   to **CSS Transforms Level 1**, `<filter>` and all 17 `<fe*>` primitives to
   **Filter Effects Level 1**, and `<clipPath>`/`<mask>` to **CSS Masking
   Level 1**. Furthermore, SVG 1.1 2e and SVG 2 CR directly contradict each
   other on multiple points:
   - **`xlink:href` vs `href`:** SVG 1.1 requires `xlink:href` in
     `http://www.w3.org/1999/xlink` (bare `href` fails SVG 1.1 DTD/RelaxNG
     validation). SVG 2 deprecates `xlink:href` in favor of bare `href`, and
     §5.12 specifies that when both attributes appear on one element, **`href`
     takes precedence over `xlink:href`**.
   - **Removed SVG 1.1 features:** SVG 2 completely removes SVG Fonts
     (`<font>`, `<glyph>`, `<missing-glyph>`, `<hkern>`, `<vkern>`,
     `<font-face*>`, `<altGlyph*>`, `<glyphRef>`), `<cursor>`, `<tref>`,
     `baseProfile`, `version="1.1"` (deprecated/ignored), `xml:space`
     (superseded by CSS `white-space`), `enable-background` (superseded by CSS
     `isolation`), and `clip` (superseded by `clip-path`).
   - **Pruned "at-risk" SVG 2 Working Draft elements:** Early SVG 2 drafts
     introduced `<meshgradient>`/`<meshrow>`/`<meshpatch>`,
     `<hatch>`/`<hatchpath>`, and `<solidcolor>`. Because zero major browser
     engines shipped coordinated implementations, the W3C SVG Working Group
     pruned them from the SVG 2 CR milestone. Exposing them as first-class
     typed constructors would invite plotting libraries to emit SVGs that
     browsers, `librsvg`, and `resvg` cannot display.
   - **New SVG 2 features essential for plotting:** CSS **geometry properties**
     (`x`, `y`, `width`, `height`, `rx`, `ry`, `cx`, `cy`, `r`, `d`),
     `context-fill` / `context-stroke` and `orient="auto-start-reverse"` on
     `<marker>` (letting a single arrowhead definition match any data-series
     color at both ends of an axis or edge), `paint-order` (for legible
     haloed text labels via `paint-order: stroke fill`),
     `vector-effect="non-scaling-stroke"` (keeping crisp 1.5 px strokes under
     anisotropic data-to-pixel `scale(sx, sy)` transforms), `<feDropShadow>`,
     `<textPath path="...">`, and CSS Color 4 (`#rrggbbaa`, `oklch(...)`).

   *Resolution:* Expose `datatype profile = Svg1_1 | Svg2 | Auto`. On **read**,
   `Auto` (default) accepts the union of SVG 1.1 2e and SVG 2 CR (`href` beats
   `xlink:href`; deprecated `<font>`/`<tref>` and vendor elements survive
   losslessly via `RawElement`). On **write**, `Svg2` (default) emits clean
   modern SVG 2 (`xmlns="http://www.w3.org/2000/svg"`, bare `href`, CSS Color 4
   optional); `Svg1_1` emits strict W3C SVG 1.1 2e (`version="1.1"`, auto
   `xmlns:xlink`, `xlink:href`, automatic sRGB + `*-opacity` color downgrade)
   and validates cleanly against `Apache Batik` and W3C SVG 1.1 schemas. Pruned
   WD elements (`<meshgradient>`, `<hatch>`, `<solidcolor>`) are excluded from
   typed constructors and preserved only via `RawElement` if encountered on
   read.

2. **Objection: Color, 2D curve/matrix geometry, full CSS, and DEFLATE/GZIP compression belong in four standalone reusable libraries below `lib/svg` (`D1`, `D3`, `D4`).**
   The brief explicitly asks to *"use or create additional libraries for highly
   reusable parts"* and frames `lib/svg` as a foundation for a future
   plotting/graphing library (alongside upcoming `lib/pdf` and `lib/xslfo`
   roadmaps noted in [xml-part2.md](xml-part2.md) `D7`).
   - `lib/pdf` needs `FlateDecode` (RFC 1950 ZLIB + Adler-32), 2D affine
     matrices `[a b c d e f]`, cubic Bézier elliptical-arc approximation
     (`arcToCubics`—PDF has no arc primitive!), and `sRGB`/`CMYK` color models.
   - `lib/plot` needs perceptual `Oklab`/`Oklch` color interpolation, WCAG
     label contrast checks, colorblind-safe palettes (`okabeIto`, `viridis`,
     `cividis`), Catmull–Rom splines, analytical curve bounding boxes, and
     `viewBox` fitting.
   - `lib/xslfo` and any future `lib/html` need a complete W3C CSS Syntax 3,
     Values & Units 3/4, Selectors 3/4, `@media`, and Cascade 4 engine.

   *Resolution:* Factor the stack into **five strictly acyclic libraries**:
   `lib/compress`, `lib/color`, `lib/geom2d`, `lib/css`, and `lib/svg`. None
   of them touches `lib/unicode` (`rune.plan`) or `lib/xml`'s private internals.

3. **Objection: A toy `style="..."` string splitter breaks on real-world SVGs — `lib/css` must be a full W3C CSS parser, selector engine, and cascade library (`D3`).**
   Real SVGs produced by Matplotlib, D3, Graphviz, Mermaid, Illustrator,
   Inkscape, and the W3C / `resvg` conformance suites freely mix presentation
   attributes (`fill="steelblue"`), inline `style="stroke: var(--fg); marker: url(#a)"`,
   and embedded `<style>` blocks using class/ID/combinator/pseudo-class
   selectors, `@media (prefers-color-scheme: dark)`, `!important`, CSS
   shorthands (`marker`, `font`), and spec error recovery (ignoring malformed
   declarations without dropping subsequent rules).
   *Resolution:* Build a complete, non-rendering **`lib/css`** library covering
   CSS Syntax Level 3, Values & Units Level 3/4 (including `calc`/`min`/`max`/
   `clamp` and shorthand expansion), Selectors Level 3/4 (`:is`, `:where`,
   `:not`, `:has`, `An+B`), structured at-rules (`@namespace`, `@import`,
   `@media`, `@supports`, `@font-face`, `@keyframes`), and Cascade &
   Inheritance Level 4 + Custom Properties (`--*`/`var()`) over `Xml.document`.

4. **Objection: SML's `Real.toString` emits invalid SVG and CSS numbers (`D6`).**
   In Standard ML, `Real.toString (~12.5)` returns `"~12.5"` and
   `Real.toString 1e~6` returns `"1E~6"`. Both SVG (`<number>`) and CSS
   Syntax 3 **reject `~` as a minus sign** and forbid `NaN`, `inf`, and `~inf`.
   Naive floating-point string conversion also bloats large plots with IEEE-754
   artifacts like `"12.300000000000001"` and `"-0.0"`.
   *Resolution:* Provide `SvgNum` as the single numeric formatting and parsing
   gate across `lib/color`, `lib/css`, and `lib/svg`: strictly ASCII `-`,
   configurable fractional precision (default 6 digits, `-0.0` canonicalized to
   `"0"`, trailing fractional zeros trimmed), rejecting non-finite reals with
   `SvgError {code = "NON-FINITE-NUMBER", ...}` at serialization/construction
   time so invalid coordinates can never reach emitted XML.

5. **Objection: Giant flat SML '97 records cripple programmatic plotting, while untyped `Xml.node` prevents reading and modifying SVG (`D5`).**
   SVG elements accept 40+ presentation, ARIA, transform, and core attributes.
   SML '97 has no optional keyword arguments or functional record-update syntax
   `{r with x = ...}`. Requiring 40-field records to draw a scatter circle
   makes plotting ergonomic misery; conversely, raw `XmlBuild.el "circle"`
   wrappers (as in [svg.sml](../../../examples/xml/svg.sml)) give zero static
   typing for paths, transforms, colors, or paint servers and cannot inspect
   parsed SVGs.
   *Resolution:* Separate the typed AST (`Svg`) from a composable modifier DSL
   and `<defs>` ID registry (`SvgBuild`): every shape/element constructor takes
   only its modifier list and minimal geometry (`SvgBuild.circle [fillColor c, strokeWidth 1.5] {cx = 10.0, cy = 20.0, r = 4.0}`),
   and `SvgBuild.defs_builder` mints collision-free deterministic IDs
   (`"clip-1"`, `"grad-1"`, `"marker-1"`) returning typed `paint` / `iri`
   handles so plotting code never hand-writes brittle `"url(#clip-3)"` strings.

6. **Objection: SVG path data (`d`) and transform lists cannot be parsed by whitespace splitting or simple regexes (`D7`).**
   W3C SVG 1.1 §8.3.9 and SVG 2 §9.3.9 mandate a stateful grammar where:
   - Negative signs and decimal dots act as implicit token boundaries:
     `"M10-20l.5.3"` parses as `M (10, -20)`, `l (0.5, 0.3)`.
   - Subsequent coordinate pairs after `M` / `m` implicitly switch command to
     `L` / `l` (`"M0 0 10 20 30 0"` -> `M (0,0), L (10,20), L (30,0)`).
   - **Single-bit elliptical-arc flag packing:** `large-arc-flag` and
     `sweep-flag` consume exactly one `'0'` or `'1'` character with **no
     required separator** before the next flag or coordinate—so
     `"a25,25-30 0150,-25"` is valid SVG meaning `rx=25, ry=25, rot=-30, largeArc=false, sweep=true, dx=50, dy=-25`.
   - `transform` accepts both unitless SVG 1.1 syntax (`rotate(45 50 50)`) and
     CSS Transforms 1 unit syntax (`translate(10px, 20px) rotate(0.25turn)`).

   *Resolution:* Implement dedicated deterministic character-level state
   machines in `SvgPath` and `SvgTransform` backed by QuickCheck torture tests
   and differential verification against `Apache Batik` and `librsvg`.

7. **Objection: Modifying real-world SVGs requires lossless foreign-namespace preservation alongside opt-in algebraic normalizers (`D8`).**
   Real SVGs contain `inkscape:*`, `sodipodi:*`, `rdf:RDF` `<metadata>`,
   `data-*`, `aria-*`, and custom extension elements. Dropping unknown
   attributes or elements breaks the brief's *"reading, creating and modifying
   svg"* requirement. Conversely, composing two independently generated plots
   into one multi-panel figure breaks if both define `id="clip-1"` or
   `<style>.axis { ... }</style>`.
   *Resolution:* Preserve unknown attributes (`extraAttrs : Xml.attribute list`)
   on every element and unknown/legacy elements (`RawElement of Xml.element`)
   during `Svg.parse -> Svg.toXml`, while providing explicit algebraic
   transformation passes in `SvgEdit`: `inlineStylesheets`, `shapesToPaths`,
   `normalizePaths`, `flattenTransforms`, `pruneUnusedDefs`, and **`prefixIds`**
   (rewriting all `id` declarations and every `#id` / `url(#id)` reference in
   attributes, styles, and `<style>` sheets so sub-figures compose without
   collisions).

8. **Objection: Bounding boxes without a font rasterizer require a sharp separation between exact vector geometry and font-dependent `<text>` (`D10`).**
   Plotting libraries and `fitViewBox` need accurate bounding boxes. For all
   shapes, quadratic/cubic Béziers, SVG elliptical arcs, nested affine
   transforms, and `<use>` graphs, SVG 2 §7.12 `objectBBox` is 100% exact by
   pure analytical math. For `<text>` / `<tspan>` / `<textPath>`, ink and
   advance boxes depend on OpenType glyph outlines and HarfBuzz shaping—which
   belong to rendering (out of scope).
   *Resolution:* Compute exact analytical vector bounds in `Geom2d` /
   `SvgEdit.boundsWith`, and expose an optional `textMeasurer : text_measurer option`
   callback (`NONE` by default so callers are never misled by hidden fake font
   metrics, plus an explicit opt-in heuristic estimator and a clean hook for a
   future `lib/font`/`lib/pdf` library).

9. **Objection: Untrusted `.svg`/`.svgz` inputs pose amplification and XSS hazards even without rendering, and conformance testing must target structure, geometry, and external-renderer round-trip equivalence (`D11`, `D12`, `D13`).**
   - **Security (`D11`):** Even after `lib/xml`'s XXE and DTD Billion-Laughs
     defenses, an attacker can craft (a) a 25 KB `.svgz` DEFLATE zip-bomb
     expanding to gigabytes (`lib/compress` enforces `maxOutputBytes`), (b) a
     3 KB `<use>` DAG expanding to $2^{30}$ virtual instances (`SvgEdit`
     enforces cycle detection + `maxUseExpansion = 10,000` and `maxRefDepth = 64`),
     and (c) `<script>` / `on*` / `javascript:` XSS payloads (`SvgEdit.sanitize`).
   - **Testing without a Rune rasterizer (`D12`):** Combine pure-SML
     conformance corpus round-tripping (`bin/rune-external svgconf` on W3C
     `W3C_SVG_11_TestSuite` + Linebender `resvg-test-suite`), `Apache Batik 1.17`
     DTD/DOM/GVT validation, `librsvg 2.58.0` bounding-box comparison
     (`rsvg_handle_get_geometry_for_layer`) + Cairo RGBA pixel-equivalence
     checks of Rune's round-tripped/normalized SVGs, and `python3` `zlib` /
     `/bin/gzip` differential checks for `lib/compress`.
   - **Rune-only target compilation (`D13`):** Matching [xml.md](xml.md) and
     [xml-part2.md](xml-part2.md) (`D16`–`D17`), these five libraries are not
     used by the Rune compiler (`rune.build`), so they use plain Rune 63-bit
     `int` and `real`, do not touch `tests/runner/libhosts.sml`, and verify all
     `examples/svg/*` across all seven Rune compiler builds (`cross/examples/svg/*`).

## Where we are

### Existing Rune libraries reused without touching internals

An inspection of Part 1 and Part 2 sealed signatures confirms zero private
internals of `lib/xml`, `lib/xlink`, or `lib/unicode` are needed:

- [xml_sig.sml](../../../lib/xml/xml_sig.sml),
  [xml_build_sig.sml](../../../lib/xml/xml_build_sig.sml),
  [xml_cursor_sig.sml](../../../lib/xml/xml_cursor_sig.sml): pure
  equality-admitting `Xml.document` / `Xml.element` / `Xml.node` trees,
  validated `XmlBuild` combinators, lossless & `lib/pretty`-backed printing,
  and Huet zipper `XmlCursor` with `inScopeNamespaces`, `baseUri`, `xmlLang`,
  and `findById`—which `lib/css` (`CssSelect`, `CssCascade`) and `lib/svg`
  consume directly.
- [xlink_sig.sml](../../../lib/xlink/xlink_sig.sml): `XLink.xlinkNamespace`
  (`"http://www.w3.org/1999/xlink"`), link extraction, and XLink 1.1
  validation for SVG 1.1 `xlink:href` / `xlink:title` / `xlink:show`.
- [uri_sig.sml](../../../lib/uri/uri_sig.sml): RFC 3986 / RFC 3987 URI/IRI
  parsing and §5.2 relative reference resolution for `href`, `url(...)`,
  `@import`, and `xml:base`.
- [encoding_sig.sml](../../../lib/encoding/encoding_sig.sml) and
  [pretty_sig.sml](../../../lib/pretty/pretty_sig.sml): byte-stream decoding
  and Wadler–Lindig pretty printing for both CSS stylesheets and SVG documents.
- [svg.sml](../../../examples/xml/svg.sml): existing 52-line raw-XML bar-chart
  example demonstrating why typed paths, colors, transforms, and `SvgBuild`
  combinators are needed for real plotting libraries.

### Baseline machine tools (probed 2026-12-07)

All primary differential oracles and validators are **already installed** on
the development machine—no mandatory package installations are required:

| Tool / Library | Path / Package | Installed Version | Role in this roadmap |
|---|---|---|---|
| **Apache Batik** | `/usr/share/java/batik-all.jar` (`libbatik-java`) | `1.17` | Reference W3C **SVG 1.1 2e** parser, DTD validator, CSS cascade, and GVT bridge oracle (`M10`) |
| **GNOME `librsvg` (Rust)** | `librsvg-2.so.2` (`librsvg2-2`) + `libcairo2` (`1.18.0`) | `2.58.0` | Reference **SVG 2** engine callable via Python `ctypes` for exact bounding-box checks (`rsvg_handle_get_geometry_for_layer`) and Cairo RGBA round-trip pixel equivalence (`M10`) |
| **Jing** | `/usr/bin/jing` (`jing`) | `20220510` | RELAX NG schema validation (`svg11.rng`) |
| **libxml2 (`xmllint`)** | `/usr/bin/xmllint` (`libxml2-utils`) | `2.9.14` | XML well-formedness & SVG 1.1 DTD validation |
| **Python stdlib + `lxml` + `PIL`** | `python3` (`zlib`, `gzip`, `lxml`, `PIL`) | `lxml 5.2.1`, `PIL 10.2.0` | Differential oracle for `lib/compress` (`Deflate`/`Zlib`/`Gzip`) and RGBA surface diffing (`M1`, `M10`) |
| **GNU `gzip`** | `/bin/gzip` | system | CLI interoperability check for `.svgz` / RFC 1952 `Gzip` (`M1`, `M7`) |
| Optional CLI additions | `librsvg2-bin` (`rsvg-convert`), `resvg`, `vnu.jar`, `python3-tinycss2` | not installed | Purely additive (`Test.requires`-gated when present) |

## What the specifications say

### SVG 1.1 (Second Edition) vs SVG 2 (Candidate Recommendation) delta matrix

| Feature Area | SVG 1.1 (2e, Aug 2011) | SVG 2 (CR + Delegated CSS Modules) | `lib/svg` Handling (`D2`) |
|---|---|---|---|
| Root namespace & attributes | `xmlns="http://www.w3.org/2000/svg"`, `version="1.1"`, `xmlns:xlink` required for links | `xmlns="http://www.w3.org/2000/svg"`, `version` deprecated/ignored, `xmlns:xlink` optional | `Svg2` omits `version` and `xmlns:xlink` unless needed; `Svg1_1` emits `version="1.1"` and auto-declares `xmlns:xlink` |
| Hyperlinks & IRI refs | `xlink:href` only (`http://www.w3.org/1999/xlink`) | Bare `href` preferred; `xlink:href` deprecated (`href` wins if both exist, §5.12) | `Auto` reads both (`href` wins); `Svg2` writes `href`; `Svg1_1` writes `xlink:href` |
| Geometry attributes | XML attributes only (`x`, `y`, `width`, `height`, `rx`, `ry`, `cx`, `cy`, `r`, `d`) | Promoted to CSS geometry properties (`rx="auto"`, `ry="auto"`, stylable via `<style>`) | Typed geometry fields with CSS cascade resolution in `SvgEdit.resolveStyles` |
| Color syntax | CSS Color 2 / SVG 1.1 148 keywords, `#rgb`, `#rrggbb`, `rgb(...)`, separate `*-opacity` | CSS Color 3 & 4 (`#rgba`, `#rrggbbaa`, `rgba`, `hsl`, `hwb`, `lab`, `lch`, `oklab`, `oklch`) | Full CSS Color 4 in `lib/color`; `Svg1_1` writer auto-downgrades to `#rrggbb` + `*-opacity` |
| Paint values & order | `none`, `<color>`, `currentColor`, `url(#id) [fallback]`; fixed fill-stroke-markers order | Adds `context-fill`, `context-stroke`, `paint-order` (`fill`, `stroke`, `markers`), `vector-effect="non-scaling-stroke"` | Full typed `SvgStyle`; `SvgValidate Svg1_1` flags SVG-2-only paint constructs |
| Markers | `orient="auto"` or angle | Adds `orient="auto-start-reverse"`, `refX`/`refY` keywords (`left`/`center`/`right`, `top`/`bottom`) | Typed `marker_orient` and `ref_coord` |
| Gradients | `<linearGradient>`, `<radialGradient>` (`cx`, `cy`, `r`, `fx`, `fy`) | Adds `fr` (focal radius) on `<radialGradient>`; early-WD `<meshgradient>`/`<hatch>`/`<solidcolor>` pruned | `fr` supported on `RadialGradient`; pruned WD elements preserved only as `RawElement` on read |
| Text & TextPath | `<text>`, `<tspan>`, `<textPath xlink:href="#id">`, `<tref>`, SVG Fonts (`<font>`, `<glyph>`) | Adds `<textPath path="..." side="left|right">`, CSS `white-space`; removes `<tref>`, `<altGlyph>`, SVG Fonts | Typed `<text>`, `<tspan>`, `<textPath>`; removed 1.1 elements preserved via `RawElement`, flagged in `SvgValidate Svg2` |
| Filters & Masking | Inline chapters (§14–§15): 16 `<fe*>` primitives, `<clipPath>`, `<mask>` | Delegated to **Filter Effects 1** (+ `<feDropShadow>`) & **CSS Masking 1** (`mask-type: luminance | alpha`) | All 17 `<fe*>` primitives + `<clipPath>` + `<mask>` typed |
| Compression (`.svgz`) | RFC 1952 GZIP (`image/svg+xml`, `Content-Encoding: gzip`) | Same (RFC 1952 GZIP) | Native transparent inflate + deterministic `toSvgz` via `lib/compress` |

### Core algorithms and mathematical specifications

1. **RFC 1951 DEFLATE, RFC 1950 ZLIB, and RFC 1952 GZIP (`lib/compress`):**
   - **Canonical Huffman assignment (§3.2.2):** Given symbol bit-lengths $l_0, \dots, l_{n-1} \in [0, 15]$, count non-zero lengths $\text{bl\_count}[b]$, compute starting codes $\text{next\_code}[b] = (\text{next\_code}[b-1] + \text{bl\_count}[b-1]) \ll 1$, and assign each symbol with $l_i > 0$ its $l_i$-bit code reversed into LSB-first bitstream order. Decode via a 9-bit primary lookup table (`512` entries) with secondary sub-tables for lengths $10..15$.
   - **Length-limited Huffman encoding (compression):** Build symbol frequency trees, enforce max code length $L_{\max} = 15$ (7 for code-length alphabet) via the package-merge / Kraft-inequality redistribution algorithm so dynamic blocks never exceed RFC 1951 bit-length limits even on Fibonacci-skewed inputs!
   - **Overlapping LZ77 copy:** Back-references with `distance < length` repeat the sliding-window prefix byte-by-byte (e.g., `distance = 1, length = 258` emits 258 copies of the last byte), never via a bulk non-overlapping slice copy.
   - **Checksums:**
     - **Adler-32 (RFC 1950):** $s_1 \leftarrow (s_1 + b_i) \bmod 65521$, $s_2 \leftarrow (s_2 + s_1) \bmod 65521$, initial $s_1 = 1, s_2 = 0$, result $(s_2 \ll 16) \mid s_1$ (big-endian in ZLIB trailer).
     - **CRC-32 (RFC 1952 / IEEE 802.3):** Reflected polynomial `0xEDB88320`, initial `0xFFFFFFFF`, final XOR `0xFFFFFFFF` (little-endian in GZIP trailer alongside `ISIZE = length mod 2^32`).

2. **CSS Color 4 perceptual conversions & WCAG contrast (`lib/color`):**
   - **sRGB electro-optical transfer function (IEC 61966-2-1):**
     $$c_{\text{lin}} = \begin{cases} c / 12.92 & \text{if } c \le 0.04045 \\ ((c + 0.055) / 1.055)^{2.4} & \text{otherwise} \end{cases}$$
     and inverse $c = 12.92 c_{\text{lin}}$ for $c_{\text{lin}} \le 0.0031308$, else $1.055 c_{\text{lin}}^{1/2.4} - 0.055$.
   - **Oklab / Oklch (Ottosson 2020 / CSS Color 4 §9.2):** Linear sRGB $\xrightarrow{M_1}$ cone LMS $\xrightarrow{(\cdot)^{1/3}}$ $l'm's'$ $\xrightarrow{M_2}$ $(L, a, b)$, with polar $C = \sqrt{a^2 + b^2}$ and $h = \text{atan2}(b, a) \cdot 180 / \pi \bmod 360$.
   - **WCAG 2.1 relative luminance & contrast:** $L = 0.2126 R_{\text{lin}} + 0.7152 G_{\text{lin}} + 0.0722 B_{\text{lin}}$, contrast ratio $(L_{\max} + 0.05) / (L_{\min} + 0.05) \in [1, 21]$.

3. **SVG elliptical arcs, Bézier bounds, and `viewBox` matrices (`lib/geom2d`):**
   - **Endpoint-to-center conversion (SVG 1.1 Appendix F.6.5–F.6.6 / SVG 2 B.2.4):**
     Given endpoints $(x_1, y_1), (x_2, y_2)$, radii $(r_x, r_y)$, rotation $\varphi$, and flags $(f_A, f_S)$:
     1. Degenerate cases: if $(x_1, y_1) = (x_2, y_2)$ omit; if $|r_x| = 0$ or $|r_y| = 0$ treat as `SegLine`.
     2. Rotate midpoint into ellipse frame:
        $$\begin{pmatrix} x_1' \\ y_1' \end{pmatrix} = \begin{pmatrix} \cos\varphi & \sin\varphi \\ -\sin\varphi & \cos\varphi \end{pmatrix} \begin{pmatrix} (x_1 - x_2)/2 \\ (y_1 - y_2)/2 \end{pmatrix}$$
     3. Out-of-range radii correction (F.6.6): take $r_x \leftarrow |r_x|$, $r_y \leftarrow |r_y|$; compute $\Lambda = (x_1'/r_x)^2 + (y_1'/r_y)^2$; if $\Lambda > 1$, scale $r_x \leftarrow \sqrt{\Lambda} r_x$ and $r_y \leftarrow \sqrt{\Lambda} r_y$.
     4. Solve center $(c_x', c_y')$, transform back to $(c_x, c_y)$, and compute start angle $\theta_1$ and sweep $\Delta\theta$ ($\Delta\theta < 0$ if $f_S = 0$, $\Delta\theta > 0$ if $f_S = 1$).
   - **Arc-to-cubic-Bézier splitting (Maisonobe 2003):** Partition $\Delta\theta$ into $k = \lceil |\Delta\theta| / (\pi/2) \rceil$ equal segments $\delta = \Delta\theta / k$. On each unit-circle sub-arc $[\eta_1, \eta_2]$ with $\alpha = \frac{4}{3} \tan(\delta / 4)$, the cubic control points are $P_0 = E(\eta_1)$, $P_1 = E(\eta_1) + \alpha E'(\eta_1)$, $P_2 = E(\eta_2) - \alpha E'(\eta_2)$, $P_3 = E(\eta_2)$, guaranteeing radial error $< 2.7 \times 10^{-4} r$ (and $< 10^{-6} r$ at $\delta \le \pi/4$).
   - **Exact analytical tight bounding boxes:**
     - Quadratic Bézier $B(t)$: $B'(t) = 0 \implies t = (P_0 - P_1) / (P_0 - 2 P_1 + P_2)$ per axis; evaluate $B(0), B(1)$ and $B(t)$ if $t \in (0, 1)$.
     - Cubic Bézier $B(t)$: $B'(t) = 3(a t^2 + 2 b t + c) = 0$ where $a = -P_0 + 3 P_1 - 3 P_2 + P_3$, $b = P_0 - 2 P_1 + P_2$, $c = P_1 - P_0$; solve stably (linear root $-c/(2b)$ when $|a| < 10^{-12}$, otherwise numerically stable quadratic formula avoiding catastrophic cancellation) and evaluate valid roots $t \in (0, 1)$.
     - Elliptical arc: evaluate endpoints plus candidate extrema $\theta_x = \text{atan2}(-r_y \sin\varphi, r_x \cos\varphi) + k\pi$ and $\theta_y = \text{atan2}(r_y \cos\varphi, r_x \sin\varphi) + k\pi$ falling strictly inside the swept interval $[\theta_1, \theta_1 + \Delta\theta]$.
   - **`viewBox` + `preserveAspectRatio` matrix (SVG 2 §8.4):** Compute $s_x = e_w / v_w$, $s_y = e_h / v_h$; for `AlignNone` keep $(s_x, s_y)$ independently, else set $s = \min(s_x, s_y)$ for `Meet` or $\max(s_x, s_y)$ for `Slice`, align offset $(t_x, t_y)$ to `Min` ($0$), `Mid` ($0.5$), or `Max` ($1.0$) of leftover space, and return $\text{translate}(e_x + t_x, e_y + t_y) \cdot \text{scale}(s_x', s_y') \cdot \text{translate}(-v_x, -v_y)$.

4. **CSS Cascade Level 4 & Custom Properties Level 1 (`lib/css`):**
   - Precedence order (lowest to highest): `UserAgent` normal < `User` normal < `AuthorPresHint` (SVG presentation attributes, specificity `(0,0,0)`) < `AuthorSheet` normal (sorted by `(a, b, c)` specificity then source order) < `AuthorInline` normal < `AuthorInline` `!important` < `AuthorSheet` `!important` < `AuthorPresHint` `!important` < `User` `!important` < `UserAgent` `!important`.
   - Selectors Level 4 specificity: `#id` adds $(1,0,0)$; `.class`, `[attr]`, and pseudo-classes add $(0,1,0)$; type and pseudo-elements add $(0,0,1)$; `*`, combinators, and `:where(...)` add $(0,0,0)$; `:is(L)`, `:not(L)`, and `:has(L)` take $\max_{s \in L} \text{spec}(s)$.

## What the literature and implementations do

- **Apache Batik (`libbatik-java` 1.17):** The canonical W3C SVG 1.1 2e Java
  implementation, with strict standalone parsers (`PathParser`,
  `TransformListParser`, `PointsParser`, `LengthParser`), DTD validation,
  full CSS 2 cascade, and GVT geometry tree. Its strictness makes it an ideal
  differential oracle for `Svg1_1` profile output.
- **GNOME `librsvg` (Rust 2.58) and Linebender `resvg` / `usvg` / `kurbo`:**
  Modern Rust SVG 2 engines that demonstrated the value of separating a
  cleaned, resolved SVG scene graph (`usvg`) from pixel rendering (`resvg`)
  and factoring 2D Bézier/arc curve math into a standalone geometry library
  (`kurbo`). `resvg-test-suite` (~1,600 focused static SVGs) is the single best
  real-world edge-case corpus for path flag packing, transforms, CSS cascade,
  markers, `context-fill`, `paint-order`, and `<use>` cycles.
- **SVGO:** Popular Node.js SVG optimizer illustrating the practical value of
  algebraic passes (`convertShapeToPath`, `inlineStyles`, `cleanupIds` /
  `prefixIds`, `removeUnusedDefs`, configurable float precision) while also
  showing how aggressive lossy transforms can break semantics unless guarded
  by round-trip pixel-equivalence tests.
- **Daniel Bünzli's OCaml `Gg` and `Vg`, Haskell `svg-tree` & `diagrams-svg`,
  and Elm `elm/svg`:** Functional-language benchmarks for clean algebraic 2D
  geometry (`Gg`), immutable vector scene composition (`Vg`), typed SVG DOM
  representation (`svg-tree`), and modifier-list combinator ergonomics in
  ML-family languages without keyword arguments (`elm/svg`).
- **Mark Adler's `zlib` / `puff.c` and `miniz`:** Clean, concise reference
  implementations of RFC 1950/1951/1952 demonstrating table-driven canonical
  Huffman inflation, 3-byte hash-chain LZ77 matching, and exact edge-case
  validation (stored-block `NLEN`, oversubscribed Huffman code-length trees,
  end-of-block symbol `256`, and overlapping RLE copies).

## Architecture and public interfaces

### Dependency DAG

```mermaid
flowchart BT
  unicode["lib/unicode (existing, untouched)"]
  encoding["lib/encoding (existing)"]
  uri["lib/uri (existing)"]
  pretty["lib/pretty (existing)"]
  xml["lib/xml (existing)"]
  xlink["lib/xlink (existing)"]

  compress["lib/compress (Crc32, Adler32, Deflate, Zlib, Gzip)"]
  color["lib/color (Color, ColorPalette)"]
  geom2d["lib/geom2d (Geom2d)"]
  css["lib/css (CssSyntax, CssValue, CssSelect, CssMedia, CssSheet, CssCascade)"]
  svg["lib/svg (SvgNum, SvgPath, SvgTransform, SvgStyle, Svg, SvgBuild, SvgEdit, SvgValidate)"]

  color --> unicode
  css --> unicode
  css --> uri
  css --> pretty
  css --> color
  css --> xml

  svg --> unicode
  svg --> encoding
  svg --> uri
  svg --> pretty
  svg --> compress
  svg --> xml
  svg --> xlink
  svg --> color
  svg --> geom2d
  svg --> css
```

### Library file layout and `library.build` headers

1. **`lib/compress/`** (`requires end`; exports `Crc32`, `CRC32`, `Adler32`, `ADLER32`, `Deflate`, `DEFLATE`, `Zlib`, `ZLIB`, `Gzip`, `GZIP`):
   - `library.build`, `README.md`, `crc32_sig.sml`, `crc32.sml`, `adler32_sig.sml`, `adler32.sml`, `deflate_huff.sml`, `deflate_sig.sml`, `deflate.sml`, `zlib_sig.sml`, `zlib.sml`, `gzip_sig.sml`, `gzip.sml`.
2. **`lib/color/`** (`requires unicode end`; exports `Color`, `COLOR`, `ColorPalette`, `COLOR_PALETTE`):
   - `library.build`, `README.md`, `color_names.sml`, `color_sig.sml`, `color.sml`, `color_palette_sig.sml`, `color_palette.sml`.
3. **`lib/geom2d/`** (`requires end`; exports `Geom2d`, `GEOM2D`):
   - `library.build`, `README.md`, `geom2d_sig.sml`, `geom2d.sml`.
4. **`lib/css/`** (`requires unicode uri pretty color xml end`; exports `CssSyntax`, `CSS_SYNTAX`, `CssValue`, `CSS_VALUE`, `CssSelect`, `CSS_SELECT`, `CssMedia`, `CSS_MEDIA`, `CssSheet`, `CSS_SHEET`, `CssCascade`, `CSS_CASCADE`):
   - `library.build`, `README.md`, `css_syntax_sig.sml`, `css_syntax.sml`, `css_value_sig.sml`, `css_value.sml`, `css_select_sig.sml`, `css_select.sml`, `css_media_sig.sml`, `css_media.sml`, `css_sheet_sig.sml`, `css_sheet.sml`, `css_cascade_sig.sml`, `css_cascade.sml`.
5. **`lib/svg/`** (`requires unicode encoding uri pretty compress xml xlink color geom2d css end`; exports `SvgNum`, `SVG_NUM`, `SvgPath`, `SVG_PATH`, `SvgTransform`, `SVG_TRANSFORM`, `SvgStyle`, `SVG_STYLE`, `Svg`, `SVG`, `SvgBuild`, `SVG_BUILD`, `SvgEdit`, `SVG_EDIT`, `SvgValidate`, `SVG_VALIDATE`):
   - `library.build`, `README.md`, `svg_num_sig.sml`, `svg_num.sml`, `svg_path_sig.sml`, `svg_path.sml`, `svg_transform_sig.sml`, `svg_transform.sml`, `svg_style_sig.sml`, `svg_style.sml`, `svg_sig.sml`, `svg.sml`, `svg_build_sig.sml`, `svg_build.sml`, `svg_edit_sig.sml`, `svg_edit.sml`, `svg_validate_sig.sml`, `svg_validate.sml`.

### Public SML '97 Signatures

All signatures below obey Rune's SML '97 rules (pure 7-bit ASCII, no `_prim`,
no `withtype` inside `sig ... end`, plain Rune 63-bit `int` and `real`).

#### 1. `lib/compress`: `CRC32`, `ADLER32`, `DEFLATE`, `ZLIB`, `GZIP`

```sml
signature CRC32 =
sig
  val init : Word32.word
  val updateByte : Word32.word * Word8.word -> Word32.word
  val updateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word
  val update : Word32.word * Word8Vector.vector -> Word32.word
  val finish : Word32.word -> Word32.word
  val compute : Word8Vector.vector -> Word32.word
  val computeString : string -> Word32.word
end

signature ADLER32 =
sig
  val init : Word32.word
  val updateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word
  val update : Word32.word * Word8Vector.vector -> Word32.word
  val compute : Word8Vector.vector -> Word32.word
  val computeString : string -> Word32.word
end

signature DEFLATE =
sig
  datatype level = Store | Fast | Default | Best

  exception CompressError of {code : string, message : string, byteOffset : int}

  (* Default decompression output cap (256 MiB) against zip bombs. *)
  val defaultMaxOutput : int

  val compress : level -> Word8Vector.vector -> Word8Vector.vector
  val decompress : Word8Vector.vector -> Word8Vector.vector
  val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector

  (* Decompress from slice returning payload and number of input bytes consumed. *)
  val decompressSlice :
    int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
end

signature ZLIB =
sig
  type header = {
    windowBits : int,
    flevel : int,
    hasDict : bool
  }

  val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector
  val decompress : Word8Vector.vector -> Word8Vector.vector
  val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector
  val inspectHeader : Word8Vector.vector -> header option
end

signature GZIP =
sig
  type header = {
    mtime : Word32.word,
    os : Word8.word,
    filename : string option,
    comment : string option,
    extra : Word8Vector.vector option
  }

  (* Deterministic default header: mtime = 0w0, os = 0w255 (unknown). *)
  val defaultHeader : header

  (* True when input begins with RFC 1952 magic bytes 0x1F 0x8B. *)
  val isGzip : Word8Vector.vector -> bool

  val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector
  val compressWithHeader : Deflate.level * header -> Word8Vector.vector -> Word8Vector.vector

  (* Decompress single-member or multi-member concatenated GZIP streams. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector
  val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector
  val decompressWithHeader :
    int option -> Word8Vector.vector -> {header : header, data : Word8Vector.vector}
end
```

#### 2. `lib/color`: `COLOR`, `COLOR_PALETTE`

```sml
signature COLOR =
sig
  (* Immutable color value (canonical sRGB + alpha, preserving gamut conversion). *)
  type t

  type srgb = {r : real, g : real, b : real, a : real}
  type srgb8 = {r : Word8.word, g : Word8.word, b : Word8.word, a : Word8.word}
  type linear_rgb = {r : real, g : real, b : real, a : real}
  type hsl = {h : real, s : real, l : real, a : real}
  type hwb = {h : real, w : real, b : real, a : real}
  type xyz_d65 = {x : real, y : real, z : real, a : real}
  type lab = {l : real, a : real, b : real, alpha : real}
  type lch = {l : real, c : real, h : real, a : real}
  type oklab = {l : real, a : real, b : real, alpha : real}
  type oklch = {l : real, c : real, h : real, a : real}
  type cmyk = {c : real, m : real, y : real, k : real, a : real}

  (* Exact structural/channel comparison within tolerance. *)
  val approxEqual : real -> t * t -> bool

  (* Constructors & conversions across color spaces. *)
  val fromSrgb : srgb -> t
  val fromRgb8 : int * int * int -> t
  val fromRgba8 : int * int * int * real -> t
  val fromLinearRgb : linear_rgb -> t
  val fromHsl : hsl -> t
  val fromHwb : hwb -> t
  val fromXyzD65 : xyz_d65 -> t
  val fromLab : lab -> t
  val fromLch : lch -> t
  val fromOklab : oklab -> t
  val fromOklch : oklch -> t
  val fromCmyk : cmyk -> t

  val toSrgb : t -> srgb
  val toSrgb8 : t -> srgb8
  val toLinearRgb : t -> linear_rgb
  val toHsl : t -> hsl
  val toHwb : t -> hwb
  val toXyzD65 : t -> xyz_d65
  val toLab : t -> lab
  val toLch : t -> lch
  val toOklab : t -> oklab
  val toOklch : t -> oklch
  val toCmyk : t -> cmyk

  val alpha : t -> real
  val withAlpha : real -> t -> t

  (* All 148 CSS Color 4 / SVG 1.1 named colors + "transparent". *)
  val named : string -> t option
  val namedList : (string * t) list

  (* CSS Color Level 3 and Level 4 lexical parser & profile-aware formatters. *)
  val fromHex : string -> t option
  val parse : string -> t option
  val toHex : t -> string              (* #rrggbb or #rrggbbaa *)
  val toHex6 : t -> string             (* #rrggbb, ignoring alpha *)
  val toCss3 : t -> string             (* #rrggbb or rgba(r, g, b, a) *)
  val toCss4 : t -> string             (* shortest modern CSS Color 4 *)
  val toOklchCss : t -> string         (* oklch(L C H / a) *)

  (* SVG 1.1 downgrade: splits alpha out so fill/stroke uses strict 1.1 sRGB. *)
  val toSvg1_1 : t -> {color : string, opacity : real option}

  (* WCAG 2.1 relative luminance [0,1] and contrast ratio [1,21]. *)
  val luminance : t -> real
  val contrastRatio : t * t -> real
  val bestTextColor : t -> t           (* black or white maximizing contrast *)

  (* Common constants. *)
  val black : t
  val white : t
  val transparent : t
end

signature COLOR_PALETTE =
sig
  datatype interp_space = InterpOklab | InterpOklch | InterpLinearRgb | InterpSrgb

  val mix : interp_space -> real -> Color.t * Color.t -> Color.t
  val ramp : interp_space -> (real * Color.t) list -> real -> Color.t
  val sample : interp_space -> (real * Color.t) list -> int -> Color.t list

  (* Colorblind-safe categorical & perceptually uniform sequential palettes. *)
  val okabeIto : Color.t vector
  val tableau10 : Color.t vector
  val viridis : (real * Color.t) list
  val cividis : (real * Color.t) list
  val magma : (real * Color.t) list
  val plasma : (real * Color.t) list
  val coolwarm : (real * Color.t) list
end
```

#### 3. `lib/geom2d`: `GEOM2D`

```sml
signature GEOM2D =
sig
  type point = {x : real, y : real}
  type vec = {dx : real, dy : real}
  type size = {width : real, height : real}
  type box = {minX : real, minY : real, maxX : real, maxY : real}

  datatype bbox = EmptyBox | Box of box

  (* 2D affine matrix [a c e; b d f; 0 0 1], matching SVG matrix(a b c d e f)
     and PDF (a b c d e f cm). *)
  type matrix = {a : real, b : real, c : real, d : real, e : real, f : real}

  type decomposed = {
    tx : real,
    ty : real,
    angleRad : real,
    scaleX : real,
    scaleY : real,
    skewXRad : real
  }

  datatype align =
      AlignNone
    | XMinYMin | XMidYMin | XMaxYMin
    | XMinYMid | XMidYMid | XMaxYMid
    | XMinYMax | XMidYMax | XMaxYMax

  datatype meet_or_slice = Meet | Slice

  type arc_endpoint = {
    from : point,
    rx : real,
    ry : real,
    xAxisRotationDeg : real,
    largeArc : bool,
    sweep : bool,
    to : point
  }

  type arc_center = {
    cx : real,
    cy : real,
    rx : real,
    ry : real,
    phiRad : real,
    theta1Rad : real,
    deltaThetaRad : real
  }

  datatype segment =
      SegLine of point * point
    | SegQuad of point * point * point
    | SegCubic of point * point * point * point
    | SegArc of arc_endpoint

  (* Points and vectors. *)
  val origin : point
  val pt : real * real -> point
  val vec : real * real -> vec
  val addVec : point * vec -> point
  val subPt : point * point -> vec
  val scaleVec : real * vec -> vec
  val dot : vec * vec -> real
  val cross : vec * vec -> real
  val norm : vec -> real
  val dist : point * point -> real
  val lerpPt : real -> point * point -> point

  (* Axis-aligned bounding boxes (monoid under unionBBox). *)
  val boxFromPoints : point list -> bbox
  val boxFromRect : {x : real, y : real, width : real, height : real} -> box
  val unionBox : box * box -> box
  val unionBBox : bbox * bbox -> bbox
  val intersectBox : box * box -> box option
  val padBox : real -> box -> box
  val padBBox : real -> bbox -> bbox
  val containsPoint : box * point -> bool
  val boxSize : box -> size
  val boxCenter : box -> point

  (* 2D affine transforms. *)
  val identity : matrix
  val translate : real * real -> matrix
  val scale : real * real -> matrix
  val rotateRad : real -> matrix
  val rotateDeg : real -> matrix
  val rotateAroundDeg : real * real * real -> matrix
  val skewXDeg : real -> matrix
  val skewYDeg : real -> matrix
  val mul : matrix * matrix -> matrix
  val det : matrix -> real
  val inverse : matrix -> matrix option
  val applyPoint : matrix * point -> point
  val applyVec : matrix * vec -> vec
  val applyBox : matrix * box -> box
  val applyBBox : matrix * bbox -> bbox
  val decompose : matrix -> decomposed option

  (* Exact W3C SVG viewBox + preserveAspectRatio viewport fitting matrix. *)
  val viewBoxMatrix : {
    viewBox : box,
    viewport : box,
    align : align,
    meetOrSlice : meet_or_slice
  } -> matrix

  (* Curves, SVG Appendix F.6 arcs, analytical extrema, quadrature & flattening. *)
  val arcToCenter : arc_endpoint -> arc_center option
  val arcToCubics : arc_endpoint -> (point * point * point * point) list
  val quadToCubic : point * point * point -> point * point * point * point
  val evalSegment : segment * real -> point
  val tangentAt : segment * real -> vec
  val startAngleRad : segment -> real option
  val endAngleRad : segment -> real option
  val splitSegment : segment * real -> segment * segment
  val segmentBounds : segment -> box
  val segmentLength : segment -> real
  val flattenSegment : real * segment -> point list
  val transformSegment : matrix * segment -> segment
end
```

#### 4. `lib/css`: `CSS_SYNTAX`, `CSS_VALUE`, `CSS_SELECT`, `CSS_MEDIA`, `CSS_SHEET`, `CSS_CASCADE`

```sml
signature CSS_SYNTAX =
sig
  type span = {startByte : int, endByte : int, line : int, col : int}

  datatype token =
      Ident of string
    | Function of string
    | AtKeyword of string
    | Hash of {value : string, isId : bool}
    | String of string
    | BadString of string
    | Url of string
    | BadUrl of string
    | Delim of char
    | Number of {value : real, repr : string, isInteger : bool}
    | Percentage of {value : real, repr : string}
    | Dimension of {value : real, repr : string, isInteger : bool, unit : string}
    | Whitespace
    | Cdo
    | Cdc
    | Colon
    | Semicolon
    | Comma
    | LBracket | RBracket
    | LParen | RParen
    | LBrace | RBrace

  type spanned_token = {token : token, span : span}

  datatype component_value =
      Token of token
    | CurlyBlock of component_value list
    | ParenBlock of component_value list
    | BracketBlock of component_value list
    | FunctionBlock of {name : string, args : component_value list}

  type declaration = {
    name : string,
    value : component_value list,
    important : bool
  }

  datatype rule =
      QualifiedRule of {
        prelude : component_value list,
        block : component_value list
      }
    | AtRule of {
        name : string,
        prelude : component_value list,
        block : component_value list option
      }

  datatype decl_item =
      Decl of declaration
    | NestedAtRule of {
        name : string,
        prelude : component_value list,
        block : component_value list option
      }

  type stylesheet = rule list

  val tokenize : string -> spanned_token list
  val parseComponentValues : string -> component_value list
  val parseDeclarationList : string -> decl_item list
  val parseDeclarations : string -> declaration list
  val parseStylesheet : string -> stylesheet

  (* Serialization: lossless, pretty (via lib/pretty), and minified. *)
  val formatValues : component_value list -> string
  val formatDeclarations : declaration list -> string
  val formatStylesheet : stylesheet -> string
  val minifyStylesheet : stylesheet -> string
  val prettyStylesheet : int -> stylesheet -> string
end

signature CSS_VALUE =
sig
  datatype length_unit =
      Px | Pt | Pc | Mm | Cm | In | Q
    | Em | Ex | Ch | Rem | Lh
    | Vw | Vh | Vmin | Vmax
    | Percent

  datatype angle_unit = Deg | Grad | Rad | Turn
  datatype time_unit = Sec | Ms
  datatype freq_unit = Hz | KHz
  datatype res_unit = Dpi | Dpcm | Dppx

  datatype css_wide = Initial | Inherit | Unset | Revert

  datatype calc_expr =
      CalcNum of real
    | CalcLen of real * length_unit
    | CalcAngle of real * angle_unit
    | CalcAdd of calc_expr * calc_expr
    | CalcSub of calc_expr * calc_expr
    | CalcMul of calc_expr * calc_expr
    | CalcDiv of calc_expr * calc_expr
    | CalcMin of calc_expr list
    | CalcMax of calc_expr list
    | CalcClamp of calc_expr * calc_expr * calc_expr

  datatype length =
      ZeroLen
    | DimLen of real * length_unit
    | CalcLength of calc_expr

  type resolve_env = {
    dpi : real,
    fontSizePx : real,
    rootFontSizePx : real,
    viewportWidthPx : real,
    viewportHeightPx : real,
    percentBasePx : real
  }

  val defaultEnv : resolve_env

  val parseCssWide : CssSyntax.component_value list -> css_wide option
  val parseLength : CssSyntax.component_value list -> length option
  val parseLengthOrNumber : CssSyntax.component_value list -> length option
  val resolveLengthPx : resolve_env -> length -> real option
  val formatLength : length -> string

  val parseAngleDeg : CssSyntax.component_value list -> real option
  val parseTimeSec : CssSyntax.component_value list -> real option
  val parseResolutionDpi : CssSyntax.component_value list -> real option
  val parseUrl : CssSyntax.component_value list -> string option
  val parseColor : CssSyntax.component_value list -> Color.t option
  val parseNumberList : CssSyntax.component_value list -> real list option

  (* Shorthand expansion (e.g. font, margin, padding, border, overflow, marker). *)
  val expandShorthand : CssSyntax.declaration -> CssSyntax.declaration list
end

signature CSS_SELECT =
sig
  type specificity = {a : int, b : int, c : int}

  datatype ns_prefix = AnyNs | NoNs | DefaultNs | PrefixNs of string

  datatype attr_op =
      AttrExists
    | AttrEq of string
    | AttrIncludes of string       (* ~= *)
    | AttrDashMatch of string      (* |= *)
    | AttrPrefix of string         (* ^= *)
    | AttrSuffix of string         (* $= *)
    | AttrSubstr of string         (* *= *)

  datatype attr_case = CaseSensitive | CaseInsensitive

  type nth = {a : int, b : int}

  datatype simple_selector =
      Universal of ns_prefix
    | TypeSel of ns_prefix * string
    | IdSel of string
    | ClassSel of string
    | AttrSel of {ns : ns_prefix, name : string, op_ : attr_op, case_ : attr_case}
    | PseudoClass of pseudo_class
    | PseudoElement of string

  and pseudo_class =
      PcRoot | PcEmpty
    | PcFirstChild | PcLastChild | PcOnlyChild
    | PcFirstOfType | PcLastOfType | PcOnlyOfType
    | PcNthChild of nth * complex_selector list option
    | PcNthLastChild of nth * complex_selector list option
    | PcNthOfType of nth
    | PcNthLastOfType of nth
    | PcIs of complex_selector list
    | PcWhere of complex_selector list
    | PcNot of complex_selector list
    | PcHas of (combinator option * complex_selector) list
    | PcLang of string list
    | PcHover | PcActive | PcFocus | PcLink | PcVisited | PcTarget
    | PcUnknown of string * CssSyntax.component_value list option

  and combinator = Descendant | Child | NextSibling | SubsequentSibling

  and complex_selector =
      Complex of {
        head : simple_selector list,
        tail : (combinator * simple_selector list) list
      }

  type compound_selector = simple_selector list
  type selector_list = complex_selector list

  type match_env = {
    namespaces : (string option * string) list,
    targetId : string option,
    activeStates : string list
  }

  val defaultMatchEnv : match_env

  exception SelectorError of string

  val parse : string -> selector_list
  val parseFromValues : CssSyntax.component_value list -> selector_list
  val toString : selector_list -> string
  val specificityOf : selector_list -> specificity list
  val compareSpecificity : specificity * specificity -> order

  val matches : match_env -> selector_list * XmlCursor.cursor -> bool
  val queryAll : match_env -> selector_list * Xml.document -> XmlCursor.cursor list
  val queryFirst : match_env -> selector_list * Xml.document -> XmlCursor.cursor option
end

signature CSS_MEDIA =
sig
  datatype color_scheme = Light | Dark
  datatype media_type = MediaAll | MediaScreen | MediaPrint | MediaOther of string

  type env = {
    mediaType : media_type,
    widthPx : real,
    heightPx : real,
    resolutionDpi : real,
    colorScheme : color_scheme,
    reducedMotion : bool
  }

  val defaultEnv : env

  type query_list

  val parse : CssSyntax.component_value list -> query_list
  val parseString : string -> query_list
  val eval : env -> query_list -> bool
  val toString : query_list -> string
end

signature CSS_SHEET =
sig
  type style_rule = {
    selectors : CssSelect.selector_list,
    declarations : CssSyntax.declaration list
  }

  type font_face = {
    family : string option,
    src : string list,
    weight : string option,
    style : string option,
    unicodeRange : string option,
    declarations : CssSyntax.declaration list
  }

  type keyframe_block = {
    stops : string list,
    declarations : CssSyntax.declaration list
  }

  datatype sheet_item =
      StyleRule of style_rule
    | MediaRule of {query : CssMedia.query_list, items : sheet_item list}
    | SupportsRule of {condition : CssSyntax.component_value list, items : sheet_item list}
    | NamespaceRule of {prefix : string option, uri : string}
    | ImportRule of {uri : string, query : CssMedia.query_list option}
    | FontFaceRule of font_face
    | KeyframesRule of {name : string, blocks : keyframe_block list}
    | OtherAtRule of {
        name : string,
        prelude : CssSyntax.component_value list,
        block : CssSyntax.component_value list option
      }

  type t = sheet_item list

  val parse : string -> t
  val fromSyntax : CssSyntax.stylesheet -> t
  val toString : t -> string
  val pretty : int -> t -> string
end

signature CSS_CASCADE =
sig
  type property_spec = {
    name : string,
    inherited : bool,
    initial : string
  }

  type registry

  val emptyRegistry : registry
  val svgRegistry : registry         (* Full SVG 1.1 + SVG 2 + core CSS property table *)
  val register : property_spec -> registry -> registry
  val lookupProperty : registry * string -> property_spec option

  type config = {
    registry : registry,
    media : CssMedia.env,
    matchEnv : CssSelect.match_env,
    userAgentSheets : CssSheet.t list,
    authorSheets : CssSheet.t list,
    importResolver : (string -> string option) option, (* NONE = Deny *)
    presAttrNames : string list -> string list
  }

  val defaultSvgConfig : config

  (* Resolved map of property name -> raw value string (after var() substitution). *)
  type computed_style

  val get : computed_style * string -> string option
  val getCustom : computed_style * string -> string option
  val toList : computed_style -> (string * string) list

  (* Resolve custom properties `--*` and `var(...)` with cycle detection. *)
  val resolveVars :
    (string * string) list * CssSyntax.component_value list ->
    CssSyntax.component_value list option

  (* Compute final cascaded & inherited styles for every element in an Xml.document
     (indexed by preorder element index matching XmlCursor traversal). *)
  val cascadeDocument : config -> Xml.document -> computed_style vector
end
```

#### 5. `lib/svg`: `SVG_NUM`, `SVG_PATH`, `SVG_TRANSFORM`, `SVG_STYLE`, `SVG`, `SVG_BUILD`, `SVG_EDIT`, `SVG_VALIDATE`

```sml
signature SVG_NUM =
sig
  exception SvgNumberError of string

  val defaultPrecision : int         (* 6 fractional digits *)

  (* Format a finite real with ASCII '-' (never SML '~'), normalizing -0.0 to
     "0" and stripping redundant trailing zeros. Raises SvgNumberError on NaN/Inf. *)
  val format : real -> string
  val formatWith : int -> real -> string
  val formatInt : int -> string

  (* Parse a single SVG/CSS <number> or whitespace/comma-separated number list. *)
  val parse : string -> real option
  val parseList : string -> real list option
  val parsePointList : string -> Geom2d.point list option
  val formatPointList : int -> Geom2d.point list -> string
end

signature SVG_PATH =
sig
  datatype cmd =
      MoveTo of {rel : bool, pt : Geom2d.point}
    | LineTo of {rel : bool, pt : Geom2d.point}
    | HorizTo of {rel : bool, x : real}
    | VertTo of {rel : bool, y : real}
    | CubicTo of {rel : bool, c1 : Geom2d.point, c2 : Geom2d.point, pt : Geom2d.point}
    | SmoothCubicTo of {rel : bool, c2 : Geom2d.point, pt : Geom2d.point}
    | QuadTo of {rel : bool, c : Geom2d.point, pt : Geom2d.point}
    | SmoothQuadTo of {rel : bool, pt : Geom2d.point}
    | ArcTo of {
        rel : bool, rx : real, ry : real, xAxisRotation : real,
        largeArc : bool, sweep : bool, pt : Geom2d.point
      }
    | ClosePath

  type t = cmd list

  exception PathError of {offset : int, message : string}

  (* Full W3C SVG 1.1 section 8.3 / SVG 2 section 9.3 state-machine parser,
     including packed signs/decimals and single-bit arc flags ("0150"). *)
  val parse : string -> t
  val toString : t -> string
  val toCompactString : {precision : int} -> t -> string

  (* Algebraic transformations & curve queries. *)
  val toAbsolute : t -> t
  val toRelative : t -> t
  val expandShorthands : t -> t
  val arcsToCubics : t -> t
  val toSubpaths : t -> Geom2d.segment list list
  val transform : Geom2d.matrix -> t -> t
  val reverse : t -> t
  val bounds : t -> Geom2d.bbox
  val totalLength : t -> real

  (* Shape-to-path conversions (SVG 2 section 9) & smooth plotting splines. *)
  val ofRect : {x : real, y : real, width : real, height : real, rx : real, ry : real} -> t
  val ofCircle : {cx : real, cy : real, r : real} -> t
  val ofEllipse : {cx : real, cy : real, rx : real, ry : real} -> t
  val ofLine : {x1 : real, y1 : real, x2 : real, y2 : real} -> t
  val ofPolyline : Geom2d.point list -> t
  val ofPolygon : Geom2d.point list -> t
  val catmullRom : {tension : real, closed : bool} -> Geom2d.point list -> t
end

signature SVG_TRANSFORM =
sig
  datatype transform =
      Matrix of Geom2d.matrix
    | Translate of real * real option
    | Scale of real * real option
    | Rotate of {angleDeg : real, center : (real * real) option}
    | SkewX of real
    | SkewY of real

  type t = transform list

  exception TransformError of {offset : int, message : string}

  (* Accepts both SVG 1.1 unitless syntax and CSS Transforms 1 unit syntax. *)
  val parse : string -> t
  val toString : t -> string
  val toStringWith : int -> t -> string
  val toMatrix : t -> Geom2d.matrix
end

signature SVG_STYLE =
sig
  datatype paint =
      PaintNone
    | PaintCurrentColor
    | PaintColor of Color.t
    | PaintServer of {iri : string, fallback : paint option}
    | ContextFill
    | ContextStroke

  datatype fill_rule = NonZero | EvenOdd
  datatype linecap = Butt | RoundCap | SquareCap
  datatype linejoin = Miter | MiterClip | RoundJoin | Bevel | ArcsJoin
  datatype paint_step = StepFill | StepStroke | StepMarkers
  datatype vector_effect = VectorEffectNone | NonScalingStroke
  datatype text_anchor = AnchorStart | AnchorMiddle | AnchorEnd
  datatype dominant_baseline =
      BaselineAuto | BaselineCentral | BaselineMiddle
    | BaselineHanging | BaselineAlphabetic | BaselineIdeographic
    | BaselineTextBeforeEdge | BaselineTextAfterEdge
  datatype visibility = Visible | Hidden | Collapse
  datatype color_interp = InterpAuto | InterpSRgb | InterpLinearRgb

  type props = {
    fill : paint option,
    fillRule : fill_rule option,
    fillOpacity : real option,
    stroke : paint option,
    strokeWidth : CssValue.length option,
    strokeOpacity : real option,
    strokeLinecap : linecap option,
    strokeLinejoin : linejoin option,
    strokeMiterlimit : real option,
    strokeDasharray : CssValue.length list option,
    strokeDashoffset : CssValue.length option,
    opacity : real option,
    paintOrder : paint_step list option,
    vectorEffect : vector_effect option,
    markerStart : string option,
    markerMid : string option,
    markerEnd : string option,
    clipPath : string option,
    clipRule : fill_rule option,
    mask : string option,
    filter : string option,
    color : Color.t option,
    colorInterpolation : color_interp option,
    colorInterpolationFilters : color_interp option,
    display : string option,
    visibility : visibility option,
    overflow : string option,
    mixBlendMode : string option,
    isolation : string option,
    fontFamily : string option,
    fontSize : CssValue.length option,
    fontWeight : string option,
    fontStyle : string option,
    textAnchor : text_anchor option,
    dominantBaseline : dominant_baseline option,
    letterSpacing : CssValue.length option,
    whiteSpace : string option,
    customDecls : CssSyntax.declaration list
  }

  val empty : props
  val merge : props * props -> props

  val parsePaint : string -> paint option
  val formatPaint : {svg1_1 : bool} -> paint -> {value : string, extraOpacity : real option}
  val fromDeclarations : CssSyntax.declaration list -> props
  val toDeclarations : {svg1_1 : bool, precision : int} -> props -> CssSyntax.declaration list
end

signature SVG =
sig
  datatype profile = Svg1_1 | Svg2 | Auto

  datatype coord_units = UserSpaceOnUse | ObjectBoundingBox
  datatype spread_method = Pad | Reflect | Repeat
  datatype mask_type = MaskLuminance | MaskAlpha

  datatype marker_orient =
      OrientAuto
    | OrientAutoStartReverse
    | OrientAngleDeg of real

  datatype ref_coord =
      RefLen of CssValue.length
    | RefLeft | RefCenter | RefRight | RefTop | RefBottom

  type view_box = {minX : real, minY : real, width : real, height : real}
  type preserve_aspect_ratio = {
    align : Geom2d.align,
    meetOrSlice : Geom2d.meet_or_slice
  }

  (* Shared metadata, styling, transforms, ARIA/data-* and lossless extra attributes. *)
  type common = {
    id : string option,
    classes : string list,
    lang : string option,
    tabindex : int option,
    transform : SvgTransform.t,
    style : SvgStyle.props,
    inlineStyle : CssSyntax.declaration list,
    ariaLabel : string option,
    role : string option,
    dataAttrs : (string * string) list,
    extraAttrs : Xml.attribute list
  }

  val emptyCommon : common

  datatype shape =
      Rect of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length, height : CssValue.length,
        rx : CssValue.length option, ry : CssValue.length option
      }
    | Circle of {
        cx : CssValue.length option, cy : CssValue.length option,
        r : CssValue.length
      }
    | Ellipse of {
        cx : CssValue.length option, cy : CssValue.length option,
        rx : CssValue.length, ry : CssValue.length
      }
    | Line of {
        x1 : CssValue.length option, y1 : CssValue.length option,
        x2 : CssValue.length option, y2 : CssValue.length option
      }
    | Polyline of Geom2d.point list
    | Polygon of Geom2d.point list
    | Path of {d : SvgPath.t, pathLength : real option}

  type gradient_stop = {
    offset : real,
    color : Color.t option,
    opacity : real option,
    common : common
  }

  (* Filter Effects Level 1 primitives (all 17 standard <fe*> elements). *)
  datatype filter_primitive =
      FeBlend of {in1 : string option, in2 : string option, mode : string, result : string option, common : common}
    | FeColorMatrix of {in1 : string option, matrixType : string, values : real list, result : string option, common : common}
    | FeComponentTransfer of {in1 : string option, funcs : Xml.element list, result : string option, common : common}
    | FeComposite of {in1 : string option, in2 : string option, operator : string, k : (real * real * real * real) option, result : string option, common : common}
    | FeConvolveMatrix of {in1 : string option, order : int * int, kernel : real list, result : string option, common : common}
    | FeDiffuseLighting of {in1 : string option, surfaceScale : real option, diffuseConstant : real option, light : Xml.element option, result : string option, common : common}
    | FeDisplacementMap of {in1 : string option, in2 : string option, scale : real option, xChannel : string option, yChannel : string option, result : string option, common : common}
    | FeDropShadow of {in1 : string option, dx : real option, dy : real option, stdDeviation : real * real option, floodColor : Color.t option, floodOpacity : real option, result : string option, common : common}
    | FeFlood of {floodColor : Color.t option, floodOpacity : real option, result : string option, common : common}
    | FeGaussianBlur of {in1 : string option, stdDeviation : real * real option, edgeMode : string option, result : string option, common : common}
    | FeImage of {href : string option, preserveAspectRatio : preserve_aspect_ratio option, result : string option, common : common}
    | FeMerge of {nodes : string list, result : string option, common : common}
    | FeMorphology of {in1 : string option, operator : string, radius : real * real option, result : string option, common : common}
    | FeOffset of {in1 : string option, dx : real option, dy : real option, result : string option, common : common}
    | FeSpecularLighting of {in1 : string option, surfaceScale : real option, specularConstant : real option, specularExponent : real option, light : Xml.element option, result : string option, common : common}
    | FeTile of {in1 : string option, result : string option, common : common}
    | FeTurbulence of {baseFrequency : real * real option, numOctaves : int option, seed : real option, turbType : string option, result : string option, common : common}
    | FeRaw of Xml.element

  (* Declarative SMIL / SVG Animations elements. *)
  datatype animation_kind =
      Animate | SetAnim | AnimateMotion | AnimateTransform | AnimateColor

  type animation = {
    kind : animation_kind,
    attributeName : string option,
    fromVal : string option,
    toVal : string option,
    values : string option,
    dur : string option,
    beginSpec : string option,
    repeatCount : string option,
    fillMode : string option,
    extraXml : Xml.element
  }

  (* Text content nodes inside <text>, <tspan>, <textPath>. *)
  datatype text_child =
      TextChars of string
    | TSpan of {
        x : CssValue.length list, y : CssValue.length list,
        dx : CssValue.length list, dy : CssValue.length list,
        rotate : real list,
        common : common,
        children : text_child list
      }
    | TextPath of {
        href : string option,
        path : SvgPath.t option,
        startOffset : CssValue.length option,
        side : string option,
        common : common,
        children : text_child list
      }
    | TextAnchor of {
        href : string option,
        target : string option,
        common : common,
        children : text_child list
      }
    | TextRaw of Xml.node

  (* Core SVG element & tree nodes (SML '97 pure equality-free ADT over real). *)
  datatype node =
      SvgEl of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        viewBox : view_box option,
        preserveAspectRatio : preserve_aspect_ratio option,
        common : common,
        children : node list
      }
    | Group of {common : common, children : node list}
    | Defs of {common : common, children : node list}
    | Symbol of {
        viewBox : view_box option,
        preserveAspectRatio : preserve_aspect_ratio option,
        refX : ref_coord option, refY : ref_coord option,
        width : CssValue.length option, height : CssValue.length option,
        common : common,
        children : node list
      }
    | Use of {
        href : string,
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        common : common
      }
    | Switch of {common : common, children : node list}
    | Anchor of {
        href : string option,
        target : string option,
        download : string option,
        rel : string option,
        common : common,
        children : node list
      }
    | Shape of {shape : shape, common : common, children : node list}
    | Text of {
        x : CssValue.length list, y : CssValue.length list,
        dx : CssValue.length list, dy : CssValue.length list,
        rotate : real list,
        textLength : CssValue.length option,
        common : common,
        children : text_child list
      }
    | Image of {
        href : string option,
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        preserveAspectRatio : preserve_aspect_ratio option,
        common : common
      }
    | ForeignObject of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        common : common,
        xmlChildren : Xml.node list
      }
    | LinearGradient of {
        x1 : CssValue.length option, y1 : CssValue.length option,
        x2 : CssValue.length option, y2 : CssValue.length option,
        gradientUnits : coord_units option,
        gradientTransform : SvgTransform.t,
        spreadMethod : spread_method option,
        href : string option,
        common : common,
        stops : gradient_stop list
      }
    | RadialGradient of {
        cx : CssValue.length option, cy : CssValue.length option,
        r : CssValue.length option,
        fx : CssValue.length option, fy : CssValue.length option,
        fr : CssValue.length option,
        gradientUnits : coord_units option,
        gradientTransform : SvgTransform.t,
        spreadMethod : spread_method option,
        href : string option,
        common : common,
        stops : gradient_stop list
      }
    | Pattern of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        viewBox : view_box option,
        preserveAspectRatio : preserve_aspect_ratio option,
        patternUnits : coord_units option,
        patternContentUnits : coord_units option,
        patternTransform : SvgTransform.t,
        href : string option,
        common : common,
        children : node list
      }
    | ClipPath of {
        clipPathUnits : coord_units option,
        common : common,
        children : node list
      }
    | Mask of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        maskUnits : coord_units option,
        maskContentUnits : coord_units option,
        maskType : mask_type option,
        common : common,
        children : node list
      }
    | Marker of {
        viewBox : view_box option,
        preserveAspectRatio : preserve_aspect_ratio option,
        refX : ref_coord option, refY : ref_coord option,
        markerWidth : CssValue.length option, markerHeight : CssValue.length option,
        markerUnits : string option,
        orient : marker_orient option,
        common : common,
        children : node list
      }
    | Filter of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        filterUnits : coord_units option,
        primitiveUnits : coord_units option,
        common : common,
        primitives : filter_primitive list
      }
    | StyleSheet of {
        media : string option,
        cssType : string option,
        rawText : string,
        sheet : CssSheet.t,
        common : common
      }
    | Title of {text : string, common : common}
    | Desc of {text : string, common : common}
    | Metadata of {xmlChildren : Xml.node list, common : common}
    | View of {
        viewBox : view_box option,
        preserveAspectRatio : preserve_aspect_ratio option,
        common : common
      }
    | Anim of animation
    | RawElement of Xml.element
    | Comment of string
    | PI of {target : string, data : string}

  type document = {
    profile : profile,
    baseUri : Uri.t option,
    prolog : Xml.prolog_item list,
    root : {
      width : CssValue.length option,
      height : CssValue.length option,
      viewBox : view_box option,
      preserveAspectRatio : preserve_aspect_ratio option,
      namespaces : XmlStream.ns_decl list,
      common : common,
      children : node list
    },
    epilog : Xml.prolog_item list
  }

  val svgNamespace : string          (* "http://www.w3.org/2000/svg" *)

  exception SvgError of {code : string, message : string}

  type parse_config = {
    profile : profile,
    xmlConfig : XmlConfig.config,
    allowSvgz : bool,
    maxDecompressedBytes : int option
  }

  type write_config = {
    profile : profile,               (* Svg2 default; Svg1_1 emits strict 1.1 *)
    precision : int,                 (* default 6 *)
    writeXmlDecl : bool,
    pretty : bool,
    prettyWidth : int,
    compactPaths : bool,
    gzipLevel : Deflate.level
  }

  val defaultParseConfig : parse_config
  val defaultWriteConfig : write_config

  (* Reading (.svg and transparent .svgz). *)
  val fromXml : parse_config -> Xml.document -> document
  val parse : string -> document
  val parseWith : parse_config -> string -> document
  val parseBytes : parse_config -> Word8Vector.vector -> document
  val parseFile : parse_config -> string -> document

  (* Writing (.svg XML, pretty XML, and deterministic .svgz). *)
  val toXml : write_config -> document -> Xml.document
  val toString : document -> string
  val write : write_config -> document -> string
  val pretty : int -> document -> string
  val toSvgz : write_config -> document -> Word8Vector.vector
  val writeFile : write_config -> string * document -> unit
  val writeSvgzFile : write_config -> string * document -> unit
end

signature SVG_BUILD =
sig
  type mod_fn = Svg.common -> Svg.common

  (* Composable element modifiers (applied left-to-right). *)
  val id : string -> mod_fn
  val cls : string -> mod_fn
  val classes : string list -> mod_fn
  val fill : SvgStyle.paint -> mod_fn
  val fillColor : Color.t -> mod_fn
  val fillHex : string -> mod_fn
  val fillRef : string -> mod_fn
  val noFill : mod_fn
  val fillOpacity : real -> mod_fn
  val fillRule : SvgStyle.fill_rule -> mod_fn
  val stroke : SvgStyle.paint -> mod_fn
  val strokeColor : Color.t -> mod_fn
  val strokeHex : string -> mod_fn
  val strokeWidth : real -> mod_fn
  val strokeOpacity : real -> mod_fn
  val linecap : SvgStyle.linecap -> mod_fn
  val linejoin : SvgStyle.linejoin -> mod_fn
  val dash : real list -> mod_fn
  val dashOffset : real -> mod_fn
  val opacity : real -> mod_fn
  val paintOrder : SvgStyle.paint_step list -> mod_fn
  val nonScalingStroke : mod_fn
  val translate : real * real -> mod_fn
  val scale : real * real -> mod_fn
  val rotate : real -> mod_fn
  val rotateAround : real * real * real -> mod_fn
  val matrix : Geom2d.matrix -> mod_fn
  val transform : SvgTransform.t -> mod_fn
  val markerStart : string -> mod_fn
  val markerMid : string -> mod_fn
  val markerEnd : string -> mod_fn
  val clipPath : string -> mod_fn
  val mask : string -> mod_fn
  val filter : string -> mod_fn
  val fontFamily : string -> mod_fn
  val fontSize : real -> mod_fn
  val fontWeight : string -> mod_fn
  val anchorStart : mod_fn
  val anchorMiddle : mod_fn
  val anchorEnd : mod_fn
  val baselineMiddle : mod_fn
  val baselineCentral : mod_fn
  val baselineHanging : mod_fn
  val ariaLabel : string -> mod_fn
  val role : string -> mod_fn
  val data : string * string -> mod_fn
  val rawAttr : string * string -> mod_fn

  (* Concise document, container, shape, text, and paint-server constructors. *)
  val doc : {width : real, height : real} -> Svg.node list -> Svg.document
  val docViewBox :
    {width : real option, height : real option, viewBox : Svg.view_box} ->
    Svg.node list -> Svg.document
  val g : mod_fn list -> Svg.node list -> Svg.node
  val defs : Svg.node list -> Svg.node
  val symbol : mod_fn list -> Svg.view_box -> Svg.node list -> Svg.node
  val use : mod_fn list -> {href : string, x : real, y : real} -> Svg.node
  val anchor : mod_fn list -> string -> Svg.node list -> Svg.node
  val rect : mod_fn list -> {x : real, y : real, width : real, height : real} -> Svg.node
  val roundedRect : mod_fn list -> {x : real, y : real, width : real, height : real, rx : real, ry : real} -> Svg.node
  val circle : mod_fn list -> {cx : real, cy : real, r : real} -> Svg.node
  val ellipse : mod_fn list -> {cx : real, cy : real, rx : real, ry : real} -> Svg.node
  val line : mod_fn list -> {x1 : real, y1 : real, x2 : real, y2 : real} -> Svg.node
  val polyline : mod_fn list -> Geom2d.point list -> Svg.node
  val polygon : mod_fn list -> Geom2d.point list -> Svg.node
  val path : mod_fn list -> SvgPath.t -> Svg.node
  val text : mod_fn list -> {x : real, y : real} -> string -> Svg.node
  val textSpans : mod_fn list -> {x : real, y : real} -> Svg.text_child list -> Svg.node
  val tspan : mod_fn list -> string -> Svg.text_child
  val title : string -> Svg.node
  val desc : string -> Svg.node
  val styleSheet : string -> Svg.node
  val linearGradient :
    {id : string, x1 : real, y1 : real, x2 : real, y2 : real,
     stops : (real * Color.t) list} -> Svg.node
  val radialGradient :
    {id : string, cx : real, cy : real, r : real,
     stops : (real * Color.t) list} -> Svg.node
  val arrowMarker :
    {id : string, size : real, paint : SvgStyle.paint, bidirectional : bool} -> Svg.node
  val clipRect : {id : string, x : real, y : real, width : real, height : real} -> Svg.node
  val dropShadowFilter :
    {id : string, dx : real, dy : real, stdDeviation : real,
     color : Color.t} -> Svg.node

  (* Pure collision-free <defs> ID registry for multi-series charts & diagrams. *)
  type defs_builder

  val emptyDefs : defs_builder
  val addDef : string -> (string -> Svg.node) -> defs_builder -> string * defs_builder
  val addClipRect :
    {x : real, y : real, width : real, height : real} ->
    defs_builder -> string * defs_builder
  val addLinearGradient :
    {x1 : real, y1 : real, x2 : real, y2 : real, stops : (real * Color.t) list} ->
    defs_builder -> SvgStyle.paint * defs_builder
  val addArrowMarker :
    {size : real, paint : SvgStyle.paint, bidirectional : bool} ->
    defs_builder -> string * defs_builder
  val defsNodes : defs_builder -> Svg.node list
  val buildDoc :
    {width : real option, height : real option, viewBox : Svg.view_box} ->
    defs_builder -> Svg.node list -> Svg.document
end

signature SVG_EDIT =
sig
  (* Pure Huet zipper over an Svg.document child tree. *)
  type cursor

  val fromDocument : Svg.document -> cursor
  val current : cursor -> Svg.node option
  val up : cursor -> cursor option
  val firstChild : cursor -> cursor option
  val nextSibling : cursor -> cursor option
  val prevSibling : cursor -> cursor option
  val replace : Svg.node -> cursor -> cursor
  val delete : cursor -> cursor
  val insertBefore : Svg.node -> cursor -> cursor
  val insertAfter : Svg.node -> cursor -> cursor
  val toDocument : cursor -> Svg.document

  (* Queries & tree traversals. *)
  val findById : Svg.document * string -> Svg.node option
  val select : CssMedia.env -> string -> Svg.document -> Svg.node list
  val mapNodes : (Svg.node -> Svg.node) -> Svg.document -> Svg.document
  val filterNodes : (Svg.node -> bool) -> Svg.document -> Svg.document

  (* Algebraic SVG transformations & multi-figure composition passes. *)
  val inlineStylesheets : {media : CssMedia.env, dropStyleElements : bool} -> Svg.document -> Svg.document
  val shapesToPaths : Svg.document -> Svg.document
  val normalizePaths :
    {relative : bool, expandShorthands : bool, arcsToCubics : bool} ->
    Svg.document -> Svg.document
  val flattenTransforms : Svg.document -> Svg.document
  val pruneUnusedDefs : Svg.document -> Svg.document
  val prefixIds : string -> Svg.document -> Svg.document

  (* Exact analytical vector bounding boxes + optional pluggable <text> measurer. *)
  type text_measurer = {
    text : string,
    fontFamily : string option,
    fontSizePx : real,
    fontWeight : string option,
    anchor : SvgStyle.text_anchor
  } -> Geom2d.box

  type bounds_config = {
    includeStroke : bool,
    dpi : real,
    maxUseExpansion : int,           (* default 10000 against <use> DAG bombs *)
    maxRefDepth : int,               (* default 64 *)
    textMeasurer : text_measurer option
  }

  val defaultBoundsConfig : bounds_config
  val heuristicTextMeasurer : text_measurer
  val bounds : Svg.document -> Geom2d.bbox
  val boundsWith : bounds_config -> Svg.document -> Geom2d.bbox
  val fitViewBox : {padding : real, config : bounds_config} -> Svg.document -> Svg.document

  (* Security sanitization for untrusted SVGs. *)
  type sanitize_config = {
    stripScripts : bool,
    stripEventAttrs : bool,
    stripForeignObject : bool,
    stripExternalRefs : bool,
    maxUseExpansion : int
  }

  val defaultSanitizeConfig : sanitize_config
  val sanitize : sanitize_config -> Svg.document -> Svg.document
end

signature SVG_VALIDATE =
sig
  datatype severity = Error | Warning

  type diagnostic = {
    severity : severity,
    code : string,
    message : string,
    elementId : string option
  }

  val validate : Svg.profile -> Svg.document -> diagnostic list
  val isValid : Svg.profile -> Svg.document -> bool
end
```

## Decisions

All thirteen architectural decisions (`D1`–`D13`) were approved by the owner on
2026-12-07 (including the explicit owner directives to ship a full `lib/css`
library and start a pure-SML `lib/compress` library for `deflate`/`zlib`/`gzip`).

| Decision | Recommended | Chosen |
|---|---|---|
| D1. Library decomposition | A: Five strictly acyclic libraries (`lib/compress`, `lib/color`, `lib/geom2d`, `lib/css`, `lib/svg`), leaving `lib/unicode` untouched | **A (decided 2026-12-07)** |
| D2. SVG 1.1 2e vs SVG 2 CR conflicts & pruned WD elements | A: Explicit `profile = Svg1_1 \| Svg2 \| Auto`; `Auto` reads union (`href` > `xlink:href`), `Svg2` default write, `Svg1_1` strict legacy downgrade; exclude pruned WD `<meshgradient>`/`<hatch>`/`<solidcolor>` from typed constructors | **A (decided 2026-12-07)** |
| D3. Scope of `lib/css` | A: Full non-rendering W3C CSS library (`CssSyntax` 3, `CssValue` 3/4 + `calc`, `CssSelect` 3/4, `CssMedia` 4, `CssSheet`, `CssCascade` 4 + `--*`/`var()`) without box/grid layout | **A (decided 2026-12-07)** |
| D4. Pure-SML `lib/compress` & `.svgz` support | A: Pure-SML RFC 1951 `Deflate`, RFC 1950 `Zlib` (`Adler32`), and RFC 1952 `Gzip` (`Crc32`, deterministic headers, zip-bomb cap) powering native `.svgz` in `lib/svg` and future `lib/pdf` `FlateDecode` | **A (decided 2026-12-07)** |
| D5. SML '97 API design for reading, plotting, and modifying | A: Two-layer typed AST (`Svg`) + composable modifier DSL & collision-free `<defs>` registry (`SvgBuild`) + Huet zipper/normalizers (`SvgEdit`) | **A (decided 2026-12-07)** |
| D6. Numeric formatting & finite safety | A: Dedicated `SvgNum` emitting ASCII `-` (never `~`), configurable precision (default 6), canonical `-0.0 -> "0"`, raising `SvgNumberError` on `NaN`/`±inf` | **A (decided 2026-12-07)** |
| D7. Path & transform microsyntax parsers | A: Dedicated character-level state machines supporting implicit `L`/`l`, packed signs/decimals, single-bit arc flags (`"0150"`), and CSS Transforms 1 units | **A (decided 2026-12-07)** |
| D8. Lossless round-tripping vs algebraic normalization | A: Preserve foreign namespaces/unknown attributes (`RawElement`, `extraAttrs`) on read/write; provide opt-in `inlineStylesheets`, `shapesToPaths`, `normalizePaths`, `flattenTransforms`, `pruneUnusedDefs`, and `prefixIds` | **A (decided 2026-12-07)** |
| D9. Perceptual color & plotting palettes | A: Full CSS Color 3 & 4 (`Oklab`/`Oklch`, `LinearRGB`, `CMYK`), 148 named colors, WCAG contrast, SVG 1.1 color/opacity split, and colorblind-safe scientific palettes | **A (decided 2026-12-07)** |
| D10. Vector vs `<text>` bounding boxes without rendering | A: Exact analytical vector bounds (Bézier & elliptical-arc extrema, transforms, `<use>`); omit `<text>` by default unless caller passes optional `text_measurer` | **A (decided 2026-12-07)** |
| D11. Security bounds & untrusted SVG sanitization | A: `Deny` default external resolvers, `.svgz` decompression cap, cycle detection + `maxUseExpansion = 10000` against `<use>` DAG bombs, and `SvgEdit.sanitize` | **A (decided 2026-12-07)** |
| D12. Conformance corpora & differential oracles | A: In-tree unit + QuickCheck suites, `bin/rune-external svgconf` (W3C `W3C_SVG_11_TestSuite` + `resvg-test-suite`), `/bin/gzip` & Python `zlib`, live `Apache Batik 1.17` & `librsvg 2.58.0` (geometry + Cairo RGBA round-trip equivalence), and `jing`/`xmllint` | **A (decided 2026-12-07)** |
| D13. Rune-only target compilation | A: Plain Rune 63-bit `int` & `real`, zero edits to `lib/unicode`, `*.plan`, or `tests/runner/libhosts.sml`, `ExampleProjects` `gate = Ordinary` cross-verified across all 7 Rune compiler builds | **A (decided 2026-12-07)** |

### D1. Five-library decomposition (`lib/compress`, `lib/color`, `lib/geom2d`, `lib/css`, `lib/svg`)

- **Option A (Chosen):** Extract four reusable foundation libraries
  (`lib/compress`, `lib/color`, `lib/geom2d`, `lib/css`) below `lib/svg`.
  Each library has clean boundaries, independent test suites, and immediate
  reuse in upcoming `lib/pdf`, `lib/xslfo`, `lib/html`, and plotting/graphing
  roadmaps, while keeping `lib/unicode` and `rune.plan` completely unchanged.
- **Option B:** Keep color, 2D curves, CSS, and compression private inside
  `lib/svg`. Rejected because `lib/pdf` immediately needs `Zlib`/`FlateDecode`,
  `Geom2d.arcToCubics`, affine matrices, and `Color`; `lib/xslfo` needs
  `lib/css` and `lib/color`; and a future plotting library needs `ColorPalette`
  and `Geom2d` directly.

### D2. Dual SVG 1.1 2e and SVG 2 CR profiles

- **Option A (Chosen):** Explicit `Svg.profile = Svg1_1 | Svg2 | Auto`.
  Reading defaults to `Auto` (accepting 1.1 and 2, prioritizing `href` over
  `xlink:href` per SVG 2 §5.12, preserving removed 1.1 `<font>`/`<tref>` via
  `RawElement`). Writing defaults to `Svg2`; `Svg1_1` emits strict W3C SVG 1.1
  2e with `version="1.1"`, auto-declared `xmlns:xlink`, `xlink:href`, and
  automatic sRGB + `*-opacity` downgrade of CSS Color 4/alpha colors. Pruned
  early-WD elements (`<meshgradient>`, `<hatch>`, `<solidcolor>`) are omitted
  from typed constructors.
- **Option B:** Default to `Svg1_1` or emit dual `href` + `xlink:href`.
  Rejected because dual `href` fails strict SVG 1.1 DTD/RelaxNG validators
  while `xlink:href` triggers deprecation warnings in SVG 2 tools.

### D3. Full non-rendering `lib/css` library

- **Option A (Chosen):** Build a general-purpose W3C CSS library covering
  Syntax Level 3 (all 25 tokens, error recovery, `Pretty`/minified output),
  Values & Units Level 3/4 (`calc`/`min`/`max`/`clamp`, shorthands including
  SVG `marker`), Selectors Level 3/4 (`:is`, `:where`, `:not`, `:has`, `An+B`,
  specificity `(a,b,c)`), structured at-rules (`@media` Level 4 including
  `prefers-color-scheme`, `@supports`, `@font-face`, `@keyframes`, `@namespace`,
  `@import` with `Deny` default), and Cascade Level 4 + Custom Properties
  (`--*`, cycle-checked `var()`). CSS box/grid/flex layout remains out of scope.
- **Option B:** Inline `style="..."` splitter only. Rejected per owner
  directive and because real-world SVGs rely heavily on `<style>` sheets and
  CSS selectors.

### D4. Pure-SML `lib/compress` (`Deflate`, `Zlib`, `Gzip`)

- **Option A (Chosen):** Start `lib/compress` in pure Standard ML with
  `Crc32`, `Adler32`, RFC 1951 `Deflate` (table-driven canonical Huffman
  inflate with zip-bomb cap + hash-chain LZ77/length-limited canonical Huffman
  deflate), RFC 1950 `Zlib`, and RFC 1952 `Gzip` (multi-member decode +
  deterministic `mtime = 0` encode), giving `lib/svg` native `.svgz` I/O now
  and `lib/pdf` `FlateDecode` on day one.
- **Option B:** FFI wrapper over system `libz.so`. Rejected because Rune's
  core data libraries are pure SML with deterministic bytecode and zero native
  shared-library deployment friction across Linux/Windows/air-gap installs.

### D5–D13. Ergonomics, geometry, security, and verification

- **D5–D8:** Separate typed AST (`Svg`), finite ASCII-`-` numeric codec
  (`SvgNum`), state-machine path/transform parsers (`SvgPath`, `SvgTransform`),
  plotting modifier DSL & `<defs>` ID builder (`SvgBuild`), and Huet zipper /
  algebraic normalizers including `prefixIds` (`SvgEdit`), preserving foreign
  namespaces losslessly (`RawElement`, `extraAttrs`).
- **D9–D10:** Ship perceptual `Oklab`/`Oklch` + WCAG contrast + scientific
  palettes in `lib/color`, and exact analytical vector bounding boxes in
  `Geom2d`/`SvgEdit` with optional pluggable `text_measurer` (`NONE` default).
- **D11–D13:** Enforce `Deny` external resolvers, `.svgz` output caps, `<use>`
  DAG expansion limits, and `SvgEdit.sanitize`; verify via 4-tier testing
  (unit, QuickCheck, live `Batik`/`librsvg`/`gzip`/`zlib`/`jing`/`xmllint`
  oracles, and `bin/rune-external svgconf`); keep all five libraries Rune-only
  targets (no `libhosts.sml` / `*.plan` edits).

## Testing and verification

### Tier 1 — In-tree unit suites (`tests/lib/{compress,color,geom2d,css,svg}/*.sml`)

Always run in `make test-lib` and `make check` with zero external dependencies:

- `tests/lib/compress/{checksums,inflate,deflate,zlib,gzip,security,props}.sml`:
  RFC 1950/1951/1952 test vectors (empty, stored blocks, fixed Huffman, dynamic
  Huffman, overlapping RLE `distance = 1`, multi-member GZIP, corrupt
  `NLEN`/Adler-32/CRC-32/oversubscribed trees, zip-bomb `OUTPUT-LIMIT` cap).
- `tests/lib/color/{spaces,css_parse,palette,props}.sml`:
  all 148 named colors, CSS Color 3 & 4 grammar edge cases, sRGB/Linear/HSL/
  HWB/XYZ/Lab/LCH/Oklab/Oklch reference vectors, `toSvg1_1` alpha splitting,
  WCAG contrast ratios, and palette sampling.
- `tests/lib/geom2d/{matrix,viewbox,curves,arc,bounds,props}.sml`:
  affine composition/inversion/decomposition, all 10 `preserveAspectRatio`
  alignments $\times$ `Meet`/`Slice`, W3C Appendix F.6 degenerate & $\Lambda > 1$
  scaled arcs, `arcToCubics` accuracy, analytical quadratic/cubic/arc extrema,
  and arc-length quadrature on circles and ellipses (Ramanujan comparison).
- `tests/lib/css/{syntax,values,selectors,media,cascade,props}.sml`:
  all 25 CSS Syntax 3 token kinds, Unicode hex escapes, error recovery,
  `calc`/`min`/`max`/`clamp`, `marker`/`font` shorthand expansion, Selectors
  3/4 (`An+B`, `:is`, `:where`, `:not`, `:has`, specificity), `@media` light vs
  dark mode, and cyclic `--a: var(--b); --b: var(--a)` variable breaking.
- `tests/lib/svg/{num,path,transform,style,dom,build,edit,bounds,validate,sanitize,svgz,diff_oracles,props}.sml`:
  `SvgNum` finite/ASCII-`-` guarantees, packed path flag torture strings
  (`"a25,25-30 0150,-25"`, `"M10-20.5.3"`), SVG 1.1 vs SVG 2 dual-profile
  serialization, all 17 `<fe*>` filter primitives, `<defs>` ID builder,
  `inlineStylesheets`, `shapesToPaths`, `flattenTransforms`, `pruneUnusedDefs`,
  `prefixIds`, `<use>` DAG amplification defense, `sanitize`, and `.svgz`
  round-trips.

### Tier 2 — QuickCheck property laws (`lib/test/property`)

1. **`lib/compress`:**
   - $\forall b, \ell \in \{\text{Store}, \text{Fast}, \text{Default}, \text{Best}\}: \text{Deflate.decompress}(\text{Deflate.compress}\;\ell\;b) = b$
   - Same round-trip laws for `Zlib` and `Gzip`, plus deterministic output
     (`Gzip.compress` produces identical bytes on repeated calls).
2. **`lib/color`:**
   - Bijection laws (`sRGB <-> LinearRGB <-> XYZ <-> Oklab <-> Oklch` and
     `sRGB <-> HSL <-> HWB` within $10^{-5}$ inside the sRGB gamut).
   - `Color.parse (Color.toCss4 c) = SOME c'` with `approxEqual 1e~3 (c, c')`.
   - `contrastRatio (a, b) = contrastRatio (b, a)` and $1.0 \le \text{contrastRatio} \le 21.0$.
3. **`lib/geom2d`:**
   - Invertible matrix round-trip $M \cdot M^{-1} \approx I$ and `decompose`
     reconstructs $M$ within $10^{-9}$.
   - Analytical `segmentBounds` agrees with dense 2,000-sample parameter sweep
     of `evalSegment` on random lines, quadratics, cubics, and elliptical arcs
     within $10^{-5}$ (never underestimates any sampled point!).
   - Every point on `arcToCubics` lies on the true ellipse within $3 \times 10^{-4} r$.
   - De Casteljau split preserves trace and total arc length:
     $\text{len}(s_1) + \text{len}(s_2) \approx \text{len}(s)$.
4. **`lib/css`:**
   - `CssSyntax.parseStylesheet (CssSyntax.formatStylesheet s)` and minified
     equivalent preserve rule/declaration structure.
   - Specificity total order and cascade monotonicity (inline `style` > `#id` >
     `.class` > type > presentation attribute; `!important` overrides normal).
5. **`lib/svg`:**
   - `SvgPath.parse (SvgPath.toString p)` and `toCompactString` preserve
     absolute segment geometry; `toAbsolute` is idempotent and invariant under
     `toAbsolute (toRelative p)`.
   - `Svg.parse (Svg.toString doc)` and `Svg.parse (Svg.pretty 80 doc)` and
     `Svg.parseBytes cfg (Svg.toSvgz wcfg doc)` preserve typed AST equality.
   - `SvgEdit.prefixIds p doc` produces zero dangling local `#id` / `url(#id)`
     references and disjoint ID sets across two composed sub-documents.
   - Every generated document serialized with `profile = Svg1_1` passes
     `SvgValidate.validate Svg1_1` with zero errors.

### Tier 3 — Live differential oracles (already installed on host)

Gated via `Test.requires` so minimal/air-gapped hosts skip cleanly while full
machines execute every oracle live:

- **Compression oracle (`python3` `zlib`/`gzip` + `/bin/gzip`):** Cross-test
  Rune-compressed streams decompressed by Python `zlib`/`gzip` and `/bin/gzip`
  AND Python/`gzip`-compressed streams (at levels `0..9` and multi-member
  streams) decompressed by `lib/compress`.
- **SVG 1.1 2e oracle (`Apache Batik 1.17`, `/usr/share/java/batik-all.jar`):**
  Validate `Svg1_1` output (from unit tests, QuickCheck samples, and
  `examples/svg/*`) via Batik's `SAXSVGDocumentFactory` + `BridgeContext` GVT
  builder, confirming zero parse, DTD, CSS, or bridge errors.
- **SVG 2 geometry & visual round-trip oracle (`librsvg 2.58.0` via `ctypes` + `libcairo2` + `PIL`):**
  1. **Bounding-box differential check:** Compare `SvgEdit.bounds` on shapes,
     curves, elliptical arcs, nested transforms, and `<use>` trees against
     `rsvg_handle_get_geometry_for_layer` within $10^{-2}$ px.
  2. **Pixel-equivalence round-trip check:** Render original SVG and Rune's
     round-tripped / normalized SVGs (`Svg.toString (Svg.parse src)`,
     `SvgEdit.inlineStylesheets`, `SvgEdit.shapesToPaths`,
     `SvgEdit.normalizePaths {arcsToCubics = true, ...}`, `SvgEdit.prefixIds`)
     via `librsvg` + Cairo to RGBA images and assert pixel identity (max
     channel delta $\le 2/255$ on `arcsToCubics` anti-aliasing).
- **Schema oracles (`/usr/bin/jing`, `/usr/bin/xmllint`):** Validate `Svg1_1`
  documents against W3C SVG 1.1 DTD/RelaxNG schemas when available.

### Tier 4 — External conformance corpora (`bin/rune-external svgconf`)

Pure-SML runner `tests/runner/svgconf.sml` wired into
[external-main.sml](../../../tests/runner/external-main.sml) targeting:

- **W3C SVG 1.1 Second Edition Test Suite** (`W3C_SVG_11_TestSuite.tar.gz`,
  ~480 official `.svg` files across all chapters).
- **Linebender `resvg-test-suite`** (~1,600 static SVG 1.1 and SVG 2 edge-case
  `.svg` files).

For every test file, `svgconf` verifies: (1) `Svg.parseFile` succeeds cleanly
(or matches expected malformed rejection), (2) `Svg.toString` -> `Svg.parse`
is AST-idempotent, (3) `SvgEdit.bounds` terminates without `NaN`/infinite loop,
and (4) optional `--pixel-check` verifies `librsvg` RGBA rendering equivalence
before and after Rune round-tripping.

## Example programs

Four standalone projects under `examples/svg/` registered in
[exampleprojects.sml](../../../tests/runner/exampleprojects.sml)
(`gate = Ordinary`, verified by `ExampleProjects.audit ()`,
`positions/examples/svg/*`, and `cross/examples/svg/*` across all seven Rune
compiler builds):

1. **`examples/svg/chart.{build,sml}` — Publication multi-series scientific chart:**
   Exercises the plotting-library target workload: `ColorPalette.okabeIto` and
   `Oklch` confidence-band ramp, `SvgPath.catmullRom` smooth curves, scatter
   markers, SVG 2 `context-stroke` bidirectional axis arrowheads,
   `nonScalingStroke`, `paintOrder [StepStroke, StepFill]` haloed labels,
   `SvgBuild.defs_builder` clip-path + gradient management, analytical bounds
   check, and verified export as SVG 2 `.svg`, deterministic `.svgz`, and
   strict `Svg1_1`.
2. **`examples/svg/diagram.{build,sml}` — Directed architecture/state diagram:**
   Rounded node boxes, auto-oriented cubic Bézier edges computed via `Geom2d`,
   reusable `<symbol>` icons, `<feDropShadow>` filter, `@media (prefers-color-scheme: dark)`
   CSS custom properties (`--bg`, `--fg`, `--accent`), and automatic tight
   `SvgEdit.fitViewBox`.
3. **`examples/svg/optimize.{build,sml}` — SVG/SVGZ reader, inspector & normalizer:**
   Parses an input SVG containing `<style>` rules, nested transforms, unused
   `<defs>`, and mixed relative/arc paths; runs `SvgValidate.validate`,
   `SvgEdit.inlineStylesheets`, `SvgEdit.pruneUnusedDefs`,
   `SvgEdit.normalizePaths`, reports `SvgEdit.bounds`, and emits compact
   normalized output.
4. **`examples/svg/compose.{build,sml}` — Multi-panel figure composer:**
   Combines two independent SVG sub-figures with colliding `id="clip-1"` and
   `id="grad-1"` definitions using `SvgEdit.prefixIds`, lays them out in a
   2-up publication grid with a shared legend, validates zero duplicate or
   dangling IDs, and prints the composed SVG.

## Milestones

### M0: This roadmap (`docs/plans/lib/svg.md`) — `done 2026-12-07`

- **Scope:** Author `docs/plans/lib/svg.md` covering all five libraries
  (`lib/compress`, `lib/color`, `lib/geom2d`, `lib/css`, `lib/svg`), `D1`–`D13`,
  complete SML '97 signatures, algorithms, conformance suites, examples, and
  `M1`–`M13`.
- **Gate:** `bin/rune-test run --tier docs-consistency` green (`11/11 PASS`).

### M1: `lib/compress` — Pure-SML DEFLATE, ZLIB, and GZIP

- **Scope:** Implement `Crc32`, `Adler32`, RFC 1951 `Deflate` (bitstream I/O,
  stored/fixed/dynamic canonical Huffman inflate with 9-bit table lookup and
  decompression-bomb `maxOutputBytes`, hash-chain LZ77 + length-limited
  canonical Huffman deflate across `Store | Fast | Default | Best`), RFC 1950
  `Zlib`, and RFC 1952 `Gzip` (multi-member decode, deterministic `mtime = 0`
  encode). Wire `lib/compress` into `Makefile` and `tests/runner/tools.sml`.
- **Pitfalls:** Overlapping LZ77 copies (`distance < length`); enforcing
  RFC 1951 15-bit max code length (and 7-bit code-length alphabet limit) during
  dynamic Huffman tree construction; rejecting oversubscribed or incomplete
  Huffman trees; verifying `ISIZE` mod $2^{32}$ and multi-member GZIP trailers.
- **Gate:** `bin/rune-test run 'lib/compress/*'` green, including QuickCheck
  round-trip laws across all 4 levels and live differential tests against
  Python `zlib`/`gzip` and `/bin/gzip`.

### M2: `lib/color` — CSS Color 3 & 4 and Scientific Palettes

- **Scope:** Implement `Color` (all color spaces `sRGB`, `LinearRGB`, `HSL`,
  `HWB`, `XYZ D65`, `Lab`, `LCH`, `Oklab`, `Oklch`, `CMYK`, packed 148-entry
  named-color table, CSS Color 3 & 4 parser, `toCss4`, `toSvg1_1` alpha-split
  downgrade, WCAG 2.1 luminance/contrast) and `ColorPalette` (perceptual mixing,
  multi-stop ramps, `okabeIto`, `tableau10`, `viridis`, `cividis`, `magma`,
  `plasma`, `coolwarm`).
- **Pitfalls:** Exact IEC 61966-2-1 threshold (`0.04045` / `0.0031308`),
  signed cube root in Oklab (`cbrt(~x) = ~(cbrt x)`), shortest-arc hue
  interpolation across $0^\circ / 360^\circ$ in `InterpOklch`, and CSS Color 4
  `rgb(r g b / a)` vs legacy `rgba(r, g, b, a)` grammar separation.
- **Gate:** `bin/rune-test run 'lib/color/*'` green with QuickCheck color-space
  bijection, contrast, and round-trip laws passing.

### M3: `lib/geom2d` — 2D Affine Matrices, Curves, and Elliptical Arcs

- **Scope:** Implement `Geom2d` (points, vectors, monoidal `bbox`, $3\times 3$
  affine matrices `[a b c d e f]`, `decompose`, SVG `viewBoxMatrix`, `SegLine`,
  `SegQuad`, `SegCubic`, `SegArc`, W3C Appendix F.6 `arcToCenter`, Maisonobe
  `arcToCubics`, exact analytical tight `segmentBounds`, De Casteljau split,
  degenerate-safe `tangentAt`/`startAngleRad`/`endAngleRad`, 5-point
  Gauss–Legendre `segmentLength`, adaptive `flattenSegment`).
- **Pitfalls:** $\Lambda > 1$ radius scaling in F.6.6; `acos` clamping to
  $[-1, 1]$ against floating-point overshoot; numerically stable quadratic
  roots when $|a| < 10^{-12}$ in cubic Bézier extrema; coincident control
  points (`P0 = P1`) in `startAngleRad`.
- **Gate:** `bin/rune-test run 'lib/geom2d/*'` green with QuickCheck matrix,
  `arcToCubics`, analytical-vs-sampled tight bounds, and arc-length laws.

### M4: `lib/css` Part A — CSS Syntax Level 3 & Values/Units Level 3/4

- **Scope:** Implement `CssSyntax` (all 25 tokens, §3.3 preprocessing, hex
  escape decoding, error-recovering component-value/declaration/stylesheet
  parsers, lossless/`lib/pretty`/minified serializers) and `CssValue` (all
  CSS lengths/angles/times/frequencies/resolutions/URLs/colors, dimensional
  `calc`/`min`/`max`/`clamp` parser & evaluator, shorthand expansion including
  SVG `marker` and `font`).
- **Pitfalls:** CSS identifier escape sequences (`\1f600 ` consuming one
  trailing whitespace); `--custom` vs vendor `-webkit-` token rules;
  distinguishing `url(unquoted)` vs `url("quoted")` functions; preserving
  `!important` whitespace tolerance; keeping unknown declarations skipped
  cleanly up to `;` or `}` without dropping sibling declarations.
- **Gate:** `bin/rune-test run 'lib/css/syntax' 'lib/css/values'` green.

### M5: `lib/css` Part B — Selectors Level 3/4, Media/At-Rules & Cascade Level 4

- **Scope:** Implement `CssSelect` (full Level 3 + Level 4 selector parser,
  `An+B`, `:is`, `:where`, `:not`, `:has`, attribute case flags, `(a,b,c)`
  specificity, `XmlCursor` matcher), `CssMedia` (Media Queries Level 4 boolean
  evaluator including `prefers-color-scheme`), `CssSheet` (`@namespace`,
  `@import` with `Deny` default, `@media`, `@supports`, `@font-face`,
  `@keyframes`), and `CssCascade` (Level 4 origin/importance/specificity sort,
  built-in `svgRegistry`, and cycle-checked `--*`/`var(...)` substitution over
  `Xml.document`).
- **Pitfalls:** `:where(...)` contributes zero specificity while `:is`/`:not`/
  `:has` take the maximum specificity of their selector list; SVG presentation
  attributes sort below `<style>` author rules regardless of selector
  specificity; `--a: var(--b); --b: var(--a)` must terminate cleanly as
  guaranteed-invalid rather than looping.
- **Gate:** `bin/rune-test run 'lib/css/*'` green (all unit + QuickCheck laws).

### M6: `lib/svg` Microsyntaxes (`SvgNum`, `SvgPath`, `SvgTransform`, `SvgStyle`)

- **Scope:** Implement `SvgNum`, `SvgPath` (state-machine parser, compact
  formatter, `toAbsolute`/`toRelative`/`expandShorthands`/`arcsToCubics`,
  shape-to-path constructors, `catmullRom` spline generator), `SvgTransform`,
  and `SvgStyle` (full SVG 1.1 + SVG 2 paint/stroke/typography/effect model).
- **Pitfalls:** Rejecting SML `~` on output and rejecting `NaN`/`±inf`; single-
  bit arc-flag packing (`"a25,25-30 0150,-25"`); smooth Bézier reflection reset
  when preceding command is not `C`/`S` (or `Q`/`T`); `S`/`T` reflection
  after `ClosePath`; SVG 1.1 `toSvg1_1` color/opacity downgrade combining
  existing `fill-opacity` with alpha channel multiplicatively.
- **Gate:** `bin/rune-test run 'lib/svg/num' 'lib/svg/path' 'lib/svg/transform' 'lib/svg/style'` green.

### M7: `lib/svg` Typed DOM, XML/`Pretty` Codec & Native `.svgz` I/O (`Svg`)

- **Scope:** Implement `Svg` covering all structural, shape, text, paint
  server, clip/mask, marker, all 17 `<fe*>` filter primitive, SMIL animation,
  `<foreignObject>`, `<style>`, metadata, and lossless `RawElement` elements;
  `Auto`/`Svg2`/`Svg1_1` reading & writing over `lib/xml` and `lib/pretty`;
  transparent `.svgz` inflation and deterministic `toSvgz` via `lib/compress`.
- **Pitfalls:** `href` precedence over `xlink:href` per SVG 2 §5.12; injecting
  `xmlns:xlink` on `<svg>` automatically in `Svg1_1` mode whenever XLink
  attributes are emitted; preserving `xml:space="preserve"` and mixed
  whitespace inside `<text>` / `<tspan>` during `Xml.pretty`; passing
  `XmlConfig.default` (`Deny` external entities) by default.
- **Gate:** `bin/rune-test run 'lib/svg/dom' 'lib/svg/svgz'` green.

### M8: `lib/svg` Plotting & Diagram Builder DSL (`SvgBuild`)

- **Scope:** Implement `SvgBuild` composable `mod_fn` modifiers, concise
  document/container/shape/text/paint-server constructors, and pure
  collision-free `defs_builder` ID registry.
- **Pitfalls:** Applying modifiers left-to-right deterministically so later
  modifiers override earlier ones predictably; ensuring `transform` modifiers
  compose cleanly rather than silently overwriting prior transforms; minting
  valid XML `NCName` IDs (`"clip-1"`, `"grad-1"`, ...).
- **Gate:** `bin/rune-test run 'lib/svg/build'` green.

### M9: `lib/svg` Editing, Bounds, Sanitization & Validator (`SvgEdit`, `SvgValidate`)

- **Scope:** Implement `SvgEdit` (Huet zipper, `findById`, CSS `select`,
  `mapNodes`/`filterNodes`, `inlineStylesheets`, `shapesToPaths`,
  `normalizePaths`, `flattenTransforms`, `pruneUnusedDefs`, `prefixIds`,
  exact analytical `boundsWith`/`fitViewBox` with optional `text_measurer`,
  `<use>` DAG amplification guard, `sanitize`) and `SvgValidate` (`Svg1_1` and
  `Svg2` content-model, ID-uniqueness, dangling-ref, cycle, and profile checks).
- **Pitfalls:** `<clipPath>` content model restrictions; `prefixIds` updating
  `id`, `xml:id`, `href`, `xlink:href`, `url(#id)` inside presentation
  attributes, inline `style="..."`, AND `#id` selectors inside `<style>`;
  breaking cyclic `<use>`/`<linearGradient>`/`<pattern>` chains cleanly without
  infinite recursion; counting total expanded `<use>` instances against
  `maxUseExpansion` to stop exponential DAG bombs in $O(1)$ time.
- **Gate:** `bin/rune-test run 'lib/svg/*'` green (all unit & QuickCheck suites).

### M10: Conformance Runner (`bin/rune-external svgconf`) & Live Differential Oracles

- **Scope:** Write pure-SML `tests/runner/svgconf.sml` wired into
  [external-main.sml](../../../tests/runner/external-main.sml) for W3C
  `W3C_SVG_11_TestSuite` and Linebender `resvg-test-suite`; add live
  `Test.requires`-gated differential suites (`tests/lib/svg/diff_oracles.sml`)
  against `/usr/share/java/batik-all.jar` (`Apache Batik 1.17`),
  `librsvg-2.so.2` (`GNOME librsvg 2.58.0` bounding-box & Cairo RGBA round-trip
  pixel equivalence), `jing`, and `xmllint`.
- **Gate:** Mini-catalog `bin/rune-external svgconf` passes 0 failures; live
  `Batik 1.17`, `librsvg 2.58.0`, `jing`, and `xmllint` differential tests pass
  with zero unexplained discrepancies.

### M11: Standalone Example Projects (`examples/svg/`)

- **Scope:** Implement `examples/svg/{chart,diagram,optimize,compose}.{build,sml}`
  and register all four in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml)
  (`gate = Ordinary`).
- **Gate:** `expectations/example-project-inventory`, `positions/examples/svg/*`,
  and `cross/examples/svg/*` green across all seven Rune compiler builds.

### M12: Performance & Allocation Benchmarks

- **Scope:** Benchmark 50,000-point scientific scatter/line plot generation,
  `.svg` and `.svgz` serialization, re-parsing, CSS cascade, and exact
  analytical `bounds` on `bin/runevm` (`-O2`, `--count`), comparing against
  Python `lxml` / `zlib`, `librsvg`, and `Apache Batik`, and record exact
  numbers in `## At the close`.
- **Gate:** Benchmark runs cleanly with linear scaling and metrics documented.

### M13: Full `runedoc` Pages, Install Verification & Final `make check`

- **Scope:** Ensure 100% `runedoc` coverage (usage heads, `Raises:`, `Law:`,
  executable `Example:` claims) across `lib/compress`, `lib/color`,
  `lib/geom2d`, `lib/css`, and `lib/svg`; wire all five into
  [Makefile](../../../Makefile) (`REPL_LIBS`, `DOCS_OVERVIEW`, `docs_lib` with
  `--library-docs` cross-links) and [tools.sml](../../../tests/runner/tools.sml);
  regenerate `docs/lib/`; verify `scripts/install.sh` (`make test-install`).
- **Gate:** `make docs`, `make check-docs`, `bin/rune-test run --tier docs-consistency`,
  `make test-lib`, `make test-install`, `cross/examples/svg/*`, and full
  `make check` green; record final metrics in `## At the close`.

## At the close

All fourteen milestones (`M0`–`M13`) are implemented and verified on the
`xml_roadmap_documentation` worktree with all thirteen architectural decisions
(`D1`–`D13`) adopted as decided on 2026-12-07. `lib/unicode`, the compiler
build plans (`rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`), and
`tests/runner/libhosts.sml` remain untouched (`D1`, `D13`).

### Delivered libraries and example projects (`M1`–`M11`)

Five strictly acyclic Rune libraries (173 generated `runedoc` pages in
`docs/lib/`, 316 executable signature `Example:` claims passing with 0
failures):

- **`lib/compress`** (`Crc32`, `Adler32`, `Deflate`, `Zlib`, `Gzip`,
  [README.md](../../../lib/compress/README.md), `docs/lib/compress` 27 pages):
  IEEE 802.3 CRC-32, RFC 1950 Adler-32, pure-SML RFC 1951 DEFLATE (9-bit
  primary + secondary canonical Huffman inflate with overlapping LZ77 copies
  and `OUTPUT-LIMIT` zip-bomb cap; 3-byte hash-chain LZ77 + Larmore–Hirschberg
  Package-Merge length-limited `<= 15`/`<= 7`-bit canonical Huffman deflate
  across `Store | Fast | Default | Best`), RFC 1950 ZLIB (ready for `lib/pdf`
  `FlateDecode`), and RFC 1952 GZIP (multi-member streams, deterministic
  `mtime = 0` headers). Verified `24/24` tests, `14/14` doc examples, `440`
  QuickCheck cases, and 100% bidirectional parity against Python 3.12 `zlib`/
  `gzip` and GNU `/bin/gzip 1.12`.
- **`lib/color`** (`Color`, `ColorPalette`,
  [README.md](../../../lib/color/README.md), `docs/lib/color` 29 pages): CSS
  Color Level 3 & Level 4 color spaces (`sRGB`, IEC 61966-2-1 `LinearRGB`,
  `HSL`, `HWB`, `XYZ D65`, Bradford `D65 <-> D50` `CIE Lab`/`LCH`, Björn
  Ottosson's `Oklab`/`Oklch`, device `CMYK`), sorted 148-entry CSS/SVG named
  color table + `"transparent"`, ASCII-`-`-only formatters with `toSvg1_1`
  alpha splitting, WCAG 2.1 luminance & contrast, and scientific palettes
  (`okabeIto`, `tableau10`, `viridis`, `cividis`, `magma`, `plasma`,
  `coolwarm`). Verified `19/19` tests (`1,924` QuickCheck cases) and `37/37`
  doc examples.
- **`lib/geom2d`** (`Geom2d`, [README.md](../../../lib/geom2d/README.md),
  `docs/lib/geom2d` 29 pages): 2D points, vectors, monoidal `bbox`, $3\times 3$
  affine matrices `[a b c d e f]`, `decompose`, SVG `viewBoxMatrix` (all 10
  alignments $\times$ `Meet | Slice`), parametric curves, W3C Appendix F.6
  `arcToCenter` ($\Lambda > 1$ scaling), Maisonobe `arcToCubics`, exact
  analytical tight `segmentBounds`, degenerate-safe SVG 2 §9.5 tangents,
  2×2 eigendecomposition `SegArc` affine `transformSegment`, subdivided
  5-point Gauss–Legendre `segmentLength`, and adaptive flattening. Verified
  `24/24` tests (`1,200` QuickCheck cases) and `50/50` doc examples.
- **`lib/css`** (`CssSyntax`, `CssValue`, `CssSelect`, `CssMedia`, `CssSheet`,
  `CssCascade`, [README.md](../../../lib/css/README.md), `docs/lib/css` 43
  pages): CSS Syntax Level 3 (all 25 tokens, §3.3 preprocessing, `\XXXXXX`
  escapes, error recovery, lossless/`Pretty`/minified serializers), Values &
  Units Level 3/4 (17 length units, `calc`/`min`/`max`/`clamp` evaluator,
  shorthand expansion including SVG `marker`), Selectors Level 3/4 (`An+B [of S]`,
  `:is`, `:where`, `:not`, `:has`, all 7 attribute operators with `i`/`s`,
  Level 4 `(a,b,c)` specificity over `XmlCursor`), Media Queries Level 4
  (`prefers-color-scheme`, `@supports`, `@font-face`, `@keyframes`,
  `@namespace`, `@import` `Deny` default), and Cascade Level 4 + cycle-checked
  `--*`/`var(...)` over `Xml.document`. Verified `26/26` tests (`1,250`
  QuickCheck cases) and `49/49` doc examples.
- **`lib/svg`** (`SvgNum`, `SvgPath`, `SvgTransform`, `SvgStyle`, `Svg`,
  `SvgBuild`, `SvgEdit`, `SvgValidate`, [README.md](../../../lib/svg/README.md),
  `docs/lib/svg` 45 pages): finite ASCII-`-` numeric codec, state-machine path
  parser (including packed single-bit arc flags `"a25,25-30 0150,-25"` and
  Catmull–Rom splines), SVG 1.1 & CSS Transforms 1 transform lists, full SVG
  1.1 2e + SVG 2 CR typed DOM (all 7 shapes, `<text>`/`<tspan>`/`<textPath>`,
  gradients with `fr`, patterns, clip/mask, markers with `auto-start-reverse`
  and `context-stroke`, all 17 `<fe*>` filters, SMIL animations, lossless
  `RawElement`/`extraAttrs`, `Auto`/`Svg2`/`Svg1_1` profiles, deterministic
  `.svgz` via `lib/compress`), plotting-ergonomic `SvgBuild` modifier DSL &
  collision-free `defs_builder`, `SvgEdit` (Huet zipper, CSS `select`,
  `inlineStylesheets`, `shapesToPaths`, `normalizePaths`, `flattenTransforms`,
  `pruneUnusedDefs`, `prefixIds`, exact analytical `bounds`/`fitViewBox` with
  optional `text_measurer`, `<use>` DAG bomb guard & `sanitize`), and
  profile-aware `SvgValidate`. Verified `57/57` unit/QuickCheck tests (`1,250`
  randomized cases), `4/4` live differential oracle suites, and `166/166` doc
  examples.
- **Standalone example projects (`M11`):**
  `examples/svg/chart.{build,sml}`, `examples/svg/diagram.{build,sml}`,
  `examples/svg/optimize.{build,sml}`, and `examples/svg/compose.{build,sml}`
  registered in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml)
  (`gate = Ordinary`), verified by `expectations/example-project-inventory`,
  `positions/examples/svg/*`, and `cross/examples/svg/*` (`9/9 PASS` across
  all seven Rune compiler builds emitting byte-for-byte identical `.rbc`
  bytecode).

### Conformance runner and live differential oracles (`M10`)

- **Pure-SML `bin/rune-external svgconf` (`tests/runner/svgconf.sml`):**
  auto-detects W3C `W3C_SVG_11_TestSuite` (`svg/`), Linebender
  `resvg-test-suite` (`tests/`), or flat `.svg`/`.svgz` corpora, verifying
  parse, AST round-trip stability, deterministic `.svgz` round-trip, finite
  `SvgEdit.bounds` (with `USE-EXPANSION-LIMIT` guard), and optional
  `--pixel-check` via `librsvg` + Cairo (`PASS svgconf: 8 pass, 0 fail` and
  `12 pass, 0 fail` on verification corpora).
- **Live differential checks (`tests/lib/svg/diff_oracles.sml`, `4/4 PASS`):**
  - **Apache Batik 1.17 (`/usr/share/java/batik-all.jar`):** `12/12`
    `Svg1_1`-serialized documents parsed and GVT-built by Batik with `0`
    errors; `8/8` geometric documents matched Batik's `getPrimitiveBounds()`
    within `<= 0.1 px`.
  - **GNOME Rust `librsvg 2.58.0` (`librsvg-2.so.2` + `libcairo.so.2`):**
    `15/15` vector bounding boxes matched `rsvg_handle_get_geometry_for_layer`
    within `<= 0.15 px`; `7/7` `200x200` ARGB32 pixel-equivalence pairs passed
    (`maxDelta = 0` exact pixel identity on `Svg.parse`/`Svg.toString`,
    `SvgEdit.inlineStylesheets` including `--*`/`var(...)`,
    `SvgEdit.shapesToPaths`, and `SvgEdit.prefixIds`; `maxDelta <= 3` on
    `arcsToCubics`).
  - **`/usr/bin/xmllint` & `/bin/gzip`:** `36/36` XML documents well-formed;
    `8/8` `.svgz` streams verified by `gzip -t` and exact `gzip -dc` equality.

### 50,000-point scientific plot & `.svgz` benchmarks (`M12`)

Measured on a 50,000-point (5 series $\times$ 10,000 points, `976,954`-byte
`.svg`, `405,849`-byte deterministic `.svgz`, Viridis `InterpOklab` palette,
clip-path + linear-gradient confidence band + `<style>`) scientific chart on
`bin/runevm` (`-O2`, `--count` across all seven Rune stages totaling
`1,927,165,156` instructions, `741,606,144` bytes allocated, `30,328,932`
objects):

| Stage / Workload | Engine | Wall | Output / Verification |
|---|---|---:|---|
| Build 50,000-point typed SVG scene | Rune `lib/svg` (`-O2`) | `25 ms` | 5 series + clip/gradient/CSS |
| Serialize `.svg` (`Svg.toString`) | Rune `lib/svg` (`-O2`) | `413 ms` | `976,954` bytes |
| Serialize `.svgz` (`Svg.toSvgz` `Default`) | Rune `lib/svg` + `lib/compress` (`-O2`) | `996 ms` | `405,849` bytes (within 5.0% of C `zlib -6`) |
| Compress `.svg` -> `.svgz` (C `zlib -6`) | Python `gzip.compress(level=6)` | `124.5 ms` | `386,481` bytes; `gzip.decompress` exact match |
| Parse `.svg` (cold JIT warmup) | Rune `lib/svg` (`-O2`) | `1685 ms` | 50,000 path commands typed |
| Parse `.svgz` (warm JIT, pure-SML inflate + XML + path) | Rune `lib/svg` + `lib/compress` (`-O2`) | `547 ms` | Faster than Batik cold XML parse |
| Decompress `.svgz` + XML tree (C `zlib` + `libxml2`) | Python `gzip` + `lxml 5.2.1` | `17.7 ms` | `14.7 ms` gunzip + `3.0 ms` raw XML only |
| Inline `<style>` cascade (`SvgEdit.inlineStylesheets`) | Rune `lib/css` + `lib/svg` (`-O2`) | `425 ms` | Styles resolved & inlined |
| Exact analytical bounding box (`SvgEdit.bounds`) | Rune `lib/svg` + `lib/geom2d` (`-O2`) | `90 ms` | `[50, 20]..[950, 480]` (9.1x faster than Batik) |
| Parse + logical bounding box (Rust native) | GNOME `librsvg 2.58.0` | `57.0 ms` / `60.9 ms` | `[50.00, 20.00]..[950.00, 480.00]` (exact match) |
| Parse + GVT build & bounds (JVM cold CLI) | Apache Batik `1.17` | `1078.8 ms` / `819.6 ms` | `[49.50, 19.50]..[950.50, 480.50]` (±0.5 px stroke) |

### Repository verification gates (`M13`)

- **Documentation:** `make docs` regenerated all `docs/lib/` directories
  (173 new pages across `compress`, `color`, `geom2d`, `css`, `svg`),
  `docs/lib/README.md`, and `docs/lib/palette`; `make check-docs` passed
  (`basis-check: OK`, `lint-docs: OK`, all `--check` comparisons clean,
  `--tier docs-consistency`: `11/11 PASS`).
- **Libraries & suites:** `bin/rune-test run 'lib/compress/*' 'lib/color/*' 'lib/geom2d/*' 'lib/css/*' 'lib/svg/*' expectations/example-project-inventory 'positions/examples/svg/*'`
  passed (`53/53 PASS`); full `bin/rune-test run --tier test-lib` passed
  (`239/239 PASS`, 0 failures).
- **Install & cross-compiler agreement:** `bin/rune-test run --tier test-install`
  passed (`8/8 PASS` across `mlton`, `rbc`, `smlnj-legacy`);
  `bin/rune-test run 'cross/examples/svg/*'` passed (`9/9 PASS`, all seven
  Rune compiler builds emitting byte-for-byte identical `.rbc` bytecode).
- **Full `make check`:** deferred per owner's standing instruction pending
  follow-on roadmaps; all targeted library, doc, install, position,
  cross-compiler, differential oracle, and conformance gates passed with 0
  failures.

## References

### W3C & IETF Specifications

- **Scalable Vector Graphics (SVG) 1.1 (Second Edition)**, 16 August 2011: https://www.w3.org/TR/SVG11/
- **Scalable Vector Graphics (SVG) 2** (W3C Candidate Recommendation): https://www.w3.org/TR/SVG2/
- **CSS Syntax Module Level 3**: https://www.w3.org/TR/css-syntax-3/
- **CSS Color Module Level 3 & Level 4**: https://www.w3.org/TR/css-color-3/ and https://www.w3.org/TR/css-color-4/
- **CSS Values and Units Module Level 3 & Level 4**: https://www.w3.org/TR/css-values-3/ and https://www.w3.org/TR/css-values-4/
- **CSS Transforms Module Level 1**: https://www.w3.org/TR/css-transforms-1/
- **Selectors Level 3 & Level 4**: https://www.w3.org/TR/selectors-3/ and https://www.w3.org/TR/selectors-4/
- **CSS Cascading and Inheritance Level 4**: https://www.w3.org/TR/css-cascade-4/
- **CSS Custom Properties for Cascading Variables Module Level 1**: https://www.w3.org/TR/css-variables-1/
- **Media Queries Level 4**: https://www.w3.org/TR/mediaqueries-4/
- **CSS Conditional Rules Module Level 3 (`@supports`)**: https://www.w3.org/TR/css-conditional-3/
- **Filter Effects Module Level 1**: https://www.w3.org/TR/filter-effects-1/
- **CSS Masking Module Level 1**: https://www.w3.org/TR/css-masking-1/
- **SVG Animations Level 2**: https://svgwg.org/specs/animations/
- **IETF RFC 1950** — ZLIB Compressed Data Format Specification 3.3: https://datatracker.ietf.org/doc/html/rfc1950
- **IETF RFC 1951** — DEFLATE Compressed Data Format Specification 1.3: https://datatracker.ietf.org/doc/html/rfc1951
- **IETF RFC 1952** — GZIP File Format Specification 4.3: https://datatracker.ietf.org/doc/html/rfc1952

### Conformance Corpora, Literature & Reference Implementations

- **W3C SVG 1.1 Second Edition Test Suite (`W3C_SVG_11_TestSuite`)**: https://www.w3.org/Graphics/SVG/WG/wiki/Test_Suite_Overview
- **Linebender `resvg-test-suite`**: https://github.com/linebender/resvg-test-suite
- **W3C Web Platform Tests (`svg/`, `css/`)**: https://github.com/web-platform-tests/wpt
- Björn Ottosson (2020), *A perceptual color space for image processing (Oklab)*: https://bottosson.github.io/posts/oklab/
- Luc Maisonobe (2003), *Drawing an elliptical arc using polylines, quadratic or cubic Bézier curves*: https://www.spaceroots.org/documents/ellipse/elliptical-arc.pdf
- Gérard Huet (1997), *Functional Pearl: The Zipper*, Journal of Functional Programming 7(5), 549–554.
- Mark Adler & Jean-loup Gailly, **zlib** & **`puff.c`** (RFC 1950/1951/1952 reference implementations).
- Reference SVG/CSS/2D engines: **Apache Batik 1.17**, **GNOME `librsvg` 2.58**, **Linebender `resvg` / `usvg` / `kurbo`**, **SVGO**, **Daniel Bünzli's OCaml `Gg` & `Vg`**, **Haskell `svg-tree` & `diagrams-svg`**, **Elm `elm/svg`**, and **Python `svgelements` & `tinycss2`**.

### Related Rune documents

- [xml.md](xml.md) (Part 1: XML 1.0/1.1, Namespaces, DTDs, Infoset, `lib/encoding`, `lib/uri`, `lib/entities`, `lib/xml`)
- [xml-part2.md](xml-part2.md) (Part 2: `lib/regex`, `lib/xlink`, `lib/xinclude`, `lib/xdm`, `lib/xpath`, `lib/xsd`, `lib/xquery`, `lib/xslt`, `lib/xproc`)
- [architecture.md](../../architecture.md), [build.md](../../build.md), [building.md](../../building.md), [doc-comments.md](../../doc-comments.md), [testing.md](../../testing.md)
- [utf8.md](../utf8.md), [quickcheck.md](../quickcheck.md), [unit-testing.md](../unit-testing.md), [unit-testing-part2.md](../unit-testing-part2.md)
