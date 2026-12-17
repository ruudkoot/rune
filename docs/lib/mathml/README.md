# Mathematical Markup Language

Pure Standard ML '97 implementation of W3C MathML 3.0 (2nd Edition), W3C MathML
Core, and W3C MathML 4.0 (`intent` and `arg` accessibility) built over
`lib/xml`, `lib/entities`, `lib/relaxng`, `lib/css`, `lib/opentype`
(`OpenTypeMath`), `lib/font`, `lib/draw`, `lib/svg`, `lib/rational`, `lib/math`,
`lib/realinf`, and `lib/logic`.

\#\# Modules

- [`MathmlError`](str/MathmlError.md), [`MathmlLimits`](str/MathmlLimits.md) — structured errors and explicit DoS/bomb bounds.
- [`MathmlOpDict`](str/MathmlOpDict.md) — W3C MathML 3.0 / MathML Core Operator Dictionary and Unicode `mathvariant` transforms.
- [`MathmlTypes`](str/MathmlTypes.md), [`MathmlXml`](str/MathmlXml.md), [`MathmlBuild`](str/MathmlBuild.md) — full Presentation, Content (Strict &amp; Pragmatic), and Parallel Markup AST, strict XML + HTML5-entity codec, and builder DSL.
- [`MathmlContent`](str/MathmlContent.md), [`MathmlEval`](str/MathmlEval.md) — OpenMath 2.0 Content Dictionaries, §4.6 Pragmatic \<-\> Strict rewrites, W3C `ctop` Content -\> Presentation rendering, and certified/symbolic evaluation.
- [`MathmlIntent`](str/MathmlIntent.md) — MathML 4.0 `intent`/`arg` grammar, `$arg` resolver, and ClearSpeak/SimpleSpeak accessible speech generation.
- [`MathmlValidate`](str/MathmlValidate.md) — multi-profile validator backed by embedded W3C RELAX NG schemas (`lib/relaxng`).
- [`MathmlLatex`](str/MathmlLatex.md) — bidirectional LaTeX math \<-\> Presentation MathML converter.
- [`MathmlLayout`](str/MathmlLayout.md), [`MathmlDraw`](str/MathmlDraw.md) — MathML Core &amp; MathML 3.0 OpenType `MATH` layout engine exporting to `Draw.scene`, `Svg.document`, `Image.t`, `FontMath.math_box`, and PDF (`PdfDraw`).

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [h](index/h.md) [i](index/i.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [q](index/q.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md) [x](index/x.md)

## XML

| Signature |  |
| --- | --- |
| [`MATHML_BUILD`](sig/MATHML_BUILD.md) | Ergonomic combinator DSL for programmatic authoring of Presentation MathML, Content MathML, Parallel Markup (`<semantics>`), and MathML 4.0 `intent` annotations. |
| [`MATHML_CONTENT`](sig/MATHML_CONTENT.md) | W3C MathML 3.0 Chapter 4 Content MathML engine: OpenMath 2.0 Content Dictionary registry, cycle-safe `<share>` expansion, normative section 4.6 Pragmatic-to-Strict (`toStrict`) and Strict-to-Pragmatic (`fromStrict`) rewrites, W3C `ctop` Content-to-Presentation rendering (`toPresentation`), and algebraic Presentation-to-Content lifting. |
| [`MATHML_DRAW`](sig/MATHML_DRAW.md) | Multi-backend renderer bridging [`MathmlLayout`](str/MathmlLayout.md) to `Draw.scene`, `Svg.document`, `Image.t` rasterization, `FontMath.math_box`, and downstream PDF 2.0 exporters. |
| [`MATHML_ERROR`](sig/MATHML_ERROR.md) | Structured MathML parsing, validation, Content MathML, intent, layout, and evaluation errors. |
| [`MATHML_EVAL`](sig/MATHML_EVAL.md) | Symbolic and certified multi-domain Content MathML evaluator bridging `lib/rational` (`Rational`), `lib/math` (`Complex`), `lib/realinf` (`RealBall` arbitrary-precision ball arithmetic), and boolean logic, plus symbolic differentiation and algebraic simplification. |
| [`MATHML_INTENT`](sig/MATHML_INTENT.md) | W3C MathML 4.0 `intent` and `arg` expression parser, `$ref` binding validator, Core Intent Properties, and ClearSpeak / SimpleSpeak accessible speech synthesis. |
| [`MATHML_LATEX`](sig/MATHML_LATEX.md) | Bidirectional LaTeX math \<-\> W3C Presentation MathML converter bridging `lib/font`'s `FontMath.math_ast` and `lib/mathml`. |
| [`MATHML_LAYOUT`](sig/MATHML_LAYOUT.md) | W3C MathML Core and MathML 3.0 OpenType `MATH` layout engine built over `OpenTypeMath`, `FontBook`, `CssCascade.mathmlRegistry`, and [`MathmlOpDict`](str/MathmlOpDict.md). |
| [`MATHML_LIMITS`](sig/MATHML_LIMITS.md) | Explicit memory, nesting, `<share>` DAG, table-cell, `<mstack>`, `intent`, and evaluation bounds enforced across `lib/mathml`. |
| [`MATHML_OP_DICT`](sig/MATHML_OP_DICT.md) | W3C MathML 3.0 Appendix C and MathML Core Operator Dictionary, named mathspace resolution, and Unicode Mathematical Alphanumeric / Arabic `mathvariant` character transforms. |
| [`MATHML_TYPES`](sig/MATHML_TYPES.md) | Complete W3C MathML 3.0 (Presentation, Strict &amp; Pragmatic Content, and Parallel Markup), MathML Core, and MathML 4.0 abstract syntax tree, length units, enclosure notations, and profile definitions. |
| [`MATHML_VALIDATE`](sig/MATHML_VALIDATE.md) | Multi-profile W3C MathML validator combining embedded normative RELAX NG schemas (`lib/relaxng`) with semantic arity, `<share>` cycle, MathML 4.0 `intent`/`$arg`, and unsafe-`href` checks. |
| [`MATHML_XML`](sig/MATHML_XML.md) | W3C MathML 3.0, MathML Core, and MathML 4.0 XML parser, serializer, whitespace normalizer, `<mfenced>` expander, and parallel-markup `id`/`xref` navigator built over `lib/xml` and `lib/entities`. |

---

<sub>Generated by runedoc; do not edit.</sub>
