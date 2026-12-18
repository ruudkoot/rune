(* ISO/IEC 19757-2 Annex C Compact Syntax (`.rnc`) lexer, parser, `lib/pretty`
   formatter, and lossless bidirectional `.rng <-> .rnc` converter.

   Implements the normative Stage-0 `\x{H+}` Unicode escape pre-pass, all
   declarations (`default namespace`, `namespace`, `datatypes`), all pattern
   and name-class productions, quoted `\keyword` identifiers, single/double/
   triple-quoted literals with `~` concatenation, `##` documentation comments,
   `[...]` prefix annotations, and `>>` following annotations.

   Area: XML and Web *)
signature RNG_COMPACT =
sig
  (* Syntax highlighting roles attached to `Pretty.doc` output. *)
  datatype role = Keyword | Ident | Literal | Operator | Annotation | Comment

  (* `parseString {baseUri} s` parses a RELAX NG Compact Syntax (`.rnc`)
     schema string `s` into an unsimplified `RngAst.schema_doc`.

     Raises: `RngAst.SchemaError` on lexical, escape, or syntax errors.

     Example: `case #pattern (parseString {baseUri = NONE} "element a { empty }") of RngAst.PElement _ => true | _ => false` *)
  val parseString : {baseUri : string option} -> string -> RngAst.schema_doc

  (* `parseFile path` reads and parses a `.rnc` file at `path`.

     Raises: `RngAst.SchemaError` on I/O or syntax errors. *)
  val parseFile : string -> RngAst.schema_doc

  (* `toDoc doc` formats `RngAst.schema_doc` as a Wadler-Lindig `role Pretty.doc`
     in ISO/IEC 19757-2 Annex C Compact Syntax. *)
  val toDoc : RngAst.schema_doc -> role Pretty.doc

  (* `toString doc` renders `doc` in Compact Syntax at default 80-column width.

     Example: `String.isSubstring "element" (toString (parseString {baseUri = NONE} "element a { empty }"))` *)
  val toString : RngAst.schema_doc -> string

  (* `pretty width doc` renders `doc` in Compact Syntax laid out to `width` columns. *)
  val pretty : int -> RngAst.schema_doc -> string

  (* `xmlToCompact doc` converts a RELAX NG XML `.rng` `Xml.document` directly
     into formatted Compact Syntax `.rnc` text.

     Example: `String.isSubstring "empty" (xmlToCompact (Xml.parse "<empty xmlns=\"http://relaxng.org/ns/structure/1.0\"/>"))` *)
  val xmlToCompact : Xml.document -> string

  (* `compactToXml {baseUri} s` converts Compact Syntax `.rnc` text `s` directly
     into a RELAX NG XML `.rng` `Xml.document`.

     Example: `#localName (#name (#root (compactToXml {baseUri = NONE} "element a { text }"))) = "element"` *)
  val compactToXml : {baseUri : string option} -> string -> Xml.document
end
