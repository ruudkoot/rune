# structure Sgml

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **Sgml**

|  |  |
| --- | --- |
| Signature | [`SGML`](../sig/SGML.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/sgml/sgml.sml](../../../../lib/sgml/sgml.sml) |

## Synopsis

```sml
structure Sgml : SGML
```

Grove-ready ISO 8879 SGML tree builder, inspection, emission, ESIS, RAST,
Pretty, and XML bridges.

## Members

What each means is on [`SGML`](../sig/SGML.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`attribute`](../sig/SGML.md#type-attribute) | `{attrType : SgmlDtd.attr_type, name : string, specified : bool, value : string}` |
| type | [`document`](../sig/SGML.md#type-document) | `document_rec` |
| datatype | [`document_rec`](../sig/SGML.md#type-document_rec) | `DocumentRec` |
| type | [`element`](../sig/SGML.md#type-element) | `{attributes : attribute list, children : node list, gi : string, included : bool, linkAttributes : (string * attribute list) list, omittedEnd : bool, omittedStart : bool}` |
| type | [`element_data`](../sig/SGML.md#type-element_data) | `{attributes : attribute list, children : 'a list, gi : string, included : bool, linkAttributes : (string * attribute list) list, omittedEnd : bool, omittedStart : bool}` |
| type | [`entity_record`](../sig/SGML.md#type-entity_record) | `{dataAttrs : (string * string) list, encoding : Encoding.scheme option, kind : SgmlConfig.entity_kind, name : string, notation : string option, publicId : string option, systemId : string option}` |
| datatype | [`node`](../sig/SGML.md#type-node) | `Element` &#124; `Text` &#124; `Sdata` &#124; `ExternalData` &#124; `Subdoc` &#124; `Comment` &#124; `PI` |
| type | [`pretty_config`](../sig/SGML.md#type-pretty_config) | `{indent : int, writeDecl : bool, writeDoctype : bool}` |
| datatype | [`prolog_item`](../sig/SGML.md#type-prolog_item) | `PrologComment` &#124; `PrologPI` |
| datatype | [`role`](../sig/SGML.md#type-role) | `TagRole` &#124; `AttrNameRole` &#124; `AttrValueRole` &#124; `CommentRole` &#124; `PIRole` &#124; `DeclRole` &#124; `EntityRole` &#124; `SdataRole` |
| datatype | [`tag_style`](../sig/SGML.md#type-tag_style) | `FullTags` &#124; `MinimalSafe` |
| type | [`write_config`](../sig/SGML.md#type-write_config) | `{lineEnding : string, quoteAttrsAlways : bool, tagStyle : tag_style, writeDecl : bool, writeDoctype : bool}` |
| type | [`xml_bridge_config`](../sig/SGML.md#type-xml_bridge_config) | `{lowercaseNames : bool, mapSdataViaEntities : bool, sdataFallbackPI : bool}` |
| val | [`attrOf`](../sig/SGML.md#val-attrof) | `element * string -> string option` |
| val | [`concurOf`](../sig/SGML.md#val-concurof) | `document_rec -> (string * element) list` |
| val | [`declOf`](../sig/SGML.md#val-declof) | `document_rec -> SgmlDecl.decl` |
| val | [`defaultPrettyConfig`](../sig/SGML.md#val-defaultprettyconfig) | `pretty_config` |
| val | [`defaultWriteConfig`](../sig/SGML.md#val-defaultwriteconfig) | `write_config` |
| val | [`defaultXmlBridgeConfig`](../sig/SGML.md#val-defaultxmlbridgeconfig) | `xml_bridge_config` |
| val | [`dtdOf`](../sig/SGML.md#val-dtdof) | `document_rec -> SgmlDtd.dtd` |
| val | [`entityInventoryOf`](../sig/SGML.md#val-entityinventoryof) | `document_rec -> entity_record list` |
| val | [`equal`](../sig/SGML.md#val-equal) | `document_rec * document_rec -> bool` |
| val | [`fromXml`](../sig/SGML.md#val-fromxml) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> document_rec` |
| val | [`parse`](../sig/SGML.md#val-parse) | `string -> document_rec` |
| val | [`parseBinStream`](../sig/SGML.md#val-parsebinstream) | `SgmlConfig.config -> BinIO.instream -> document_rec` |
| val | [`parseBytes`](../sig/SGML.md#val-parsebytes) | `SgmlConfig.config -> Word8Vector.vector -> document_rec` |
| val | [`parseEsis`](../sig/SGML.md#val-parseesis) | `string -> document_rec` |
| val | [`parseFile`](../sig/SGML.md#val-parsefile) | `SgmlConfig.config -> string -> document_rec` |
| val | [`parseWith`](../sig/SGML.md#val-parsewith) | `SgmlConfig.config -> string -> document_rec` |
| val | [`pretty`](../sig/SGML.md#val-pretty) | `int -> document_rec -> string` |
| val | [`prettyWith`](../sig/SGML.md#val-prettywith) | `pretty_config -> int -> document_rec -> string` |
| val | [`rootOf`](../sig/SGML.md#val-rootof) | `document_rec -> element` |
| val | [`textContent`](../sig/SGML.md#val-textcontent) | `element -> string` |
| val | [`toBytes`](../sig/SGML.md#val-tobytes) | `write_config -> Encoding.scheme -> document_rec -> Word8Vector.vector` |
| val | [`toDoc`](../sig/SGML.md#val-todoc) | `pretty_config -> document_rec -> role Pretty.doc` |
| val | [`toEsis`](../sig/SGML.md#val-toesis) | `document_rec -> string` |
| val | [`toRast`](../sig/SGML.md#val-torast) | `document_rec -> string` |
| val | [`toString`](../sig/SGML.md#val-tostring) | `document_rec -> string` |
| val | [`toXml`](../sig/SGML.md#val-toxml) | `xml_bridge_config -> document_rec -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`write`](../sig/SGML.md#val-write) | `write_config -> document_rec -> string` |
| val | [`writeFile`](../sig/SGML.md#val-writefile) | `write_config -> string -> document_rec -> unit` |

---

<sub>Generated by runedoc from lib/sgml/sgml.sml; do not edit.</sub>
