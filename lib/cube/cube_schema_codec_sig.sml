(* Demand-loaded Mondrian 3/4 XML (`lib/xml`) and JSON (`lib/json`) schema
   parsers and emitters for `CubeSchema.catalog_def` and `CubeSchema.cube_def`.

   Area: Databases *)
signature CUBE_SCHEMA_CODEC =
sig
  (* Raised on invalid Mondrian XML or JSON schema structure or exceeded limits. *)
  exception CodecError of string

  (* ---- Mondrian XML Schema (`lib/xml`) ---- *)

  (* `fromMondrianXml xml` parses a Mondrian 3/4 XML `<Schema>` string into a `CubeSchema.catalog_def` under `CubeVal.defaultLimits`.

     Raises: `CodecError` on malformed XML or invalid schema attributes. *)
  val fromMondrianXml : string -> CubeSchema.catalog_def

  (* `fromMondrianXmlWith limits xml` parses a Mondrian XML `<Schema>` string enforcing `limits`. *)
  val fromMondrianXmlWith : CubeVal.limits -> string -> CubeSchema.catalog_def

  (* `fromMondrianDoc doc` converts a parsed `Xml.document` into a `CubeSchema.catalog_def`. *)
  val fromMondrianDoc : Xml.document -> CubeSchema.catalog_def

  (* `toMondrianDoc cat` emits `cat` as a standards-compatible Mondrian XML `Xml.document`. *)
  val toMondrianDoc : CubeSchema.catalog_def -> Xml.document

  (* `toMondrianXml cat` serializes `cat` as a UTF-8 Mondrian XML `<Schema>` string. *)
  val toMondrianXml : CubeSchema.catalog_def -> string

  (* ---- JSON Schema (`lib/json`) ---- *)

  (* `fromJson v` decodes `CubeSchema.catalog_def` from `Json.value` `v`.

     Raises: `CodecError` on missing or mistyped JSON fields. *)
  val fromJson : Json.value -> CubeSchema.catalog_def

  (* `fromJsonString s` parses JSON text `s` into `CubeSchema.catalog_def` under `CubeVal.defaultLimits`. *)
  val fromJsonString : string -> CubeSchema.catalog_def

  (* `fromJsonStringWith limits s` parses JSON text `s` enforcing `limits`. *)
  val fromJsonStringWith : CubeVal.limits -> string -> CubeSchema.catalog_def

  (* `toJson cat` encodes `cat` as a structured `Json.value`. *)
  val toJson : CubeSchema.catalog_def -> Json.value

  (* `toJsonString cat` serializes `cat` as indented RFC 8259 JSON text. *)
  val toJsonString : CubeSchema.catalog_def -> string
end
