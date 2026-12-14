(* Implements: XSD *)
structure Xsd :> XSD =
struct
  structure M = XsdModel

  datatype result = datatype M.result
  type schema = M.schema
  type config = M.config
  datatype validity = datatype M.validity
  datatype validation_mode = datatype M.validation_mode
  type validation_error = M.validation_error
  type validation_result = M.validation_result
  exception SchemaError = M.SchemaError

  val defaultConfig : config = M.defaultConfig

  fun withSchemaResolver (f : Uri.t -> Xml.document option) (cfg : config) : config =
    {resolver = SOME f, xsd1_0 = #xsd1_0 cfg, maxCounterStates = #maxCounterStates cfg}

  fun withUriStringResolver (f : string -> Xml.document option) (cfg : config) : config =
    {resolver = SOME (fn u => f (Uri.toString u)), xsd1_0 = #xsd1_0 cfg, maxCounterStates = #maxCounterStates cfg}

  fun withXsdVersion1_0 (b : bool) (cfg : config) : config =
    {resolver = #resolver cfg, xsd1_0 = b, maxCounterStates = #maxCounterStates cfg}

  fun withMaxCounterStates (nOpt : int option) (cfg : config) : config =
    {resolver = #resolver cfg, xsd1_0 = #xsd1_0 cfg, maxCounterStates = nOpt}

  val compileDocument = XsdLoader.compileDocument
  val compileDocuments = XsdLoader.compileDocuments

  val validateDocument = XsdValidate.validateDocument
  val validateStream = XsdValidate.validateStream
  val validateNode = XsdValidate.validateNode
  val validateNodeWithMode = XsdValidate.validateNodeWithMode
  val validateElementAsType = XsdValidate.validateElementAsType
  val validateSimpleType = XsdValidate.validateSimpleType

  val isSubtype = M.isSubtype

  fun hasGlobalElement (s : schema, q : XmlName.qname) : bool =
    M.qMember (#elements s, q)

  fun hasGlobalAttribute (s : schema, q : XmlName.qname) : bool =
    M.qMember (#attributes s, q)

  fun hasType (s : schema, q : XmlName.qname) : bool =
    isSome (M.lookupType (s, q))

  fun substitutionGroupMembers (s : schema, head : XmlName.qname) : XmlName.qname list =
    Option.getOpt (M.qFind (#substMembers s, head), [])
end
