# structure MdStream

[Markdown](../README.md) &rsaquo; Text and terminals &rsaquo; [Structures](../structures.md) &rsaquo; **MdStream**

|  |  |
| --- | --- |
| Signature | [`MD_STREAM`](../sig/MD_STREAM.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/markdown/md\_stream.sml](../../../../lib/markdown/md_stream.sml) |

## Synopsis

```sml
structure MdStream :> MD_STREAM
```

## Members

What each means is on [`MD_STREAM`](../sig/MD_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`event`](../sig/MD_STREAM.md#type-event) | `DocumentStart` &#124; `DocumentEnd` &#124; `Frontmatter` &#124; `HeadingStart` &#124; `HeadingEnd` &#124; `ParagraphStart` &#124; `ParagraphEnd` &#124; `CodeBlock` &#124; `MathBlock` &#124; `HtmlBlock` &#124; `QuoteStart` &#124; `QuoteEnd` &#124; `AlertStart` &#124; `AlertEnd` &#124; `ListStart` &#124; `ListEnd` &#124; `ListItemStart` &#124; `ListItemEnd` &#124; `TableStart` &#124; `TableEnd` &#124; `TableHeadStart` &#124; `TableHeadEnd` &#124; `TableRowStart` &#124; `TableRowEnd` &#124; `TableCellStart` &#124; `TableCellEnd` &#124; `Rule` &#124; `LinkDef` &#124; `FootnoteStart` &#124; `FootnoteEnd` &#124; `Text` &#124; `Code` &#124; `EmphasisStart` &#124; `EmphasisEnd` &#124; `StrongStart` &#124; `StrongEnd` &#124; `StrikeStart` &#124; `StrikeEnd` &#124; `LinkStart` &#124; `LinkEnd` &#124; `ImageStart` &#124; `ImageEnd` &#124; `InlineHtml` &#124; `InlineMath` &#124; `FootnoteRef` &#124; `SoftBreak` &#124; `HardBreak` |
| datatype | [`fm_kind`](../sig/MD_STREAM.md#type-fm_kind) | `FmYaml` &#124; `FmToml` &#124; `FmJson` |
| type | [`push_decoder`](../sig/MD_STREAM.md#type-push_decoder) | *a type of its own* |
| type | [`reader`](../sig/MD_STREAM.md#type-reader) | *a type of its own* |
| type | [`writer`](../sig/MD_STREAM.md#type-writer) | *a type of its own* |
| val | [`app`](../sig/MD_STREAM.md#val-app) | `(event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} -> unit) -> reader -> unit` |
| val | [`feed`](../sig/MD_STREAM.md#val-feed) | `push_decoder * Word8VectorSlice.slice -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list * push_decoder` |
| val | [`finishPush`](../sig/MD_STREAM.md#val-finishpush) | `push_decoder -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list` |
| val | [`finishWriter`](../sig/MD_STREAM.md#val-finishwriter) | `writer -> unit` |
| val | [`fold`](../sig/MD_STREAM.md#val-fold) | `(event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} * 'a -> 'a) -> 'a -> reader -> 'a` |
| val | [`fromBinStream`](../sig/MD_STREAM.md#val-frombinstream) | `MdConfig.config -> BinIO.instream -> reader` |
| val | [`fromBytes`](../sig/MD_STREAM.md#val-frombytes) | `MdConfig.config -> Word8Vector.vector -> reader` |
| val | [`fromChunks`](../sig/MD_STREAM.md#val-fromchunks) | `MdConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader` |
| val | [`fromString`](../sig/MD_STREAM.md#val-fromstring) | `MdConfig.config -> string -> reader` |
| val | [`fromSubstring`](../sig/MD_STREAM.md#val-fromsubstring) | `MdConfig.config -> Substring.substring -> reader` |
| val | [`fromTextStream`](../sig/MD_STREAM.md#val-fromtextstream) | `MdConfig.config -> TextIO.instream -> reader` |
| val | [`htmlWriterToSink`](../sig/MD_STREAM.md#val-htmlwritertosink) | `{hardBreak : string, headingIds : bool, softBreak : string, tagFilter : bool, unsafeHtml : bool, xhtml : bool} -> (string -> unit) -> writer` |
| val | [`htmlWriterToTextStream`](../sig/MD_STREAM.md#val-htmlwritertotextstream) | `{hardBreak : string, headingIds : bool, softBreak : string, tagFilter : bool, unsafeHtml : bool, xhtml : bool} -> TextIO.outstream -> writer` |
| val | [`mdWriterToSink`](../sig/MD_STREAM.md#val-mdwritertosink) | `{alignTables : bool, bullet : MdConfig.bullet_char, emphasis : MdConfig.emphasis_char, fence : MdConfig.fence_char, headingStyle : MdConfig.heading_style, lineEnding : string, width : int} -> (string -> unit) -> writer` |
| val | [`mdWriterToTextStream`](../sig/MD_STREAM.md#val-mdwritertotextstream) | `{alignTables : bool, bullet : MdConfig.bullet_char, emphasis : MdConfig.emphasis_char, fence : MdConfig.fence_char, headingStyle : MdConfig.heading_style, lineEnding : string, width : int} -> TextIO.outstream -> writer` |
| val | [`next`](../sig/MD_STREAM.md#val-next) | `reader -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) option` |
| val | [`pushDecoder`](../sig/MD_STREAM.md#val-pushdecoder) | `MdConfig.config -> push_decoder` |
| val | [`toList`](../sig/MD_STREAM.md#val-tolist) | `reader -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list` |
| val | [`writeEvent`](../sig/MD_STREAM.md#val-writeevent) | `writer * event -> unit` |

---

<sub>Generated by runedoc from lib/markdown/md\_stream.sml; do not edit.</sub>
