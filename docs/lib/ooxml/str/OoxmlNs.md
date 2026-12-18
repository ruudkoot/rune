# structure OoxmlNs

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OoxmlNs**

|  |  |
| --- | --- |
| Signature | [`OOXML_NS`](../sig/OOXML_NS.md) |
| Status | required |
| Members | 14 |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_ns.sml](../../../../lib/ooxml/ooxml_ns.sml) |

## Synopsis

```sml
structure OoxmlNs :> OOXML_NS
```

Unified ISO/IEC 29500-1 (Strict), ISO/IEC 29500-4 (Transitional), and
Office 2010-365 namespace, relationship, and ST\_Xstring registry
(docs/plans/lib/ooxml.md, M4).

## Members

What each means is on [`OOXML_NS`](../sig/OOXML_NS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`conformance`](../sig/OOXML_NS.md#type-conformance) | `Transitional` &#124; `Strict` |
| datatype | [`ns_family`](../sig/OOXML_NS.md#type-ns_family) | `NsWml` &#124; `NsSml` &#124; `NsPml` &#124; `NsDml` &#124; `NsDmlChart` &#124; `NsDmlDiagram` &#124; `NsDmlPic` &#124; `NsDmlWp` &#124; `NsDmlXdr` &#124; `NsDmlLocked` &#124; `NsMath` &#124; `NsRel` &#124; `NsPkgRel` &#124; `NsMce` &#124; `NsExtProps` &#124; `NsCustomProps` &#124; `NsVt` &#124; `NsVml` &#124; `NsOffice` &#124; `NsVmlWord` &#124; `NsVmlExcel` &#124; `NsW14` &#124; `NsW15` &#124; `NsW16Se` &#124; `NsW16Cid` &#124; `NsX14` &#124; `NsX15` &#124; `NsXr` &#124; `NsXltc` &#124; `NsXlda` &#124; `NsP14` &#124; `NsP15` &#124; `NsP159` &#124; `NsA14` &#124; `NsA16` &#124; `NsAsvg` &#124; `NsChartEx` |
| datatype | [`rel_kind`](../sig/OOXML_NS.md#type-rel_kind) | `RelOfficeDocument` &#124; `RelCoreProperties` &#124; `RelExtendedProperties` &#124; `RelCustomProperties` &#124; `RelThumbnail` &#124; `RelStyles` &#124; `RelNumbering` &#124; `RelSettings` &#124; `RelWebSettings` &#124; `RelFontTable` &#124; `RelFootnotes` &#124; `RelEndnotes` &#124; `RelComments` &#124; `RelCommentsExtended` &#124; `RelHeader` &#124; `RelFooter` &#124; `RelHyperlink` &#124; `RelImage` &#124; `RelChart` &#124; `RelChartEx` &#124; `RelTheme` &#124; `RelWorksheet` &#124; `RelChartsheet` &#124; `RelSharedStrings` &#124; `RelCalcChain` &#124; `RelTable` &#124; `RelPivotTable` &#124; `RelPivotCacheDef` &#124; `RelPivotCacheRecs` &#124; `RelDrawing` &#124; `RelVmlDrawing` &#124; `RelExternalLink` &#124; `RelThreadedComments` &#124; `RelPersons` &#124; `RelMetadata` &#124; `RelSlide` &#124; `RelSlideLayout` &#124; `RelSlideMaster` &#124; `RelNotesSlide` &#124; `RelNotesMaster` &#124; `RelHandoutMaster` &#124; `RelPresProps` &#124; `RelViewProps` &#124; `RelTableStyles` &#124; `RelCommentAuthors` &#124; `RelVbaProject` &#124; `RelCustomXml` &#124; `RelPackage` &#124; `RelOleObject` &#124; `RelAudio` &#124; `RelVideo` &#124; `RelDigitalSignatureOrigin` &#124; `RelDigitalSignature` |
| val | [`classifyNs`](../sig/OOXML_NS.md#val-classifyns) | `string -> (ns_family * conformance option) option` |
| val | [`classifyRel`](../sig/OOXML_NS.md#val-classifyrel) | `string -> (rel_kind * conformance option) option` |
| val | [`convertXmlConformance`](../sig/OOXML_NS.md#val-convertxmlconformance) | `conformance -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`decodeXstring`](../sig/OOXML_NS.md#val-decodexstring) | `string -> string` |
| val | [`detectConformance`](../sig/OOXML_NS.md#val-detectconformance) | `Opc.package -> conformance` |
| val | [`encodeXstring`](../sig/OOXML_NS.md#val-encodexstring) | `string -> string` |
| val | [`isElem`](../sig/OOXML_NS.md#val-iselem) | `ns_family * string -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> bool` |
| val | [`isFamily`](../sig/OOXML_NS.md#val-isfamily) | `ns_family -> {localName : string, prefix : string option, uri : string option} -> bool` |
| val | [`nsPrefix`](../sig/OOXML_NS.md#val-nsprefix) | `ns_family -> string` |
| val | [`nsUri`](../sig/OOXML_NS.md#val-nsuri) | `conformance * ns_family -> string` |
| val | [`relUri`](../sig/OOXML_NS.md#val-reluri) | `conformance * rel_kind -> string` |

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_ns.sml; do not edit.</sub>
