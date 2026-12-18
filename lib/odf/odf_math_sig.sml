(* W3C MathML 2.0/3.0 Presentation Markup embedded in ODF (`Object N/content.xml`
   or `.odf`), delegating directly onto `lib/mathml` `MathmlTypes.document`.

   Area: Data formats *)
signature ODF_MATH =
sig
  (* Alias for `MathmlTypes.document`. *)
  type mathml = MathmlTypes.document

  (* `parseDocument doc` parses a MathML `<math>` XML document into `MathmlTypes.document`. *)
  val parseDocument : Xml.document -> MathmlTypes.document

  (* `writeDocument m` serializes `MathmlTypes.document` into a W3C MathML 2.0/3.0 `Xml.document`. *)
  val writeDocument : MathmlTypes.document -> Xml.document

  (* `toPlainText m` extracts a readable plain-text approximation of `m`.

     Example: `OdfMath.toPlainText (OdfMath.fromLatex "\\frac{a}{b}") = "(a)/(b)"` *)
  val toPlainText : MathmlTypes.document -> string

  (* `toFontMath m` converts Presentation MathML `m` into `lib/font`'s `FontMath.math_ast`. *)
  val toFontMath : MathmlTypes.document -> FontMath.math_ast

  (* `fromFontMath ast` converts `FontMath.math_ast` into `MathmlTypes.document`. *)
  val fromFontMath : FontMath.math_ast -> MathmlTypes.document

  (* `fromLatex src` parses LaTeX math `src` via `lib/mathml` into `MathmlTypes.document`.

     Example: `case #body (OdfMath.fromLatex "\\frac{1}{2}") of [MathmlTypes.Mfrac _] => true | _ => false` *)
  val fromLatex : string -> MathmlTypes.document
end
