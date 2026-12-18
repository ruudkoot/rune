(* XML Schema Definition Language (XSD) 1.1 Part 1 Structures and Part 2
   user-defined simple types, Counting Automata, assertions, and PSVI.

   Supports schema composition (`include`, chameleon namespaces, `import`,
   `redefine`, XSD 1.1 `override`), all twelve XSD 1.1 simple-type facets plus
   `<xs:assertion>`, Counting Automata for bounded `minOccurs`/`maxOccurs`
   without state unfolding, extended `<xs:all>`, `<xs:openContent>`, negative
   wildcards, weakened UPA, `<xs:alternative>`, `<xs:assert>`, identity
   constraints (`unique`, `key`, `keyref`), and PSVI-annotated `Xdm.node`
   output over documents, streams and XDM trees.

   Area: XML and Web *)
signature XSD =
sig
  (* Result of validating a lexical value against a simple type: either the
     typed atomic value list or one or more validation errors. *)
  datatype ('a, 'b) result =
      Ok of 'a
    | Err of 'b

  (* A compiled, immutable XML Schema 1.1 (or 1.0) schema component model. *)
  type schema

  (* Immutable compiler configuration controlling XSD version, schema resolver,
     and Counting Automaton state limits. *)
  type config

  (* Assessment outcome for a validated document or element node. *)
  datatype validity =
      Valid
    | Invalid
    | NotKnown

  (* Validation strictness mode for tree validation (`Strict` or `Lax`). *)
  datatype validation_mode =
      Strict
    | Lax

  (* A single schema validation error with W3C `cvc-*` code, message, optional
     source span, and element path. *)
  type validation_error = {
    code : string,
    message : string,
    span : XmlPos.span option,
    path : string
  }

  (* Result of schema validation carrying overall validity, PSVI-annotated XDM
     tree, and all collected validation errors. *)
  type validation_result = {
    valid : bool,
    validity : validity,
    psvi : Xdm.node,
    errors : validation_error list
  }

  (* Raised when a schema document is malformed, violates schema-for-schemas
     rules, fails EDC/UPA checks, or has an invalid XPath expression. *)
  exception SchemaError of {
    code : string,
    message : string,
    span : XmlPos.span option
  }

  (* ---- Configuration ---- *)

  (* Default XSD 1.1 configuration with schema resolver denied, assertions
     enabled, and bounded counter state limit.

     Example: `let val s = compileDocument defaultConfig (Xml.parse "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"n\" type=\"xs:int\"/></xs:schema>") in #valid (validateDocument s (Xml.parse "<n>42</n>")) end` *)
  val defaultConfig : config

  (* `withSchemaResolver f cfg` sets external schema loader callback `f` on `cfg`. *)
  val withSchemaResolver : (Uri.t -> Xml.document option) -> config -> config

  (* `withUriStringResolver f cfg` sets external schema loader `f` receiving
     resolved URI strings on `cfg`. *)
  val withUriStringResolver : (string -> Xml.document option) -> config -> config

  (* `withXsdVersion1_0 b cfg` selects strict XSD 1.0 mode when `b` is `true`,
     or XSD 1.1 mode when `b` is `false`. *)
  val withXsdVersion1_0 : bool -> config -> config

  (* `withMaxCounterStates nOpt cfg` caps concurrent Counting Automaton states
     per content model (`NONE` disables the cap). *)
  val withMaxCounterStates : int option -> config -> config

  (* ---- Schema compilation ---- *)

  (* `compileDocument cfg doc` compiles a single `<xs:schema>` XML document.

     Raises: `SchemaError` if `doc` is not a valid schema or violates EDC, UPA,
     or XPath compilation rules. *)
  val compileDocument : config -> Xml.document -> schema

  (* `compileDocuments cfg docs` compiles and composes schema documents `docs`.

     Raises: `SchemaError` if any schema is invalid or declarations conflict. *)
  val compileDocuments : config -> Xml.document list -> schema

  (* ---- Instance validation and PSVI ---- *)

  (* `validateDocument schema doc` validates `doc` against `schema` and returns
     its PSVI-annotated `Xdm.node` and error list.

     Example: `let val s = compileDocument defaultConfig (Xml.parse "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"r\" type=\"xs:integer\"/></xs:schema>") in not (#valid (validateDocument s (Xml.parse "<r>abc</r>"))) end` *)
  val validateDocument : schema -> Xml.document -> validation_result

  (* `validateStream schema reader` validates `reader` in one pass with source
     spans and returns its PSVI-annotated `Xdm.node` and errors.

     Example: `let val s = compileDocument defaultConfig (Xml.parse "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"x\" type=\"xs:boolean\"/></xs:schema>") val r = XmlStream.fromString XmlConfig.default "<x>true</x>" in #valid (validateStream s r) end` *)
  val validateStream : schema -> XmlStream.reader -> validation_result

  (* `validateNode schema node` validates XDM document or element `node` in
     strict mode and returns its PSVI-annotated `Xdm.node`. *)
  val validateNode : schema -> Xdm.node -> validation_result

  (* `validateNodeWithMode (schema, mode, node)` validates XDM `node` under
     `Strict` or `Lax` validation mode. *)
  val validateNodeWithMode : schema * validation_mode * Xdm.node -> validation_result

  (* `validateElementAsType (schema, typeName, node)` validates element or
     document `node` directly against named type `typeName`. *)
  val validateElementAsType : schema * XmlName.qname * Xdm.node -> validation_result

  (* `validateSimpleType (schema, typeName, lexical)` validates lexical string
     `lexical` against simple type `typeName`.

     Example: `let val s = compileDocument defaultConfig (Xml.parse "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"even\"><xs:restriction base=\"xs:integer\"><xs:assertion test=\"$value mod 2 eq 0\"/></xs:restriction></xs:simpleType></xs:schema>") in case validateSimpleType (s, {uri = NONE, localName = "even", prefix = NONE}, "42") of Ok [_] => true | _ => false end` *)
  val validateSimpleType : schema * XmlName.qname * string -> (XdmAtomic.atomic list, validation_error list) result

  (* ---- Schema component queries (for XQuery and XSLT integration) ---- *)

  (* `isSubtype (schema, sub, sup)` reports whether type `sub` derives from
     type `sup` in `schema` or the XSD 1.1 built-in type hierarchy.

     Example: `let val s = compileDocument defaultConfig (Xml.parse "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"/>") val xsInt = {uri = SOME XdmAtomic.xsNamespace, localName = "int", prefix = SOME "xs"} val xsDec = {uri = SOME XdmAtomic.xsNamespace, localName = "decimal", prefix = SOME "xs"} in isSubtype (s, xsInt, xsDec) end` *)
  val isSubtype : schema * XmlName.qname * XmlName.qname -> bool

  (* `hasGlobalElement (schema, qname)` reports whether `schema` declares a
     global element with expanded name `qname`. *)
  val hasGlobalElement : schema * XmlName.qname -> bool

  (* `hasGlobalAttribute (schema, qname)` reports whether `schema` declares a
     global attribute with expanded name `qname`. *)
  val hasGlobalAttribute : schema * XmlName.qname -> bool

  (* `hasType (schema, qname)` reports whether `qname` is a declared user type
     or XSD 1.1 built-in type in `schema`. *)
  val hasType : schema * XmlName.qname -> bool

  (* `substitutionGroupMembers (schema, head)` returns all concrete global
     element names in the substitution group of `head` (including `head`). *)
  val substitutionGroupMembers : schema * XmlName.qname -> XmlName.qname list
end
