# structure GraphStreamIo

[Graph Formats](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **GraphStreamIo**

|  |  |
| --- | --- |
| Signature | [`GRAPH_STREAM_IO`](../sig/GRAPH_STREAM_IO.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/graphio/graph\_stream\_io.sml](../../../../lib/graphio/graph_stream_io.sml) |

## Synopsis

```sml
structure GraphStreamIo :> GRAPH_STREAM_IO
```

Constant-memory streaming parsers and writers over `lib/io` and `lib/csv`
for Matrix Market (.mtx), DIMACS (.gr, .max, .col), Pajek (.net), and
CSV/TSV/EdgeList/AdjacencyList.

## Members

What each means is on [`GRAPH_STREAM_IO`](../sig/GRAPH_STREAM_IO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`csv_options`](../sig/GRAPH_STREAM_IO.md#type-csv_options) | `{delim : char, directed : bool, dstCol : int, hasHeader : bool, srcCol : int, weightCol : int option}` |
| datatype | [`dimacs_kind`](../sig/GRAPH_STREAM_IO.md#type-dimacs_kind) | `DimacsShortestPath` &#124; `DimacsMaxFlow` &#124; `DimacsColoring` |
| datatype | [`mtx_field`](../sig/GRAPH_STREAM_IO.md#type-mtx_field) | `MtxReal` &#124; `MtxInteger` &#124; `MtxComplex` &#124; `MtxPattern` |
| datatype | [`mtx_format`](../sig/GRAPH_STREAM_IO.md#type-mtx_format) | `MtxCoordinate` &#124; `MtxArray` |
| type | [`mtx_header`](../sig/GRAPH_STREAM_IO.md#type-mtx_header) | `{cols : int, field : mtx_field, format : mtx_format, nnz : int, rows : int, symmetry : mtx_symmetry}` |
| datatype | [`mtx_symmetry`](../sig/GRAPH_STREAM_IO.md#type-mtx_symmetry) | `MtxGeneral` &#124; `MtxSymmetric` &#124; `MtxSkewSymmetric` &#124; `MtxHermitian` |
| type | [`pajek_node`](../sig/GRAPH_STREAM_IO.md#type-pajek_node) | `{coords : (real * real * real) option, label : string option, pajekId : int}` |
| val | [`defaultCsvOptions`](../sig/GRAPH_STREAM_IO.md#val-defaultcsvoptions) | `csv_options` |
| val | [`foldAdjList`](../sig/GRAPH_STREAM_IO.md#val-foldadjlist) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> ByteSource.source -> (string * string list * 'a -> 'a) -> 'a -> 'a` |
| val | [`foldCsvEdges`](../sig/GRAPH_STREAM_IO.md#val-foldcsvedges) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> csv_options -> ByteSource.source -> (string * string * real * 'a -> 'a) -> 'a -> 'a` |
| val | [`foldDimacs`](../sig/GRAPH_STREAM_IO.md#val-folddimacs) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> ByteSource.source -> (dimacs_kind * int * int -> 'a) -> (int * string * 'a -> 'a) -> (int * int * real * 'a -> 'a) -> 'a` |
| val | [`foldEdgeList`](../sig/GRAPH_STREAM_IO.md#val-foldedgelist) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> ByteSource.source -> (string * string * real * 'a -> 'a) -> 'a -> 'a` |
| val | [`foldMatrixMarket`](../sig/GRAPH_STREAM_IO.md#val-foldmatrixmarket) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> ByteSource.source -> (mtx_header -> 'a) -> (int * int * real * 'a -> 'a) -> 'a` |
| val | [`foldPajek`](../sig/GRAPH_STREAM_IO.md#val-foldpajek) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> ByteSource.source -> (int * 'a -> 'a) -> (pajek_node * 'a -> 'a) -> (int * int * real * bool * 'a -> 'a) -> 'a -> 'a` |
| val | [`readAdjList`](../sig/GRAPH_STREAM_IO.md#val-readadjlist) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> Graph.direction -> ByteSource.source -> (string, unit) Graph.t` |
| val | [`readCsvEdges`](../sig/GRAPH_STREAM_IO.md#val-readcsvedges) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> csv_options -> ByteSource.source -> (string, real) Graph.t` |
| val | [`readDimacs`](../sig/GRAPH_STREAM_IO.md#val-readdimacs) | `ByteSource.source -> {graph : (unit, real) Graph.t, kind : dimacs_kind, sinkNode : int option, sourceNode : int option}` |
| val | [`readDimacsWith`](../sig/GRAPH_STREAM_IO.md#val-readdimacswith) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> ByteSource.source -> {graph : (unit, real) Graph.t, kind : dimacs_kind, sinkNode : int option, sourceNode : int option}` |
| val | [`readEdgeList`](../sig/GRAPH_STREAM_IO.md#val-readedgelist) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> Graph.direction -> ByteSource.source -> (string, real) Graph.t` |
| val | [`readMatrixMarket`](../sig/GRAPH_STREAM_IO.md#val-readmatrixmarket) | `ByteSource.source -> {graph : (unit, real) Graph.t, header : mtx_header}` |
| val | [`readMatrixMarketWith`](../sig/GRAPH_STREAM_IO.md#val-readmatrixmarketwith) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> ByteSource.source -> {graph : (unit, real) Graph.t, header : mtx_header}` |
| val | [`readPajek`](../sig/GRAPH_STREAM_IO.md#val-readpajek) | `ByteSource.source -> (pajek_node, real) Graph.t` |
| val | [`readPajekWith`](../sig/GRAPH_STREAM_IO.md#val-readpajekwith) | `{maxAttrCount : int, maxDepth : int, maxEdges : int, maxNodes : int, maxXmlBytes : int} -> ByteSource.source -> (pajek_node, real) Graph.t` |
| val | [`tsvEdgeOptions`](../sig/GRAPH_STREAM_IO.md#val-tsvedgeoptions) | `csv_options` |
| val | [`writeAdjList`](../sig/GRAPH_STREAM_IO.md#val-writeadjlist) | `ByteSink.sink * ('a -> string) * ('a, 'b) Graph.t -> unit` |
| val | [`writeCsvEdges`](../sig/GRAPH_STREAM_IO.md#val-writecsvedges) | `csv_options -> ByteSink.sink * (string, real) Graph.t -> unit` |
| val | [`writeDimacs`](../sig/GRAPH_STREAM_IO.md#val-writedimacs) | `ByteSink.sink * dimacs_kind * {graph : ('a, real) Graph.t, sinkNode : int option, sourceNode : int option} -> unit` |
| val | [`writeEdgeList`](../sig/GRAPH_STREAM_IO.md#val-writeedgelist) | `ByteSink.sink * ('a -> string) * ('b -> real option) * ('a, 'b) Graph.t -> unit` |
| val | [`writeMatrixMarket`](../sig/GRAPH_STREAM_IO.md#val-writematrixmarket) | `ByteSink.sink * mtx_header * ('a, real) Graph.t -> unit` |
| val | [`writePajek`](../sig/GRAPH_STREAM_IO.md#val-writepajek) | `ByteSink.sink * (pajek_node, real) Graph.t -> unit` |

---

<sub>Generated by runedoc from lib/graphio/graph\_stream\_io.sml; do not edit.</sub>
