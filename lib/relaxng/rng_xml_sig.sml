(* ISO/IEC 19757-2 XML Syntax (`.rng`) parser and serializer.

   Parses all 28 RELAX NG XML syntax elements with exact source spans via
   `XmlStream`, `xml:base` inheritance, in-scope namespace capture, and
   lossless foreign-annotation (`a:documentation`, `a:defaultValue`, custom
   elements/attributes) preservation.

   Area: XML and Web *)
signature RNG_XML =
sig
  (* `parseDocument doc` parses a RELAX NG XML syntax `Xml.document` into an
     unsimplified `RngAst.schema_doc`.

     Raises: `RngAst.SchemaError` on invalid RELAX NG XML syntax.

     Example: `case #pattern (parseDocument (Xml.parse "<element name=\"a\" xmlns=\"http://relaxng.org/ns/structure/1.0\"><empty/></element>")) of RngAst.PElement _ => true | _ => false` *)
  val parseDocument : Xml.document -> RngAst.schema_doc

  (* `parseStream {baseUri} reader` parses a RELAX NG XML schema from
     `XmlStream.reader`, recording exact source spans on every AST node.

     Raises: `RngAst.SchemaError` on XML well-formedness or RELAX NG syntax errors. *)
  val parseStream : {baseUri : string option} -> XmlStream.reader -> RngAst.schema_doc

  (* `parseString s` parses a UTF-8 RELAX NG XML syntax string `s`.

     Raises: `RngAst.SchemaError` on malformed XML or RELAX NG syntax errors.

     Example: `case #pattern (parseString "<empty xmlns=\"http://relaxng.org/ns/structure/1.0\"/>") of RngAst.PEmpty _ => true | _ => false` *)
  val parseString : string -> RngAst.schema_doc

  (* `parseFile path` reads and parses a RELAX NG `.rng` file at `path`,
     setting its base URI from `path`.

     Raises: `RngAst.SchemaError` on I/O, XML, or RELAX NG syntax errors. *)
  val parseFile : string -> RngAst.schema_doc

  (* `toXmlDocument doc` serializes `RngAst.schema_doc` back into a canonical
     ISO/IEC 19757-2 XML `Xml.document` preserving annotations and bindings. *)
  val toXmlDocument : RngAst.schema_doc -> Xml.document

  (* `toString doc` serializes `RngAst.schema_doc` to a UTF-8 `.rng` string.

     Example: `String.isSubstring "<empty" (toString (parseString "<empty xmlns=\"http://relaxng.org/ns/structure/1.0\"/>"))` *)
  val toString : RngAst.schema_doc -> string
end
