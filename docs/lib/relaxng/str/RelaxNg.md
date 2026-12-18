# structure RelaxNg

[RELAX NG](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **RelaxNg**

|  |  |
| --- | --- |
| Signature | [`RELAX_NG`](../sig/RELAX_NG.md) |
| Status | required |
| Members | 17 |
| Tests | not listed |
| Source | [lib/relaxng/relax\_ng.sml](../../../../lib/relaxng/relax_ng.sml) |

## Synopsis

```sml
structure RelaxNg :> RELAX_NG
```

Primary ISO/IEC 19757-2 RELAX NG facade compiling XML (.rng) and Compact
(.rnc) schemas and running hash-consed memoized Brzozowski derivative
validation (docs/plans/lib/relaxng.md, M4).

## Members

What each means is on [`RELAX_NG`](../sig/RELAX_NG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`schema`](../sig/RELAX_NG.md#type-schema) | *a type of its own* |
| type | [`validation_error`](../sig/RELAX_NG.md#type-validation_error) | `{code : string, expected : string list, message : string, path : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} option}` |
| type | [`validation_result`](../sig/RELAX_NG.md#type-validation_result) | `{augmented : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option, errors : validation_error list, valid : bool, warnings : validation_error list}` |
| exception | [`SchemaError`](../sig/RELAX_NG.md#exn-schemaerror) | `of {code : string, message : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} option}` |
| val | [`compileAst`](../sig/RELAX_NG.md#val-compileast) | `RngConfig.config -> {baseUri : string option, datatypes : (string * string) list, defaultNs : string option, namespaces : (string * string) list, pattern : RngAst.pattern} -> schema` |
| val | [`compileCompactString`](../sig/RELAX_NG.md#val-compilecompactstring) | `RngConfig.config -> string -> schema` |
| val | [`compileFile`](../sig/RELAX_NG.md#val-compilefile) | `RngConfig.config -> string -> schema` |
| val | [`compileXmlDocument`](../sig/RELAX_NG.md#val-compilexmldocument) | `RngConfig.config -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> schema` |
| val | [`compileXmlString`](../sig/RELAX_NG.md#val-compilexmlstring) | `RngConfig.config -> string -> schema` |
| val | [`formatError`](../sig/RELAX_NG.md#val-formaterror) | `validation_error -> string` |
| val | [`simplifiedXml`](../sig/RELAX_NG.md#val-simplifiedxml) | `schema -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`validateBytes`](../sig/RELAX_NG.md#val-validatebytes) | `schema -> Word8Vector.vector -> validation_result` |
| val | [`validateDocument`](../sig/RELAX_NG.md#val-validatedocument) | `schema -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> validation_result` |
| val | [`validateFile`](../sig/RELAX_NG.md#val-validatefile) | `schema -> string -> validation_result` |
| val | [`validateStream`](../sig/RELAX_NG.md#val-validatestream) | `schema -> XmlStream.reader -> validation_result` |
| val | [`validateString`](../sig/RELAX_NG.md#val-validatestring) | `schema -> string -> validation_result` |
| val | [`validateXdmNode`](../sig/RELAX_NG.md#val-validatexdmnode) | `schema -> Xdm.node -> validation_result` |

---

<sub>Generated by runedoc from lib/relaxng/relax\_ng.sml; do not edit.</sub>
