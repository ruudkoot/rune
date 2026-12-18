(* Forward-compatible configuration, dialect presets (RFC 8259, JSONC, JSON5),
   duplicate-key policies, emission options, and resource bounds for `lib/json`.

   Area: Data formats *)
signature JSON_CONFIG =
sig
  (* JSON lexical grammar dialect. *)
  datatype dialect =
      Rfc8259 (* Strict RFC 8259 (default): no comments, no trailing commas. *)
    | Jsonc   (* RFC 8259 plus `//` & `/* */` comments and trailing commas. *)
    | Json5   (* JSON5 1.0.0: JSONC plus single quotes, unquoted keys, hex, NaN/Inf. *)

  (* Policy when a JSON object contains duplicate member names. *)
  datatype duplicate_key_policy =
      PreserveAll     (* Keep every member in source order (matches `Json.decode`). *)
    | RejectDuplicate (* Raise `JsonPos.JsonError` (`DuplicateKey`) on duplicates. *)
    | KeepLast        (* Keep the last binding for each key. *)
    | KeepFirst       (* Keep the first binding for each key. *)

  (* Configurable DoS and memory-safety resource bounds (31-bit int safe). *)
  type limits = {
    maxDepth : int option,
    maxStringBytes : int option,
    maxNumberBytes : int option,
    maxArrayItems : int option,
    maxObjectMembers : int option,
    maxInputBytes : int option,
    maxPatchCopyNodes : int option
  }

  (* Formatting options for JSON serialization and Pretty layout. *)
  type emit_config = {
    indent : int option,
    width : int,
    sortKeys : bool,
    asciiOnly : bool,
    canonical : bool,
    trailingComma : bool,
    lineEnding : string
  }

  (* Abstract parser and streaming configuration. *)
  type config

  (* Strict RFC 8259 configuration with safe default bounds. *)
  val rfc8259 : config

  (* Default configuration (alias for `rfc8259`). *)
  val default : config

  (* Opt-in JSONC preset (`//` and `/* */` comments, trailing commas). *)
  val jsonc : config

  (* Opt-in JSON5 1.0.0 preset. *)
  val json5 : config

  (* Safe default resource bounds preventing deep nesting and flood DoS. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`JsonStream`). *)
  val unlimited : limits

  (* Default JSON emission options (alias for `compactEmit`). *)
  val defaultEmit : emit_config

  (* Compact RFC 8259 emission options (`indent = NONE`). *)
  val compactEmit : emit_config

  (* Indented 2-space human-readable emission options. *)
  val prettyEmit : emit_config

  (* RFC 8785 JCS canonical emission options (`canonical = true`, `sortKeys = true`). *)
  val canonicalEmit : emit_config

  (* `withDialect d cfg` selects lexical dialect `d`. *)
  val withDialect : dialect -> config -> config

  (* `withDuplicateKeys p cfg` sets the duplicate object-key policy. *)
  val withDuplicateKeys : duplicate_key_policy -> config -> config

  (* `withAllowBom b cfg` allows or rejects a leading UTF-8 BOM (default `false`). *)
  val withAllowBom : bool -> config -> config

  (* `withReportComments b cfg` controls whether `JsonStream` emits `Comment` events. *)
  val withReportComments : bool -> config -> config

  (* `withSourceName name cfg` attaches a file or stream name to all spans. *)
  val withSourceName : string option -> config -> config

  (* `withLimits lim cfg` sets parser and patch resource bounds. *)
  val withLimits : limits -> config -> config

  (* `dialectOf cfg` returns the active dialect of `cfg`.

     Example: `JsonConfig.dialectOf JsonConfig.default = JsonConfig.Rfc8259` *)
  val dialectOf : config -> dialect

  (* `duplicateKeysOf cfg` returns the duplicate-key policy of `cfg`. *)
  val duplicateKeysOf : config -> duplicate_key_policy

  (* `allowBomOf cfg` is `true` iff a leading UTF-8 BOM is permitted. *)
  val allowBomOf : config -> bool

  (* `reportCommentsOf cfg` is `true` iff `JsonStream` emits `Comment` events. *)
  val reportCommentsOf : config -> bool

  (* `sourceNameOf cfg` returns the source label attached to spans, if any. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` returns the active resource limits of `cfg`. *)
  val limitsOf : config -> limits
end
