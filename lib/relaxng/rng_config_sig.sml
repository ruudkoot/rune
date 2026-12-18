(* Immutable configuration for RELAX NG schema compilation and validation.

   Area: XML and Web *)
signature RNG_CONFIG =
sig
  (* Schema syntax hint for resolved external schemas. *)
  datatype schema_syntax = SyntaxAuto | SyntaxXml | SyntaxCompact

  (* External schema returned by a resolver callback for `<include>` and `<externalRef>`. *)
  datatype resolved_schema =
      ResolvedXml of Xml.document
    | ResolvedCompact of {source : string, baseUri : string option}
    | ResolvedBytes of {bytes : Word8Vector.vector, syntax : schema_syntax, baseUri : string option}

  (* Resource caps guarding compilation and streaming validation against
     exponential blowup and memory bombs. *)
  type limits = {
    maxIncludeDepth : int,
    maxPatternNodes : int,
    maxMemoEntries : int,
    maxListTokens : int,
    maxTextBytes : int,
    maxIdEntries : int,
    maxErrors : int
  }

  (* Immutable compiler and validator configuration. *)
  type config

  (* Default offline-safe RELAX NG configuration.

     Denies external schema I/O, registers built-in and W3C XSD 1.0 datatypes,
     disables DTD Compatibility until requested, and enforces `defaultLimits`.

     Example: `not (isSome (schemaResolverOf default)) andalso not (dtdCompatibilityOf default)` *)
  val default : config

  (* Default resource bounds applied by `default`.

     Example: `#maxIncludeDepth defaultLimits > 0 andalso #maxMemoEntries defaultLimits > 0` *)
  val defaultLimits : limits

  (* `withDatatypeRegistry reg cfg` sets the datatype library registry on `cfg`. *)
  val withDatatypeRegistry : RngDatatype.registry -> config -> config

  (* `withDatatypeLibrary lib cfg` registers `lib` into the datatype registry of `cfg`. *)
  val withDatatypeLibrary : RngDatatype.library -> config -> config

  (* `withSchemaResolver f cfg` installs external schema loader callback `f` on `cfg`. *)
  val withSchemaResolver : (string -> resolved_schema option) -> config -> config

  (* `withDirectoryResolver dir cfg` resolves relative `<include>` and
     `<externalRef>` files strictly beneath `dir`.

     Rejects path traversal (`..`) escaping `dir`. *)
  val withDirectoryResolver : string -> config -> config

  (* `withXmlConfig xc cfg` sets the `XmlConfig.config` used to parse XML
     schemas and instances. *)
  val withXmlConfig : XmlConfig.config -> config -> config

  (* `withDtdCompatibility b cfg` enables or disables full OASIS DTD
     Compatibility 1.0 (both ID/IDREF checks and `a:defaultValue` checks). *)
  val withDtdCompatibility : bool -> config -> config

  (* `withCheckIdIdref b cfg` enables or disables DTD Compatibility
     `ID`/`IDREF`/`IDREFS` static and runtime checking. *)
  val withCheckIdIdref : bool -> config -> config

  (* `withApplyDefaultValues b cfg` enables or disables DTD Compatibility
     `a:defaultValue` static checking and Infoset augmentation. *)
  val withApplyDefaultValues : bool -> config -> config

  (* `withLimits lim cfg` sets resource caps `lim` on `cfg`. *)
  val withLimits : limits -> config -> config

  (* `withBaseUri baseOpt cfg` sets the base URI for relative `href` resolution. *)
  val withBaseUri : string option -> config -> config

  (* `datatypeRegistryOf cfg` returns the active datatype registry. *)
  val datatypeRegistryOf : config -> RngDatatype.registry

  (* `schemaResolverOf cfg` returns the configured external schema resolver, or `NONE`. *)
  val schemaResolverOf : config -> (string -> resolved_schema option) option

  (* `xmlConfigOf cfg` returns the XML parser configuration. *)
  val xmlConfigOf : config -> XmlConfig.config

  (* `dtdCompatibilityOf cfg` is `true` when either ID/IDREF checking or
     `a:defaultValue` checking is enabled. *)
  val dtdCompatibilityOf : config -> bool

  (* `checkIdIdrefOf cfg` is whether `ID`/`IDREF`/`IDREFS` checking is enabled. *)
  val checkIdIdrefOf : config -> bool

  (* `applyDefaultValuesOf cfg` is whether `a:defaultValue` augmentation is enabled. *)
  val applyDefaultValuesOf : config -> bool

  (* `limitsOf cfg` returns the active resource limits. *)
  val limitsOf : config -> limits

  (* `baseUriOf cfg` returns the configured base URI, if any. *)
  val baseUriOf : config -> string option
end
