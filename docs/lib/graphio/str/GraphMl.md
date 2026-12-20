# structure GraphMl

[Graph Formats](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **GraphMl**

|  |  |
| --- | --- |
| Signature | [`GRAPH_ML`](../sig/GRAPH_ML.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/graphio/graphml.sml](../../../../lib/graphio/graphml.sml) |

## Synopsis

```sml
structure GraphMl :> GRAPH_ML
```

W3C GraphML 1.0/1.1 reader, writer, typed key resolver, compound hierarchy
extractor, and lossless extension preservation (e.g. yFiles).

## Members

What each means is on [`GRAPH_ML`](../sig/GRAPH_ML.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`attr_type`](../sig/GRAPH_ML.md#type-attr_type) | `AttrBoolean` &#124; `AttrInt` &#124; `AttrLong` &#124; `AttrFloat` &#124; `AttrDouble` &#124; `AttrString` |
| type | [`data_entry`](../sig/GRAPH_ML.md#type-data_entry) | `{key : string, value : data_value}` |
| datatype | [`data_value`](../sig/GRAPH_ML.md#type-data_value) | `DataText` &#124; `DataXml` |
| type | [`document`](../sig/GRAPH_ML.md#type-document) | `{data : data_entry list, desc : string option, graphs : graph_def list, keys : key_def list}` |
| type | [`edge_def`](../sig/GRAPH_ML.md#type-edge_def) | `{data : data_entry list, desc : string option, directed : bool option, id : string option, source : string, sourcePort : string option, target : string, targetPort : string option}` |
| datatype | [`edge_dir`](../sig/GRAPH_ML.md#type-edge_dir) | `DefaultDir` &#124; `Directed` &#124; `Undirected` |
| type | [`edge_payload`](../sig/GRAPH_ML.md#type-edge_payload) | `{data : data_entry list, desc : string option, dstPort : string option, mlId : string option, srcPort : string option}` |
| type | [`endpoint_def`](../sig/GRAPH_ML.md#type-endpoint_def) | `{desc : string option, epType : string option, id : string option, node : string, port : string option}` |
| type | [`ext_attr`](../sig/GRAPH_ML.md#type-ext_attr) | `{localName : string, prefix : string option, uri : string option, value : string}` |
| type | [`ext_elem`](../sig/GRAPH_ML.md#type-ext_elem) | `{attrs : ext_attr list, children : ext_node list, localName : string, prefix : string option, uri : string option}` |
| datatype | [`ext_node`](../sig/GRAPH_ML.md#type-ext_node) | `ExtElem` &#124; `ExtText` |
| datatype | [`graph_def`](../sig/GRAPH_ML.md#type-graph_def) | `GraphDef` |
| type | [`hyperedge_def`](../sig/GRAPH_ML.md#type-hyperedge_def) | `{data : data_entry list, desc : string option, endpoints : endpoint_def list, id : string option}` |
| type | [`hyperedge_payload`](../sig/GRAPH_ML.md#type-hyperedge_payload) | `{data : data_entry list, desc : string option, endpoints : endpoint_def list, mlId : string option}` |
| type | [`key_def`](../sig/GRAPH_ML.md#type-key_def) | `{attrName : string, attrType : attr_type, defaultVal : data_value option, domain : key_domain, id : string, yfilesType : string option}` |
| datatype | [`key_domain`](../sig/GRAPH_ML.md#type-key_domain) | `ForAll` &#124; `ForGraphMl` &#124; `ForGraph` &#124; `ForNode` &#124; `ForEdge` &#124; `ForHyperedge` &#124; `ForPort` &#124; `ForEndpoint` |
| datatype | [`node_def`](../sig/GRAPH_ML.md#type-node_def) | `NodeDef` |
| type | [`node_payload`](../sig/GRAPH_ML.md#type-node_payload) | `{data : data_entry list, desc : string option, mlId : string, ports : port_def list}` |
| type | [`port_def`](../sig/GRAPH_ML.md#type-port_def) | `{data : data_entry list, desc : string option, name : string}` |
| val | [`decode`](../sig/GRAPH_ML.md#val-decode) | `string -> document` |
| val | [`decodeFile`](../sig/GRAPH_ML.md#val-decodefile) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> string -> document` |
| val | [`decodeWith`](../sig/GRAPH_ML.md#val-decodewith) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> string -> document` |
| val | [`encode`](../sig/GRAPH_ML.md#val-encode) | `document -> string` |
| val | [`encodeFile`](../sig/GRAPH_ML.md#val-encodefile) | `string -> document -> unit` |
| val | [`encodePretty`](../sig/GRAPH_ML.md#val-encodepretty) | `int -> document -> string` |
| val | [`fromGraph`](../sig/GRAPH_ML.md#val-fromgraph) | `{graph : (node_payload, edge_payload) Graph.t, hierarchy : GraphHierarchy.t option, id : string option, keys : key_def list} -> document` |
| val | [`getBool`](../sig/GRAPH_ML.md#val-getbool) | `key_def list -> data_entry list -> string -> bool option` |
| val | [`getInt`](../sig/GRAPH_ML.md#val-getint) | `key_def list -> data_entry list -> string -> int option` |
| val | [`getReal`](../sig/GRAPH_ML.md#val-getreal) | `key_def list -> data_entry list -> string -> real option` |
| val | [`getString`](../sig/GRAPH_ML.md#val-getstring) | `key_def list -> data_entry list -> string -> string option` |
| val | [`resolveData`](../sig/GRAPH_ML.md#val-resolvedata) | `key_def list -> data_entry list -> string -> data_value option` |
| val | [`toGraph`](../sig/GRAPH_ML.md#val-tograph) | `document -> {clusterMap : (int * string option) list, graph : (node_payload, edge_payload) Graph.t, hierarchy : GraphHierarchy.t, hyperedges : hyperedge_def list, keys : key_def list}` |
| val | [`toGraphWithLimits`](../sig/GRAPH_ML.md#val-tographwithlimits) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> document -> {clusterMap : (int * string option) list, graph : (node_payload, edge_payload) Graph.t, hierarchy : GraphHierarchy.t, hyperedges : hyperedge_def list, keys : key_def list}` |
| val | [`toHypergraph`](../sig/GRAPH_ML.md#val-tohypergraph) | `document -> (node_payload, hyperedge_payload) GraphHyper.t` |

---

<sub>Generated by runedoc from lib/graphio/graphml.sml; do not edit.</sub>
