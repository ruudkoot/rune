# signature CUBE_XMLA

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_XMLA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_xmla\_sig.sml](../../../../lib/cube/cube_xmla_sig.sml) |

## Synopsis

```sml
signature CUBE_XMLA
structure CubeXmla :> CUBE_XMLA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeXmla`](../str/CubeXmla.md) | Pure-value XMLA 1.1 (`Discover` `MDSCHEMA_*` / `Execute` SOAP / `MDDataSet` multi-axis [`CellSet`](../str/CellSet.md) XML / `RowSet` tabular XML) codec and request-response dispatcher over `lib/xml` with zero socket or network dependencies. | [lib/cube/cube\_xmla.sml](../../../../lib/cube/cube_xmla.sml) |

Demand-loaded pure-value XMLA 1.1 (`Discover` `MDSCHEMA_*` / `Execute`
SOAP / `MDDataSet` multi-axis [`CellSet`](../str/CellSet.md) XML / `RowSet` tabular XML) codec
and request-response dispatcher over `lib/xml` with zero socket or network
dependencies.

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[SOAP Request Parsing, Dispatch &amp; Serialization](#soap-request-parsing-dispatch--serialization) &middot;
[Direct \`MDDataSet\` &amp; \`RowSet\` XML Codecs](#direct-mddataset--rowset-xml-codecs)

## Interface

<pre>
signature CUBE_XMLA =
sig
  datatype <a href="#type-discover_type">discover_type</a> =
      <a href="#con-mdschemacubes">MdSchemaCubes</a>
    | <a href="#con-mdschemadimensions">MdSchemaDimensions</a>
    | <a href="#con-mdschemahierarchies">MdSchemaHierarchies</a>
    | <a href="#con-mdschemalevels">MdSchemaLevels</a>
    | <a href="#con-mdschemamembers">MdSchemaMembers</a>
    | <a href="#con-mdschemameasures">MdSchemaMeasures</a>
    | <a href="#con-mdschemaproperties">MdSchemaProperties</a>
    | <a href="#con-dbschemacatalogs">DbSchemaCatalogs</a>
    | <a href="#con-discoverdatasources">DiscoverDatasources</a>
    | <a href="#con-discoverliterals">DiscoverLiterals</a>
    | <a href="#con-discoverkeywords">DiscoverKeywords</a>
  datatype <a href="#type-xmla_request">xmla_request</a> =
      <a href="#con-discoverreq">DiscoverReq</a> of {
        <a href="#fld-discoverreq.reqtype">reqType</a> : discover_type,
        <a href="#fld-discoverreq.restrictions">restrictions</a> : (string * string) list,
        <a href="#fld-discoverreq.properties">properties</a> : (string * string) list
      }
    | <a href="#con-executereq">ExecuteReq</a> of {
        <a href="#fld-executereq.statement">statement</a> : string,
        <a href="#fld-executereq.properties">properties</a> : (string * string) list
      }
  datatype <a href="#type-xmla_response">xmla_response</a> =
      <a href="#con-rowsetresp">RowSetResp</a> of Rel.t
    | <a href="#con-mddatasetresp">MdDataSetResp</a> of CellSet.t
    | <a href="#con-emptyresp">EmptyResp</a>
    | <a href="#con-faultresp">FaultResp</a> of {<a href="#fld-faultresp.faultcode">faultCode</a> : string, <a href="#fld-faultresp.faultstring">faultString</a> : string}
  exception <a href="#exn-xmlaerror">XmlaError</a> of string
  val <a href="#val-parsesoaprequest">parseSoapRequest</a> : string -&gt; xmla_request
  val <a href="#val-parsesoaprequestwith">parseSoapRequestWith</a> : CubeVal.limits -&gt; string -&gt; xmla_request
  val <a href="#val-dispatch">dispatch</a> : Cube.catalog * CubeSecurity.role option -&gt; xmla_request -&gt; xmla_response
  val <a href="#val-encodesoapresponse">encodeSoapResponse</a> : xmla_response -&gt; Xml.document
  val <a href="#val-encodesoapresponsestring">encodeSoapResponseString</a> : xmla_response -&gt; string
  val <a href="#val-dispatchsoap">dispatchSoap</a> : Cube.catalog * CubeSecurity.role option -&gt; string -&gt; string
  val <a href="#val-cellsettomddataset">cellSetToMdDataSet</a> : CellSet.t -&gt; Xml.document
  val <a href="#val-mddatasettocellset">mdDataSetToCellSet</a> : Xml.document -&gt; CellSet.t
  val <a href="#val-reltorowset">relToRowSet</a> : Rel.t -&gt; Xml.document
  val <a href="#val-rowsettorel">rowSetToRel</a> : Xml.document -&gt; Rel.t
end
</pre>

## Types &amp; Exceptions

### <a name="type-discover_type"></a>`discover_type`

```sml
datatype discover_type =
    MdSchemaCubes
  | MdSchemaDimensions
  | MdSchemaHierarchies
  | MdSchemaLevels
  | MdSchemaMembers
  | MdSchemaMeasures
  | MdSchemaProperties
  | DbSchemaCatalogs
  | DiscoverDatasources
  | DiscoverLiterals
  | DiscoverKeywords
```

XMLA 1.1 `Discover` schema rowset request types.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mdschemacubes"></a>`MdSchemaCubes` |  | `MDSCHEMA_CUBES`: cube metadata and last-processed timestamps. |
| <a name="con-mdschemadimensions"></a>`MdSchemaDimensions` |  | `MDSCHEMA_DIMENSIONS`: dimension metadata per cube. |
| <a name="con-mdschemahierarchies"></a>`MdSchemaHierarchies` |  | `MDSCHEMA_HIERARCHIES`: hierarchy metadata and default members. |
| <a name="con-mdschemalevels"></a>`MdSchemaLevels` |  | `MDSCHEMA_LEVELS`: level depths, cardinalities, and time roles. |
| <a name="con-mdschemamembers"></a>`MdSchemaMembers` |  | `MDSCHEMA_MEMBERS`: members filtered by cube/dimension/hierarchy/level/MUN. |
| <a name="con-mdschemameasures"></a>`MdSchemaMeasures` |  | `MDSCHEMA_MEASURES`: base and calculated measures with `FORMAT_STRING`. |
| <a name="con-mdschemaproperties"></a>`MdSchemaProperties` |  | `MDSCHEMA_PROPERTIES`: custom member and cell properties. |
| <a name="con-dbschemacatalogs"></a>`DbSchemaCatalogs` |  | `DBSCHEMA_CATALOGS`: catalog listing. |
| <a name="con-discoverdatasources"></a>`DiscoverDatasources` |  | `DISCOVER_DATASOURCES`: provider metadata. |
| <a name="con-discoverliterals"></a>`DiscoverLiterals` |  | `DISCOVER_LITERALS`: MDX lexical literal rules. |
| <a name="con-discoverkeywords"></a>`DiscoverKeywords` |  | `DISCOVER_KEYWORDS`: reserved MDX keywords. |

### <a name="type-xmla_request"></a>`xmla_request`

```sml
datatype xmla_request =
    DiscoverReq of {
      reqType : discover_type,
      restrictions : (string * string) list,
      properties : (string * string) list
    }
  | ExecuteReq of {
      statement : string,
      properties : (string * string) list
    }
```

Decoded XMLA 1.1 request envelope (`Discover` or `Execute`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-discoverreq"></a>`DiscoverReq` | `{ reqType : discover_type, restrictions : (string * string) list, properties : (string * string) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-discoverreq.reqtype"></a>`reqType` | `discover_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-discoverreq.restrictions"></a>`restrictions` | `(string * string) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-discoverreq.properties"></a>`properties` | `(string * string) list` |  |
| <a name="con-executereq"></a>`ExecuteReq` | `{ statement : string, properties : (string * string) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-executereq.statement"></a>`statement` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-executereq.properties"></a>`properties` | `(string * string) list` |  |

### <a name="type-xmla_response"></a>`xmla_response`

```sml
datatype xmla_response =
    RowSetResp of Rel.t
  | MdDataSetResp of CellSet.t
  | EmptyResp
  | FaultResp of {faultCode : string, faultString : string}
```

Pure XMLA 1.1 response payload (`RowSet`, `MDDataSet`, empty, or SOAP Fault).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rowsetresp"></a>`RowSetResp` | `Rel.t` |  |
| <a name="con-mddatasetresp"></a>`MdDataSetResp` | `CellSet.t` |  |
| <a name="con-emptyresp"></a>`EmptyResp` |  |  |
| <a name="con-faultresp"></a>`FaultResp` | `{faultCode : string, faultString : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-faultresp.faultcode"></a>`faultCode` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-faultresp.faultstring"></a>`faultString` | `string` |  |

### <a name="exn-xmlaerror"></a>`XmlaError`

```sml
exception XmlaError of string
```

Raised on malformed SOAP/XMLA envelopes or exceeded XML DoS limits.

## SOAP Request Parsing, Dispatch &amp; Serialization

### <a name="val-parsesoaprequest"></a>`parseSoapRequest`

```sml
val parseSoapRequest : string -> xmla_request
```

`parseSoapRequest xml` parses a SOAP 1.1 XMLA `Discover` or `Execute` envelope under [`CubeVal.defaultLimits`](../sig/CUBE_VAL.md#val-defaultlimits).

**Raises** [`XmlaError`](#exn-xmlaerror) on invalid SOAP/XMLA syntax or exceeded depth/size limits.

### <a name="val-parsesoaprequestwith"></a>`parseSoapRequestWith`

```sml
val parseSoapRequestWith : CubeVal.limits -> string -> xmla_request
```

`parseSoapRequestWith limits xml` parses a SOAP XMLA envelope enforcing `limits`.

### <a name="val-dispatch"></a>`dispatch`

```sml
val dispatch : Cube.catalog * CubeSecurity.role option -> xmla_request -> xmla_response
```

`dispatch (cat, roleOpt) req` evaluates an XMLA `Discover` or `Execute` request purely against catalog `cat` under optional security role `roleOpt`.

### <a name="val-encodesoapresponse"></a>`encodeSoapResponse`

```sml
val encodeSoapResponse : xmla_response -> Xml.document
```

`encodeSoapResponse resp` renders `resp` as a SOAP 1.1 XMLA `<Envelope>` [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-encodesoapresponsestring"></a>`encodeSoapResponseString`

```sml
val encodeSoapResponseString : xmla_response -> string
```

`encodeSoapResponseString resp` serializes `resp` as a UTF-8 SOAP 1.1 XMLA string.

### <a name="val-dispatchsoap"></a>`dispatchSoap`

```sml
val dispatchSoap : Cube.catalog * CubeSecurity.role option -> string -> string
```

`dispatchSoap (cat, roleOpt) xmlReq` performs end-to-end pure SOAP XMLA string-in / string-out dispatch (catching execution errors as structured SOAP Faults).

## Direct \`MDDataSet\` &amp; \`RowSet\` XML Codecs

### <a name="val-cellsettomddataset"></a>`cellSetToMdDataSet`

```sml
val cellSetToMdDataSet : CellSet.t -> Xml.document
```

`cellSetToMdDataSet cs` encodes [`CellSet.t`](../sig/CELL_SET.md#type-t) `cs` as an XMLA `MDDataSet` `<root>` [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-mddatasettocellset"></a>`mdDataSetToCellSet`

```sml
val mdDataSetToCellSet : Xml.document -> CellSet.t
```

`mdDataSetToCellSet doc` parses an XMLA `MDDataSet` [`Xml.document`](../../xml/sig/XML.md#type-document) back into a [`CellSet.t`](../sig/CELL_SET.md#type-t).

### <a name="val-reltorowset"></a>`relToRowSet`

```sml
val relToRowSet : Rel.t -> Xml.document
```

`relToRowSet r` encodes [`Rel.t`](../../relation/sig/REL.md#type-t) `r` as an XMLA `RowSet` `<root>` [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-rowsettorel"></a>`rowSetToRel`

```sml
val rowSetToRel : Xml.document -> Rel.t
```

`rowSetToRel doc` decodes an XMLA `RowSet` [`Xml.document`](../../xml/sig/XML.md#type-document) into a [`Rel.t`](../../relation/sig/REL.md#type-t).

---

<sub>Generated by runedoc from lib/cube/cube\_xmla\_sig.sml; do not edit.</sub>
