# Mathematical Markup Language

<!-- Area: XML and Web -->

Pure Standard ML '97 implementation of W3C MathML 3.0 (2nd Edition), W3C MathML
Core, and W3C MathML 4.0 (`intent` and `arg` accessibility) built over
`lib/xml`, `lib/entities`, `lib/relaxng`, and `lib/css`. Certified evaluation
lives in `lib/mathml/eval` (`MathmlEval`) and OpenType `MATH` layout and
rendering live in `lib/mathml/draw` (`MathmlLayout`, `MathmlDraw`).

## Modules

- `MathmlError`, `MathmlLimits` — structured errors and explicit DoS/bomb bounds.
- `MathmlOpDict` — W3C MathML 3.0 / MathML Core Operator Dictionary and Unicode `mathvariant` transforms.
- `MathmlTypes`, `MathmlXml`, `MathmlBuild` — full Presentation, Content (Strict & Pragmatic), and Parallel Markup AST, strict XML + HTML5-entity codec, and builder DSL.
- `MathmlContent` — OpenMath 2.0 Content Dictionaries, §4.6 Pragmatic <-> Strict rewrites, and W3C `ctop` Content -> Presentation rendering.
- `MathmlIntent` — MathML 4.0 `intent`/`arg` grammar, `$arg` resolver, and ClearSpeak/SimpleSpeak accessible speech generation.
- `MathmlValidate` — multi-profile validator backed by embedded W3C RELAX NG schemas (`lib/relaxng`).
- `MathmlLatex` — pure bidirectional LaTeX math <-> Presentation MathML converter.
- `MathmlCss` — MathML Core UA CSS cascade and computed-style extraction.
