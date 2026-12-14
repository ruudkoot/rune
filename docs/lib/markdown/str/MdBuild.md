# structure MdBuild

[Markdown](../README.md) &rsaquo; Markdown &rsaquo; [Structures](../structures.md) &rsaquo; **MdBuild**

|  |  |
| --- | --- |
| Signature | [`MD_BUILD`](../sig/MD_BUILD.md) |
| Status | required |
| Members | 31 |
| Tests | not listed |
| Source | [lib/markdown/md\_build.sml](../../../../lib/markdown/md_build.sml) |

## Synopsis

```sml
structure MdBuild :> MD_BUILD
```

## Members

What each means is on [`MD_BUILD`](../sig/MD_BUILD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`alert`](../sig/MD_BUILD.md#val-alert) | `MdAst.alert_kind -> MdAst.block list -> MdAst.block` |
| val | [`bulletList`](../sig/MD_BUILD.md#val-bulletlist) | `MdAst.block list list -> MdAst.block` |
| val | [`code`](../sig/MD_BUILD.md#val-code) | `string -> MdAst.inline` |
| val | [`codeBlock`](../sig/MD_BUILD.md#val-codeblock) | `{info : string, text : string} -> MdAst.block` |
| val | [`defList`](../sig/MD_BUILD.md#val-deflist) | `(MdAst.inline list * MdAst.block list list) list -> MdAst.block` |
| val | [`doc`](../sig/MD_BUILD.md#val-doc) | `MdAst.block list -> {blocks : MdAst.block list, footnotes : {blocks : MdAst.block list, label : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}} list, frontmatter : {kind : MdAst.fm_kind, raw : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}} option, linkDefs : {destination : string, label : string, normalized : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}, title : string option} list, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}}` |
| val | [`docWith`](../sig/MD_BUILD.md#val-docwith) | `{blocks : MdAst.block list, footnotes : {blocks : MdAst.block list, label : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}} list, frontmatter : {kind : MdAst.fm_kind, raw : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}} option, linkDefs : {destination : string, label : string, normalized : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}, title : string option} list} -> {blocks : MdAst.block list, footnotes : {blocks : MdAst.block list, label : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}} list, frontmatter : {kind : MdAst.fm_kind, raw : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}} option, linkDefs : {destination : string, label : string, normalized : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}, title : string option} list, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}}` |
| val | [`em`](../sig/MD_BUILD.md#val-em) | `MdAst.inline list -> MdAst.inline` |
| val | [`footnoteRef`](../sig/MD_BUILD.md#val-footnoteref) | `string -> MdAst.inline` |
| val | [`hardBreak`](../sig/MD_BUILD.md#val-hardbreak) | `MdAst.inline` |
| val | [`heading`](../sig/MD_BUILD.md#val-heading) | `int -> MdAst.inline list -> MdAst.block` |
| val | [`headingWithId`](../sig/MD_BUILD.md#val-headingwithid) | `int -> string -> MdAst.inline list -> MdAst.block` |
| val | [`htmlBlock`](../sig/MD_BUILD.md#val-htmlblock) | `string -> MdAst.block` |
| val | [`image`](../sig/MD_BUILD.md#val-image) | `{alt : MdAst.inline list, source : string, title : string option} -> MdAst.inline` |
| val | [`inlineHtml`](../sig/MD_BUILD.md#val-inlinehtml) | `string -> MdAst.inline` |
| val | [`inlineMath`](../sig/MD_BUILD.md#val-inlinemath) | `string -> MdAst.inline` |
| val | [`jsonFrontmatter`](../sig/MD_BUILD.md#val-jsonfrontmatter) | `Json.value -> {kind : MdAst.fm_kind, raw : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}}` |
| val | [`link`](../sig/MD_BUILD.md#val-link) | `{destination : string, text : MdAst.inline list, title : string option} -> MdAst.inline` |
| val | [`mathBlock`](../sig/MD_BUILD.md#val-mathblock) | `string -> MdAst.block` |
| val | [`orderedList`](../sig/MD_BUILD.md#val-orderedlist) | `int -> MdAst.block list list -> MdAst.block` |
| val | [`para`](../sig/MD_BUILD.md#val-para) | `MdAst.inline list -> MdAst.block` |
| val | [`quote`](../sig/MD_BUILD.md#val-quote) | `MdAst.block list -> MdAst.block` |
| val | [`rule`](../sig/MD_BUILD.md#val-rule) | `MdAst.block` |
| val | [`softBreak`](../sig/MD_BUILD.md#val-softbreak) | `MdAst.inline` |
| val | [`strike`](../sig/MD_BUILD.md#val-strike) | `MdAst.inline list -> MdAst.inline` |
| val | [`strong`](../sig/MD_BUILD.md#val-strong) | `MdAst.inline list -> MdAst.inline` |
| val | [`table`](../sig/MD_BUILD.md#val-table) | `{align : MdAst.alignment list, header : MdAst.inline list list, rows : MdAst.inline list list list} -> MdAst.block` |
| val | [`taskList`](../sig/MD_BUILD.md#val-tasklist) | `(bool * MdAst.block list) list -> MdAst.block` |
| val | [`text`](../sig/MD_BUILD.md#val-text) | `string -> MdAst.inline` |
| val | [`tomlFrontmatter`](../sig/MD_BUILD.md#val-tomlfrontmatter) | `Toml.value -> {kind : MdAst.fm_kind, raw : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}}` |
| val | [`yamlFrontmatter`](../sig/MD_BUILD.md#val-yamlfrontmatter) | `Yaml.value -> {kind : MdAst.fm_kind, raw : string, span : {endPos : {byteOffset : int, column : int, line : int}, source : string option, startPos : {byteOffset : int, column : int, line : int}}}` |

---

<sub>Generated by runedoc from lib/markdown/md\_build.sml; do not edit.</sub>
