# structure Xsd

[XML Schema](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **Xsd**

|  |  |
| --- | --- |
| Signature | [`XSD`](../sig/XSD.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/xsd/xsd.sml](../../../../lib/xsd/xsd.sml) |

## Synopsis

```sml
structure Xsd :> XSD
```

## Members

What each means is on [`XSD`](../sig/XSD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`config`](../sig/XSD.md#type-config) | *a type of its own* |
| datatype | [`result`](../sig/XSD.md#type-result) | `Ok` &#124; `Err` |
| type | [`schema`](../sig/XSD.md#type-schema) | *a type of its own* |
| type | [`validation_error`](../sig/XSD.md#type-validation_error) | `{code : string, message : string, path : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} option}` |
| datatype | [`validation_mode`](../sig/XSD.md#type-validation_mode) | `Strict` &#124; `Lax` |
| type | [`validation_result`](../sig/XSD.md#type-validation_result) | `{errors : validation_error list, psvi : Xdm.node, valid : bool, validity : validity}` |
| datatype | [`validity`](../sig/XSD.md#type-validity) | `Valid` &#124; `Invalid` &#124; `NotKnown` |
| exception | [`SchemaError`](../sig/XSD.md#exn-schemaerror) | `of {code : string, message : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} option}` |
| val | [`compileDocument`](../sig/XSD.md#val-compiledocument) | `config -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> schema` |
| val | [`compileDocuments`](../sig/XSD.md#val-compiledocuments) | `config -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} list -> schema` |
| val | [`defaultConfig`](../sig/XSD.md#val-defaultconfig) | `config` |
| val | [`hasGlobalAttribute`](../sig/XSD.md#val-hasglobalattribute) | `schema * {localName : string, prefix : string option, uri : string option} -> bool` |
| val | [`hasGlobalElement`](../sig/XSD.md#val-hasglobalelement) | `schema * {localName : string, prefix : string option, uri : string option} -> bool` |
| val | [`hasType`](../sig/XSD.md#val-hastype) | `schema * {localName : string, prefix : string option, uri : string option} -> bool` |
| val | [`isSubtype`](../sig/XSD.md#val-issubtype) | `schema * {localName : string, prefix : string option, uri : string option} * {localName : string, prefix : string option, uri : string option} -> bool` |
| val | [`substitutionGroupMembers`](../sig/XSD.md#val-substitutiongroupmembers) | `schema * {localName : string, prefix : string option, uri : string option} -> {localName : string, prefix : string option, uri : string option} list` |
| val | [`validateDocument`](../sig/XSD.md#val-validatedocument) | `schema -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> validation_result` |
| val | [`validateElementAsType`](../sig/XSD.md#val-validateelementastype) | `schema * {localName : string, prefix : string option, uri : string option} * Xdm.node -> validation_result` |
| val | [`validateNode`](../sig/XSD.md#val-validatenode) | `schema -> Xdm.node -> validation_result` |
| val | [`validateNodeWithMode`](../sig/XSD.md#val-validatenodewithmode) | `schema * validation_mode * Xdm.node -> validation_result` |
| val | [`validateSimpleType`](../sig/XSD.md#val-validatesimpletype) | `schema * {localName : string, prefix : string option, uri : string option} * string -> ({builtin : XdmAtomic.builtin_type, typeName : {localName : string, prefix : string option, uri : string option} option, value : XdmAtomic.primitive_val} list, validation_error list) result` |
| val | [`validateStream`](../sig/XSD.md#val-validatestream) | `schema -> XmlStream.reader -> validation_result` |
| val | [`withMaxCounterStates`](../sig/XSD.md#val-withmaxcounterstates) | `int option -> config -> config` |
| val | [`withSchemaResolver`](../sig/XSD.md#val-withschemaresolver) | `(Uri.t -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option) -> config -> config` |
| val | [`withUriStringResolver`](../sig/XSD.md#val-withuristringresolver) | `(string -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option) -> config -> config` |
| val | [`withXsdVersion1_0`](../sig/XSD.md#val-withxsdversion1_0) | `bool -> config -> config` |

---

<sub>Generated by runedoc from lib/xsd/xsd.sml; do not edit.</sub>
