(* Forward-compatible configuration and resource limits for TOML (M1). *)

(* Implements: TOML_CONFIG *)
structure TomlConfig :> TOML_CONFIG =
struct
  datatype version =
      V1_1
    | V1_0

  datatype int_range =
      Arbitrary
    | Int64

  type limits = {
    maxDepth : int option,
    maxKeySegments : int option,
    maxKeys : int option,
    maxTables : int option,
    maxArrayItems : int option,
    maxStringBytes : int option,
    maxNumberDigits : int option,
    maxInputBytes : int option
  }

  type emit_config = {
    version : version,
    indent : int,
    width : int,
    sortKeys : bool,
    preferInlineTables : bool,
    inlineTableMaxKeys : int,
    multilineStrings : bool,
    trailingComma : bool,
    lineEnding : string
  }

  type config = {
    version : version,
    intRange : int_range,
    allowBom : bool,
    reportComments : bool,
    sourceName : string option,
    limits : limits
  }

  val defaultLimits : limits = {
    maxDepth = SOME 128,
    maxKeySegments = SOME 128,
    maxKeys = SOME 100000,
    maxTables = SOME 20000,
    maxArrayItems = SOME 200000,
    maxStringBytes = SOME (16 * 1024 * 1024),
    maxNumberDigits = SOME 1024,
    maxInputBytes = SOME (64 * 1024 * 1024)
  }

  val unlimited : limits = {
    maxDepth = SOME 256,
    maxKeySegments = NONE,
    maxKeys = NONE,
    maxTables = NONE,
    maxArrayItems = NONE,
    maxStringBytes = NONE,
    maxNumberDigits = SOME 4096,
    maxInputBytes = NONE
  }

  val default : config = {
    version = V1_1,
    intRange = Arbitrary,
    allowBom = false,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val v1_1 = default

  val v1_0 : config = {
    version = V1_0,
    intRange = Arbitrary,
    allowBom = false,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val defaultEmit : emit_config = {
    version = V1_1,
    indent = 2,
    width = 80,
    sortKeys = false,
    preferInlineTables = false,
    inlineTableMaxKeys = 4,
    multilineStrings = true,
    trailingComma = false,
    lineEnding = "\n"
  }

  val emitV1_0 : emit_config = {
    version = V1_0,
    indent = 2,
    width = 80,
    sortKeys = false,
    preferInlineTables = false,
    inlineTableMaxKeys = 4,
    multilineStrings = true,
    trailingComma = false,
    lineEnding = "\n"
  }

  fun withVersion v ({intRange, allowBom, reportComments, sourceName, limits, ...} : config) : config =
    {version = v, intRange = intRange, allowBom = allowBom,
     reportComments = reportComments, sourceName = sourceName, limits = limits}

  fun withIntRange r ({version, allowBom, reportComments, sourceName, limits, ...} : config) : config =
    {version = version, intRange = r, allowBom = allowBom,
     reportComments = reportComments, sourceName = sourceName, limits = limits}

  fun withAllowBom b ({version, intRange, reportComments, sourceName, limits, ...} : config) : config =
    {version = version, intRange = intRange, allowBom = b,
     reportComments = reportComments, sourceName = sourceName, limits = limits}

  fun withReportComments b ({version, intRange, allowBom, sourceName, limits, ...} : config) : config =
    {version = version, intRange = intRange, allowBom = allowBom,
     reportComments = b, sourceName = sourceName, limits = limits}

  fun withSourceName s ({version, intRange, allowBom, reportComments, limits, ...} : config) : config =
    {version = version, intRange = intRange, allowBom = allowBom,
     reportComments = reportComments, sourceName = s, limits = limits}

  fun withLimits lim ({version, intRange, allowBom, reportComments, sourceName, ...} : config) : config =
    {version = version, intRange = intRange, allowBom = allowBom,
     reportComments = reportComments, sourceName = sourceName, limits = lim}

  fun versionOf (c : config) = #version c
  fun intRangeOf (c : config) = #intRange c
  fun allowBomOf (c : config) = #allowBom c
  fun reportCommentsOf (c : config) = #reportComments c
  fun sourceNameOf (c : config) = #sourceName c
  fun limitsOf (c : config) = #limits c
end
