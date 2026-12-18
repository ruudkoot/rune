# structure SgmlConfig

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **SgmlConfig**

|  |  |
| --- | --- |
| Signature | [`SGML_CONFIG`](../sig/SGML_CONFIG.md) |
| Status | required |
| Members | 48 |
| Tests | not listed |
| Source | [lib/sgml/sgml\_config.sml](../../../../lib/sgml/sgml_config.sml) |

## Synopsis

```sml
structure SgmlConfig :> SGML_CONFIG
```

Abstract parser, validator, and entity-resolution configuration for lib/sgml.

## Members

What each means is on [`SGML_CONFIG`](../sig/SGML_CONFIG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`config`](../sig/SGML_CONFIG.md#type-config) | *a type of its own* |
| datatype | [`entity_kind`](../sig/SGML_CONFIG.md#type-entity_kind) | `DocumentEntity` &#124; `DtdEntity` &#124; `LpdEntity` &#124; `GeneralEntity` &#124; `ParameterEntity` &#124; `SubdocEntity` &#124; `DataEntity` |
| datatype | [`external_input`](../sig/SGML_CONFIG.md#type-external_input) | `Bytes` &#124; `Text` &#124; `Stream` |
| type | [`external_request`](../sig/SGML_CONFIG.md#type-external_request) | `{baseUri : string option, kind : entity_kind, name : string option, publicId : string option, systemId : string option}` |
| type | [`limits`](../sig/SGML_CONFIG.md#type-limits) | `{maxAttributes : int option, maxCatalogDepth : int option, maxConcurInstances : int option, maxDtdStates : int option, maxElementDepth : int option, maxEntityDepth : int option, maxEntityExpansions : int option, maxExpandedBytes : int option, maxInputBytes : int option, maxSubdocDepth : int option, maxTokenBytes : int option}` |
| datatype | [`resolver`](../sig/SGML_CONFIG.md#type-resolver) | `Deny` &#124; `Catalog` &#124; `InMemory` &#124; `Custom` |
| val | [`activeDoctypesOf`](../sig/SGML_CONFIG.md#val-activedoctypesof) | `config -> string list` |
| val | [`activeLinktypesOf`](../sig/SGML_CONFIG.md#val-activelinktypesof) | `config -> string list` |
| val | [`allowInlineDeclOf`](../sig/SGML_CONFIG.md#val-allowinlinedeclof) | `config -> bool` |
| val | [`baseUriOf`](../sig/SGML_CONFIG.md#val-baseuriof) | `config -> string option` |
| val | [`checkCapacityOf`](../sig/SGML_CONFIG.md#val-checkcapacityof) | `config -> bool` |
| val | [`checkQuantityOf`](../sig/SGML_CONFIG.md#val-checkquantityof) | `config -> bool` |
| val | [`coalesceTextOf`](../sig/SGML_CONFIG.md#val-coalescetextof) | `config -> bool` |
| val | [`declOf`](../sig/SGML_CONFIG.md#val-declof) | `config -> SgmlDecl.decl` |
| val | [`default`](../sig/SGML_CONFIG.md#val-default) | `config` |
| val | [`defaultLimits`](../sig/SGML_CONFIG.md#val-defaultlimits) | `limits` |
| val | [`docbook4`](../sig/SGML_CONFIG.md#val-docbook4) | `config` |
| val | [`encodingOf`](../sig/SGML_CONFIG.md#val-encodingof) | `config -> Encoding.scheme option` |
| val | [`html4`](../sig/SGML_CONFIG.md#val-html4) | `config` |
| val | [`includeEntitiesOf`](../sig/SGML_CONFIG.md#val-includeentitiesof) | `config -> string list` |
| val | [`iso15445`](../sig/SGML_CONFIG.md#val-iso15445) | `config` |
| val | [`limitsOf`](../sig/SGML_CONFIG.md#val-limitsof) | `config -> limits` |
| val | [`reportCommentsOf`](../sig/SGML_CONFIG.md#val-reportcommentsof) | `config -> bool` |
| val | [`reportLexicalOf`](../sig/SGML_CONFIG.md#val-reportlexicalof) | `config -> bool` |
| val | [`reportPIsOf`](../sig/SGML_CONFIG.md#val-reportpisof) | `config -> bool` |
| val | [`resolverOf`](../sig/SGML_CONFIG.md#val-resolverof) | `config -> resolver` |
| val | [`sourceNameOf`](../sig/SGML_CONFIG.md#val-sourcenameof) | `config -> string option` |
| val | [`strictIso8879`](../sig/SGML_CONFIG.md#val-strictiso8879) | `config` |
| val | [`unlimited`](../sig/SGML_CONFIG.md#val-unlimited) | `limits` |
| val | [`webSgml`](../sig/SGML_CONFIG.md#val-websgml) | `config` |
| val | [`withActiveDoctypes`](../sig/SGML_CONFIG.md#val-withactivedoctypes) | `string list -> config -> config` |
| val | [`withActiveLinktypes`](../sig/SGML_CONFIG.md#val-withactivelinktypes) | `string list -> config -> config` |
| val | [`withAllowInlineDecl`](../sig/SGML_CONFIG.md#val-withallowinlinedecl) | `bool -> config -> config` |
| val | [`withBaseUri`](../sig/SGML_CONFIG.md#val-withbaseuri) | `string option -> config -> config` |
| val | [`withCatalog`](../sig/SGML_CONFIG.md#val-withcatalog) | `SgmlCatalog.catalog -> config -> config` |
| val | [`withCheckCapacity`](../sig/SGML_CONFIG.md#val-withcheckcapacity) | `bool -> config -> config` |
| val | [`withCheckQuantity`](../sig/SGML_CONFIG.md#val-withcheckquantity) | `bool -> config -> config` |
| val | [`withCoalesceText`](../sig/SGML_CONFIG.md#val-withcoalescetext) | `bool -> config -> config` |
| val | [`withDecl`](../sig/SGML_CONFIG.md#val-withdecl) | `SgmlDecl.decl -> config -> config` |
| val | [`withEncoding`](../sig/SGML_CONFIG.md#val-withencoding) | `Encoding.scheme option -> config -> config` |
| val | [`withIncludeEntities`](../sig/SGML_CONFIG.md#val-withincludeentities) | `string list -> config -> config` |
| val | [`withLimits`](../sig/SGML_CONFIG.md#val-withlimits) | `limits -> config -> config` |
| val | [`withReportComments`](../sig/SGML_CONFIG.md#val-withreportcomments) | `bool -> config -> config` |
| val | [`withReportLexical`](../sig/SGML_CONFIG.md#val-withreportlexical) | `bool -> config -> config` |
| val | [`withReportPIs`](../sig/SGML_CONFIG.md#val-withreportpis) | `bool -> config -> config` |
| val | [`withResolver`](../sig/SGML_CONFIG.md#val-withresolver) | `resolver -> config -> config` |
| val | [`withSourceName`](../sig/SGML_CONFIG.md#val-withsourcename) | `string option -> config -> config` |
| val | [`xml10`](../sig/SGML_CONFIG.md#val-xml10) | `config` |

---

<sub>Generated by runedoc from lib/sgml/sgml\_config.sml; do not edit.</sub>
