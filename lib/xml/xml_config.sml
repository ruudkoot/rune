(* XML parser configuration (docs/plans/lib/xml.md, D4/M4). *)

(* Implements: XML_CONFIG *)
structure XmlConfig :> XML_CONFIG =
struct
  datatype mode = Strict

  datatype version_mode =
      Auto
    | Force1_0
    | Force1_1
    | Strict1_0_5e

  datatype validation =
      NonValidating
    | Validating

  type external_id = {
    publicId : string option,
    systemId : string,
    baseUri : string option
  }

  datatype external_input =
      Bytes of {
        bytes : Word8Vector.vector,
        encoding : Encoding.scheme option,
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
    | W3cCatalog
    | Custom of external_id -> external_input option

  type limits = {
    maxInputBytes : int option,
    maxElementDepth : int option,
    maxEntityDepth : int option,
    maxEntityExpansions : int option,
    maxExpandedBytes : int option,
    maxAttributes : int option,
    maxTokenBytes : int option,
    maxDtdStates : int option
  }

  type config = {
    mode : mode,
    versionMode : version_mode,
    validation : validation,
    namespaces : bool,
    checkNamespaceUris : bool,
    xmlId : bool,
    checkNormalization : bool,
    coalesceText : bool,
    reportComments : bool,
    reportPIs : bool,
    reportDtd : bool,
    baseUri : string option,
    sourceName : string option,
    encoding : Encoding.scheme option,
    resolver : resolver,
    predefinedEntities : (string * string) list,
    limits : limits
  }

  val defaultLimits : limits = {
    maxInputBytes = SOME (64 * 1024 * 1024),
    maxElementDepth = SOME 512,
    maxEntityDepth = SOME 32,
    maxEntityExpansions = SOME 10000,
    maxExpandedBytes = SOME (16 * 1024 * 1024),
    maxAttributes = SOME 4096,
    maxTokenBytes = SOME (16 * 1024 * 1024),
    maxDtdStates = SOME 4096
  }

  val unlimited : limits = {
    maxInputBytes = NONE,
    maxElementDepth = NONE,
    maxEntityDepth = NONE,
    maxEntityExpansions = NONE,
    maxExpandedBytes = NONE,
    maxAttributes = NONE,
    maxTokenBytes = NONE,
    maxDtdStates = NONE
  }

  val default : config = {
    mode = Strict,
    versionMode = Auto,
    validation = NonValidating,
    namespaces = true,
    checkNamespaceUris = false,
    xmlId = true,
    checkNormalization = false,
    coalesceText = false,
    reportComments = true,
    reportPIs = true,
    reportDtd = true,
    baseUri = NONE,
    sourceName = NONE,
    encoding = NONE,
    resolver = Deny,
    predefinedEntities = [],
    limits = defaultLimits
  }

  fun update (c : config) f = f c

  fun withMode v (c : config) =
    {mode = v, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withVersionMode v (c : config) =
    {mode = #mode c, versionMode = v, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withValidation v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = v, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withNamespaces v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = v,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withCheckNamespaceUris v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = v, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withXmlId v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = v, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withCheckNormalization v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = v,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withCoalesceText v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = v, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withReportComments v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = v, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withReportPIs v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = v,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withReportDtd v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = v, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withBaseUri v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = v, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withSourceName v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = v, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withEncoding v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = v,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withResolver v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = v, predefinedEntities = #predefinedEntities c, limits = #limits c}

  fun withPredefinedEntities v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = v, limits = #limits c}

  fun withLimits v (c : config) =
    {mode = #mode c, versionMode = #versionMode c, validation = #validation c, namespaces = #namespaces c,
     checkNamespaceUris = #checkNamespaceUris c, xmlId = #xmlId c, checkNormalization = #checkNormalization c,
     coalesceText = #coalesceText c, reportComments = #reportComments c, reportPIs = #reportPIs c,
     reportDtd = #reportDtd c, baseUri = #baseUri c, sourceName = #sourceName c, encoding = #encoding c,
     resolver = #resolver c, predefinedEntities = #predefinedEntities c, limits = v}

  fun modeOf (c : config) = #mode c
  fun versionModeOf (c : config) = #versionMode c
  fun validationOf (c : config) = #validation c
  fun namespacesOf (c : config) = #namespaces c
  fun checkNamespaceUrisOf (c : config) = #checkNamespaceUris c
  fun xmlIdOf (c : config) = #xmlId c
  fun checkNormalizationOf (c : config) = #checkNormalization c
  fun coalesceTextOf (c : config) = #coalesceText c
  fun reportCommentsOf (c : config) = #reportComments c
  fun reportPIsOf (c : config) = #reportPIs c
  fun reportDtdOf (c : config) = #reportDtd c
  fun baseUriOf (c : config) = #baseUri c
  fun sourceNameOf (c : config) = #sourceName c
  fun encodingOf (c : config) = #encoding c
  fun resolverOf (c : config) = #resolver c
  fun predefinedEntitiesOf (c : config) = #predefinedEntities c
  fun limitsOf (c : config) = #limits c
end
