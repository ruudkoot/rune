# signature ENCODING

[Text encodings](../README.md) &rsaquo; Text and terminals &rsaquo; **ENCODING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/encoding/encoding\_sig.sml](../../../../lib/encoding/encoding_sig.sml) |

## Synopsis

```sml
signature ENCODING
structure Encoding :> ENCODING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Encoding`](../str/Encoding.md) |  | [lib/encoding/encoding.sml](../../../../lib/encoding/encoding.sml) |

Character encodings: streaming and whole-buffer byte codecs over `lib/unicode`,
BOM detection, IANA charset lookup, and WHATWG Encoding Standard support.

Decoders are immutable values: [`decodeChunk`](#val-decodechunk) reads a slice of bytes and
returns the UTF-8 decoded so far together with the updated decoder holding
any incomplete trailing bytes or pending UTF-16 high surrogate. In [`Strict`](#con-strict)
mode (the default), all malformed byte sequences, overlong UTF-8 forms, lone
surrogates, code points above 0x10FFFF, unmapped bytes, and truncated trailing
sequences raise [`EncodingError`](#exn-encodingerror). In [`Replace`](#con-replace) mode ([`decoderWith`](#val-decoderwith),
[`decodeBytesWith`](#val-decodebyteswith)), each ill-formed maximal subpart or unpaired code unit is
replaced with U+FFFD.

## Interface

<pre>
signature ENCODING =
sig
  datatype <a href="#type-scheme">scheme</a> =
      <a href="#con-utf8">Utf8</a>
    | <a href="#con-utf16">Utf16</a>
    | <a href="#con-utf16be">Utf16BE</a>
    | <a href="#con-utf16le">Utf16LE</a>
    | <a href="#con-utf32">Utf32</a>
    | <a href="#con-utf32be">Utf32BE</a>
    | <a href="#con-utf32le">Utf32LE</a>
    | <a href="#con-ascii">Ascii</a>
    | <a href="#con-iso8859_1">Iso8859_1</a>
    | <a href="#con-iso8859_15">Iso8859_15</a>
    | <a href="#con-windows1252">Windows1252</a>
    | <a href="#con-macroman">MacRoman</a>
    | <a href="#con-cp437">Cp437</a>
    | <a href="#con-shiftjis">ShiftJis</a>
    | <a href="#con-ibm866">Ibm866</a>
    | <a href="#con-iso8859_2">Iso8859_2</a>
    | <a href="#con-iso8859_3">Iso8859_3</a>
    | <a href="#con-iso8859_4">Iso8859_4</a>
    | <a href="#con-iso8859_5">Iso8859_5</a>
    | <a href="#con-iso8859_6">Iso8859_6</a>
    | <a href="#con-iso8859_7">Iso8859_7</a>
    | <a href="#con-iso8859_8">Iso8859_8</a>
    | <a href="#con-iso8859_8i">Iso8859_8I</a>
    | <a href="#con-iso8859_10">Iso8859_10</a>
    | <a href="#con-iso8859_13">Iso8859_13</a>
    | <a href="#con-iso8859_14">Iso8859_14</a>
    | <a href="#con-iso8859_16">Iso8859_16</a>
    | <a href="#con-koi8r">Koi8R</a>
    | <a href="#con-koi8u">Koi8U</a>
    | <a href="#con-macintosh">Macintosh</a>
    | <a href="#con-windows874">Windows874</a>
    | <a href="#con-windows1250">Windows1250</a>
    | <a href="#con-windows1251">Windows1251</a>
    | <a href="#con-windows1253">Windows1253</a>
    | <a href="#con-windows1254">Windows1254</a>
    | <a href="#con-windows1255">Windows1255</a>
    | <a href="#con-windows1256">Windows1256</a>
    | <a href="#con-windows1257">Windows1257</a>
    | <a href="#con-windows1258">Windows1258</a>
    | <a href="#con-xmaccyrillic">XMacCyrillic</a>
    | <a href="#con-gbk">Gbk</a>
    | <a href="#con-gb18030">Gb18030</a>
    | <a href="#con-big5">Big5</a>
    | <a href="#con-eucjp">EucJp</a>
    | <a href="#con-iso2022jp">Iso2022Jp</a>
    | <a href="#con-euckr">EucKr</a>
    | <a href="#con-replacement">Replacement</a>
    | <a href="#con-xuserdefined">XUserDefined</a>
  datatype <a href="#type-error_mode">error_mode</a> = <a href="#con-strict">Strict</a> | <a href="#con-replace">Replace</a>
  datatype <a href="#type-encode_error_mode">encode_error_mode</a> = <a href="#con-encodefatal">EncodeFatal</a> | <a href="#con-encodehtmlnumeric">EncodeHtmlNumeric</a>
  datatype <a href="#type-bom">bom</a> =
      <a href="#con-bomutf8">BomUtf8</a>
    | <a href="#con-bomutf16be">BomUtf16BE</a>
    | <a href="#con-bomutf16le">BomUtf16LE</a>
    | <a href="#con-bomutf32be">BomUtf32BE</a>
    | <a href="#con-bomutf32le">BomUtf32LE</a>
  exception <a href="#exn-encodingerror">EncodingError</a> of {
    <a href="#fld-encodingerror.offset">offset</a> : int,
    <a href="#fld-encodingerror.scheme">scheme</a> : scheme,
    <a href="#fld-encodingerror.message">message</a> : string
  }
  val <a href="#val-fromname">fromName</a> : string -&gt; scheme option
  val <a href="#val-fromwhatwglabel">fromWhatwgLabel</a> : string -&gt; scheme option
  val <a href="#val-name">name</a> : scheme -&gt; string
  val <a href="#val-isasciicompatible">isAsciiCompatible</a> : scheme -&gt; bool
  val <a href="#val-sniffbom">sniffBom</a> : Word8VectorSlice.slice -&gt; (bom * int) option
  val <a href="#val-bombytes">bomBytes</a> : bom -&gt; Word8Vector.vector
  type <a href="#type-decoder">decoder</a>
  val <a href="#val-decoder">decoder</a> : scheme -&gt; decoder
  val <a href="#val-decoderwith">decoderWith</a> : scheme * error_mode -&gt; decoder
  val <a href="#val-decodechunk">decodeChunk</a> : decoder * Word8VectorSlice.slice -&gt; string * decoder
  val <a href="#val-finishdecode">finishDecode</a> : decoder -&gt; string
  val <a href="#val-decodebytes">decodeBytes</a> : scheme * Word8Vector.vector -&gt; string
  val <a href="#val-decodebyteswith">decodeBytesWith</a> : scheme * error_mode * Word8Vector.vector -&gt; string
  val <a href="#val-decodewithbom">decodeWithBom</a> : scheme * Word8Vector.vector -&gt; scheme * string
  val <a href="#val-encodestring">encodeString</a> : scheme * string -&gt; Word8Vector.vector
  val <a href="#val-encodestringwith">encodeStringWith</a> : scheme * encode_error_mode * string -&gt; Word8Vector.vector
end
</pre>

### <a name="type-scheme"></a>`scheme`

```sml
datatype scheme =
    Utf8
  | Utf16
  | Utf16BE
  | Utf16LE
  | Utf32
  | Utf32BE
  | Utf32LE
  | Ascii
  | Iso8859_1
  | Iso8859_15
  | Windows1252
  | MacRoman
  | Cp437
  | ShiftJis
  | Ibm866
  | Iso8859_2
  | Iso8859_3
  | Iso8859_4
  | Iso8859_5
  | Iso8859_6
  | Iso8859_7
  | Iso8859_8
  | Iso8859_8I
  | Iso8859_10
  | Iso8859_13
  | Iso8859_14
  | Iso8859_16
  | Koi8R
  | Koi8U
  | Macintosh
  | Windows874
  | Windows1250
  | Windows1251
  | Windows1253
  | Windows1254
  | Windows1255
  | Windows1256
  | Windows1257
  | Windows1258
  | XMacCyrillic
  | Gbk
  | Gb18030
  | Big5
  | EucJp
  | Iso2022Jp
  | EucKr
  | Replacement
  | XUserDefined
```

A character encoding scheme.

[`Utf16`](#con-utf16) and [`Utf32`](#con-utf32) strip a leading BOM if present and default to
big-endian otherwise (RFC 2781); the explicit `BE` and `LE` variants
never strip a BOM.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-utf8"></a>`Utf8` |  |  |
| <a name="con-utf16"></a>`Utf16` |  |  |
| <a name="con-utf16be"></a>`Utf16BE` |  |  |
| <a name="con-utf16le"></a>`Utf16LE` |  |  |
| <a name="con-utf32"></a>`Utf32` |  |  |
| <a name="con-utf32be"></a>`Utf32BE` |  |  |
| <a name="con-utf32le"></a>`Utf32LE` |  |  |
| <a name="con-ascii"></a>`Ascii` |  |  |
| <a name="con-iso8859_1"></a>`Iso8859_1` |  |  |
| <a name="con-iso8859_15"></a>`Iso8859_15` |  |  |
| <a name="con-windows1252"></a>`Windows1252` |  |  |
| <a name="con-macroman"></a>`MacRoman` |  |  |
| <a name="con-cp437"></a>`Cp437` |  |  |
| <a name="con-shiftjis"></a>`ShiftJis` |  |  |
| <a name="con-ibm866"></a>`Ibm866` |  |  |
| <a name="con-iso8859_2"></a>`Iso8859_2` |  |  |
| <a name="con-iso8859_3"></a>`Iso8859_3` |  |  |
| <a name="con-iso8859_4"></a>`Iso8859_4` |  |  |
| <a name="con-iso8859_5"></a>`Iso8859_5` |  |  |
| <a name="con-iso8859_6"></a>`Iso8859_6` |  |  |
| <a name="con-iso8859_7"></a>`Iso8859_7` |  |  |
| <a name="con-iso8859_8"></a>`Iso8859_8` |  |  |
| <a name="con-iso8859_8i"></a>`Iso8859_8I` |  |  |
| <a name="con-iso8859_10"></a>`Iso8859_10` |  |  |
| <a name="con-iso8859_13"></a>`Iso8859_13` |  |  |
| <a name="con-iso8859_14"></a>`Iso8859_14` |  |  |
| <a name="con-iso8859_16"></a>`Iso8859_16` |  |  |
| <a name="con-koi8r"></a>`Koi8R` |  |  |
| <a name="con-koi8u"></a>`Koi8U` |  |  |
| <a name="con-macintosh"></a>`Macintosh` |  |  |
| <a name="con-windows874"></a>`Windows874` |  |  |
| <a name="con-windows1250"></a>`Windows1250` |  |  |
| <a name="con-windows1251"></a>`Windows1251` |  |  |
| <a name="con-windows1253"></a>`Windows1253` |  |  |
| <a name="con-windows1254"></a>`Windows1254` |  |  |
| <a name="con-windows1255"></a>`Windows1255` |  |  |
| <a name="con-windows1256"></a>`Windows1256` |  |  |
| <a name="con-windows1257"></a>`Windows1257` |  |  |
| <a name="con-windows1258"></a>`Windows1258` |  |  |
| <a name="con-xmaccyrillic"></a>`XMacCyrillic` |  |  |
| <a name="con-gbk"></a>`Gbk` |  |  |
| <a name="con-gb18030"></a>`Gb18030` |  |  |
| <a name="con-big5"></a>`Big5` |  |  |
| <a name="con-eucjp"></a>`EucJp` |  |  |
| <a name="con-iso2022jp"></a>`Iso2022Jp` |  |  |
| <a name="con-euckr"></a>`EucKr` |  |  |
| <a name="con-replacement"></a>`Replacement` |  |  |
| <a name="con-xuserdefined"></a>`XUserDefined` |  |  |

### <a name="type-error_mode"></a>`error_mode`

```sml
datatype error_mode = Strict | Replace
```

Error handling policy for byte decoding.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  |  |
| <a name="con-replace"></a>`Replace` |  |  |

### <a name="type-encode_error_mode"></a>`encode_error_mode`

```sml
datatype encode_error_mode = EncodeFatal | EncodeHtmlNumeric
```

Error handling policy for unrepresentable scalar values during encoding.

[`EncodeFatal`](#con-encodefatal) raises [`EncodingError`](#exn-encodingerror); [`EncodeHtmlNumeric`](#con-encodehtmlnumeric) emits decimal
HTML numeric character references `&#D;`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-encodefatal"></a>`EncodeFatal` |  |  |
| <a name="con-encodehtmlnumeric"></a>`EncodeHtmlNumeric` |  |  |

### <a name="type-bom"></a>`bom`

```sml
datatype bom =
    BomUtf8
  | BomUtf16BE
  | BomUtf16LE
  | BomUtf32BE
  | BomUtf32LE
```

A detected Unicode Byte Order Mark.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bomutf8"></a>`BomUtf8` |  |  |
| <a name="con-bomutf16be"></a>`BomUtf16BE` |  |  |
| <a name="con-bomutf16le"></a>`BomUtf16LE` |  |  |
| <a name="con-bomutf32be"></a>`BomUtf32BE` |  |  |
| <a name="con-bomutf32le"></a>`BomUtf32LE` |  |  |

### <a name="exn-encodingerror"></a>`EncodingError`

```sml
exception EncodingError of {
  offset : int,
  scheme : scheme,
  message : string
}
```

Raised on ill-formed input bytes or unrepresentable code points.
`offset` is the byte offset from the start of the stream or string.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodingerror.offset"></a>`offset` | `int` |  |
| <a name="fld-encodingerror.scheme"></a>`scheme` | `scheme` |  |
| <a name="fld-encodingerror.message"></a>`message` | `string` |  |

### <a name="val-fromname"></a>`fromName`

```sml
val fromName : string -> scheme option
```

`fromName s` is the encoding scheme named by IANA charset name `s`
(ASCII case-insensitive), or `NONE` if unrecognised.

**Example** `fromName "utf-8" = SOME Utf8 andalso fromName "latin1" = SOME Iso8859_1 andalso fromName "unknown" = NONE`

### <a name="val-fromwhatwglabel"></a>`fromWhatwgLabel`

```sml
val fromWhatwgLabel : string -> scheme option
```

`fromWhatwgLabel label` resolves a WHATWG Encoding Standard label
with ASCII whitespace trimming and case-folding, or `NONE` if unrecognised.

**Example** `fromWhatwgLabel "  latin1 \n" = SOME Windows1252 andalso fromWhatwgLabel "gb2312" = SOME Gbk`

### <a name="val-name"></a>`name`

```sml
val name : scheme -> string
```

`name s` is the canonical charset name of `s`.

**Example** `name Utf8 = "UTF-8" andalso name Iso8859_1 = "ISO-8859-1"`

### <a name="val-isasciicompatible"></a>`isAsciiCompatible`

```sml
val isAsciiCompatible : scheme -> bool
```

`isAsciiCompatible s` is true when ASCII bytes 0x00..0x7F map directly to
U+0000..U+007F under `s`.

**Example** `isAsciiCompatible Utf8 andalso isAsciiCompatible Windows1252 andalso not (isAsciiCompatible Utf16BE)`

### <a name="val-sniffbom"></a>`sniffBom`

```sml
val sniffBom : Word8VectorSlice.slice -> (bom * int) option
```

`sniffBom slice` is `SOME (b, n)` if `slice` begins with the `n`\-byte
Unicode Byte Order Mark `b`, or `NONE` otherwise.

Four-byte UTF-32 BOMs are checked before two-byte UTF-16 BOMs.

**Example** `sniffBom (Word8VectorSlice.full (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx41])) = SOME (BomUtf8, 3)`

**Example** `sniffBom (Word8VectorSlice.full (Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wx00])) = SOME (BomUtf32LE, 4)`

### <a name="val-bombytes"></a>`bomBytes`

```sml
val bomBytes : bom -> Word8Vector.vector
```

`bomBytes b` is the canonical byte sequence for Byte Order Mark `b`.

**Example** `bomBytes BomUtf8 = Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF]`

### <a name="type-decoder"></a>`decoder`

```sml
type decoder
```

Immutable streaming decoder state.

### <a name="val-decoder"></a>`decoder`

```sml
val decoder : scheme -> decoder
```

`decoder s` is a fresh strict streaming decoder for `s` at byte offset 0.

### <a name="val-decoderwith"></a>`decoderWith`

```sml
val decoderWith : scheme * error_mode -> decoder
```

`decoderWith (s, mode)` creates a streaming decoder under `s` and error policy `mode`.

### <a name="val-decodechunk"></a>`decodeChunk`

```sml
val decodeChunk : decoder * Word8VectorSlice.slice -> string * decoder
```

`decodeChunk (d, slice)` decodes complete characters from `d` and `slice`,
returning UTF-8 text and the updated decoder.

Any incomplete trailing bytes or pending UTF-16 high surrogate remain in
the returned decoder.

**Raises** [`EncodingError`](#exn-encodingerror) if `slice` contains an ill-formed sequence under [`Strict`](#con-strict) mode.

### <a name="val-finishdecode"></a>`finishDecode`

```sml
val finishDecode : decoder -> string
```

`finishDecode d` completes decoding at end-of-stream and returns any
remaining buffered text.

**Raises** [`EncodingError`](#exn-encodingerror) if `d` ends mid-character or with an unpaired
UTF-16 high surrogate under [`Strict`](#con-strict) mode.

### <a name="val-decodebytes"></a>`decodeBytes`

```sml
val decodeBytes : scheme * Word8Vector.vector -> string
```

`decodeBytes (s, bytes)` decodes all of `bytes` under `s` into a UTF-8
string.

**Raises** [`EncodingError`](#exn-encodingerror) if `bytes` is not well-formed under `s`.

**Example** `decodeBytes (Iso8859_1, Word8Vector.fromList [0wx63, 0wx61, 0wx66, 0wxE9]) = "caf\195\169"`

### <a name="val-decodebyteswith"></a>`decodeBytesWith`

```sml
val decodeBytesWith : scheme * error_mode * Word8Vector.vector -> string
```

`decodeBytesWith (s, mode, bytes)` decodes `bytes` under `s` and `mode` (emitting U+FFFD on invalid bytes when `mode = Replace`).

**Raises** [`EncodingError`](#exn-encodingerror) if `mode = Strict` and `bytes` is not well-formed under `s`.

**Example** `decodeBytesWith (Utf16BE, Replace, Word8Vector.fromList [0wxDC, 0wx00, 0wx00, 0wx41]) = "\239\191\189A"`

### <a name="val-decodewithbom"></a>`decodeWithBom`

```sml
val decodeWithBom : scheme * Word8Vector.vector -> scheme * string
```

`decodeWithBom (fallback, bytes)` strips a leading BOM if present and
decodes `bytes` strictly under the detected scheme, falling back to `fallback`.

**Raises** [`EncodingError`](#exn-encodingerror) if the payload contains an ill-formed byte sequence.

**Example** `decodeWithBom (ShiftJis, Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx48, 0wx69]) = (Utf8, "Hi")`

### <a name="val-encodestring"></a>`encodeString`

```sml
val encodeString : scheme * string -> Word8Vector.vector
```

`encodeString (s, text)` encodes the strict UTF-8 string `text` as bytes
under `s`.

[`Utf16`](#con-utf16) emits a big-endian BOM (`FE FF`) and [`Utf32`](#con-utf32) emits a big-endian
BOM (`00 00 FE FF`).

**Raises** [`EncodingError`](#exn-encodingerror) if `text` is ill-formed UTF-8 or contains a
scalar value that `s` cannot represent.

**Example** `decodeBytes (Utf16, encodeString (Utf16, "caf\195\169")) = "caf\195\169"`

### <a name="val-encodestringwith"></a>`encodeStringWith`

```sml
val encodeStringWith : scheme * encode_error_mode * string -> Word8Vector.vector
```

`encodeStringWith (s, mode, text)` encodes the strict UTF-8 string `text`
under `s` using `mode` for unrepresentable scalar values.

**Raises** [`EncodingError`](#exn-encodingerror) if `text` is ill-formed UTF-8, or when
`mode = EncodeFatal` and a scalar value cannot be represented.

**Example** `encodeStringWith (Ascii, EncodeHtmlNumeric, "A\240\159\152\128") = Byte.stringToBytes "A&#128512;"`

---

<sub>Generated by runedoc from lib/encoding/encoding\_sig.sml; do not edit.</sub>
