# signature YAML_SCHEMA

[YAML](../README.md) &rsaquo; Data formats &rsaquo; **YAML_SCHEMA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_schema\_sig.sml](../../../../lib/yaml/yaml_schema_sig.sml) |

## Synopsis

```sml
signature YAML_SCHEMA
structure YamlSchema :> YAML_SCHEMA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YamlSchema`](../str/YamlSchema.md) |  | [lib/yaml/yaml\_schema.sml](../../../../lib/yaml/yaml_schema.sml) |

YAML 1.2.2 standard schemas (Failsafe, JSON, Core), opt-in YAML 1.1 type
repository resolution, scalar/collection presentation styles, and safe
plain-scalar quoting checks.

## Interface

<pre>
signature YAML_SCHEMA =
sig
  datatype <a href="#type-scalar_style">scalar_style</a> =
      <a href="#con-plain">Plain</a>
    | <a href="#con-singlequoted">SingleQuoted</a>
    | <a href="#con-doublequoted">DoubleQuoted</a>
    | <a href="#con-literal">Literal</a>
    | <a href="#con-folded">Folded</a>
  datatype <a href="#type-chomp">chomp</a> =
      <a href="#con-clip">Clip</a>
    | <a href="#con-strip">Strip</a>
    | <a href="#con-keep">Keep</a>
  datatype <a href="#type-collection_style">collection_style</a> =
      <a href="#con-block">Block</a>
    | <a href="#con-flow">Flow</a>
  datatype <a href="#type-schema_kind">schema_kind</a> =
      <a href="#con-failsafe">Failsafe</a>
    | <a href="#con-json">Json</a>
    | <a href="#con-core">Core</a>
    | <a href="#con-yaml1_1">Yaml1_1</a>
  datatype <a href="#type-tag_kind">tag_kind</a> =
      <a href="#con-nulltag">NullTag</a>
    | <a href="#con-booltag">BoolTag</a>
    | <a href="#con-inttag">IntTag</a>
    | <a href="#con-floattag">FloatTag</a>
    | <a href="#con-strtag">StrTag</a>
    | <a href="#con-binarytag">BinaryTag</a>
    | <a href="#con-timestamptag">TimestampTag</a>
    | <a href="#con-seqtag">SeqTag</a>
    | <a href="#con-maptag">MapTag</a>
    | <a href="#con-mergetag">MergeTag</a>
    | <a href="#con-settag">SetTag</a>
    | <a href="#con-omaptag">OmapTag</a>
    | <a href="#con-pairstag">PairsTag</a>
    | <a href="#con-customtag">CustomTag</a> of string
  datatype <a href="#type-resolved_scalar">resolved_scalar</a> =
      <a href="#con-resolvednull">ResolvedNull</a>
    | <a href="#con-resolvedbool">ResolvedBool</a> of bool
    | <a href="#con-resolvedint">ResolvedInt</a> of IntInf.int
    | <a href="#con-resolvedfloat">ResolvedFloat</a> of real
    | <a href="#con-resolvedstr">ResolvedStr</a> of string
    | <a href="#con-resolvedbytes">ResolvedBytes</a> of Word8Vector.vector
    | <a href="#con-resolveddate">ResolvedDate</a> of CivilDate.t
    | <a href="#con-resolvedplaindatetime">ResolvedPlainDateTime</a> of DateTime.plain
    | <a href="#con-resolvedzoneddatetime">ResolvedZonedDateTime</a> of {<a href="#fld-resolvedzoneddatetime.instant">instant</a> : DateTime.instant, <a href="#fld-resolvedzoneddatetime.offsetsec">offsetSec</a> : int}
    | <a href="#con-resolvedmerge">ResolvedMerge</a>
  type <a href="#type-schema">schema</a>
  val <a href="#val-nulltaguri">nullTagUri</a> : string
  val <a href="#val-booltaguri">boolTagUri</a> : string
  val <a href="#val-inttaguri">intTagUri</a> : string
  val <a href="#val-floattaguri">floatTagUri</a> : string
  val <a href="#val-strtaguri">strTagUri</a> : string
  val <a href="#val-seqtaguri">seqTagUri</a> : string
  val <a href="#val-maptaguri">mapTagUri</a> : string
  val <a href="#val-binarytaguri">binaryTagUri</a> : string
  val <a href="#val-timestamptaguri">timestampTagUri</a> : string
  val <a href="#val-mergetaguri">mergeTagUri</a> : string
  val <a href="#val-settaguri">setTagUri</a> : string
  val <a href="#val-omaptaguri">omapTagUri</a> : string
  val <a href="#val-pairstaguri">pairsTagUri</a> : string
  val <a href="#val-failsafe">failsafe</a> : schema
  val <a href="#val-json">json</a> : schema
  val <a href="#val-core">core</a> : schema
  val <a href="#val-yaml11">yaml11</a> : schema
  val <a href="#val-fromkind">fromKind</a> : schema_kind -&gt; schema
  val <a href="#val-custom">custom</a> : {
    <a href="#fld-custom.name">name</a> : string,
    <a href="#fld-custom.base">base</a> : schema,
    <a href="#fld-custom.resolveplain">resolvePlain</a> : string -&gt; (tag_kind * resolved_scalar) option,
    <a href="#fld-custom.resolveexplicit">resolveExplicit</a> : string * string -&gt; resolved_scalar option
  } -&gt; schema
  val <a href="#val-name">name</a> : schema -&gt; string
  val <a href="#val-classifytag">classifyTag</a> : string -&gt; tag_kind
  val <a href="#val-resolvescalar">resolveScalar</a> : schema -&gt; {
    <a href="#fld-resolvescalar.tag">tag</a> : string option,
    <a href="#fld-resolvescalar.style">style</a> : scalar_style,
    <a href="#fld-resolvescalar.value">value</a> : string
  } -&gt; tag_kind * resolved_scalar
  val <a href="#val-issafeplain">isSafePlain</a> : schema -&gt; {<a href="#fld-issafeplain.inflow">inFlow</a> : bool, <a href="#fld-issafeplain.value">value</a> : string} -&gt; bool
  val <a href="#val-needsquoting">needsQuoting</a> : schema -&gt; {<a href="#fld-needsquoting.inflow">inFlow</a> : bool, <a href="#fld-needsquoting.safeforyaml11">safeForYaml11</a> : bool, <a href="#fld-needsquoting.value">value</a> : string} -&gt; bool
  val <a href="#val-parsetimestamp">parseTimestamp</a> : string -&gt; resolved_scalar option
  val <a href="#val-formattimestamp">formatTimestamp</a> : resolved_scalar -&gt; string
end
</pre>

### <a name="type-scalar_style"></a>`scalar_style`

```sml
datatype scalar_style =
    Plain
  | SingleQuoted
  | DoubleQuoted
  | Literal
  | Folded
```

Presentation style of a YAML scalar node.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-plain"></a>`Plain` |  |  |
| <a name="con-singlequoted"></a>`SingleQuoted` |  |  |
| <a name="con-doublequoted"></a>`DoubleQuoted` |  |  |
| <a name="con-literal"></a>`Literal` |  |  |
| <a name="con-folded"></a>`Folded` |  |  |

### <a name="type-chomp"></a>`chomp`

```sml
datatype chomp =
    Clip
  | Strip
  | Keep
```

Block scalar trailing-newline chomping indicator (YAML 1.2.2 section 8.1.1.2).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clip"></a>`Clip` |  |  |
| <a name="con-strip"></a>`Strip` |  |  |
| <a name="con-keep"></a>`Keep` |  |  |

### <a name="type-collection_style"></a>`collection_style`

```sml
datatype collection_style =
    Block
  | Flow
```

Presentation style of a YAML sequence or mapping node.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-block"></a>`Block` |  |  |
| <a name="con-flow"></a>`Flow` |  |  |

### <a name="type-schema_kind"></a>`schema_kind`

```sml
datatype schema_kind =
    Failsafe
  | Json
  | Core
  | Yaml1_1
```

Built-in YAML schema presets.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-failsafe"></a>`Failsafe` |  |  |
| <a name="con-json"></a>`Json` |  |  |
| <a name="con-core"></a>`Core` |  |  |
| <a name="con-yaml1_1"></a>`Yaml1_1` |  |  |

### <a name="type-tag_kind"></a>`tag_kind`

```sml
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
```

Canonical resolved YAML tag classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nulltag"></a>`NullTag` |  |  |
| <a name="con-booltag"></a>`BoolTag` |  |  |
| <a name="con-inttag"></a>`IntTag` |  |  |
| <a name="con-floattag"></a>`FloatTag` |  |  |
| <a name="con-strtag"></a>`StrTag` |  |  |
| <a name="con-binarytag"></a>`BinaryTag` |  |  |
| <a name="con-timestamptag"></a>`TimestampTag` |  |  |
| <a name="con-seqtag"></a>`SeqTag` |  |  |
| <a name="con-maptag"></a>`MapTag` |  |  |
| <a name="con-mergetag"></a>`MergeTag` |  |  |
| <a name="con-settag"></a>`SetTag` |  |  |
| <a name="con-omaptag"></a>`OmapTag` |  |  |
| <a name="con-pairstag"></a>`PairsTag` |  |  |
| <a name="con-customtag"></a>`CustomTag` | `string` |  |

### <a name="type-resolved_scalar"></a>`resolved_scalar`

```sml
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
```

A resolved scalar interpretation produced by a schema.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-resolvednull"></a>`ResolvedNull` |  |  |
| <a name="con-resolvedbool"></a>`ResolvedBool` | `bool` |  |
| <a name="con-resolvedint"></a>`ResolvedInt` | `IntInf.int` |  |
| <a name="con-resolvedfloat"></a>`ResolvedFloat` | `real` |  |
| <a name="con-resolvedstr"></a>`ResolvedStr` | `string` |  |
| <a name="con-resolvedbytes"></a>`ResolvedBytes` | `Word8Vector.vector` |  |
| <a name="con-resolveddate"></a>`ResolvedDate` | `CivilDate.t` |  |
| <a name="con-resolvedplaindatetime"></a>`ResolvedPlainDateTime` | `DateTime.plain` |  |
| <a name="con-resolvedzoneddatetime"></a>`ResolvedZonedDateTime` | `{instant : DateTime.instant, offsetSec : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-resolvedzoneddatetime.instant"></a>`instant` | `DateTime.instant` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-resolvedzoneddatetime.offsetsec"></a>`offsetSec` | `int` |  |
| <a name="con-resolvedmerge"></a>`ResolvedMerge` |  |  |

### <a name="type-schema"></a>`schema`

```sml
type schema
```

An immutable tag and scalar resolution schema.

### <a name="val-nulltaguri"></a>`nullTagUri`

```sml
val nullTagUri : string
```

Canonical URI for the YAML null tag (`"tag:yaml.org,2002:null"`).

### <a name="val-booltaguri"></a>`boolTagUri`

```sml
val boolTagUri : string
```

Canonical URI for the YAML boolean tag (`"tag:yaml.org,2002:bool"`).

### <a name="val-inttaguri"></a>`intTagUri`

```sml
val intTagUri : string
```

Canonical URI for the YAML integer tag (`"tag:yaml.org,2002:int"`).

### <a name="val-floattaguri"></a>`floatTagUri`

```sml
val floatTagUri : string
```

Canonical URI for the YAML float tag (`"tag:yaml.org,2002:float"`).

### <a name="val-strtaguri"></a>`strTagUri`

```sml
val strTagUri : string
```

Canonical URI for the YAML string tag (`"tag:yaml.org,2002:str"`).

### <a name="val-seqtaguri"></a>`seqTagUri`

```sml
val seqTagUri : string
```

Canonical URI for the YAML sequence tag (`"tag:yaml.org,2002:seq"`).

### <a name="val-maptaguri"></a>`mapTagUri`

```sml
val mapTagUri : string
```

Canonical URI for the YAML mapping tag (`"tag:yaml.org,2002:map"`).

### <a name="val-binarytaguri"></a>`binaryTagUri`

```sml
val binaryTagUri : string
```

Canonical URI for the YAML 1.1 binary tag (`"tag:yaml.org,2002:binary"`).

### <a name="val-timestamptaguri"></a>`timestampTagUri`

```sml
val timestampTagUri : string
```

Canonical URI for the YAML 1.1 timestamp tag (`"tag:yaml.org,2002:timestamp"`).

### <a name="val-mergetaguri"></a>`mergeTagUri`

```sml
val mergeTagUri : string
```

Canonical URI for the YAML 1.1 merge-key tag (`"tag:yaml.org,2002:merge"`).

### <a name="val-settaguri"></a>`setTagUri`

```sml
val setTagUri : string
```

Canonical URI for the YAML 1.1 set tag (`"tag:yaml.org,2002:set"`).

### <a name="val-omaptaguri"></a>`omapTagUri`

```sml
val omapTagUri : string
```

Canonical URI for the YAML 1.1 ordered-map tag (`"tag:yaml.org,2002:omap"`).

### <a name="val-pairstaguri"></a>`pairsTagUri`

```sml
val pairsTagUri : string
```

Canonical URI for the YAML 1.1 pairs tag (`"tag:yaml.org,2002:pairs"`).

### <a name="val-failsafe"></a>`failsafe`

```sml
val failsafe : schema
```

YAML 1.2.2 Failsafe Schema (section 10.1): only [`map`](../../basis/sig/LIST.md#val-map), `seq`, and [`str`](../../basis/sig/STRING.md#val-str).

### <a name="val-json"></a>`json`

```sml
val json : schema
```

YAML 1.2.2 JSON Schema (section 10.2): strict RFC 8259 scalar typing.

### <a name="val-core"></a>`core`

```sml
val core : schema
```

YAML 1.2.2 Core Schema (section 10.3, default).

### <a name="val-yaml11"></a>`yaml11`

```sml
val yaml11 : schema
```

Opt-in YAML 1.1 schema (`yes`/`no`/`on`/`off`, legacy octals, `<<` merge,
`!!binary`, `!!timestamp`, `!!set`, `!!omap`, `!!pairs`).

### <a name="val-fromkind"></a>`fromKind`

```sml
val fromKind : schema_kind -> schema
```

`fromKind k` returns the built-in schema corresponding to `k`.

### <a name="val-custom"></a>`custom`

```sml
val custom : {
  name : string,
  base : schema,
  resolvePlain : string -> (tag_kind * resolved_scalar) option,
  resolveExplicit : string * string -> resolved_scalar option
} -> schema
```

`custom spec` builds a schema extending `base` with custom plain-scalar
and explicit-tag resolvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-custom.name"></a>`name` | `string` |  |
| <a name="fld-custom.base"></a>`base` | `schema` |  |
| <a name="fld-custom.resolveplain"></a>`resolvePlain` | `string -> (tag_kind * resolved_scalar) option` |  |
| <a name="fld-custom.resolveexplicit"></a>`resolveExplicit` | `string * string -> resolved_scalar option` |  |

### <a name="val-name"></a>`name`

```sml
val name : schema -> string
```

`name s` returns the human-readable name of schema `s`.

**Example** `YamlSchema.name YamlSchema.core = "core"`

### <a name="val-classifytag"></a>`classifyTag`

```sml
val classifyTag : string -> tag_kind
```

`classifyTag uri` maps a resolved tag URI (such as `"tag:yaml.org,2002:int"`)
to its [`tag_kind`](#type-tag_kind).

**Example** `YamlSchema.classifyTag YamlSchema.intTagUri = YamlSchema.IntTag`

### <a name="val-resolvescalar"></a>`resolveScalar`

```sml
val resolveScalar : schema -> {
  tag : string option,
  style : scalar_style,
  value : string
} -> tag_kind * resolved_scalar
```

`resolveScalar s {tag, style, value}` resolves a scalar token under schema `s`.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) (`Schema` or `Tag`) if an explicit tag or strict
JSON-schema plain scalar fails validation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolvescalar.tag"></a>`tag` | `string option` |  |
| <a name="fld-resolvescalar.style"></a>`style` | `scalar_style` |  |
| <a name="fld-resolvescalar.value"></a>`value` | `string` |  |

### <a name="val-issafeplain"></a>`isSafePlain`

```sml
val isSafePlain : schema -> {inFlow : bool, value : string} -> bool
```

`isSafePlain s {inFlow, value}` is `true` iff `value` emits safely as a plain string under `s`.

Checks lexical plain-scalar rules in block or flow context and verifies
that `value` round-trips back as `ResolvedStr value`.

**Example** `not (YamlSchema.isSafePlain YamlSchema.core {inFlow = false, value = "true"})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issafeplain.inflow"></a>`inFlow` | `bool` |  |
| <a name="fld-issafeplain.value"></a>`value` | `string` |  |

### <a name="val-needsquoting"></a>`needsQuoting`

```sml
val needsQuoting : schema -> {inFlow : bool, safeForYaml11 : bool, value : string} -> bool
```

`needsQuoting s {inFlow, safeForYaml11, value}` is `true` iff `value` must be quoted under `s`.

When `safeForYaml11` is `true`, also requires quoting for YAML 1.1
ambiguous tokens such as `"NO"` or `"0755"`.

**Example** `YamlSchema.needsQuoting YamlSchema.core {inFlow = false, safeForYaml11 = true, value = "NO"}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-needsquoting.inflow"></a>`inFlow` | `bool` |  |
| <a name="fld-needsquoting.safeforyaml11"></a>`safeForYaml11` | `bool` |  |
| <a name="fld-needsquoting.value"></a>`value` | `string` |  |

### <a name="val-parsetimestamp"></a>`parseTimestamp`

```sml
val parseTimestamp : string -> resolved_scalar option
```

`parseTimestamp s` parses a YAML 1.1 `!!timestamp` scalar via `lib/calendar`, or `NONE`.

Returns [`ResolvedDate`](#con-resolveddate), [`ResolvedPlainDateTime`](#con-resolvedplaindatetime), or [`ResolvedZonedDateTime`](#con-resolvedzoneddatetime)
when `s` matches the YAML timestamp grammar.

### <a name="val-formattimestamp"></a>`formatTimestamp`

```sml
val formatTimestamp : resolved_scalar -> string
```

`formatTimestamp t` formats a [`ResolvedDate`](#con-resolveddate), [`ResolvedPlainDateTime`](#con-resolvedplaindatetime), or
[`ResolvedZonedDateTime`](#con-resolvedzoneddatetime) value in canonical ISO-8601 YAML timestamp form.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) for non-timestamp [`resolved_scalar`](#type-resolved_scalar) inputs.

---

<sub>Generated by runedoc from lib/yaml/yaml\_schema\_sig.sml; do not edit.</sub>
