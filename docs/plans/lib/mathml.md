# Roadmap: Mathematical Markup Language (`lib/mathml`) — W3C MathML 3.0, MathML Core, and MathML 4.0

Rune already has a rich foundation of W3C XML, styling, font, vector graphics, office-document, and numerical/symbolic mathematics libraries: `lib/xml` (XML 1.0/1.1 + Namespaces + DTD + `XmlConfig.withPredefinedEntities`), `lib/entities` (all 2,125 W3C HTML/MathML named character entities), `lib/relaxng` (ISO/IEC 19757-2 RELAX NG XML & Compact syntax validator), `lib/css` (CSS Syntax/Values/Selectors/Cascade Level 4), `lib/opentype` (sfnt/TrueType/CFF/GSUB/GPOS), `lib/font` (BiDi, shaping, and `FontMath` OpenType `MATH` + LaTeX layout), `lib/draw` + `lib/svg` + `lib/pdf` (2D vector scene graph, SVG 1.1/2, PDF 2.0, rasterization), `lib/rational` + `lib/math` + `lib/realinf` + `lib/logic` (exact rational, complex, linear algebra, arbitrary-precision ball arithmetic, and logic), plus partial ad-hoc math bridges in `lib/odf` (`OdfMath`, 15-constructor Presentation MathML subset) and `lib/ooxml` (`OoxmlMath`, OMML `m:oMath`).

This roadmap plans **`lib/mathml`** — a full-specification, pure Standard ML '97 Mathematical Markup Language library covering **W3C MathML 3.0 (2nd Edition)**, **W3C MathML Core**, and **W3C MathML 4.0 (`intent` & `arg` accessibility)** — together with targeted, backwards-compatible cross-library refactors in `lib/entities`, `lib/css`, `lib/opentype`, `lib/font`, `lib/markdown`, `lib/odf`, and `lib/ooxml`.

All four architectural scope decisions were confirmed by the owner on 2026-12-15:
1. Single demand-loaded `RuneOnly` 13-module `lib/mathml` under `annotate "demand" in` (`D1`).
2. Promote the complete ISO/IEC 14496-22 §6.3.6 OpenType `MATH` binary reader/builder from private `lib/font/font_ot_tables.sml` into a sealed public `OpenTypeMath` (`OPENTYPE_MATH`) module in `lib/opentype` (`D2`).
3. Include full MathML 4.0 `intent`/`arg` + ClearSpeak/SimpleSpeak speech (`MathmlIntent`, `D7`) AND certified/symbolic Content MathML evaluation over `lib/rational`/`lib/math`/`lib/realinf`/`lib/logic` (`MathmlEval`, `D11`).
4. Apply all cross-library refactors (`lib/entities` MathML DTD catalog, `lib/css` `mathmlRegistry`, `lib/opentype` `OpenTypeMath` + `lib/font` delegation, `lib/markdown` `toHtmlWithMath`, `lib/odf` `OdfMath` delegation onto `lib/mathml`, and `lib/ooxml` bidirectional OMML <-> MathML).

---

## Status

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote roadmap to `docs/plans/lib/mathml.md` | Owner approval | Done |
| **M1** | Cross-library refactors: `lib/entities` MathML DTD catalog, `lib/css` `mathmlRegistry`, `lib/opentype` public `OpenTypeMath` + `lib/font` delegation, `lib/markdown` `toHtmlWithMath` | M0 | Done |
| **M2** | Core data model, limits, Operator Dictionary & Unicode `mathvariant` tables (`MathmlError`, `MathmlLimits`, `MathmlOpDict`, `MathmlTypes`) | M1 | Done |
| **M3** | Strict & HTML5-entity XML codec, §2.1.7 whitespace normalization, inferred `<mrow>`, `<mfenced>` expansion, parallel markup & builder DSL (`MathmlXml`, `MathmlBuild`) | M2 | Done |
| **M4** | Full MathML 3.0 Content MathML: Strict + Pragmatic AST, all 12 OpenMath CDs, §4.6 `toStrict`/`fromStrict`, cycle-safe `<share>`, and `toPresentation` (`ctop`) (`MathmlContent`) | M3 | Done |
| **M5** | Symbolic & certified Content MathML evaluator (`MathmlEval`: `Rat`, `Complex`, `LinAlg`, `RealBall`/`RealInf`, `Logic`, symbolic `diff`/simplification) | M4 | Done |
| **M6** | MathML 4.0 `intent` & `arg` parser, `$arg` resolver, Core Intent Properties, and ClearSpeak/SimpleSpeak accessibility speech generator (`MathmlIntent`) | M3 | Done |
| **M7** | Multi-profile static + embedded W3C RELAX NG validator (`MathmlValidate`: `MathmlCore`, `Mathml3Presentation`, `Mathml3StrictContent`, `Mathml3Full`, `Mathml4`) | M4, M6 | Done |
| **M8** | Bidirectional LaTeX math <-> Presentation MathML converter (`MathmlLatex`) | M3 | Done |
| **M9** | Complete MathML Core + MathML 3.0 OpenType `MATH` layout & multi-backend rendering (`MathmlLayout`, `MathmlDraw` -> `Draw.scene`, `Svg.document`, `Image.t`/PNG, `FontMath.math_box`, PDF via `PdfDraw`) | M1, M3, M4 | Done |
| **M10** | Office-format unification: refactor `lib/odf` (`OdfMath`) onto `lib/mathml` and add ISO 29500-1 bidirectional OMML <-> MathML in `lib/ooxml` (`OoxmlMath`) | M3, M8, M9 | Done |
| **M11** | Unit, QuickCheck, benchmark, 16 MiB fixed-heap bomb proof (`mathml/@bomb-bound`), and multi-engine conformance runner (`bin/rune-external mathmlconf`: W3C MathML 3 Suite, WPT `mathml/`, MathML 4 Intent, Jing, `xsltproc`, SymPy 1.12, `fontTools`, optional MathCAT/LaTeXML/MathJax/Firefox) | M2–M10 | Done |
| **M12** | 4 `RuneOnly` examples under `examples/mathml/`, repo wiring (`Makefile`, `AGENTS.md`, `tests/runner/*`), `make docs && make check-docs`, full targeted verification | M11 | Done |

---

## Cross-Library Audit & Refactoring Matrix (`M1` & `M10`)

| Target Library | Files | Refactor / Addition | Rationale |
|---|---|---|---|
| **`lib/entities`** (`M1`) | `entities.sml` | Extend `Entities.resolveCatalog` with W3C MathML 2.0/3.0 & XHTML+MathML+SVG DTD Public/System IDs (`-//W3C//DTD MathML 2.0//EN`, `-//W3C//DTD MathML 3.0//EN`, `-//W3C//DTD XHTML 1.1 plus MathML 2.0//EN`, `-//W3C//DTD XHTML 1.1 plus MathML 2.0 plus SVG 1.1//EN`, `mathml2.dtd`, `mathml3.dtd`, `xhtml-math11-f.dtd`, `xhtml-math-svg.dtd`, `xhtml-math-svg-flat.dtd`). | Enables `XmlConfig.W3cCatalog` to parse W3C MathML 2.0/3.0 Test Suite documents with named entities offline and XXE-safely. |
| **`lib/xml`** (reused directly) | *(no edits needed — `XmlConfig.withPredefinedEntities` already exists!)* | Reuse `XmlConfig.W3cCatalog` for strict XML + MathML DTDs and `XmlConfig.withPredefinedEntities` for DTD-less HTML5/MathML Core fragments. | Zero duplication; preserves strict XML 1.0 compliance. |
| **`lib/css`** (`M1`) | `css_cascade_sig.sml`, `css_cascade.sml` | Add `CssCascade.mathmlRegistry` and `CssCascade.defaultMathmlConfig` supporting MathML Core CSS properties (`math-style`, `math-depth`, `math-shift`, `direction`, `color`, `background-color`, `font-*`, `display`, `visibility`, `padding-*`, `margin-*`, `border-*`) and MathML presentation attributes. | Shares one Level 4 CSS cascade engine across `lib/svg` and `lib/mathml`. |
| **`lib/opentype` + `lib/font`** (`M1`) | `lib/opentype/opentype_math{,_sig}.sml`, `library.build`; `lib/font/font_ot_tables.sml` | Promote ISO/IEC 14496-22 §6.3.6 OpenType `MATH` binary reader & builder from private `FontOtTables` into public `OpenTypeMath` (`OPENTYPE_MATH`) in `lib/opentype`; delegate `FontOtTables` to `OpenTypeMath`. | Eliminates duplication and enables direct `fontTools` differential testing of `OpenTypeMath`. |
| **`lib/markdown`** (`M1`) | `md_sig.sml`, `md.sml`, `md_html.sml` | Add `Md.toHtmlWithMath : MdConfig.html_config * ({display : bool, tex : string} -> string) -> MdAst.document -> string`. | Allows Markdown `$...$`/`$$...$$` to render native `<math>` without coupling `lib/markdown` to `lib/mathml`. |
| **`lib/odf`** (`M10`) | `odf_math{,_sig}.sml`, `library.build` | Delegate `OdfMath` Presentation MathML XML codec and LaTeX/`FontMath` conversion onto `lib/mathml`, adding `toMathml`/`fromMathml` while keeping existing `OdfMath.mathml` backwards-compatible. | Removes the ad-hoc 15-constructor MathML parser duplicated in `lib/odf`. |
| **`lib/ooxml`** (`M10`) | `ooxml_math{,_sig}.sml`, `library.build` | Add ISO/IEC 29500-1 §22.1 bidirectional `OoxmlMath.toMathml` and `OoxmlMath.fromMathml`. | Completes Word `.docx` OMML <-> W3C MathML interoperability. |

---

## Architectural & Design Decisions (`D1`–`D14`)

- **D1:** Single demand-loaded 13-module `RuneOnly` `lib/mathml` under `annotate "demand" in`.
- **D2:** Promote ISO/IEC 14496-22 §6.3.6 OpenType `MATH` binary table reader & builder into sealed `OpenTypeMath` in `lib/opentype`, delegated by `lib/font`.
- **D3:** Dual-profile strict XML (`XmlConfig.W3cCatalog`) + opt-in HTML5 named-entity parsing (`XmlConfig.withPredefinedEntities`).
- **D4:** Explicit spec profiles (`MathmlCore`, `Mathml3Presentation`, `Mathml3StrictContent`, `Mathml3Full`, `Mathml4`) with lossless `PresRaw`/`CRaw`/`extraAttrs` preservation.
- **D5:** Complete W3C MathML 3.0 / MathML Core Operator Dictionary + exact Unicode Mathematical Alphanumeric (`U+1D400..U+1D7FF` + BMP holes) & Arabic (`U+1EE00..U+1EEFF`) `mathvariant` tables.
- **D6:** Full Strict + Pragmatic Content MathML across all 12 OpenMath CDs, normative §4.6 `toStrict`/`fromStrict`, cycle-safe `<share>` expansion, and W3C `ctop` `toPresentation`.
- **D7:** Complete MathML 4.0 `intent`/`arg` grammar parser, validator, `$arg` resolver, Core Intent Properties, and ClearSpeak/SimpleSpeak speech generator (`MathmlIntent`).
- **D8:** Multi-profile static + embedded normative W3C RELAX NG validation via `lib/relaxng` (`MathmlValidate`).
- **D9:** Native MathML Core + MathML 3.0 OpenType `MATH` layout engine (`MathmlLayout`) covering `<menclose>` (all 19 notations), `<mpadded>`, `<mmultiscripts>`, `<mtable>`, `<mstack>`/`<mlongdiv>`/`<mscarries>`, `dir="rtl"`, and linebreaking.
- **D10:** Multi-backend rendering (`MathmlDraw`) to `Draw.scene`, `Svg.document`, `Image.t`/PNG, `FontMath.math_box`, and PDF (via downstream `PdfDraw.fromDraw`).
- **D11:** Exact & certified Content MathML evaluator (`MathmlEval`) over `lib/rational` (`Rat`), `lib/math` (`Complex`, `LinAlg`, `Stats`, `Special`), `lib/realinf` (`RealBall`/`ComplexBall`), and `lib/logic`, plus symbolic `diff` and algebraic simplification.
- **D12:** Downstream office unification (`lib/odf` `OdfMath` delegation, `lib/ooxml` bidirectional OMML <-> MathML).
- **D13:** Explicit DoS/bomb bounds (`MathmlLimits`: XML entities, `<share>` exponential DAGs, `<mtable>`/`<mstack>` grids, deep nesting, layout bounds, eval step caps) proven inside a 16 MiB fixed-heap executable (`lib/mathml/@bomb-bound`).
- **D14:** Multi-engine differential conformance runner (`bin/rune-external mathmlconf`) testing offline W3C golden KATs, live **Jing** (RELAX NG), live **`xsltproc`** (W3C `c2s.xsl`/`ctop.xsl`), live **Python `SymPy 1.12`** (Content/Presentation + evaluation), live **Python `fontTools`** (OpenType `MATH` parity on `latinmodern-math.otf`, `DejaVuMathTeXGyre.ttf`, `NotoSansMath-Regular.ttf`), plus optional external `--w3c-suite DIR`, `--wpt-dir DIR`, `--mathcat-bin`, `--latexml-bin`, `--mathjax-node`, and `--firefox-bin`.

---

## Library Structure (`lib/mathml`)

13 sealed `RuneOnly` demand-loaded modules:
`MathmlError`, `MathmlLimits`, `MathmlOpDict`, `MathmlIntent`, `MathmlTypes`, `MathmlXml`, `MathmlBuild`, `MathmlContent`, `MathmlEval`, `MathmlValidate`, `MathmlLatex`, `MathmlLayout`, `MathmlDraw`.

## Examples (`examples/mathml/`, `RuneOnly`)

1. `examples/mathml/parse_validate_and_render.build` — Parse MathML 3.0 with W3C named entities, validate via RELAX NG, lay out via OpenType `MATH`, export SVG + PNG.
2. `examples/mathml/content_cas_and_ctop.build` — Author/parse Content MathML, rewrite Pragmatic -> Strict (§4.6), symbolically differentiate & evaluate with `RealBall` (`lib/realinf`), render via `ctop` to Presentation MathML + LaTeX.
3. `examples/mathml/mathml4_intent_speech.build` — Author MathML 4.0 `intent`/`arg` expressions, validate bindings, and generate ClearSpeak & SimpleSpeak accessible speech.
4. `examples/mathml/office_omml_odf_bridge.build` — Round-trip equations across LaTeX, W3C MathML, OOXML OMML (`OoxmlMath`), and ODF (`OdfMath`).
