# signature YAML_DOC

[YAML](../README.md) &rsaquo; Data formats &rsaquo; **YAML_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 54 of 54 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_doc\_sig.sml](../../../../lib/yaml/yaml_doc_sig.sml) |

## Synopsis

```sml
signature YAML_DOC
structure YamlDoc :> YAML_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YamlDoc`](../str/YamlDoc.md) |  | [lib/yaml/yaml\_doc.sml](../../../../lib/yaml/yaml_doc.sml) |

Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff updates
of single- and multi-document YAML files.

Untouched subtrees and sibling documents preserve their exact original source
bytes -- comments (header, inline, footer, standalone), blank lines,
directives, `---`/`...` markers, quote styles, block chomping indicators,
indentation, line endings, and `&anchor`/`*alias` references. Modified nodes
re-render cleanly matching surrounding indentation and style.

## Contents

[Parsing &amp; construction](#parsing--construction) &middot;
[Multi-document stream access &amp; updates](#multi-document-stream-access--updates) &middot;
[Projection &amp; querying](#projection--querying) &middot;
[Surgical minimal-diff value &amp; structure updates](#surgical-minimal-diff-value--structure-updates) &middot;
[Comment, style, tag, and anchor updates](#comment-style-tag-and-anchor-updates) &middot;
[Rendering &amp; atomic file persistence](#rendering--atomic-file-persistence)

## Interface

<pre>
signature YAML_DOC =
sig
  type <a href="#type-doc">doc</a>
  type <a href="#type-stream">stream</a>
  datatype <a href="#type-anchor_policy">anchor_policy</a> =
      <a href="#con-updateanchorinplace">UpdateAnchorInPlace</a>
    | <a href="#con-detachalias">DetachAlias</a>
    | <a href="#con-rejectdanglinganchor">RejectDanglingAnchor</a>
    | <a href="#con-inlinebeforedelete">InlineBeforeDelete</a>
  type <a href="#type-diff_stats">diff_stats</a> = {
    <a href="#fld-diff_stats.totalbytes">totalBytes</a> : int,
    <a href="#fld-diff_stats.preservedbytes">preservedBytes</a> : int,
    <a href="#fld-diff_stats.rewrittennodes">rewrittenNodes</a> : int,
    <a href="#fld-diff_stats.insertednodes">insertedNodes</a> : int,
    <a href="#fld-diff_stats.deletednodes">deletedNodes</a> : int
  }
  val <a href="#val-parse">parse</a> : string -&gt; doc
  val <a href="#val-parsewith">parseWith</a> : YamlConfig.config -&gt; string -&gt; doc
  val <a href="#val-parsestream">parseStream</a> : string -&gt; stream
  val <a href="#val-parsestreamwith">parseStreamWith</a> : YamlConfig.config -&gt; string -&gt; stream
  val <a href="#val-parsebytes">parseBytes</a> : YamlConfig.config -&gt; Word8Vector.vector -&gt; stream
  val <a href="#val-parsefile">parseFile</a> : YamlConfig.config -&gt; string -&gt; stream
  val <a href="#val-fromvalue">fromValue</a> : YamlConfig.emit_config -&gt; Yaml.value -&gt; doc
  val <a href="#val-fromnode">fromNode</a> : YamlConfig.emit_config -&gt; YamlNode.document -&gt; doc
  val <a href="#val-documentcount">documentCount</a> : stream -&gt; int
  val <a href="#val-documentat">documentAt</a> : stream * int -&gt; doc
  val <a href="#val-documents">documents</a> : stream -&gt; doc list
  val <a href="#val-mapdocumentat">mapDocumentAt</a> : stream * int * (doc -&gt; doc) -&gt; stream
  val <a href="#val-appenddocument">appendDocument</a> : stream * doc -&gt; stream
  val <a href="#val-insertdocumentat">insertDocumentAt</a> : stream * int * doc -&gt; stream
  val <a href="#val-deletedocumentat">deleteDocumentAt</a> : stream * int -&gt; stream
  val <a href="#val-tovalue">toValue</a> : YamlConfig.config -&gt; doc -&gt; Yaml.value
  val <a href="#val-tonode">toNode</a> : doc -&gt; YamlNode.document
  val <a href="#val-get">get</a> : doc * YamlPath.path -&gt; Yaml.value option
  val <a href="#val-getnode">getNode</a> : doc * YamlPath.path -&gt; YamlNode.node option
  val <a href="#val-exists">exists</a> : doc * YamlPath.path -&gt; bool
  val <a href="#val-keys">keys</a> : doc * YamlPath.path -&gt; Yaml.value list
  val <a href="#val-set">set</a> : doc * YamlPath.path * Yaml.value -&gt; doc
  val <a href="#val-setwithpolicy">setWithPolicy</a> : doc * anchor_policy * YamlPath.path * Yaml.value -&gt; doc
  val <a href="#val-setnode">setNode</a> : doc * YamlPath.path * YamlNode.node -&gt; doc
  val <a href="#val-modify">modify</a> : doc * YamlPath.path * (Yaml.value -&gt; Yaml.value) -&gt; doc
  val <a href="#val-delete">delete</a> : doc * YamlPath.path -&gt; doc
  val <a href="#val-deletewithpolicy">deleteWithPolicy</a> : doc * anchor_policy * YamlPath.path -&gt; doc
  val <a href="#val-insertmapbefore">insertMapBefore</a> : doc * YamlPath.path * string * string * Yaml.value -&gt; doc
  val <a href="#val-insertmapafter">insertMapAfter</a> : doc * YamlPath.path * string * string * Yaml.value -&gt; doc
  val <a href="#val-renamekey">renameKey</a> : doc * YamlPath.path * string * string -&gt; doc
  val <a href="#val-mergemap">mergeMap</a> : doc * YamlPath.path * (string * Yaml.value) list -&gt; doc
  val <a href="#val-appendseq">appendSeq</a> : doc * YamlPath.path * Yaml.value -&gt; doc
  val <a href="#val-prependseq">prependSeq</a> : doc * YamlPath.path * Yaml.value -&gt; doc
  val <a href="#val-insertseqat">insertSeqAt</a> : doc * YamlPath.path * int * Yaml.value -&gt; doc
  val <a href="#val-headercomment">headerComment</a> : doc * YamlPath.path -&gt; string option
  val <a href="#val-setheadercomment">setHeaderComment</a> : doc * YamlPath.path * string option -&gt; doc
  val <a href="#val-inlinecomment">inlineComment</a> : doc * YamlPath.path -&gt; string option
  val <a href="#val-setinlinecomment">setInlineComment</a> : doc * YamlPath.path * string option -&gt; doc
  val <a href="#val-footercomment">footerComment</a> : doc * YamlPath.path -&gt; string option
  val <a href="#val-setfootercomment">setFooterComment</a> : doc * YamlPath.path * string option -&gt; doc
  val <a href="#val-setscalarstyle">setScalarStyle</a> : doc * YamlPath.path * YamlSchema.scalar_style -&gt; doc
  val <a href="#val-setcollectionstyle">setCollectionStyle</a> : doc * YamlPath.path * YamlSchema.collection_style -&gt; doc
  val <a href="#val-setanchor">setAnchor</a> : doc * YamlPath.path * string option -&gt; doc
  val <a href="#val-settag">setTag</a> : doc * YamlPath.path * string option -&gt; doc
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-streamtostring">streamToString</a> : stream -&gt; string
  val <a href="#val-streamtobytes">streamToBytes</a> : stream -&gt; Word8Vector.vector
  val <a href="#val-diffstats">diffStats</a> : stream -&gt; diff_stats
  val <a href="#val-writefile">writeFile</a> : string -&gt; stream -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : YamlConfig.config -&gt; string -&gt; (stream -&gt; stream) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

An immutable lossless CST for a single YAML document.

### <a name="type-stream"></a>`stream`

```sml
type stream
```

An immutable lossless CST for a multi-document YAML stream (including
leading/trailing stream comments, BOM, and document separators).

### <a name="type-anchor_policy"></a>`anchor_policy`

```sml
datatype anchor_policy =
    UpdateAnchorInPlace
  | DetachAlias
  | RejectDanglingAnchor
  | InlineBeforeDelete
```

Policy governing edits that touch an anchored node or an `*alias` node.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-updateanchorinplace"></a>`UpdateAnchorInPlace` |  | Edit anchored definition; aliases see new value; detach if editing an alias directly. |
| <a name="con-detachalias"></a>`DetachAlias` |  | Replace a targeted `*alias` with a concrete node without mutating its anchor. |
| <a name="con-rejectdanglinganchor"></a>`RejectDanglingAnchor` |  | Reject deleting an anchored node that still has live `*alias` references. |
| <a name="con-inlinebeforedelete"></a>`InlineBeforeDelete` |  | Promote/inline live `*alias` references before deleting an anchored node. |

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

Diff summary reporting how much of the original source stayed verbatim.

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

`parse s` parses a single-document lossless CST from `s` under [`YamlConfig.default`](../sig/YAML_CONFIG.md#val-default).

Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) on syntax, encoding, or multi-document errors.

**Example** `let val s = "# keep\na: 1  # inline\n" in YamlDoc.toString (YamlDoc.parse s) = s end`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : YamlConfig.config -> string -> doc
```

`parseWith cfg s` parses a single-document lossless CST under `cfg`.

### <a name="val-parsestream"></a>`parseStream`

```sml
val parseStream : string -> stream
```

`parseStream s` parses a multi-document lossless CST stream under [`YamlConfig.default`](../sig/YAML_CONFIG.md#val-default).

### <a name="val-parsestreamwith"></a>`parseStreamWith`

```sml
val parseStreamWith : YamlConfig.config -> string -> stream
```

`parseStreamWith cfg s` parses a multi-document lossless CST stream under `cfg`.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : YamlConfig.config -> Word8Vector.vector -> stream
```

`parseBytes cfg bytes` parses a lossless CST stream from raw `bytes`
preserving its original [`Encoding.scheme`](../../encoding/sig/ENCODING.md#type-scheme) and BOM.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : YamlConfig.config -> string -> stream
```

`parseFile cfg path` reads and parses a lossless CST stream from `path`.

### <a name="val-fromvalue"></a>`fromValue`

```sml
val fromValue : YamlConfig.emit_config -> Yaml.value -> doc
```

`fromValue opts v` constructs a fresh [`doc`](#type-doc) formatted according to `opts`.

### <a name="val-fromnode"></a>`fromNode`

```sml
val fromNode : YamlConfig.emit_config -> YamlNode.document -> doc
```

`fromNode opts n` constructs a fresh [`doc`](#type-doc) from a styled [`YamlNode.document`](../sig/YAML_NODE.md#type-document).

## Multi-document stream access &amp; updates

### <a name="val-documentcount"></a>`documentCount`

```sml
val documentCount : stream -> int
```

`documentCount strm` returns the number of documents in `strm`.

### <a name="val-documentat"></a>`documentAt`

```sml
val documentAt : stream * int -> doc
```

`documentAt (strm, idx)` returns document `idx` (0-based) of `strm`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `idx` is out of range.

### <a name="val-documents"></a>`documents`

```sml
val documents : stream -> doc list
```

`documents strm` returns all documents in `strm` in order.

### <a name="val-mapdocumentat"></a>`mapDocumentAt`

```sml
val mapDocumentAt : stream * int * (doc -> doc) -> stream
```

`mapDocumentAt (strm, idx, f)` replaces document `idx` with `f doc`, leaving
all other documents in `strm` byte-for-byte untouched.

### <a name="val-appenddocument"></a>`appendDocument`

```sml
val appendDocument : stream * doc -> stream
```

`appendDocument (strm, d)` appends `d` to `strm` with a `---` separator.

### <a name="val-insertdocumentat"></a>`insertDocumentAt`

```sml
val insertDocumentAt : stream * int * doc -> stream
```

`insertDocumentAt (strm, idx, d)` inserts `d` at index `idx` of `strm`.

### <a name="val-deletedocumentat"></a>`deleteDocumentAt`

```sml
val deleteDocumentAt : stream * int -> stream
```

`deleteDocumentAt (strm, idx)` removes document `idx` from `strm`.

## Projection &amp; querying

### <a name="val-tovalue"></a>`toValue`

```sml
val toValue : YamlConfig.config -> doc -> Yaml.value
```

`toValue cfg d` resolves `d` into a [`Yaml.value`](../sig/YAML.md#type-value) under `cfg`.

### <a name="val-tonode"></a>`toNode`

```sml
val toNode : doc -> YamlNode.document
```

`toNode d` projects `d` into a [`YamlNode.document`](../sig/YAML_NODE.md#type-document).

### <a name="val-get"></a>`get`

```sml
val get : doc * YamlPath.path -> Yaml.value option
```

`get (d, p)` returns the resolved [`Yaml.value`](../sig/YAML.md#type-value) at concrete path `p`, or `NONE`.

### <a name="val-getnode"></a>`getNode`

```sml
val getNode : doc * YamlPath.path -> YamlNode.node option
```

`getNode (d, p)` returns the [`YamlNode.node`](../sig/YAML_NODE.md#type-node) at concrete path `p`, or `NONE`.

### <a name="val-exists"></a>`exists`

```sml
val exists : doc * YamlPath.path -> bool
```

`exists (d, p)` is `true` iff `p` resolves to a node in `d`.

### <a name="val-keys"></a>`keys`

```sml
val keys : doc * YamlPath.path -> Yaml.value list
```

`keys (d, p)` returns the mapping keys at `p` in source order.

## Surgical minimal-diff value &amp; structure updates

### <a name="val-set"></a>`set`

```sml
val set : doc * YamlPath.path * Yaml.value -> doc
```

`set (d, p, v)` updates or inserts value `v` at concrete path `p`,
preserving untouched bytes, sibling comments, and the target's inline comment.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) (`Path`, `Patch`, or `Anchor`) on invalid target.

### <a name="val-setwithpolicy"></a>`setWithPolicy`

```sml
val setWithPolicy : doc * anchor_policy * YamlPath.path * Yaml.value -> doc
```

`setWithPolicy (d, policy, p, v)` is [`set`](#val-set) under explicit anchor policy `policy`.

### <a name="val-setnode"></a>`setNode`

```sml
val setNode : doc * YamlPath.path * YamlNode.node -> doc
```

`setNode (d, p, n)` updates or inserts styled [`YamlNode.node`](../sig/YAML_NODE.md#type-node) `n` at `p`.

### <a name="val-modify"></a>`modify`

```sml
val modify : doc * YamlPath.path * (Yaml.value -> Yaml.value) -> doc
```

`modify (d, p, f)` replaces the existing value `v` at `p` with `f v`.

### <a name="val-delete"></a>`delete`

```sml
val delete : doc * YamlPath.path -> doc
```

`delete (d, p)` deletes the entry or element at `p` (rejecting dangling
anchors by default).

### <a name="val-deletewithpolicy"></a>`deleteWithPolicy`

```sml
val deleteWithPolicy : doc * anchor_policy * YamlPath.path -> doc
```

`deleteWithPolicy (d, policy, p)` deletes the target at `p` under `policy`.

### <a name="val-insertmapbefore"></a>`insertMapBefore`

```sml
val insertMapBefore : doc * YamlPath.path * string * string * Yaml.value -> doc
```

`insertMapBefore (d, mapPath, existingKey, newKey, v)` inserts `(newKey, v)`
directly before `existingKey` inside the mapping at `mapPath`.

### <a name="val-insertmapafter"></a>`insertMapAfter`

```sml
val insertMapAfter : doc * YamlPath.path * string * string * Yaml.value -> doc
```

`insertMapAfter (d, mapPath, existingKey, newKey, v)` inserts `(newKey, v)`
directly after `existingKey` inside the mapping at `mapPath`.

### <a name="val-renamekey"></a>`renameKey`

```sml
val renameKey : doc * YamlPath.path * string * string -> doc
```

`renameKey (d, mapPath, oldKey, newKey)` renames mapping key `oldKey` to
`newKey` in place without disturbing its value, indentation, or comments.

### <a name="val-mergemap"></a>`mergeMap`

```sml
val mergeMap : doc * YamlPath.path * (string * Yaml.value) list -> doc
```

`mergeMap (d, mapPath, entries)` updates existing keys in place and appends
new keys at the end of the mapping at `mapPath`.

### <a name="val-appendseq"></a>`appendSeq`

```sml
val appendSeq : doc * YamlPath.path * Yaml.value -> doc
```

`appendSeq (d, seqPath, v)` appends `v` to the sequence at `seqPath`.

### <a name="val-prependseq"></a>`prependSeq`

```sml
val prependSeq : doc * YamlPath.path * Yaml.value -> doc
```

`prependSeq (d, seqPath, v)` prepends `v` to the sequence at `seqPath`.

### <a name="val-insertseqat"></a>`insertSeqAt`

```sml
val insertSeqAt : doc * YamlPath.path * int * Yaml.value -> doc
```

`insertSeqAt (d, seqPath, idx, v)` inserts `v` at index `idx` of `seqPath`.

## Comment, style, tag, and anchor updates

### <a name="val-headercomment"></a>`headerComment`

```sml
val headerComment : doc * YamlPath.path -> string option
```

`headerComment (d, p)` returns the comment block immediately preceding `p`.

### <a name="val-setheadercomment"></a>`setHeaderComment`

```sml
val setHeaderComment : doc * YamlPath.path * string option -> doc
```

`setHeaderComment (d, p, c)` sets or removes the header comment above `p`.

### <a name="val-inlinecomment"></a>`inlineComment`

```sml
val inlineComment : doc * YamlPath.path -> string option
```

`inlineComment (d, p)` returns the trailing `# ...` comment on the line of `p`.

### <a name="val-setinlinecomment"></a>`setInlineComment`

```sml
val setInlineComment : doc * YamlPath.path * string option -> doc
```

`setInlineComment (d, p, c)` sets or removes the inline comment at `p`.

### <a name="val-footercomment"></a>`footerComment`

```sml
val footerComment : doc * YamlPath.path -> string option
```

`footerComment (d, p)` returns the footer comment following `p`.

### <a name="val-setfootercomment"></a>`setFooterComment`

```sml
val setFooterComment : doc * YamlPath.path * string option -> doc
```

`setFooterComment (d, p, c)` sets or removes the footer comment after `p`.

### <a name="val-setscalarstyle"></a>`setScalarStyle`

```sml
val setScalarStyle : doc * YamlPath.path * YamlSchema.scalar_style -> doc
```

`setScalarStyle (d, p, style)` changes the scalar presentation style at `p`.

### <a name="val-setcollectionstyle"></a>`setCollectionStyle`

```sml
val setCollectionStyle : doc * YamlPath.path * YamlSchema.collection_style -> doc
```

`setCollectionStyle (d, p, style)` switches a sequence or mapping at `p`
between `Block` and `Flow` style.

### <a name="val-setanchor"></a>`setAnchor`

```sml
val setAnchor : doc * YamlPath.path * string option -> doc
```

`setAnchor (d, p, nameOpt)` attaches or removes an `&anchor` at `p`.

### <a name="val-settag"></a>`setTag`

```sml
val setTag : doc * YamlPath.path * string option -> doc
```

`setTag (d, p, tagOpt)` attaches or removes an explicit tag at `p`.

## Rendering &amp; atomic file persistence

### <a name="val-tostring"></a>`toString`

```sml
val toString : doc -> string
```

`toString d` renders `d` as UTF-8 YAML, copying untouched source spans verbatim.

### <a name="val-streamtostring"></a>`streamToString`

```sml
val streamToString : stream -> string
```

`streamToString strm` renders multi-document `strm` verbatim for untouched docs.

### <a name="val-streamtobytes"></a>`streamToBytes`

```sml
val streamToBytes : stream -> Word8Vector.vector
```

`streamToBytes strm` encodes `strm` back in its original [`Encoding.scheme`](../../encoding/sig/ENCODING.md#type-scheme) and BOM.

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : stream -> diff_stats
```

`diffStats strm` reports preserved-vs-rewritten byte and node counts for `strm`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> stream -> unit
```

`writeFile path strm` atomically writes `strm` to `path` via sibling temp
file and atomic rename ([`FileIo.writeBytesAtomic`](../../io/sig/FILE_IO.md#val-writebytesatomic)).

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : YamlConfig.config -> string -> (stream -> stream) -> diff_stats
```

`updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
and atomically writes back only if modified.

---

<sub>Generated by runedoc from lib/yaml/yaml\_doc\_sig.sml; do not edit.</sub>
