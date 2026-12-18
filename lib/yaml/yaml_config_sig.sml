(* Forward-compatible configuration and resource bounds for YAML parsing,
   schema resolution, and emission.

   `config` is abstract so future options (such as custom tag hooks or lenient
   recovery policies) can be added without breaking SML '97 callers.

   Area: Data formats *)
signature YAML_CONFIG =
sig
  (* Policy for `%YAML` directives and version-specific grammar rules. *)
  datatype version_mode =
      Strict1_2   (* Always parse as YAML 1.2.2; accept `%YAML 1.1` as 1.2 per spec section 6.8.1. *)
    | Auto1_1     (* Switch to YAML 1.1 rules when `%YAML 1.1` directive is present. *)
    | Force1_1    (* Always apply YAML 1.1 line-break and compatibility rules. *)

  (* Policy when a mapping contains two equal keys. *)
  datatype duplicate_key_policy =
      RejectDuplicate  (* Strict YAML 1.2.2 section 3.2.1.1 (default). *)
    | KeepLast         (* Legacy YAML 1.1 / PyYAML behavior: later entry wins. *)
    | KeepFirst        (* Keep first entry, ignore subsequent duplicates. *)
    | PreserveAll      (* Keep all entries in source order in `Yaml.Map`. *)

  (* Configurable DoS and memory-safety resource bounds. *)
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

  (* Formatting options for YAML emission and serialization. *)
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

  (* Abstract parser and resolver configuration. *)
  type config

  (* Strict YAML 1.2.2 Core Schema configuration with safe default limits. *)
  val default : config

  (* Alias for strict YAML 1.2.2 Core Schema (`default`). *)
  val strict12 : config

  (* Opt-in YAML 1.1 compatibility preset (`Force1_1`, `YamlSchema.yaml11`,
     merge keys enabled, `KeepLast` duplicate keys). *)
  val compat11 : config

  (* Strict YAML 1.2.2 JSON Schema preset (`YamlSchema.json`). *)
  val jsonCompat : config

  (* Safe default resource bounds preventing alias bombs and stack overflow. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`YamlStream`). *)
  val unlimited : limits

  (* Default human-readable block-style emission options (`indent = 2`,
     `width = 80`, `safeForYaml11 = true`, UTF-8, LF). *)
  val defaultEmit : emit_config

  (* `withVersionMode m cfg` sets the YAML version handling policy. *)
  val withVersionMode : version_mode -> config -> config

  (* `withSchema s cfg` sets the active tag and scalar resolution schema. *)
  val withSchema : YamlSchema.schema -> config -> config

  (* `withDuplicateKeys p cfg` sets the duplicate mapping-key policy. *)
  val withDuplicateKeys : duplicate_key_policy -> config -> config

  (* `withMergeKeys b cfg` enables or disables YAML 1.1 `<<` mapping merges. *)
  val withMergeKeys : bool -> config -> config

  (* `withResolveAliases b cfg` controls whether `Yaml` expands `*alias` nodes
     when building `Yaml.value` trees. *)
  val withResolveAliases : bool -> config -> config

  (* `withReportComments b cfg` controls whether `YamlStream` emits `Comment`
     events during streaming. *)
  val withReportComments : bool -> config -> config

  (* `withEncoding enc cfg` overrides automatic BOM / section 5.2 encoding detection. *)
  val withEncoding : Encoding.scheme option -> config -> config

  (* `withSourceName name cfg` attaches a file or stream name to all spans. *)
  val withSourceName : string option -> config -> config

  (* `withLimits lim cfg` sets parser and expansion resource bounds. *)
  val withLimits : limits -> config -> config

  (* ---- Read-only configuration accessors ---- *)

  (* `versionModeOf cfg` returns the active YAML version mode of `cfg`. *)
  val versionModeOf : config -> version_mode

  (* `schemaOf cfg` returns the active `YamlSchema.schema` of `cfg`. *)
  val schemaOf : config -> YamlSchema.schema

  (* `duplicateKeysOf cfg` returns the duplicate mapping-key policy of `cfg`. *)
  val duplicateKeysOf : config -> duplicate_key_policy

  (* `mergeKeysOf cfg` is `true` iff YAML 1.1 `<<` merge keys are enabled. *)
  val mergeKeysOf : config -> bool

  (* `resolveAliasesOf cfg` is `true` iff `*alias` nodes are expanded in `Yaml`. *)
  val resolveAliasesOf : config -> bool

  (* `reportCommentsOf cfg` is `true` iff `YamlStream` emits `Comment` events. *)
  val reportCommentsOf : config -> bool

  (* `encodingOf cfg` returns the forced input encoding override, if any. *)
  val encodingOf : config -> Encoding.scheme option

  (* `sourceNameOf cfg` returns the source label attached to spans, if any. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` returns the active resource limits of `cfg`. *)
  val limitsOf : config -> limits
end
