# signature GRAPH6

[Graph Formats](../README.md) &rsaquo; Data formats &rsaquo; **GRAPH6**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/graphio/graph6\_sig.sml](../../../../lib/graphio/graph6_sig.sml) |

## Synopsis

```sml
signature GRAPH6
structure Graph6 :> GRAPH6
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Graph6`](../str/Graph6.md) | McKay Graph6, Sparse6, and Digraph6 single-graph and streaming multi-graph codecs with strict header validation prior to allocation. | [lib/graphio/graph6.sml](../../../../lib/graphio/graph6.sml) |

McKay Graph6, Sparse6, and Digraph6 single-graph and streaming multi-graph
codecs with strict header validation prior to allocation.

## Contents

[Single-Graph Decoding &amp; Encoding](#single-graph-decoding--encoding) &middot;
[Streaming Multi-Graph Reader &amp; Writer](#streaming-multi-graph-reader--writer)

## Interface

<pre>
signature GRAPH6 =
sig
  datatype <a href="#type-format">format</a> =
      <a href="#con-formatgraph6">FormatGraph6</a>
    | <a href="#con-formatsparse6">FormatSparse6</a>
    | <a href="#con-formatdigraph6">FormatDigraph6</a>
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-decodegraph6">decodeGraph6</a> : string -&gt; (unit, unit) Graph.t
  val <a href="#val-decodegraph6with">decodeGraph6With</a> : GraphIoLimits.limits -&gt; string -&gt; (unit, unit) Graph.t
  val <a href="#val-decodesparse6">decodeSparse6</a> : string -&gt; (unit, unit) Graph.t
  val <a href="#val-decodesparse6with">decodeSparse6With</a> : GraphIoLimits.limits -&gt; string -&gt; (unit, unit) Graph.t
  val <a href="#val-decodedigraph6">decodeDigraph6</a> : string -&gt; (unit, unit) Graph.t
  val <a href="#val-decodedigraph6with">decodeDigraph6With</a> : GraphIoLimits.limits -&gt; string -&gt; (unit, unit) Graph.t
  val <a href="#val-decodeauto">decodeAuto</a> : string -&gt; (unit, unit) Graph.t
  val <a href="#val-decodeautowith">decodeAutoWith</a> : GraphIoLimits.limits -&gt; string -&gt; (unit, unit) Graph.t
  val <a href="#val-encodegraph6">encodeGraph6</a> : ('n, 'e) Graph.t -&gt; string
  val <a href="#val-encodesparse6">encodeSparse6</a> : ('n, 'e) Graph.t -&gt; string
  val <a href="#val-encodedigraph6">encodeDigraph6</a> : ('n, 'e) Graph.t -&gt; string
  val <a href="#val-encode">encode</a> : format * ('n, 'e) Graph.t -&gt; string
  val <a href="#val-readerfromsource">readerFromSource</a> : GraphIoLimits.limits -&gt; ByteSource.source -&gt; reader
  val <a href="#val-readerfromstring">readerFromString</a> : GraphIoLimits.limits -&gt; string -&gt; reader
  val <a href="#val-readerfromfile">readerFromFile</a> : GraphIoLimits.limits -&gt; string -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; (unit, unit) Graph.t option
  val <a href="#val-fold">fold</a> : ((unit, unit) Graph.t * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-writertosink">writerToSink</a> : {<a href="#fld-writertosink.format">format</a> : format, <a href="#fld-writertosink.writeheader">writeHeader</a> : bool} -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writegraph">writeGraph</a> : writer * ('n, 'e) Graph.t -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-format"></a>`format`

```sml
datatype format =
    FormatGraph6
  | FormatSparse6
  | FormatDigraph6
```

McKay ASCII-packed graph encoding format.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-formatgraph6"></a>`FormatGraph6` |  | Simple undirected graphs (`>>graph6<<`). |
| <a name="con-formatsparse6"></a>`FormatSparse6` |  | Sparse undirected multigraphs with optional self-loops (`:`). |
| <a name="con-formatdigraph6"></a>`FormatDigraph6` |  | Directed graphs with optional self-loops (`&`). |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Constant-memory streaming multi-graph reader (one graph per line).

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Streaming multi-graph writer.

## Single-Graph Decoding &amp; Encoding

### <a name="val-decodegraph6"></a>`decodeGraph6`

```sml
val decodeGraph6 : string -> (unit, unit) Graph.t
```

`decodeGraph6 text` parses a single Graph6 line using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed headers, length mismatch, or limit violations.

**Example** `Graph.nodeCount (decodeGraph6 "Bw") = 3 andalso Graph.edgeCount (decodeGraph6 "Bw") = 3`

### <a name="val-decodegraph6with"></a>`decodeGraph6With`

```sml
val decodeGraph6With : GraphIoLimits.limits -> string -> (unit, unit) Graph.t
```

`decodeGraph6With lim text` parses a single Graph6 line validating `n` and payload length against `lim` before allocation.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid input or limit overflow.

### <a name="val-decodesparse6"></a>`decodeSparse6`

```sml
val decodeSparse6 : string -> (unit, unit) Graph.t
```

`decodeSparse6 text` parses a single Sparse6 line using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed headers or limit violations.

**Example** `Graph.nodeCount (decodeSparse6 ":Fa@x^") = 7`

### <a name="val-decodesparse6with"></a>`decodeSparse6With`

```sml
val decodeSparse6With : GraphIoLimits.limits -> string -> (unit, unit) Graph.t
```

`decodeSparse6With lim text` parses a single Sparse6 line validating `n` against `lim` before allocation.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid input or limit overflow.

### <a name="val-decodedigraph6"></a>`decodeDigraph6`

```sml
val decodeDigraph6 : string -> (unit, unit) Graph.t
```

`decodeDigraph6 text` parses a single Digraph6 line using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed headers, length mismatch, or limit violations.

**Example** `Graph.direction (decodeDigraph6 "&AO") = GraphCsr.Directed`

### <a name="val-decodedigraph6with"></a>`decodeDigraph6With`

```sml
val decodeDigraph6With : GraphIoLimits.limits -> string -> (unit, unit) Graph.t
```

`decodeDigraph6With lim text` parses a single Digraph6 line validating `n` and payload length against `lim` before allocation.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid input or limit overflow.

### <a name="val-decodeauto"></a>`decodeAuto`

```sml
val decodeAuto : string -> (unit, unit) Graph.t
```

`decodeAuto text` detects [`FormatGraph6`](#con-formatgraph6), [`FormatSparse6`](#con-formatsparse6), or [`FormatDigraph6`](#con-formatdigraph6) and decodes `text`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed input or limit overflow.

### <a name="val-decodeautowith"></a>`decodeAutoWith`

```sml
val decodeAutoWith : GraphIoLimits.limits -> string -> (unit, unit) Graph.t
```

`decodeAutoWith lim text` detects the format and decodes `text` enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed input or limit overflow.

### <a name="val-encodegraph6"></a>`encodeGraph6`

```sml
val encodeGraph6 : ('n, 'e) Graph.t -> string
```

`encodeGraph6 g` encodes simple undirected graph `g` as a Graph6 string.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) with `ValidationError` if `g` is directed, has self-loops, or has parallel edges.

**Example** `encodeGraph6 (Graph.fromEdges GraphCsr.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ()), (0, 2, ())]}) = "Bw"`

### <a name="val-encodesparse6"></a>`encodeSparse6`

```sml
val encodeSparse6 : ('n, 'e) Graph.t -> string
```

`encodeSparse6 g` encodes undirected graph `g` (including multiedges and self-loops) as a Sparse6 string.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) with `ValidationError` if `g` is not `Undirected`.

### <a name="val-encodedigraph6"></a>`encodeDigraph6`

```sml
val encodeDigraph6 : ('n, 'e) Graph.t -> string
```

`encodeDigraph6 g` encodes directed graph `g` as a Digraph6 string.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) with `ValidationError` if `g` is `Undirected`.

### <a name="val-encode"></a>`encode`

```sml
val encode : format * ('n, 'e) Graph.t -> string
```

`encode (fmt, g)` encodes `g` using `fmt`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on incompatible graph direction or properties.

## Streaming Multi-Graph Reader &amp; Writer

### <a name="val-readerfromsource"></a>`readerFromSource`

```sml
val readerFromSource : GraphIoLimits.limits -> ByteSource.source -> reader
```

`readerFromSource lim src` creates a streaming multi-graph reader over `src` enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) if `lim` is invalid.

### <a name="val-readerfromstring"></a>`readerFromString`

```sml
val readerFromString : GraphIoLimits.limits -> string -> reader
```

`readerFromString lim text` creates a streaming multi-graph reader over `text` enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) if `lim` is invalid.

### <a name="val-readerfromfile"></a>`readerFromFile`

```sml
val readerFromFile : GraphIoLimits.limits -> string -> reader
```

`readerFromFile lim path` opens `path` for constant-memory streaming multi-graph decoding.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid limits or file open failure.

### <a name="val-next"></a>`next`

```sml
val next : reader -> (unit, unit) Graph.t option
```

`next r` decodes the next graph line from `r`, or `NONE` at EOF.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax or limit errors.

### <a name="val-fold"></a>`fold`

```sml
val fold : ((unit, unit) Graph.t * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds all remaining graphs from `r` in constant memory.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` releases any underlying stream held by `r`.

### <a name="val-writertosink"></a>`writerToSink`

```sml
val writerToSink : {format : format, writeHeader : bool} -> ByteSink.sink -> writer
```

`writerToSink {format, writeHeader} sink` creates a streaming multi-graph writer over `sink`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writertosink.format"></a>`format` | `format` |  |
| <a name="fld-writertosink.writeheader"></a>`writeHeader` | `bool` |  |

### <a name="val-writegraph"></a>`writeGraph`

```sml
val writeGraph : writer * ('n, 'e) Graph.t -> unit
```

`writeGraph (w, g)` encodes and writes `g` followed by a newline to `w`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) if `g` is incompatible with the writer's format.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` flushes `w`.

---

<sub>Generated by runedoc from lib/graphio/graph6\_sig.sml; do not edit.</sub>
