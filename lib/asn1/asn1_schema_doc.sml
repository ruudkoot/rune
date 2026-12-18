(* Implements: ASN1_SCHEMA_DOC *)
structure Asn1SchemaDoc :> ASN1_SCHEMA_DOC =
struct
  structure C = Asn1SchemaCst
  type doc = C.doc
  type diff_stats = C.diff_stats

  fun parseWith cfg s = C.parseWith (cfg, s)
  fun parse s = parseWith Asn1Config.der s
  fun parseFile cfg path = parseWith (Asn1Config.withSourceName (SOME path) cfg) (Asn1Util.readAllText path)

  fun toString (d : doc) = #text d
  fun modules (d : doc) = #modules d
  fun compile cfg (d : doc) = Asn1Schema.compile cfg (#modules d)
  val diffStats = C.diffStats

  val setType = C.setType
  val addType = C.addType
  val removeAssignment = C.removeAssignment
  val setValue = C.setValue
  val addField = C.addField
  val addExtensionField = C.addExtensionField
  val removeField = C.removeField
  val addImport = C.addImport
  val setModuleTagging = C.setModuleTagging

  fun writeFile (path, d) = Asn1Util.writeTextAtomic (path, toString d)

  fun updateFile (cfg, path, f) =
    let
      val d0 = parseFile cfg path
      val d1 = f d0
      val st = diffStats d1
      val () = writeFile (path, d1)
    in st end
end
