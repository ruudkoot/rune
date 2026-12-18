(* Implements: ASN1_SCHEMA *)
structure Asn1Schema :> ASN1_SCHEMA =
struct
  datatype default_tags = datatype Asn1SchemaParse.default_tags
  datatype endpoint = datatype Asn1SchemaParse.endpoint
  datatype constraint = datatype Asn1SchemaParse.constraint
  datatype component_presence = datatype Asn1SchemaParse.component_presence
  type named_num = Asn1SchemaParse.named_num
  type 't component_data = 't Asn1SchemaParse.component_data
  type 't choice_alt_data = 't Asn1SchemaParse.choice_alt_data
  datatype asn_type = datatype Asn1SchemaParse.asn_type
  type component = Asn1SchemaParse.component
  type choice_alt = Asn1SchemaParse.choice_alt
  datatype class_field = datatype Asn1SchemaParse.class_field
  datatype assignment = datatype Asn1SchemaParse.assignment
  datatype object_entry = datatype Asn1SchemaParse.object_entry
  type import_group = Asn1SchemaParse.import_group
  type module_ast = Asn1SchemaParse.module_ast

  type schema = Asn1SchemaResolve.schema
  type effective_bounds = Asn1SchemaResolve.effective_bounds

  fun parseModules cfg text = Asn1SchemaParse.parseModules (cfg, text)
  fun parseFile cfg path = parseModules (Asn1Config.withSourceName (SOME path) cfg) (Asn1Util.readAllText path)
  fun compile cfg mods = Asn1SchemaResolve.compile (cfg, mods)
  fun compileString cfg text = compile cfg (parseModules cfg text)
  fun compileFiles cfg paths =
    compile cfg (List.concat (List.map (parseFile cfg) paths))

  val moduleNames = Asn1SchemaResolve.moduleNames
  val typeNames = Asn1SchemaResolve.typeNames
  val lookupType = Asn1SchemaResolve.lookupType
  val lookupValue = Asn1SchemaResolve.lookupValue
  val resolveOpenType = Asn1SchemaResolve.resolveOpenTypeByKey
  val effectiveBounds = Asn1SchemaResolve.effectiveBounds
  val validate = Asn1SchemaResolve.validate
  val moduleToDoc = Asn1SchemaResolve.moduleToDoc
  val formatModule = Asn1SchemaResolve.formatModule
end
