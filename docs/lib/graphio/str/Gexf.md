# structure Gexf

[Graph Formats](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **Gexf**

|  |  |
| --- | --- |
| Signature | [`GEXF`](../sig/GEXF.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/graphio/gexf.sml](../../../../lib/graphio/gexf.sml) |

## Synopsis

```sml
structure Gexf :> GEXF
```

Gephi GEXF 1.2/1.3 reader, writer, dynamic temporal interval extractor,
compound hierarchy builder, and `viz:*` extension preservation.

## Members

What each means is on [`GEXF`](../sig/GEXF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`att_value`](../sig/GEXF.md#type-att_value) | `{attrFor : string, endTime : string option, startTime : string option, timestamp : string option, value : string}` |
| datatype | [`attr_class`](../sig/GEXF.md#type-attr_class) | `ClassNode` &#124; `ClassEdge` |
| type | [`attr_def`](../sig/GEXF.md#type-attr_def) | `{attrType : attr_type, defaultVal : string option, id : string, options : string option, title : string}` |
| type | [`attr_set`](../sig/GEXF.md#type-attr_set) | `{attrClass : attr_class, attrs : attr_def list, mode : mode}` |
| datatype | [`attr_type`](../sig/GEXF.md#type-attr_type) | `AttrInteger` &#124; `AttrLong` &#124; `AttrDouble` &#124; `AttrFloat` &#124; `AttrBoolean` &#124; `AttrString` &#124; `AttrListString` &#124; `AttrAnyUri` |
| datatype | [`default_edge_type`](../sig/GEXF.md#type-default_edge_type) | `Directed` &#124; `Undirected` &#124; `Mutual` |
| type | [`document`](../sig/GEXF.md#type-document) | `{graph : graph_def, meta : meta option, version : string}` |
| type | [`edge_def`](../sig/GEXF.md#type-edge_def) | `{attvalues : att_value list, edgeType : default_edge_type option, endTime : string option, extensions : ext_elem list, id : string option, label : string option, source : string, spells : spell list, startTime : string option, target : string, timestamp : string option, weight : real option}` |
| type | [`edge_payload`](../sig/GEXF.md#type-edge_payload) | `{attvalues : att_value list, extensions : ext_elem list, gexfId : string option, label : string option, weight : real}` |
| type | [`ext_attr`](../sig/GEXF.md#type-ext_attr) | `{localName : string, prefix : string option, uri : string option, value : string}` |
| type | [`ext_elem`](../sig/GEXF.md#type-ext_elem) | `{attrs : ext_attr list, children : ext_node list, localName : string, prefix : string option, uri : string option}` |
| datatype | [`ext_node`](../sig/GEXF.md#type-ext_node) | `ExtElem` &#124; `ExtText` |
| type | [`graph_def`](../sig/GEXF.md#type-graph_def) | `{attributeSets : attr_set list, defaultEdgeType : default_edge_type, edges : edge_def list, endTime : string option, mode : mode, nodes : node_def list, startTime : string option, timeFormat : time_format, timeRepr : time_repr}` |
| type | [`meta`](../sig/GEXF.md#type-meta) | `{creator : string option, description : string option, keywords : string option, lastModifiedDate : string option}` |
| datatype | [`mode`](../sig/GEXF.md#type-mode) | `ModeStatic` &#124; `ModeDynamic` |
| datatype | [`node_def`](../sig/GEXF.md#type-node_def) | `GexfNode` |
| type | [`node_payload`](../sig/GEXF.md#type-node_payload) | `{attvalues : att_value list, extensions : ext_elem list, gexfId : string, label : string option}` |
| type | [`spell`](../sig/GEXF.md#type-spell) | `{endOpen : bool, endTime : string option, startOpen : bool, startTime : string option, timestamp : string option}` |
| datatype | [`time_format`](../sig/GEXF.md#type-time_format) | `TimeInteger` &#124; `TimeDouble` &#124; `TimeFloat` &#124; `TimeDate` &#124; `TimeDateTime` |
| datatype | [`time_repr`](../sig/GEXF.md#type-time_repr) | `ReprInterval` &#124; `ReprTimestamp` |
| val | [`attvaluesAt`](../sig/GEXF.md#val-attvaluesat) | `time_format -> real -> att_value list -> att_value list` |
| val | [`decode`](../sig/GEXF.md#val-decode) | `string -> document` |
| val | [`decodeFile`](../sig/GEXF.md#val-decodefile) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> string -> document` |
| val | [`decodeWith`](../sig/GEXF.md#val-decodewith) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> string -> document` |
| val | [`encode`](../sig/GEXF.md#val-encode) | `document -> string` |
| val | [`encodeFile`](../sig/GEXF.md#val-encodefile) | `string -> document -> unit` |
| val | [`encodePretty`](../sig/GEXF.md#val-encodepretty) | `int -> document -> string` |
| val | [`fromDynamic`](../sig/GEXF.md#val-fromdynamic) | `{attributeSets : attr_set list, dynamic : (node_payload, edge_payload) GraphDynamic.t, meta : meta option} -> document` |
| val | [`fromGraph`](../sig/GEXF.md#val-fromgraph) | `{attributeSets : attr_set list, graph : (node_payload, edge_payload) Graph.t, hierarchy : GraphHierarchy.t option, meta : meta option} -> document` |
| val | [`parseTime`](../sig/GEXF.md#val-parsetime) | `time_format -> string -> real` |
| val | [`toDynamic`](../sig/GEXF.md#val-todynamic) | `document -> (node_payload, edge_payload) GraphDynamic.t` |
| val | [`toDynamicWithLimits`](../sig/GEXF.md#val-todynamicwithlimits) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> document -> (node_payload, edge_payload) GraphDynamic.t` |
| val | [`toGraph`](../sig/GEXF.md#val-tograph) | `document -> {graph : (node_payload, edge_payload) Graph.t, hierarchy : GraphHierarchy.t, nodeIds : (string * int) list}` |
| val | [`toGraphWithLimits`](../sig/GEXF.md#val-tographwithlimits) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> document -> {graph : (node_payload, edge_payload) Graph.t, hierarchy : GraphHierarchy.t, nodeIds : (string * int) list}` |

---

<sub>Generated by runedoc from lib/graphio/gexf.sml; do not edit.</sub>
