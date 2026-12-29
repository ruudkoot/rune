# structure XInclude

[XInclude](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **XInclude**

|  |  |
| --- | --- |
| Signature | [`XINCLUDE`](../sig/XINCLUDE.md) |
| Status | required |
| Members | 18 |
| Tests | not listed |
| Source | [lib/xinclude/xinclude.sml](../../../../lib/xinclude/xinclude.sml) |

## Synopsis

```sml
structure XInclude :> XINCLUDE
```

## Members

What each means is on [`XINCLUDE`](../sig/XINCLUDE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`config`](../sig/XINCLUDE.md#type-config) | *a type of its own* |
| datatype | [`resource_content`](../sig/XINCLUDE.md#type-resource_content) | `XmlBytes` &#124; `TextBytes` |
| type | [`resource_request`](../sig/XINCLUDE.md#type-resource_request) | `{accept : string option, acceptLanguage : string option, uri : Uri.t}` |
| type | [`scheme_handler`](../sig/XINCLUDE.md#type-scheme_handler) | `{scheme : string, select : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} * (string * string) list * string -> Xml.node list}` |
| exception | [`XIncludeError`](../sig/XINCLUDE.md#exn-xincludeerror) | `of {code : string, message : string, uri : string option}` |
| val | [`default`](../sig/XINCLUDE.md#val-default) | `config` |
| val | [`evaluateXPointer`](../sig/XINCLUDE.md#val-evaluatexpointer) | `scheme_handler list -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} * string -> Xml.node list` |
| val | [`localAttrNamespace`](../sig/XINCLUDE.md#val-localattrnamespace) | `string` |
| val | [`process`](../sig/XINCLUDE.md#val-process) | `config -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`withBaseFixup`](../sig/XINCLUDE.md#val-withbasefixup) | `bool -> config -> config` |
| val | [`withLangFixup`](../sig/XINCLUDE.md#val-withlangfixup) | `bool -> config -> config` |
| val | [`withMaxDepth`](../sig/XINCLUDE.md#val-withmaxdepth) | `int option -> config -> config` |
| val | [`withMaxExpandedBytes`](../sig/XINCLUDE.md#val-withmaxexpandedbytes) | `int option -> config -> config` |
| val | [`withMaxNodes`](../sig/XINCLUDE.md#val-withmaxnodes) | `int option -> config -> config` |
| val | [`withResolver`](../sig/XINCLUDE.md#val-withresolver) | `(resource_request -> resource_content option) -> config -> config` |
| val | [`withSchemeHandlers`](../sig/XINCLUDE.md#val-withschemehandlers) | `scheme_handler list -> config -> config` |
| val | [`withXmlConfig`](../sig/XINCLUDE.md#val-withxmlconfig) | `XmlConfig.config -> config -> config` |
| val | [`xincludeNamespace`](../sig/XINCLUDE.md#val-xincludenamespace) | `string` |

---

<sub>Generated by runedoc from lib/xinclude/xinclude.sml; do not edit.</sub>
