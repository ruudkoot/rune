# structure XmlConfig

[XML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **XmlConfig**

|  |  |
| --- | --- |
| Signature | [`XML_CONFIG`](../sig/XML_CONFIG.md) |
| Status | required |
| Members | 45 |
| Tests | not listed |
| Source | [lib/xml/xml\_config.sml](../../../../lib/xml/xml_config.sml) |

## Synopsis

```sml
structure XmlConfig :> XML_CONFIG
```

## Members

What each means is on [`XML_CONFIG`](../sig/XML_CONFIG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`config`](../sig/XML_CONFIG.md#type-config) | *a type of its own* |
| type | [`external_id`](../sig/XML_CONFIG.md#type-external_id) | `{baseUri : string option, publicId : string option, systemId : string}` |
| datatype | [`external_input`](../sig/XML_CONFIG.md#type-external_input) | `Bytes` &#124; `Stream` |
| type | [`limits`](../sig/XML_CONFIG.md#type-limits) | `{maxAttributes : int option, maxDtdStates : int option, maxElementDepth : int option, maxEntityDepth : int option, maxEntityExpansions : int option, maxExpandedBytes : int option, maxInputBytes : int option, maxTokenBytes : int option}` |
| datatype | [`mode`](../sig/XML_CONFIG.md#type-mode) | `Strict` |
| datatype | [`resolver`](../sig/XML_CONFIG.md#type-resolver) | `Deny` &#124; `W3cCatalog` &#124; `Custom` |
| datatype | [`validation`](../sig/XML_CONFIG.md#type-validation) | `NonValidating` &#124; `Validating` |
| datatype | [`version_mode`](../sig/XML_CONFIG.md#type-version_mode) | `Auto` &#124; `Force1_0` &#124; `Force1_1` &#124; `Strict1_0_5e` |
| val | [`baseUriOf`](../sig/XML_CONFIG.md#val-baseuriof) | `config -> string option` |
| val | [`checkNamespaceUrisOf`](../sig/XML_CONFIG.md#val-checknamespaceurisof) | `config -> bool` |
| val | [`checkNormalizationOf`](../sig/XML_CONFIG.md#val-checknormalizationof) | `config -> bool` |
| val | [`coalesceTextOf`](../sig/XML_CONFIG.md#val-coalescetextof) | `config -> bool` |
| val | [`default`](../sig/XML_CONFIG.md#val-default) | `config` |
| val | [`defaultLimits`](../sig/XML_CONFIG.md#val-defaultlimits) | `limits` |
| val | [`encodingOf`](../sig/XML_CONFIG.md#val-encodingof) | `config -> Encoding.scheme option` |
| val | [`limitsOf`](../sig/XML_CONFIG.md#val-limitsof) | `config -> limits` |
| val | [`modeOf`](../sig/XML_CONFIG.md#val-modeof) | `config -> mode` |
| val | [`namespacesOf`](../sig/XML_CONFIG.md#val-namespacesof) | `config -> bool` |
| val | [`predefinedEntitiesOf`](../sig/XML_CONFIG.md#val-predefinedentitiesof) | `config -> (string * string) list` |
| val | [`reportCommentsOf`](../sig/XML_CONFIG.md#val-reportcommentsof) | `config -> bool` |
| val | [`reportDtdOf`](../sig/XML_CONFIG.md#val-reportdtdof) | `config -> bool` |
| val | [`reportPIsOf`](../sig/XML_CONFIG.md#val-reportpisof) | `config -> bool` |
| val | [`resolverOf`](../sig/XML_CONFIG.md#val-resolverof) | `config -> resolver` |
| val | [`sourceNameOf`](../sig/XML_CONFIG.md#val-sourcenameof) | `config -> string option` |
| val | [`unlimited`](../sig/XML_CONFIG.md#val-unlimited) | `limits` |
| val | [`validationOf`](../sig/XML_CONFIG.md#val-validationof) | `config -> validation` |
| val | [`versionModeOf`](../sig/XML_CONFIG.md#val-versionmodeof) | `config -> version_mode` |
| val | [`withBaseUri`](../sig/XML_CONFIG.md#val-withbaseuri) | `string option -> config -> config` |
| val | [`withCheckNamespaceUris`](../sig/XML_CONFIG.md#val-withchecknamespaceuris) | `bool -> config -> config` |
| val | [`withCheckNormalization`](../sig/XML_CONFIG.md#val-withchecknormalization) | `bool -> config -> config` |
| val | [`withCoalesceText`](../sig/XML_CONFIG.md#val-withcoalescetext) | `bool -> config -> config` |
| val | [`withEncoding`](../sig/XML_CONFIG.md#val-withencoding) | `Encoding.scheme option -> config -> config` |
| val | [`withLimits`](../sig/XML_CONFIG.md#val-withlimits) | `limits -> config -> config` |
| val | [`withMode`](../sig/XML_CONFIG.md#val-withmode) | `mode -> config -> config` |
| val | [`withNamespaces`](../sig/XML_CONFIG.md#val-withnamespaces) | `bool -> config -> config` |
| val | [`withPredefinedEntities`](../sig/XML_CONFIG.md#val-withpredefinedentities) | `(string * string) list -> config -> config` |
| val | [`withReportComments`](../sig/XML_CONFIG.md#val-withreportcomments) | `bool -> config -> config` |
| val | [`withReportDtd`](../sig/XML_CONFIG.md#val-withreportdtd) | `bool -> config -> config` |
| val | [`withReportPIs`](../sig/XML_CONFIG.md#val-withreportpis) | `bool -> config -> config` |
| val | [`withResolver`](../sig/XML_CONFIG.md#val-withresolver) | `resolver -> config -> config` |
| val | [`withSourceName`](../sig/XML_CONFIG.md#val-withsourcename) | `string option -> config -> config` |
| val | [`withValidation`](../sig/XML_CONFIG.md#val-withvalidation) | `validation -> config -> config` |
| val | [`withVersionMode`](../sig/XML_CONFIG.md#val-withversionmode) | `version_mode -> config -> config` |
| val | [`withXmlId`](../sig/XML_CONFIG.md#val-withxmlid) | `bool -> config -> config` |
| val | [`xmlIdOf`](../sig/XML_CONFIG.md#val-xmlidof) | `config -> bool` |

---

<sub>Generated by runedoc from lib/xml/xml\_config.sml; do not edit.</sub>
