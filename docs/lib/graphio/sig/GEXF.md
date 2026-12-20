# signature GEXF

[Graph Formats](../README.md) &rsaquo; Data formats &rsaquo; **GEXF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/graphio/gexf\_sig.sml](../../../../lib/graphio/gexf_sig.sml) |

## Synopsis

```sml
signature GEXF
structure Gexf :> GEXF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Gexf`](../str/Gexf.md) | Gephi GEXF 1.2/1.3 reader, writer, dynamic temporal interval extractor, compound hierarchy builder, and `viz:*` extension preservation. | [lib/graphio/gexf.sml](../../../../lib/graphio/gexf.sml) |

Gephi GEXF 1.2/1.3 reader, writer, dynamic temporal interval extractor,
compound hierarchy builder, and `viz:*` extension preservation.

## Contents

[Decoding &amp; Encoding](#decoding--encoding) &middot;
[Temporal &amp; Attribute Helpers](#temporal--attribute-helpers) &middot;
[Graph &amp; Dynamic Conversion](#graph--dynamic-conversion)

## Interface

<pre>
signature GEXF =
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
  datatype <a href="#type-mode">mode</a> =
      <a href="#con-modestatic">ModeStatic</a>
    | <a href="#con-modedynamic">ModeDynamic</a>
  datatype <a href="#type-default_edge_type">default_edge_type</a> =
      <a href="#con-directed">Directed</a>
    | <a href="#con-undirected">Undirected</a>
    | <a href="#con-mutual">Mutual</a>
  datatype <a href="#type-time_format">time_format</a> =
      <a href="#con-timeinteger">TimeInteger</a>
    | <a href="#con-timedouble">TimeDouble</a>
    | <a href="#con-timefloat">TimeFloat</a>
    | <a href="#con-timedate">TimeDate</a>
    | <a href="#con-timedatetime">TimeDateTime</a>
  datatype <a href="#type-time_repr">time_repr</a> =
      <a href="#con-reprinterval">ReprInterval</a>
    | <a href="#con-reprtimestamp">ReprTimestamp</a>
  datatype <a href="#type-attr_class">attr_class</a> =
      <a href="#con-classnode">ClassNode</a>
    | <a href="#con-classedge">ClassEdge</a>
  datatype <a href="#type-attr_type">attr_type</a> =
      <a href="#con-attrinteger">AttrInteger</a>
    | <a href="#con-attrlong">AttrLong</a>
    | <a href="#con-attrdouble">AttrDouble</a>
    | <a href="#con-attrfloat">AttrFloat</a>
    | <a href="#con-attrboolean">AttrBoolean</a>
    | <a href="#con-attrstring">AttrString</a>
    | <a href="#con-attrliststring">AttrListString</a>
    | <a href="#con-attranyuri">AttrAnyUri</a>
  type <a href="#type-spell">spell</a> = {
    <a href="#fld-spell.starttime">startTime</a> : string option,
    <a href="#fld-spell.endtime">endTime</a> : string option,
    <a href="#fld-spell.timestamp">timestamp</a> : string option,
    <a href="#fld-spell.startopen">startOpen</a> : bool,
    <a href="#fld-spell.endopen">endOpen</a> : bool
  }
  type <a href="#type-att_value">att_value</a> = {
    <a href="#fld-att_value.attrfor">attrFor</a> : string,
    <a href="#fld-att_value.value">value</a> : string,
    <a href="#fld-att_value.starttime">startTime</a> : string option,
    <a href="#fld-att_value.endtime">endTime</a> : string option,
    <a href="#fld-att_value.timestamp">timestamp</a> : string option
  }
  type <a href="#type-attr_def">attr_def</a> = {
    <a href="#fld-attr_def.id">id</a> : string,
    <a href="#fld-attr_def.title">title</a> : string,
    <a href="#fld-attr_def.attrtype">attrType</a> : attr_type,
    <a href="#fld-attr_def.defaultval">defaultVal</a> : string option,
    <a href="#fld-attr_def.options">options</a> : string option
  }
  type <a href="#type-attr_set">attr_set</a> = {
    <a href="#fld-attr_set.attrclass">attrClass</a> : attr_class,
    <a href="#fld-attr_set.mode">mode</a> : mode,
    <a href="#fld-attr_set.attrs">attrs</a> : attr_def list
  }
  type <a href="#type-meta">meta</a> = {
    <a href="#fld-meta.creator">creator</a> : string option,
    <a href="#fld-meta.description">description</a> : string option,
    <a href="#fld-meta.keywords">keywords</a> : string option,
    <a href="#fld-meta.lastmodifieddate">lastModifiedDate</a> : string option
  }
  type <a href="#type-edge_def">edge_def</a> = {
    <a href="#fld-edge_def.id">id</a> : string option,
    <a href="#fld-edge_def.source">source</a> : string,
    <a href="#fld-edge_def.target">target</a> : string,
    <a href="#fld-edge_def.edgetype">edgeType</a> : default_edge_type option,
    <a href="#fld-edge_def.label">label</a> : string option,
    <a href="#fld-edge_def.weight">weight</a> : real option,
    <a href="#fld-edge_def.starttime">startTime</a> : string option,
    <a href="#fld-edge_def.endtime">endTime</a> : string option,
    <a href="#fld-edge_def.timestamp">timestamp</a> : string option,
    <a href="#fld-edge_def.spells">spells</a> : spell list,
    <a href="#fld-edge_def.attvalues">attvalues</a> : att_value list,
    <a href="#fld-edge_def.extensions">extensions</a> : ext_elem list
  }
  datatype <a href="#type-node_def">node_def</a> = <a href="#con-gexfnode">GexfNode</a> of {
    <a href="#fld-gexfnode.id">id</a> : string,
    <a href="#fld-gexfnode.label">label</a> : string option,
    <a href="#fld-gexfnode.pid">pid</a> : string option,
    <a href="#fld-gexfnode.parents">parents</a> : string list,
    <a href="#fld-gexfnode.starttime">startTime</a> : string option,
    <a href="#fld-gexfnode.endtime">endTime</a> : string option,
    <a href="#fld-gexfnode.timestamp">timestamp</a> : string option,
    <a href="#fld-gexfnode.spells">spells</a> : spell list,
    <a href="#fld-gexfnode.attvalues">attvalues</a> : att_value list,
    <a href="#fld-gexfnode.children">children</a> : node_def list,
    <a href="#fld-gexfnode.edges">edges</a> : edge_def list,
    <a href="#fld-gexfnode.extensions">extensions</a> : ext_elem list
  }
  type <a href="#type-graph_def">graph_def</a> = {
    <a href="#fld-graph_def.mode">mode</a> : mode,
    <a href="#fld-graph_def.defaultedgetype">defaultEdgeType</a> : default_edge_type,
    <a href="#fld-graph_def.timeformat">timeFormat</a> : time_format,
    <a href="#fld-graph_def.timerepr">timeRepr</a> : time_repr,
    <a href="#fld-graph_def.starttime">startTime</a> : string option,
    <a href="#fld-graph_def.endtime">endTime</a> : string option,
    <a href="#fld-graph_def.attributesets">attributeSets</a> : attr_set list,
    <a href="#fld-graph_def.nodes">nodes</a> : node_def list,
    <a href="#fld-graph_def.edges">edges</a> : edge_def list
  }
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.version">version</a> : string,
    <a href="#fld-document.meta">meta</a> : meta option,
    <a href="#fld-document.graph">graph</a> : graph_def
  }
  type <a href="#type-node_payload">node_payload</a> = {
    <a href="#fld-node_payload.gexfid">gexfId</a> : string,
    <a href="#fld-node_payload.label">label</a> : string option,
    <a href="#fld-node_payload.attvalues">attvalues</a> : att_value list,
    <a href="#fld-node_payload.extensions">extensions</a> : ext_elem list
  }
  type <a href="#type-edge_payload">edge_payload</a> = {
    <a href="#fld-edge_payload.gexfid">gexfId</a> : string option,
    <a href="#fld-edge_payload.label">label</a> : string option,
    <a href="#fld-edge_payload.weight">weight</a> : real,
    <a href="#fld-edge_payload.attvalues">attvalues</a> : att_value list,
    <a href="#fld-edge_payload.extensions">extensions</a> : ext_elem list
  }
  val <a href="#val-decode">decode</a> : string -&gt; document
  val <a href="#val-decodewith">decodeWith</a> : GraphIoLimits.limits -&gt; string -&gt; document
  val <a href="#val-decodefile">decodeFile</a> : GraphIoLimits.limits -&gt; string -&gt; document
  val <a href="#val-encode">encode</a> : document -&gt; string
  val <a href="#val-encodepretty">encodePretty</a> : int -&gt; document -&gt; string
  val <a href="#val-encodefile">encodeFile</a> : string -&gt; document -&gt; unit
  val <a href="#val-parsetime">parseTime</a> : time_format -&gt; string -&gt; real
  val <a href="#val-attvaluesat">attvaluesAt</a> : time_format -&gt; real -&gt; att_value list -&gt; att_value list
  val <a href="#val-tograph">toGraph</a> : document -&gt; {
    <a href="#fld-tograph.graph">graph</a> : (node_payload, edge_payload) Graph.t,
    <a href="#fld-tograph.hierarchy">hierarchy</a> : GraphHierarchy.t,
    <a href="#fld-tograph.nodeids">nodeIds</a> : (string * Graph.node_id) list
  }
  val <a href="#val-tographwithlimits">toGraphWithLimits</a> : GraphIoLimits.limits -&gt; document -&gt; {
    <a href="#fld-tographwithlimits.graph">graph</a> : (node_payload, edge_payload) Graph.t,
    <a href="#fld-tographwithlimits.hierarchy">hierarchy</a> : GraphHierarchy.t,
    <a href="#fld-tographwithlimits.nodeids">nodeIds</a> : (string * Graph.node_id) list
  }
  val <a href="#val-todynamic">toDynamic</a> : document -&gt; (node_payload, edge_payload) GraphDynamic.t
  val <a href="#val-todynamicwithlimits">toDynamicWithLimits</a> : GraphIoLimits.limits -&gt; document -&gt; (node_payload, edge_payload) GraphDynamic.t
  val <a href="#val-fromgraph">fromGraph</a> : {
    <a href="#fld-fromgraph.meta">meta</a> : meta option,
    <a href="#fld-fromgraph.attributesets">attributeSets</a> : attr_set list,
    <a href="#fld-fromgraph.graph">graph</a> : (node_payload, edge_payload) Graph.t,
    <a href="#fld-fromgraph.hierarchy">hierarchy</a> : GraphHierarchy.t option
  } -&gt; document
  val <a href="#val-fromdynamic">fromDynamic</a> : {
    <a href="#fld-fromdynamic.meta">meta</a> : meta option,
    <a href="#fld-fromdynamic.attributesets">attributeSets</a> : attr_set list,
    <a href="#fld-fromdynamic.dynamic">dynamic</a> : (node_payload, edge_payload) GraphDynamic.t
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

Attribute inside a preserved GEXF-native XML extension element.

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

GEXF-native XML extension node preserving `<viz:*>` and custom foreign elements.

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

Record representation of a preserved GEXF-native extension element.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ext_elem.uri"></a>`uri` | `string option` |  |
| <a name="fld-ext_elem.prefix"></a>`prefix` | `string option` |  |
| <a name="fld-ext_elem.localname"></a>`localName` | `string` |  |
| <a name="fld-ext_elem.attrs"></a>`attrs` | `ext_attr list` |  |
| <a name="fld-ext_elem.children"></a>`children` | `ext_node list` |  |

### <a name="type-mode"></a>`mode`

```sml
datatype mode =
    ModeStatic
  | ModeDynamic
```

GEXF `<graph mode="...">` and `<attributes mode="...">` temporal mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-modestatic"></a>`ModeStatic` |  |  |
| <a name="con-modedynamic"></a>`ModeDynamic` |  |  |

### <a name="type-default_edge_type"></a>`default_edge_type`

```sml
datatype default_edge_type =
    Directed
  | Undirected
  | Mutual
```

GEXF edge directionality.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-directed"></a>`Directed` |  |  |
| <a name="con-undirected"></a>`Undirected` |  |  |
| <a name="con-mutual"></a>`Mutual` |  |  |

### <a name="type-time_format"></a>`time_format`

```sml
datatype time_format =
    TimeInteger
  | TimeDouble
  | TimeFloat
  | TimeDate
  | TimeDateTime
```

GEXF `timeformat` coordinate encoding.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-timeinteger"></a>`TimeInteger` |  |  |
| <a name="con-timedouble"></a>`TimeDouble` |  |  |
| <a name="con-timefloat"></a>`TimeFloat` |  |  |
| <a name="con-timedate"></a>`TimeDate` |  |  |
| <a name="con-timedatetime"></a>`TimeDateTime` |  |  |

### <a name="type-time_repr"></a>`time_repr`

```sml
datatype time_repr =
    ReprInterval
  | ReprTimestamp
```

GEXF 1.3 `timerepresentation` mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-reprinterval"></a>`ReprInterval` |  |  |
| <a name="con-reprtimestamp"></a>`ReprTimestamp` |  |  |

### <a name="type-attr_class"></a>`attr_class`

```sml
datatype attr_class =
    ClassNode
  | ClassEdge
```

Target class for a GEXF `<attributes>` block.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classnode"></a>`ClassNode` |  |  |
| <a name="con-classedge"></a>`ClassEdge` |  |  |

### <a name="type-attr_type"></a>`attr_type`

```sml
datatype attr_type =
    AttrInteger
  | AttrLong
  | AttrDouble
  | AttrFloat
  | AttrBoolean
  | AttrString
  | AttrListString
  | AttrAnyUri
```

GEXF `<attribute type="...">` scalar type.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-attrinteger"></a>`AttrInteger` |  |  |
| <a name="con-attrlong"></a>`AttrLong` |  |  |
| <a name="con-attrdouble"></a>`AttrDouble` |  |  |
| <a name="con-attrfloat"></a>`AttrFloat` |  |  |
| <a name="con-attrboolean"></a>`AttrBoolean` |  |  |
| <a name="con-attrstring"></a>`AttrString` |  |  |
| <a name="con-attrliststring"></a>`AttrListString` |  |  |
| <a name="con-attranyuri"></a>`AttrAnyUri` |  |  |

### <a name="type-spell"></a>`spell`

```sml
type spell = {
  startTime : string option,
  endTime : string option,
  timestamp : string option,
  startOpen : bool,
  endOpen : bool
}
```

GEXF `<spell>` temporal validity interval or timestamp.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spell.starttime"></a>`startTime` | `string option` |  |
| <a name="fld-spell.endtime"></a>`endTime` | `string option` |  |
| <a name="fld-spell.timestamp"></a>`timestamp` | `string option` |  |
| <a name="fld-spell.startopen"></a>`startOpen` | `bool` |  |
| <a name="fld-spell.endopen"></a>`endOpen` | `bool` |  |

### <a name="type-att_value"></a>`att_value`

```sml
type att_value = {
  attrFor : string,
  value : string,
  startTime : string option,
  endTime : string option,
  timestamp : string option
}
```

GEXF `<attvalue>` entry, optionally scoped to a temporal interval or timestamp.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-att_value.attrfor"></a>`attrFor` | `string` |  |
| <a name="fld-att_value.value"></a>`value` | `string` |  |
| <a name="fld-att_value.starttime"></a>`startTime` | `string option` |  |
| <a name="fld-att_value.endtime"></a>`endTime` | `string option` |  |
| <a name="fld-att_value.timestamp"></a>`timestamp` | `string option` |  |

### <a name="type-attr_def"></a>`attr_def`

```sml
type attr_def = {
  id : string,
  title : string,
  attrType : attr_type,
  defaultVal : string option,
  options : string option
}
```

GEXF `<attribute>` schema definition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attr_def.id"></a>`id` | `string` |  |
| <a name="fld-attr_def.title"></a>`title` | `string` |  |
| <a name="fld-attr_def.attrtype"></a>`attrType` | `attr_type` |  |
| <a name="fld-attr_def.defaultval"></a>`defaultVal` | `string option` |  |
| <a name="fld-attr_def.options"></a>`options` | `string option` |  |

### <a name="type-attr_set"></a>`attr_set`

```sml
type attr_set = {
  attrClass : attr_class,
  mode : mode,
  attrs : attr_def list
}
```

GEXF `<attributes>` schema group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attr_set.attrclass"></a>`attrClass` | `attr_class` |  |
| <a name="fld-attr_set.mode"></a>`mode` | `mode` |  |
| <a name="fld-attr_set.attrs"></a>`attrs` | `attr_def list` |  |

### <a name="type-meta"></a>`meta`

```sml
type meta = {
  creator : string option,
  description : string option,
  keywords : string option,
  lastModifiedDate : string option
}
```

GEXF `<meta>` header block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meta.creator"></a>`creator` | `string option` |  |
| <a name="fld-meta.description"></a>`description` | `string option` |  |
| <a name="fld-meta.keywords"></a>`keywords` | `string option` |  |
| <a name="fld-meta.lastmodifieddate"></a>`lastModifiedDate` | `string option` |  |

### <a name="type-edge_def"></a>`edge_def`

```sml
type edge_def = {
  id : string option,
  source : string,
  target : string,
  edgeType : default_edge_type option,
  label : string option,
  weight : real option,
  startTime : string option,
  endTime : string option,
  timestamp : string option,
  spells : spell list,
  attvalues : att_value list,
  extensions : ext_elem list
}
```

GEXF `<edge>` element with optional temporal spells and preserved extensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_def.id"></a>`id` | `string option` |  |
| <a name="fld-edge_def.source"></a>`source` | `string` |  |
| <a name="fld-edge_def.target"></a>`target` | `string` |  |
| <a name="fld-edge_def.edgetype"></a>`edgeType` | `default_edge_type option` |  |
| <a name="fld-edge_def.label"></a>`label` | `string option` |  |
| <a name="fld-edge_def.weight"></a>`weight` | `real option` |  |
| <a name="fld-edge_def.starttime"></a>`startTime` | `string option` |  |
| <a name="fld-edge_def.endtime"></a>`endTime` | `string option` |  |
| <a name="fld-edge_def.timestamp"></a>`timestamp` | `string option` |  |
| <a name="fld-edge_def.spells"></a>`spells` | `spell list` |  |
| <a name="fld-edge_def.attvalues"></a>`attvalues` | `att_value list` |  |
| <a name="fld-edge_def.extensions"></a>`extensions` | `ext_elem list` |  |

### <a name="type-node_def"></a>`node_def`

```sml
datatype node_def = GexfNode of {
  id : string,
  label : string option,
  pid : string option,
  parents : string list,
  startTime : string option,
  endTime : string option,
  timestamp : string option,
  spells : spell list,
  attvalues : att_value list,
  children : node_def list,
  edges : edge_def list,
  extensions : ext_elem list
}
```

GEXF `<node>` element supporting nested child `<nodes>`, `<parents>`, spells, and extensions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gexfnode"></a>`GexfNode` | `{ id : string, label : string option, pid : string option, parents : string list, startTime : string option, endTime : string option, timestamp : string option, spells : spell list, attvalues : att_value list, children : node_def list, edges : edge_def list, extensions : ext_elem list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.id"></a>`id` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.label"></a>`label` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.pid"></a>`pid` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.parents"></a>`parents` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.starttime"></a>`startTime` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.endtime"></a>`endTime` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.timestamp"></a>`timestamp` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.spells"></a>`spells` | `spell list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.attvalues"></a>`attvalues` | `att_value list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.children"></a>`children` | `node_def list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.edges"></a>`edges` | `edge_def list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gexfnode.extensions"></a>`extensions` | `ext_elem list` |  |

### <a name="type-graph_def"></a>`graph_def`

```sml
type graph_def = {
  mode : mode,
  defaultEdgeType : default_edge_type,
  timeFormat : time_format,
  timeRepr : time_repr,
  startTime : string option,
  endTime : string option,
  attributeSets : attr_set list,
  nodes : node_def list,
  edges : edge_def list
}
```

GEXF `<graph>` body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graph_def.mode"></a>`mode` | `mode` |  |
| <a name="fld-graph_def.defaultedgetype"></a>`defaultEdgeType` | `default_edge_type` |  |
| <a name="fld-graph_def.timeformat"></a>`timeFormat` | `time_format` |  |
| <a name="fld-graph_def.timerepr"></a>`timeRepr` | `time_repr` |  |
| <a name="fld-graph_def.starttime"></a>`startTime` | `string option` |  |
| <a name="fld-graph_def.endtime"></a>`endTime` | `string option` |  |
| <a name="fld-graph_def.attributesets"></a>`attributeSets` | `attr_set list` |  |
| <a name="fld-graph_def.nodes"></a>`nodes` | `node_def list` |  |
| <a name="fld-graph_def.edges"></a>`edges` | `edge_def list` |  |

### <a name="type-document"></a>`document`

```sml
type document = {
  version : string,
  meta : meta option,
  graph : graph_def
}
```

Parsed GEXF document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.version"></a>`version` | `string` |  |
| <a name="fld-document.meta"></a>`meta` | `meta option` |  |
| <a name="fld-document.graph"></a>`graph` | `graph_def` |  |

### <a name="type-node_payload"></a>`node_payload`

```sml
type node_payload = {
  gexfId : string,
  label : string option,
  attvalues : att_value list,
  extensions : ext_elem list
}
```

Node payload extracted by [`toGraph`](#val-tograph) and [`toDynamic`](#val-todynamic).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node_payload.gexfid"></a>`gexfId` | `string` |  |
| <a name="fld-node_payload.label"></a>`label` | `string option` |  |
| <a name="fld-node_payload.attvalues"></a>`attvalues` | `att_value list` |  |
| <a name="fld-node_payload.extensions"></a>`extensions` | `ext_elem list` |  |

### <a name="type-edge_payload"></a>`edge_payload`

```sml
type edge_payload = {
  gexfId : string option,
  label : string option,
  weight : real,
  attvalues : att_value list,
  extensions : ext_elem list
}
```

Edge payload extracted by [`toGraph`](#val-tograph) and [`toDynamic`](#val-todynamic).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_payload.gexfid"></a>`gexfId` | `string option` |  |
| <a name="fld-edge_payload.label"></a>`label` | `string option` |  |
| <a name="fld-edge_payload.weight"></a>`weight` | `real` |  |
| <a name="fld-edge_payload.attvalues"></a>`attvalues` | `att_value list` |  |
| <a name="fld-edge_payload.extensions"></a>`extensions` | `ext_elem list` |  |

## Decoding &amp; Encoding

### <a name="val-decode"></a>`decode`

```sml
val decode : string -> document
```

`decode text` parses a GEXF 1.2/1.3 XML string using [`GraphIoLimits.defaultLimits`](../sig/GRAPH_IO_LIMITS.md#val-defaultlimits).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed XML/GEXF or resource limit violations.

**Example** `length (#nodes (#graph (decode "<gexf version=\"1.3\"><graph><nodes><node id=\"0\" label=\"a\"/></nodes></graph></gexf>"))) = 1`

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : GraphIoLimits.limits -> string -> document
```

`decodeWith lim text` parses a GEXF XML string enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed XML/GEXF or limit violations.

### <a name="val-decodefile"></a>`decodeFile`

```sml
val decodeFile : GraphIoLimits.limits -> string -> document
```

`decodeFile lim path` reads and parses a GEXF file from `path` enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on I/O, syntax, validation, or limit errors.

### <a name="val-encode"></a>`encode`

```sml
val encode : document -> string
```

`encode doc` serializes `doc` as compact GEXF 1.3 XML.

### <a name="val-encodepretty"></a>`encodePretty`

```sml
val encodePretty : int -> document -> string
```

`encodePretty width doc` serializes `doc` as pretty-printed GEXF 1.3 XML at width `width`.

### <a name="val-encodefile"></a>`encodeFile`

```sml
val encodeFile : string -> document -> unit
```

`encodeFile path doc` atomically writes `encode doc` to `path`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on I/O failure.

## Temporal &amp; Attribute Helpers

### <a name="val-parsetime"></a>`parseTime`

```sml
val parseTime : time_format -> string -> real
```

`parseTime fmt s` converts a GEXF time literal `s` under `fmt` to a monotonic finite real timestamp.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) with `ValidationError` if `s` is malformed under `fmt`.

**Example** `Real.== (parseTime TimeDouble "12.5", 12.5)`

### <a name="val-attvaluesat"></a>`attvaluesAt`

```sml
val attvaluesAt : time_format -> real -> att_value list -> att_value list
```

`attvaluesAt fmt t vals` returns the [`att_value`](#type-att_value) entries active at instant `t`.

## Graph &amp; Dynamic Conversion

### <a name="val-tograph"></a>`toGraph`

```sml
val toGraph : document -> {
  graph : (node_payload, edge_payload) Graph.t,
  hierarchy : GraphHierarchy.t,
  nodeIds : (string * Graph.node_id) list
}
```

`toGraph doc` extracts the static topology, hierarchy, and node-id mapping from `doc`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on missing node references, duplicate ids, or limit overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tograph.graph"></a>`graph` | `(node_payload, edge_payload) Graph.t` |  |
| <a name="fld-tograph.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` |  |
| <a name="fld-tograph.nodeids"></a>`nodeIds` | `(string * Graph.node_id) list` |  |

### <a name="val-tographwithlimits"></a>`toGraphWithLimits`

```sml
val toGraphWithLimits : GraphIoLimits.limits -> document -> {
  graph : (node_payload, edge_payload) Graph.t,
  hierarchy : GraphHierarchy.t,
  nodeIds : (string * Graph.node_id) list
}
```

`toGraphWithLimits lim doc` extracts the static topology and hierarchy enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid references or limit overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tographwithlimits.graph"></a>`graph` | `(node_payload, edge_payload) Graph.t` |  |
| <a name="fld-tographwithlimits.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` |  |
| <a name="fld-tographwithlimits.nodeids"></a>`nodeIds` | `(string * Graph.node_id) list` |  |

### <a name="val-todynamic"></a>`toDynamic`

```sml
val toDynamic : document -> (node_payload, edge_payload) GraphDynamic.t
```

`toDynamic doc` converts a GEXF document (spells, timestamps, and dynamic attributes) into [`GraphDynamic.t`](../../graph/sig/GRAPH_DYNAMIC.md#type-t).

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed time literals, missing endpoints, or limit overflow.

### <a name="val-todynamicwithlimits"></a>`toDynamicWithLimits`

```sml
val toDynamicWithLimits : GraphIoLimits.limits -> document -> (node_payload, edge_payload) GraphDynamic.t
```

`toDynamicWithLimits lim doc` converts `doc` into [`GraphDynamic.t`](../../graph/sig/GRAPH_DYNAMIC.md#type-t) enforcing `lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed time literals, missing endpoints, or limit overflow.

### <a name="val-fromgraph"></a>`fromGraph`

```sml
val fromGraph : {
  meta : meta option,
  attributeSets : attr_set list,
  graph : (node_payload, edge_payload) Graph.t,
  hierarchy : GraphHierarchy.t option
} -> document
```

`fromGraph spec` constructs a static GEXF 1.3 [`document`](#type-document) from a [`Graph.t`](../../graph/sig/GRAPH.md#type-t) and optional [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgraph.meta"></a>`meta` | `meta option` |  |
| <a name="fld-fromgraph.attributesets"></a>`attributeSets` | `attr_set list` |  |
| <a name="fld-fromgraph.graph"></a>`graph` | `(node_payload, edge_payload) Graph.t` |  |
| <a name="fld-fromgraph.hierarchy"></a>`hierarchy` | `GraphHierarchy.t option` |  |

### <a name="val-fromdynamic"></a>`fromDynamic`

```sml
val fromDynamic : {
  meta : meta option,
  attributeSets : attr_set list,
  dynamic : (node_payload, edge_payload) GraphDynamic.t
} -> document
```

`fromDynamic spec` constructs a dynamic GEXF 1.3 [`document`](#type-document) from a [`GraphDynamic.t`](../../graph/sig/GRAPH_DYNAMIC.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromdynamic.meta"></a>`meta` | `meta option` |  |
| <a name="fld-fromdynamic.attributesets"></a>`attributeSets` | `attr_set list` |  |
| <a name="fld-fromdynamic.dynamic"></a>`dynamic` | `(node_payload, edge_payload) GraphDynamic.t` |  |

---

<sub>Generated by runedoc from lib/graphio/gexf\_sig.sml; do not edit.</sub>
