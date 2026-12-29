# signature GRAPH_STREAM_IO

[Graph Formats](../README.md) &rsaquo; Data formats &rsaquo; **GRAPH_STREAM_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/graphio/graph\_stream\_io\_sig.sml](../../../../lib/graphio/graph_stream_io_sig.sml) |

## Synopsis

```sml
signature GRAPH_STREAM_IO
structure GraphStreamIo :> GRAPH_STREAM_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphStreamIo`](../str/GraphStreamIo.md) | Constant-memory streaming parsers and writers over `lib/io` and `lib/csv` for Matrix Market (.mtx), DIMACS (.gr, .max, .col), Pajek (.net), and CSV/TSV/EdgeList/AdjacencyList. | [lib/graphio/graph\_stream\_io.sml](../../../../lib/graphio/graph_stream_io.sml) |

Constant-memory streaming graph codecs over `lib/io` and `lib/csv`.

Supports Matrix Market (.mtx), DIMACS (.gr, .max, .col), Pajek (.net), and
CSV/TSV/EdgeList/AdjacencyList with pre-allocation bounds enforcement.

## Contents

[Matrix Market (.mtx)](#matrix-market-mtx) &middot;
[DIMACS (.gr, .max, .col)](#dimacs-gr-max-col) &middot;
[Pajek (.net)](#pajek-net) &middot;
[CSV / TSV / EdgeList / AdjacencyList](#csv--tsv--edgelist--adjacencylist)

## Interface

<pre>
signature GRAPH_STREAM_IO =
sig
  datatype <a href="#type-mtx_format">mtx_format</a> = <a href="#con-mtxcoordinate">MtxCoordinate</a> | <a href="#con-mtxarray">MtxArray</a>
  datatype <a href="#type-mtx_field">mtx_field</a> = <a href="#con-mtxreal">MtxReal</a> | <a href="#con-mtxinteger">MtxInteger</a> | <a href="#con-mtxcomplex">MtxComplex</a> | <a href="#con-mtxpattern">MtxPattern</a>
  datatype <a href="#type-mtx_symmetry">mtx_symmetry</a> = <a href="#con-mtxgeneral">MtxGeneral</a> | <a href="#con-mtxsymmetric">MtxSymmetric</a> | <a href="#con-mtxskewsymmetric">MtxSkewSymmetric</a> | <a href="#con-mtxhermitian">MtxHermitian</a>
  type <a href="#type-mtx_header">mtx_header</a> = {
    <a href="#fld-mtx_header.format">format</a> : mtx_format,
    <a href="#fld-mtx_header.field">field</a> : mtx_field,
    <a href="#fld-mtx_header.symmetry">symmetry</a> : mtx_symmetry,
    <a href="#fld-mtx_header.rows">rows</a> : int,
    <a href="#fld-mtx_header.cols">cols</a> : int,
    <a href="#fld-mtx_header.nnz">nnz</a> : int
  }
  datatype <a href="#type-dimacs_kind">dimacs_kind</a> =
      <a href="#con-dimacsshortestpath">DimacsShortestPath</a>
    | <a href="#con-dimacsmaxflow">DimacsMaxFlow</a>
    | <a href="#con-dimacscoloring">DimacsColoring</a>
  type <a href="#type-pajek_node">pajek_node</a> = {
    <a href="#fld-pajek_node.pajekid">pajekId</a> : int,
    <a href="#fld-pajek_node.label">label</a> : string option,
    <a href="#fld-pajek_node.coords">coords</a> : (real * real * real) option
  }
  type <a href="#type-csv_options">csv_options</a> = {
    <a href="#fld-csv_options.delim">delim</a> : char,
    <a href="#fld-csv_options.hasheader">hasHeader</a> : bool,
    <a href="#fld-csv_options.srccol">srcCol</a> : int,
    <a href="#fld-csv_options.dstcol">dstCol</a> : int,
    <a href="#fld-csv_options.weightcol">weightCol</a> : int option,
    <a href="#fld-csv_options.directed">directed</a> : bool
  }
  val <a href="#val-defaultcsvoptions">defaultCsvOptions</a> : csv_options
  val <a href="#val-tsvedgeoptions">tsvEdgeOptions</a> : csv_options
  val <a href="#val-foldmatrixmarket">foldMatrixMarket</a> : GraphIoLimits.limits -&gt; ByteSource.source -&gt; (mtx_header -&gt; 'a) -&gt; (int * int * real * 'a -&gt; 'a) -&gt; 'a
  val <a href="#val-readmatrixmarket">readMatrixMarket</a> : ByteSource.source -&gt; {<a href="#fld-readmatrixmarket.header">header</a> : mtx_header, <a href="#fld-readmatrixmarket.graph">graph</a> : (unit, real) Graph.t}
  val <a href="#val-readmatrixmarketwith">readMatrixMarketWith</a> : GraphIoLimits.limits -&gt; ByteSource.source -&gt; {<a href="#fld-readmatrixmarketwith.header">header</a> : mtx_header, <a href="#fld-readmatrixmarketwith.graph">graph</a> : (unit, real) Graph.t}
  val <a href="#val-writematrixmarket">writeMatrixMarket</a> : ByteSink.sink * mtx_header * ('n, real) Graph.t -&gt; unit
  val <a href="#val-folddimacs">foldDimacs</a> : GraphIoLimits.limits -&gt; ByteSource.source -&gt;
    (dimacs_kind * int * int -&gt; 'a) -&gt;
    (int * string * 'a -&gt; 'a) -&gt;
    (int * int * real * 'a -&gt; 'a) -&gt; 'a
  val <a href="#val-readdimacs">readDimacs</a> : ByteSource.source -&gt; {
    <a href="#fld-readdimacs.kind">kind</a> : dimacs_kind,
    <a href="#fld-readdimacs.graph">graph</a> : (unit, real) Graph.t,
    <a href="#fld-readdimacs.sourcenode">sourceNode</a> : int option,
    <a href="#fld-readdimacs.sinknode">sinkNode</a> : int option
  }
  val <a href="#val-readdimacswith">readDimacsWith</a> : GraphIoLimits.limits -&gt; ByteSource.source -&gt; {
    <a href="#fld-readdimacswith.kind">kind</a> : dimacs_kind,
    <a href="#fld-readdimacswith.graph">graph</a> : (unit, real) Graph.t,
    <a href="#fld-readdimacswith.sourcenode">sourceNode</a> : int option,
    <a href="#fld-readdimacswith.sinknode">sinkNode</a> : int option
  }
  val <a href="#val-writedimacs">writeDimacs</a> : ByteSink.sink * dimacs_kind * {
    <a href="#fld-writedimacs.sourcenode">sourceNode</a> : int option,
    <a href="#fld-writedimacs.sinknode">sinkNode</a> : int option,
    <a href="#fld-writedimacs.graph">graph</a> : ('n, real) Graph.t
  } -&gt; unit
  val <a href="#val-foldpajek">foldPajek</a> : GraphIoLimits.limits -&gt; ByteSource.source -&gt;
    (int * 'a -&gt; 'a) -&gt;
    (pajek_node * 'a -&gt; 'a) -&gt;
    (int * int * real * bool * 'a -&gt; 'a) -&gt;
    'a -&gt; 'a
  val <a href="#val-readpajek">readPajek</a> : ByteSource.source -&gt; (pajek_node, real) Graph.t
  val <a href="#val-readpajekwith">readPajekWith</a> : GraphIoLimits.limits -&gt; ByteSource.source -&gt; (pajek_node, real) Graph.t
  val <a href="#val-writepajek">writePajek</a> : ByteSink.sink * (pajek_node, real) Graph.t -&gt; unit
  val <a href="#val-foldcsvedges">foldCsvEdges</a> : GraphIoLimits.limits -&gt; csv_options -&gt; ByteSource.source -&gt; (string * string * real * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-readcsvedges">readCsvEdges</a> : GraphIoLimits.limits -&gt; csv_options -&gt; ByteSource.source -&gt; (string, real) Graph.t
  val <a href="#val-writecsvedges">writeCsvEdges</a> : csv_options -&gt; ByteSink.sink * (string, real) Graph.t -&gt; unit
  val <a href="#val-foldedgelist">foldEdgeList</a> : GraphIoLimits.limits -&gt; ByteSource.source -&gt; (string * string * real * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-readedgelist">readEdgeList</a> : GraphIoLimits.limits -&gt; GraphCsr.direction -&gt; ByteSource.source -&gt; (string, real) Graph.t
  val <a href="#val-writeedgelist">writeEdgeList</a> : ByteSink.sink * ('n -&gt; string) * ('e -&gt; real option) * ('n, 'e) Graph.t -&gt; unit
  val <a href="#val-foldadjlist">foldAdjList</a> : GraphIoLimits.limits -&gt; ByteSource.source -&gt; (string * string list * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-readadjlist">readAdjList</a> : GraphIoLimits.limits -&gt; GraphCsr.direction -&gt; ByteSource.source -&gt; (string, unit) Graph.t
  val <a href="#val-writeadjlist">writeAdjList</a> : ByteSink.sink * ('n -&gt; string) * ('n, 'e) Graph.t -&gt; unit
end
</pre>

### <a name="type-mtx_format"></a>`mtx_format`

```sml
datatype mtx_format = MtxCoordinate | MtxArray
```

Matrix Market coordinate or dense array representation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mtxcoordinate"></a>`MtxCoordinate` |  |  |
| <a name="con-mtxarray"></a>`MtxArray` |  |  |

### <a name="type-mtx_field"></a>`mtx_field`

```sml
datatype mtx_field = MtxReal | MtxInteger | MtxComplex | MtxPattern
```

Matrix Market scalar field type.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mtxreal"></a>`MtxReal` |  |  |
| <a name="con-mtxinteger"></a>`MtxInteger` |  |  |
| <a name="con-mtxcomplex"></a>`MtxComplex` |  |  |
| <a name="con-mtxpattern"></a>`MtxPattern` |  |  |

### <a name="type-mtx_symmetry"></a>`mtx_symmetry`

```sml
datatype mtx_symmetry = MtxGeneral | MtxSymmetric | MtxSkewSymmetric | MtxHermitian
```

Matrix Market structural symmetry.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mtxgeneral"></a>`MtxGeneral` |  |  |
| <a name="con-mtxsymmetric"></a>`MtxSymmetric` |  |  |
| <a name="con-mtxskewsymmetric"></a>`MtxSkewSymmetric` |  |  |
| <a name="con-mtxhermitian"></a>`MtxHermitian` |  |  |

### <a name="type-mtx_header"></a>`mtx_header`

```sml
type mtx_header = {
  format : mtx_format,
  field : mtx_field,
  symmetry : mtx_symmetry,
  rows : int,
  cols : int,
  nnz : int
}
```

Parsed `%%MatrixMarket` header banner and dimensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mtx_header.format"></a>`format` | `mtx_format` |  |
| <a name="fld-mtx_header.field"></a>`field` | `mtx_field` |  |
| <a name="fld-mtx_header.symmetry"></a>`symmetry` | `mtx_symmetry` |  |
| <a name="fld-mtx_header.rows"></a>`rows` | `int` |  |
| <a name="fld-mtx_header.cols"></a>`cols` | `int` |  |
| <a name="fld-mtx_header.nnz"></a>`nnz` | `int` |  |

### <a name="type-dimacs_kind"></a>`dimacs_kind`

```sml
datatype dimacs_kind =
    DimacsShortestPath
  | DimacsMaxFlow
  | DimacsColoring
```

DIMACS problem classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dimacsshortestpath"></a>`DimacsShortestPath` |  | `p sp n m` with `a u v w` arcs. |
| <a name="con-dimacsmaxflow"></a>`DimacsMaxFlow` |  | `p max n m` with `n u s\|t` and `a u v cap`. |
| <a name="con-dimacscoloring"></a>`DimacsColoring` |  | `p edge n m` / `p col n m` with `e u v` undirected edges. |

### <a name="type-pajek_node"></a>`pajek_node`

```sml
type pajek_node = {
  pajekId : int,
  label : string option,
  coords : (real * real * real) option
}
```

Pajek vertex metadata (`*Vertices`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pajek_node.pajekid"></a>`pajekId` | `int` |  |
| <a name="fld-pajek_node.label"></a>`label` | `string option` |  |
| <a name="fld-pajek_node.coords"></a>`coords` | `(real * real * real) option` |  |

### <a name="type-csv_options"></a>`csv_options`

```sml
type csv_options = {
  delim : char,
  hasHeader : bool,
  srcCol : int,
  dstCol : int,
  weightCol : int option,
  directed : bool
}
```

Options for streaming CSV/TSV edge-list ingestion and emission.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csv_options.delim"></a>`delim` | `char` |  |
| <a name="fld-csv_options.hasheader"></a>`hasHeader` | `bool` |  |
| <a name="fld-csv_options.srccol"></a>`srcCol` | `int` |  |
| <a name="fld-csv_options.dstcol"></a>`dstCol` | `int` |  |
| <a name="fld-csv_options.weightcol"></a>`weightCol` | `int option` |  |
| <a name="fld-csv_options.directed"></a>`directed` | `bool` |  |

### <a name="val-defaultcsvoptions"></a>`defaultCsvOptions`

```sml
val defaultCsvOptions : csv_options
```

Default comma-separated edge-list options (`srcCol = 0`, `dstCol = 1`, `weightCol = SOME 2`).

### <a name="val-tsvedgeoptions"></a>`tsvEdgeOptions`

```sml
val tsvEdgeOptions : csv_options
```

Tab-separated edge-list options (`delim = #"\t"`).

## Matrix Market (.mtx)

### <a name="val-foldmatrixmarket"></a>`foldMatrixMarket`

```sml
val foldMatrixMarket : GraphIoLimits.limits -> ByteSource.source -> (mtx_header -> 'a) -> (int * int * real * 'a -> 'a) -> 'a
```

`foldMatrixMarket lim src onHeader onEntry` streams `.mtx` entries in constant memory, validating dimensions against `lim` before calling `onHeader`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed headers, entries, or limit violations.

### <a name="val-readmatrixmarket"></a>`readMatrixMarket`

```sml
val readMatrixMarket : ByteSource.source -> {header : mtx_header, graph : (unit, real) Graph.t}
```

`readMatrixMarket src` reads a Matrix Market `.mtx` stream into a [`Graph.t`](../../graph/sig/GRAPH.md#type-t) using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readmatrixmarket.header"></a>`header` | `mtx_header` |  |
| <a name="fld-readmatrixmarket.graph"></a>`graph` | `(unit, real) Graph.t` |  |

### <a name="val-readmatrixmarketwith"></a>`readMatrixMarketWith`

```sml
val readMatrixMarketWith : GraphIoLimits.limits -> ByteSource.source -> {header : mtx_header, graph : (unit, real) Graph.t}
```

`readMatrixMarketWith lim src` reads a Matrix Market `.mtx` stream enforcing `lim` prior to allocation.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readmatrixmarketwith.header"></a>`header` | `mtx_header` |  |
| <a name="fld-readmatrixmarketwith.graph"></a>`graph` | `(unit, real) Graph.t` |  |

### <a name="val-writematrixmarket"></a>`writeMatrixMarket`

```sml
val writeMatrixMarket : ByteSink.sink * mtx_header * ('n, real) Graph.t -> unit
```

`writeMatrixMarket (sink, hdr, g)` writes `g` as a Matrix Market `.mtx` stream to `sink`.

## DIMACS (.gr, .max, .col)

### <a name="val-folddimacs"></a>`foldDimacs`

```sml
val foldDimacs : GraphIoLimits.limits -> ByteSource.source ->
  (dimacs_kind * int * int -> 'a) ->
  (int * string * 'a -> 'a) ->
  (int * int * real * 'a -> 'a) -> 'a
```

`foldDimacs lim src onProblem onNodeRole onArc` streams DIMACS records in constant memory, checking `n` and `m` against `lim` on the `p` line.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed records or limit violations.

### <a name="val-readdimacs"></a>`readDimacs`

```sml
val readDimacs : ByteSource.source -> {
  kind : dimacs_kind,
  graph : (unit, real) Graph.t,
  sourceNode : int option,
  sinkNode : int option
}
```

`readDimacs src` reads a DIMACS `.gr`, `.max`, or `.col` stream using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readdimacs.kind"></a>`kind` | `dimacs_kind` |  |
| <a name="fld-readdimacs.graph"></a>`graph` | `(unit, real) Graph.t` |  |
| <a name="fld-readdimacs.sourcenode"></a>`sourceNode` | `int option` |  |
| <a name="fld-readdimacs.sinknode"></a>`sinkNode` | `int option` |  |

### <a name="val-readdimacswith"></a>`readDimacsWith`

```sml
val readDimacsWith : GraphIoLimits.limits -> ByteSource.source -> {
  kind : dimacs_kind,
  graph : (unit, real) Graph.t,
  sourceNode : int option,
  sinkNode : int option
}
```

`readDimacsWith lim src` reads a DIMACS stream enforcing `lim` prior to allocation.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readdimacswith.kind"></a>`kind` | `dimacs_kind` |  |
| <a name="fld-readdimacswith.graph"></a>`graph` | `(unit, real) Graph.t` |  |
| <a name="fld-readdimacswith.sourcenode"></a>`sourceNode` | `int option` |  |
| <a name="fld-readdimacswith.sinknode"></a>`sinkNode` | `int option` |  |

### <a name="val-writedimacs"></a>`writeDimacs`

```sml
val writeDimacs : ByteSink.sink * dimacs_kind * {
  sourceNode : int option,
  sinkNode : int option,
  graph : ('n, real) Graph.t
} -> unit
```

`writeDimacs (sink, kind, spec)` writes a DIMACS `.gr`, `.max`, or `.col` graph to `sink`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writedimacs.sourcenode"></a>`sourceNode` | `int option` |  |
| <a name="fld-writedimacs.sinknode"></a>`sinkNode` | `int option` |  |
| <a name="fld-writedimacs.graph"></a>`graph` | `('n, real) Graph.t` |  |

## Pajek (.net)

### <a name="val-foldpajek"></a>`foldPajek`

```sml
val foldPajek : GraphIoLimits.limits -> ByteSource.source ->
  (int * 'a -> 'a) ->
  (pajek_node * 'a -> 'a) ->
  (int * int * real * bool * 'a -> 'a) ->
  'a -> 'a
```

`foldPajek lim src onVerts onNode onEdge init` streams a Pajek `.net` file in constant memory.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed records or limit violations.

### <a name="val-readpajek"></a>`readPajek`

```sml
val readPajek : ByteSource.source -> (pajek_node, real) Graph.t
```

`readPajek src` reads a Pajek `.net` stream using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

### <a name="val-readpajekwith"></a>`readPajekWith`

```sml
val readPajekWith : GraphIoLimits.limits -> ByteSource.source -> (pajek_node, real) Graph.t
```

`readPajekWith lim src` reads a Pajek `.net` stream enforcing `lim` prior to allocation.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

### <a name="val-writepajek"></a>`writePajek`

```sml
val writePajek : ByteSink.sink * (pajek_node, real) Graph.t -> unit
```

`writePajek (sink, g)` writes `g` in Pajek `.net` format to `sink`.

## CSV / TSV / EdgeList / AdjacencyList

### <a name="val-foldcsvedges"></a>`foldCsvEdges`

```sml
val foldCsvEdges : GraphIoLimits.limits -> csv_options -> ByteSource.source -> (string * string * real * 'a -> 'a) -> 'a -> 'a
```

`foldCsvEdges lim opts src f init` streams edge rows over [`CsvStream`](../../csv/str/CsvStream.md) in constant memory.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed CSV rows, missing columns, or limit violations.

### <a name="val-readcsvedges"></a>`readCsvEdges`

```sml
val readCsvEdges : GraphIoLimits.limits -> csv_options -> ByteSource.source -> (string, real) Graph.t
```

`readCsvEdges lim opts src` reads a CSV/TSV edge list into a [`Graph.t`](../../graph/sig/GRAPH.md#type-t) enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

### <a name="val-writecsvedges"></a>`writeCsvEdges`

```sml
val writeCsvEdges : csv_options -> ByteSink.sink * (string, real) Graph.t -> unit
```

`writeCsvEdges opts (sink, g)` writes `g` as an RFC 4180 CSV/TSV edge list via [`CsvStream`](../../csv/str/CsvStream.md).

### <a name="val-foldedgelist"></a>`foldEdgeList`

```sml
val foldEdgeList : GraphIoLimits.limits -> ByteSource.source -> (string * string * real * 'a -> 'a) -> 'a -> 'a
```

`foldEdgeList lim src f init` streams whitespace/tab/comma-delimited `src dst [weight]` lines in constant memory.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed lines or limit violations.

### <a name="val-readedgelist"></a>`readEdgeList`

```sml
val readEdgeList : GraphIoLimits.limits -> GraphCsr.direction -> ByteSource.source -> (string, real) Graph.t
```

`readEdgeList lim dir src` reads an edge-list stream into a [`Graph.t`](../../graph/sig/GRAPH.md#type-t) enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

### <a name="val-writeedgelist"></a>`writeEdgeList`

```sml
val writeEdgeList : ByteSink.sink * ('n -> string) * ('e -> real option) * ('n, 'e) Graph.t -> unit
```

`writeEdgeList (sink, nodeLabel, edgeWeight, g)` writes `g` as a plain edge list to `sink`.

### <a name="val-foldadjlist"></a>`foldAdjList`

```sml
val foldAdjList : GraphIoLimits.limits -> ByteSource.source -> (string * string list * 'a -> 'a) -> 'a -> 'a
```

`foldAdjList lim src f init` streams `node: nbr1 nbr2 ...` or `node nbr1 nbr2 ...` lines in constant memory.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed lines or limit violations.

### <a name="val-readadjlist"></a>`readAdjList`

```sml
val readAdjList : GraphIoLimits.limits -> GraphCsr.direction -> ByteSource.source -> (string, unit) Graph.t
```

`readAdjList lim dir src` reads an adjacency-list stream into a [`Graph.t`](../../graph/sig/GRAPH.md#type-t) enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

### <a name="val-writeadjlist"></a>`writeAdjList`

```sml
val writeAdjList : ByteSink.sink * ('n -> string) * ('n, 'e) Graph.t -> unit
```

`writeAdjList (sink, nodeLabel, g)` writes `g` in `node: nbr1 nbr2` adjacency-list format to `sink`.

---

<sub>Generated by runedoc from lib/graphio/graph\_stream\_io\_sig.sml; do not edit.</sub>
