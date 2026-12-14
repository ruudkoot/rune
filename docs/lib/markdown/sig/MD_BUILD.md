# signature MD_BUILD

[Markdown](../README.md) &rsaquo; Markdown &rsaquo; **MD_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/markdown/md\_build\_sig.sml](../../../../lib/markdown/md_build_sig.sml) |

## Synopsis

```sml
signature MD_BUILD
structure MdBuild :> MD_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MdBuild`](../str/MdBuild.md) |  | [lib/markdown/md\_build.sml](../../../../lib/markdown/md_build.sml) |

Validating SML '97 combinators for constructing CommonMark, GFM, and
frontmatter Markdown documents guaranteed to emit valid Markdown and HTML.

## Contents

[Inline combinators](#inline-combinators) &middot;
[Block combinators](#block-combinators) &middot;
[Frontmatter &amp; document constructors](#frontmatter--document-constructors)

## Interface

<pre>
signature MD_BUILD =
sig
  val <a href="#val-text">text</a> : string -&gt; MdAst.inline
  val <a href="#val-code">code</a> : string -&gt; MdAst.inline
  val <a href="#val-em">em</a> : MdAst.inline list -&gt; MdAst.inline
  val <a href="#val-strong">strong</a> : MdAst.inline list -&gt; MdAst.inline
  val <a href="#val-strike">strike</a> : MdAst.inline list -&gt; MdAst.inline
  val <a href="#val-link">link</a> : {<a href="#fld-link.destination">destination</a> : string, <a href="#fld-link.title">title</a> : string option, <a href="#fld-link.text">text</a> : MdAst.inline list} -&gt; MdAst.inline
  val <a href="#val-image">image</a> : {<a href="#fld-image.source">source</a> : string, <a href="#fld-image.title">title</a> : string option, <a href="#fld-image.alt">alt</a> : MdAst.inline list} -&gt; MdAst.inline
  val <a href="#val-inlinehtml">inlineHtml</a> : string -&gt; MdAst.inline
  val <a href="#val-inlinemath">inlineMath</a> : string -&gt; MdAst.inline
  val <a href="#val-footnoteref">footnoteRef</a> : string -&gt; MdAst.inline
  val <a href="#val-softbreak">softBreak</a> : MdAst.inline
  val <a href="#val-hardbreak">hardBreak</a> : MdAst.inline
  val <a href="#val-heading">heading</a> : int -&gt; MdAst.inline list -&gt; MdAst.block
  val <a href="#val-headingwithid">headingWithId</a> : int -&gt; string -&gt; MdAst.inline list -&gt; MdAst.block
  val <a href="#val-para">para</a> : MdAst.inline list -&gt; MdAst.block
  val <a href="#val-codeblock">codeBlock</a> : {<a href="#fld-codeblock.info">info</a> : string, <a href="#fld-codeblock.text">text</a> : string} -&gt; MdAst.block
  val <a href="#val-mathblock">mathBlock</a> : string -&gt; MdAst.block
  val <a href="#val-htmlblock">htmlBlock</a> : string -&gt; MdAst.block
  val <a href="#val-quote">quote</a> : MdAst.block list -&gt; MdAst.block
  val <a href="#val-alert">alert</a> : MdAst.alert_kind -&gt; MdAst.block list -&gt; MdAst.block
  val <a href="#val-bulletlist">bulletList</a> : MdAst.block list list -&gt; MdAst.block
  val <a href="#val-orderedlist">orderedList</a> : int -&gt; MdAst.block list list -&gt; MdAst.block
  val <a href="#val-tasklist">taskList</a> : (bool * MdAst.block list) list -&gt; MdAst.block
  val <a href="#val-table">table</a> : {
    <a href="#fld-table.align">align</a> : MdAst.alignment list,
    <a href="#fld-table.header">header</a> : MdAst.inline list list,
    <a href="#fld-table.rows">rows</a> : MdAst.inline list list list
  } -&gt; MdAst.block
  val <a href="#val-deflist">defList</a> : (MdAst.inline list * MdAst.block list list) list -&gt; MdAst.block
  val <a href="#val-rule">rule</a> : MdAst.block
  val <a href="#val-yamlfrontmatter">yamlFrontmatter</a> : Yaml.value -&gt; MdAst.frontmatter
  val <a href="#val-tomlfrontmatter">tomlFrontmatter</a> : Toml.value -&gt; MdAst.frontmatter
  val <a href="#val-jsonfrontmatter">jsonFrontmatter</a> : Json.value -&gt; MdAst.frontmatter
  val <a href="#val-doc">doc</a> : MdAst.block list -&gt; MdAst.document
  val <a href="#val-docwith">docWith</a> : {
    <a href="#fld-docwith.frontmatter">frontmatter</a> : MdAst.frontmatter option,
    <a href="#fld-docwith.blocks">blocks</a> : MdAst.block list,
    <a href="#fld-docwith.linkdefs">linkDefs</a> : MdAst.link_def list,
    <a href="#fld-docwith.footnotes">footnotes</a> : MdAst.footnote_def list
  } -&gt; MdAst.document
end
</pre>

## Inline combinators

### <a name="val-text"></a>`text`

```sml
val text : string -> MdAst.inline
```

`text s` creates a validated UTF-8 text inline.

**Raises** [`MdPos.MdError`](../sig/MD_POS.md#exn-mderror) ([`Utf8`](../../unicode/str/Utf8.md)) if `s` is ill-formed UTF-8.

### <a name="val-code"></a>`code`

```sml
val code : string -> MdAst.inline
```

`code s` creates an inline code span.

### <a name="val-em"></a>`em`

```sml
val em : MdAst.inline list -> MdAst.inline
```

`em xs` creates an emphasis inline (`*...*`).

### <a name="val-strong"></a>`strong`

```sml
val strong : MdAst.inline list -> MdAst.inline
```

`strong xs` creates a strong emphasis inline (`**...**`).

### <a name="val-strike"></a>`strike`

```sml
val strike : MdAst.inline list -> MdAst.inline
```

`strike xs` creates a GFM strikethrough inline (`~~...~~`).

### <a name="val-link"></a>`link`

```sml
val link : {destination : string, title : string option, text : MdAst.inline list} -> MdAst.inline
```

`link {destination, title, text}` creates a hyperlink inline.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-link.destination"></a>`destination` | `string` |  |
| <a name="fld-link.title"></a>`title` | `string option` |  |
| <a name="fld-link.text"></a>`text` | `MdAst.inline list` |  |

### <a name="val-image"></a>`image`

```sml
val image : {source : string, title : string option, alt : MdAst.inline list} -> MdAst.inline
```

`image {source, title, alt}` creates an image inline.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-image.source"></a>`source` | `string` |  |
| <a name="fld-image.title"></a>`title` | `string option` |  |
| <a name="fld-image.alt"></a>`alt` | `MdAst.inline list` |  |

### <a name="val-inlinehtml"></a>`inlineHtml`

```sml
val inlineHtml : string -> MdAst.inline
```

`inlineHtml h` creates a raw inline HTML node.

### <a name="val-inlinemath"></a>`inlineMath`

```sml
val inlineMath : string -> MdAst.inline
```

`inlineMath tex` creates an inline `$tex$` math node.

### <a name="val-footnoteref"></a>`footnoteRef`

```sml
val footnoteRef : string -> MdAst.inline
```

`footnoteRef label` creates a `[^label]` footnote reference.

### <a name="val-softbreak"></a>`softBreak`

```sml
val softBreak : MdAst.inline
```

A soft line break inline.

### <a name="val-hardbreak"></a>`hardBreak`

```sml
val hardBreak : MdAst.inline
```

A hard line break inline.

## Block combinators

### <a name="val-heading"></a>`heading`

```sml
val heading : int -> MdAst.inline list -> MdAst.block
```

`heading level xs` constructs a heading of level `1..6`.

**Raises** [`MdPos.MdError`](../sig/MD_POS.md#exn-mderror) (`Serialization`) if `level < 1` or `level > 6`.

### <a name="val-headingwithid"></a>`headingWithId`

```sml
val headingWithId : int -> string -> MdAst.inline list -> MdAst.block
```

`headingWithId level id xs` constructs a heading with explicit `{#id}`.

### <a name="val-para"></a>`para`

```sml
val para : MdAst.inline list -> MdAst.block
```

`para xs` constructs a paragraph block.

### <a name="val-codeblock"></a>`codeBlock`

```sml
val codeBlock : {info : string, text : string} -> MdAst.block
```

`codeBlock {info, text}` constructs a fenced code block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-codeblock.info"></a>`info` | `string` |  |
| <a name="fld-codeblock.text"></a>`text` | `string` |  |

### <a name="val-mathblock"></a>`mathBlock`

```sml
val mathBlock : string -> MdAst.block
```

`mathBlock tex` constructs a `$$tex$$` display math block.

### <a name="val-htmlblock"></a>`htmlBlock`

```sml
val htmlBlock : string -> MdAst.block
```

`htmlBlock h` constructs a raw HTML block.

### <a name="val-quote"></a>`quote`

```sml
val quote : MdAst.block list -> MdAst.block
```

`quote bs` constructs a block quote.

### <a name="val-alert"></a>`alert`

```sml
val alert : MdAst.alert_kind -> MdAst.block list -> MdAst.block
```

`alert kind bs` constructs a GitHub callout alert (`> [!NOTE]`, etc.).

### <a name="val-bulletlist"></a>`bulletList`

```sml
val bulletList : MdAst.block list list -> MdAst.block
```

`bulletList items` constructs a tight unordered bullet list.

### <a name="val-orderedlist"></a>`orderedList`

```sml
val orderedList : int -> MdAst.block list list -> MdAst.block
```

`orderedList start items` constructs a tight ordered list starting at `start`.

### <a name="val-tasklist"></a>`taskList`

```sml
val taskList : (bool * MdAst.block list) list -> MdAst.block
```

`taskList items` constructs a GFM task list of `(checked, blocks)` items.

### <a name="val-table"></a>`table`

```sml
val table : {
  align : MdAst.alignment list,
  header : MdAst.inline list list,
  rows : MdAst.inline list list list
} -> MdAst.block
```

`table {align, header, rows}` constructs a validated GFM pipe table.

**Raises** [`MdPos.MdError`](../sig/MD_POS.md#exn-mderror) (`Serialization`) if `header` is empty or `align`
length mismatches `header`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table.align"></a>`align` | `MdAst.alignment list` |  |
| <a name="fld-table.header"></a>`header` | `MdAst.inline list list` |  |
| <a name="fld-table.rows"></a>`rows` | `MdAst.inline list list list` |  |

### <a name="val-deflist"></a>`defList`

```sml
val defList : (MdAst.inline list * MdAst.block list list) list -> MdAst.block
```

`defList entries` constructs a definition list.

### <a name="val-rule"></a>`rule`

```sml
val rule : MdAst.block
```

A thematic break (`---`) block.

## Frontmatter &amp; document constructors

### <a name="val-yamlfrontmatter"></a>`yamlFrontmatter`

```sml
val yamlFrontmatter : Yaml.value -> MdAst.frontmatter
```

`yamlFrontmatter v` constructs a YAML frontmatter block from [`Yaml.value`](../../yaml/sig/YAML.md#type-value).

### <a name="val-tomlfrontmatter"></a>`tomlFrontmatter`

```sml
val tomlFrontmatter : Toml.value -> MdAst.frontmatter
```

`tomlFrontmatter v` constructs a TOML frontmatter block from [`Toml.value`](../../toml/sig/TOML.md#type-value).

### <a name="val-jsonfrontmatter"></a>`jsonFrontmatter`

```sml
val jsonFrontmatter : Json.value -> MdAst.frontmatter
```

`jsonFrontmatter v` constructs a JSON frontmatter block from [`Json.value`](../../json/sig/JSON.md#type-value).

### <a name="val-doc"></a>`doc`

```sml
val doc : MdAst.block list -> MdAst.document
```

`doc blocks` constructs a Markdown document without frontmatter.

**Example** `Md.toHtml (MdBuild.doc [MdBuild.heading 1 [MdBuild.text "Hi"]]) = "<h1>Hi</h1>\n"`

### <a name="val-docwith"></a>`docWith`

```sml
val docWith : {
  frontmatter : MdAst.frontmatter option,
  blocks : MdAst.block list,
  linkDefs : MdAst.link_def list,
  footnotes : MdAst.footnote_def list
} -> MdAst.document
```

`docWith spec` constructs a full Markdown document with optional
frontmatter, link definitions, and footnotes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docwith.frontmatter"></a>`frontmatter` | `MdAst.frontmatter option` |  |
| <a name="fld-docwith.blocks"></a>`blocks` | `MdAst.block list` |  |
| <a name="fld-docwith.linkdefs"></a>`linkDefs` | `MdAst.link_def list` |  |
| <a name="fld-docwith.footnotes"></a>`footnotes` | `MdAst.footnote_def list` |  |

---

<sub>Generated by runedoc from lib/markdown/md\_build\_sig.sml; do not edit.</sub>
