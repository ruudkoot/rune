# structure MdAst

[Markdown](../README.md) &rsaquo; Text and terminals &rsaquo; [Structures](../structures.md) &rsaquo; **MdAst**

|  |  |
| --- | --- |
| Signature | [`MD_AST`](../sig/MD_AST.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/markdown/md\_ast.sml](../../../../lib/markdown/md_ast.sml) |

## Synopsis

```sml
structure MdAst :> MD_AST
```

## Members

What each means is on [`MD_AST`](../sig/MD_AST.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`alert_kind`](../sig/MD_AST.md#type-alert_kind) | `AlertNote` &#124; `AlertTip` &#124; `AlertImportant` &#124; `AlertWarning` &#124; `AlertCaution` |
| datatype | [`alignment`](../sig/MD_AST.md#type-alignment) | `AlignDefault` &#124; `AlignLeft` &#124; `AlignCenter` &#124; `AlignRight` |
| datatype | [`block`](../sig/MD_AST.md#type-block) | `Heading` &#124; `Paragraph` &#124; `CodeBlock` &#124; `MathBlock` &#124; `HtmlBlock` &#124; `Quote` &#124; `Alert` &#124; `List` &#124; `Table` &#124; `DefList` &#124; `Rule` |
| type | [`def_entry`](../sig/MD_AST.md#type-def_entry) | `{definitions : block list list, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, term : inline list}` |
| type | [`def_entry_data`](../sig/MD_AST.md#type-def_entry_data) | `{definitions : 'a list list, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, term : inline list}` |
| type | [`document`](../sig/MD_AST.md#type-document) | `{blocks : block list, footnotes : footnote_def list, frontmatter : frontmatter option, linkDefs : link_def list, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| datatype | [`fm_kind`](../sig/MD_AST.md#type-fm_kind) | `FmYaml` &#124; `FmToml` &#124; `FmJson` |
| type | [`footnote_def`](../sig/MD_AST.md#type-footnote_def) | `{blocks : block list, label : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| type | [`footnote_def_data`](../sig/MD_AST.md#type-footnote_def_data) | `{blocks : 'a list, label : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| type | [`frontmatter`](../sig/MD_AST.md#type-frontmatter) | `{kind : fm_kind, raw : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| type | [`image_info`](../sig/MD_AST.md#type-image_info) | `{alt : string, source : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, title : string option}` |
| datatype | [`inline`](../sig/MD_AST.md#type-inline) | `Text` &#124; `Code` &#124; `Emphasis` &#124; `Strong` &#124; `Strikethrough` &#124; `Link` &#124; `Image` &#124; `InlineHtml` &#124; `InlineMath` &#124; `FootnoteRef` &#124; `SoftBreak` &#124; `HardBreak` |
| type | [`link_def`](../sig/MD_AST.md#type-link_def) | `{destination : string, label : string, normalized : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, title : string option}` |
| type | [`link_info`](../sig/MD_AST.md#type-link_info) | `{destination : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, text : string, title : string option}` |
| type | [`list_item`](../sig/MD_AST.md#type-list_item) | `{blocks : block list, checked : bool option, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| type | [`list_item_data`](../sig/MD_AST.md#type-list_item_data) | `{blocks : 'a list, checked : bool option, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| type | [`task_info`](../sig/MD_AST.md#type-task_info) | `{checked : bool, index : int, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, text : string}` |
| type | [`toc_entry`](../sig/MD_AST.md#type-toc_entry) | `{level : int, slug : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, text : string}` |
| val | [`blockSpan`](../sig/MD_AST.md#val-blockspan) | `block -> {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}` |
| val | [`equal`](../sig/MD_AST.md#val-equal) | `document * document -> bool` |
| val | [`equalBlock`](../sig/MD_AST.md#val-equalblock) | `block * block -> bool` |
| val | [`equalInline`](../sig/MD_AST.md#val-equalinline) | `inline * inline -> bool` |
| val | [`extractCodeBlocks`](../sig/MD_AST.md#val-extractcodeblocks) | `document -> (string * string * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list` |
| val | [`extractImages`](../sig/MD_AST.md#val-extractimages) | `document -> image_info list` |
| val | [`extractLinks`](../sig/MD_AST.md#val-extractlinks) | `document -> link_info list` |
| val | [`extractTasks`](../sig/MD_AST.md#val-extracttasks) | `document -> task_info list` |
| val | [`extractToc`](../sig/MD_AST.md#val-extracttoc) | `document -> toc_entry list` |
| val | [`foldBlocks`](../sig/MD_AST.md#val-foldblocks) | `(block * 'a -> 'a) -> 'a -> document -> 'a` |
| val | [`inlineSpan`](../sig/MD_AST.md#val-inlinespan) | `inline -> {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}` |
| val | [`lint`](../sig/MD_AST.md#val-lint) | `document -> {code : string, kind : MdPos.warning_kind, message : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list` |
| val | [`mapInlines`](../sig/MD_AST.md#val-mapinlines) | `(inline -> inline) -> document -> document` |
| val | [`plainText`](../sig/MD_AST.md#val-plaintext) | `inline list -> string` |
| val | [`slugify`](../sig/MD_AST.md#val-slugify) | `string -> string` |

---

<sub>Generated by runedoc from lib/markdown/md\_ast.sml; do not edit.</sub>
