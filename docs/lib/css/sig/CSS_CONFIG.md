# signature CSS_CONFIG

[CSS](../README.md) &rsaquo; XML and Web &rsaquo; **CSS_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_config\_sig.sml](../../../../lib/css/css_config_sig.sml) |

## Synopsis

```sml
signature CSS_CONFIG
structure CssConfig :> CSS_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssConfig`](../str/CssConfig.md) |  | [lib/css/css\_config.sml](../../../../lib/css/css_config.sml) |

Configuration presets, DoS resource bounds, and formatting options for
`lib/css` parsers, streaming decoders, and lossless CST editors.

## Interface

<pre>
signature CSS_CONFIG =
sig
  datatype <a href="#type-error_recovery">error_recovery</a> =
      <a href="#con-lenient">Lenient</a>
    | <a href="#con-strict">Strict</a>
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int option,
    <a href="#fld-limits.maxtokens">maxTokens</a> : int option,
    <a href="#fld-limits.maxrules">maxRules</a> : int option,
    <a href="#fld-limits.maxdepth">maxDepth</a> : int option,
    <a href="#fld-limits.maxselectors">maxSelectors</a> : int option
  }
  type <a href="#type-emit_config">emit_config</a> = {
    <a href="#fld-emit_config.indent">indent</a> : int,
    <a href="#fld-emit_config.width">width</a> : int,
    <a href="#fld-emit_config.minify">minify</a> : bool,
    <a href="#fld-emit_config.lineending">lineEnding</a> : string
  }
  type <a href="#type-config">config</a>
  val <a href="#val-default">default</a> : config
  val <a href="#val-strict">strict</a> : config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-defaultemit">defaultEmit</a> : emit_config
  val <a href="#val-compactemit">compactEmit</a> : emit_config
  val <a href="#val-prettyemit">prettyEmit</a> : emit_config
  val <a href="#val-witherrorrecovery">withErrorRecovery</a> : error_recovery -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-withsourcename">withSourceName</a> : string option -&gt; config -&gt; config
  val <a href="#val-errorrecoveryof">errorRecoveryOf</a> : config -&gt; error_recovery
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
  val <a href="#val-sourcenameof">sourceNameOf</a> : config -&gt; string option
end
</pre>

### <a name="type-error_recovery"></a>`error_recovery`

```sml
datatype error_recovery =
    Lenient
  | Strict
```

Policy for invalid selectors or malformed stylesheet constructs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lenient"></a>`Lenient` |  | W3C CSS Syntax 3 error recovery (drops invalid rules). |
| <a name="con-strict"></a>`Strict` |  | Raises [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) on malformed rules or selectors. |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxInputBytes : int option,
  maxTokens : int option,
  maxRules : int option,
  maxDepth : int option,
  maxSelectors : int option
}
```

Configurable DoS and memory-safety resource bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int option` |  |
| <a name="fld-limits.maxtokens"></a>`maxTokens` | `int option` |  |
| <a name="fld-limits.maxrules"></a>`maxRules` | `int option` |  |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int option` |  |
| <a name="fld-limits.maxselectors"></a>`maxSelectors` | `int option` |  |

### <a name="type-emit_config"></a>`emit_config`

```sml
type emit_config = {
  indent : int,
  width : int,
  minify : bool,
  lineEnding : string
}
```

Formatting options for structured and streaming CSS serialization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-emit_config.indent"></a>`indent` | `int` |  |
| <a name="fld-emit_config.width"></a>`width` | `int` |  |
| <a name="fld-emit_config.minify"></a>`minify` | `bool` |  |
| <a name="fld-emit_config.lineending"></a>`lineEnding` | `string` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

Abstract CSS parser, streaming, and CST configuration.

### <a name="val-default"></a>`default`

```sml
val default : config
```

Default W3C lenient CSS configuration with safe resource bounds.

### <a name="val-strict"></a>`strict`

```sml
val strict : config
```

Strict configuration raising [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) on invalid rules or selectors.

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe default resource bounds (`maxInputBytes`, `maxTokens`, `maxRules`, `maxDepth`, `maxSelectors`).

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Unbounded resource configuration for trusted streaming inputs.

### <a name="val-defaultemit"></a>`defaultEmit`

```sml
val defaultEmit : emit_config
```

Default 2-space indented emission configuration (width 80, LF).

### <a name="val-compactemit"></a>`compactEmit`

```sml
val compactEmit : emit_config
```

Compact minified emission configuration (`minify = true`, `indent = 0`).

### <a name="val-prettyemit"></a>`prettyEmit`

```sml
val prettyEmit : emit_config
```

Indented pretty-print emission configuration (`indent = 2`, `width = 80`).

### <a name="val-witherrorrecovery"></a>`withErrorRecovery`

```sml
val withErrorRecovery : error_recovery -> config -> config
```

`withErrorRecovery r cfg` selects error recovery policy `r`.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits lim cfg` installs resource bounds `lim`.

### <a name="val-withsourcename"></a>`withSourceName`

```sml
val withSourceName : string option -> config -> config
```

`withSourceName name cfg` attaches an optional source filename or label for diagnostics.

### <a name="val-errorrecoveryof"></a>`errorRecoveryOf`

```sml
val errorRecoveryOf : config -> error_recovery
```

`errorRecoveryOf cfg` returns the error recovery policy of `cfg`.

**Example** `CssConfig.errorRecoveryOf CssConfig.default = CssConfig.Lenient`

### <a name="val-limitsof"></a>`limitsOf`

```sml
val limitsOf : config -> limits
```

`limitsOf cfg` returns the resource limits of `cfg`.

### <a name="val-sourcenameof"></a>`sourceNameOf`

```sml
val sourceNameOf : config -> string option
```

`sourceNameOf cfg` returns the optional source label of `cfg`.

---

<sub>Generated by runedoc from lib/css/css\_config\_sig.sml; do not edit.</sub>
