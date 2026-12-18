(* Abstract parser, validator, and entity-resolution configuration for lib/sgml. *)
structure SgmlConfig :> SGML_CONFIG =
struct
  datatype entity_kind =
      DocumentEntity
    | DtdEntity
    | LpdEntity
    | GeneralEntity
    | ParameterEntity
    | SubdocEntity
    | DataEntity

  type external_request = {
    kind : entity_kind,
    name : string option,
    publicId : string option,
    systemId : string option,
    baseUri : string option
  }

  datatype external_input =
      Bytes of {
        bytes : Word8Vector.vector,
        encoding : Encoding.scheme option,
        systemId : string option
      }
    | Text of {
        text : string,
        systemId : string option
      }
    | Stream of {
        stream : BinIO.instream,
        close : bool,
        encoding : Encoding.scheme option,
        systemId : string option
      }

  datatype resolver =
      Deny
    | Catalog of {
        catalog : SgmlCatalog.catalog,
        allowFilesystem : bool,
        offlineIsoEntities : bool
      }
    | InMemory of {
        byPublic : (string * string) list,
        bySystem : (string * string) list,
        byEntity : (string * string) list
      }
    | Custom of external_request -> external_input option

  type limits = {
    maxInputBytes : int option,
    maxElementDepth : int option,
    maxEntityDepth : int option,
    maxEntityExpansions : int option,
    maxExpandedBytes : int option,
    maxAttributes : int option,
    maxTokenBytes : int option,
    maxDtdStates : int option,
    maxSubdocDepth : int option,
    maxConcurInstances : int option,
    maxCatalogDepth : int option
  }

  type config = {
    decl : SgmlDecl.decl,
    allowInlineDecl : bool,
    resolver : resolver,
    baseUri : string option,
    sourceName : string option,
    encoding : Encoding.scheme option,
    activeDoctypes : string list,
    activeLinktypes : string list,
    includeEntities : string list,
    checkCapacity : bool,
    checkQuantity : bool,
    reportComments : bool,
    reportPIs : bool,
    reportLexical : bool,
    coalesceText : bool,
    limits : limits
  }

  val defaultLimits : limits = {
    maxInputBytes = SOME (64 * 1024 * 1024),
    maxElementDepth = SOME 256,
    maxEntityDepth = SOME 32,
    maxEntityExpansions = SOME 100000,
    maxExpandedBytes = SOME 4194304,
    maxAttributes = SOME 256,
    maxTokenBytes = SOME 1048576,
    maxDtdStates = SOME 4096,
    maxSubdocDepth = SOME 16,
    maxConcurInstances = SOME 16,
    maxCatalogDepth = SOME 16
  }

  val unlimited : limits = {
    maxInputBytes = NONE,
    maxElementDepth = NONE,
    maxEntityDepth = NONE,
    maxEntityExpansions = NONE,
    maxExpandedBytes = NONE,
    maxAttributes = NONE,
    maxTokenBytes = NONE,
    maxDtdStates = NONE,
    maxSubdocDepth = NONE,
    maxConcurInstances = NONE,
    maxCatalogDepth = NONE
  }

  fun mkConfig (d, chkCap, chkQty) : config = {
    decl = d,
    allowInlineDecl = true,
    resolver = Deny,
    baseUri = NONE,
    sourceName = NONE,
    encoding = NONE,
    activeDoctypes = [],
    activeLinktypes = [],
    includeEntities = [],
    checkCapacity = chkCap,
    checkQuantity = chkQty,
    reportComments = true,
    reportPIs = true,
    reportLexical = false,
    coalesceText = false,
    limits = defaultLimits
  }

  val default = mkConfig (SgmlDecl.openspImplied, false, false)
  val strictIso8879 = mkConfig (SgmlDecl.reference, true, true)
  val webSgml = mkConfig (SgmlDecl.webSgml, false, false)
  val html4 = mkConfig (SgmlDecl.html4, false, false)
  val docbook4 = mkConfig (SgmlDecl.docbook4, false, false)
  val iso15445 = mkConfig (SgmlDecl.iso15445, false, false)
  val xml10 = mkConfig (SgmlDecl.xml10, false, false)

  fun withDecl x (c : config) = {
    decl = x, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withAllowInlineDecl x (c : config) = {
    decl = #decl c, allowInlineDecl = x, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withResolver x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = x,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withCatalog cat c =
    withResolver (Catalog {catalog = cat, allowFilesystem = true, offlineIsoEntities = true}) c

  fun withBaseUri x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = x, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withSourceName x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = x, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withEncoding x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = x,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withActiveDoctypes x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = x, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withActiveLinktypes x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = x,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withIncludeEntities x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = x, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withCheckCapacity x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = x,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withCheckQuantity x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = x, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withReportComments x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = x,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withReportPIs x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = x, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withReportLexical x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = x,
    coalesceText = #coalesceText c, limits = #limits c
  }

  fun withCoalesceText x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = x, limits = #limits c
  }

  fun withLimits x (c : config) = {
    decl = #decl c, allowInlineDecl = #allowInlineDecl c, resolver = #resolver c,
    baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
    activeDoctypes = #activeDoctypes c, activeLinktypes = #activeLinktypes c,
    includeEntities = #includeEntities c, checkCapacity = #checkCapacity c,
    checkQuantity = #checkQuantity c, reportComments = #reportComments c,
    reportPIs = #reportPIs c, reportLexical = #reportLexical c,
    coalesceText = #coalesceText c, limits = x
  }

  fun declOf (c : config) = #decl c
  fun allowInlineDeclOf (c : config) = #allowInlineDecl c
  fun resolverOf (c : config) = #resolver c
  fun baseUriOf (c : config) = #baseUri c
  fun sourceNameOf (c : config) = #sourceName c
  fun encodingOf (c : config) = #encoding c
  fun activeDoctypesOf (c : config) = #activeDoctypes c
  fun activeLinktypesOf (c : config) = #activeLinktypes c
  fun includeEntitiesOf (c : config) = #includeEntities c
  fun checkCapacityOf (c : config) = #checkCapacity c
  fun checkQuantityOf (c : config) = #checkQuantity c
  fun reportCommentsOf (c : config) = #reportComments c
  fun reportPIsOf (c : config) = #reportPIs c
  fun reportLexicalOf (c : config) = #reportLexical c
  fun coalesceTextOf (c : config) = #coalesceText c
  fun limitsOf (c : config) = #limits c
end
