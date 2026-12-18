# structure CubeXmla

[Cube](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **CubeXmla**

|  |  |
| --- | --- |
| Signature | [`CUBE_XMLA`](../sig/CUBE_XMLA.md) |
| Status | required |
| Members | 14 |
| Tests | not listed |
| Source | [lib/cube/cube\_xmla.sml](../../../../lib/cube/cube_xmla.sml) |

## Synopsis

```sml
structure CubeXmla :> CUBE_XMLA
```

Pure-value XMLA 1.1 (`Discover` `MDSCHEMA_*` / `Execute` SOAP / `MDDataSet`
multi-axis [`CellSet`](../str/CellSet.md) XML / `RowSet` tabular XML) codec and request-response
dispatcher over `lib/xml` with zero socket or network dependencies.

## Members

What each means is on [`CUBE_XMLA`](../sig/CUBE_XMLA.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`discover_type`](../sig/CUBE_XMLA.md#type-discover_type) | `MdSchemaCubes` &#124; `MdSchemaDimensions` &#124; `MdSchemaHierarchies` &#124; `MdSchemaLevels` &#124; `MdSchemaMembers` &#124; `MdSchemaMeasures` &#124; `MdSchemaProperties` &#124; `DbSchemaCatalogs` &#124; `DiscoverDatasources` &#124; `DiscoverLiterals` &#124; `DiscoverKeywords` |
| datatype | [`xmla_request`](../sig/CUBE_XMLA.md#type-xmla_request) | `DiscoverReq` &#124; `ExecuteReq` |
| datatype | [`xmla_response`](../sig/CUBE_XMLA.md#type-xmla_response) | `RowSetResp` &#124; `MdDataSetResp` &#124; `EmptyResp` &#124; `FaultResp` |
| exception | [`XmlaError`](../sig/CUBE_XMLA.md#exn-xmlaerror) | `of string` |
| val | [`cellSetToMdDataSet`](../sig/CUBE_XMLA.md#val-cellsettomddataset) | `CellSet.t -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`dispatch`](../sig/CUBE_XMLA.md#val-dispatch) | `Cube.catalog * {allowedCubes : string list option, allowedMeasures : string list option, cellGrant : {readExpr : MdxAst.expr option, writeExpr : MdxAst.expr option}, deniedMeasures : string list, drillthroughAllowed : bool, hierarchyGrants : {allowedMembers : string list option, defaultMember : string option, deniedMembers : string list, dimName : string, hierName : string, visualTotals : bool} list, name : string, writebackAllowed : bool} option -> xmla_request -> xmla_response` |
| val | [`dispatchSoap`](../sig/CUBE_XMLA.md#val-dispatchsoap) | `Cube.catalog * {allowedCubes : string list option, allowedMeasures : string list option, cellGrant : {readExpr : MdxAst.expr option, writeExpr : MdxAst.expr option}, deniedMeasures : string list, drillthroughAllowed : bool, hierarchyGrants : {allowedMembers : string list option, defaultMember : string option, deniedMembers : string list, dimName : string, hierName : string, visualTotals : bool} list, name : string, writebackAllowed : bool} option -> string -> string` |
| val | [`encodeSoapResponse`](../sig/CUBE_XMLA.md#val-encodesoapresponse) | `xmla_response -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`encodeSoapResponseString`](../sig/CUBE_XMLA.md#val-encodesoapresponsestring) | `xmla_response -> string` |
| val | [`mdDataSetToCellSet`](../sig/CUBE_XMLA.md#val-mddatasettocellset) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> CellSet.t` |
| val | [`parseSoapRequest`](../sig/CUBE_XMLA.md#val-parsesoaprequest) | `string -> xmla_request` |
| val | [`parseSoapRequestWith`](../sig/CUBE_XMLA.md#val-parsesoaprequestwith) | `{maxAxisTuples : int, maxCells : int, maxCuboidBytes : int, maxRecursionDepth : int, maxSchemaBytes : int, maxSetSize : int, maxWritebackLeaves : int, maxXmlDepth : int} -> string -> xmla_request` |
| val | [`relToRowSet`](../sig/CUBE_XMLA.md#val-reltorowset) | `Rel.t -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`rowSetToRel`](../sig/CUBE_XMLA.md#val-rowsettorel) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> Rel.t` |

---

<sub>Generated by runedoc from lib/cube/cube\_xmla.sml; do not edit.</sub>
