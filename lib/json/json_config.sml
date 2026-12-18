(* Forward-compatible configuration, dialect presets, and limits for lib/json. *)

(* Implements: JSON_CONFIG *)
structure JsonConfig :> JSON_CONFIG =
struct
  datatype dialect = Rfc8259 | Jsonc | Json5

  datatype duplicate_key_policy =
      PreserveAll
    | RejectDuplicate
    | KeepLast
    | KeepFirst

  type limits = {
    maxDepth : int option,
    maxStringBytes : int option,
    maxNumberBytes : int option,
    maxArrayItems : int option,
    maxObjectMembers : int option,
    maxInputBytes : int option,
    maxPatchCopyNodes : int option
  }

  type emit_config = {
    indent : int option,
    width : int,
    sortKeys : bool,
    asciiOnly : bool,
    canonical : bool,
    trailingComma : bool,
    lineEnding : string
  }

  datatype config = Cfg of {
    dialect : dialect,
    duplicateKeys : duplicate_key_policy,
    allowBom : bool,
    reportComments : bool,
    sourceName : string option,
    limits : limits
  }

  val defaultLimits : limits = {
    maxDepth = SOME 512,
    maxStringBytes = SOME 16777216,   (* 16 MiB *)
    maxNumberBytes = SOME 4096,
    maxArrayItems = SOME 1048576,     (* 1M items *)
    maxObjectMembers = SOME 1048576,  (* 1M members *)
    maxInputBytes = SOME 67108864,    (* 64 MiB *)
    maxPatchCopyNodes = SOME 16384
  }

  val unlimited : limits = {
    maxDepth = NONE,
    maxStringBytes = NONE,
    maxNumberBytes = NONE,
    maxArrayItems = NONE,
    maxObjectMembers = NONE,
    maxInputBytes = NONE,
    maxPatchCopyNodes = NONE
  }

  val rfc8259 : config = Cfg {
    dialect = Rfc8259,
    duplicateKeys = PreserveAll,
    allowBom = false,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val default : config = rfc8259

  val jsonc : config = Cfg {
    dialect = Jsonc,
    duplicateKeys = PreserveAll,
    allowBom = true,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val json5 : config = Cfg {
    dialect = Json5,
    duplicateKeys = PreserveAll,
    allowBom = true,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val compactEmit : emit_config = {
    indent = NONE,
    width = 80,
    sortKeys = false,
    asciiOnly = false,
    canonical = false,
    trailingComma = false,
    lineEnding = "\n"
  }

  val defaultEmit : emit_config = compactEmit

  val prettyEmit : emit_config = {
    indent = SOME 2,
    width = 80,
    sortKeys = false,
    asciiOnly = false,
    canonical = false,
    trailingComma = false,
    lineEnding = "\n"
  }

  val canonicalEmit : emit_config = {
    indent = NONE,
    width = 80,
    sortKeys = true,
    asciiOnly = false,
    canonical = true,
    trailingComma = false,
    lineEnding = "\n"
  }

  fun withDialect d (Cfg r) =
    Cfg {dialect = d, duplicateKeys = #duplicateKeys r, allowBom = #allowBom r,
         reportComments = #reportComments r, sourceName = #sourceName r, limits = #limits r}

  fun withDuplicateKeys p (Cfg r) =
    Cfg {dialect = #dialect r, duplicateKeys = p, allowBom = #allowBom r,
         reportComments = #reportComments r, sourceName = #sourceName r, limits = #limits r}

  fun withAllowBom b (Cfg r) =
    Cfg {dialect = #dialect r, duplicateKeys = #duplicateKeys r, allowBom = b,
         reportComments = #reportComments r, sourceName = #sourceName r, limits = #limits r}

  fun withReportComments b (Cfg r) =
    Cfg {dialect = #dialect r, duplicateKeys = #duplicateKeys r, allowBom = #allowBom r,
         reportComments = b, sourceName = #sourceName r, limits = #limits r}

  fun withSourceName s (Cfg r) =
    Cfg {dialect = #dialect r, duplicateKeys = #duplicateKeys r, allowBom = #allowBom r,
         reportComments = #reportComments r, sourceName = s, limits = #limits r}

  fun withLimits lim (Cfg r) =
    Cfg {dialect = #dialect r, duplicateKeys = #duplicateKeys r, allowBom = #allowBom r,
         reportComments = #reportComments r, sourceName = #sourceName r, limits = lim}

  fun dialectOf (Cfg r) = #dialect r
  fun duplicateKeysOf (Cfg r) = #duplicateKeys r
  fun allowBomOf (Cfg r) = #allowBom r
  fun reportCommentsOf (Cfg r) = #reportComments r
  fun sourceNameOf (Cfg r) = #sourceName r
  fun limitsOf (Cfg r) = #limits r
end
