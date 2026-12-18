# structure Xslt

[XSLT](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **Xslt**

|  |  |
| --- | --- |
| Signature | [`XSLT`](../sig/XSLT.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/xslt/xslt.sml](../../../../lib/xslt/xslt.sml) |

## Synopsis

```sml
structure Xslt :> XSLT
```

## Members

What each means is on [`XSLT`](../sig/XSLT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`compile_config`](../sig/XSLT.md#type-compile_config) | *a type of its own* |
| type | [`compiled_package`](../sig/XSLT.md#type-compiled_package) | *a type of its own* |
| type | [`compiled_pattern`](../sig/XSLT.md#type-compiled_pattern) | *a type of its own* |
| type | [`compiled_stylesheet`](../sig/XSLT.md#type-compiled_stylesheet) | *a type of its own* |
| type | [`output_result`](../sig/XSLT.md#type-output_result) | `{principal : Xdm.seq, principalFormat : XdmSerialize.params, secondary : (Uri.t * Xdm.seq * XdmSerialize.params) list}` |
| type | [`run_config`](../sig/XSLT.md#type-run_config) | *a type of its own* |
| exception | [`XsltError`](../sig/XSLT.md#exn-xslterror) | `of {code : {localName : string, prefix : string option, uri : string option}, message : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} option}` |
| val | [`compilePackage`](../sig/XSLT.md#val-compilepackage) | `compile_config -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> compiled_package` |
| val | [`compilePattern`](../sig/XSLT.md#val-compilepattern) | `(string -> string option) * string -> compiled_pattern` |
| val | [`compileStylesheet`](../sig/XSLT.md#val-compilestylesheet) | `compile_config -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> compiled_stylesheet` |
| val | [`defaultCompile`](../sig/XSLT.md#val-defaultcompile) | `compile_config` |
| val | [`defaultRun`](../sig/XSLT.md#val-defaultrun) | `run_config` |
| val | [`matchPattern`](../sig/XSLT.md#val-matchpattern) | `XPath.dynamic_context * compiled_pattern * Xdm.item -> bool` |
| val | [`selectMatchingNodes`](../sig/XSLT.md#val-selectmatchingnodes) | `XPath.dynamic_context * compiled_pattern * Xdm.node -> Xdm.node list` |
| val | [`transform`](../sig/XSLT.md#val-transform) | `run_config -> compiled_stylesheet -> Xdm.node option -> output_result` |
| val | [`transformStream`](../sig/XSLT.md#val-transformstream) | `run_config -> compiled_stylesheet -> XmlStream.reader * XmlStream.writer -> unit` |
| val | [`withAllowEvaluate`](../sig/XSLT.md#val-withallowevaluate) | `bool -> compile_config -> compile_config` |
| val | [`withImportResolver`](../sig/XSLT.md#val-withimportresolver) | `(Uri.t -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option) -> compile_config -> compile_config` |
| val | [`withInitialMode`](../sig/XSLT.md#val-withinitialmode) | `{localName : string, prefix : string option, uri : string option} -> run_config -> run_config` |
| val | [`withInitialTemplate`](../sig/XSLT.md#val-withinitialtemplate) | `{localName : string, prefix : string option, uri : string option} -> run_config -> run_config` |
| val | [`withLimits`](../sig/XSLT.md#val-withlimits) | `{maxCallDepth : int option, maxRegexSteps : int option, maxSteps : int option} -> run_config -> run_config` |
| val | [`withPackage`](../sig/XSLT.md#val-withpackage) | `compiled_package -> compile_config -> compile_config` |
| val | [`withParam`](../sig/XSLT.md#val-withparam) | `{localName : string, prefix : string option, uri : string option} * Xdm.seq -> run_config -> run_config` |
| val | [`withResolver`](../sig/XSLT.md#val-withresolver) | `{loadCollection : Uri.t option -> Xdm.seq option, loadDoc : Uri.t -> Xdm.node option, loadText : Uri.t * Encoding.scheme option -> string option} -> run_config -> run_config` |
| val | [`withSchema`](../sig/XSLT.md#val-withschema) | `Xsd.schema -> compile_config -> compile_config` |
| val | [`withStaticParam`](../sig/XSLT.md#val-withstaticparam) | `{localName : string, prefix : string option, uri : string option} * Xdm.seq -> compile_config -> compile_config` |

---

<sub>Generated by runedoc from lib/xslt/xslt.sml; do not edit.</sub>
