# signature OPC_URI

[Open Packaging Conventions](../README.md) &rsaquo; Data formats &rsaquo; **OPC_URI**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/opc/opc\_uri\_sig.sml](../../../../lib/opc/opc_uri_sig.sml) |

## Synopsis

```sml
signature OPC_URI
structure OpcUri :> OPC_URI
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OpcUri`](../str/OpcUri.md) | ISO/IEC 29500-2 section 9.2 OPC Part URI normalization and Annex C pieces (docs/plans/lib/ooxml.md, M2). | [lib/opc/opc\_uri.sml](../../../../lib/opc/opc_uri.sml) |

ISO/IEC 29500-2 section 9.2 OPC Part URI normalization, case-insensitive
part-name equivalence, Pack URI resolution, prefix-shadowing validation,
and Annex C interleaved piece-name handling.

## Interface

<pre>
signature OPC_URI =
sig
  eqtype <a href="#type-part_name">part_name</a>
  type <a href="#type-piece_info">piece_info</a> = {
    <a href="#fld-piece_info.part">part</a> : part_name,
    <a href="#fld-piece_info.index">index</a> : int,
    <a href="#fld-piece_info.islast">isLast</a> : bool
  }
  exception <a href="#exn-invalidpartname">InvalidPartName</a> of string
  val <a href="#val-parse">parse</a> : string -&gt; part_name
  val <a href="#val-fromzipentry">fromZipEntry</a> : string -&gt; part_name
  val <a href="#val-tostring">toString</a> : part_name -&gt; string
  val <a href="#val-tozipentry">toZipEntry</a> : part_name -&gt; string
  val <a href="#val-canonicalkey">canonicalKey</a> : part_name -&gt; string
  val <a href="#val-equal">equal</a> : part_name * part_name -&gt; bool
  val <a href="#val-compare">compare</a> : part_name * part_name -&gt; order
  val <a href="#val-extension">extension</a> : part_name -&gt; string option
  val <a href="#val-directory">directory</a> : part_name -&gt; string
  val <a href="#val-relspartfor">relsPartFor</a> : part_name -&gt; part_name
  val <a href="#val-packagerelspart">packageRelsPart</a> : part_name
  val <a href="#val-contenttypespart">contentTypesPart</a> : part_name
  val <a href="#val-isrelspart">isRelsPart</a> : part_name -&gt; bool
  val <a href="#val-resolvetarget">resolveTarget</a> : {<a href="#fld-resolvetarget.sourcepart">sourcePart</a> : part_name option, <a href="#fld-resolvetarget.target">target</a> : string} -&gt; part_name
  val <a href="#val-relativetarget">relativeTarget</a> : {<a href="#fld-relativetarget.sourcepart">sourcePart</a> : part_name option, <a href="#fld-relativetarget.targetpart">targetPart</a> : part_name} -&gt; string
  val <a href="#val-parsepiece">parsePiece</a> : string -&gt; piece_info option
  val <a href="#val-formatpiece">formatPiece</a> : piece_info -&gt; string
  val <a href="#val-checkprefixshadowing">checkPrefixShadowing</a> : part_name list -&gt; (part_name * part_name) list
end
</pre>

### <a name="type-part_name"></a>`part_name`

```sml
eqtype part_name
```

A validated, canonical OPC part name beginning with `"/"`
(e.g. `"/word/document.xml"`).

### <a name="type-piece_info"></a>`piece_info`

```sml
type piece_info = {
  part : part_name,
  index : int,
  isLast : bool
}
```

Parsed Annex C interleaved piece descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-piece_info.part"></a>`part` | `part_name` |  |
| <a name="fld-piece_info.index"></a>`index` | `int` |  |
| <a name="fld-piece_info.islast"></a>`isLast` | `bool` |  |

### <a name="exn-invalidpartname"></a>`InvalidPartName`

```sml
exception InvalidPartName of string
```

Raised on invalid OPC part name syntax or Pack URI resolution failure.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> part_name
```

`parse s` validates and normalizes an OPC part name (`"/a/b.xml"` or
ZIP entry name `"a/b.xml"`), percent-normalizing per ISO/IEC 29500-2 A.3.

**Example** `toString (parse "/word/document.xml") = "/word/document.xml"`

### <a name="val-fromzipentry"></a>`fromZipEntry`

```sml
val fromZipEntry : string -> part_name
```

`fromZipEntry s` converts a ZIP entry name (no leading `'/'`) to a [`part_name`](#type-part_name).

**Example** `toZipEntry (fromZipEntry "word/styles.xml") = "word/styles.xml"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : part_name -> string
```

`toString p` returns the canonical leading-slash OPC part name `"/..."`.

### <a name="val-tozipentry"></a>`toZipEntry`

```sml
val toZipEntry : part_name -> string
```

`toZipEntry p` returns the ZIP archive entry name without leading `'/'`.

### <a name="val-canonicalkey"></a>`canonicalKey`

```sml
val canonicalKey : part_name -> string
```

`canonicalKey p` returns the ASCII-lowercased comparison key per ISO/IEC 29500-2 A.3.

### <a name="val-equal"></a>`equal`

```sml
val equal : part_name * part_name -> bool
```

`equal (a, b)` is case-insensitive ASCII OPC part-name equivalence.

**Example** `equal (parse "/Word/Document.XML", parse "/word/document.xml")`

### <a name="val-compare"></a>`compare`

```sml
val compare : part_name * part_name -> order
```

`compare (a, b)` orders two part names deterministically by [`canonicalKey`](#val-canonicalkey).

### <a name="val-extension"></a>`extension`

```sml
val extension : part_name -> string option
```

`extension p` returns the lowercased file extension (without `'.'`), if any.

**Example** `extension (parse "/word/document.xml") = SOME "xml"`

### <a name="val-directory"></a>`directory`

```sml
val directory : part_name -> string
```

`directory p` returns the parent directory prefix ending with `'/'`.

**Example** `directory (parse "/word/document.xml") = "/word/"`

### <a name="val-relspartfor"></a>`relsPartFor`

```sml
val relsPartFor : part_name -> part_name
```

`relsPartFor p` returns the `.rels` part name associated with source part `p`.

**Example** `toString (relsPartFor (parse "/word/document.xml")) = "/word/_rels/document.xml.rels"`

### <a name="val-packagerelspart"></a>`packageRelsPart`

```sml
val packageRelsPart : part_name
```

Package root relationships part (`"/_rels/.rels"`).

### <a name="val-contenttypespart"></a>`contentTypesPart`

```sml
val contentTypesPart : part_name
```

Content Types part (`"/[Content_Types].xml"`).

### <a name="val-isrelspart"></a>`isRelsPart`

```sml
val isRelsPart : part_name -> bool
```

`isRelsPart p` is `true` iff `p` is `"/_rels/.rels"` or under a `"_rels/"` segment ending in `".rels"`.

**Example** `isRelsPart packageRelsPart andalso not (isRelsPart (parse "/word/document.xml"))`

### <a name="val-resolvetarget"></a>`resolveTarget`

```sml
val resolveTarget : {sourcePart : part_name option, target : string} -> part_name
```

`resolveTarget {sourcePart, target}` resolves internal relative/root-relative
relationship target URI `target` against `sourcePart` (`NONE` for package root).

**Example** `toString (resolveTarget {sourcePart = SOME (parse "/word/document.xml"), target = "../docProps/core.xml"}) = "/docProps/core.xml"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolvetarget.sourcepart"></a>`sourcePart` | `part_name option` |  |
| <a name="fld-resolvetarget.target"></a>`target` | `string` |  |

### <a name="val-relativetarget"></a>`relativeTarget`

```sml
val relativeTarget : {sourcePart : part_name option, targetPart : part_name} -> string
```

`relativeTarget {sourcePart, targetPart}` computes a clean relative URI from `sourcePart` to `targetPart`.

**Example** `relativeTarget {sourcePart = SOME (parse "/word/document.xml"), targetPart = parse "/word/styles.xml"} = "styles.xml"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relativetarget.sourcepart"></a>`sourcePart` | `part_name option` |  |
| <a name="fld-relativetarget.targetpart"></a>`targetPart` | `part_name` |  |

### <a name="val-parsepiece"></a>`parsePiece`

```sml
val parsePiece : string -> piece_info option
```

`parsePiece zipEntry` recognizes ISO/IEC 29500-2 Annex C piece names (`[N].piece`, `[N].last.piece`).

**Example** `case parsePiece "word/document.xml/[0].piece" of SOME {index = 0, isLast = false, ...} => true | _ => false`

### <a name="val-formatpiece"></a>`formatPiece`

```sml
val formatPiece : piece_info -> string
```

`formatPiece info` formats the ZIP entry name for piece `info`.

### <a name="val-checkprefixshadowing"></a>`checkPrefixShadowing`

```sml
val checkPrefixShadowing : part_name list -> (part_name * part_name) list
```

`checkPrefixShadowing parts` returns any illegal `(prefixPart, shadowedPart)` pairs
violating ISO/IEC 29500-2 section 9.2.1 (e.g. `"/a"` and `"/a/b"`).

---

<sub>Generated by runedoc from lib/opc/opc\_uri\_sig.sml; do not edit.</sub>
