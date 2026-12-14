# structure OdfMeta

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OdfMeta**

|  |  |
| --- | --- |
| Signature | [`ODF_META`](../sig/ODF_META.md) |
| Status | required |
| Members | 12 |
| Tests | not listed |
| Source | [lib/odf/odf\_meta.sml](../../../../lib/odf/odf_meta.sml) |

## Synopsis

```sml
structure OdfMeta :> ODF_META
```

ODF Part 3 section 4 Metadata (meta.xml) and Part 2 section 3.6 manifest.rdf
codecs (docs/plans/lib/odf.md, M2).

## Members

What each means is on [`ODF_META`](../sig/ODF_META.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`metadata`](../sig/ODF_META.md#type-metadata) | `{creationDate : DateTime.instant option, creator : string option, date : DateTime.instant option, description : string option, editingCycles : int option, editingDuration : DateTime.duration option, generator : string option, initialCreator : string option, keywords : string list, language : string option, printDate : DateTime.instant option, printedBy : string option, statistics : statistics option, subject : string option, templateHref : string option, title : string option, userDefined : user_defined list}` |
| type | [`rdf_part`](../sig/ODF_META.md#type-rdf_part) | `{about : string option, path : string, rdfType : string}` |
| type | [`statistics`](../sig/ODF_META.md#type-statistics) | `{cellCount : int option, characterCount : int option, imageCount : int option, objectCount : int option, pageCount : int option, paragraphCount : int option, tableCount : int option, wordCount : int option}` |
| type | [`user_defined`](../sig/ODF_META.md#type-user_defined) | `{name : string, value : user_value}` |
| datatype | [`user_value`](../sig/ODF_META.md#type-user_value) | `UserString` &#124; `UserFloat` &#124; `UserDate` &#124; `UserTime` &#124; `UserBool` |
| val | [`buildMetaElement`](../sig/ODF_META.md#val-buildmetaelement) | `metadata -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}` |
| val | [`emptyMeta`](../sig/ODF_META.md#val-emptymeta) | `metadata` |
| val | [`parseManifestRdf`](../sig/ODF_META.md#val-parsemanifestrdf) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> rdf_part list` |
| val | [`parseMeta`](../sig/ODF_META.md#val-parsemeta) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> metadata` |
| val | [`parseMetaElement`](../sig/ODF_META.md#val-parsemetaelement) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> metadata` |
| val | [`writeManifestRdf`](../sig/ODF_META.md#val-writemanifestrdf) | `rdf_part list -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`writeMeta`](../sig/ODF_META.md#val-writemeta) | `OdfNs.odf_version -> metadata -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |

---

<sub>Generated by runedoc from lib/odf/odf\_meta.sml; do not edit.</sub>
