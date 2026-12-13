# structure OpcProps

[Open Packaging Conventions](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OpcProps**

|  |  |
| --- | --- |
| Signature | [`OPC_PROPS`](../sig/OPC_PROPS.md) |
| Status | required |
| Members | 13 |
| Tests | not listed |
| Source | [lib/opc/opc\_props.sml](../../../../lib/opc/opc_props.sml) |

## Synopsis

```sml
structure OpcProps :> OPC_PROPS
```

ISO/IEC 29500-2 section 11 Core, Extended/App, and Custom Properties
(docs/plans/lib/ooxml.md, M2).

## Members

What each means is on [`OPC_PROPS`](../sig/OPC_PROPS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`app_properties`](../sig/OPC_PROPS.md#type-app_properties) | `{appVersion : string option, application : string option, characters : int option, charactersWithSpaces : int option, company : string option, docSecurity : int option, extraElements : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} list, hiddenSlides : int option, lines : int option, manager : string option, notes : int option, pages : int option, paragraphs : int option, slides : int option, template : string option, totalTime : int option, words : int option}` |
| type | [`core_properties`](../sig/OPC_PROPS.md#type-core_properties) | `{category : string option, contentStatus : string option, created : DateTime.instant option, creator : string option, description : string option, identifier : string option, keywords : string option, language : string option, lastModifiedBy : string option, lastPrinted : DateTime.instant option, modified : DateTime.instant option, revision : string option, subject : string option, title : string option, version : string option}` |
| type | [`custom_property`](../sig/OPC_PROPS.md#type-custom_property) | `{fmtid : string, name : string, pid : int, value : variant}` |
| datatype | [`variant`](../sig/OPC_PROPS.md#type-variant) | `VtEmpty` &#124; `VtNull` &#124; `VtLpwstr` &#124; `VtBstr` &#124; `VtBool` &#124; `VtI1` &#124; `VtI2` &#124; `VtI4` &#124; `VtI8` &#124; `VtUi1` &#124; `VtUi2` &#124; `VtUi4` &#124; `VtUi8` &#124; `VtR4` &#124; `VtR8` &#124; `VtDecimal` &#124; `VtFiletime` &#124; `VtBlob` &#124; `VtClsid` &#124; `VtVector` &#124; `VtOther` |
| val | [`defaultCustomFmtid`](../sig/OPC_PROPS.md#val-defaultcustomfmtid) | `string` |
| val | [`emptyApp`](../sig/OPC_PROPS.md#val-emptyapp) | `app_properties` |
| val | [`emptyCore`](../sig/OPC_PROPS.md#val-emptycore) | `core_properties` |
| val | [`parseApp`](../sig/OPC_PROPS.md#val-parseapp) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> app_properties` |
| val | [`parseCore`](../sig/OPC_PROPS.md#val-parsecore) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> core_properties` |
| val | [`parseCustom`](../sig/OPC_PROPS.md#val-parsecustom) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> custom_property list` |
| val | [`writeApp`](../sig/OPC_PROPS.md#val-writeapp) | `app_properties -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`writeCore`](../sig/OPC_PROPS.md#val-writecore) | `core_properties -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`writeCustom`](../sig/OPC_PROPS.md#val-writecustom) | `custom_property list -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |

---

<sub>Generated by runedoc from lib/opc/opc\_props.sml; do not edit.</sub>
