# signature CCITT

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **CCITT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/compress/ccitt\_sig.sml](../../../../lib/compress/ccitt_sig.sml) |

## Synopsis

```sml
signature CCITT
structure Ccitt :> CCITT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ccitt`](../str/Ccitt.md) | ITU-T T.4 (Group 3 1D/2D), Modified Huffman 1D (CCITTRLE), and ITU-T T.6 (Group 4 MMR) bilevel facsimile codec. | [lib/compress/ccitt.sml](../../../../lib/compress/ccitt.sml) |

ITU-T T.4 (Group 3) and ITU-T T.6 (Group 4) bilevel facsimile codec.

Supports Modified Huffman 1D (TIFF Tag 2, CCITTRLE), Group 3 1D and 2D
(TIFF Tag 3; PDF K \>= 0), and Group 4 MMR (TIFF Tag 4; PDF K \< 0), with
configurable bit polarity (`blackIs1`), `FillOrder = 2` bit reversal
(`lsbFirst`), and bounded output against decompression bombs.

## Interface

<pre>
signature CCITT =
sig
  datatype <a href="#type-mode">mode</a> =
      <a href="#con-modifiedhuffman1d">ModifiedHuffman1D</a>
    | <a href="#con-group3_1d">Group3_1D</a>
    | <a href="#con-group3_2d">Group3_2D</a> of int
    | <a href="#con-group4">Group4</a>
  type <a href="#type-params">params</a> = {
    <a href="#fld-params.mode">mode</a> : mode,
    <a href="#fld-params.columns">columns</a> : int,
    <a href="#fld-params.rows">rows</a> : int option,
    <a href="#fld-params.blackis1">blackIs1</a> : bool,
    <a href="#fld-params.endofline">endOfLine</a> : bool,
    <a href="#fld-params.encodedbytealign">encodedByteAlign</a> : bool,
    <a href="#fld-params.endofblock">endOfBlock</a> : bool,
    <a href="#fld-params.lsbfirst">lsbFirst</a> : bool,
    <a href="#fld-params.maxoutput">maxOutput</a> : int option
  }
  val <a href="#val-defaultgroup4">defaultGroup4</a> : {<a href="#fld-defaultgroup4.columns">columns</a> : int, <a href="#fld-defaultgroup4.rows">rows</a> : int option} -&gt; params
  val <a href="#val-defaultgroup3">defaultGroup3</a> : {<a href="#fld-defaultgroup3.columns">columns</a> : int, <a href="#fld-defaultgroup3.rows">rows</a> : int option} -&gt; params
  val <a href="#val-decode">decode</a> : params -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : IntInf.int option -&gt; params -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encode">encode</a> : params -&gt; Word8Vector.vector -&gt; Word8Vector.vector
end
</pre>

### <a name="type-mode"></a>`mode`

```sml
datatype mode =
    ModifiedHuffman1D
  | Group3_1D
  | Group3_2D of int
  | Group4
```

CCITT bilevel facsimile compression mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-modifiedhuffman1d"></a>`ModifiedHuffman1D` |  | TIFF Tag 2 (CCITTRLE): byte-aligned 1D runs with no EOL codes. |
| <a name="con-group3_1d"></a>`Group3_1D` |  | ITU-T T.4 1D (TIFF Tag 3; PDF K = 0). |
| <a name="con-group3_2d"></a>`Group3_2D` | `int` | ITU-T T.4 mixed 1D/2D (TIFF Tag 3; PDF K \> 0) with K-factor parameter. |
| <a name="con-group4"></a>`Group4` |  | ITU-T T.6 2D MMR (TIFF Tag 4; PDF K \< 0). |

### <a name="type-params"></a>`params`

```sml
type params = {
  mode : mode,
  columns : int,
  rows : int option,
  blackIs1 : bool,
  endOfLine : bool,
  encodedByteAlign : bool,
  endOfBlock : bool,
  lsbFirst : bool,
  maxOutput : int option
}
```

Codec parameters for CCITT bilevel bitmaps and streams.

Uncompressed scanlines are packed 1-bit MSB-first rows of
`(columns + 7) div 8` bytes, with trailing unused bits in the final byte
of each row zeroed on decode. `blackIs1 = true` maps bit 1 to black and
bit 0 to white (TIFF WhiteIsZero); `blackIs1 = false` maps bit 0 to black
and bit 1 to white (PDF default `/BlackIs1 false` and TIFF BlackIsZero).
When `rows = NONE`, [`decode`](#val-decode) runs until EOFB, RTC, or clean end of stream
within `maxOutput`. `endOfLine` emits and expects EOL codes in Group 3;
`encodedByteAlign` aligns encoded scanlines to byte boundaries;
`endOfBlock` appends and accepts trailing RTC or EOFB markers; `lsbFirst`
reverses bits within each compressed byte (TIFF `FillOrder = 2`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-params.mode"></a>`mode` | `mode` |  |
| <a name="fld-params.columns"></a>`columns` | `int` |  |
| <a name="fld-params.rows"></a>`rows` | `int option` |  |
| <a name="fld-params.blackis1"></a>`blackIs1` | `bool` |  |
| <a name="fld-params.endofline"></a>`endOfLine` | `bool` |  |
| <a name="fld-params.encodedbytealign"></a>`encodedByteAlign` | `bool` |  |
| <a name="fld-params.endofblock"></a>`endOfBlock` | `bool` |  |
| <a name="fld-params.lsbfirst"></a>`lsbFirst` | `bool` |  |
| <a name="fld-params.maxoutput"></a>`maxOutput` | `int option` |  |

### <a name="val-defaultgroup4"></a>`defaultGroup4`

```sml
val defaultGroup4 : {columns : int, rows : int option} -> params
```

`defaultGroup4 {columns, rows}` builds default Group 4 parameters with `blackIs1 = false`.

Sets `mode = Group4`, `endOfLine = false`, `encodedByteAlign = false`,
`endOfBlock = true`, `lsbFirst = false`, and `maxOutput = SOME Deflate.defaultMaxOutput`.

**Example** `#mode (defaultGroup4 {columns = 16, rows = SOME 2}) = Group4 andalso not (#blackIs1 (defaultGroup4 {columns = 16, rows = SOME 2}))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultgroup4.columns"></a>`columns` | `int` |  |
| <a name="fld-defaultgroup4.rows"></a>`rows` | `int option` |  |

### <a name="val-defaultgroup3"></a>`defaultGroup3`

```sml
val defaultGroup3 : {columns : int, rows : int option} -> params
```

`defaultGroup3 {columns, rows}` builds default Group 3 1D parameters with `blackIs1 = false`.

Sets `mode = Group3_1D`, `endOfLine = true`, `encodedByteAlign = false`,
`endOfBlock = true`, `lsbFirst = false`, and `maxOutput = SOME Deflate.defaultMaxOutput`.

**Example** `#mode (defaultGroup3 {columns = 16, rows = SOME 2}) = Group3_1D andalso #endOfLine (defaultGroup3 {columns = 16, rows = SOME 2})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultgroup3.columns"></a>`columns` | `int` |  |
| <a name="fld-defaultgroup3.rows"></a>`rows` | `int option` |  |

### <a name="val-decode"></a>`decode`

```sml
val decode : params -> Word8Vector.vector -> Word8Vector.vector
```

`decode p data` decompresses a CCITT stream `data` into packed 1-bit scanlines.

Each decoded scanline occupies `(columns + 7) div 8` bytes with MSB as the
leftmost pixel and any unused trailing bits zeroed.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid parameters (`"CCITT-PARAM"`),
negative `maxOutput` (`"INVALID-LIMIT"`), exceeded `maxOutput`
(`"OUTPUT-LIMIT"`), truncated streams (`"TRUNCATED"`), or invalid codes.

**Example** `let val p = defaultGroup4 {columns = 16, rows = SOME 2} val img = Word8Vector.fromList [0wxFF, 0wx00, 0wxAA, 0wx55] in decode p (encode p img) = img end`

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : IntInf.int option -> params -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith maxOut p data` decompresses a CCITT stream bounded by `IntInf.int option` `maxOut`.

### <a name="val-encode"></a>`encode`

```sml
val encode : params -> Word8Vector.vector -> Word8Vector.vector
```

`encode p data` compresses packed 1-bit scanlines `data` according to `p`.

The input byte length must be a multiple of `(columns + 7) div 8` and match
`rows` when `SOME r` is given.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid parameters or mismatched input
length (`"CCITT-PARAM"`).

---

<sub>Generated by runedoc from lib/compress/ccitt\_sig.sml; do not edit.</sub>
