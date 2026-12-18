(* Bidirectional LaTeX math <-> W3C Presentation MathML converter bridging
   `lib/font`'s `FontMath.math_ast` and `lib/mathml`.

   Area: XML and Web

   See also: `MATHML_TYPES`, `MATHML_BUILD`, `FONT_MATH` *)
signature MATHML_LATEX =
sig
  (* `fromFontMath ast` converts a `FontMath.math_ast` into a Presentation MathML node. *)
  val fromFontMath : FontMath.math_ast -> MathmlTypes.node

  (* `toFontMath node` converts a Presentation (or Content via `ctop`) MathML node into `FontMath.math_ast`. *)
  val toFontMath : MathmlTypes.node -> FontMath.math_ast

  (* `fromLatex {display} src` parses LaTeX math source `src` into a W3C Presentation MathML `document`.

     Raises: `MathmlError.Error` (`XmlError`) on LaTeX syntax errors.

     Example: `case #body (MathmlLatex.fromLatex {display = true} "\\frac{1}{2}") of [MathmlTypes.Mfrac _] => true | _ => false` *)
  val fromLatex : {display : bool} -> string -> MathmlTypes.document

  (* `toLatex doc` serializes a Presentation (or Content) MathML `document` into canonical LaTeX math syntax.

     Example: `MathmlLatex.toLatex (MathmlLatex.fromLatex {display = false} "\\frac{a}{b}") = "\\frac{a}{b}"` *)
  val toLatex : MathmlTypes.document -> string

  (* `nodeToLatex node` serializes a single MathML node into canonical LaTeX math syntax. *)
  val nodeToLatex : MathmlTypes.node -> string
end
