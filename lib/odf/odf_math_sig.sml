(* W3C MathML 2.0/3.0 Presentation Markup embedded in ODF (`Object N/content.xml`
   or `.odf`) bridged bidirectionally to `lib/font` `FontMath.math_ast` and LaTeX.

   Area: Data formats *)
signature ODF_MATH =
sig
  (* Typed Presentation MathML abstract syntax tree. *)
  datatype mathml =
      Mi of string
    | Mn of string
    | Mo of string
    | Mtext of string
    | Mspace
    | Mrow of mathml list
    | Mfrac of {num : mathml, den : mathml, linethickness : string option}
    | Msqrt of mathml list
    | Mroot of {base : mathml, index : mathml}
    | Msub of {base : mathml, sub : mathml}
    | Msup of {base : mathml, sup : mathml}
    | Msubsup of {base : mathml, sub : mathml, sup : mathml}
    | Munder of {base : mathml, under : mathml}
    | Mover of {base : mathml, over : mathml}
    | Munderover of {base : mathml, under : mathml, over : mathml}
    | Mfenced of {openDelim : string, closeDelim : string, separators : string, items : mathml list}
    | Mtable of mathml list list
    | Mstyle of {variant : string option, children : mathml list}
    | MRaw of Xml.element

  (* `parseDocument doc` parses a MathML `<math>` XML document into `mathml`. *)
  val parseDocument : Xml.document -> mathml

  (* `writeDocument m` serializes `mathml` into a W3C MathML 2.0/3.0 `Xml.document`. *)
  val writeDocument : mathml -> Xml.document

  (* `toPlainText m` extracts a readable plain-text approximation of `m`.

     Example: `toPlainText (Mfrac {num = Mi "a", den = Mi "b", linethickness = NONE}) = "(a)/(b)"` *)
  val toPlainText : mathml -> string

  (* `toFontMath m` converts Presentation MathML `m` into `lib/font`'s `FontMath.math_ast`. *)
  val toFontMath : mathml -> FontMath.math_ast

  (* `fromFontMath ast` converts `FontMath.math_ast` into Presentation MathML. *)
  val fromFontMath : FontMath.math_ast -> mathml

  (* `fromLatex src` parses LaTeX math `src` via `lib/mathml` into Presentation MathML.

     Example: `case fromLatex "\\frac{1}{2}" of Mfrac _ => true | _ => false` *)
  val fromLatex : string -> mathml

  (* `toMathml m` lifts ODF `mathml` into a full `lib/mathml` `MathmlTypes.document`. *)
  val toMathml : mathml -> MathmlTypes.document

  (* `fromMathml doc` projects a `lib/mathml` `MathmlTypes.document` into ODF `mathml`. *)
  val fromMathml : MathmlTypes.document -> mathml
end
