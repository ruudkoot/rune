# signature MD_PATH

[Markdown](../README.md) &rsaquo; Text and terminals &rsaquo; **MD_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/markdown/md\_path\_sig.sml](../../../../lib/markdown/md_path_sig.sml) |

## Synopsis

```sml
signature MD_PATH
structure MdPath :> MD_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MdPath`](../str/MdPath.md) |  | [lib/markdown/md\_path.sml](../../../../lib/markdown/md_path.sml) |

Structural Markdown document path expressions supporting heading-section
paths, block/table/list/task indices, and typed selectors.

## Interface

<pre>
signature MD_PATH =
sig
  datatype <a href="#type-segment">segment</a> =
      <a href="#con-section">Section</a> of string
    | <a href="#con-sectionindex">SectionIndex</a> of int
    | <a href="#con-block">Block</a> of int
    | <a href="#con-item">Item</a> of int
    | <a href="#con-tablerow">TableRow</a> of int
    | <a href="#con-tablecell">TableCell</a> of int
    | <a href="#con-task">Task</a> of int
    | <a href="#con-wildcard">Wildcard</a>
  type <a href="#type-path">path</a>
  val <a href="#val-root">root</a> : path
  val <a href="#val-fromsegments">fromSegments</a> : segment list -&gt; path
  val <a href="#val-segments">segments</a> : path -&gt; segment list
  val <a href="#val-section">section</a> : path * string -&gt; path
  val <a href="#val-block">block</a> : path * int -&gt; path
  val <a href="#val-isconcrete">isConcrete</a> : path -&gt; bool
  val <a href="#val-equal">equal</a> : path * path -&gt; bool
  val <a href="#val-parse">parse</a> : string -&gt; path
  val <a href="#val-tostring">toString</a> : path -&gt; string
  val <a href="#val-getblock">getBlock</a> : path * MdAst.document -&gt; MdAst.block option
  val <a href="#val-getsection">getSection</a> : path * MdAst.document -&gt; (MdAst.block * MdAst.block list) option
  val <a href="#val-exists">exists</a> : path * MdAst.document -&gt; bool
end
</pre>

### <a name="type-segment"></a>`segment`

```sml
datatype segment =
    Section of string
  | SectionIndex of int
  | Block of int
  | Item of int
  | TableRow of int
  | TableCell of int
  | Task of int
  | Wildcard
```

A single navigation step in a Markdown document path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-section"></a>`Section` | `string` | Heading section matched by slug or title, e.g. `#Architecture`. |
| <a name="con-sectionindex"></a>`SectionIndex` | `int` | 0-based section index within the current scope. |
| <a name="con-block"></a>`Block` | `int` | 0-based block index within the current container/section. |
| <a name="con-item"></a>`Item` | `int` | 0-based list item index inside a `List`. |
| <a name="con-tablerow"></a>`TableRow` | `int` | 0-based body row index inside a `Table` (`~1` for header). |
| <a name="con-tablecell"></a>`TableCell` | `int` | 0-based column index inside a [`TableRow`](#con-tablerow). |
| <a name="con-task"></a>`Task` | `int` | 0-based global GFM task-list item index. |
| <a name="con-wildcard"></a>`Wildcard` |  | `*`: all direct child sections or blocks. |

### <a name="type-path"></a>`path`

```sml
type path
```

A compiled Markdown document path.

### <a name="val-root"></a>`root`

```sml
val root : path
```

The document root path (zero segments).

### <a name="val-fromsegments"></a>`fromSegments`

```sml
val fromSegments : segment list -> path
```

`fromSegments segs` builds a [`path`](#type-path) from explicit segments.

### <a name="val-segments"></a>`segments`

```sml
val segments : path -> segment list
```

`segments p` returns the segment list of `p`.

### <a name="val-section"></a>`section`

```sml
val section : path * string -> path
```

`section (p, headingOrSlug)` appends `Section headingOrSlug` to `p`.

### <a name="val-block"></a>`block`

```sml
val block : path * int -> path
```

`block (p, i)` appends `Block i` to `p`.

### <a name="val-isconcrete"></a>`isConcrete`

```sml
val isConcrete : path -> bool
```

`isConcrete p` is `true` iff `p` contains no [`Wildcard`](#con-wildcard) segments.

### <a name="val-equal"></a>`equal`

```sml
val equal : path * path -> bool
```

`equal (p1, p2)` tests structural path equality.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> path
```

`parse s` parses a Markdown path such as `"#Architecture/Parsing"`,
`"section[0].block[2]"`, `"block[3].row[1].cell[0]"`, or `"task[0]"`.

**Raises** [`MdPos.MdError`](../sig/MD_POS.md#exn-mderror) (`Path`) on invalid syntax.

**Example** `MdPath.toString (MdPath.parse "#Setup/Install") = "#Setup/Install"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : path -> string
```

`toString p` renders `p` in canonical Markdown path syntax.

### <a name="val-getblock"></a>`getBlock`

```sml
val getBlock : path * MdAst.document -> MdAst.block option
```

`getBlock (p, doc)` returns the block matched by concrete path `p`, or `NONE`.

### <a name="val-getsection"></a>`getSection`

```sml
val getSection : path * MdAst.document -> (MdAst.block * MdAst.block list) option
```

`getSection (p, doc)` returns `(headingBlock, bodyBlocks)` for section path `p`.

### <a name="val-exists"></a>`exists`

```sml
val exists : path * MdAst.document -> bool
```

`exists (p, doc)` is `true` iff `p` matches a node in `doc`.

---

<sub>Generated by runedoc from lib/markdown/md\_path\_sig.sml; do not edit.</sub>
