# signature YAML_CONFIG

[YAML](../README.md) &rsaquo; Data formats &rsaquo; **YAML_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_config\_sig.sml](../../../../lib/yaml/yaml_config_sig.sml) |

## Synopsis

```sml
signature YAML_CONFIG
structure YamlConfig :> YAML_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YamlConfig`](../str/YamlConfig.md) |  | [lib/yaml/yaml\_config.sml](../../../../lib/yaml/yaml_config.sml) |

Forward-compatible configuration and resource bounds for YAML parsing,
schema resolution, and emission.

[`config`](#type-config) is abstract so future options (such as custom tag hooks or lenient
recovery policies) can be added without breaking SML '97 callers.

## Contents

[Read-only configuration accessors](#read-only-configuration-accessors)

## Interface

<pre>
signature YAML_CONFIG =
sig
  datatype <a href="#type-version_mode">version_mode</a> =
      <a href="#con-strict1_2">Strict1_2</a>
    | <a href="#con-auto1_1">Auto1_1</a>
    | <a href="#con-force1_1">Force1_1</a>
  datatype <a href="#type-duplicate_key_policy">duplicate_key_policy</a> =
      <a href="#con-rejectduplicate">RejectDuplicate</a>
    | <a href="#con-keeplast">KeepLast</a>
    | <a href="#con-keepfirst">KeepFirst</a>
    | <a href="#con-preserveall">PreserveAll</a>
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxdepth">maxDepth</a> : int option,
    <a href="#fld-limits.maxaliasexpansions">maxAliasExpansions</a> : int option,
    <a href="#fld-limits.maxexpandednodes">maxExpandedNodes</a> : int option,
    <a href="#fld-limits.maxexpandedbytes">maxExpandedBytes</a> : int option,
    <a href="#fld-limits.maxscalarbytes">maxScalarBytes</a> : int option,
    <a href="#fld-limits.maxsimplekeybytes">maxSimpleKeyBytes</a> : int option,
    <a href="#fld-limits.maxdocuments">maxDocuments</a> : int option,
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int option
  }
  type <a href="#type-emit_config">emit_config</a> = {
    <a href="#fld-emit_config.indent">indent</a> : int,
    <a href="#fld-emit_config.width">width</a> : int,
    <a href="#fld-emit_config.canonical">canonical</a> : bool,
    <a href="#fld-emit_config.explicitstart">explicitStart</a> : bool,
    <a href="#fld-emit_config.explicitend">explicitEnd</a> : bool,
    <a href="#fld-emit_config.flowlevel">flowLevel</a> : int option,
    <a href="#fld-emit_config.safeforyaml11">safeForYaml11</a> : bool,
    <a href="#fld-emit_config.sortkeys">sortKeys</a> : bool,
    <a href="#fld-emit_config.lineending">lineEnding</a> : string,
    <a href="#fld-emit_config.encoding">encoding</a> : Encoding.scheme
  }
  type <a href="#type-config">config</a>
  val <a href="#val-default">default</a> : config
  val <a href="#val-strict12">strict12</a> : config
  val <a href="#val-compat11">compat11</a> : config
  val <a href="#val-jsoncompat">jsonCompat</a> : config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-defaultemit">defaultEmit</a> : emit_config
  val <a href="#val-withversionmode">withVersionMode</a> : version_mode -&gt; config -&gt; config
  val <a href="#val-withschema">withSchema</a> : YamlSchema.schema -&gt; config -&gt; config
  val <a href="#val-withduplicatekeys">withDuplicateKeys</a> : duplicate_key_policy -&gt; config -&gt; config
  val <a href="#val-withmergekeys">withMergeKeys</a> : bool -&gt; config -&gt; config
  val <a href="#val-withresolvealiases">withResolveAliases</a> : bool -&gt; config -&gt; config
  val <a href="#val-withreportcomments">withReportComments</a> : bool -&gt; config -&gt; config
  val <a href="#val-withencoding">withEncoding</a> : Encoding.scheme option -&gt; config -&gt; config
  val <a href="#val-withsourcename">withSourceName</a> : string option -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-versionmodeof">versionModeOf</a> : config -&gt; version_mode
  val <a href="#val-schemaof">schemaOf</a> : config -&gt; YamlSchema.schema
  val <a href="#val-duplicatekeysof">duplicateKeysOf</a> : config -&gt; duplicate_key_policy
  val <a href="#val-mergekeysof">mergeKeysOf</a> : config -&gt; bool
  val <a href="#val-resolvealiasesof">resolveAliasesOf</a> : config -&gt; bool
  val <a href="#val-reportcommentsof">reportCommentsOf</a> : config -&gt; bool
  val <a href="#val-encodingof">encodingOf</a> : config -&gt; Encoding.scheme option
  val <a href="#val-sourcenameof">sourceNameOf</a> : config -&gt; string option
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
end
</pre>

### <a name="type-version_mode"></a>`version_mode`

```sml
datatype version_mode =
    Strict1_2
  | Auto1_1
  | Force1_1
```

Policy for `%YAML` directives and version-specific grammar rules.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict1_2"></a>`Strict1_2` |  | Always parse as YAML 1.2.2; accept `%YAML 1.1` as 1.2 per spec section 6.8.1. |
| <a name="con-auto1_1"></a>`Auto1_1` |  | Switch to YAML 1.1 rules when `%YAML 1.1` directive is present. |
| <a name="con-force1_1"></a>`Force1_1` |  | Always apply YAML 1.1 line-break and compatibility rules. |

### <a name="type-duplicate_key_policy"></a>`duplicate_key_policy`

```sml
datatype duplicate_key_policy =
    RejectDuplicate
  | KeepLast
  | KeepFirst
  | PreserveAll
```

Policy when a mapping contains two equal keys.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rejectduplicate"></a>`RejectDuplicate` |  | Strict YAML 1.2.2 section 3.2.1.1 (default). |
| <a name="con-keeplast"></a>`KeepLast` |  | Legacy YAML 1.1 / PyYAML behavior: later entry wins. |
| <a name="con-keepfirst"></a>`KeepFirst` |  | Keep first entry, ignore subsequent duplicates. |
| <a name="con-preserveall"></a>`PreserveAll` |  | Keep all entries in source order in [`Yaml.Map`](../sig/YAML.md#con-map). |

### <a name="type-limits"></a>`limits`

```sml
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
```

Configurable DoS and memory-safety resource bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int option` |  |
| <a name="fld-limits.maxaliasexpansions"></a>`maxAliasExpansions` | `int option` |  |
| <a name="fld-limits.maxexpandednodes"></a>`maxExpandedNodes` | `int option` |  |
| <a name="fld-limits.maxexpandedbytes"></a>`maxExpandedBytes` | `int option` |  |
| <a name="fld-limits.maxscalarbytes"></a>`maxScalarBytes` | `int option` |  |
| <a name="fld-limits.maxsimplekeybytes"></a>`maxSimpleKeyBytes` | `int option` |  |
| <a name="fld-limits.maxdocuments"></a>`maxDocuments` | `int option` |  |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int option` |  |

### <a name="type-emit_config"></a>`emit_config`

```sml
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
```

Formatting options for YAML emission and serialization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-emit_config.indent"></a>`indent` | `int` |  |
| <a name="fld-emit_config.width"></a>`width` | `int` |  |
| <a name="fld-emit_config.canonical"></a>`canonical` | `bool` |  |
| <a name="fld-emit_config.explicitstart"></a>`explicitStart` | `bool` |  |
| <a name="fld-emit_config.explicitend"></a>`explicitEnd` | `bool` |  |
| <a name="fld-emit_config.flowlevel"></a>`flowLevel` | `int option` |  |
| <a name="fld-emit_config.safeforyaml11"></a>`safeForYaml11` | `bool` |  |
| <a name="fld-emit_config.sortkeys"></a>`sortKeys` | `bool` |  |
| <a name="fld-emit_config.lineending"></a>`lineEnding` | `string` |  |
| <a name="fld-emit_config.encoding"></a>`encoding` | `Encoding.scheme` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

Abstract parser and resolver configuration.

### <a name="val-default"></a>`default`

```sml
val default : config
```

Strict YAML 1.2.2 Core Schema configuration with safe default limits.

### <a name="val-strict12"></a>`strict12`

```sml
val strict12 : config
```

Alias for strict YAML 1.2.2 Core Schema ([`default`](#val-default)).

### <a name="val-compat11"></a>`compat11`

```sml
val compat11 : config
```

Opt-in YAML 1.1 compatibility preset ([`Force1_1`](#con-force1_1), [`YamlSchema.yaml11`](../sig/YAML_SCHEMA.md#val-yaml11),
merge keys enabled, [`KeepLast`](#con-keeplast) duplicate keys).

### <a name="val-jsoncompat"></a>`jsonCompat`

```sml
val jsonCompat : config
```

Strict YAML 1.2.2 JSON Schema preset ([`YamlSchema.json`](../sig/YAML_SCHEMA.md#val-json)).

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe default resource bounds preventing alias bombs and stack overflow.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Unbounded limits for trusted large streaming inputs ([`YamlStream`](../str/YamlStream.md)).

### <a name="val-defaultemit"></a>`defaultEmit`

```sml
val defaultEmit : emit_config
```

Default human-readable block-style emission options (`indent = 2`,
`width = 80`, `safeForYaml11 = true`, UTF-8, LF).

### <a name="val-withversionmode"></a>`withVersionMode`

```sml
val withVersionMode : version_mode -> config -> config
```

`withVersionMode m cfg` sets the YAML version handling policy.

### <a name="val-withschema"></a>`withSchema`

```sml
val withSchema : YamlSchema.schema -> config -> config
```

`withSchema s cfg` sets the active tag and scalar resolution schema.

### <a name="val-withduplicatekeys"></a>`withDuplicateKeys`

```sml
val withDuplicateKeys : duplicate_key_policy -> config -> config
```

`withDuplicateKeys p cfg` sets the duplicate mapping-key policy.

### <a name="val-withmergekeys"></a>`withMergeKeys`

```sml
val withMergeKeys : bool -> config -> config
```

`withMergeKeys b cfg` enables or disables YAML 1.1 `<<` mapping merges.

### <a name="val-withresolvealiases"></a>`withResolveAliases`

```sml
val withResolveAliases : bool -> config -> config
```

`withResolveAliases b cfg` controls whether [`Yaml`](../str/Yaml.md) expands `*alias` nodes
when building [`Yaml.value`](../sig/YAML.md#type-value) trees.

### <a name="val-withreportcomments"></a>`withReportComments`

```sml
val withReportComments : bool -> config -> config
```

`withReportComments b cfg` controls whether [`YamlStream`](../str/YamlStream.md) emits `Comment`
events during streaming.

### <a name="val-withencoding"></a>`withEncoding`

```sml
val withEncoding : Encoding.scheme option -> config -> config
```

`withEncoding enc cfg` overrides automatic BOM / section 5.2 encoding detection.

### <a name="val-withsourcename"></a>`withSourceName`

```sml
val withSourceName : string option -> config -> config
```

`withSourceName name cfg` attaches a file or stream name to all spans.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits lim cfg` sets parser and expansion resource bounds.

## Read-only configuration accessors

### <a name="val-versionmodeof"></a>`versionModeOf`

```sml
val versionModeOf : config -> version_mode
```

`versionModeOf cfg` returns the active YAML version mode of `cfg`.

### <a name="val-schemaof"></a>`schemaOf`

```sml
val schemaOf : config -> YamlSchema.schema
```

`schemaOf cfg` returns the active [`YamlSchema.schema`](../sig/YAML_SCHEMA.md#type-schema) of `cfg`.

### <a name="val-duplicatekeysof"></a>`duplicateKeysOf`

```sml
val duplicateKeysOf : config -> duplicate_key_policy
```

`duplicateKeysOf cfg` returns the duplicate mapping-key policy of `cfg`.

### <a name="val-mergekeysof"></a>`mergeKeysOf`

```sml
val mergeKeysOf : config -> bool
```

`mergeKeysOf cfg` is `true` iff YAML 1.1 `<<` merge keys are enabled.

### <a name="val-resolvealiasesof"></a>`resolveAliasesOf`

```sml
val resolveAliasesOf : config -> bool
```

`resolveAliasesOf cfg` is `true` iff `*alias` nodes are expanded in [`Yaml`](../str/Yaml.md).

### <a name="val-reportcommentsof"></a>`reportCommentsOf`

```sml
val reportCommentsOf : config -> bool
```

`reportCommentsOf cfg` is `true` iff [`YamlStream`](../str/YamlStream.md) emits `Comment` events.

### <a name="val-encodingof"></a>`encodingOf`

```sml
val encodingOf : config -> Encoding.scheme option
```

`encodingOf cfg` returns the forced input encoding override, if any.

### <a name="val-sourcenameof"></a>`sourceNameOf`

```sml
val sourceNameOf : config -> string option
```

`sourceNameOf cfg` returns the source label attached to spans, if any.

### <a name="val-limitsof"></a>`limitsOf`

```sml
val limitsOf : config -> limits
```

`limitsOf cfg` returns the active resource limits of `cfg`.

---

<sub>Generated by runedoc from lib/yaml/yaml\_config\_sig.sml; do not edit.</sub>
