# signature GML

[Graph Formats](../README.md) &rsaquo; Data formats &rsaquo; **GML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/graphio/gml\_sig.sml](../../../../lib/graphio/gml_sig.sml) |

## Synopsis

```sml
signature GML
structure Gml :> GML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Gml`](../str/Gml.md) | GML (Graph Modeling Language) iterative depth-capped lexer, parser, AST, `lib/pretty` serializer, and `Graph.t` converter. | [lib/graphio/gml.sml](../../../../lib/graphio/gml.sml) |

GML (Graph Modeling Language) iterative depth-capped lexer, parser, AST,
`lib/pretty` serializer, and [`Graph.t`](../../graph/sig/GRAPH.md#type-t) converter.

## Contents

[Decoding &amp; Encoding](#decoding--encoding) &middot;
[AST Query Helpers](#ast-query-helpers) &middot;
[Graph Conversion](#graph-conversion)

## Interface

<pre>
signature GML =
sig
  datatype <a href="#type-value">value</a> =
      <a href="#con-gmlint">GmlInt</a> of IntInf.int
    | <a href="#con-gmlreal">GmlReal</a> of real
    | <a href="#con-gmlstring">GmlString</a> of string
    | <a href="#con-gmllist">GmlList</a> of (string * value) list
  type <a href="#type-document">document</a> = (string * value) list
  type <a href="#type-node_payload">node_payload</a> = {
    <a href="#fld-node_payload.gmlid">gmlId</a> : IntInf.int,
    <a href="#fld-node_payload.label">label</a> : string option,
    <a href="#fld-node_payload.attrs">attrs</a> : (string * value) list
  }
  type <a href="#type-edge_payload">edge_payload</a> = {
    <a href="#fld-edge_payload.label">label</a> : string option,
    <a href="#fld-edge_payload.attrs">attrs</a> : (string * value) list
  }
  val <a href="#val-decode">decode</a> : string -&gt; document
  val <a href="#val-decodewith">decodeWith</a> : GraphIoLimits.limits -&gt; string -&gt; document
  val <a href="#val-decodefile">decodeFile</a> : GraphIoLimits.limits -&gt; string -&gt; document
  val <a href="#val-todoc">toDoc</a> : document -&gt; unit Pretty.doc
  val <a href="#val-encode">encode</a> : document -&gt; string
  val <a href="#val-encodepretty">encodePretty</a> : int -&gt; document -&gt; string
  val <a href="#val-encodefile">encodeFile</a> : string -&gt; document -&gt; unit
  val <a href="#val-findattr">findAttr</a> : string * (string * value) list -&gt; value option
  val <a href="#val-findint">findInt</a> : string * (string * value) list -&gt; IntInf.int option
  val <a href="#val-findreal">findReal</a> : string * (string * value) list -&gt; real option
  val <a href="#val-findstring">findString</a> : string * (string * value) list -&gt; string option
  val <a href="#val-findlist">findList</a> : string * (string * value) list -&gt; (string * value) list option
  val <a href="#val-tograph">toGraph</a> : document -&gt; {
    <a href="#fld-tograph.graph">graph</a> : (node_payload, edge_payload) Graph.t,
    <a href="#fld-tograph.nodeids">nodeIds</a> : (IntInf.int * Graph.node_id) list,
    <a href="#fld-tograph.graphattrs">graphAttrs</a> : (string * value) list
  }
  val <a href="#val-tographwithlimits">toGraphWithLimits</a> : GraphIoLimits.limits -&gt; document -&gt; {
    <a href="#fld-tographwithlimits.graph">graph</a> : (node_payload, edge_payload) Graph.t,
    <a href="#fld-tographwithlimits.nodeids">nodeIds</a> : (IntInf.int * Graph.node_id) list,
    <a href="#fld-tographwithlimits.graphattrs">graphAttrs</a> : (string * value) list
  }
  val <a href="#val-fromgraph">fromGraph</a> : {
    <a href="#fld-fromgraph.graph">graph</a> : (node_payload, edge_payload) Graph.t,
    <a href="#fld-fromgraph.graphattrs">graphAttrs</a> : (string * value) list
  } -&gt; document
end
</pre>

### <a name="type-value"></a>`value`

```sml
datatype value =
    GmlInt of IntInf.int
  | GmlReal of real
  | GmlString of string
  | GmlList of (string * value) list
```

A GML AST value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gmlint"></a>`GmlInt` | `IntInf.int` |  |
| <a name="con-gmlreal"></a>`GmlReal` | `real` |  |
| <a name="con-gmlstring"></a>`GmlString` | `string` |  |
| <a name="con-gmllist"></a>`GmlList` | `(string * value) list` |  |

### <a name="type-document"></a>`document`

```sml
type document = (string * value) list
```

Top-level GML document as an ordered list of key-value pairs.

### <a name="type-node_payload"></a>`node_payload`

```sml
type node_payload = {
  gmlId : IntInf.int,
  label : string option,
  attrs : (string * value) list
}
```

Node payload extracted by [`toGraph`](#val-tograph) preserving `id`, `label`, and extra attributes such as `graphics`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node_payload.gmlid"></a>`gmlId` | `IntInf.int` |  |
| <a name="fld-node_payload.label"></a>`label` | `string option` |  |
| <a name="fld-node_payload.attrs"></a>`attrs` | `(string * value) list` |  |

### <a name="type-edge_payload"></a>`edge_payload`

```sml
type edge_payload = {
  label : string option,
  attrs : (string * value) list
}
```

Edge payload extracted by [`toGraph`](#val-tograph) preserving `label` and extra attributes such as `graphics`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_payload.label"></a>`label` | `string option` |  |
| <a name="fld-edge_payload.attrs"></a>`attrs` | `(string * value) list` |  |

## Decoding &amp; Encoding

### <a name="val-decode"></a>`decode`

```sml
val decode : string -> document
```

`decode text` parses a GML document using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

**Example** `length (decode "graph [ node [ id 1 ] ]") = 1`

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : GraphIoLimits.limits -> string -> document
```

`decodeWith lim text` parses a GML document enforcing `lim` (iterative, bounded by `#maxDepth lim`).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

### <a name="val-decodefile"></a>`decodeFile`

```sml
val decodeFile : GraphIoLimits.limits -> string -> document
```

`decodeFile lim path` reads and parses a GML file from `path` enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on I/O, syntax, or limit errors.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : document -> unit Pretty.doc
```

`toDoc doc` renders `doc` as a [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc).

### <a name="val-encode"></a>`encode`

```sml
val encode : document -> string
```

`encode doc` serializes `doc` formatted at 80 columns.

### <a name="val-encodepretty"></a>`encodePretty`

```sml
val encodePretty : int -> document -> string
```

`encodePretty width doc` serializes `doc` formatted at `width` columns via `lib/pretty`.

### <a name="val-encodefile"></a>`encodeFile`

```sml
val encodeFile : string -> document -> unit
```

`encodeFile path doc` atomically writes `encode doc` to `path`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on I/O failure.

## AST Query Helpers

### <a name="val-findattr"></a>`findAttr`

```sml
val findAttr : string * (string * value) list -> value option
```

`findAttr (key, kvs)` returns the first value bound to `key` in `kvs`, or `NONE`.

### <a name="val-findint"></a>`findInt`

```sml
val findInt : string * (string * value) list -> IntInf.int option
```

`findInt (key, kvs)` returns the integer bound to `key`, or `NONE`.

### <a name="val-findreal"></a>`findReal`

```sml
val findReal : string * (string * value) list -> real option
```

`findReal (key, kvs)` returns the real (or widened integer) bound to `key`, or `NONE`.

### <a name="val-findstring"></a>`findString`

```sml
val findString : string * (string * value) list -> string option
```

`findString (key, kvs)` returns the string bound to `key`, or `NONE`.

### <a name="val-findlist"></a>`findList`

```sml
val findList : string * (string * value) list -> (string * value) list option
```

`findList (key, kvs)` returns the nested key-value list bound to `key`, or `NONE`.

## Graph Conversion

### <a name="val-tograph"></a>`toGraph`

```sml
val toGraph : document -> {
  graph : (node_payload, edge_payload) Graph.t,
  nodeIds : (IntInf.int * Graph.node_id) list,
  graphAttrs : (string * value) list
}
```

`toGraph doc` converts the `graph [...]` block of `doc` into a [`Graph.t`](../../graph/sig/GRAPH.md#type-t) and GML-id mapping.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on missing graph/ids, unknown endpoints, or limit overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tograph.graph"></a>`graph` | `(node_payload, edge_payload) Graph.t` |  |
| <a name="fld-tograph.nodeids"></a>`nodeIds` | `(IntInf.int * Graph.node_id) list` |  |
| <a name="fld-tograph.graphattrs"></a>`graphAttrs` | `(string * value) list` |  |

### <a name="val-tographwithlimits"></a>`toGraphWithLimits`

```sml
val toGraphWithLimits : GraphIoLimits.limits -> document -> {
  graph : (node_payload, edge_payload) Graph.t,
  nodeIds : (IntInf.int * Graph.node_id) list,
  graphAttrs : (string * value) list
}
```

`toGraphWithLimits lim doc` converts `doc` to [`Graph.t`](../../graph/sig/GRAPH.md#type-t) enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid structure or limit overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tographwithlimits.graph"></a>`graph` | `(node_payload, edge_payload) Graph.t` |  |
| <a name="fld-tographwithlimits.nodeids"></a>`nodeIds` | `(IntInf.int * Graph.node_id) list` |  |
| <a name="fld-tographwithlimits.graphattrs"></a>`graphAttrs` | `(string * value) list` |  |

### <a name="val-fromgraph"></a>`fromGraph`

```sml
val fromGraph : {
  graph : (node_payload, edge_payload) Graph.t,
  graphAttrs : (string * value) list
} -> document
```

`fromGraph spec` constructs a GML [`document`](#type-document) from a [`Graph.t`](../../graph/sig/GRAPH.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgraph.graph"></a>`graph` | `(node_payload, edge_payload) Graph.t` |  |
| <a name="fld-fromgraph.graphattrs"></a>`graphAttrs` | `(string * value) list` |  |

---

<sub>Generated by runedoc from lib/graphio/gml\_sig.sml; do not edit.</sub>
