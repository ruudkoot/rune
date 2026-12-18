# signature XML_CONFIG

[XML](../README.md) &rsaquo; XML and Web &rsaquo; **XML_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 45 of 45 entries documented |
| Tests | not listed |
| Source | [lib/xml/xml\_config\_sig.sml](../../../../lib/xml/xml_config_sig.sml) |

## Synopsis

```sml
signature XML_CONFIG
structure XmlConfig :> XML_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XmlConfig`](../str/XmlConfig.md) |  | [lib/xml/xml\_config.sml](../../../../lib/xml/xml_config.sml) |

Parser and validator configuration for `lib/xml`.

[`config`](#type-config) is abstract with composable `with*` modifiers so future parsing
modes (such as lenient error recovery) can extend options without breaking
existing callers. By default, parsing is strict, auto-detects XML 1.0 5e
vs XML 1.1 2e (rejecting `1.2+` per XML 1.1 section 2.8), enables
Namespaces, disables implicit external entity I/O ([`Deny`](#con-deny)), and applies
resource limits guarding against Billion Laughs and unbounded nesting.

## Contents

[Configuration accessors](#configuration-accessors)

## Interface

<pre>
signature XML_CONFIG =
sig
  datatype <a href="#type-mode">mode</a> = <a href="#con-strict">Strict</a>
  datatype <a href="#type-version_mode">version_mode</a> =
      <a href="#con-auto">Auto</a>
    | <a href="#con-force1_0">Force1_0</a>
    | <a href="#con-force1_1">Force1_1</a>
    | <a href="#con-strict1_0_5e">Strict1_0_5e</a>
  datatype <a href="#type-validation">validation</a> =
      <a href="#con-nonvalidating">NonValidating</a>
    | <a href="#con-validating">Validating</a>
  type <a href="#type-external_id">external_id</a> = {
    <a href="#fld-external_id.publicid">publicId</a> : string option,
    <a href="#fld-external_id.systemid">systemId</a> : string,
    <a href="#fld-external_id.baseuri">baseUri</a> : string option
  }
  datatype <a href="#type-external_input">external_input</a> =
      <a href="#con-bytes">Bytes</a> of {
        <a href="#fld-bytes.bytes">bytes</a> : Word8Vector.vector,
        <a href="#fld-bytes.encoding">encoding</a> : Encoding.scheme option,
        <a href="#fld-bytes.systemid">systemId</a> : string option
      }
    | <a href="#con-stream">Stream</a> of {
        <a href="#fld-stream.stream">stream</a> : BinIO.instream,
        <a href="#fld-stream.close">close</a> : bool,
        <a href="#fld-stream.encoding">encoding</a> : Encoding.scheme option,
        <a href="#fld-stream.systemid">systemId</a> : string option
      }
  datatype <a href="#type-resolver">resolver</a> =
      <a href="#con-deny">Deny</a>
    | <a href="#con-w3ccatalog">W3cCatalog</a>
    | <a href="#con-custom">Custom</a> of external_id -&gt; external_input option
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int option,
    <a href="#fld-limits.maxelementdepth">maxElementDepth</a> : int option,
    <a href="#fld-limits.maxentitydepth">maxEntityDepth</a> : int option,
    <a href="#fld-limits.maxentityexpansions">maxEntityExpansions</a> : int option,
    <a href="#fld-limits.maxexpandedbytes">maxExpandedBytes</a> : int option,
    <a href="#fld-limits.maxattributes">maxAttributes</a> : int option,
    <a href="#fld-limits.maxtokenbytes">maxTokenBytes</a> : int option,
    <a href="#fld-limits.maxdtdstates">maxDtdStates</a> : int option
  }
  type <a href="#type-config">config</a>
  val <a href="#val-default">default</a> : config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-withmode">withMode</a> : mode -&gt; config -&gt; config
  val <a href="#val-withversionmode">withVersionMode</a> : version_mode -&gt; config -&gt; config
  val <a href="#val-withvalidation">withValidation</a> : validation -&gt; config -&gt; config
  val <a href="#val-withnamespaces">withNamespaces</a> : bool -&gt; config -&gt; config
  val <a href="#val-withchecknamespaceuris">withCheckNamespaceUris</a> : bool -&gt; config -&gt; config
  val <a href="#val-withxmlid">withXmlId</a> : bool -&gt; config -&gt; config
  val <a href="#val-withchecknormalization">withCheckNormalization</a> : bool -&gt; config -&gt; config
  val <a href="#val-withcoalescetext">withCoalesceText</a> : bool -&gt; config -&gt; config
  val <a href="#val-withreportcomments">withReportComments</a> : bool -&gt; config -&gt; config
  val <a href="#val-withreportpis">withReportPIs</a> : bool -&gt; config -&gt; config
  val <a href="#val-withreportdtd">withReportDtd</a> : bool -&gt; config -&gt; config
  val <a href="#val-withbaseuri">withBaseUri</a> : string option -&gt; config -&gt; config
  val <a href="#val-withsourcename">withSourceName</a> : string option -&gt; config -&gt; config
  val <a href="#val-withencoding">withEncoding</a> : Encoding.scheme option -&gt; config -&gt; config
  val <a href="#val-withresolver">withResolver</a> : resolver -&gt; config -&gt; config
  val <a href="#val-withpredefinedentities">withPredefinedEntities</a> : (string * string) list -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-modeof">modeOf</a> : config -&gt; mode
  val <a href="#val-versionmodeof">versionModeOf</a> : config -&gt; version_mode
  val <a href="#val-validationof">validationOf</a> : config -&gt; validation
  val <a href="#val-namespacesof">namespacesOf</a> : config -&gt; bool
  val <a href="#val-checknamespaceurisof">checkNamespaceUrisOf</a> : config -&gt; bool
  val <a href="#val-xmlidof">xmlIdOf</a> : config -&gt; bool
  val <a href="#val-checknormalizationof">checkNormalizationOf</a> : config -&gt; bool
  val <a href="#val-coalescetextof">coalesceTextOf</a> : config -&gt; bool
  val <a href="#val-reportcommentsof">reportCommentsOf</a> : config -&gt; bool
  val <a href="#val-reportpisof">reportPIsOf</a> : config -&gt; bool
  val <a href="#val-reportdtdof">reportDtdOf</a> : config -&gt; bool
  val <a href="#val-baseuriof">baseUriOf</a> : config -&gt; string option
  val <a href="#val-sourcenameof">sourceNameOf</a> : config -&gt; string option
  val <a href="#val-encodingof">encodingOf</a> : config -&gt; Encoding.scheme option
  val <a href="#val-resolverof">resolverOf</a> : config -&gt; resolver
  val <a href="#val-predefinedentitiesof">predefinedEntitiesOf</a> : config -&gt; (string * string) list
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
end
</pre>

### <a name="type-mode"></a>`mode`

```sml
datatype mode = Strict
```

Parsing strictness mode; reserved for future lenient recovery.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  |  |

### <a name="type-version_mode"></a>`version_mode`

```sml
datatype version_mode =
    Auto
  | Force1_0
  | Force1_1
  | Strict1_0_5e
```

How the XML declaration version number is dispatched.

[`Auto`](#con-auto) handles `1.0` (or omitted XMLDecl) as XML 1.0 5e, `1.1` as XML
1\.1 2e and rejects `1.2+` per XML 1.1 section 2.8; [`Strict1_0_5e`](#con-strict1_0_5e)
implements pure XML 1.0 Fifth Edition `1.x` fallback; [`Force1_0`](#con-force1_0) and
[`Force1_1`](#con-force1_1) require a single version.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-auto"></a>`Auto` |  |  |
| <a name="con-force1_0"></a>`Force1_0` |  |  |
| <a name="con-force1_1"></a>`Force1_1` |  |  |
| <a name="con-strict1_0_5e"></a>`Strict1_0_5e` |  |  |

### <a name="type-validation"></a>`validation`

```sml
datatype validation =
    NonValidating
  | Validating
```

Whether DTD Validity Constraints are enforced. Even [`NonValidating`](#con-nonvalidating)
processes internal DTD subsets per XML section 5.1.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nonvalidating"></a>`NonValidating` |  |  |
| <a name="con-validating"></a>`Validating` |  |  |

### <a name="type-external_id"></a>`external_id`

```sml
type external_id = {
  publicId : string option,
  systemId : string,
  baseUri : string option
}
```

Identifies an external entity or external DTD subset requested by a
document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-external_id.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-external_id.systemid"></a>`systemId` | `string` |  |
| <a name="fld-external_id.baseuri"></a>`baseUri` | `string option` |  |

### <a name="type-external_input"></a>`external_input`

```sml
datatype external_input =
    Bytes of {
      bytes : Word8Vector.vector,
      encoding : Encoding.scheme option,
      systemId : string option
    }
  | Stream of {
      stream : BinIO.instream,
      close : bool,
      encoding : Encoding.scheme option,
      systemId : string option
    }
```

Input supplied by an external entity resolver.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bytes"></a>`Bytes` | `{ bytes : Word8Vector.vector, encoding : Encoding.scheme option, systemId : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bytes.encoding"></a>`encoding` | `Encoding.scheme option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bytes.systemid"></a>`systemId` | `string option` |  |
| <a name="con-stream"></a>`Stream` | `{ stream : BinIO.instream, close : bool, encoding : Encoding.scheme option, systemId : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.stream"></a>`stream` | `BinIO.instream` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.close"></a>`close` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.encoding"></a>`encoding` | `Encoding.scheme option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.systemid"></a>`systemId` | `string option` |  |

### <a name="type-resolver"></a>`resolver`

```sml
datatype resolver =
    Deny
  | W3cCatalog
  | Custom of external_id -> external_input option
```

Policy for resolving external entities and external DTD subsets.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-deny"></a>`Deny` |  |  |
| <a name="con-w3ccatalog"></a>`W3cCatalog` |  |  |
| <a name="con-custom"></a>`Custom` | `external_id -> external_input option` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxInputBytes : int option,
  maxElementDepth : int option,
  maxEntityDepth : int option,
  maxEntityExpansions : int option,
  maxExpandedBytes : int option,
  maxAttributes : int option,
  maxTokenBytes : int option,
  maxDtdStates : int option
}
```

Configurable resource limits preventing Billion Laughs and unbounded
memory growth. `NONE` disables the corresponding limit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int option` |  |
| <a name="fld-limits.maxelementdepth"></a>`maxElementDepth` | `int option` |  |
| <a name="fld-limits.maxentitydepth"></a>`maxEntityDepth` | `int option` |  |
| <a name="fld-limits.maxentityexpansions"></a>`maxEntityExpansions` | `int option` |  |
| <a name="fld-limits.maxexpandedbytes"></a>`maxExpandedBytes` | `int option` |  |
| <a name="fld-limits.maxattributes"></a>`maxAttributes` | `int option` |  |
| <a name="fld-limits.maxtokenbytes"></a>`maxTokenBytes` | `int option` |  |
| <a name="fld-limits.maxdtdstates"></a>`maxDtdStates` | `int option` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

An immutable parser configuration.

### <a name="val-default"></a>`default`

```sml
val default : config
```

The default strict, non-validating, XXE-safe configuration.

**Example** `modeOf default = Strict andalso versionModeOf default = Auto andalso namespacesOf default`

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource bounds applied by [`default`](#val-default).

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Resource limits with every cap disabled (`NONE`), for trusted inputs.

### <a name="val-withmode"></a>`withMode`

```sml
val withMode : mode -> config -> config
```

`withMode m cfg` sets the parsing mode to `m`.

### <a name="val-withversionmode"></a>`withVersionMode`

```sml
val withVersionMode : version_mode -> config -> config
```

`withVersionMode vm cfg` sets the XML version dispatch mode to `vm`.

### <a name="val-withvalidation"></a>`withValidation`

```sml
val withValidation : validation -> config -> config
```

`withValidation v cfg` enables or disables DTD validation.

### <a name="val-withnamespaces"></a>`withNamespaces`

```sml
val withNamespaces : bool -> config -> config
```

`withNamespaces b cfg` enables or disables Namespaces in XML 1.0 / 1.1.

### <a name="val-withchecknamespaceuris"></a>`withCheckNamespaceUris`

```sml
val withCheckNamespaceUris : bool -> config -> config
```

`withCheckNamespaceUris b cfg` enables or disables strict RFC 3986 / 3987
URI/IRI syntax validation on `xmlns` values.

Defaults to `false` per W3C Namespaces section 7.

### <a name="val-withxmlid"></a>`withXmlId`

```sml
val withXmlId : bool -> config -> config
```

`withXmlId b cfg` enables or disables `xml:id` 1\.0 processing (default `true`).

### <a name="val-withchecknormalization"></a>`withCheckNormalization`

```sml
val withCheckNormalization : bool -> config -> config
```

`withCheckNormalization b cfg` enables or disables XML 1.1 section 2.13
Unicode full-normalization checking (default `false`).

### <a name="val-withcoalescetext"></a>`withCoalesceText`

```sml
val withCoalesceText : bool -> config -> config
```

`withCoalesceText b cfg` controls whether [`XmlStream`](../str/XmlStream.md) coalesces adjacent
character runs into one `Characters` event.

Defaults to `false` for bounded streaming; [`Xml.parse`](../sig/XML.md#val-parse) always coalesces
text in the document tree.

### <a name="val-withreportcomments"></a>`withReportComments`

```sml
val withReportComments : bool -> config -> config
```

`withReportComments b cfg` controls whether comments are emitted (default `true`).

### <a name="val-withreportpis"></a>`withReportPIs`

```sml
val withReportPIs : bool -> config -> config
```

`withReportPIs b cfg` controls whether processing instructions are emitted (default `true`).

### <a name="val-withreportdtd"></a>`withReportDtd`

```sml
val withReportDtd : bool -> config -> config
```

`withReportDtd b cfg` controls whether `Doctype` events are emitted (default `true`).

### <a name="val-withbaseuri"></a>`withBaseUri`

```sml
val withBaseUri : string option -> config -> config
```

`withBaseUri u cfg` sets the document's initial base URI.

### <a name="val-withsourcename"></a>`withSourceName`

```sml
val withSourceName : string option -> config -> config
```

`withSourceName s cfg` sets the diagnostic file or stream label.

### <a name="val-withencoding"></a>`withEncoding`

```sml
val withEncoding : Encoding.scheme option -> config -> config
```

`withEncoding e cfg` overrides byte-stream encoding autodetection with an
explicit transport encoding (RFC 7303).

### <a name="val-withresolver"></a>`withResolver`

```sml
val withResolver : resolver -> config -> config
```

`withResolver r cfg` sets the external entity resolution policy.

### <a name="val-withpredefinedentities"></a>`withPredefinedEntities`

```sml
val withPredefinedEntities : (string * string) list -> config -> config
```

`withPredefinedEntities es cfg` adds opt-in general entity definitions
beyond the five standard XML entities (default `[]`).

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits l cfg` sets the resource bounds `l`.

## Configuration accessors

### <a name="val-modeof"></a>`modeOf`

```sml
val modeOf : config -> mode
```

`modeOf cfg` is the parsing mode of `cfg`.

### <a name="val-versionmodeof"></a>`versionModeOf`

```sml
val versionModeOf : config -> version_mode
```

`versionModeOf cfg` is the XML version mode of `cfg`.

### <a name="val-validationof"></a>`validationOf`

```sml
val validationOf : config -> validation
```

`validationOf cfg` is the DTD validation mode of `cfg`.

### <a name="val-namespacesof"></a>`namespacesOf`

```sml
val namespacesOf : config -> bool
```

`namespacesOf cfg` is whether namespace processing is enabled.

### <a name="val-checknamespaceurisof"></a>`checkNamespaceUrisOf`

```sml
val checkNamespaceUrisOf : config -> bool
```

`checkNamespaceUrisOf cfg` is whether namespace URI/IRI syntax checking is enabled.

### <a name="val-xmlidof"></a>`xmlIdOf`

```sml
val xmlIdOf : config -> bool
```

`xmlIdOf cfg` is whether `xml:id` processing is enabled.

### <a name="val-checknormalizationof"></a>`checkNormalizationOf`

```sml
val checkNormalizationOf : config -> bool
```

`checkNormalizationOf cfg` is whether XML 1.1 normalization checking is enabled.

### <a name="val-coalescetextof"></a>`coalesceTextOf`

```sml
val coalesceTextOf : config -> bool
```

`coalesceTextOf cfg` is whether [`XmlStream`](../str/XmlStream.md) coalesces text events.

### <a name="val-reportcommentsof"></a>`reportCommentsOf`

```sml
val reportCommentsOf : config -> bool
```

`reportCommentsOf cfg` is whether comment events are reported.

### <a name="val-reportpisof"></a>`reportPIsOf`

```sml
val reportPIsOf : config -> bool
```

`reportPIsOf cfg` is whether processing instruction events are reported.

### <a name="val-reportdtdof"></a>`reportDtdOf`

```sml
val reportDtdOf : config -> bool
```

`reportDtdOf cfg` is whether `Doctype` events are reported.

### <a name="val-baseuriof"></a>`baseUriOf`

```sml
val baseUriOf : config -> string option
```

`baseUriOf cfg` is the configured initial base URI.

### <a name="val-sourcenameof"></a>`sourceNameOf`

```sml
val sourceNameOf : config -> string option
```

`sourceNameOf cfg` is the diagnostic source name.

### <a name="val-encodingof"></a>`encodingOf`

```sml
val encodingOf : config -> Encoding.scheme option
```

`encodingOf cfg` is the explicit transport encoding override, if any.

### <a name="val-resolverof"></a>`resolverOf`

```sml
val resolverOf : config -> resolver
```

`resolverOf cfg` is the external entity resolution policy.

### <a name="val-predefinedentitiesof"></a>`predefinedEntitiesOf`

```sml
val predefinedEntitiesOf : config -> (string * string) list
```

`predefinedEntitiesOf cfg` is the opt-in extra predefined entities list.

### <a name="val-limitsof"></a>`limitsOf`

```sml
val limitsOf : config -> limits
```

`limitsOf cfg` is the resource limit record of `cfg`.

---

<sub>Generated by runedoc from lib/xml/xml\_config\_sig.sml; do not edit.</sub>
