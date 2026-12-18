(* Forward-compatible configuration and resource bounds for TOML 1.1.0 and
   strict TOML 1.0.0 parsing, streaming, and emission.

   `config` is abstract so future options (such as custom diagnostic hooks or
   future TOML revisions) can be added without breaking SML '97 callers.

   Area: Data formats *)
signature TOML_CONFIG =
sig
  (* Target TOML specification version. *)
  datatype version =
      V1_1 (* TOML v1.1.0 (default): multiline/trailing-comma inline tables, `\e`, `\xHH`, optional seconds. *)
    | V1_0 (* Strict TOML v1.0.0: rejects all 1.1.0 syntax additions. *)

  (* Integer range enforcement policy. *)
  datatype int_range =
      Arbitrary (* Arbitrary-precision `IntInf.int` (permitted by TOML 1.1.0). *)
    | Int64     (* Strict signed 64-bit bounds `[-2^63, 2^63 - 1]`. *)

  (* Configurable DoS and memory-safety resource bounds. *)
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

  (* Formatting options for TOML emission and serialization. *)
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

  (* Abstract parser and streaming configuration. *)
  type config

  (* Default TOML v1.1.0 configuration with safe default resource bounds. *)
  val default : config

  (* Explicit TOML v1.1.0 preset (`default`). *)
  val v1_1 : config

  (* Strict TOML v1.0.0 preset rejecting all TOML 1.1.0 syntax extensions. *)
  val v1_0 : config

  (* Safe default resource bounds preventing deep nesting and flood DoS. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`TomlStream`). *)
  val unlimited : limits

  (* Default human-readable TOML v1.1.0 emission options (`indent = 2`,
     `width = 80`, LF line endings). *)
  val defaultEmit : emit_config

  (* Strict TOML v1.0.0-compatible emission options (single-line inline tables,
     no `\e`/`\xHH`, always emits seconds in times/datetimes). *)
  val emitV1_0 : emit_config

  (* `withVersion v cfg` selects TOML version `v` (`V1_1` or `V1_0`). *)
  val withVersion : version -> config -> config

  (* `withIntRange r cfg` selects arbitrary-precision or strict 64-bit integer bounds. *)
  val withIntRange : int_range -> config -> config

  (* `withAllowBom b cfg` allows or rejects a leading UTF-8 BOM (`0xEF 0xBB 0xBF`;
     default `false`). *)
  val withAllowBom : bool -> config -> config

  (* `withReportComments b cfg` controls whether `TomlStream` emits `Comment` events. *)
  val withReportComments : bool -> config -> config

  (* `withSourceName name cfg` attaches a file or stream name to all spans. *)
  val withSourceName : string option -> config -> config

  (* `withLimits lim cfg` sets parser and scanner resource bounds. *)
  val withLimits : limits -> config -> config

  (* ---- Read-only configuration accessors ---- *)

  (* `versionOf cfg` returns the active TOML specification version of `cfg`.

     Example: `TomlConfig.versionOf TomlConfig.default = TomlConfig.V1_1` *)
  val versionOf : config -> version

  (* `intRangeOf cfg` returns the integer range policy of `cfg`. *)
  val intRangeOf : config -> int_range

  (* `allowBomOf cfg` is `true` iff a leading UTF-8 BOM is accepted. *)
  val allowBomOf : config -> bool

  (* `reportCommentsOf cfg` is `true` iff `TomlStream` emits `Comment` events. *)
  val reportCommentsOf : config -> bool

  (* `sourceNameOf cfg` returns the source label attached to spans, if any. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` returns the active resource limits of `cfg`. *)
  val limitsOf : config -> limits
end
