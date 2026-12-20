# signature ELK_IO

[Graph Formats](../README.md) &rsaquo; Data formats &rsaquo; **ELK_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/graphio/elk\_io\_sig.sml](../../../../lib/graphio/elk_io_sig.sml) |

## Synopsis

```sml
signature ELK_IO
structure ElkIo :> ELK_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ElkIo`](../str/ElkIo.md) | Eclipse Layout Kernel (ELK) JSON and ELKT text DSL parser, emitter, and compound hierarchy `Graph.t` converter. | [lib/graphio/elk\_io.sml](../../../../lib/graphio/elk_io.sml) |

Eclipse Layout Kernel (ELK) JSON and ELKT text DSL parser, emitter, and
compound hierarchy [`Graph.t`](../../graph/sig/GRAPH.md#type-t) converter.

## Contents

[ELK JSON Decoding &amp; Encoding](#elk-json-decoding--encoding) &middot;
[ELKT Text DSL Decoding &amp; Encoding](#elkt-text-dsl-decoding--encoding) &middot;
[Graph Conversion](#graph-conversion)

## Interface

<pre>
signature ELK_IO =
sig
  datatype <a href="#type-ext_json">ext_json</a> =
      <a href="#con-jsonnull">JsonNull</a>
    | <a href="#con-jsonbool">JsonBool</a> of bool
    | <a href="#con-jsonnumber">JsonNumber</a> of string
    | <a href="#con-jsonstring">JsonString</a> of string
    | <a href="#con-jsonarray">JsonArray</a> of ext_json list
    | <a href="#con-jsonobject">JsonObject</a> of (string * ext_json) list
  type <a href="#type-point">point</a> = {<a href="#fld-point.x">x</a> : real, <a href="#fld-point.y">y</a> : real}
  type <a href="#type-edge_section">edge_section</a> = {
    <a href="#fld-edge_section.id">id</a> : string option,
    <a href="#fld-edge_section.startpoint">startPoint</a> : point,
    <a href="#fld-edge_section.endpoint">endPoint</a> : point,
    <a href="#fld-edge_section.bendpoints">bendPoints</a> : point list,
    <a href="#fld-edge_section.incomingshape">incomingShape</a> : string option,
    <a href="#fld-edge_section.outgoingshape">outgoingShape</a> : string option,
    <a href="#fld-edge_section.incomingsections">incomingSections</a> : string list,
    <a href="#fld-edge_section.outgoingsections">outgoingSections</a> : string list
  }
  type <a href="#type-elk_label">elk_label</a> = {
    <a href="#fld-elk_label.id">id</a> : string option,
    <a href="#fld-elk_label.text">text</a> : string,
    <a href="#fld-elk_label.x">x</a> : real option,
    <a href="#fld-elk_label.y">y</a> : real option,
    <a href="#fld-elk_label.width">width</a> : real option,
    <a href="#fld-elk_label.height">height</a> : real option,
    <a href="#fld-elk_label.layoutoptions">layoutOptions</a> : (string * string) list
  }
  type <a href="#type-elk_port">elk_port</a> = {
    <a href="#fld-elk_port.id">id</a> : string,
    <a href="#fld-elk_port.x">x</a> : real option,
    <a href="#fld-elk_port.y">y</a> : real option,
    <a href="#fld-elk_port.width">width</a> : real option,
    <a href="#fld-elk_port.height">height</a> : real option,
    <a href="#fld-elk_port.labels">labels</a> : elk_label list,
    <a href="#fld-elk_port.layoutoptions">layoutOptions</a> : (string * string) list,
    <a href="#fld-elk_port.properties">properties</a> : (string * ext_json) list
  }
  type <a href="#type-elk_edge">elk_edge</a> = {
    <a href="#fld-elk_edge.id">id</a> : string,
    <a href="#fld-elk_edge.sources">sources</a> : string list,
    <a href="#fld-elk_edge.targets">targets</a> : string list,
    <a href="#fld-elk_edge.labels">labels</a> : elk_label list,
    <a href="#fld-elk_edge.sections">sections</a> : edge_section list,
    <a href="#fld-elk_edge.junctionpoints">junctionPoints</a> : point list,
    <a href="#fld-elk_edge.layoutoptions">layoutOptions</a> : (string * string) list,
    <a href="#fld-elk_edge.properties">properties</a> : (string * ext_json) list
  }
  datatype <a href="#type-elk_node">elk_node</a> = <a href="#con-elknode">ElkNode</a> of {
    <a href="#fld-elknode.id">id</a> : string,
    <a href="#fld-elknode.x">x</a> : real option,
    <a href="#fld-elknode.y">y</a> : real option,
    <a href="#fld-elknode.width">width</a> : real option,
    <a href="#fld-elknode.height">height</a> : real option,
    <a href="#fld-elknode.labels">labels</a> : elk_label list,
    <a href="#fld-elknode.ports">ports</a> : elk_port list,
    <a href="#fld-elknode.children">children</a> : elk_node list,
    <a href="#fld-elknode.edges">edges</a> : elk_edge list,
    <a href="#fld-elknode.layoutoptions">layoutOptions</a> : (string * string) list,
    <a href="#fld-elknode.properties">properties</a> : (string * ext_json) list
  }
  val <a href="#val-decodejson">decodeJson</a> : string -&gt; elk_node
  val <a href="#val-decodejsonwith">decodeJsonWith</a> : GraphIoLimits.limits -&gt; string -&gt; elk_node
  val <a href="#val-decodejsonfile">decodeJsonFile</a> : GraphIoLimits.limits -&gt; string -&gt; elk_node
  val <a href="#val-encodejson">encodeJson</a> : elk_node -&gt; string
  val <a href="#val-encodejsonpretty">encodeJsonPretty</a> : int -&gt; elk_node -&gt; string
  val <a href="#val-decodeelkt">decodeElkt</a> : string -&gt; elk_node
  val <a href="#val-decodeelktwith">decodeElktWith</a> : GraphIoLimits.limits -&gt; string -&gt; elk_node
  val <a href="#val-decodeelktfile">decodeElktFile</a> : GraphIoLimits.limits -&gt; string -&gt; elk_node
  val <a href="#val-encodeelkt">encodeElkt</a> : elk_node -&gt; string
  val <a href="#val-tograph">toGraph</a> : elk_node -&gt; {
    <a href="#fld-tograph.graph">graph</a> : (elk_node, elk_edge) Graph.t,
    <a href="#fld-tograph.hierarchy">hierarchy</a> : GraphHierarchy.t,
    <a href="#fld-tograph.nodeids">nodeIds</a> : (string * Graph.node_id) list,
    <a href="#fld-tograph.portowners">portOwners</a> : (string * string) list
  }
  val <a href="#val-tographwithlimits">toGraphWithLimits</a> : GraphIoLimits.limits -&gt; elk_node -&gt; {
    <a href="#fld-tographwithlimits.graph">graph</a> : (elk_node, elk_edge) Graph.t,
    <a href="#fld-tographwithlimits.hierarchy">hierarchy</a> : GraphHierarchy.t,
    <a href="#fld-tographwithlimits.nodeids">nodeIds</a> : (string * Graph.node_id) list,
    <a href="#fld-tographwithlimits.portowners">portOwners</a> : (string * string) list
  }
  val <a href="#val-fromgraph">fromGraph</a> : {
    <a href="#fld-fromgraph.rootid">rootId</a> : string,
    <a href="#fld-fromgraph.layoutoptions">layoutOptions</a> : (string * string) list,
    <a href="#fld-fromgraph.graph">graph</a> : ('n, 'e) Graph.t,
    <a href="#fld-fromgraph.hierarchy">hierarchy</a> : GraphHierarchy.t option,
    <a href="#fld-fromgraph.nodeinfo">nodeInfo</a> : Graph.node_id * 'n -&gt; {
      id : string,
      label : string option,
      x : real option,
      y : real option,
      width : real option,
      height : real option,
      ports : elk_port list,
      layoutOptions : (string * string) list
    },
    <a href="#fld-fromgraph.edgeinfo">edgeInfo</a> : Graph.edge_id * 'e -&gt; {
      id : string,
      label : string option,
      srcPort : string option,
      dstPort : string option,
      sections : edge_section list,
      junctionPoints : point list,
      layoutOptions : (string * string) list
    }
  } -&gt; elk_node
end
</pre>

### <a name="type-ext_json"></a>`ext_json`

```sml
datatype ext_json =
    JsonNull
  | JsonBool of bool
  | JsonNumber of string
  | JsonString of string
  | JsonArray of ext_json list
  | JsonObject of (string * ext_json) list
```

ELK-native JSON extension AST (isolated from `lib/json`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-jsonnull"></a>`JsonNull` |  |  |
| <a name="con-jsonbool"></a>`JsonBool` | `bool` |  |
| <a name="con-jsonnumber"></a>`JsonNumber` | `string` |  |
| <a name="con-jsonstring"></a>`JsonString` | `string` |  |
| <a name="con-jsonarray"></a>`JsonArray` | `ext_json list` |  |
| <a name="con-jsonobject"></a>`JsonObject` | `(string * ext_json) list` |  |

### <a name="type-point"></a>`point`

```sml
type point = {x : real, y : real}
```

2D point in ELK coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-point.x"></a>`x` | `real` |  |
| <a name="fld-point.y"></a>`y` | `real` |  |

### <a name="type-edge_section"></a>`edge_section`

```sml
type edge_section = {
  id : string option,
  startPoint : point,
  endPoint : point,
  bendPoints : point list,
  incomingShape : string option,
  outgoingShape : string option,
  incomingSections : string list,
  outgoingSections : string list
}
```

Routed ELK edge section geometry (`startPoint`, `endPoint`, `bendPoints`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_section.id"></a>`id` | `string option` |  |
| <a name="fld-edge_section.startpoint"></a>`startPoint` | `point` |  |
| <a name="fld-edge_section.endpoint"></a>`endPoint` | `point` |  |
| <a name="fld-edge_section.bendpoints"></a>`bendPoints` | `point list` |  |
| <a name="fld-edge_section.incomingshape"></a>`incomingShape` | `string option` |  |
| <a name="fld-edge_section.outgoingshape"></a>`outgoingShape` | `string option` |  |
| <a name="fld-edge_section.incomingsections"></a>`incomingSections` | `string list` |  |
| <a name="fld-edge_section.outgoingsections"></a>`outgoingSections` | `string list` |  |

### <a name="type-elk_label"></a>`elk_label`

```sml
type elk_label = {
  id : string option,
  text : string,
  x : real option,
  y : real option,
  width : real option,
  height : real option,
  layoutOptions : (string * string) list
}
```

ELK label attached to a node, port, or edge.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elk_label.id"></a>`id` | `string option` |  |
| <a name="fld-elk_label.text"></a>`text` | `string` |  |
| <a name="fld-elk_label.x"></a>`x` | `real option` |  |
| <a name="fld-elk_label.y"></a>`y` | `real option` |  |
| <a name="fld-elk_label.width"></a>`width` | `real option` |  |
| <a name="fld-elk_label.height"></a>`height` | `real option` |  |
| <a name="fld-elk_label.layoutoptions"></a>`layoutOptions` | `(string * string) list` |  |

### <a name="type-elk_port"></a>`elk_port`

```sml
type elk_port = {
  id : string,
  x : real option,
  y : real option,
  width : real option,
  height : real option,
  labels : elk_label list,
  layoutOptions : (string * string) list,
  properties : (string * ext_json) list
}
```

ELK port attached to a node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elk_port.id"></a>`id` | `string` |  |
| <a name="fld-elk_port.x"></a>`x` | `real option` |  |
| <a name="fld-elk_port.y"></a>`y` | `real option` |  |
| <a name="fld-elk_port.width"></a>`width` | `real option` |  |
| <a name="fld-elk_port.height"></a>`height` | `real option` |  |
| <a name="fld-elk_port.labels"></a>`labels` | `elk_label list` |  |
| <a name="fld-elk_port.layoutoptions"></a>`layoutOptions` | `(string * string) list` |  |
| <a name="fld-elk_port.properties"></a>`properties` | `(string * ext_json) list` |  |

### <a name="type-elk_edge"></a>`elk_edge`

```sml
type elk_edge = {
  id : string,
  sources : string list,
  targets : string list,
  labels : elk_label list,
  sections : edge_section list,
  junctionPoints : point list,
  layoutOptions : (string * string) list,
  properties : (string * ext_json) list
}
```

ELK edge (supports hyperedges via `sources`/`targets`, sections, and junction points).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elk_edge.id"></a>`id` | `string` |  |
| <a name="fld-elk_edge.sources"></a>`sources` | `string list` |  |
| <a name="fld-elk_edge.targets"></a>`targets` | `string list` |  |
| <a name="fld-elk_edge.labels"></a>`labels` | `elk_label list` |  |
| <a name="fld-elk_edge.sections"></a>`sections` | `edge_section list` |  |
| <a name="fld-elk_edge.junctionpoints"></a>`junctionPoints` | `point list` |  |
| <a name="fld-elk_edge.layoutoptions"></a>`layoutOptions` | `(string * string) list` |  |
| <a name="fld-elk_edge.properties"></a>`properties` | `(string * ext_json) list` |  |

### <a name="type-elk_node"></a>`elk_node`

```sml
datatype elk_node = ElkNode of {
  id : string,
  x : real option,
  y : real option,
  width : real option,
  height : real option,
  labels : elk_label list,
  ports : elk_port list,
  children : elk_node list,
  edges : elk_edge list,
  layoutOptions : (string * string) list,
  properties : (string * ext_json) list
}
```

Recursive ELK compound node containing `ports`, `children`, `edges`, and `layoutOptions`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-elknode"></a>`ElkNode` | `{ id : string, x : real option, y : real option, width : real option, height : real option, labels : elk_label list, ports : elk_port list, children : elk_node list, edges : elk_edge list, layoutOptions : (string * string) list, properties : (string * ext_json) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.id"></a>`id` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.x"></a>`x` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.y"></a>`y` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.width"></a>`width` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.height"></a>`height` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.labels"></a>`labels` | `elk_label list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.ports"></a>`ports` | `elk_port list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.children"></a>`children` | `elk_node list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.edges"></a>`edges` | `elk_edge list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.layoutoptions"></a>`layoutOptions` | `(string * string) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elknode.properties"></a>`properties` | `(string * ext_json) list` |  |

## ELK JSON Decoding &amp; Encoding

### <a name="val-decodejson"></a>`decodeJson`

```sml
val decodeJson : string -> elk_node
```

`decodeJson text` parses an ELK JSON graph string using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed JSON/ELK or limit violations.

**Example** `let val ElkNode r = decodeJson "{\"id\":\"root\",\"children\":[{\"id\":\"a\"}]}" in length (#children r) = 1 end`

### <a name="val-decodejsonwith"></a>`decodeJsonWith`

```sml
val decodeJsonWith : GraphIoLimits.limits -> string -> elk_node
```

`decodeJsonWith lim text` parses an ELK JSON graph string enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed JSON/ELK or limit violations.

### <a name="val-decodejsonfile"></a>`decodeJsonFile`

```sml
val decodeJsonFile : GraphIoLimits.limits -> string -> elk_node
```

`decodeJsonFile lim path` reads and parses an ELK JSON file from `path` enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on I/O, syntax, or limit errors.

### <a name="val-encodejson"></a>`encodeJson`

```sml
val encodeJson : elk_node -> string
```

`encodeJson node` serializes `node` as compact ELK JSON.

### <a name="val-encodejsonpretty"></a>`encodeJsonPretty`

```sml
val encodeJsonPretty : int -> elk_node -> string
```

`encodeJsonPretty width node` serializes `node` as pretty-printed ELK JSON at width `width`.

## ELKT Text DSL Decoding &amp; Encoding

### <a name="val-decodeelkt"></a>`decodeElkt`

```sml
val decodeElkt : string -> elk_node
```

`decodeElkt text` parses an ELKT text DSL graph using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

**Example** `let val ElkNode r = decodeElkt "node n1\nnode n2\nedge n1 -> n2" in length (#children r) = 2 andalso length (#edges r) = 1 end`

### <a name="val-decodeelktwith"></a>`decodeElktWith`

```sml
val decodeElktWith : GraphIoLimits.limits -> string -> elk_node
```

`decodeElktWith lim text` parses an ELKT text DSL graph enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on syntax errors or limit violations.

### <a name="val-decodeelktfile"></a>`decodeElktFile`

```sml
val decodeElktFile : GraphIoLimits.limits -> string -> elk_node
```

`decodeElktFile lim path` reads and parses an ELKT file from `path` enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on I/O, syntax, or limit errors.

### <a name="val-encodeelkt"></a>`encodeElkt`

```sml
val encodeElkt : elk_node -> string
```

`encodeElkt node` serializes `node` in ELKT text DSL format.

## Graph Conversion

### <a name="val-tograph"></a>`toGraph`

```sml
val toGraph : elk_node -> {
  graph : (elk_node, elk_edge) Graph.t,
  hierarchy : GraphHierarchy.t,
  nodeIds : (string * Graph.node_id) list,
  portOwners : (string * string) list
}
```

`toGraph root` flattens `root`'s compound children and edges into a [`Graph.t`](../../graph/sig/GRAPH.md#type-t) and [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on missing endpoints, duplicate ids, or limit overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tograph.graph"></a>`graph` | `(elk_node, elk_edge) Graph.t` |  |
| <a name="fld-tograph.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` |  |
| <a name="fld-tograph.nodeids"></a>`nodeIds` | `(string * Graph.node_id) list` |  |
| <a name="fld-tograph.portowners"></a>`portOwners` | `(string * string) list` |  |

### <a name="val-tographwithlimits"></a>`toGraphWithLimits`

```sml
val toGraphWithLimits : GraphIoLimits.limits -> elk_node -> {
  graph : (elk_node, elk_edge) Graph.t,
  hierarchy : GraphHierarchy.t,
  nodeIds : (string * Graph.node_id) list,
  portOwners : (string * string) list
}
```

`toGraphWithLimits lim root` converts `root` into [`Graph.t`](../../graph/sig/GRAPH.md#type-t) and [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t) enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid references or limit overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tographwithlimits.graph"></a>`graph` | `(elk_node, elk_edge) Graph.t` |  |
| <a name="fld-tographwithlimits.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` |  |
| <a name="fld-tographwithlimits.nodeids"></a>`nodeIds` | `(string * Graph.node_id) list` |  |
| <a name="fld-tographwithlimits.portowners"></a>`portOwners` | `(string * string) list` |  |

### <a name="val-fromgraph"></a>`fromGraph`

```sml
val fromGraph : {
  rootId : string,
  layoutOptions : (string * string) list,
  graph : ('n, 'e) Graph.t,
  hierarchy : GraphHierarchy.t option,
  nodeInfo : Graph.node_id * 'n -> {
    id : string,
    label : string option,
    x : real option,
    y : real option,
    width : real option,
    height : real option,
    ports : elk_port list,
    layoutOptions : (string * string) list
  },
  edgeInfo : Graph.edge_id * 'e -> {
    id : string,
    label : string option,
    srcPort : string option,
    dstPort : string option,
    sections : edge_section list,
    junctionPoints : point list,
    layoutOptions : (string * string) list
  }
} -> elk_node
```

`fromGraph spec` constructs an [`elk_node`](#type-elk_node) tree from a [`Graph.t`](../../graph/sig/GRAPH.md#type-t) and optional [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgraph.rootid"></a>`rootId` | `string` |  |
| <a name="fld-fromgraph.layoutoptions"></a>`layoutOptions` | `(string * string) list` |  |
| <a name="fld-fromgraph.graph"></a>`graph` | `('n, 'e) Graph.t` |  |
| <a name="fld-fromgraph.hierarchy"></a>`hierarchy` | `GraphHierarchy.t option` |  |
| <a name="fld-fromgraph.nodeinfo"></a>`nodeInfo` | `Graph.node_id * 'n -> { id : string, label : string option, x : real option, y : real option, width : real option, height : real option, ports : elk_port list, layoutOptions : (string * string) list }` |  |
| <a name="fld-fromgraph.edgeinfo"></a>`edgeInfo` | `Graph.edge_id * 'e -> { id : string, label : string option, srcPort : string option, dstPort : string option, sections : edge_section list, junctionPoints : point list, layoutOptions : (string * string) list }` |  |

---

<sub>Generated by runedoc from lib/graphio/elk\_io\_sig.sml; do not edit.</sub>
