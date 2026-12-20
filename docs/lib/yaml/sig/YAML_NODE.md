# signature YAML_NODE

[YAML](../README.md) &rsaquo; Data formats &rsaquo; **YAML_NODE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_node\_sig.sml](../../../../lib/yaml/yaml_node_sig.sml) |

## Synopsis

```sml
signature YAML_NODE
structure YamlNode :> YAML_NODE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YamlNode`](../str/YamlNode.md) |  | [lib/yaml/yaml\_node.sml](../../../../lib/yaml/yaml_node.sml) |

Cycle-safe YAML 1.2.2 Representation Graph preserving tags, anchors,
explicit aliases, presentation styles, directives, and source spans.

All types in [`YAML_NODE`](YAML_NODE.md) admit SML '97 polymorphic equality (`=`). Because
aliases remain explicit [`Alias`](#con-alias) nodes, cyclic YAML graphs (`&a [*a]`) and
alias-heavy documents are represented in O(input size) memory without
exponential expansion.

## Interface

<pre>
signature YAML_NODE =
sig
  type <a href="#type-scalar_data">scalar_data</a> = {
    <a href="#fld-scalar_data.anchor">anchor</a> : string option,
    <a href="#fld-scalar_data.tag">tag</a> : string option,
    <a href="#fld-scalar_data.value">value</a> : string,
    <a href="#fld-scalar_data.style">style</a> : YamlSchema.scalar_style,
    <a href="#fld-scalar_data.chomp">chomp</a> : YamlSchema.chomp,
    <a href="#fld-scalar_data.plainimplicit">plainImplicit</a> : bool,
    <a href="#fld-scalar_data.quotedimplicit">quotedImplicit</a> : bool,
    <a href="#fld-scalar_data.span">span</a> : YamlPos.span
  }
  type 'node <a href="#type-map_entry_data">map_entry_data</a> = {
    <a href="#fld-map_entry_data.key">key</a> : 'node,
    <a href="#fld-map_entry_data.value">value</a> : 'node
  }
  type 'node <a href="#type-seq_data">seq_data</a> = {
    <a href="#fld-seq_data.anchor">anchor</a> : string option,
    <a href="#fld-seq_data.tag">tag</a> : string option,
    <a href="#fld-seq_data.style">style</a> : YamlSchema.collection_style,
    <a href="#fld-seq_data.items">items</a> : 'node list,
    <a href="#fld-seq_data.span">span</a> : YamlPos.span
  }
  type 'node <a href="#type-map_data">map_data</a> = {
    <a href="#fld-map_data.anchor">anchor</a> : string option,
    <a href="#fld-map_data.tag">tag</a> : string option,
    <a href="#fld-map_data.style">style</a> : YamlSchema.collection_style,
    <a href="#fld-map_data.entries">entries</a> : 'node map_entry_data list,
    <a href="#fld-map_data.span">span</a> : YamlPos.span
  }
  datatype <a href="#type-node">node</a> =
      <a href="#con-scalar">Scalar</a> of scalar_data
    | <a href="#con-seq">Seq</a> of node seq_data
    | <a href="#con-map">Map</a> of node map_data
    | <a href="#con-alias">Alias</a> of {<a href="#fld-alias.name">name</a> : string, <a href="#fld-alias.span">span</a> : YamlPos.span}
  type <a href="#type-map_entry">map_entry</a> = node map_entry_data
  type <a href="#type-seq_node">seq_node</a> = node seq_data
  type <a href="#type-map_node">map_node</a> = node map_data
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.version">version</a> : YamlStream.version option,
    <a href="#fld-document.tags">tags</a> : YamlStream.tag_directive list,
    <a href="#fld-document.explicitstart">explicitStart</a> : bool,
    <a href="#fld-document.explicitend">explicitEnd</a> : bool,
    <a href="#fld-document.root">root</a> : node,
    <a href="#fld-document.span">span</a> : YamlPos.span
  }
  type <a href="#type-stream">stream</a> = {
    <a href="#fld-stream.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-stream.documents">documents</a> : document list
  }
  val <a href="#val-parse">parse</a> : string -&gt; document
  val <a href="#val-parsewith">parseWith</a> : YamlConfig.config -&gt; string -&gt; document
  val <a href="#val-parsestream">parseStream</a> : string -&gt; stream
  val <a href="#val-parsestreamwith">parseStreamWith</a> : YamlConfig.config -&gt; string -&gt; stream
  val <a href="#val-parsebytes">parseBytes</a> : YamlConfig.config -&gt; Word8Vector.vector -&gt; stream
  val <a href="#val-parsefile">parseFile</a> : YamlConfig.config -&gt; string -&gt; stream
  val <a href="#val-fromevents">fromEvents</a> : (YamlStream.event * YamlPos.span) list -&gt; stream
  val <a href="#val-toevents">toEvents</a> : stream -&gt; YamlStream.event list
  val <a href="#val-encode">encode</a> : YamlConfig.emit_config -&gt; stream -&gt; string
  val <a href="#val-encodedoc">encodeDoc</a> : YamlConfig.emit_config -&gt; document -&gt; string
  val <a href="#val-anchorof">anchorOf</a> : node -&gt; string option
  val <a href="#val-tagof">tagOf</a> : node -&gt; string option
  val <a href="#val-spanof">spanOf</a> : node -&gt; YamlPos.span
  val <a href="#val-anchorsof">anchorsOf</a> : document -&gt; (string * node) list
  val <a href="#val-hascycles">hasCycles</a> : document -&gt; bool
end
</pre>

### <a name="type-scalar_data"></a>`scalar_data`

```sml
type scalar_data = {
  anchor : string option,
  tag : string option,
  value : string,
  style : YamlSchema.scalar_style,
  chomp : YamlSchema.chomp,
  plainImplicit : bool,
  quotedImplicit : bool,
  span : YamlPos.span
}
```

A YAML scalar node with full presentation metadata and source span.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scalar_data.anchor"></a>`anchor` | `string option` |  |
| <a name="fld-scalar_data.tag"></a>`tag` | `string option` |  |
| <a name="fld-scalar_data.value"></a>`value` | `string` |  |
| <a name="fld-scalar_data.style"></a>`style` | `YamlSchema.scalar_style` |  |
| <a name="fld-scalar_data.chomp"></a>`chomp` | `YamlSchema.chomp` |  |
| <a name="fld-scalar_data.plainimplicit"></a>`plainImplicit` | `bool` |  |
| <a name="fld-scalar_data.quotedimplicit"></a>`quotedImplicit` | `bool` |  |
| <a name="fld-scalar_data.span"></a>`span` | `YamlPos.span` |  |

### <a name="type-map_entry_data"></a>`map_entry_data`

```sml
type 'node map_entry_data = {
  key : 'node,
  value : 'node
}
```

Parameterized mapping entry (`withtype` is forbidden in SML '97 signatures).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-map_entry_data.key"></a>`key` | `'node` |  |
| <a name="fld-map_entry_data.value"></a>`value` | `'node` |  |

### <a name="type-seq_data"></a>`seq_data`

```sml
type 'node seq_data = {
  anchor : string option,
  tag : string option,
  style : YamlSchema.collection_style,
  items : 'node list,
  span : YamlPos.span
}
```

Parameterized sequence node payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-seq_data.anchor"></a>`anchor` | `string option` |  |
| <a name="fld-seq_data.tag"></a>`tag` | `string option` |  |
| <a name="fld-seq_data.style"></a>`style` | `YamlSchema.collection_style` |  |
| <a name="fld-seq_data.items"></a>`items` | `'node list` |  |
| <a name="fld-seq_data.span"></a>`span` | `YamlPos.span` |  |

### <a name="type-map_data"></a>`map_data`

```sml
type 'node map_data = {
  anchor : string option,
  tag : string option,
  style : YamlSchema.collection_style,
  entries : 'node map_entry_data list,
  span : YamlPos.span
}
```

Parameterized mapping node payload preserving source entry order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-map_data.anchor"></a>`anchor` | `string option` |  |
| <a name="fld-map_data.tag"></a>`tag` | `string option` |  |
| <a name="fld-map_data.style"></a>`style` | `YamlSchema.collection_style` |  |
| <a name="fld-map_data.entries"></a>`entries` | `'node map_entry_data list` |  |
| <a name="fld-map_data.span"></a>`span` | `YamlPos.span` |  |

### <a name="type-node"></a>`node`

```sml
datatype node =
    Scalar of scalar_data
  | Seq of node seq_data
  | Map of node map_data
  | Alias of {name : string, span : YamlPos.span}
```

A YAML representation node (pure `eqtype`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-scalar"></a>`Scalar` | `scalar_data` |  |
| <a name="con-seq"></a>`Seq` | `node seq_data` |  |
| <a name="con-map"></a>`Map` | `node map_data` |  |
| <a name="con-alias"></a>`Alias` | `{name : string, span : YamlPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alias.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alias.span"></a>`span` | `YamlPos.span` |  |

### <a name="type-map_entry"></a>`map_entry`

```sml
type map_entry = node map_entry_data
```

Instantiated mapping entry type (`node map_entry_data`).

### <a name="type-seq_node"></a>`seq_node`

```sml
type seq_node = node seq_data
```

Instantiated sequence node payload (`node seq_data`).

### <a name="type-map_node"></a>`map_node`

```sml
type map_node = node map_data
```

Instantiated mapping node payload (`node map_data`).

### <a name="type-document"></a>`document`

```sml
type document = {
  version : YamlStream.version option,
  tags : YamlStream.tag_directive list,
  explicitStart : bool,
  explicitEnd : bool,
  root : node,
  span : YamlPos.span
}
```

A single YAML document within a stream.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.version"></a>`version` | `YamlStream.version option` |  |
| <a name="fld-document.tags"></a>`tags` | `YamlStream.tag_directive list` |  |
| <a name="fld-document.explicitstart"></a>`explicitStart` | `bool` |  |
| <a name="fld-document.explicitend"></a>`explicitEnd` | `bool` |  |
| <a name="fld-document.root"></a>`root` | `node` |  |
| <a name="fld-document.span"></a>`span` | `YamlPos.span` |  |

### <a name="type-stream"></a>`stream`

```sml
type stream = {
  encoding : Encoding.scheme,
  documents : document list
}
```

A complete multi-document YAML stream.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-stream.documents"></a>`documents` | `document list` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> document
```

`parse s` parses the first YAML document from `s` using [`YamlConfig.default`](../sig/YAML_CONFIG.md#val-default).

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) on syntax, anchor, or multi-document errors.

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : YamlConfig.config -> string -> document
```

`parseWith cfg s` parses a single YAML document from `s` under `cfg`.

### <a name="val-parsestream"></a>`parseStream`

```sml
val parseStream : string -> stream
```

`parseStream s` parses all documents in `s` using [`YamlConfig.default`](../sig/YAML_CONFIG.md#val-default).

### <a name="val-parsestreamwith"></a>`parseStreamWith`

```sml
val parseStreamWith : YamlConfig.config -> string -> stream
```

`parseStreamWith cfg s` parses all documents in `s` under `cfg`.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : YamlConfig.config -> Word8Vector.vector -> stream
```

`parseBytes cfg bytes` parses all documents in raw `bytes` under `cfg`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : YamlConfig.config -> string -> stream
```

`parseFile cfg path` parses all documents from file `path` under `cfg`.

### <a name="val-fromevents"></a>`fromEvents`

```sml
val fromEvents : (YamlStream.event * YamlPos.span) list -> stream
```

`fromEvents evs` composes a [`stream`](#type-stream) directly from a [`YamlStream`](../str/YamlStream.md) event list.

### <a name="val-toevents"></a>`toEvents`

```sml
val toEvents : stream -> YamlStream.event list
```

`toEvents strm` serializes `strm` back into a [`YamlStream.event`](../sig/YAML_STREAM.md#type-event) list.

### <a name="val-encode"></a>`encode`

```sml
val encode : YamlConfig.emit_config -> stream -> string
```

`encode opts strm` emits `strm` as a UTF-8 YAML string honoring node styles,
tags, anchors, and aliases.

### <a name="val-encodedoc"></a>`encodeDoc`

```sml
val encodeDoc : YamlConfig.emit_config -> document -> string
```

`encodeDoc opts doc` emits a single [`document`](#type-document) as a UTF-8 YAML string.

### <a name="val-anchorof"></a>`anchorOf`

```sml
val anchorOf : node -> string option
```

`anchorOf n` returns the anchor name attached to `n`, or `NONE`.

### <a name="val-tagof"></a>`tagOf`

```sml
val tagOf : node -> string option
```

`tagOf n` returns the resolved tag URI attached to `n`, or `NONE`.

### <a name="val-spanof"></a>`spanOf`

```sml
val spanOf : node -> YamlPos.span
```

`spanOf n` returns the source span of `n`.

### <a name="val-anchorsof"></a>`anchorsOf`

```sml
val anchorsOf : document -> (string * node) list
```

`anchorsOf doc` returns all `(name, node)` anchor definitions in `doc`
in document order.

### <a name="val-hascycles"></a>`hasCycles`

```sml
val hasCycles : document -> bool
```

`hasCycles doc` is `true` iff alias references in `doc` form a cycle
(detected via `lib/collections`'s [`DigraphOrder`](../../collections/str/DigraphOrder.md)).

---

<sub>Generated by runedoc from lib/yaml/yaml\_node\_sig.sml; do not edit.</sub>
