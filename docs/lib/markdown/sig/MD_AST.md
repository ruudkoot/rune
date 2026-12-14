# signature MD_AST

[Markdown](../README.md) &rsaquo; Markdown &rsaquo; **MD_AST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/markdown/md\_ast\_sig.sml](../../../../lib/markdown/md_ast_sig.sml) |

## Synopsis

```sml
signature MD_AST
structure MdAst :> MD_AST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MdAst`](../str/MdAst.md) |  | [lib/markdown/md\_ast.sml](../../../../lib/markdown/md_ast.sml) |

Full span-annotated CommonMark 0.31.2, GFM 0.29, and extension AST with
first-class `lib/yaml`, `lib/toml`, and `lib/json` frontmatter, extractors,
walkers, and document linting.

## Contents

[Equality, spans &amp; text extraction](#equality-spans--text-extraction) &middot;
[Walkers, extractors &amp; document linter](#walkers-extractors--document-linter)

## Interface

<pre>
signature MD_AST =
sig
  datatype <a href="#type-alignment">alignment</a> =
      <a href="#con-aligndefault">AlignDefault</a>
    | <a href="#con-alignleft">AlignLeft</a>
    | <a href="#con-aligncenter">AlignCenter</a>
    | <a href="#con-alignright">AlignRight</a>
  datatype <a href="#type-alert_kind">alert_kind</a> =
      <a href="#con-alertnote">AlertNote</a>
    | <a href="#con-alerttip">AlertTip</a>
    | <a href="#con-alertimportant">AlertImportant</a>
    | <a href="#con-alertwarning">AlertWarning</a>
    | <a href="#con-alertcaution">AlertCaution</a>
  datatype <a href="#type-fm_kind">fm_kind</a> =
      <a href="#con-fmyaml">FmYaml</a>
    | <a href="#con-fmtoml">FmToml</a>
    | <a href="#con-fmjson">FmJson</a>
  type <a href="#type-frontmatter">frontmatter</a> = {<a href="#fld-frontmatter.kind">kind</a> : fm_kind, <a href="#fld-frontmatter.raw">raw</a> : string, <a href="#fld-frontmatter.span">span</a> : MdPos.span}
  type <a href="#type-link_def">link_def</a> = {
    <a href="#fld-link_def.label">label</a> : string,
    <a href="#fld-link_def.normalized">normalized</a> : string,
    <a href="#fld-link_def.destination">destination</a> : string,
    <a href="#fld-link_def.title">title</a> : string option,
    <a href="#fld-link_def.span">span</a> : MdPos.span
  }
  datatype <a href="#type-inline">inline</a> =
      <a href="#con-text">Text</a> of {<a href="#fld-text.text">text</a> : string, <a href="#fld-text.span">span</a> : MdPos.span}
    | <a href="#con-code">Code</a> of {<a href="#fld-code.text">text</a> : string, <a href="#fld-code.span">span</a> : MdPos.span}
    | <a href="#con-emphasis">Emphasis</a> of {<a href="#fld-emphasis.children">children</a> : inline list, <a href="#fld-emphasis.span">span</a> : MdPos.span}
    | <a href="#con-strong">Strong</a> of {<a href="#fld-strong.children">children</a> : inline list, <a href="#fld-strong.span">span</a> : MdPos.span}
    | <a href="#con-strikethrough">Strikethrough</a> of {<a href="#fld-strikethrough.children">children</a> : inline list, <a href="#fld-strikethrough.span">span</a> : MdPos.span}
    | <a href="#con-link">Link</a> of {
        <a href="#fld-link.destination">destination</a> : string,
        <a href="#fld-link.title">title</a> : string option,
        <a href="#fld-link.label">label</a> : string option,
        <a href="#fld-link.autolink">autolink</a> : bool,
        <a href="#fld-link.children">children</a> : inline list,
        <a href="#fld-link.span">span</a> : MdPos.span
      }
    | <a href="#con-image">Image</a> of {
        <a href="#fld-image.source">source</a> : string,
        <a href="#fld-image.title">title</a> : string option,
        <a href="#fld-image.label">label</a> : string option,
        <a href="#fld-image.alt">alt</a> : inline list,
        <a href="#fld-image.span">span</a> : MdPos.span
      }
    | <a href="#con-inlinehtml">InlineHtml</a> of {<a href="#fld-inlinehtml.html">html</a> : string, <a href="#fld-inlinehtml.span">span</a> : MdPos.span}
    | <a href="#con-inlinemath">InlineMath</a> of {<a href="#fld-inlinemath.tex">tex</a> : string, <a href="#fld-inlinemath.span">span</a> : MdPos.span}
    | <a href="#con-footnoteref">FootnoteRef</a> of {<a href="#fld-footnoteref.label">label</a> : string, <a href="#fld-footnoteref.span">span</a> : MdPos.span}
    | <a href="#con-softbreak">SoftBreak</a> of MdPos.span
    | <a href="#con-hardbreak">HardBreak</a> of MdPos.span
  type 'block <a href="#type-list_item_data">list_item_data</a> = {
    <a href="#fld-list_item_data.checked">checked</a> : bool option,
    <a href="#fld-list_item_data.blocks">blocks</a> : 'block list,
    <a href="#fld-list_item_data.span">span</a> : MdPos.span
  }
  type 'block <a href="#type-def_entry_data">def_entry_data</a> = {
    <a href="#fld-def_entry_data.term">term</a> : inline list,
    <a href="#fld-def_entry_data.definitions">definitions</a> : 'block list list,
    <a href="#fld-def_entry_data.span">span</a> : MdPos.span
  }
  type 'block <a href="#type-footnote_def_data">footnote_def_data</a> = {
    <a href="#fld-footnote_def_data.label">label</a> : string,
    <a href="#fld-footnote_def_data.blocks">blocks</a> : 'block list,
    <a href="#fld-footnote_def_data.span">span</a> : MdPos.span
  }
  datatype <a href="#type-block">block</a> =
      <a href="#con-heading">Heading</a> of {
        <a href="#fld-heading.level">level</a> : int,
        <a href="#fld-heading.id">id</a> : string option,
        <a href="#fld-heading.style">style</a> : MdConfig.heading_style,
        <a href="#fld-heading.children">children</a> : inline list,
        <a href="#fld-heading.span">span</a> : MdPos.span
      }
    | <a href="#con-paragraph">Paragraph</a> of {<a href="#fld-paragraph.children">children</a> : inline list, <a href="#fld-paragraph.span">span</a> : MdPos.span}
    | <a href="#con-codeblock">CodeBlock</a> of {
        <a href="#fld-codeblock.info">info</a> : string,
        <a href="#fld-codeblock.fenced">fenced</a> : bool,
        <a href="#fld-codeblock.text">text</a> : string,
        <a href="#fld-codeblock.span">span</a> : MdPos.span
      }
    | <a href="#con-mathblock">MathBlock</a> of {<a href="#fld-mathblock.tex">tex</a> : string, <a href="#fld-mathblock.span">span</a> : MdPos.span}
    | <a href="#con-htmlblock">HtmlBlock</a> of {<a href="#fld-htmlblock.html">html</a> : string, <a href="#fld-htmlblock.span">span</a> : MdPos.span}
    | <a href="#con-quote">Quote</a> of {<a href="#fld-quote.blocks">blocks</a> : block list, <a href="#fld-quote.span">span</a> : MdPos.span}
    | <a href="#con-alert">Alert</a> of {<a href="#fld-alert.kind">kind</a> : alert_kind, <a href="#fld-alert.blocks">blocks</a> : block list, <a href="#fld-alert.span">span</a> : MdPos.span}
    | <a href="#con-list">List</a> of {
        <a href="#fld-list.ordered">ordered</a> : bool,
        <a href="#fld-list.start">start</a> : int,
        <a href="#fld-list.tight">tight</a> : bool,
        <a href="#fld-list.items">items</a> : block list_item_data list,
        <a href="#fld-list.span">span</a> : MdPos.span
      }
    | <a href="#con-table">Table</a> of {
        <a href="#fld-table.align">align</a> : alignment list,
        <a href="#fld-table.header">header</a> : inline list list,
        <a href="#fld-table.rows">rows</a> : inline list list list,
        <a href="#fld-table.span">span</a> : MdPos.span
      }
    | <a href="#con-deflist">DefList</a> of {<a href="#fld-deflist.entries">entries</a> : block def_entry_data list, <a href="#fld-deflist.span">span</a> : MdPos.span}
    | <a href="#con-rule">Rule</a> of MdPos.span
  type <a href="#type-list_item">list_item</a> = block list_item_data
  type <a href="#type-def_entry">def_entry</a> = block def_entry_data
  type <a href="#type-footnote_def">footnote_def</a> = block footnote_def_data
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.frontmatter">frontmatter</a> : frontmatter option,
    <a href="#fld-document.blocks">blocks</a> : block list,
    <a href="#fld-document.linkdefs">linkDefs</a> : link_def list,
    <a href="#fld-document.footnotes">footnotes</a> : footnote_def list,
    <a href="#fld-document.span">span</a> : MdPos.span
  }
  type <a href="#type-toc_entry">toc_entry</a> = {
    <a href="#fld-toc_entry.level">level</a> : int,
    <a href="#fld-toc_entry.text">text</a> : string,
    <a href="#fld-toc_entry.slug">slug</a> : string,
    <a href="#fld-toc_entry.span">span</a> : MdPos.span
  }
  type <a href="#type-link_info">link_info</a> = {
    <a href="#fld-link_info.destination">destination</a> : string,
    <a href="#fld-link_info.title">title</a> : string option,
    <a href="#fld-link_info.text">text</a> : string,
    <a href="#fld-link_info.span">span</a> : MdPos.span
  }
  type <a href="#type-image_info">image_info</a> = {
    <a href="#fld-image_info.source">source</a> : string,
    <a href="#fld-image_info.title">title</a> : string option,
    <a href="#fld-image_info.alt">alt</a> : string,
    <a href="#fld-image_info.span">span</a> : MdPos.span
  }
  type <a href="#type-task_info">task_info</a> = {
    <a href="#fld-task_info.index">index</a> : int,
    <a href="#fld-task_info.checked">checked</a> : bool,
    <a href="#fld-task_info.text">text</a> : string,
    <a href="#fld-task_info.span">span</a> : MdPos.span
  }
  val <a href="#val-equalinline">equalInline</a> : inline * inline -&gt; bool
  val <a href="#val-equalblock">equalBlock</a> : block * block -&gt; bool
  val <a href="#val-equal">equal</a> : document * document -&gt; bool
  val <a href="#val-blockspan">blockSpan</a> : block -&gt; MdPos.span
  val <a href="#val-inlinespan">inlineSpan</a> : inline -&gt; MdPos.span
  val <a href="#val-plaintext">plainText</a> : inline list -&gt; string
  val <a href="#val-slugify">slugify</a> : string -&gt; string
  val <a href="#val-mapinlines">mapInlines</a> : (inline -&gt; inline) -&gt; document -&gt; document
  val <a href="#val-foldblocks">foldBlocks</a> : (block * 'a -&gt; 'a) -&gt; 'a -&gt; document -&gt; 'a
  val <a href="#val-extracttoc">extractToc</a> : document -&gt; toc_entry list
  val <a href="#val-extractlinks">extractLinks</a> : document -&gt; link_info list
  val <a href="#val-extractimages">extractImages</a> : document -&gt; image_info list
  val <a href="#val-extractcodeblocks">extractCodeBlocks</a> : document -&gt; (string * string * MdPos.span) list
  val <a href="#val-extracttasks">extractTasks</a> : document -&gt; task_info list
  val <a href="#val-lint">lint</a> : document -&gt; MdPos.warning list
end
</pre>

### <a name="type-alignment"></a>`alignment`

```sml
datatype alignment =
    AlignDefault
  | AlignLeft
  | AlignCenter
  | AlignRight
```

Alignment of a GFM pipe-table column.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-aligndefault"></a>`AlignDefault` |  |  |
| <a name="con-alignleft"></a>`AlignLeft` |  |  |
| <a name="con-aligncenter"></a>`AlignCenter` |  |  |
| <a name="con-alignright"></a>`AlignRight` |  |  |

### <a name="type-alert_kind"></a>`alert_kind`

```sml
datatype alert_kind =
    AlertNote
  | AlertTip
  | AlertImportant
  | AlertWarning
  | AlertCaution
```

Kind of GitHub Alert / callout block (`> [!NOTE]`, etc.).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-alertnote"></a>`AlertNote` |  |  |
| <a name="con-alerttip"></a>`AlertTip` |  |  |
| <a name="con-alertimportant"></a>`AlertImportant` |  |  |
| <a name="con-alertwarning"></a>`AlertWarning` |  |  |
| <a name="con-alertcaution"></a>`AlertCaution` |  |  |

### <a name="type-fm_kind"></a>`fm_kind`

```sml
datatype fm_kind =
    FmYaml
  | FmToml
  | FmJson
```

Format of document frontmatter at byte offset 0.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fmyaml"></a>`FmYaml` |  |  |
| <a name="con-fmtoml"></a>`FmToml` |  |  |
| <a name="con-fmjson"></a>`FmJson` |  |  |

### <a name="type-frontmatter"></a>`frontmatter`

```sml
type frontmatter = {kind : fm_kind, raw : string, span : MdPos.span}
```

Document frontmatter carrying delimiter kind, raw body text, and span.

Parse YAML/TOML/JSON frontmatter into typed [`Yaml.value`](../../yaml/sig/YAML.md#type-value), [`Toml.value`](../../toml/sig/TOML.md#type-value), or
[`Json.value`](../../json/sig/JSON.md#type-value) via [`MdDoc.yamlFrontmatter`](../sig/MD_DOC.md#val-yamlfrontmatter), [`MdDoc.tomlFrontmatter`](../sig/MD_DOC.md#val-tomlfrontmatter), and
[`MdDoc.jsonFrontmatter`](../sig/MD_DOC.md#val-jsonfrontmatter), or directly with [`Yaml.parse`](../../yaml/sig/YAML.md#val-parse) / [`Toml.parse`](../../toml/sig/TOML.md#val-parse).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frontmatter.kind"></a>`kind` | `fm_kind` |  |
| <a name="fld-frontmatter.raw"></a>`raw` | `string` |  |
| <a name="fld-frontmatter.span"></a>`span` | `MdPos.span` |  |

### <a name="type-link_def"></a>`link_def`

```sml
type link_def = {
  label : string,
  normalized : string,
  destination : string,
  title : string option,
  span : MdPos.span
}
```

A CommonMark link reference definition (`[label]: destination "title"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-link_def.label"></a>`label` | `string` |  |
| <a name="fld-link_def.normalized"></a>`normalized` | `string` |  |
| <a name="fld-link_def.destination"></a>`destination` | `string` |  |
| <a name="fld-link_def.title"></a>`title` | `string option` |  |
| <a name="fld-link_def.span"></a>`span` | `MdPos.span` |  |

### <a name="type-inline"></a>`inline`

```sml
datatype inline =
    Text of {text : string, span : MdPos.span}
  | Code of {text : string, span : MdPos.span}
  | Emphasis of {children : inline list, span : MdPos.span}
  | Strong of {children : inline list, span : MdPos.span}
  | Strikethrough of {children : inline list, span : MdPos.span}
  | Link of {
      destination : string,
      title : string option,
      label : string option,
      autolink : bool,
      children : inline list,
      span : MdPos.span
    }
  | Image of {
      source : string,
      title : string option,
      label : string option,
      alt : inline list,
      span : MdPos.span
    }
  | InlineHtml of {html : string, span : MdPos.span}
  | InlineMath of {tex : string, span : MdPos.span}
  | FootnoteRef of {label : string, span : MdPos.span}
  | SoftBreak of MdPos.span
  | HardBreak of MdPos.span
```

A Markdown inline node carrying source span and GFM/extension metadata.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-text"></a>`Text` | `{text : string, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.span"></a>`span` | `MdPos.span` |  |
| <a name="con-code"></a>`Code` | `{text : string, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-code.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-code.span"></a>`span` | `MdPos.span` |  |
| <a name="con-emphasis"></a>`Emphasis` | `{children : inline list, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-emphasis.children"></a>`children` | `inline list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-emphasis.span"></a>`span` | `MdPos.span` |  |
| <a name="con-strong"></a>`Strong` | `{children : inline list, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-strong.children"></a>`children` | `inline list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-strong.span"></a>`span` | `MdPos.span` |  |
| <a name="con-strikethrough"></a>`Strikethrough` | `{children : inline list, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-strikethrough.children"></a>`children` | `inline list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-strikethrough.span"></a>`span` | `MdPos.span` |  |
| <a name="con-link"></a>`Link` | `{ destination : string, title : string option, label : string option, autolink : bool, children : inline list, span : MdPos.span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-link.destination"></a>`destination` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-link.title"></a>`title` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-link.label"></a>`label` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-link.autolink"></a>`autolink` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-link.children"></a>`children` | `inline list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-link.span"></a>`span` | `MdPos.span` |  |
| <a name="con-image"></a>`Image` | `{ source : string, title : string option, label : string option, alt : inline list, span : MdPos.span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.source"></a>`source` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.title"></a>`title` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.label"></a>`label` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.alt"></a>`alt` | `inline list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.span"></a>`span` | `MdPos.span` |  |
| <a name="con-inlinehtml"></a>`InlineHtml` | `{html : string, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inlinehtml.html"></a>`html` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inlinehtml.span"></a>`span` | `MdPos.span` |  |
| <a name="con-inlinemath"></a>`InlineMath` | `{tex : string, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inlinemath.tex"></a>`tex` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inlinemath.span"></a>`span` | `MdPos.span` |  |
| <a name="con-footnoteref"></a>`FootnoteRef` | `{label : string, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-footnoteref.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-footnoteref.span"></a>`span` | `MdPos.span` |  |
| <a name="con-softbreak"></a>`SoftBreak` | `MdPos.span` |  |
| <a name="con-hardbreak"></a>`HardBreak` | `MdPos.span` |  |

### <a name="type-list_item_data"></a>`list_item_data`

```sml
type 'block list_item_data = {
  checked : bool option,
  blocks : 'block list,
  span : MdPos.span
}
```

Parameterized list item carrying optional GFM task-list checkbox state.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-list_item_data.checked"></a>`checked` | `bool option` |  |
| <a name="fld-list_item_data.blocks"></a>`blocks` | `'block list` |  |
| <a name="fld-list_item_data.span"></a>`span` | `MdPos.span` |  |

### <a name="type-def_entry_data"></a>`def_entry_data`

```sml
type 'block def_entry_data = {
  term : inline list,
  definitions : 'block list list,
  span : MdPos.span
}
```

Parameterized definition-list entry (`term` paired with definition blocks).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-def_entry_data.term"></a>`term` | `inline list` |  |
| <a name="fld-def_entry_data.definitions"></a>`definitions` | `'block list list` |  |
| <a name="fld-def_entry_data.span"></a>`span` | `MdPos.span` |  |

### <a name="type-footnote_def_data"></a>`footnote_def_data`

```sml
type 'block footnote_def_data = {
  label : string,
  blocks : 'block list,
  span : MdPos.span
}
```

Parameterized footnote definition (`[^label]: ...`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-footnote_def_data.label"></a>`label` | `string` |  |
| <a name="fld-footnote_def_data.blocks"></a>`blocks` | `'block list` |  |
| <a name="fld-footnote_def_data.span"></a>`span` | `MdPos.span` |  |

### <a name="type-block"></a>`block`

```sml
datatype block =
    Heading of {
      level : int,
      id : string option,
      style : MdConfig.heading_style,
      children : inline list,
      span : MdPos.span
    }
  | Paragraph of {children : inline list, span : MdPos.span}
  | CodeBlock of {
      info : string,
      fenced : bool,
      text : string,
      span : MdPos.span
    }
  | MathBlock of {tex : string, span : MdPos.span}
  | HtmlBlock of {html : string, span : MdPos.span}
  | Quote of {blocks : block list, span : MdPos.span}
  | Alert of {kind : alert_kind, blocks : block list, span : MdPos.span}
  | List of {
      ordered : bool,
      start : int,
      tight : bool,
      items : block list_item_data list,
      span : MdPos.span
    }
  | Table of {
      align : alignment list,
      header : inline list list,
      rows : inline list list list,
      span : MdPos.span
    }
  | DefList of {entries : block def_entry_data list, span : MdPos.span}
  | Rule of MdPos.span
```

A Markdown block node with full source span and GFM/extension metadata.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-heading"></a>`Heading` | `{ level : int, id : string option, style : MdConfig.heading_style, children : inline list, span : MdPos.span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-heading.level"></a>`level` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-heading.id"></a>`id` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-heading.style"></a>`style` | `MdConfig.heading_style` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-heading.children"></a>`children` | `inline list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-heading.span"></a>`span` | `MdPos.span` |  |
| <a name="con-paragraph"></a>`Paragraph` | `{children : inline list, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paragraph.children"></a>`children` | `inline list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paragraph.span"></a>`span` | `MdPos.span` |  |
| <a name="con-codeblock"></a>`CodeBlock` | `{ info : string, fenced : bool, text : string, span : MdPos.span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-codeblock.info"></a>`info` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-codeblock.fenced"></a>`fenced` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-codeblock.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-codeblock.span"></a>`span` | `MdPos.span` |  |
| <a name="con-mathblock"></a>`MathBlock` | `{tex : string, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathblock.tex"></a>`tex` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathblock.span"></a>`span` | `MdPos.span` |  |
| <a name="con-htmlblock"></a>`HtmlBlock` | `{html : string, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-htmlblock.html"></a>`html` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-htmlblock.span"></a>`span` | `MdPos.span` |  |
| <a name="con-quote"></a>`Quote` | `{blocks : block list, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-quote.blocks"></a>`blocks` | `block list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-quote.span"></a>`span` | `MdPos.span` |  |
| <a name="con-alert"></a>`Alert` | `{kind : alert_kind, blocks : block list, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alert.kind"></a>`kind` | `alert_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alert.blocks"></a>`blocks` | `block list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alert.span"></a>`span` | `MdPos.span` |  |
| <a name="con-list"></a>`List` | `{ ordered : bool, start : int, tight : bool, items : block list_item_data list, span : MdPos.span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-list.ordered"></a>`ordered` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-list.start"></a>`start` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-list.tight"></a>`tight` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-list.items"></a>`items` | `block list_item_data list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-list.span"></a>`span` | `MdPos.span` |  |
| <a name="con-table"></a>`Table` | `{ align : alignment list, header : inline list list, rows : inline list list list, span : MdPos.span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-table.align"></a>`align` | `alignment list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-table.header"></a>`header` | `inline list list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-table.rows"></a>`rows` | `inline list list list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-table.span"></a>`span` | `MdPos.span` |  |
| <a name="con-deflist"></a>`DefList` | `{entries : block def_entry_data list, span : MdPos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-deflist.entries"></a>`entries` | `block def_entry_data list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-deflist.span"></a>`span` | `MdPos.span` |  |
| <a name="con-rule"></a>`Rule` | `MdPos.span` |  |

### <a name="type-list_item"></a>`list_item`

```sml
type list_item = block list_item_data
```

Instantiated list item type (`block list_item_data`).

### <a name="type-def_entry"></a>`def_entry`

```sml
type def_entry = block def_entry_data
```

Instantiated definition-list entry type (`block def_entry_data`).

### <a name="type-footnote_def"></a>`footnote_def`

```sml
type footnote_def = block footnote_def_data
```

Instantiated footnote definition type (`block footnote_def_data`).

### <a name="type-document"></a>`document`

```sml
type document = {
  frontmatter : frontmatter option,
  blocks : block list,
  linkDefs : link_def list,
  footnotes : footnote_def list,
  span : MdPos.span
}
```

A complete parsed Markdown document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.frontmatter"></a>`frontmatter` | `frontmatter option` |  |
| <a name="fld-document.blocks"></a>`blocks` | `block list` |  |
| <a name="fld-document.linkdefs"></a>`linkDefs` | `link_def list` |  |
| <a name="fld-document.footnotes"></a>`footnotes` | `footnote_def list` |  |
| <a name="fld-document.span"></a>`span` | `MdPos.span` |  |

### <a name="type-toc_entry"></a>`toc_entry`

```sml
type toc_entry = {
  level : int,
  text : string,
  slug : string,
  span : MdPos.span
}
```

A Table-of-Contents entry extracted from document headings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toc_entry.level"></a>`level` | `int` |  |
| <a name="fld-toc_entry.text"></a>`text` | `string` |  |
| <a name="fld-toc_entry.slug"></a>`slug` | `string` |  |
| <a name="fld-toc_entry.span"></a>`span` | `MdPos.span` |  |

### <a name="type-link_info"></a>`link_info`

```sml
type link_info = {
  destination : string,
  title : string option,
  text : string,
  span : MdPos.span
}
```

An extracted link summary record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-link_info.destination"></a>`destination` | `string` |  |
| <a name="fld-link_info.title"></a>`title` | `string option` |  |
| <a name="fld-link_info.text"></a>`text` | `string` |  |
| <a name="fld-link_info.span"></a>`span` | `MdPos.span` |  |

### <a name="type-image_info"></a>`image_info`

```sml
type image_info = {
  source : string,
  title : string option,
  alt : string,
  span : MdPos.span
}
```

An extracted image summary record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-image_info.source"></a>`source` | `string` |  |
| <a name="fld-image_info.title"></a>`title` | `string option` |  |
| <a name="fld-image_info.alt"></a>`alt` | `string` |  |
| <a name="fld-image_info.span"></a>`span` | `MdPos.span` |  |

### <a name="type-task_info"></a>`task_info`

```sml
type task_info = {
  index : int,
  checked : bool,
  text : string,
  span : MdPos.span
}
```

An extracted GFM task-list item summary record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-task_info.index"></a>`index` | `int` |  |
| <a name="fld-task_info.checked"></a>`checked` | `bool` |  |
| <a name="fld-task_info.text"></a>`text` | `string` |  |
| <a name="fld-task_info.span"></a>`span` | `MdPos.span` |  |

## Equality, spans &amp; text extraction

### <a name="val-equalinline"></a>`equalInline`

```sml
val equalInline : inline * inline -> bool
```

`equalInline (a, b)` tests structural equality of two inlines ignoring spans.

### <a name="val-equalblock"></a>`equalBlock`

```sml
val equalBlock : block * block -> bool
```

`equalBlock (a, b)` tests structural equality of two blocks ignoring spans.

### <a name="val-equal"></a>`equal`

```sml
val equal : document * document -> bool
```

`equal (a, b)` tests structural equality of two documents ignoring spans.

### <a name="val-blockspan"></a>`blockSpan`

```sml
val blockSpan : block -> MdPos.span
```

`blockSpan b` returns the source span of block `b`.

### <a name="val-inlinespan"></a>`inlineSpan`

```sml
val inlineSpan : inline -> MdPos.span
```

`inlineSpan i` returns the source span of inline `i`.

### <a name="val-plaintext"></a>`plainText`

```sml
val plainText : inline list -> string
```

`plainText inlines` flattens `inlines` to plain UTF-8 text.

**Example** `MdAst.plainText [MdAst.Text {text = "Hi ", span = MdPos.emptySpan}, MdAst.Code {text = "x", span = MdPos.emptySpan}] = "Hi x"`

### <a name="val-slugify"></a>`slugify`

```sml
val slugify : string -> string
```

`slugify s` computes a GitHub-style lowercase ASCII/Unicode anchor slug.

**Example** `MdAst.slugify "Hello, World! 2.0" = "hello-world-20"`

## Walkers, extractors &amp; document linter

### <a name="val-mapinlines"></a>`mapInlines`

```sml
val mapInlines : (inline -> inline) -> document -> document
```

`mapInlines f doc` transforms every inline node in `doc` bottom-up via `f`.

### <a name="val-foldblocks"></a>`foldBlocks`

```sml
val foldBlocks : (block * 'a -> 'a) -> 'a -> document -> 'a
```

`foldBlocks f init doc` folds `f` pre-order over every block in `doc`.

### <a name="val-extracttoc"></a>`extractToc`

```sml
val extractToc : document -> toc_entry list
```

`extractToc doc` extracts deduplicated heading TOC entries in document order.

### <a name="val-extractlinks"></a>`extractLinks`

```sml
val extractLinks : document -> link_info list
```

`extractLinks doc` returns all links in `doc` in document order.

### <a name="val-extractimages"></a>`extractImages`

```sml
val extractImages : document -> image_info list
```

`extractImages doc` returns all images in `doc` in document order.

### <a name="val-extractcodeblocks"></a>`extractCodeBlocks`

```sml
val extractCodeBlocks : document -> (string * string * MdPos.span) list
```

`extractCodeBlocks doc` returns `(info, text, span)` for every code block.

### <a name="val-extracttasks"></a>`extractTasks`

```sml
val extractTasks : document -> task_info list
```

`extractTasks doc` returns all GFM task list items with 0-based indices.

### <a name="val-lint"></a>`lint`

```sml
val lint : document -> MdPos.warning list
```

`lint doc` analyzes `doc` and returns non-fatal structural warnings.

---

<sub>Generated by runedoc from lib/markdown/md\_ast\_sig.sml; do not edit.</sub>
