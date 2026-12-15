# signature MD

[Markdown](../README.md) &rsaquo; Markdown &rsaquo; **MD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/markdown/md\_sig.sml](../../../../lib/markdown/md_sig.sml) |

## Synopsis

```sml
signature MD
structure Md :> MD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Md`](../str/Md.md) |  | [lib/markdown/md.sml](../../../../lib/markdown/md.sml) |

High-level CommonMark 0.31.2, GFM 0.29, and extension parser, context-safe
Markdown serializer, HTML &amp; CommonMark XML renderers, and JSON/Pretty bridges.

## Contents

[Parsing](#parsing) &middot;
[Context-safe Markdown serialization &amp; atomic file writing](#context-safe-markdown-serialization--atomic-file-writing) &middot;
[HTML, CommonMark XML, JSON &amp; Pretty rendering](#html-commonmark-xml-json--pretty-rendering)

## Interface

<pre>
signature MD =
sig
  datatype <a href="#type-role">role</a> =
      <a href="#con-head">Head</a> of int
    | <a href="#con-mono">Mono</a>
    | <a href="#con-italic">Italic</a>
    | <a href="#con-bold">Bold</a>
    | <a href="#con-strike">Strike</a>
    | <a href="#con-anchor">Anchor</a> of string
    | <a href="#con-quoted">Quoted</a>
    | <a href="#con-alertrole">AlertRole</a> of MdAst.alert_kind
    | <a href="#con-marker">Marker</a>
    | <a href="#con-taskchecked">TaskChecked</a>
    | <a href="#con-taskunchecked">TaskUnchecked</a>
    | <a href="#con-ruler">Ruler</a>
    | <a href="#con-mathrole">MathRole</a>
    | <a href="#con-frontmatterrole">FrontmatterRole</a>
  val <a href="#val-parse">parse</a> : string -&gt; MdAst.document
  val <a href="#val-parsewith">parseWith</a> : MdConfig.config -&gt; string -&gt; MdAst.document
  val <a href="#val-parsebytes">parseBytes</a> : MdConfig.config -&gt; Word8Vector.vector -&gt; MdAst.document
  val <a href="#val-parsefile">parseFile</a> : MdConfig.config -&gt; string -&gt; MdAst.document
  val <a href="#val-encode">encode</a> : MdAst.document -&gt; string
  val <a href="#val-encodewith">encodeWith</a> : MdConfig.emit_config -&gt; MdAst.document -&gt; string
  val <a href="#val-writefile">writeFile</a> : MdConfig.emit_config -&gt; string -&gt; MdAst.document -&gt; unit
  val <a href="#val-tohtml">toHtml</a> : MdAst.document -&gt; string
  val <a href="#val-tohtmlwith">toHtmlWith</a> : MdConfig.html_config -&gt; MdAst.document -&gt; string
  val <a href="#val-tohtmlwithmath">toHtmlWithMath</a> : MdConfig.html_config * ({<a href="#fld-tohtmlwithmath.display">display</a> : bool, <a href="#fld-tohtmlwithmath.tex">tex</a> : string} -&gt; string) -&gt; MdAst.document -&gt; string
  val <a href="#val-tocommonmarkxml">toCommonMarkXml</a> : MdAst.document -&gt; string
  val <a href="#val-tojson">toJson</a> : MdAst.document -&gt; Json.value
  val <a href="#val-todoc">toDoc</a> : MdAst.document -&gt; role Pretty.doc
  val <a href="#val-totext">toText</a> : int -&gt; MdAst.document -&gt; string
end
</pre>

### <a name="type-role"></a>`role`

```sml
datatype role =
    Head of int
  | Mono
  | Italic
  | Bold
  | Strike
  | Anchor of string
  | Quoted
  | AlertRole of MdAst.alert_kind
  | Marker
  | TaskChecked
  | TaskUnchecked
  | Ruler
  | MathRole
  | FrontmatterRole
```

Semantic syntax roles for `lib/pretty`\-annotated terminal rendering.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-head"></a>`Head` | `int` |  |
| <a name="con-mono"></a>`Mono` |  |  |
| <a name="con-italic"></a>`Italic` |  |  |
| <a name="con-bold"></a>`Bold` |  |  |
| <a name="con-strike"></a>`Strike` |  |  |
| <a name="con-anchor"></a>`Anchor` | `string` |  |
| <a name="con-quoted"></a>`Quoted` |  |  |
| <a name="con-alertrole"></a>`AlertRole` | `MdAst.alert_kind` |  |
| <a name="con-marker"></a>`Marker` |  |  |
| <a name="con-taskchecked"></a>`TaskChecked` |  |  |
| <a name="con-taskunchecked"></a>`TaskUnchecked` |  |  |
| <a name="con-ruler"></a>`Ruler` |  |  |
| <a name="con-mathrole"></a>`MathRole` |  |  |
| <a name="con-frontmatterrole"></a>`FrontmatterRole` |  |  |

## Parsing

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> MdAst.document
```

`parse s` parses `s` under [`MdConfig.default`](../sig/MD_CONFIG.md#val-default) (GFM 0.29).

**Raises** [`MdPos.MdError`](../sig/MD_POS.md#exn-mderror) on frontmatter, UTF-8, or resource limit errors.

**Example** `Md.toHtml (Md.parse "~~gone~~") = "<p><del>gone</del></p>\n"`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : MdConfig.config -> string -> MdAst.document
```

`parseWith cfg s` parses `s` under explicit configuration `cfg`.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : MdConfig.config -> Word8Vector.vector -> MdAst.document
```

`parseBytes cfg bytes` parses UTF-8 `bytes` under `cfg`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : MdConfig.config -> string -> MdAst.document
```

`parseFile cfg path` reads and parses Markdown file `path` under `cfg`.

## Context-safe Markdown serialization &amp; atomic file writing

### <a name="val-encode"></a>`encode`

```sml
val encode : MdAst.document -> string
```

`encode doc` serializes `doc` as valid GFM/CommonMark under `defaultEmit`.

**Example** `Md.toHtml (Md.parse (Md.encode (Md.parse "# Hi\n\n*a* **b**\n"))) = "<h1>Hi</h1>\n<p><em>a</em> <strong>b</strong></p>\n"`

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : MdConfig.emit_config -> MdAst.document -> string
```

`encodeWith opts doc` serializes `doc` using explicit `opts`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : MdConfig.emit_config -> string -> MdAst.document -> unit
```

`writeFile opts path doc` atomically writes `doc` to `path` via sibling
temp file, [`Posix.IO.fsync`](../../basis/sig/POSIX_IO.md#val-fsync), and [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename).

## HTML, CommonMark XML, JSON &amp; Pretty rendering

### <a name="val-tohtml"></a>`toHtml`

```sml
val toHtml : MdAst.document -> string
```

`toHtml doc` renders `doc` as HTML using [`MdConfig.gfmHtml`](../sig/MD_CONFIG.md#val-gfmhtml).

### <a name="val-tohtmlwith"></a>`toHtmlWith`

```sml
val toHtmlWith : MdConfig.html_config -> MdAst.document -> string
```

`toHtmlWith opts doc` renders `doc` as HTML under explicit `opts`.

### <a name="val-tohtmlwithmath"></a>`toHtmlWithMath`

```sml
val toHtmlWithMath : MdConfig.html_config * ({display : bool, tex : string} -> string) -> MdAst.document -> string
```

`toHtmlWithMath (opts, renderMath) doc` renders `doc` as HTML using a custom
callback for inline and display math spans.

Calls `renderMath {display = false, tex}` for inline math and
`renderMath {display = true, tex}` for display math blocks (for example,
rendering LaTeX into inline W3C MathML `<math>`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tohtmlwithmath.display"></a>`display` | `bool` |  |
| <a name="fld-tohtmlwithmath.tex"></a>`tex` | `string` |  |

### <a name="val-tocommonmarkxml"></a>`toCommonMarkXml`

```sml
val toCommonMarkXml : MdAst.document -> string
```

`toCommonMarkXml doc` renders `doc` in official CommonMark XML DTD format
(`http://commonmark.org/xml/1.0`, matching `cmark --to xml`).

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : MdAst.document -> Json.value
```

`toJson doc` exports `doc` as a structured [`Json.value`](../../json/sig/JSON.md#type-value) AST.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : MdAst.document -> role Pretty.doc
```

`toDoc doc` builds a syntax-annotated [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) for terminal display.

### <a name="val-totext"></a>`toText`

```sml
val toText : int -> MdAst.document -> string
```

`toText width doc` renders `doc` as wrapped plain text at column `width`.

---

<sub>Generated by runedoc from lib/markdown/md\_sig.sml; do not edit.</sub>
