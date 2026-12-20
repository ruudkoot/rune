# signature DOT_AST

[DOT](../README.md) &rsaquo; Data formats &rsaquo; **DOT_AST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/dot/dot\_ast\_sig.sml](../../../../lib/dot/dot_ast_sig.sml) |

## Synopsis

```sml
signature DOT_AST
structure DotAst :> DOT_AST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotAst`](../str/DotAst.md) | Graphviz DOT Abstract Syntax Tree. | [lib/dot/dot\_ast.sml](../../../../lib/dot/dot_ast.sml) |

Graphviz DOT Abstract Syntax Tree covering graphs, digraphs, subgraphs,
chained edges, ports, compass points, attribute statements, and HTML ids.

## Interface

<pre>
signature DOT_AST =
sig
  datatype <a href="#type-id">id</a> =
      <a href="#con-ident">Ident</a> of string
    | <a href="#con-numeral">Numeral</a> of string
    | <a href="#con-quoted">Quoted</a> of string
    | <a href="#con-html">Html</a> of string
  datatype <a href="#type-compass_pt">compass_pt</a> =
      <a href="#con-compassn">CompassN</a> | <a href="#con-compassne">CompassNE</a> | <a href="#con-compasse">CompassE</a> | <a href="#con-compassse">CompassSE</a>
    | <a href="#con-compasss">CompassS</a> | <a href="#con-compasssw">CompassSW</a> | <a href="#con-compassw">CompassW</a> | <a href="#con-compassnw">CompassNW</a>
    | <a href="#con-compassc">CompassC</a> | <a href="#con-compassunderscore">CompassUnderscore</a>
  type <a href="#type-port">port</a> = {
    <a href="#fld-port.id">id</a> : id option,
    <a href="#fld-port.compass">compass</a> : compass_pt option
  }
  type <a href="#type-node_id">node_id</a> = {
    <a href="#fld-node_id.id">id</a> : id,
    <a href="#fld-node_id.port">port</a> : port option
  }
  type <a href="#type-attr">attr</a> = {
    <a href="#fld-attr.name">name</a> : id,
    <a href="#fld-attr.value">value</a> : id
  }
  type <a href="#type-attr_list">attr_list</a> = attr list list
  datatype <a href="#type-attr_target">attr_target</a> =
      <a href="#con-graphtarget">GraphTarget</a>
    | <a href="#con-nodetarget">NodeTarget</a>
    | <a href="#con-edgetarget">EdgeTarget</a>
  datatype <a href="#type-edge_op">edge_op</a> =
      <a href="#con-directedop">DirectedOp</a>
    | <a href="#con-undirectedop">UndirectedOp</a>
  datatype <a href="#type-graph_kind">graph_kind</a> =
      <a href="#con-graphkind">GraphKind</a>
    | <a href="#con-digraphkind">DigraphKind</a>
  datatype <a href="#type-stmt">stmt</a> =
      <a href="#con-nodestmt">NodeStmt</a> of {<a href="#fld-nodestmt.node">node</a> : node_id, <a href="#fld-nodestmt.attrs">attrs</a> : attr_list}
    | <a href="#con-edgestmt">EdgeStmt</a> of {
        <a href="#fld-edgestmt.head">head</a> : edge_endpoint,
        <a href="#fld-edgestmt.rest">rest</a> : (edge_op * edge_endpoint) list,
        <a href="#fld-edgestmt.attrs">attrs</a> : attr_list
      }
    | <a href="#con-attrstmt">AttrStmt</a> of {<a href="#fld-attrstmt.target">target</a> : attr_target, <a href="#fld-attrstmt.attrs">attrs</a> : attr_list}
    | <a href="#con-graphattr">GraphAttr</a> of attr
    | <a href="#con-subgraphstmt">SubgraphStmt</a> of subgraph
  and <a href="#type-edge_endpoint">edge_endpoint</a> =
      <a href="#con-nodeendpoint">NodeEndpoint</a> of node_id
    | <a href="#con-subgraphendpoint">SubgraphEndpoint</a> of subgraph
  and <a href="#type-subgraph">subgraph</a> = <a href="#con-subgraph">Subgraph</a> of {
    <a href="#fld-subgraph.id">id</a> : id option,
    <a href="#fld-subgraph.stmts">stmts</a> : stmt list
  }
  type <a href="#type-graph">graph</a> = {
    <a href="#fld-graph.strict">strict</a> : bool,
    <a href="#fld-graph.kind">kind</a> : graph_kind,
    <a href="#fld-graph.id">id</a> : id option,
    <a href="#fld-graph.stmts">stmts</a> : stmt list
  }
  val <a href="#val-idvalue">idValue</a> : id -&gt; string
  val <a href="#val-idequal">idEqual</a> : id * id -&gt; bool
  val <a href="#val-compasstostring">compassToString</a> : compass_pt -&gt; string
  val <a href="#val-compassfromstring">compassFromString</a> : string -&gt; compass_pt option
  val <a href="#val-flattenattrs">flattenAttrs</a> : attr_list -&gt; attr list
  val <a href="#val-simplenode">simpleNode</a> : string -&gt; node_id
  val <a href="#val-attr">attr</a> : string * id -&gt; attr
  val <a href="#val-emptygraph">emptyGraph</a> : graph_kind -&gt; graph
end
</pre>

### <a name="type-id"></a>`id`

```sml
datatype id =
    Ident of string
  | Numeral of string
  | Quoted of string
  | Html of string
```

A DOT identifier token preserving lexical kind.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ident"></a>`Ident` | `string` | Unquoted alphanumeric/underscore/UTF-8 identifier. |
| <a name="con-numeral"></a>`Numeral` | `string` | Numeric literal such as `42`, `-1.5`, or `.5`. |
| <a name="con-quoted"></a>`Quoted` | `string` | Double-quoted DOT string (with `\"` unescaped). |
| <a name="con-html"></a>`Html` | `string` | Angle-bracketed HTML-like string `<...>` (outer `<>` stripped). |

### <a name="type-compass_pt"></a>`compass_pt`

```sml
datatype compass_pt =
    CompassN | CompassNE | CompassE | CompassSE
  | CompassS | CompassSW | CompassW | CompassNW
  | CompassC | CompassUnderscore
```

Compass point suffix on a node port specification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-compassn"></a>`CompassN` |  |  |
| <a name="con-compassne"></a>`CompassNE` |  |  |
| <a name="con-compasse"></a>`CompassE` |  |  |
| <a name="con-compassse"></a>`CompassSE` |  |  |
| <a name="con-compasss"></a>`CompassS` |  |  |
| <a name="con-compasssw"></a>`CompassSW` |  |  |
| <a name="con-compassw"></a>`CompassW` |  |  |
| <a name="con-compassnw"></a>`CompassNW` |  |  |
| <a name="con-compassc"></a>`CompassC` |  |  |
| <a name="con-compassunderscore"></a>`CompassUnderscore` |  |  |

### <a name="type-port"></a>`port`

```sml
type port = {
  id : id option,
  compass : compass_pt option
}
```

Optional port and compass point attached to a [`node_id`](#type-node_id).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-port.id"></a>`id` | `id option` |  |
| <a name="fld-port.compass"></a>`compass` | `compass_pt option` |  |

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = {
  id : id,
  port : port option
}
```

Node reference with optional port/compass suffix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node_id.id"></a>`id` | `id` |  |
| <a name="fld-node_id.port"></a>`port` | `port option` |  |

### <a name="type-attr"></a>`attr`

```sml
type attr = {
  name : id,
  value : id
}
```

Key-value attribute pair `name = value`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attr.name"></a>`name` | `id` |  |
| <a name="fld-attr.value"></a>`value` | `id` |  |

### <a name="type-attr_list"></a>`attr_list`

```sml
type attr_list = attr list list
```

Sequence of `[...]` attribute blocks.

### <a name="type-attr_target"></a>`attr_target`

```sml
datatype attr_target =
    GraphTarget
  | NodeTarget
  | EdgeTarget
```

Target of a default attribute statement (`graph [...]`, `node [...]`, `edge [...]`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-graphtarget"></a>`GraphTarget` |  |  |
| <a name="con-nodetarget"></a>`NodeTarget` |  |  |
| <a name="con-edgetarget"></a>`EdgeTarget` |  |  |

### <a name="type-edge_op"></a>`edge_op`

```sml
datatype edge_op =
    DirectedOp
  | UndirectedOp
```

Edge operator (`->` in digraphs, `--` in undirected graphs).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-directedop"></a>`DirectedOp` |  |  |
| <a name="con-undirectedop"></a>`UndirectedOp` |  |  |

### <a name="type-graph_kind"></a>`graph_kind`

```sml
datatype graph_kind =
    GraphKind
  | DigraphKind
```

Graph directionality keyword.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-graphkind"></a>`GraphKind` |  | [`graph`](#type-graph) (undirected). |
| <a name="con-digraphkind"></a>`DigraphKind` |  | `digraph` (directed). |

### <a name="type-stmt"></a>`stmt`

```sml
datatype stmt =
    NodeStmt of {node : node_id, attrs : attr_list}
  | EdgeStmt of {
      head : edge_endpoint,
      rest : (edge_op * edge_endpoint) list,
      attrs : attr_list
    }
  | AttrStmt of {target : attr_target, attrs : attr_list}
  | GraphAttr of attr
  | SubgraphStmt of subgraph
```

A DOT statement inside a graph or subgraph.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nodestmt"></a>`NodeStmt` | `{node : node_id, attrs : attr_list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nodestmt.node"></a>`node` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nodestmt.attrs"></a>`attrs` | `attr_list` |  |
| <a name="con-edgestmt"></a>`EdgeStmt` | `{ head : edge_endpoint, rest : (edge_op * edge_endpoint) list, attrs : attr_list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-edgestmt.head"></a>`head` | `edge_endpoint` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-edgestmt.rest"></a>`rest` | `(edge_op * edge_endpoint) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-edgestmt.attrs"></a>`attrs` | `attr_list` |  |
| <a name="con-attrstmt"></a>`AttrStmt` | `{target : attr_target, attrs : attr_list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrstmt.target"></a>`target` | `attr_target` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrstmt.attrs"></a>`attrs` | `attr_list` |  |
| <a name="con-graphattr"></a>`GraphAttr` | `attr` |  |
| <a name="con-subgraphstmt"></a>`SubgraphStmt` | `subgraph` |  |

### <a name="type-edge_endpoint"></a>`edge_endpoint`

```sml
datatype edge_endpoint =
    NodeEndpoint of node_id
  | SubgraphEndpoint of subgraph
```

Endpoint of an edge: either a node reference or an inline subgraph.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nodeendpoint"></a>`NodeEndpoint` | `node_id` |  |
| <a name="con-subgraphendpoint"></a>`SubgraphEndpoint` | `subgraph` |  |

### <a name="type-subgraph"></a>`subgraph`

```sml
datatype subgraph = Subgraph of {
  id : id option,
  stmts : stmt list
}
```

Subgraph or cluster block with optional identifier and statements.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-subgraph"></a>`Subgraph` | `{ id : id option, stmts : stmt list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-subgraph.id"></a>`id` | `id option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-subgraph.stmts"></a>`stmts` | `stmt list` |  |

### <a name="type-graph"></a>`graph`

```sml
type graph = {
  strict : bool,
  kind : graph_kind,
  id : id option,
  stmts : stmt list
}
```

Top-level Graphviz DOT graph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graph.strict"></a>`strict` | `bool` |  |
| <a name="fld-graph.kind"></a>`kind` | `graph_kind` |  |
| <a name="fld-graph.id"></a>`id` | `id option` |  |
| <a name="fld-graph.stmts"></a>`stmts` | `stmt list` |  |

### <a name="val-idvalue"></a>`idValue`

```sml
val idValue : id -> string
```

`idValue id` extracts the underlying string payload of `id`.

**Example** `DotAst.idValue (DotAst.Ident "abc") = "abc"`

### <a name="val-idequal"></a>`idEqual`

```sml
val idEqual : id * id -> bool
```

`idEqual (a, b)` tests semantic identifier equality between `a` and `b`.

[`Html`](#con-html) identifiers only match other [`Html`](#con-html) identifiers with identical
content; other identifiers compare by string payload.

**Example** `DotAst.idEqual (DotAst.Ident "a", DotAst.Quoted "a")`

### <a name="val-compasstostring"></a>`compassToString`

```sml
val compassToString : compass_pt -> string
```

`compassToString c` renders `c` as its canonical DOT compass token.

**Example** `DotAst.compassToString DotAst.CompassNW = "nw"`

### <a name="val-compassfromstring"></a>`compassFromString`

```sml
val compassFromString : string -> compass_pt option
```

`compassFromString s` parses a case-insensitive DOT compass point token.

**Example** `DotAst.compassFromString "NE" = SOME DotAst.CompassNE`

### <a name="val-flattenattrs"></a>`flattenAttrs`

```sml
val flattenAttrs : attr_list -> attr list
```

`flattenAttrs al` concatenates all `[...]` attribute groups in order.

**Example** `length (DotAst.flattenAttrs [[{name = DotAst.Ident "a", value = DotAst.Ident "1"}], []]) = 1`

### <a name="val-simplenode"></a>`simpleNode`

```sml
val simpleNode : string -> node_id
```

`simpleNode s` constructs a [`node_id`](#type-node_id) with `Ident s` and no port.

**Example** `DotAst.idValue (#id (DotAst.simpleNode "n0")) = "n0"`

### <a name="val-attr"></a>`attr`

```sml
val attr : string * id -> attr
```

`attr (k, v)` constructs `{name = Ident k, value = v}`.

**Example** `DotAst.idValue (#name (DotAst.attr ("shape", DotAst.Ident "box"))) = "shape"`

### <a name="val-emptygraph"></a>`emptyGraph`

```sml
val emptyGraph : graph_kind -> graph
```

`emptyGraph kind` returns a non-strict anonymous empty graph of `kind`.

**Example** `null (#stmts (DotAst.emptyGraph DotAst.DigraphKind))`

---

<sub>Generated by runedoc from lib/dot/dot\_ast\_sig.sml; do not edit.</sub>
