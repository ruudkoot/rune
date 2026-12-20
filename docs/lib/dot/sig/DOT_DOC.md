# signature DOT_DOC

[DOT](../README.md) &rsaquo; Data formats &rsaquo; **DOT_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/dot/dot\_doc\_sig.sml](../../../../lib/dot/dot_doc_sig.sml) |

## Synopsis

```sml
signature DOT_DOC
structure DotDoc :> DOT_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotDoc`](../str/DotDoc.md) | Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff editing of Graphviz DOT documents. | [lib/dot/dot\_doc.sml](../../../../lib/dot/dot_doc.sml) |

Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
editing of Graphviz DOT documents.

Untouched statements, comments (`/* */`, `//`, `#`), whitespace,
indentation, CRLF/LF endings, identifier quoting, string concatenations,
and attribute order re-emit verbatim (`DotDoc.toString (DotDoc.parse s) = s`).

## Contents

[Parsing &amp; construction](#parsing--construction) &middot;
[Projection &amp; rendering](#projection--rendering) &middot;
[Surgical minimal-diff edits](#surgical-minimal-diff-edits)

## Interface

<pre>
signature DOT_DOC =
sig
  type <a href="#type-doc">doc</a>
  type <a href="#type-diff_stats">diff_stats</a> = {
    <a href="#fld-diff_stats.totalbytes">totalBytes</a> : int,
    <a href="#fld-diff_stats.preservedbytes">preservedBytes</a> : int,
    <a href="#fld-diff_stats.rewrittennodes">rewrittenNodes</a> : int,
    <a href="#fld-diff_stats.insertednodes">insertedNodes</a> : int,
    <a href="#fld-diff_stats.deletednodes">deletedNodes</a> : int
  }
  val <a href="#val-parse">parse</a> : string -&gt; doc
  val <a href="#val-parsewithlimits">parseWithLimits</a> : DotLimits.limits -&gt; string -&gt; doc
  val <a href="#val-fromast">fromAst</a> : DotAst.graph -&gt; doc
  val <a href="#val-toast">toAst</a> : doc -&gt; DotAst.graph
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-setgraphattr">setGraphAttr</a> : doc * DotAst.id * DotAst.id -&gt; doc
  val <a href="#val-removegraphattr">removeGraphAttr</a> : doc * DotAst.id -&gt; doc
  val <a href="#val-setnodeattr">setNodeAttr</a> : doc * string * DotAst.id * DotAst.id -&gt; doc
  val <a href="#val-removenodeattr">removeNodeAttr</a> : doc * string * DotAst.id -&gt; doc
  val <a href="#val-setedgeattr">setEdgeAttr</a> : doc * string * string * DotAst.id * DotAst.id -&gt; doc
  val <a href="#val-addnode">addNode</a> : doc * string * DotAst.attr list -&gt; doc
  val <a href="#val-addedge">addEdge</a> : doc * string * string * DotAst.attr list -&gt; doc
  val <a href="#val-removenode">removeNode</a> : doc * string -&gt; doc
  val <a href="#val-removeedge">removeEdge</a> : doc * string * string -&gt; doc
  val <a href="#val-renamenode">renameNode</a> : doc * string * string -&gt; doc
  val <a href="#val-setsubgraphattr">setSubgraphAttr</a> : doc * string * DotAst.id * DotAst.id -&gt; doc
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

Immutable lossless CST for a Graphviz DOT document.

### <a name="type-diff_stats"></a>`diff_stats`

```sml
type diff_stats = {
  totalBytes : int,
  preservedBytes : int,
  rewrittenNodes : int,
  insertedNodes : int,
  deletedNodes : int
}
```

Diff summary reporting preserved vs. rewritten bytes and nodes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diff_stats.totalbytes"></a>`totalBytes` | `int` |  |
| <a name="fld-diff_stats.preservedbytes"></a>`preservedBytes` | `int` |  |
| <a name="fld-diff_stats.rewrittennodes"></a>`rewrittenNodes` | `int` |  |
| <a name="fld-diff_stats.insertednodes"></a>`insertedNodes` | `int` |  |
| <a name="fld-diff_stats.deletednodes"></a>`deletedNodes` | `int` |  |

## Parsing &amp; construction

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> doc
```

`parse s` parses a lossless CST from `s` under [`DotLimits.defaultLimits`](../sig/DOT_LIMITS.md#val-defaultlimits).

Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) on lexical, syntax, or limit errors.

**Example** `let val s = "digraph G {\n  // keep\n  a -> b;\n}\n" in DotDoc.toString (DotDoc.parse s) = s end`

### <a name="val-parsewithlimits"></a>`parseWithLimits`

```sml
val parseWithLimits : DotLimits.limits -> string -> doc
```

`parseWithLimits lim s` parses a lossless CST from `s` while enforcing `lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) on lexical, syntax, or limit errors.

### <a name="val-fromast"></a>`fromAst`

```sml
val fromAst : DotAst.graph -> doc
```

`fromAst g` constructs a fresh CST document from AST `g`.

## Projection &amp; rendering

### <a name="val-toast"></a>`toAst`

```sml
val toAst : doc -> DotAst.graph
```

`toAst d` projects `d` into a [`DotAst.graph`](../sig/DOT_AST.md#type-graph).

### <a name="val-tostring"></a>`toString`

```sml
val toString : doc -> string
```

`toString d` renders `d`, copying untouched spans verbatim.

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : doc -> diff_stats
```

`diffStats d` reports preserved-vs-rewritten byte and node counts for `d`.

## Surgical minimal-diff edits

### <a name="val-setgraphattr"></a>`setGraphAttr`

```sml
val setGraphAttr : doc * DotAst.id * DotAst.id -> doc
```

`setGraphAttr (d, name, value)` updates or inserts a top-level graph attribute
while preserving untouched statements, comments, and formatting.

### <a name="val-removegraphattr"></a>`removeGraphAttr`

```sml
val removeGraphAttr : doc * DotAst.id -> doc
```

`removeGraphAttr (d, name)` removes a top-level graph attribute matching `name`.

### <a name="val-setnodeattr"></a>`setNodeAttr`

```sml
val setNodeAttr : doc * string * DotAst.id * DotAst.id -> doc
```

`setNodeAttr (d, nodeName, name, value)` updates or inserts attribute `name=value`
on the node statement for `nodeName`, or inserts a node statement if absent.

### <a name="val-removenodeattr"></a>`removeNodeAttr`

```sml
val removeNodeAttr : doc * string * DotAst.id -> doc
```

`removeNodeAttr (d, nodeName, name)` removes attribute `name` from `nodeName`'s statement.

### <a name="val-setedgeattr"></a>`setEdgeAttr`

```sml
val setEdgeAttr : doc * string * string * DotAst.id * DotAst.id -> doc
```

`setEdgeAttr (d, srcName, dstName, name, value)` updates or inserts attribute
`name=value` on the edge statement matching `(srcName, dstName)`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `DocError` if no matching edge statement exists.

### <a name="val-addnode"></a>`addNode`

```sml
val addNode : doc * string * DotAst.attr list -> doc
```

`addNode (d, nodeName, attrs)` appends a new node statement to the root graph.

### <a name="val-addedge"></a>`addEdge`

```sml
val addEdge : doc * string * string * DotAst.attr list -> doc
```

`addEdge (d, srcName, dstName, attrs)` appends a new edge statement to the root graph.

### <a name="val-removenode"></a>`removeNode`

```sml
val removeNode : doc * string -> doc
```

`removeNode (d, nodeName)` removes node statements for `nodeName` and edges directly
referencing `nodeName`.

### <a name="val-removeedge"></a>`removeEdge`

```sml
val removeEdge : doc * string * string -> doc
```

`removeEdge (d, srcName, dstName)` removes edge statements matching `(srcName, dstName)`.

### <a name="val-renamenode"></a>`renameNode`

```sml
val renameNode : doc * string * string -> doc
```

`renameNode (d, oldName, newName)` renames node identifier `oldName` to `newName`
in place across node and edge statements while preserving attributes and comments.

### <a name="val-setsubgraphattr"></a>`setSubgraphAttr`

```sml
val setSubgraphAttr : doc * string * DotAst.id * DotAst.id -> doc
```

`setSubgraphAttr (d, subgraphName, name, value)` updates or inserts a graph
attribute inside the named subgraph `subgraphName`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `DocError` if `subgraphName` is not found.

---

<sub>Generated by runedoc from lib/dot/dot\_doc\_sig.sml; do not edit.</sub>
