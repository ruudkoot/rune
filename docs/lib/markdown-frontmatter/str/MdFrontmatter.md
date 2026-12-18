# structure MdFrontmatter

[\`lib/markdown/frontmatter\`](../README.md) &rsaquo; Text and terminals &rsaquo; [Structures](../structures.md) &rsaquo; **MdFrontmatter**

|  |  |
| --- | --- |
| Signature | [`MD_FRONTMATTER`](../sig/MD_FRONTMATTER.md) |
| Status | required |
| Members | 10 |
| Tests | not listed |
| Source | [lib/markdown/frontmatter/md\_frontmatter.sml](../../../../lib/markdown/frontmatter/md_frontmatter.sml) |

## Synopsis

```sml
structure MdFrontmatter :> MD_FRONTMATTER
```

## Members

What each means is on [`MD_FRONTMATTER`](../sig/MD_FRONTMATTER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`jsonFrontmatter`](../sig/MD_FRONTMATTER.md#val-jsonfrontmatter) | `{blocks : {astBlock : MdAst.block, bodyText : string, cleanSpan : (int * int) option, leadingTrivia : string, trailingNl : string} list, bomBytes : string, cfg : MdConfig.config, defaultLineEnding : string, deletedCount : int, fmTouched : bool, footerSpan : (int * int) option, footerTrivia : string, frontmatter : cst_fm option, insertedCount : int, source : string} -> Json.value option` |
| val | [`makeJsonFrontmatter`](../sig/MD_FRONTMATTER.md#val-makejsonfrontmatter) | `Json.value -> {kind : MdAst.fm_kind, raw : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| val | [`makeTomlFrontmatter`](../sig/MD_FRONTMATTER.md#val-maketomlfrontmatter) | `Toml.value -> {kind : MdAst.fm_kind, raw : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| val | [`makeYamlFrontmatter`](../sig/MD_FRONTMATTER.md#val-makeyamlfrontmatter) | `Yaml.value -> {kind : MdAst.fm_kind, raw : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| val | [`toJson`](../sig/MD_FRONTMATTER.md#val-tojson) | `{blocks : MdAst.block list, footnotes : {blocks : MdAst.block list, label : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list, frontmatter : {kind : MdAst.fm_kind, raw : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} option, linkDefs : {destination : string, label : string, normalized : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, title : string option} list, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} -> Json.value` |
| val | [`tomlFrontmatter`](../sig/MD_FRONTMATTER.md#val-tomlfrontmatter) | `{blocks : {astBlock : MdAst.block, bodyText : string, cleanSpan : (int * int) option, leadingTrivia : string, trailingNl : string} list, bomBytes : string, cfg : MdConfig.config, defaultLineEnding : string, deletedCount : int, fmTouched : bool, footerSpan : (int * int) option, footerTrivia : string, frontmatter : cst_fm option, insertedCount : int, source : string} -> Toml.value option` |
| val | [`updateJsonFrontmatter`](../sig/MD_FRONTMATTER.md#val-updatejsonfrontmatter) | `{blocks : {astBlock : MdAst.block, bodyText : string, cleanSpan : (int * int) option, leadingTrivia : string, trailingNl : string} list, bomBytes : string, cfg : MdConfig.config, defaultLineEnding : string, deletedCount : int, fmTouched : bool, footerSpan : (int * int) option, footerTrivia : string, frontmatter : cst_fm option, insertedCount : int, source : string} * (JsonDoc.doc -> JsonDoc.doc) -> {blocks : {astBlock : MdAst.block, bodyText : string, cleanSpan : (int * int) option, leadingTrivia : string, trailingNl : string} list, bomBytes : string, cfg : MdConfig.config, defaultLineEnding : string, deletedCount : int, fmTouched : bool, footerSpan : (int * int) option, footerTrivia : string, frontmatter : cst_fm option, insertedCount : int, source : string}` |
| val | [`updateTomlFrontmatter`](../sig/MD_FRONTMATTER.md#val-updatetomlfrontmatter) | `{blocks : {astBlock : MdAst.block, bodyText : string, cleanSpan : (int * int) option, leadingTrivia : string, trailingNl : string} list, bomBytes : string, cfg : MdConfig.config, defaultLineEnding : string, deletedCount : int, fmTouched : bool, footerSpan : (int * int) option, footerTrivia : string, frontmatter : cst_fm option, insertedCount : int, source : string} * (TomlDoc.doc -> TomlDoc.doc) -> {blocks : {astBlock : MdAst.block, bodyText : string, cleanSpan : (int * int) option, leadingTrivia : string, trailingNl : string} list, bomBytes : string, cfg : MdConfig.config, defaultLineEnding : string, deletedCount : int, fmTouched : bool, footerSpan : (int * int) option, footerTrivia : string, frontmatter : cst_fm option, insertedCount : int, source : string}` |
| val | [`updateYamlFrontmatter`](../sig/MD_FRONTMATTER.md#val-updateyamlfrontmatter) | `{blocks : {astBlock : MdAst.block, bodyText : string, cleanSpan : (int * int) option, leadingTrivia : string, trailingNl : string} list, bomBytes : string, cfg : MdConfig.config, defaultLineEnding : string, deletedCount : int, fmTouched : bool, footerSpan : (int * int) option, footerTrivia : string, frontmatter : cst_fm option, insertedCount : int, source : string} * (YamlDoc.doc -> YamlDoc.doc) -> {blocks : {astBlock : MdAst.block, bodyText : string, cleanSpan : (int * int) option, leadingTrivia : string, trailingNl : string} list, bomBytes : string, cfg : MdConfig.config, defaultLineEnding : string, deletedCount : int, fmTouched : bool, footerSpan : (int * int) option, footerTrivia : string, frontmatter : cst_fm option, insertedCount : int, source : string}` |
| val | [`yamlFrontmatter`](../sig/MD_FRONTMATTER.md#val-yamlfrontmatter) | `{blocks : {astBlock : MdAst.block, bodyText : string, cleanSpan : (int * int) option, leadingTrivia : string, trailingNl : string} list, bomBytes : string, cfg : MdConfig.config, defaultLineEnding : string, deletedCount : int, fmTouched : bool, footerSpan : (int * int) option, footerTrivia : string, frontmatter : cst_fm option, insertedCount : int, source : string} -> Yaml.value option` |

---

<sub>Generated by runedoc from lib/markdown/frontmatter/md\_frontmatter.sml; do not edit.</sub>
