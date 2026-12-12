# signature MD_POS

[Markdown](../README.md) &rsaquo; Markdown &rsaquo; **MD_POS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/markdown/md\_pos\_sig.sml](../../../../lib/markdown/md_pos_sig.sml) |

## Synopsis

```sml
signature MD_POS
structure MdPos :> MD_POS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MdPos`](../str/MdPos.md) |  | [lib/markdown/md\_pos.sml](../../../../lib/markdown/md_pos.sml) |

Source positions, spans, structured errors, and lint warnings for Markdown
parsing, frontmatter decoding, linting, path queries, editing, and emission.

Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte Markdown
files works without overflow. Lines and columns are 1-based, with columns
counted in Unicode scalar values.

## Interface

<pre>
signature MD_POS =
sig
  type <a href="#type-pos">pos</a> = {<a href="#fld-pos.byteoffset">byteOffset</a> : int, <a href="#fld-pos.line">line</a> : int, <a href="#fld-pos.column">column</a> : int}
  type <a href="#type-span">span</a> = {<a href="#fld-span.source">source</a> : string option, <a href="#fld-span.startpos">startPos</a> : pos, <a href="#fld-span.endpos">endPos</a> : pos}
  datatype <a href="#type-error_category">error_category</a> =
      <a href="#con-syntax">Syntax</a>
    | <a href="#con-frontmatter">Frontmatter</a>
    | <a href="#con-utf8">Utf8</a>
    | <a href="#con-limit">Limit</a>
    | <a href="#con-path">Path</a>
    | <a href="#con-patch">Patch</a>
    | <a href="#con-serialization">Serialization</a>
    | <a href="#con-io">Io</a>
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.category">category</a> : error_category,
    <a href="#fld-error.code">code</a> : string,
    <a href="#fld-error.message">message</a> : string,
    <a href="#fld-error.span">span</a> : span,
    <a href="#fld-error.context">context</a> : string option
  }
  datatype <a href="#type-warning_kind">warning_kind</a> =
      <a href="#con-brokenreflink">BrokenRefLink</a>
    | <a href="#con-duplicatelinkdef">DuplicateLinkDef</a>
    | <a href="#con-unusedlinkdef">UnusedLinkDef</a>
    | <a href="#con-brokenfootnoteref">BrokenFootnoteRef</a>
    | <a href="#con-duplicatefootnotedef">DuplicateFootnoteDef</a>
    | <a href="#con-skippedheadinglevel">SkippedHeadingLevel</a>
    | <a href="#con-unclosedfence">UnclosedFence</a>
    | <a href="#con-emptylinktarget">EmptyLinkTarget</a>
  type <a href="#type-warning">warning</a> = {
    <a href="#fld-warning.kind">kind</a> : warning_kind,
    <a href="#fld-warning.code">code</a> : string,
    <a href="#fld-warning.message">message</a> : string,
    <a href="#fld-warning.span">span</a> : span
  }
  exception <a href="#exn-mderror">MdError</a> of error
  val <a href="#val-start">start</a> : pos
  val <a href="#val-emptyspan">emptySpan</a> : span
  val <a href="#val-formatpos">formatPos</a> : pos -&gt; string
  val <a href="#val-formatsourcepos">formatSourcePos</a> : span -&gt; string
  val <a href="#val-formaterror">formatError</a> : error -&gt; string
  val <a href="#val-formaterrorwithsource">formatErrorWithSource</a> : string * error -&gt; string
  val <a href="#val-formatwarning">formatWarning</a> : warning -&gt; string
end
</pre>

### <a name="type-pos"></a>`pos`

```sml
type pos = {byteOffset : int, line : int, column : int}
```

A point in a Markdown input stream: 0-based byte offset and 1-based line
and column.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pos.byteoffset"></a>`byteOffset` | `int` |  |
| <a name="fld-pos.line"></a>`line` | `int` |  |
| <a name="fld-pos.column"></a>`column` | `int` |  |

### <a name="type-span"></a>`span`

```sml
type span = {source : string option, startPos : pos, endPos : pos}
```

A source range between `startPos` and `endPos`, optionally tagged with
a file or stream name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.source"></a>`source` | `string option` |  |
| <a name="fld-span.startpos"></a>`startPos` | `pos` |  |
| <a name="fld-span.endpos"></a>`endPos` | `pos` |  |

### <a name="type-error_category"></a>`error_category`

```sml
datatype error_category =
    Syntax
  | Frontmatter
  | Utf8
  | Limit
  | Path
  | Patch
  | Serialization
  | Io
```

Classification of a Markdown error.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-syntax"></a>`Syntax` |  |  |
| <a name="con-frontmatter"></a>`Frontmatter` |  |  |
| <a name="con-utf8"></a>`Utf8` |  |  |
| <a name="con-limit"></a>`Limit` |  |  |
| <a name="con-path"></a>`Path` |  |  |
| <a name="con-patch"></a>`Patch` |  |  |
| <a name="con-serialization"></a>`Serialization` |  |  |
| <a name="con-io"></a>`Io` |  |  |

### <a name="type-error"></a>`error`

```sml
type error = {
  category : error_category,
  code : string,
  message : string,
  span : span,
  context : string option
}
```

A structured Markdown error carrying category, short code, human message,
source span, and optional context note.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.category"></a>`category` | `error_category` |  |
| <a name="fld-error.code"></a>`code` | `string` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |
| <a name="fld-error.span"></a>`span` | `span` |  |
| <a name="fld-error.context"></a>`context` | `string option` |  |

### <a name="type-warning_kind"></a>`warning_kind`

```sml
datatype warning_kind =
    BrokenRefLink
  | DuplicateLinkDef
  | UnusedLinkDef
  | BrokenFootnoteRef
  | DuplicateFootnoteDef
  | SkippedHeadingLevel
  | UnclosedFence
  | EmptyLinkTarget
```

Classification of a non-fatal Markdown document lint warning.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-brokenreflink"></a>`BrokenRefLink` |  |  |
| <a name="con-duplicatelinkdef"></a>`DuplicateLinkDef` |  |  |
| <a name="con-unusedlinkdef"></a>`UnusedLinkDef` |  |  |
| <a name="con-brokenfootnoteref"></a>`BrokenFootnoteRef` |  |  |
| <a name="con-duplicatefootnotedef"></a>`DuplicateFootnoteDef` |  |  |
| <a name="con-skippedheadinglevel"></a>`SkippedHeadingLevel` |  |  |
| <a name="con-unclosedfence"></a>`UnclosedFence` |  |  |
| <a name="con-emptylinktarget"></a>`EmptyLinkTarget` |  |  |

### <a name="type-warning"></a>`warning`

```sml
type warning = {
  kind : warning_kind,
  code : string,
  message : string,
  span : span
}
```

A structured non-fatal lint warning with source span.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-warning.kind"></a>`kind` | `warning_kind` |  |
| <a name="fld-warning.code"></a>`code` | `string` |  |
| <a name="fld-warning.message"></a>`message` | `string` |  |
| <a name="fld-warning.span"></a>`span` | `span` |  |

### <a name="exn-mderror"></a>`MdError`

```sml
exception MdError of error
```

Raised by Markdown parsers, frontmatter decoders, editors, builders, and
emitters.

### <a name="val-start"></a>`start`

```sml
val start : pos
```

The initial position at byte offset 0, line 1, column 1.

**Example** `#line MdPos.start = 1 andalso #column MdPos.start = 1`

### <a name="val-emptyspan"></a>`emptySpan`

```sml
val emptySpan : span
```

A synthetic empty span at [`start`](#val-start) with no source name.

### <a name="val-formatpos"></a>`formatPos`

```sml
val formatPos : pos -> string
```

`formatPos p` formats `p` as `"line:column"`.

**Example** `MdPos.formatPos MdPos.start = "1:1"`

### <a name="val-formatsourcepos"></a>`formatSourcePos`

```sml
val formatSourcePos : span -> string
```

`formatSourcePos sp` formats `sp` as CommonMark XML `sourcepos`
(`"line1:col1-line2:col2"`).

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError e` formats `e` as a single human-readable diagnostic line.

**Example** `MdPos.formatError {category = MdPos.Frontmatter, code = "F001", message = "bad yaml", span = {source = SOME "a.md", startPos = MdPos.start, endPos = MdPos.start}, context = NONE} = "a.md:1:1: [Frontmatter/F001] bad yaml"`

### <a name="val-formaterrorwithsource"></a>`formatErrorWithSource`

```sml
val formatErrorWithSource : string * error -> string
```

`formatErrorWithSource (src, e)` formats `e` followed by the offending
source line and a caret underline pointing at [`span`](#type-span).

### <a name="val-formatwarning"></a>`formatWarning`

```sml
val formatWarning : warning -> string
```

`formatWarning w` formats lint warning `w` as a single diagnostic line.

---

<sub>Generated by runedoc from lib/markdown/md\_pos\_sig.sml; do not edit.</sub>
