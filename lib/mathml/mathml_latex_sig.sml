(* Bidirectional LaTeX math <-> W3C Presentation MathML converter.

   Area: XML and Web

   See also: `MATHML_TYPES`, `MATHML_BUILD` *)
signature MATHML_LATEX =
sig
  (* `fromLatex {display} src` parses LaTeX math source `src` into a W3C Presentation MathML `document`.

     Raises: `MathmlError.Error` (`XmlError`) on LaTeX syntax errors or excessive nesting depth.

     Example: `case #body (MathmlLatex.fromLatex {display = true} "\\frac{1}{2}") of [MathmlTypes.Mfrac _] => true | _ => false` *)
  val fromLatex : {display : bool} -> string -> MathmlTypes.document

  (* `toLatex doc` serializes a Presentation (or Content) MathML `document` into canonical LaTeX math syntax.

     Example: `MathmlLatex.toLatex (MathmlLatex.fromLatex {display = false} "\\frac{a}{b}") = "\\frac{a}{b}"` *)
  val toLatex : MathmlTypes.document -> string

  (* `nodeToLatex node` serializes a single MathML node into canonical LaTeX math syntax. *)
  val nodeToLatex : MathmlTypes.node -> string
end
