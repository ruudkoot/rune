# signature TOML_CONFIG

[TOML](../README.md) &rsaquo; Data formats &rsaquo; **TOML_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/toml/toml\_config\_sig.sml](../../../../lib/toml/toml_config_sig.sml) |

## Synopsis

```sml
signature TOML_CONFIG
structure TomlConfig :> TOML_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TomlConfig`](../str/TomlConfig.md) |  | [lib/toml/toml\_config.sml](../../../../lib/toml/toml_config.sml) |

Forward-compatible configuration and resource bounds for TOML 1.1.0 and
strict TOML 1.0.0 parsing, streaming, and emission.

[`config`](#type-config) is abstract so future options (such as custom diagnostic hooks or
future TOML revisions) can be added without breaking SML '97 callers.

## Contents

[Read-only configuration accessors](#read-only-configuration-accessors)

## Interface

<pre>
signature TOML_CONFIG =
sig
  datatype <a href="#type-version">version</a> =
      <a href="#con-v1_1">V1_1</a>
    | <a href="#con-v1_0">V1_0</a>
  datatype <a href="#type-int_range">int_range</a> =
      <a href="#con-arbitrary">Arbitrary</a>
    | <a href="#con-int64">Int64</a>
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxdepth">maxDepth</a> : int option,
    <a href="#fld-limits.maxkeysegments">maxKeySegments</a> : int option,
    <a href="#fld-limits.maxkeys">maxKeys</a> : int option,
    <a href="#fld-limits.maxtables">maxTables</a> : int option,
    <a href="#fld-limits.maxarrayitems">maxArrayItems</a> : int option,
    <a href="#fld-limits.maxstringbytes">maxStringBytes</a> : int option,
    <a href="#fld-limits.maxnumberdigits">maxNumberDigits</a> : int option,
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int option
  }
  type <a href="#type-emit_config">emit_config</a> = {
    <a href="#fld-emit_config.version">version</a> : version,
    <a href="#fld-emit_config.indent">indent</a> : int,
    <a href="#fld-emit_config.width">width</a> : int,
    <a href="#fld-emit_config.sortkeys">sortKeys</a> : bool,
    <a href="#fld-emit_config.preferinlinetables">preferInlineTables</a> : bool,
    <a href="#fld-emit_config.inlinetablemaxkeys">inlineTableMaxKeys</a> : int,
    <a href="#fld-emit_config.multilinestrings">multilineStrings</a> : bool,
    <a href="#fld-emit_config.trailingcomma">trailingComma</a> : bool,
    <a href="#fld-emit_config.lineending">lineEnding</a> : string
  }
  type <a href="#type-config">config</a>
  val <a href="#val-default">default</a> : config
  val <a href="#val-v1_1">v1_1</a> : config
  val <a href="#val-v1_0">v1_0</a> : config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-defaultemit">defaultEmit</a> : emit_config
  val <a href="#val-emitv1_0">emitV1_0</a> : emit_config
  val <a href="#val-withversion">withVersion</a> : version -&gt; config -&gt; config
  val <a href="#val-withintrange">withIntRange</a> : int_range -&gt; config -&gt; config
  val <a href="#val-withallowbom">withAllowBom</a> : bool -&gt; config -&gt; config
  val <a href="#val-withreportcomments">withReportComments</a> : bool -&gt; config -&gt; config
  val <a href="#val-withsourcename">withSourceName</a> : string option -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-versionof">versionOf</a> : config -&gt; version
  val <a href="#val-intrangeof">intRangeOf</a> : config -&gt; int_range
  val <a href="#val-allowbomof">allowBomOf</a> : config -&gt; bool
  val <a href="#val-reportcommentsof">reportCommentsOf</a> : config -&gt; bool
  val <a href="#val-sourcenameof">sourceNameOf</a> : config -&gt; string option
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
end
</pre>

### <a name="type-version"></a>`version`

```sml
datatype version =
    V1_1
  | V1_0
```

Target TOML specification version.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-v1_1"></a>`V1_1` |  | TOML v1.1.0 (default): multiline/trailing-comma inline tables, `\e`, `\xHH`, optional seconds. |
| <a name="con-v1_0"></a>`V1_0` |  | Strict TOML v1.0.0: rejects all 1.1.0 syntax additions. |

### <a name="type-int_range"></a>`int_range`

```sml
datatype int_range =
    Arbitrary
  | Int64
```

Integer range enforcement policy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arbitrary"></a>`Arbitrary` |  | Arbitrary-precision `IntInf.int` (permitted by TOML 1.1.0). |
| <a name="con-int64"></a>`Int64` |  | Strict signed 64-bit bounds `[-2^63, 2^63 - 1]`. |

### <a name="type-limits"></a>`limits`

```sml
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
```

Configurable DoS and memory-safety resource bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int option` |  |
| <a name="fld-limits.maxkeysegments"></a>`maxKeySegments` | `int option` |  |
| <a name="fld-limits.maxkeys"></a>`maxKeys` | `int option` |  |
| <a name="fld-limits.maxtables"></a>`maxTables` | `int option` |  |
| <a name="fld-limits.maxarrayitems"></a>`maxArrayItems` | `int option` |  |
| <a name="fld-limits.maxstringbytes"></a>`maxStringBytes` | `int option` |  |
| <a name="fld-limits.maxnumberdigits"></a>`maxNumberDigits` | `int option` |  |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int option` |  |

### <a name="type-emit_config"></a>`emit_config`

```sml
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
```

Formatting options for TOML emission and serialization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-emit_config.version"></a>`version` | `version` |  |
| <a name="fld-emit_config.indent"></a>`indent` | `int` |  |
| <a name="fld-emit_config.width"></a>`width` | `int` |  |
| <a name="fld-emit_config.sortkeys"></a>`sortKeys` | `bool` |  |
| <a name="fld-emit_config.preferinlinetables"></a>`preferInlineTables` | `bool` |  |
| <a name="fld-emit_config.inlinetablemaxkeys"></a>`inlineTableMaxKeys` | `int` |  |
| <a name="fld-emit_config.multilinestrings"></a>`multilineStrings` | `bool` |  |
| <a name="fld-emit_config.trailingcomma"></a>`trailingComma` | `bool` |  |
| <a name="fld-emit_config.lineending"></a>`lineEnding` | `string` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

Abstract parser and streaming configuration.

### <a name="val-default"></a>`default`

```sml
val default : config
```

Default TOML v1.1.0 configuration with safe default resource bounds.

### <a name="val-v1_1"></a>`v1_1`

```sml
val v1_1 : config
```

Explicit TOML v1.1.0 preset ([`default`](#val-default)).

### <a name="val-v1_0"></a>`v1_0`

```sml
val v1_0 : config
```

Strict TOML v1.0.0 preset rejecting all TOML 1.1.0 syntax extensions.

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe default resource bounds preventing deep nesting and flood DoS.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Unbounded limits for trusted large streaming inputs ([`TomlStream`](../str/TomlStream.md)).

### <a name="val-defaultemit"></a>`defaultEmit`

```sml
val defaultEmit : emit_config
```

Default human-readable TOML v1.1.0 emission options (`indent = 2`,
`width = 80`, LF line endings).

### <a name="val-emitv1_0"></a>`emitV1_0`

```sml
val emitV1_0 : emit_config
```

Strict TOML v1.0.0-compatible emission options (single-line inline tables,
no `\e`/`\xHH`, always emits seconds in times/datetimes).

### <a name="val-withversion"></a>`withVersion`

```sml
val withVersion : version -> config -> config
```

`withVersion v cfg` selects TOML version `v` ([`V1_1`](#con-v1_1) or [`V1_0`](#con-v1_0)).

### <a name="val-withintrange"></a>`withIntRange`

```sml
val withIntRange : int_range -> config -> config
```

`withIntRange r cfg` selects arbitrary-precision or strict 64-bit integer bounds.

### <a name="val-withallowbom"></a>`withAllowBom`

```sml
val withAllowBom : bool -> config -> config
```

`withAllowBom b cfg` allows or rejects a leading UTF-8 BOM (`0xEF 0xBB 0xBF`;
default `false`).

### <a name="val-withreportcomments"></a>`withReportComments`

```sml
val withReportComments : bool -> config -> config
```

`withReportComments b cfg` controls whether [`TomlStream`](../str/TomlStream.md) emits `Comment` events.

### <a name="val-withsourcename"></a>`withSourceName`

```sml
val withSourceName : string option -> config -> config
```

`withSourceName name cfg` attaches a file or stream name to all spans.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits lim cfg` sets parser and scanner resource bounds.

## Read-only configuration accessors

### <a name="val-versionof"></a>`versionOf`

```sml
val versionOf : config -> version
```

`versionOf cfg` returns the active TOML specification version of `cfg`.

**Example** `TomlConfig.versionOf TomlConfig.default = TomlConfig.V1_1`

### <a name="val-intrangeof"></a>`intRangeOf`

```sml
val intRangeOf : config -> int_range
```

`intRangeOf cfg` returns the integer range policy of `cfg`.

### <a name="val-allowbomof"></a>`allowBomOf`

```sml
val allowBomOf : config -> bool
```

`allowBomOf cfg` is `true` iff a leading UTF-8 BOM is accepted.

### <a name="val-reportcommentsof"></a>`reportCommentsOf`

```sml
val reportCommentsOf : config -> bool
```

`reportCommentsOf cfg` is `true` iff [`TomlStream`](../str/TomlStream.md) emits `Comment` events.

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

<sub>Generated by runedoc from lib/toml/toml\_config\_sig.sml; do not edit.</sub>
