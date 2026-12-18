# signature HTML_CONFIG

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/html/html\_config\_sig.sml](../../../../lib/html/html_config_sig.sml) |

## Synopsis

```sml
signature HTML_CONFIG
structure HtmlConfig :> HTML_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HtmlConfig`](../str/HtmlConfig.md) |  | [lib/html/html\_config.sml](../../../../lib/html/html_config.sml) |

Abstract parser and processor configuration with DoS resource limits and
WHATWG parameter controls.

## Interface

<pre>
signature HTML_CONFIG =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxelementdepth">maxElementDepth</a> : int option,
    <a href="#fld-limits.maxtokenbytes">maxTokenBytes</a> : int option,
    <a href="#fld-limits.maxattributes">maxAttributes</a> : int option,
    <a href="#fld-limits.maxnodes">maxNodes</a> : int option,
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int option,
    <a href="#fld-limits.maxerrors">maxErrors</a> : int option
  }
  type <a href="#type-config">config</a>
  val <a href="#val-default">default</a> : config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-withscripting">withScripting</a> : bool -&gt; config -&gt; config
  val <a href="#val-withstricterrors">withStrictErrors</a> : bool -&gt; config -&gt; config
  val <a href="#val-withcollecterrors">withCollectErrors</a> : bool -&gt; config -&gt; config
  val <a href="#val-withencoding">withEncoding</a> : WhatwgEncoding.encoding option -&gt; config -&gt; config
  val <a href="#val-withfallbackencoding">withFallbackEncoding</a> : WhatwgEncoding.encoding -&gt; config -&gt; config
  val <a href="#val-withallowmetaencodingchange">withAllowMetaEncodingChange</a> : bool -&gt; config -&gt; config
  val <a href="#val-withpreservecomments">withPreserveComments</a> : bool -&gt; config -&gt; config
  val <a href="#val-withbaseuri">withBaseUri</a> : string option -&gt; config -&gt; config
  val <a href="#val-withsourcename">withSourceName</a> : string option -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-scriptingof">scriptingOf</a> : config -&gt; bool
  val <a href="#val-stricterrorsof">strictErrorsOf</a> : config -&gt; bool
  val <a href="#val-collecterrorsof">collectErrorsOf</a> : config -&gt; bool
  val <a href="#val-encodingof">encodingOf</a> : config -&gt; WhatwgEncoding.encoding option
  val <a href="#val-fallbackencodingof">fallbackEncodingOf</a> : config -&gt; WhatwgEncoding.encoding
  val <a href="#val-allowmetaencodingchangeof">allowMetaEncodingChangeOf</a> : config -&gt; bool
  val <a href="#val-preservecommentsof">preserveCommentsOf</a> : config -&gt; bool
  val <a href="#val-baseuriof">baseUriOf</a> : config -&gt; string option
  val <a href="#val-sourcenameof">sourceNameOf</a> : config -&gt; string option
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
end
</pre>

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxElementDepth : int option,
  maxTokenBytes : int option,
  maxAttributes : int option,
  maxNodes : int option,
  maxInputBytes : int option,
  maxErrors : int option
}
```

Configurable resource limits protecting against algorithmic complexity
and unbounded memory consumption. `NONE` indicates no limit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxelementdepth"></a>`maxElementDepth` | `int option` |  |
| <a name="fld-limits.maxtokenbytes"></a>`maxTokenBytes` | `int option` |  |
| <a name="fld-limits.maxattributes"></a>`maxAttributes` | `int option` |  |
| <a name="fld-limits.maxnodes"></a>`maxNodes` | `int option` |  |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int option` |  |
| <a name="fld-limits.maxerrors"></a>`maxErrors` | `int option` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

An immutable HTML processor configuration.

### <a name="val-default"></a>`default`

```sml
val default : config
```

Default parser configuration adhering to WHATWG browser defaults.

Includes scripting enabled, non-strict error recovery, error collection,
meta encoding changes allowed, UTF-8 fallback, and standard DoS limits.

**Example** `HtmlConfig.scriptingOf HtmlConfig.default = true andalso HtmlConfig.strictErrorsOf HtmlConfig.default = false`

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default DoS resource bounds: maxElementDepth 512, maxTokenBytes 16 MiB,
maxAttributes 1000, maxNodes 1,000,000, maxErrors 1000.

**Example** `case #maxElementDepth HtmlConfig.defaultLimits of SOME n => n = 512 | NONE => false`

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Resource limits with every cap disabled (`NONE`), for trusted inputs.

**Example** `case #maxElementDepth HtmlConfig.unlimited of NONE => true | SOME _ => false`

### <a name="val-withscripting"></a>`withScripting`

```sml
val withScripting : bool -> config -> config
```

`withScripting b cfg` sets whether scripting is enabled (affecting `<noscript>` handling).

**Example** `HtmlConfig.scriptingOf (HtmlConfig.withScripting false HtmlConfig.default) = false`

### <a name="val-withstricterrors"></a>`withStrictErrors`

```sml
val withStrictErrors : bool -> config -> config
```

`withStrictErrors b cfg` enables or disables raising [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) on parse errors.

**Example** `HtmlConfig.strictErrorsOf (HtmlConfig.withStrictErrors true HtmlConfig.default) = true`

### <a name="val-withcollecterrors"></a>`withCollectErrors`

```sml
val withCollectErrors : bool -> config -> config
```

`withCollectErrors b cfg` enables or disables collecting non-fatal parse errors in memory.

**Example** `HtmlConfig.collectErrorsOf (HtmlConfig.withCollectErrors false HtmlConfig.default) = false`

### <a name="val-withencoding"></a>`withEncoding`

```sml
val withEncoding : WhatwgEncoding.encoding option -> config -> config
```

`withEncoding encOpt cfg` specifies an explicit transport character encoding override.

**Example** `case HtmlConfig.encodingOf (HtmlConfig.withEncoding (SOME WhatwgEncoding.Utf8) HtmlConfig.default) of SOME WhatwgEncoding.Utf8 => true | _ => false`

### <a name="val-withfallbackencoding"></a>`withFallbackEncoding`

```sml
val withFallbackEncoding : WhatwgEncoding.encoding -> config -> config
```

`withFallbackEncoding enc cfg` specifies the fallback encoding when sniffing is inconclusive.

**Example** `HtmlConfig.fallbackEncodingOf (HtmlConfig.withFallbackEncoding WhatwgEncoding.Windows1252 HtmlConfig.default) = WhatwgEncoding.Windows1252`

### <a name="val-withallowmetaencodingchange"></a>`withAllowMetaEncodingChange`

```sml
val withAllowMetaEncodingChange : bool -> config -> config
```

`withAllowMetaEncodingChange allow cfg` enables late `<meta>` encoding changes.

Follows WHATWG section 13.2.3.4 (default: true). When [`Html.parseBytes`](../sig/HTML.md#val-parsebytes) and the
other byte entry points sniffed the encoding with tentative confidence
(no BOM, no [`withEncoding`](#val-withencoding)), a `<meta charset>` or `<meta http-equiv>`
that the 1,024-byte prescan did not reach and that names another
encoding restarts the parse from the first byte in that encoding, which
is then certain. UTF-16 labels mean UTF-8 and `x-user-defined` means
windows-1252. The standard allows switching in place when the bytes so
far decode the same; the parser always restarts, which gives the same
document. String input is decoded as UTF-8 and never restarts, and
neither does [`HtmlStream`](../str/HtmlStream.md). With `false` the sniffed encoding is kept.

**Example** `HtmlConfig.allowMetaEncodingChangeOf (HtmlConfig.withAllowMetaEncodingChange false HtmlConfig.default) = false`

### <a name="val-withpreservecomments"></a>`withPreserveComments`

```sml
val withPreserveComments : bool -> config -> config
```

`withPreserveComments b cfg` sets whether comments are retained in the DOM.

**Example** `HtmlConfig.preserveCommentsOf (HtmlConfig.withPreserveComments false HtmlConfig.default) = false`

### <a name="val-withbaseuri"></a>`withBaseUri`

```sml
val withBaseUri : string option -> config -> config
```

`withBaseUri uriOpt cfg` sets the document base URI for relative link resolution.

**Example** `case HtmlConfig.baseUriOf (HtmlConfig.withBaseUri (SOME "https://example.com/") HtmlConfig.default) of SOME "https://example.com/" => true | _ => false`

### <a name="val-withsourcename"></a>`withSourceName`

```sml
val withSourceName : string option -> config -> config
```

`withSourceName srcOpt cfg` sets the source file or document label for error reporting.

**Example** `case HtmlConfig.sourceNameOf (HtmlConfig.withSourceName (SOME "index.html") HtmlConfig.default) of SOME "index.html" => true | _ => false`

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits lims cfg` updates the resource bounds of `cfg`.

**Example** `case #maxAttributes (HtmlConfig.limitsOf (HtmlConfig.withLimits HtmlConfig.unlimited HtmlConfig.default)) of NONE => true | SOME _ => false`

### <a name="val-scriptingof"></a>`scriptingOf`

```sml
val scriptingOf : config -> bool
```

`scriptingOf cfg` is whether scripting is enabled in `cfg`.

### <a name="val-stricterrorsof"></a>`strictErrorsOf`

```sml
val strictErrorsOf : config -> bool
```

`strictErrorsOf cfg` is whether parse errors raise [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror).

### <a name="val-collecterrorsof"></a>`collectErrorsOf`

```sml
val collectErrorsOf : config -> bool
```

`collectErrorsOf cfg` is whether parse errors are accumulated.

### <a name="val-encodingof"></a>`encodingOf`

```sml
val encodingOf : config -> WhatwgEncoding.encoding option
```

`encodingOf cfg` is the explicit transport encoding of `cfg`.

### <a name="val-fallbackencodingof"></a>`fallbackEncodingOf`

```sml
val fallbackEncodingOf : config -> WhatwgEncoding.encoding
```

`fallbackEncodingOf cfg` is the fallback encoding of `cfg`.

### <a name="val-allowmetaencodingchangeof"></a>`allowMetaEncodingChangeOf`

```sml
val allowMetaEncodingChangeOf : config -> bool
```

`allowMetaEncodingChangeOf cfg` is whether late `<meta>` encoding changes are permitted.

### <a name="val-preservecommentsof"></a>`preserveCommentsOf`

```sml
val preserveCommentsOf : config -> bool
```

`preserveCommentsOf cfg` is whether comments are retained in `cfg`.

### <a name="val-baseuriof"></a>`baseUriOf`

```sml
val baseUriOf : config -> string option
```

`baseUriOf cfg` is the document base URI in `cfg`.

### <a name="val-sourcenameof"></a>`sourceNameOf`

```sml
val sourceNameOf : config -> string option
```

`sourceNameOf cfg` is the source name in `cfg`.

### <a name="val-limitsof"></a>`limitsOf`

```sml
val limitsOf : config -> limits
```

`limitsOf cfg` is the resource limits record in `cfg`.

---

<sub>Generated by runedoc from lib/html/html\_config\_sig.sml; do not edit.</sub>
