# Mathematical Markup Language

<!-- Area: XML and Web -->

Pure Standard ML '97 implementation of W3C MathML 3.0 (2nd Edition), W3C MathML
Core, and W3C MathML 4.0 (`intent` and `arg` accessibility) built over
`lib/xml`, `lib/entities`, `lib/relaxng`, `lib/css`, `lib/opentype`
(`OpenTypeMath`), `lib/font`, `lib/draw`, `lib/svg`, `lib/rational`, `lib/math`,
`lib/realinf`, and `lib/logic`.

## Modules

- `MathmlError`, `MathmlLimits` — structured errors and explicit DoS/bomb bounds.
- `MathmlOpDict` — W3C MathML 3.0 / MathML Core Operator Dictionary and Unicode `mathvariant` transforms.
- `MathmlTypes`, `MathmlXml`, `MathmlBuild` — full Presentation, Content (Strict & Pragmatic), and Parallel Markup AST, strict XML + HTML5-entity codec, and builder DSL.
- `MathmlContent`, `MathmlEval` — OpenMath 2.0 Content Dictionaries, §4.6 Pragmatic <-> Strict rewrites, W3C `ctop` Content -> Presentation rendering, and certified/symbolic evaluation.
- `MathmlIntent` — MathML 4.0 `intent`/`arg` grammar, `$arg` resolver, and ClearSpeak/SimpleSpeak accessible speech generation.
- `MathmlValidate` — multi-profile validator backed by embedded W3C RELAX NG schemas (`lib/relaxng`).
- `MathmlLatex` — bidirectional LaTeX math <-> Presentation MathML converter.
- `MathmlLayout`, `MathmlDraw` — MathML Core & MathML 3.0 OpenType `MATH` layout engine exporting to `Draw.scene`, `Svg.document`, `Image.t`, `FontMath.math_box`, and PDF (`PdfDraw`).
