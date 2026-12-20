# MathML Layout and Rendering

<!-- Area: XML and Web -->

MathML Core and MathML 3.0 OpenType `MATH` layout engine (`MathmlLayout`),
multi-backend renderer (`MathmlDraw` exporting to `Draw.scene`, `Svg.document`,
and `Image.t`), and `FontMath.math_ast` bridge (`fromFontMath`, `toFontMath`).

## Modules

- `MathmlLayout` — MathML Core & MathML 3.0 OpenType `MATH` box layout engine with CSS cascade and linebreaking.
- `MathmlDraw` — `Draw.scene`, `Svg.document`, `Image.t` exporters and `FontMath.math_ast` AST conversions.
