(* YAML 1.2.2 standard schemas (Failsafe, JSON, Core), opt-in YAML 1.1 type
   repository resolution, scalar/collection presentation styles, and safe
   plain-scalar quoting checks.

   Area: Data formats *)
signature YAML_SCHEMA =
sig
  (* Presentation style of a YAML scalar node. *)
  datatype scalar_style =
      Plain
    | SingleQuoted
    | DoubleQuoted
    | Literal
    | Folded

  (* Block scalar trailing-newline chomping indicator (YAML 1.2.2 section 8.1.1.2). *)
  datatype chomp =
      Clip
    | Strip
    | Keep

  (* Presentation style of a YAML sequence or mapping node. *)
  datatype collection_style =
      Block
    | Flow

  (* Built-in YAML schema presets. *)
  datatype schema_kind =
      Failsafe
    | Json
    | Core
    | Yaml1_1

  (* Canonical resolved YAML tag classification. *)
  datatype tag_kind =
      NullTag
    | BoolTag
    | IntTag
    | FloatTag
    | StrTag
    | BinaryTag
    | TimestampTag
    | SeqTag
    | MapTag
    | MergeTag
    | SetTag
    | OmapTag
    | PairsTag
    | CustomTag of string

  (* A resolved scalar interpretation produced by a schema. *)
  datatype resolved_scalar =
      ResolvedNull
    | ResolvedBool of bool
    | ResolvedInt of IntInf.int
    | ResolvedFloat of real
    | ResolvedStr of string
    | ResolvedBytes of Word8Vector.vector
    | ResolvedDate of CivilDate.t
    | ResolvedPlainDateTime of DateTime.plain
    | ResolvedZonedDateTime of {instant : DateTime.instant, offsetSec : int}
    | ResolvedMerge

  (* An immutable tag and scalar resolution schema. *)
  type schema

  (* Canonical URI for the YAML null tag (`"tag:yaml.org,2002:null"`). *)
  val nullTagUri : string

  (* Canonical URI for the YAML boolean tag (`"tag:yaml.org,2002:bool"`). *)
  val boolTagUri : string

  (* Canonical URI for the YAML integer tag (`"tag:yaml.org,2002:int"`). *)
  val intTagUri : string

  (* Canonical URI for the YAML float tag (`"tag:yaml.org,2002:float"`). *)
  val floatTagUri : string

  (* Canonical URI for the YAML string tag (`"tag:yaml.org,2002:str"`). *)
  val strTagUri : string

  (* Canonical URI for the YAML sequence tag (`"tag:yaml.org,2002:seq"`). *)
  val seqTagUri : string

  (* Canonical URI for the YAML mapping tag (`"tag:yaml.org,2002:map"`). *)
  val mapTagUri : string

  (* Canonical URI for the YAML 1.1 binary tag (`"tag:yaml.org,2002:binary"`). *)
  val binaryTagUri : string

  (* Canonical URI for the YAML 1.1 timestamp tag (`"tag:yaml.org,2002:timestamp"`). *)
  val timestampTagUri : string

  (* Canonical URI for the YAML 1.1 merge-key tag (`"tag:yaml.org,2002:merge"`). *)
  val mergeTagUri : string

  (* Canonical URI for the YAML 1.1 set tag (`"tag:yaml.org,2002:set"`). *)
  val setTagUri : string

  (* Canonical URI for the YAML 1.1 ordered-map tag (`"tag:yaml.org,2002:omap"`). *)
  val omapTagUri : string

  (* Canonical URI for the YAML 1.1 pairs tag (`"tag:yaml.org,2002:pairs"`). *)
  val pairsTagUri : string

  (* YAML 1.2.2 Failsafe Schema (section 10.1): only `map`, `seq`, and `str`. *)
  val failsafe : schema

  (* YAML 1.2.2 JSON Schema (section 10.2): strict RFC 8259 scalar typing. *)
  val json : schema

  (* YAML 1.2.2 Core Schema (section 10.3, default). *)
  val core : schema

  (* Opt-in YAML 1.1 schema (`yes`/`no`/`on`/`off`, legacy octals, `<<` merge,
     `!!binary`, `!!timestamp`, `!!set`, `!!omap`, `!!pairs`). *)
  val yaml11 : schema

  (* `fromKind k` returns the built-in schema corresponding to `k`. *)
  val fromKind : schema_kind -> schema

  (* `custom spec` builds a schema extending `base` with custom plain-scalar
     and explicit-tag resolvers. *)
  val custom : {
    name : string,
    base : schema,
    resolvePlain : string -> (tag_kind * resolved_scalar) option,
    resolveExplicit : string * string -> resolved_scalar option
  } -> schema

  (* `name s` returns the human-readable name of schema `s`.

     Example: `YamlSchema.name YamlSchema.core = "core"` *)
  val name : schema -> string

  (* `classifyTag uri` maps a resolved tag URI (such as `"tag:yaml.org,2002:int"`)
     to its `tag_kind`.

     Example: `YamlSchema.classifyTag YamlSchema.intTagUri = YamlSchema.IntTag` *)
  val classifyTag : string -> tag_kind

  (* `resolveScalar s {tag, style, value}` resolves a scalar token under schema `s`.

     Raises: `YamlPos.YamlError` (`Schema` or `Tag`) if an explicit tag or strict
     JSON-schema plain scalar fails validation. *)
  val resolveScalar : schema -> {
    tag : string option,
    style : scalar_style,
    value : string
  } -> tag_kind * resolved_scalar

  (* `isSafePlain s {inFlow, value}` is `true` iff `value` emits safely as a plain string under `s`.

     Checks lexical plain-scalar rules in block or flow context and verifies
     that `value` round-trips back as `ResolvedStr value`.

     Example: `not (YamlSchema.isSafePlain YamlSchema.core {inFlow = false, value = "true"})` *)
  val isSafePlain : schema -> {inFlow : bool, value : string} -> bool

  (* `needsQuoting s {inFlow, safeForYaml11, value}` is `true` iff `value` must be quoted under `s`.

     When `safeForYaml11` is `true`, also requires quoting for YAML 1.1
     ambiguous tokens such as `"NO"` or `"0755"`.

     Example: `YamlSchema.needsQuoting YamlSchema.core {inFlow = false, safeForYaml11 = true, value = "NO"}` *)
  val needsQuoting : schema -> {inFlow : bool, safeForYaml11 : bool, value : string} -> bool

  (* `parseTimestamp s` parses a YAML 1.1 `!!timestamp` scalar via `lib/calendar`, or `NONE`.

     Returns `ResolvedDate`, `ResolvedPlainDateTime`, or `ResolvedZonedDateTime`
     when `s` matches the YAML timestamp grammar. *)
  val parseTimestamp : string -> resolved_scalar option

  (* `formatTimestamp t` formats a `ResolvedDate`, `ResolvedPlainDateTime`, or
     `ResolvedZonedDateTime` value in canonical ISO-8601 YAML timestamp form.

     Raises: `Domain` for non-timestamp `resolved_scalar` inputs. *)
  val formatTimestamp : resolved_scalar -> string
end
