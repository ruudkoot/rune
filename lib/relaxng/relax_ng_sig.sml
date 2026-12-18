(* Primary ISO/IEC 19757-2 RELAX NG facade: compiling XML (`.rng`) and Compact
   Syntax (`.rnc`) schemas, full section 4 simplification and section 7 static
   restriction checking, OASIS DTD Compatibility 1.0, and hash-consed memoized
   Brzozowski derivative validation over documents, streams, and XDM trees.

   Area: XML and Web *)
signature RELAX_NG =
sig
  (* A compiled, immutable, hash-consed RELAX NG schema ready for repeated validation. *)
  type schema

  (* Structured schema-compilation error (syntax, section 4 simplification,
     section 7 restrictions, or DTD compatibility). *)
  exception SchemaError of {
    code : string,
    message : string,
    span : XmlPos.span option
  }

  (* One structured validation error with machine code, message, expected names,
     optional source span, and element path. *)
  type validation_error = {
    code : string,
    message : string,
    expected : string list,
    span : XmlPos.span option,
    path : string
  }

  (* Outcome of validating an XML document, stream, or XDM node. *)
  type validation_result = {
    valid : bool,
    errors : validation_error list,
    warnings : validation_error list,
    augmented : Xml.document option
  }

  (* ---- Schema Compilation ---- *)

  (* `compileAst cfg doc` simplifies, checks section 7 restrictions (and DTD
     Compatibility when enabled on `cfg`), and compiles `doc`.

     Raises: `SchemaError` if the schema is invalid. *)
  val compileAst : RngConfig.config -> RngAst.schema_doc -> schema

  (* `compileXmlDocument cfg doc` compiles a RELAX NG XML syntax `Xml.document`.

     Example: `let val s = compileXmlDocument RngConfig.default (Xml.parse "<element name=\"a\" xmlns=\"http://relaxng.org/ns/structure/1.0\"><empty/></element>") in #valid (validateString s "<a/>") end` *)
  val compileXmlDocument : RngConfig.config -> Xml.document -> schema

  (* `compileXmlString cfg s` parses and compiles a UTF-8 RELAX NG `.rng` string.

     Example: `let val s = compileXmlString RngConfig.default "<element name=\"ok\" xmlns=\"http://relaxng.org/ns/structure/1.0\"><text/></element>" in #valid (validateString s "<ok>yes</ok>") end` *)
  val compileXmlString : RngConfig.config -> string -> schema

  (* `compileCompactString cfg s` parses and compiles a Compact Syntax `.rnc` string.

     Example: `let val s = compileCompactString RngConfig.default "element n { xsd:integer }" in #valid (validateString s "<n>42</n>") andalso not (#valid (validateString s "<n>abc</n>")) end` *)
  val compileCompactString : RngConfig.config -> string -> schema

  (* `compileFile cfg path` reads, auto-detects (`.rnc` vs `.rng`), and compiles
     the schema file at `path`. *)
  val compileFile : RngConfig.config -> string -> schema

  (* `simplifiedXml schema` returns the canonical ISO/IEC 19757-2 section 4.22
     simplified normal form of `schema` as an `Xml.document`. *)
  val simplifiedXml : schema -> Xml.document

  (* `formatError err` renders a human-readable single-line diagnostic for `err`. *)
  val formatError : validation_error -> string

  (* ---- Instance Validation ---- *)

  (* `validateDocument schema doc` validates `Xml.document` `doc`, populating
     `#augmented` when `RngConfig.withApplyDefaultValues true` was configured. *)
  val validateDocument : schema -> Xml.document -> validation_result

  (* `validateString schema s` streams and validates UTF-8 XML string `s` with
     exact source spans. *)
  val validateString : schema -> string -> validation_result

  (* `validateBytes schema bv` streams and validates raw XML bytes `bv` with
     XML Appendix F encoding autodetection. *)
  val validateBytes : schema -> Word8Vector.vector -> validation_result

  (* `validateFile schema path` opens and streams the XML file at `path` in
     O(depth) memory. *)
  val validateFile : schema -> string -> validation_result

  (* `validateStream schema reader` performs single-pass O(depth)-memory
     validation directly over `XmlStream.reader`. *)
  val validateStream : schema -> XmlStream.reader -> validation_result

  (* `validateXdmNode schema node` validates an `Xdm.node` document or element. *)
  val validateXdmNode : schema -> Xdm.node -> validation_result
end
