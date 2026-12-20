# signature GRAPH_ML

[Graph Formats](../README.md) &rsaquo; Data formats &rsaquo; **GRAPH_ML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/graphio/graphml\_sig.sml](../../../../lib/graphio/graphml_sig.sml) |

## Synopsis

```sml
signature GRAPH_ML
structure GraphMl :> GRAPH_ML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphMl`](../str/GraphMl.md) | W3C GraphML 1.0/1.1 reader, writer, typed key resolver, compound hierarchy extractor, and lossless extension preservation (e.g. yFiles). | [lib/graphio/graphml.sml](../../../../lib/graphio/graphml.sml) |

W3C GraphML 1.0/1.1 reader, writer, typed key resolver, compound hierarchy
extractor, and lossless extension preservation (e.g. yFiles).

## Contents

[Decoding &amp; Encoding](#decoding--encoding) &middot;
[Typed Key &amp; Data Resolution](#typed-key--data-resolution) &middot;
[Graph Conversion](#graph-conversion)

## Interface

<pre>
signature GRAPH_ML =
sig
  type <a href="#type-ext_attr">ext_attr</a> = {
    <a href="#fld-ext_attr.uri">uri</a> : string option,
    <a href="#fld-ext_attr.prefix">prefix</a> : string option,
    <a href="#fld-ext_attr.localname">localName</a> : string,
    <a href="#fld-ext_attr.value">value</a> : string
  }
  datatype <a href="#type-ext_node">ext_node</a> =
      <a href="#con-extelem">ExtElem</a> of {
        <a href="#fld-extelem.uri">uri</a> : string option,
        <a href="#fld-extelem.prefix">prefix</a> : string option,
        <a href="#fld-extelem.localname">localName</a> : string,
        <a href="#fld-extelem.attrs">attrs</a> : ext_attr list,
        <a href="#fld-extelem.children">children</a> : ext_node list
      }
    | <a href="#con-exttext">ExtText</a> of string
  type <a href="#type-ext_elem">ext_elem</a> = {
    <a href="#fld-ext_elem.uri">uri</a> : string option,
    <a href="#fld-ext_elem.prefix">prefix</a> : string option,
    <a href="#fld-ext_elem.localname">localName</a> : string,
    <a href="#fld-ext_elem.attrs">attrs</a> : ext_attr list,
    <a href="#fld-ext_elem.children">children</a> : ext_node list
  }
  datatype <a href="#type-key_domain">key_domain</a> =
      <a href="#con-forall">ForAll</a>
    | <a href="#con-forgraphml">ForGraphMl</a>
    | <a href="#con-forgraph">ForGraph</a>
    | <a href="#con-fornode">ForNode</a>
    | <a href="#con-foredge">ForEdge</a>
    | <a href="#con-forhyperedge">ForHyperedge</a>
    | <a href="#con-forport">ForPort</a>
    | <a href="#con-forendpoint">ForEndpoint</a>
  datatype <a href="#type-attr_type">attr_type</a> =
      <a href="#con-attrboolean">AttrBoolean</a>
    | <a href="#con-attrint">AttrInt</a>
    | <a href="#con-attrlong">AttrLong</a>
    | <a href="#con-attrfloat">AttrFloat</a>
    | <a href="#con-attrdouble">AttrDouble</a>
    | <a href="#con-attrstring">AttrString</a>
  datatype <a href="#type-data_value">data_value</a> =
      <a href="#con-datatext">DataText</a> of string
    | <a href="#con-dataxml">DataXml</a> of ext_node list
  type <a href="#type-key_def">key_def</a> = {
    <a href="#fld-key_def.id">id</a> : string,
    <a href="#fld-key_def.domain">domain</a> : key_domain,
    <a href="#fld-key_def.attrname">attrName</a> : string,
    <a href="#fld-key_def.attrtype">attrType</a> : attr_type,
    <a href="#fld-key_def.defaultval">defaultVal</a> : data_value option,
    <a href="#fld-key_def.yfilestype">yfilesType</a> : string option
  }
  type <a href="#type-data_entry">data_entry</a> = {
    <a href="#fld-data_entry.key">key</a> : string,
    <a href="#fld-data_entry.value">value</a> : data_value
  }
  type <a href="#type-port_def">port_def</a> = {
    <a href="#fld-port_def.name">name</a> : string,
    <a href="#fld-port_def.desc">desc</a> : string option,
    <a href="#fld-port_def.data">data</a> : data_entry list
  }
  type <a href="#type-endpoint_def">endpoint_def</a> = {
    <a href="#fld-endpoint_def.id">id</a> : string option,
    <a href="#fld-endpoint_def.node">node</a> : string,
    <a href="#fld-endpoint_def.port">port</a> : string option,
    <a href="#fld-endpoint_def.eptype">epType</a> : string option,
    <a href="#fld-endpoint_def.desc">desc</a> : string option
  }
  datatype <a href="#type-edge_dir">edge_dir</a> =
      <a href="#con-defaultdir">DefaultDir</a>
    | <a href="#con-directed">Directed</a>
    | <a href="#con-undirected">Undirected</a>
  type <a href="#type-edge_def">edge_def</a> = {
    <a href="#fld-edge_def.id">id</a> : string option,
    <a href="#fld-edge_def.source">source</a> : string,
    <a href="#fld-edge_def.target">target</a> : string,
    <a href="#fld-edge_def.sourceport">sourcePort</a> : string option,
    <a href="#fld-edge_def.targetport">targetPort</a> : string option,
    <a href="#fld-edge_def.directed">directed</a> : bool option,
    <a href="#fld-edge_def.desc">desc</a> : string option,
    <a href="#fld-edge_def.data">data</a> : data_entry list
  }
  type <a href="#type-hyperedge_def">hyperedge_def</a> = {
    <a href="#fld-hyperedge_def.id">id</a> : string option,
    <a href="#fld-hyperedge_def.desc">desc</a> : string option,
    <a href="#fld-hyperedge_def.endpoints">endpoints</a> : endpoint_def list,
    <a href="#fld-hyperedge_def.data">data</a> : data_entry list
  }
  datatype <a href="#type-graph_def">graph_def</a> = <a href="#con-graphdef">GraphDef</a> of {
    <a href="#fld-graphdef.id">id</a> : string option,
    <a href="#fld-graphdef.edgedefault">edgeDefault</a> : edge_dir,
    <a href="#fld-graphdef.desc">desc</a> : string option,
    <a href="#fld-graphdef.data">data</a> : data_entry list,
    <a href="#fld-graphdef.nodes">nodes</a> : node_def list,
    <a href="#fld-graphdef.edges">edges</a> : edge_def list,
    <a href="#fld-graphdef.hyperedges">hyperedges</a> : hyperedge_def list
  }
  and <a href="#type-node_def">node_def</a> = <a href="#con-nodedef">NodeDef</a> of {
    <a href="#fld-nodedef.id">id</a> : string,
    <a href="#fld-nodedef.desc">desc</a> : string option,
    <a href="#fld-nodedef.data">data</a> : data_entry list,
    <a href="#fld-nodedef.ports">ports</a> : port_def list,
    <a href="#fld-nodedef.subgraph">subgraph</a> : graph_def option
  }
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.keys">keys</a> : key_def list,
    <a href="#fld-document.data">data</a> : data_entry list,
    <a href="#fld-document.desc">desc</a> : string option,
    <a href="#fld-document.graphs">graphs</a> : graph_def list
  }
  type <a href="#type-node_payload">node_payload</a> = {
    <a href="#fld-node_payload.mlid">mlId</a> : string,
    <a href="#fld-node_payload.desc">desc</a> : string option,
    <a href="#fld-node_payload.data">data</a> : data_entry list,
    <a href="#fld-node_payload.ports">ports</a> : port_def list
  }
  type <a href="#type-edge_payload">edge_payload</a> = {
    <a href="#fld-edge_payload.mlid">mlId</a> : string option,
    <a href="#fld-edge_payload.desc">desc</a> : string option,
    <a href="#fld-edge_payload.srcport">srcPort</a> : string option,
    <a href="#fld-edge_payload.dstport">dstPort</a> : string option,
    <a href="#fld-edge_payload.data">data</a> : data_entry list
  }
  type <a href="#type-hyperedge_payload">hyperedge_payload</a> = {
    <a href="#fld-hyperedge_payload.mlid">mlId</a> : string option,
    <a href="#fld-hyperedge_payload.desc">desc</a> : string option,
    <a href="#fld-hyperedge_payload.endpoints">endpoints</a> : endpoint_def list,
    <a href="#fld-hyperedge_payload.data">data</a> : data_entry list
  }
  val <a href="#val-decode">decode</a> : string -&gt; document
  val <a href="#val-decodewith">decodeWith</a> : GraphIoLimits.limits -&gt; string -&gt; document
  val <a href="#val-decodefile">decodeFile</a> : GraphIoLimits.limits -&gt; string -&gt; document
  val <a href="#val-encode">encode</a> : document -&gt; string
  val <a href="#val-encodepretty">encodePretty</a> : int -&gt; document -&gt; string
  val <a href="#val-encodefile">encodeFile</a> : string -&gt; document -&gt; unit
  val <a href="#val-resolvedata">resolveData</a> : key_def list -&gt; data_entry list -&gt; string -&gt; data_value option
  val <a href="#val-getstring">getString</a> : key_def list -&gt; data_entry list -&gt; string -&gt; string option
  val <a href="#val-getint">getInt</a> : key_def list -&gt; data_entry list -&gt; string -&gt; int option
  val <a href="#val-getreal">getReal</a> : key_def list -&gt; data_entry list -&gt; string -&gt; real option
  val <a href="#val-getbool">getBool</a> : key_def list -&gt; data_entry list -&gt; string -&gt; bool option
  val <a href="#val-tograph">toGraph</a> : document -&gt; {
    <a href="#fld-tograph.graph">graph</a> : (node_payload, edge_payload) Graph.t,
    <a href="#fld-tograph.hierarchy">hierarchy</a> : GraphHierarchy.t,
    <a href="#fld-tograph.clustermap">clusterMap</a> : (GraphHierarchy.cluster_id * string option) list,
    <a href="#fld-tograph.hyperedges">hyperedges</a> : hyperedge_def list,
    <a href="#fld-tograph.keys">keys</a> : key_def list
  }
  val <a href="#val-tographwithlimits">toGraphWithLimits</a> : GraphIoLimits.limits -&gt; document -&gt; {
    <a href="#fld-tographwithlimits.graph">graph</a> : (node_payload, edge_payload) Graph.t,
    <a href="#fld-tographwithlimits.hierarchy">hierarchy</a> : GraphHierarchy.t,
    <a href="#fld-tographwithlimits.clustermap">clusterMap</a> : (GraphHierarchy.cluster_id * string option) list,
    <a href="#fld-tographwithlimits.hyperedges">hyperedges</a> : hyperedge_def list,
    <a href="#fld-tographwithlimits.keys">keys</a> : key_def list
  }
  val <a href="#val-tohypergraph">toHypergraph</a> : document -&gt; (node_payload, hyperedge_payload) GraphHyper.t
  val <a href="#val-fromgraph">fromGraph</a> : {
    <a href="#fld-fromgraph.id">id</a> : string option,
    <a href="#fld-fromgraph.keys">keys</a> : key_def list,
    <a href="#fld-fromgraph.graph">graph</a> : (node_payload, edge_payload) Graph.t,
    <a href="#fld-fromgraph.hierarchy">hierarchy</a> : GraphHierarchy.t option
  } -&gt; document
end
</pre>

### <a name="type-ext_attr"></a>`ext_attr`

```sml
type ext_attr = {
  uri : string option,
  prefix : string option,
  localName : string,
  value : string
}
```

Attribute inside a preserved GraphML-native XML extension element.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ext_attr.uri"></a>`uri` | `string option` |  |
| <a name="fld-ext_attr.prefix"></a>`prefix` | `string option` |  |
| <a name="fld-ext_attr.localname"></a>`localName` | `string` |  |
| <a name="fld-ext_attr.value"></a>`value` | `string` |  |

### <a name="type-ext_node"></a>`ext_node`

```sml
datatype ext_node =
    ExtElem of {
      uri : string option,
      prefix : string option,
      localName : string,
      attrs : ext_attr list,
      children : ext_node list
    }
  | ExtText of string
```

GraphML-native XML extension node preserving non-GraphML `<data>` payloads.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-extelem"></a>`ExtElem` | `{ uri : string option, prefix : string option, localName : string, attrs : ext_attr list, children : ext_node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extelem.uri"></a>`uri` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extelem.prefix"></a>`prefix` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extelem.localname"></a>`localName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extelem.attrs"></a>`attrs` | `ext_attr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extelem.children"></a>`children` | `ext_node list` |  |
| <a name="con-exttext"></a>`ExtText` | `string` |  |

### <a name="type-ext_elem"></a>`ext_elem`

```sml
type ext_elem = {
  uri : string option,
  prefix : string option,
  localName : string,
  attrs : ext_attr list,
  children : ext_node list
}
```

Record representation of a preserved GraphML-native XML extension element.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ext_elem.uri"></a>`uri` | `string option` |  |
| <a name="fld-ext_elem.prefix"></a>`prefix` | `string option` |  |
| <a name="fld-ext_elem.localname"></a>`localName` | `string` |  |
| <a name="fld-ext_elem.attrs"></a>`attrs` | `ext_attr list` |  |
| <a name="fld-ext_elem.children"></a>`children` | `ext_node list` |  |

### <a name="type-key_domain"></a>`key_domain`

```sml
datatype key_domain =
    ForAll
  | ForGraphMl
  | ForGraph
  | ForNode
  | ForEdge
  | ForHyperedge
  | ForPort
  | ForEndpoint
```

GraphML `<key for="...">` target domain.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-forall"></a>`ForAll` |  |  |
| <a name="con-forgraphml"></a>`ForGraphMl` |  |  |
| <a name="con-forgraph"></a>`ForGraph` |  |  |
| <a name="con-fornode"></a>`ForNode` |  |  |
| <a name="con-foredge"></a>`ForEdge` |  |  |
| <a name="con-forhyperedge"></a>`ForHyperedge` |  |  |
| <a name="con-forport"></a>`ForPort` |  |  |
| <a name="con-forendpoint"></a>`ForEndpoint` |  |  |

### <a name="type-attr_type"></a>`attr_type`

```sml
datatype attr_type =
    AttrBoolean
  | AttrInt
  | AttrLong
  | AttrFloat
  | AttrDouble
  | AttrString
```

GraphML `<key attr.type="...">` scalar type.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-attrboolean"></a>`AttrBoolean` |  |  |
| <a name="con-attrint"></a>`AttrInt` |  |  |
| <a name="con-attrlong"></a>`AttrLong` |  |  |
| <a name="con-attrfloat"></a>`AttrFloat` |  |  |
| <a name="con-attrdouble"></a>`AttrDouble` |  |  |
| <a name="con-attrstring"></a>`AttrString` |  |  |

### <a name="type-data_value"></a>`data_value`

```sml
datatype data_value =
    DataText of string
  | DataXml of ext_node list
```

Payload inside a `<data>` or `<default>` element.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-datatext"></a>`DataText` | `string` |  |
| <a name="con-dataxml"></a>`DataXml` | `ext_node list` |  |

### <a name="type-key_def"></a>`key_def`

```sml
type key_def = {
  id : string,
  domain : key_domain,
  attrName : string,
  attrType : attr_type,
  defaultVal : data_value option,
  yfilesType : string option
}
```

GraphML `<key>` schema declaration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-key_def.id"></a>`id` | `string` |  |
| <a name="fld-key_def.domain"></a>`domain` | `key_domain` |  |
| <a name="fld-key_def.attrname"></a>`attrName` | `string` |  |
| <a name="fld-key_def.attrtype"></a>`attrType` | `attr_type` |  |
| <a name="fld-key_def.defaultval"></a>`defaultVal` | `data_value option` |  |
| <a name="fld-key_def.yfilestype"></a>`yfilesType` | `string option` |  |

### <a name="type-data_entry"></a>`data_entry`

```sml
type data_entry = {
  key : string,
  value : data_value
}
```

GraphML `<data key="...">` entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-data_entry.key"></a>`key` | `string` |  |
| <a name="fld-data_entry.value"></a>`value` | `data_value` |  |

### <a name="type-port_def"></a>`port_def`

```sml
type port_def = {
  name : string,
  desc : string option,
  data : data_entry list
}
```

GraphML `<port>` declaration on a node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-port_def.name"></a>`name` | `string` |  |
| <a name="fld-port_def.desc"></a>`desc` | `string option` |  |
| <a name="fld-port_def.data"></a>`data` | `data_entry list` |  |

### <a name="type-endpoint_def"></a>`endpoint_def`

```sml
type endpoint_def = {
  id : string option,
  node : string,
  port : string option,
  epType : string option,
  desc : string option
}
```

GraphML `<endpoint>` inside a `<hyperedge>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-endpoint_def.id"></a>`id` | `string option` |  |
| <a name="fld-endpoint_def.node"></a>`node` | `string` |  |
| <a name="fld-endpoint_def.port"></a>`port` | `string option` |  |
| <a name="fld-endpoint_def.eptype"></a>`epType` | `string option` |  |
| <a name="fld-endpoint_def.desc"></a>`desc` | `string option` |  |

### <a name="type-edge_dir"></a>`edge_dir`

```sml
datatype edge_dir =
    DefaultDir
  | Directed
  | Undirected
```

GraphML edge directionality override or graph default.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-defaultdir"></a>`DefaultDir` |  |  |
| <a name="con-directed"></a>`Directed` |  |  |
| <a name="con-undirected"></a>`Undirected` |  |  |

### <a name="type-edge_def"></a>`edge_def`

```sml
type edge_def = {
  id : string option,
  source : string,
  target : string,
  sourcePort : string option,
  targetPort : string option,
  directed : bool option,
  desc : string option,
  data : data_entry list
}
```

GraphML `<edge>` declaration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_def.id"></a>`id` | `string option` |  |
| <a name="fld-edge_def.source"></a>`source` | `string` |  |
| <a name="fld-edge_def.target"></a>`target` | `string` |  |
| <a name="fld-edge_def.sourceport"></a>`sourcePort` | `string option` |  |
| <a name="fld-edge_def.targetport"></a>`targetPort` | `string option` |  |
| <a name="fld-edge_def.directed"></a>`directed` | `bool option` |  |
| <a name="fld-edge_def.desc"></a>`desc` | `string option` |  |
| <a name="fld-edge_def.data"></a>`data` | `data_entry list` |  |

### <a name="type-hyperedge_def"></a>`hyperedge_def`

```sml
type hyperedge_def = {
  id : string option,
  desc : string option,
  endpoints : endpoint_def list,
  data : data_entry list
}
```

GraphML `<hyperedge>` declaration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hyperedge_def.id"></a>`id` | `string option` |  |
| <a name="fld-hyperedge_def.desc"></a>`desc` | `string option` |  |
| <a name="fld-hyperedge_def.endpoints"></a>`endpoints` | `endpoint_def list` |  |
| <a name="fld-hyperedge_def.data"></a>`data` | `data_entry list` |  |

### <a name="type-graph_def"></a>`graph_def`

```sml
datatype graph_def = GraphDef of {
  id : string option,
  edgeDefault : edge_dir,
  desc : string option,
  data : data_entry list,
  nodes : node_def list,
  edges : edge_def list,
  hyperedges : hyperedge_def list
}
```

GraphML `<graph>` block, mutually recursive with nested compound `<node>`s.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-graphdef"></a>`GraphDef` | `{ id : string option, edgeDefault : edge_dir, desc : string option, data : data_entry list, nodes : node_def list, edges : edge_def list, hyperedges : hyperedge_def list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-graphdef.id"></a>`id` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-graphdef.edgedefault"></a>`edgeDefault` | `edge_dir` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-graphdef.desc"></a>`desc` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-graphdef.data"></a>`data` | `data_entry list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-graphdef.nodes"></a>`nodes` | `node_def list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-graphdef.edges"></a>`edges` | `edge_def list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-graphdef.hyperedges"></a>`hyperedges` | `hyperedge_def list` |  |

### <a name="type-node_def"></a>`node_def`

```sml
datatype node_def = NodeDef of {
  id : string,
  desc : string option,
  data : data_entry list,
  ports : port_def list,
  subgraph : graph_def option
}
```

GraphML `<node>` declaration, optionally containing a nested `<graph>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nodedef"></a>`NodeDef` | `{ id : string, desc : string option, data : data_entry list, ports : port_def list, subgraph : graph_def option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nodedef.id"></a>`id` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nodedef.desc"></a>`desc` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nodedef.data"></a>`data` | `data_entry list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nodedef.ports"></a>`ports` | `port_def list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nodedef.subgraph"></a>`subgraph` | `graph_def option` |  |

### <a name="type-document"></a>`document`

```sml
type document = {
  keys : key_def list,
  data : data_entry list,
  desc : string option,
  graphs : graph_def list
}
```

Parsed GraphML document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.keys"></a>`keys` | `key_def list` |  |
| <a name="fld-document.data"></a>`data` | `data_entry list` |  |
| <a name="fld-document.desc"></a>`desc` | `string option` |  |
| <a name="fld-document.graphs"></a>`graphs` | `graph_def list` |  |

### <a name="type-node_payload"></a>`node_payload`

```sml
type node_payload = {
  mlId : string,
  desc : string option,
  data : data_entry list,
  ports : port_def list
}
```

Node payload produced by [`toGraph`](#val-tograph).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node_payload.mlid"></a>`mlId` | `string` |  |
| <a name="fld-node_payload.desc"></a>`desc` | `string option` |  |
| <a name="fld-node_payload.data"></a>`data` | `data_entry list` |  |
| <a name="fld-node_payload.ports"></a>`ports` | `port_def list` |  |

### <a name="type-edge_payload"></a>`edge_payload`

```sml
type edge_payload = {
  mlId : string option,
  desc : string option,
  srcPort : string option,
  dstPort : string option,
  data : data_entry list
}
```

Edge payload produced by [`toGraph`](#val-tograph).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_payload.mlid"></a>`mlId` | `string option` |  |
| <a name="fld-edge_payload.desc"></a>`desc` | `string option` |  |
| <a name="fld-edge_payload.srcport"></a>`srcPort` | `string option` |  |
| <a name="fld-edge_payload.dstport"></a>`dstPort` | `string option` |  |
| <a name="fld-edge_payload.data"></a>`data` | `data_entry list` |  |

### <a name="type-hyperedge_payload"></a>`hyperedge_payload`

```sml
type hyperedge_payload = {
  mlId : string option,
  desc : string option,
  endpoints : endpoint_def list,
  data : data_entry list
}
```

Hyperedge payload produced by [`toHypergraph`](#val-tohypergraph).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hyperedge_payload.mlid"></a>`mlId` | `string option` |  |
| <a name="fld-hyperedge_payload.desc"></a>`desc` | `string option` |  |
| <a name="fld-hyperedge_payload.endpoints"></a>`endpoints` | `endpoint_def list` |  |
| <a name="fld-hyperedge_payload.data"></a>`data` | `data_entry list` |  |

## Decoding &amp; Encoding

### <a name="val-decode"></a>`decode`

```sml
val decode : string -> document
```

`decode text` parses a GraphML document string using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed XML/GraphML or resource limit violations.

**Example** `length (#graphs (decode "<graphml><graph edgedefault=\"directed\"><node id=\"a\"/></graph></graphml>")) = 1`

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : GraphIoLimits.limits -> string -> document
```

`decodeWith lim text` parses a GraphML document string enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed XML/GraphML or limit violations.

### <a name="val-decodefile"></a>`decodeFile`

```sml
val decodeFile : GraphIoLimits.limits -> string -> document
```

`decodeFile lim path` reads and parses a GraphML file from `path` enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on I/O, syntax, validation, or limit errors.

### <a name="val-encode"></a>`encode`

```sml
val encode : document -> string
```

`encode doc` serializes `doc` as compact W3C GraphML 1.1 XML.

### <a name="val-encodepretty"></a>`encodePretty`

```sml
val encodePretty : int -> document -> string
```

`encodePretty width doc` serializes `doc` as pretty-printed W3C GraphML 1.1 XML at width `width`.

### <a name="val-encodefile"></a>`encodeFile`

```sml
val encodeFile : string -> document -> unit
```

`encodeFile path doc` atomically writes `encode doc` to `path`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on I/O failure.

## Typed Key &amp; Data Resolution

### <a name="val-resolvedata"></a>`resolveData`

```sml
val resolveData : key_def list -> data_entry list -> string -> data_value option
```

`resolveData keys entries keyId` returns the explicit value for `keyId` in `entries`, or its key default if declared.

### <a name="val-getstring"></a>`getString`

```sml
val getString : key_def list -> data_entry list -> string -> string option
```

`getString keys entries keyId` resolves `keyId` as a plain string if present and textual.

### <a name="val-getint"></a>`getInt`

```sml
val getInt : key_def list -> data_entry list -> string -> int option
```

`getInt keys entries keyId` resolves `keyId` as an integer if valid.

### <a name="val-getreal"></a>`getReal`

```sml
val getReal : key_def list -> data_entry list -> string -> real option
```

`getReal keys entries keyId` resolves `keyId` as a finite real if valid.

### <a name="val-getbool"></a>`getBool`

```sml
val getBool : key_def list -> data_entry list -> string -> bool option
```

`getBool keys entries keyId` resolves `keyId` as a boolean (`true`/`false`/`1`/`0`) if valid.

## Graph Conversion

### <a name="val-tograph"></a>`toGraph`

```sml
val toGraph : document -> {
  graph : (node_payload, edge_payload) Graph.t,
  hierarchy : GraphHierarchy.t,
  clusterMap : (GraphHierarchy.cluster_id * string option) list,
  hyperedges : hyperedge_def list,
  keys : key_def list
}
```

`toGraph doc` converts `doc` into a [`Graph.t`](../../graph/sig/GRAPH.md#type-t), compound [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t), cluster map, and hyperedges.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on missing endpoints, duplicate node ids, or limit overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tograph.graph"></a>`graph` | `(node_payload, edge_payload) Graph.t` |  |
| <a name="fld-tograph.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` |  |
| <a name="fld-tograph.clustermap"></a>`clusterMap` | `(GraphHierarchy.cluster_id * string option) list` |  |
| <a name="fld-tograph.hyperedges"></a>`hyperedges` | `hyperedge_def list` |  |
| <a name="fld-tograph.keys"></a>`keys` | `key_def list` |  |

### <a name="val-tographwithlimits"></a>`toGraphWithLimits`

```sml
val toGraphWithLimits : GraphIoLimits.limits -> document -> {
  graph : (node_payload, edge_payload) Graph.t,
  hierarchy : GraphHierarchy.t,
  clusterMap : (GraphHierarchy.cluster_id * string option) list,
  hyperedges : hyperedge_def list,
  keys : key_def list
}
```

`toGraphWithLimits lim doc` converts `doc` to a graph and hierarchy enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid references or limit overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tographwithlimits.graph"></a>`graph` | `(node_payload, edge_payload) Graph.t` |  |
| <a name="fld-tographwithlimits.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` |  |
| <a name="fld-tographwithlimits.clustermap"></a>`clusterMap` | `(GraphHierarchy.cluster_id * string option) list` |  |
| <a name="fld-tographwithlimits.hyperedges"></a>`hyperedges` | `hyperedge_def list` |  |
| <a name="fld-tographwithlimits.keys"></a>`keys` | `key_def list` |  |

### <a name="val-tohypergraph"></a>`toHypergraph`

```sml
val toHypergraph : document -> (node_payload, hyperedge_payload) GraphHyper.t
```

`toHypergraph doc` extracts all nodes and hyperedges of `doc` into a [`GraphHyper.t`](../../graph/sig/GRAPH_HYPER.md#type-t).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on missing endpoint references or limit overflow.

### <a name="val-fromgraph"></a>`fromGraph`

```sml
val fromGraph : {
  id : string option,
  keys : key_def list,
  graph : (node_payload, edge_payload) Graph.t,
  hierarchy : GraphHierarchy.t option
} -> document
```

`fromGraph spec` builds a GraphML [`document`](#type-document) from a [`Graph.t`](../../graph/sig/GRAPH.md#type-t) and optional compound [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgraph.id"></a>`id` | `string option` |  |
| <a name="fld-fromgraph.keys"></a>`keys` | `key_def list` |  |
| <a name="fld-fromgraph.graph"></a>`graph` | `(node_payload, edge_payload) Graph.t` |  |
| <a name="fld-fromgraph.hierarchy"></a>`hierarchy` | `GraphHierarchy.t option` |  |

---

<sub>Generated by runedoc from lib/graphio/graphml\_sig.sml; do not edit.</sub>
