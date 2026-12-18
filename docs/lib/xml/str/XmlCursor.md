# structure XmlCursor

[XML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **XmlCursor**

|  |  |
| --- | --- |
| Signature | [`XML_CURSOR`](../sig/XML_CURSOR.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/xml/xml\_cursor.sml](../../../../lib/xml/xml_cursor.sml) |

## Synopsis

```sml
structure XmlCursor :> XML_CURSOR
```

## Members

What each means is on [`XML_CURSOR`](../sig/XML_CURSOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cursor`](../sig/XML_CURSOR.md#type-cursor) | *a type of its own* |
| val | [`ancestors`](../sig/XML_CURSOR.md#val-ancestors) | `cursor -> cursor list` |
| val | [`ancestorsOrSelf`](../sig/XML_CURSOR.md#val-ancestorsorself) | `cursor -> cursor list` |
| val | [`appendChild`](../sig/XML_CURSOR.md#val-appendchild) | `Xml.node -> cursor -> cursor` |
| val | [`baseUri`](../sig/XML_CURSOR.md#val-baseuri) | `cursor -> Uri.t option` |
| val | [`childElements`](../sig/XML_CURSOR.md#val-childelements) | `cursor -> cursor list` |
| val | [`children`](../sig/XML_CURSOR.md#val-children) | `cursor -> cursor list` |
| val | [`current`](../sig/XML_CURSOR.md#val-current) | `cursor -> Xml.node` |
| val | [`currentElement`](../sig/XML_CURSOR.md#val-currentelement) | `cursor -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option` |
| val | [`delete`](../sig/XML_CURSOR.md#val-delete) | `cursor -> cursor option` |
| val | [`descendants`](../sig/XML_CURSOR.md#val-descendants) | `cursor -> cursor list` |
| val | [`descendantsOrSelf`](../sig/XML_CURSOR.md#val-descendantsorself) | `cursor -> cursor list` |
| val | [`findById`](../sig/XML_CURSOR.md#val-findbyid) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} * string -> cursor option` |
| val | [`firstChild`](../sig/XML_CURSOR.md#val-firstchild) | `cursor -> cursor option` |
| val | [`following`](../sig/XML_CURSOR.md#val-following) | `cursor -> cursor list` |
| val | [`followingSiblings`](../sig/XML_CURSOR.md#val-followingsiblings) | `cursor -> cursor list` |
| val | [`fromDocument`](../sig/XML_CURSOR.md#val-fromdocument) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> cursor` |
| val | [`fromElement`](../sig/XML_CURSOR.md#val-fromelement) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> cursor` |
| val | [`inScopeNamespaces`](../sig/XML_CURSOR.md#val-inscopenamespaces) | `cursor -> (string option * string) list` |
| val | [`insertAfter`](../sig/XML_CURSOR.md#val-insertafter) | `Xml.node -> cursor -> cursor` |
| val | [`insertBefore`](../sig/XML_CURSOR.md#val-insertbefore) | `Xml.node -> cursor -> cursor` |
| val | [`lastChild`](../sig/XML_CURSOR.md#val-lastchild) | `cursor -> cursor option` |
| val | [`lookupNamespaceUri`](../sig/XML_CURSOR.md#val-lookupnamespaceuri) | `cursor * string option -> string option` |
| val | [`modifyElement`](../sig/XML_CURSOR.md#val-modifyelement) | `({attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}) -> cursor -> cursor` |
| val | [`nextSibling`](../sig/XML_CURSOR.md#val-nextsibling) | `cursor -> cursor option` |
| val | [`parent`](../sig/XML_CURSOR.md#val-parent) | `cursor -> cursor option` |
| val | [`preceding`](../sig/XML_CURSOR.md#val-preceding) | `cursor -> cursor list` |
| val | [`precedingSiblings`](../sig/XML_CURSOR.md#val-precedingsiblings) | `cursor -> cursor list` |
| val | [`prependChild`](../sig/XML_CURSOR.md#val-prependchild) | `Xml.node -> cursor -> cursor` |
| val | [`preserveSpace`](../sig/XML_CURSOR.md#val-preservespace) | `cursor -> bool` |
| val | [`prevSibling`](../sig/XML_CURSOR.md#val-prevsibling) | `cursor -> cursor option` |
| val | [`removeAttr`](../sig/XML_CURSOR.md#val-removeattr) | `{localName : string, prefix : string option, uri : string option} -> cursor -> cursor` |
| val | [`replace`](../sig/XML_CURSOR.md#val-replace) | `Xml.node -> cursor -> cursor` |
| val | [`resolveQName`](../sig/XML_CURSOR.md#val-resolveqname) | `cursor * {useDefault : bool} * string -> {localName : string, prefix : string option, uri : string option} option` |
| val | [`root`](../sig/XML_CURSOR.md#val-root) | `cursor -> cursor` |
| val | [`setAttr`](../sig/XML_CURSOR.md#val-setattr) | `{localName : string, prefix : string option, uri : string option} * string -> cursor -> cursor` |
| val | [`setNamespaces`](../sig/XML_CURSOR.md#val-setnamespaces) | `{prefix : string option, uri : string} list -> cursor -> cursor` |
| val | [`toDocument`](../sig/XML_CURSOR.md#val-todocument) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} * cursor -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`toElement`](../sig/XML_CURSOR.md#val-toelement) | `cursor -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}` |
| val | [`xmlLang`](../sig/XML_CURSOR.md#val-xmllang) | `cursor -> string option` |

---

<sub>Generated by runedoc from lib/xml/xml\_cursor.sml; do not edit.</sub>
