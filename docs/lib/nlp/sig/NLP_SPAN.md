# signature NLP_SPAN

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_SPAN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_span\_sig.sml](../../../../lib/nlp/nlp_span_sig.sml) |

## Synopsis

```sml
signature NLP_SPAN
structure NlpSpan :> NLP_SPAN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpSpan`](../str/NlpSpan.md) | Lossless 0-based UTF-8 byte spans and O(log n) checkpointed offset mapping (docs/plans/lib/nlp.md, M3). | [lib/nlp/nlp\_span.sml](../../../../lib/nlp/nlp_span.sml) |

Lossless 0-based UTF-8 byte spans and O(log n) checkpointed offset mapping.

## Interface

<pre>
signature NLP_SPAN =
sig
  type <a href="#type-byte_span">byte_span</a> = {
    <a href="#fld-byte_span.startbyte">startByte</a> : int,
    <a href="#fld-byte_span.endbyte">endByte</a> : int
  }
  type <a href="#type-char_span">char_span</a> = {
    <a href="#fld-char_span.startchar">startChar</a> : int,
    <a href="#fld-char_span.endchar">endChar</a> : int
  }
  type <a href="#type-offset_map">offset_map</a>
  val <a href="#val-bytespan">byteSpan</a> : int * int -&gt; byte_span
  val <a href="#val-charspan">charSpan</a> : int * int -&gt; char_span
  val <a href="#val-buildoffsetmap">buildOffsetMap</a> : string -&gt; offset_map
  val <a href="#val-bytelength">byteLength</a> : offset_map -&gt; int
  val <a href="#val-charlength">charLength</a> : offset_map -&gt; int
  val <a href="#val-utf16length">utf16Length</a> : offset_map -&gt; int
  val <a href="#val-slice">slice</a> : string * byte_span -&gt; string
  val <a href="#val-bytetochar">byteToChar</a> : offset_map * int -&gt; int
  val <a href="#val-chartobyte">charToByte</a> : offset_map * int -&gt; int
  val <a href="#val-bytetoutf16">byteToUtf16</a> : offset_map * int -&gt; int
  val <a href="#val-utf16tobyte">utf16ToByte</a> : offset_map * int -&gt; int
  val <a href="#val-bytetolinecol">byteToLineCol</a> : offset_map * int -&gt; {<a href="#fld-bytetolinecol.line">line</a> : int, <a href="#fld-bytetolinecol.col">col</a> : int}
  val <a href="#val-bytetosourcepos">byteToSourcePos</a> : offset_map * int -&gt; SourcePos.pos
  val <a href="#val-bytetosourcespan">byteToSourceSpan</a> : offset_map * string option * byte_span -&gt; SourcePos.span
  val <a href="#val-bytespantocharspan">byteSpanToCharSpan</a> : offset_map * byte_span -&gt; char_span
  val <a href="#val-charspantobytespan">charSpanToByteSpan</a> : offset_map * char_span -&gt; byte_span
end
</pre>

### <a name="type-byte_span"></a>`byte_span`

```sml
type byte_span = {
  startByte : int,
  endByte : int
}
```

Half-open `[startByte, endByte)` byte range into a UTF-8 string.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-byte_span.startbyte"></a>`startByte` | `int` |  |
| <a name="fld-byte_span.endbyte"></a>`endByte` | `int` |  |

### <a name="type-char_span"></a>`char_span`

```sml
type char_span = {
  startChar : int,
  endChar : int
}
```

Half-open `[startChar, endChar)` Unicode scalar range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-char_span.startchar"></a>`startChar` | `int` |  |
| <a name="fld-char_span.endchar"></a>`endChar` | `int` |  |

### <a name="type-offset_map"></a>`offset_map`

```sml
type offset_map
```

Checkpointed O(log n) index mapping UTF-8 bytes, Unicode scalars, UTF-16 code units, and lines.

### <a name="val-bytespan"></a>`byteSpan`

```sml
val byteSpan : int * int -> byte_span
```

`byteSpan (lo, hi)` constructs a validated [`byte_span`](#type-byte_span) with `0 <= lo <= hi`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `lo < 0` or `hi < lo`.

**Example** `NlpSpan.byteSpan (2, 5) = {startByte = 2, endByte = 5}`

### <a name="val-charspan"></a>`charSpan`

```sml
val charSpan : int * int -> char_span
```

`charSpan (lo, hi)` constructs a validated [`char_span`](#type-char_span) with `0 <= lo <= hi`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `lo < 0` or `hi < lo`.

**Example** `NlpSpan.charSpan (1, 4) = {startChar = 1, endChar = 4}`

### <a name="val-buildoffsetmap"></a>`buildOffsetMap`

```sml
val buildOffsetMap : string -> offset_map
```

`buildOffsetMap s` indexes UTF-8 scalar, UTF-16, and line checkpoints across `s`.

**Example** `NlpSpan.charLength (NlpSpan.buildOffsetMap "a\240\159\152\128b") = 3`

### <a name="val-bytelength"></a>`byteLength`

```sml
val byteLength : offset_map -> int
```

`byteLength om` returns the total UTF-8 byte length of the indexed string.

**Example** `NlpSpan.byteLength (NlpSpan.buildOffsetMap "\240\159\152\128") = 4`

### <a name="val-charlength"></a>`charLength`

```sml
val charLength : offset_map -> int
```

`charLength om` returns the total Unicode scalar count of the indexed string.

### <a name="val-utf16length"></a>`utf16Length`

```sml
val utf16Length : offset_map -> int
```

`utf16Length om` returns the total UTF-16 code unit count, counting astral scalars as two.

**Example** `NlpSpan.utf16Length (NlpSpan.buildOffsetMap "\240\159\152\128") = 2`

### <a name="val-slice"></a>`slice`

```sml
val slice : string * byte_span -> string
```

`slice (s, sp)` extracts the substring of `s` covered by `sp`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `sp` is out of bounds for `s`.

**Example** `NlpSpan.slice ("hello world", {startByte = 6, endByte = 11}) = "world"`

### <a name="val-bytetochar"></a>`byteToChar`

```sml
val byteToChar : offset_map * int -> int
```

`byteToChar (om, byteOff)` converts 0-based UTF-8 byte offset `byteOff` to a 0-based scalar index.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `byteOff < 0` or `byteOff > byteLength om`.

**Example** `NlpSpan.byteToChar (NlpSpan.buildOffsetMap "\240\159\152\128x", 4) = 1`

### <a name="val-chartobyte"></a>`charToByte`

```sml
val charToByte : offset_map * int -> int
```

`charToByte (om, charOff)` converts 0-based scalar index `charOff` to a 0-based UTF-8 byte offset.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `charOff < 0` or `charOff > charLength om`.

**Example** `NlpSpan.charToByte (NlpSpan.buildOffsetMap "\240\159\152\128x", 1) = 4`

### <a name="val-bytetoutf16"></a>`byteToUtf16`

```sml
val byteToUtf16 : offset_map * int -> int
```

`byteToUtf16 (om, byteOff)` converts 0-based UTF-8 byte offset `byteOff` to a 0-based UTF-16 offset.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `byteOff < 0` or `byteOff > byteLength om`.

**Example** `NlpSpan.byteToUtf16 (NlpSpan.buildOffsetMap "\240\159\152\128x", 4) = 2`

### <a name="val-utf16tobyte"></a>`utf16ToByte`

```sml
val utf16ToByte : offset_map * int -> int
```

`utf16ToByte (om, utf16Off)` converts 0-based UTF-16 offset `utf16Off` to a 0-based UTF-8 byte offset.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `utf16Off < 0` or `utf16Off > utf16Length om`.

**Example** `NlpSpan.utf16ToByte (NlpSpan.buildOffsetMap "\240\159\152\128x", 2) = 4`

### <a name="val-bytetolinecol"></a>`byteToLineCol`

```sml
val byteToLineCol : offset_map * int -> {line : int, col : int}
```

`byteToLineCol (om, byteOff)` returns 1-based `{line, col}` counting scalar columns on the line.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `byteOff < 0` or `byteOff > byteLength om`.

**Example** `NlpSpan.byteToLineCol (NlpSpan.buildOffsetMap "ab\nc", 3) = {line = 2, col = 1}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bytetolinecol.line"></a>`line` | `int` |  |
| <a name="fld-bytetolinecol.col"></a>`col` | `int` |  |

### <a name="val-bytetosourcepos"></a>`byteToSourcePos`

```sml
val byteToSourcePos : offset_map * int -> SourcePos.pos
```

`byteToSourcePos (om, byteOff)` builds a [`SourcePos.pos`](../../source/sig/SOURCE_POS.md#type-pos) for byte offset `byteOff`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `byteOff < 0` or `byteOff > byteLength om`.

**Example** `#line (NlpSpan.byteToSourcePos (NlpSpan.buildOffsetMap "ab\nc", 3)) = 2`

### <a name="val-bytetosourcespan"></a>`byteToSourceSpan`

```sml
val byteToSourceSpan : offset_map * string option * byte_span -> SourcePos.span
```

`byteToSourceSpan (om, source, sp)` converts `sp` and optional `source` name into a [`SourcePos.span`](../../source/sig/SOURCE_POS.md#type-span).

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `sp` endpoints are out of bounds for `om`.

**Example** `#source (NlpSpan.byteToSourceSpan (NlpSpan.buildOffsetMap "ab\nc", SOME "foo.txt", {startByte = 0, endByte = 2})) = SOME "foo.txt"`

### <a name="val-bytespantocharspan"></a>`byteSpanToCharSpan`

```sml
val byteSpanToCharSpan : offset_map * byte_span -> char_span
```

`byteSpanToCharSpan (om, sp)` converts a [`byte_span`](#type-byte_span) to the corresponding [`char_span`](#type-char_span).

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `sp` endpoints are out of bounds for `om`.

**Example** `NlpSpan.byteSpanToCharSpan (NlpSpan.buildOffsetMap "\240\159\152\128x", {startByte = 4, endByte = 5}) = {startChar = 1, endChar = 2}`

### <a name="val-charspantobytespan"></a>`charSpanToByteSpan`

```sml
val charSpanToByteSpan : offset_map * char_span -> byte_span
```

`charSpanToByteSpan (om, sp)` converts a [`char_span`](#type-char_span) to the corresponding [`byte_span`](#type-byte_span).

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `sp` endpoints are out of bounds for `om`.

**Example** `NlpSpan.charSpanToByteSpan (NlpSpan.buildOffsetMap "\240\159\152\128x", {startChar = 1, endChar = 2}) = {startByte = 4, endByte = 5}`

## See also

[`NLP_DOC`](../sig/NLP_DOC.md), [`NLP_ERROR`](../sig/NLP_ERROR.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_span\_sig.sml; do not edit.</sub>
