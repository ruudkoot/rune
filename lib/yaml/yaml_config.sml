(* YAML parser, resolver, and emitter configuration (docs/plans/lib/yaml.md, D1/M1). *)

(* Implements: YAML_CONFIG *)
structure YamlConfig :> YAML_CONFIG =
struct
  datatype version_mode =
      Strict1_2
    | Auto1_1
    | Force1_1

  datatype duplicate_key_policy =
      RejectDuplicate
    | KeepLast
    | KeepFirst
    | PreserveAll

  type limits = {
    maxDepth : int option,
    maxAliasExpansions : int option,
    maxExpandedNodes : int option,
    maxExpandedBytes : int option,
    maxScalarBytes : int option,
    maxSimpleKeyBytes : int option,
    maxDocuments : int option,
    maxInputBytes : int option
  }

  type emit_config = {
    indent : int,
    width : int,
    canonical : bool,
    explicitStart : bool,
    explicitEnd : bool,
    flowLevel : int option,
    safeForYaml11 : bool,
    sortKeys : bool,
    lineEnding : string,
    encoding : Encoding.scheme
  }

  type config = {
    versionMode : version_mode,
    schema : YamlSchema.schema,
    duplicateKeys : duplicate_key_policy,
    mergeKeys : bool,
    resolveAliases : bool,
    reportComments : bool,
    encoding : Encoding.scheme option,
    sourceName : string option,
    limits : limits
  }

  val defaultLimits : limits = {
    maxDepth = SOME 256,
    maxAliasExpansions = SOME 10000,
    maxExpandedNodes = SOME 100000,
    maxExpandedBytes = SOME (16 * 1024 * 1024),
    maxScalarBytes = SOME (16 * 1024 * 1024),
    maxSimpleKeyBytes = SOME 1024,
    maxDocuments = SOME 10000,
    maxInputBytes = NONE
  }

  val unlimited : limits = {
    maxDepth = NONE,
    maxAliasExpansions = NONE,
    maxExpandedNodes = NONE,
    maxExpandedBytes = NONE,
    maxScalarBytes = NONE,
    maxSimpleKeyBytes = SOME 1024,
    maxDocuments = NONE,
    maxInputBytes = NONE
  }

  val defaultEmit : emit_config = {
    indent = 2,
    width = 80,
    canonical = false,
    explicitStart = false,
    explicitEnd = false,
    flowLevel = NONE,
    safeForYaml11 = true,
    sortKeys = false,
    lineEnding = "\n",
    encoding = Encoding.Utf8
  }

  val default : config = {
    versionMode = Strict1_2,
    schema = YamlSchema.core,
    duplicateKeys = RejectDuplicate,
    mergeKeys = false,
    resolveAliases = true,
    reportComments = false,
    encoding = NONE,
    sourceName = NONE,
    limits = defaultLimits
  }

  val strict12 = default

  val compat11 : config = {
    versionMode = Force1_1,
    schema = YamlSchema.yaml11,
    duplicateKeys = KeepLast,
    mergeKeys = true,
    resolveAliases = true,
    reportComments = false,
    encoding = NONE,
    sourceName = NONE,
    limits = defaultLimits
  }

  val jsonCompat : config = {
    versionMode = Strict1_2,
    schema = YamlSchema.json,
    duplicateKeys = RejectDuplicate,
    mergeKeys = false,
    resolveAliases = true,
    reportComments = false,
    encoding = NONE,
    sourceName = NONE,
    limits = defaultLimits
  }

  fun withVersionMode v (c : config) =
    {versionMode = v, schema = #schema c, duplicateKeys = #duplicateKeys c,
     mergeKeys = #mergeKeys c, resolveAliases = #resolveAliases c,
     reportComments = #reportComments c, encoding = #encoding c,
     sourceName = #sourceName c, limits = #limits c}

  fun withSchema v (c : config) =
    {versionMode = #versionMode c, schema = v, duplicateKeys = #duplicateKeys c,
     mergeKeys = #mergeKeys c, resolveAliases = #resolveAliases c,
     reportComments = #reportComments c, encoding = #encoding c,
     sourceName = #sourceName c, limits = #limits c}

  fun withDuplicateKeys v (c : config) =
    {versionMode = #versionMode c, schema = #schema c, duplicateKeys = v,
     mergeKeys = #mergeKeys c, resolveAliases = #resolveAliases c,
     reportComments = #reportComments c, encoding = #encoding c,
     sourceName = #sourceName c, limits = #limits c}

  fun withMergeKeys v (c : config) =
    {versionMode = #versionMode c, schema = #schema c, duplicateKeys = #duplicateKeys c,
     mergeKeys = v, resolveAliases = #resolveAliases c,
     reportComments = #reportComments c, encoding = #encoding c,
     sourceName = #sourceName c, limits = #limits c}

  fun withResolveAliases v (c : config) =
    {versionMode = #versionMode c, schema = #schema c, duplicateKeys = #duplicateKeys c,
     mergeKeys = #mergeKeys c, resolveAliases = v,
     reportComments = #reportComments c, encoding = #encoding c,
     sourceName = #sourceName c, limits = #limits c}

  fun withReportComments v (c : config) =
    {versionMode = #versionMode c, schema = #schema c, duplicateKeys = #duplicateKeys c,
     mergeKeys = #mergeKeys c, resolveAliases = #resolveAliases c,
     reportComments = v, encoding = #encoding c,
     sourceName = #sourceName c, limits = #limits c}

  fun withEncoding v (c : config) =
    {versionMode = #versionMode c, schema = #schema c, duplicateKeys = #duplicateKeys c,
     mergeKeys = #mergeKeys c, resolveAliases = #resolveAliases c,
     reportComments = #reportComments c, encoding = v,
     sourceName = #sourceName c, limits = #limits c}

  fun withSourceName v (c : config) =
    {versionMode = #versionMode c, schema = #schema c, duplicateKeys = #duplicateKeys c,
     mergeKeys = #mergeKeys c, resolveAliases = #resolveAliases c,
     reportComments = #reportComments c, encoding = #encoding c,
     sourceName = v, limits = #limits c}

  fun withLimits v (c : config) =
    {versionMode = #versionMode c, schema = #schema c, duplicateKeys = #duplicateKeys c,
     mergeKeys = #mergeKeys c, resolveAliases = #resolveAliases c,
     reportComments = #reportComments c, encoding = #encoding c,
     sourceName = #sourceName c, limits = v}

  fun versionModeOf (c : config) = #versionMode c
  fun schemaOf (c : config) = #schema c
  fun duplicateKeysOf (c : config) = #duplicateKeys c
  fun mergeKeysOf (c : config) = #mergeKeys c
  fun resolveAliasesOf (c : config) = #resolveAliases c
  fun reportCommentsOf (c : config) = #reportComments c
  fun encodingOf (c : config) = #encoding c
  fun sourceNameOf (c : config) = #sourceName c
  fun limitsOf (c : config) = #limits c
end
