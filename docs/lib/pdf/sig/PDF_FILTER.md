# signature PDF_FILTER

[PDF 1.7 and PDF 2.0](../README.md) &rsaquo; Graphics &rsaquo; **PDF_FILTER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/pdf/pdf\_filter\_sig.sml](../../../../lib/pdf/pdf_filter_sig.sml) |

## Synopsis

```sml
signature PDF_FILTER
structure PdfFilter :> PDF_FILTER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdfFilter`](../str/PdfFilter.md) |  | [lib/pdf/pdf\_filter.sml](../../../../lib/pdf/pdf_filter.sml) |

PDF 1.7 and PDF 2.0 stream filter pipelines with bounded output and
chain-depth protection against decompression bombs.

Supports `FlateDecode` (`Fl`), `LZWDecode` ([`LZW`](../../compress/sig/LZW.md)), `ASCIIHexDecode` (`AHx`),
`ASCII85Decode` (`A85`), `RunLengthDecode` (`RL`), `CCITTFaxDecode` (`CCF`),
`DCTDecode` (`DCT`), identity `/Crypt`, and TIFF/PNG `/DecodeParms`
predictors (ISO 32000-2 section 7.4).

## Interface

<pre>
signature PDF_FILTER =
sig
  type <a href="#type-limits">limits</a> = {<a href="#fld-limits.maxoutputbytes">maxOutputBytes</a> : int, <a href="#fld-limits.maxchaindepth">maxChainDepth</a> : int}
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-decodestream">decodeStream</a> : limits -&gt; PdfCos.store * (string * PdfCos.obj) list * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-flateencode">flateEncode</a> : {<a href="#fld-flateencode.level">level</a> : Deflate.level, <a href="#fld-flateencode.predictor">predictor</a> : Predictor.params option}
                    -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-asciihexencode">asciiHexEncode</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-asciihexdecode">asciiHexDecode</a> : int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-ascii85encode">ascii85Encode</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-ascii85decode">ascii85Decode</a> : int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
end
</pre>

### <a name="type-limits"></a>`limits`

```sml
type limits = {maxOutputBytes : int, maxChainDepth : int}
```

Resource limits guarding [`decodeStream`](#val-decodestream) against decompression and filter-chain bombs.

`maxOutputBytes` caps the decoded byte length at every stage of the pipeline
and `maxChainDepth` caps the number of chained filters in `/Filter`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxoutputbytes"></a>`maxOutputBytes` | `int` |  |
| <a name="fld-limits.maxchaindepth"></a>`maxChainDepth` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default stream decoding limits: 64 MiB output (`67108864` bytes) and chain depth `8`.

**Example** `#maxOutputBytes defaultLimits = 67108864 andalso #maxChainDepth defaultLimits = 8`

### <a name="val-decodestream"></a>`decodeStream`

```sml
val decodeStream : limits -> PdfCos.store * (string * PdfCos.obj) list * Word8Vector.vector -> Word8Vector.vector
```

`decodeStream lim (st, dict, raw)` decodes `raw` using `/Filter` and `/DecodeParms` from `dict`.

Resolves indirect `/Filter` and `/DecodeParms` references through `st` and
applies each filter in pipeline order under `lim`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.LimitExceeded`](../sig/PDF_COS.md#con-limitexceeded) if output exceeds
`#maxOutputBytes lim` or filter count exceeds `#maxChainDepth lim`,
[`PdfCos.EncryptedDocument`](../sig/PDF_COS.md#con-encrypteddocument) on non-Identity `/Crypt`, or
[`PdfCos.InvalidStreamFilter`](../sig/PDF_COS.md#con-invalidstreamfilter) on unsupported filters or corrupt stream data.

### <a name="val-flateencode"></a>`flateEncode`

```sml
val flateEncode : {level : Deflate.level, predictor : Predictor.params option}
                  -> Word8Vector.vector -> Word8Vector.vector
```

`flateEncode {level, predictor} data` applies optional row prediction and ZLIB compresses `data`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.InvalidStreamFilter`](../sig/PDF_COS.md#con-invalidstreamfilter) if `predictor` parameters
are invalid or `data` is not aligned to the predictor row width.

**Example** `let val enc = flateEncode {level = Deflate.Default, predictor = NONE} (Byte.stringToBytes "PDF flate") in decodeStream defaultLimits (PdfCos.emptyStore, [("Filter", PdfCos.Name "FlateDecode")], enc) = Byte.stringToBytes "PDF flate" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flateencode.level"></a>`level` | `Deflate.level` |  |
| <a name="fld-flateencode.predictor"></a>`predictor` | `Predictor.params option` |  |

### <a name="val-asciihexencode"></a>`asciiHexEncode`

```sml
val asciiHexEncode : Word8Vector.vector -> Word8Vector.vector
```

`asciiHexEncode data` encodes `data` as uppercase ASCII hexadecimal terminated by `>`.

**Example** `asciiHexDecode NONE (asciiHexEncode (Byte.stringToBytes "Hi!")) = Byte.stringToBytes "Hi!"`

### <a name="val-asciihexdecode"></a>`asciiHexDecode`

```sml
val asciiHexDecode : int option -> Word8Vector.vector -> Word8Vector.vector
```

`asciiHexDecode maxOut data` decodes an `ASCIIHexDecode` stream up to `>` or EOF.

Ignores PDF whitespace and pads a trailing odd nibble with `0`. Pass
`SOME n` to cap decoded output at `n` bytes or `NONE` for no cap.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.LimitExceeded`](../sig/PDF_COS.md#con-limitexceeded) if `maxOut` is exceeded
or negative, or [`PdfCos.InvalidStreamFilter`](../sig/PDF_COS.md#con-invalidstreamfilter) on invalid bytes.

### <a name="val-ascii85encode"></a>`ascii85Encode`

```sml
val ascii85Encode : Word8Vector.vector -> Word8Vector.vector
```

`ascii85Encode data` encodes `data` in Adobe ASCII85 format terminated by `~>`.

Compresses aligned 4-byte zero blocks as `z` and pads trailing partial blocks
without emitting `z`.

**Example** `ascii85Decode NONE (ascii85Encode (Byte.stringToBytes "Hello, PDF!")) = Byte.stringToBytes "Hello, PDF!"`

### <a name="val-ascii85decode"></a>`ascii85Decode`

```sml
val ascii85Decode : int option -> Word8Vector.vector -> Word8Vector.vector
```

`ascii85Decode maxOut data` decodes an `ASCII85Decode` stream up to `~>` or EOF.

Ignores PDF whitespace, expands `z` at tuple boundaries to four zero bytes,
and pads a final 2-to-4-character group with `u`. Pass `SOME n` to cap
decoded output at `n` bytes or `NONE` for no cap.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.LimitExceeded`](../sig/PDF_COS.md#con-limitexceeded) if `maxOut` is exceeded
or negative, or [`PdfCos.InvalidStreamFilter`](../sig/PDF_COS.md#con-invalidstreamfilter) on malformed tuples or overflow.

---

<sub>Generated by runedoc from lib/pdf/pdf\_filter\_sig.sml; do not edit.</sub>
