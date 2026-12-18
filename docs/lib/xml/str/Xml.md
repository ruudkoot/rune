# structure Xml

[XML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **Xml**

|  |  |
| --- | --- |
| Signature | [`XML`](../sig/XML.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/xml/xml.sml](../../../../lib/xml/xml.sml) |

## Synopsis

```sml
structure Xml :> XML
```

## Members

What each means is on [`XML`](../sig/XML.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`attribute`](../sig/XML.md#type-attribute) | `{attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string}` |
| datatype | [`canonical_form`](../sig/XML.md#type-canonical_form) | `JamesClarkXmlTest` &#124; `W3cC14n1_0` &#124; `W3cC14n1_1` &#124; `W3cExcC14n1_0` |
| type | [`doctype_decl`](../sig/XML.md#type-doctype_decl) | `{name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list}` |
| type | [`document`](../sig/XML.md#type-document) | `{baseUri : string option, doctype : doctype_decl option, encoding : string option, epilog : prolog_item list, prolog : prolog_item list, root : element, standalone : bool option, version : XmlName.version}` |
| type | [`element`](../sig/XML.md#type-element) | `{attributes : attribute list, children : node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}` |
| type | [`element_data`](../sig/XML.md#type-element_data) | `{attributes : attribute list, children : 'a list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}` |
| datatype | [`node`](../sig/XML.md#type-node) | `Element` &#124; `Text` &#124; `Comment` &#124; `PI` &#124; `UnexpandedEntity` |
| type | [`pretty_config`](../sig/XML.md#type-pretty_config) | `{emptyElementSyntax : bool, indent : int, trimIgnorableWhitespace : bool, writeXmlDecl : bool}` |
| datatype | [`prolog_item`](../sig/XML.md#type-prolog_item) | `PrologComment` &#124; `PrologPI` |
| datatype | [`role`](../sig/XML.md#type-role) | `TagRole` &#124; `AttrNameRole` &#124; `AttrValueRole` &#124; `CommentRole` &#124; `PIRole` &#124; `DeclRole` &#124; `EntityRole` |
| type | [`write_config`](../sig/XML.md#type-write_config) | `{emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}` |
| val | [`attrVal`](../sig/XML.md#val-attrval) | `element * string -> string option` |
| val | [`attrValQ`](../sig/XML.md#val-attrvalq) | `element * {localName : string, uri : string option} -> string option` |
| val | [`canonical`](../sig/XML.md#val-canonical) | `canonical_form -> document -> string` |
| val | [`canonicalElement`](../sig/XML.md#val-canonicalelement) | `canonical_form * (string option * string) list -> element -> string` |
| val | [`canonicalNodes`](../sig/XML.md#val-canonicalnodes) | `canonical_form * (string option * string) list -> node list -> string` |
| val | [`childElements`](../sig/XML.md#val-childelements) | `element -> element list` |
| val | [`defaultPrettyConfig`](../sig/XML.md#val-defaultprettyconfig) | `pretty_config` |
| val | [`defaultWriteConfig`](../sig/XML.md#val-defaultwriteconfig) | `write_config` |
| val | [`findChild`](../sig/XML.md#val-findchild) | `element * {localName : string, uri : string option} -> element option` |
| val | [`findChildren`](../sig/XML.md#val-findchildren) | `element * {localName : string, uri : string option} -> element list` |
| val | [`inScopeNamespaces`](../sig/XML.md#val-inscopenamespaces) | `(string option * string) list * element -> (string option * string) list` |
| val | [`parse`](../sig/XML.md#val-parse) | `string -> document` |
| val | [`parseBinStream`](../sig/XML.md#val-parsebinstream) | `XmlConfig.config -> BinIO.instream -> document` |
| val | [`parseBytes`](../sig/XML.md#val-parsebytes) | `XmlConfig.config -> Word8Vector.vector -> document` |
| val | [`parseChunks`](../sig/XML.md#val-parsechunks) | `XmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> document` |
| val | [`parseFile`](../sig/XML.md#val-parsefile) | `XmlConfig.config -> string -> document` |
| val | [`parseFragment`](../sig/XML.md#val-parsefragment) | `XmlConfig.config -> string -> node list` |
| val | [`parseWith`](../sig/XML.md#val-parsewith) | `XmlConfig.config -> string -> document` |
| val | [`pretty`](../sig/XML.md#val-pretty) | `int -> document -> string` |
| val | [`prettyWith`](../sig/XML.md#val-prettywith) | `pretty_config -> int -> document -> string` |
| val | [`textContent`](../sig/XML.md#val-textcontent) | `element -> string` |
| val | [`toDoc`](../sig/XML.md#val-todoc) | `pretty_config -> document -> role Pretty.doc` |
| val | [`toString`](../sig/XML.md#val-tostring) | `document -> string` |
| val | [`write`](../sig/XML.md#val-write) | `write_config -> document -> string` |
| val | [`writeBytes`](../sig/XML.md#val-writebytes) | `write_config * Encoding.scheme -> document -> Word8Vector.vector` |
| val | [`writeFile`](../sig/XML.md#val-writefile) | `write_config -> string -> document -> unit` |
| val | [`writeFragment`](../sig/XML.md#val-writefragment) | `write_config -> XmlName.version -> node list -> string` |
| val | [`writeTo`](../sig/XML.md#val-writeto) | `write_config * TextIO.outstream * document -> unit` |

---

<sub>Generated by runedoc from lib/xml/xml.sml; do not edit.</sub>
