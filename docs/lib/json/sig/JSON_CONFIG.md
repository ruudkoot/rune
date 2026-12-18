# signature JSON_CONFIG

[JSON](../README.md) &rsaquo; Data formats &rsaquo; **JSON_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/json/json\_config\_sig.sml](../../../../lib/json/json_config_sig.sml) |

## Synopsis

```sml
signature JSON_CONFIG
structure JsonConfig :> JSON_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`JsonConfig`](../str/JsonConfig.md) |  | [lib/json/json\_config.sml](../../../../lib/json/json_config.sml) |

Forward-compatible configuration, dialect presets (RFC 8259, JSONC, JSON5),
duplicate-key policies, emission options, and resource bounds for `lib/json`.

## Interface

<pre>
signature JSON_CONFIG =
sig
  datatype <a href="#type-dialect">dialect</a> =
      <a href="#con-rfc8259">Rfc8259</a>
    | <a href="#con-jsonc">Jsonc</a>
    | <a href="#con-json5">Json5</a>
  datatype <a href="#type-duplicate_key_policy">duplicate_key_policy</a> =
      <a href="#con-preserveall">PreserveAll</a>
    | <a href="#con-rejectduplicate">RejectDuplicate</a>
    | <a href="#con-keeplast">KeepLast</a>
    | <a href="#con-keepfirst">KeepFirst</a>
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxdepth">maxDepth</a> : int option,
    <a href="#fld-limits.maxstringbytes">maxStringBytes</a> : int option,
    <a href="#fld-limits.maxnumberbytes">maxNumberBytes</a> : int option,
    <a href="#fld-limits.maxarrayitems">maxArrayItems</a> : int option,
    <a href="#fld-limits.maxobjectmembers">maxObjectMembers</a> : int option,
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int option,
    <a href="#fld-limits.maxpatchcopynodes">maxPatchCopyNodes</a> : int option
  }
  type <a href="#type-emit_config">emit_config</a> = {
    <a href="#fld-emit_config.indent">indent</a> : int option,
    <a href="#fld-emit_config.width">width</a> : int,
    <a href="#fld-emit_config.sortkeys">sortKeys</a> : bool,
    <a href="#fld-emit_config.asciionly">asciiOnly</a> : bool,
    <a href="#fld-emit_config.canonical">canonical</a> : bool,
    <a href="#fld-emit_config.trailingcomma">trailingComma</a> : bool,
    <a href="#fld-emit_config.lineending">lineEnding</a> : string
  }
  type <a href="#type-config">config</a>
  val <a href="#val-rfc8259">rfc8259</a> : config
  val <a href="#val-default">default</a> : config
  val <a href="#val-jsonc">jsonc</a> : config
  val <a href="#val-json5">json5</a> : config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-defaultemit">defaultEmit</a> : emit_config
  val <a href="#val-compactemit">compactEmit</a> : emit_config
  val <a href="#val-prettyemit">prettyEmit</a> : emit_config
  val <a href="#val-canonicalemit">canonicalEmit</a> : emit_config
  val <a href="#val-withdialect">withDialect</a> : dialect -&gt; config -&gt; config
  val <a href="#val-withduplicatekeys">withDuplicateKeys</a> : duplicate_key_policy -&gt; config -&gt; config
  val <a href="#val-withallowbom">withAllowBom</a> : bool -&gt; config -&gt; config
  val <a href="#val-withreportcomments">withReportComments</a> : bool -&gt; config -&gt; config
  val <a href="#val-withsourcename">withSourceName</a> : string option -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-dialectof">dialectOf</a> : config -&gt; dialect
  val <a href="#val-duplicatekeysof">duplicateKeysOf</a> : config -&gt; duplicate_key_policy
  val <a href="#val-allowbomof">allowBomOf</a> : config -&gt; bool
  val <a href="#val-reportcommentsof">reportCommentsOf</a> : config -&gt; bool
  val <a href="#val-sourcenameof">sourceNameOf</a> : config -&gt; string option
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
end
</pre>

### <a name="type-dialect"></a>`dialect`

```sml
datatype dialect =
    Rfc8259
  | Jsonc
  | Json5
```

JSON lexical grammar dialect.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rfc8259"></a>`Rfc8259` |  | Strict RFC 8259 (default): no comments, no trailing commas. |
| <a name="con-jsonc"></a>`Jsonc` |  | RFC 8259 plus `//` &amp; `/* */` comments and trailing commas. |
| <a name="con-json5"></a>`Json5` |  | JSON5 1.0.0: JSONC plus single quotes, unquoted keys, hex, NaN/Inf. |

### <a name="type-duplicate_key_policy"></a>`duplicate_key_policy`

```sml
datatype duplicate_key_policy =
    PreserveAll
  | RejectDuplicate
  | KeepLast
  | KeepFirst
```

Policy when a JSON object contains duplicate member names.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-preserveall"></a>`PreserveAll` |  | Keep every member in source order (matches [`Json.decode`](../sig/JSON.md#val-decode)). |
| <a name="con-rejectduplicate"></a>`RejectDuplicate` |  | Raise [`JsonPos.JsonError`](../sig/JSON_POS.md#exn-jsonerror) (`DuplicateKey`) on duplicates. |
| <a name="con-keeplast"></a>`KeepLast` |  | Keep the last binding for each key. |
| <a name="con-keepfirst"></a>`KeepFirst` |  | Keep the first binding for each key. |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxDepth : int option,
  maxStringBytes : int option,
  maxNumberBytes : int option,
  maxArrayItems : int option,
  maxObjectMembers : int option,
  maxInputBytes : int option,
  maxPatchCopyNodes : int option
}
```

Configurable DoS and memory-safety resource bounds (31-bit int safe).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int option` |  |
| <a name="fld-limits.maxstringbytes"></a>`maxStringBytes` | `int option` |  |
| <a name="fld-limits.maxnumberbytes"></a>`maxNumberBytes` | `int option` |  |
| <a name="fld-limits.maxarrayitems"></a>`maxArrayItems` | `int option` |  |
| <a name="fld-limits.maxobjectmembers"></a>`maxObjectMembers` | `int option` |  |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int option` |  |
| <a name="fld-limits.maxpatchcopynodes"></a>`maxPatchCopyNodes` | `int option` |  |

### <a name="type-emit_config"></a>`emit_config`

```sml
type emit_config = {
  indent : int option,
  width : int,
  sortKeys : bool,
  asciiOnly : bool,
  canonical : bool,
  trailingComma : bool,
  lineEnding : string
}
```

Formatting options for JSON serialization and Pretty layout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-emit_config.indent"></a>`indent` | `int option` |  |
| <a name="fld-emit_config.width"></a>`width` | `int` |  |
| <a name="fld-emit_config.sortkeys"></a>`sortKeys` | `bool` |  |
| <a name="fld-emit_config.asciionly"></a>`asciiOnly` | `bool` |  |
| <a name="fld-emit_config.canonical"></a>`canonical` | `bool` |  |
| <a name="fld-emit_config.trailingcomma"></a>`trailingComma` | `bool` |  |
| <a name="fld-emit_config.lineending"></a>`lineEnding` | `string` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

Abstract parser and streaming configuration.

### <a name="val-rfc8259"></a>`rfc8259`

```sml
val rfc8259 : config
```

Strict RFC 8259 configuration with safe default bounds.

### <a name="val-default"></a>`default`

```sml
val default : config
```

Default configuration (alias for [`rfc8259`](#val-rfc8259)).

### <a name="val-jsonc"></a>`jsonc`

```sml
val jsonc : config
```

Opt-in JSONC preset (`//` and `/* */` comments, trailing commas).

### <a name="val-json5"></a>`json5`

```sml
val json5 : config
```

Opt-in JSON5 1.0.0 preset.

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe default resource bounds preventing deep nesting and flood DoS.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Unbounded limits for trusted large streaming inputs ([`JsonStream`](../str/JsonStream.md)).

### <a name="val-defaultemit"></a>`defaultEmit`

```sml
val defaultEmit : emit_config
```

Default JSON emission options (alias for [`compactEmit`](#val-compactemit)).

### <a name="val-compactemit"></a>`compactEmit`

```sml
val compactEmit : emit_config
```

Compact RFC 8259 emission options (`indent = NONE`).

### <a name="val-prettyemit"></a>`prettyEmit`

```sml
val prettyEmit : emit_config
```

Indented 2-space human-readable emission options.

### <a name="val-canonicalemit"></a>`canonicalEmit`

```sml
val canonicalEmit : emit_config
```

RFC 8785 JCS canonical emission options (`canonical = true`, `sortKeys = true`).

### <a name="val-withdialect"></a>`withDialect`

```sml
val withDialect : dialect -> config -> config
```

`withDialect d cfg` selects lexical dialect `d`.

### <a name="val-withduplicatekeys"></a>`withDuplicateKeys`

```sml
val withDuplicateKeys : duplicate_key_policy -> config -> config
```

`withDuplicateKeys p cfg` sets the duplicate object-key policy.

### <a name="val-withallowbom"></a>`withAllowBom`

```sml
val withAllowBom : bool -> config -> config
```

`withAllowBom b cfg` allows or rejects a leading UTF-8 BOM (default `false`).

### <a name="val-withreportcomments"></a>`withReportComments`

```sml
val withReportComments : bool -> config -> config
```

`withReportComments b cfg` controls whether [`JsonStream`](../str/JsonStream.md) emits `Comment` events.

### <a name="val-withsourcename"></a>`withSourceName`

```sml
val withSourceName : string option -> config -> config
```

`withSourceName name cfg` attaches a file or stream name to all spans.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits lim cfg` sets parser and patch resource bounds.

### <a name="val-dialectof"></a>`dialectOf`

```sml
val dialectOf : config -> dialect
```

`dialectOf cfg` returns the active dialect of `cfg`.

**Example** `JsonConfig.dialectOf JsonConfig.default = JsonConfig.Rfc8259`

### <a name="val-duplicatekeysof"></a>`duplicateKeysOf`

```sml
val duplicateKeysOf : config -> duplicate_key_policy
```

`duplicateKeysOf cfg` returns the duplicate-key policy of `cfg`.

### <a name="val-allowbomof"></a>`allowBomOf`

```sml
val allowBomOf : config -> bool
```

`allowBomOf cfg` is `true` iff a leading UTF-8 BOM is permitted.

### <a name="val-reportcommentsof"></a>`reportCommentsOf`

```sml
val reportCommentsOf : config -> bool
```

`reportCommentsOf cfg` is `true` iff [`JsonStream`](../str/JsonStream.md) emits `Comment` events.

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

<sub>Generated by runedoc from lib/json/json\_config\_sig.sml; do not edit.</sub>
