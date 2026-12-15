(* ISO/IEC 29500-1 section 22.1 Office Math Markup Language (OMML `m:`)
   parser, AST, serializer, plain-text linearization, and bidirectional
   bridge to `lib/font` `FontMath.math_ast` (and LaTeX math).

   Area: Data formats *)
signature OOXML_MATH =
sig
  (* OMML fraction bar style (`m:type`). *)
  datatype frac_type = BarFrac | SkewedFrac | LinearFrac | NoBarFrac

  (* Full ISO/IEC 29500-1 section 22.1 OMML expression AST. *)
  datatype omml =
      MRun of {text : string, script : string option, style : string option, normal : bool}
    | MFrac of {kind : frac_type, num : omml list, den : omml list}
    | MRad of {deg : omml list option, base : omml list}
    | MNary of {chr : string, limLoc : string option, sub : omml list option, sup : omml list option, base : omml list}
    | MSub of {base : omml list, sub : omml list}
    | MSup of {base : omml list, sup : omml list}
    | MSubSup of {base : omml list, sub : omml list, sup : omml list}
    | MPre of {sub : omml list, sup : omml list, base : omml list}
    | MDelim of {begChr : string, sepChr : string, endChr : string, items : omml list list}
    | MMatrix of omml list list list
    | MEqArr of omml list list
    | MFunc of {name : omml list, base : omml list}
    | MAcc of {chr : string, base : omml list}
    | MBar of {pos : string, base : omml list}
    | MBox of omml list
    | MBorderBox of omml list
    | MGroupChr of {chr : string, pos : string option, base : omml list}
    | MLimLow of {base : omml list, lim : omml list}
    | MLimUpp of {base : omml list, lim : omml list}
    | MPhant of omml list
    | MRaw of Xml.element

  (* Top-level OMML equation (`m:oMath` inline or `m:oMathPara` display paragraph). *)
  type math_expr = {
    isParagraph : bool,
    nodes : omml list,
    raw : Xml.element option
  }

  (* `parseElement el` parses an `<m:oMath>` or `<m:oMathPara>` element. *)
  val parseElement : Xml.element -> math_expr option

  (* `writeElement conf expr` serializes `expr` into `<m:oMath>` or `<m:oMathPara>`. *)
  val writeElement : OoxmlNs.conformance -> math_expr -> Xml.element

  (* `toPlainText expr` linearizes `expr` into readable ASCII/Unicode mathematical text. *)
  val toPlainText : math_expr -> string

  (* `toFontMath expr` converts an OMML expression into `lib/font`'s `FontMath.math_ast`. *)
  val toFontMath : math_expr -> FontMath.math_ast

  (* `fromFontMath {isParagraph} ast` converts `FontMath.math_ast` into OMML `math_expr`. *)
  val fromFontMath : {isParagraph : bool} -> FontMath.math_ast -> math_expr

  (* `fromLatex {isParagraph} latex` parses LaTeX math via `FontMath.parseLatex` into OMML `math_expr`.

     Example: `toPlainText (fromLatex {isParagraph = false} "\\frac{a}{b}") = "(a)/(b)"` *)
  val fromLatex : {isParagraph : bool} -> string -> math_expr

  (* `toMathml expr` converts ISO/IEC 29500-1 OMML `expr` into a W3C `MathmlTypes.document`. *)
  val toMathml : math_expr -> MathmlTypes.document

  (* `fromMathml doc` converts a W3C `MathmlTypes.document` into ISO/IEC 29500-1 OMML `math_expr`. *)
  val fromMathml : MathmlTypes.document -> math_expr
end
