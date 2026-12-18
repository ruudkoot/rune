(* Implements: CSS_CONFIG *)
structure CssConfig :> CSS_CONFIG =
struct
  datatype error_recovery = Lenient | Strict

  type limits = {
    maxInputBytes : int option,
    maxTokens : int option,
    maxRules : int option,
    maxDepth : int option,
    maxSelectors : int option
  }

  type emit_config = {
    indent : int,
    width : int,
    minify : bool,
    lineEnding : string
  }

  type config = {
    recovery : error_recovery,
    limits : limits,
    sourceName : string option
  }

  val defaultLimits : limits = {
    maxInputBytes = SOME 67108864,  (* 64 MiB *)
    maxTokens = SOME 2097152,
    maxRules = SOME 131072,
    maxDepth = SOME 128,
    maxSelectors = SOME 131072
  }

  val unlimited : limits = {
    maxInputBytes = NONE,
    maxTokens = NONE,
    maxRules = NONE,
    maxDepth = SOME 512,
    maxSelectors = NONE
  }

  val default : config = {
    recovery = Lenient,
    limits = defaultLimits,
    sourceName = NONE
  }

  val strict : config = {
    recovery = Strict,
    limits = defaultLimits,
    sourceName = NONE
  }

  val defaultEmit : emit_config = {
    indent = 2,
    width = 80,
    minify = false,
    lineEnding = "\n"
  }

  val compactEmit : emit_config = {
    indent = 0,
    width = 80,
    minify = true,
    lineEnding = "\n"
  }

  val prettyEmit : emit_config = defaultEmit

  fun withErrorRecovery r (c : config) : config =
    {recovery = r, limits = #limits c, sourceName = #sourceName c}

  fun withLimits lim (c : config) : config =
    {recovery = #recovery c, limits = lim, sourceName = #sourceName c}

  fun withSourceName src (c : config) : config =
    {recovery = #recovery c, limits = #limits c, sourceName = src}

  fun errorRecoveryOf (c : config) = #recovery c
  fun limitsOf (c : config) = #limits c
  fun sourceNameOf (c : config) = #sourceName c
end
