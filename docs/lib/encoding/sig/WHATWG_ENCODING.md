# signature WHATWG_ENCODING

[Character encodings](../README.md) &rsaquo; Text and terminals &rsaquo; **WHATWG_ENCODING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/encoding/whatwg\_encoding\_sig.sml](../../../../lib/encoding/whatwg_encoding_sig.sml) |

## Synopsis

```sml
signature WHATWG_ENCODING
structure WhatwgEncoding :> WHATWG_ENCODING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`WhatwgEncoding`](../str/WhatwgEncoding.md) |  | [lib/encoding/whatwg\_encoding.sml](../../../../lib/encoding/whatwg_encoding.sml) |

WHATWG Encoding Standard (<https://encoding.spec.whatwg.org/>): all 40
standard encodings, canonical label resolution (\~215 aliases), BOM sniffing,
and streaming decoders/encoders with ASCII-prepend error recovery.

## Interface

<pre>
signature WHATWG_ENCODING =
sig
  datatype <a href="#type-encoding">encoding</a> =
      <a href="#con-utf8">Utf8</a>
    | <a href="#con-ibm866">Ibm866</a>
    | <a href="#con-iso8859_2">Iso8859_2</a> | <a href="#con-iso8859_3">Iso8859_3</a> | <a href="#con-iso8859_4">Iso8859_4</a> | <a href="#con-iso8859_5">Iso8859_5</a> | <a href="#con-iso8859_6">Iso8859_6</a>
    | <a href="#con-iso8859_7">Iso8859_7</a> | <a href="#con-iso8859_8">Iso8859_8</a> | <a href="#con-iso8859_8i">Iso8859_8I</a> | <a href="#con-iso8859_10">Iso8859_10</a> | <a href="#con-iso8859_13">Iso8859_13</a>
    | <a href="#con-iso8859_14">Iso8859_14</a> | <a href="#con-iso8859_15">Iso8859_15</a> | <a href="#con-iso8859_16">Iso8859_16</a>
    | <a href="#con-koi8r">Koi8R</a> | <a href="#con-koi8u">Koi8U</a> | <a href="#con-macintosh">Macintosh</a>
    | <a href="#con-windows874">Windows874</a>
    | <a href="#con-windows1250">Windows1250</a> | <a href="#con-windows1251">Windows1251</a> | <a href="#con-windows1252">Windows1252</a> | <a href="#con-windows1253">Windows1253</a> | <a href="#con-windows1254">Windows1254</a>
    | <a href="#con-windows1255">Windows1255</a> | <a href="#con-windows1256">Windows1256</a> | <a href="#con-windows1257">Windows1257</a> | <a href="#con-windows1258">Windows1258</a>
    | <a href="#con-xmaccyrillic">XMacCyrillic</a>
    | <a href="#con-gbk">Gbk</a> | <a href="#con-gb18030">Gb18030</a> | <a href="#con-big5">Big5</a>
    | <a href="#con-eucjp">EucJp</a> | <a href="#con-iso2022jp">Iso2022Jp</a> | <a href="#con-shiftjis">ShiftJis</a>
    | <a href="#con-euckr">EucKr</a>
    | <a href="#con-replacement">Replacement</a> | <a href="#con-utf16be">Utf16BE</a> | <a href="#con-utf16le">Utf16LE</a> | <a href="#con-xuserdefined">XUserDefined</a>
  datatype <a href="#type-error_mode">error_mode</a> = <a href="#con-replace">Replace</a> | <a href="#con-fatal">Fatal</a>
  datatype <a href="#type-encode_error_mode">encode_error_mode</a> = <a href="#con-encodefatal">EncodeFatal</a> | <a href="#con-encodehtmlnumeric">EncodeHtmlNumeric</a>
  exception <a href="#exn-whatwgencodingerror">WhatwgEncodingError</a> of {
    <a href="#fld-whatwgencodingerror.offset">offset</a> : int,
    <a href="#fld-whatwgencodingerror.encoding">encoding</a> : encoding,
    <a href="#fld-whatwgencodingerror.message">message</a> : string
  }
  val <a href="#val-fromlabel">fromLabel</a> : string -&gt; encoding option
  val <a href="#val-name">name</a> : encoding -&gt; string
  val <a href="#val-isasciicompatible">isAsciiCompatible</a> : encoding -&gt; bool
  val <a href="#val-sniffbom">sniffBom</a> : Word8VectorSlice.slice -&gt; (encoding * int) option
  type <a href="#type-decoder">decoder</a>
  val <a href="#val-decoder">decoder</a> : encoding -&gt; decoder
  val <a href="#val-decoderwith">decoderWith</a> : encoding * error_mode -&gt; decoder
  val <a href="#val-decodechunk">decodeChunk</a> : decoder * Word8VectorSlice.slice -&gt; string * decoder
  val <a href="#val-finishdecode">finishDecode</a> : decoder -&gt; string
  val <a href="#val-decodebytes">decodeBytes</a> : encoding * Word8Vector.vector -&gt; string
  val <a href="#val-decodebyteswith">decodeBytesWith</a> : encoding * error_mode * Word8Vector.vector -&gt; string
  val <a href="#val-decodewithbom">decodeWithBom</a> : encoding * Word8Vector.vector -&gt; encoding * string
  val <a href="#val-encodestring">encodeString</a> : encoding * encode_error_mode * string -&gt; Word8Vector.vector
end
</pre>

### <a name="type-encoding"></a>`encoding`

```sml
datatype encoding =
    Utf8
  | Ibm866
  | Iso8859_2 | Iso8859_3 | Iso8859_4 | Iso8859_5 | Iso8859_6
  | Iso8859_7 | Iso8859_8 | Iso8859_8I | Iso8859_10 | Iso8859_13
  | Iso8859_14 | Iso8859_15 | Iso8859_16
  | Koi8R | Koi8U | Macintosh
  | Windows874
  | Windows1250 | Windows1251 | Windows1252 | Windows1253 | Windows1254
  | Windows1255 | Windows1256 | Windows1257 | Windows1258
  | XMacCyrillic
  | Gbk | Gb18030 | Big5
  | EucJp | Iso2022Jp | ShiftJis
  | EucKr
  | Replacement | Utf16BE | Utf16LE | XUserDefined
```

All 40 canonical encodings defined by the WHATWG Encoding Standard.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-utf8"></a>`Utf8` |  |  |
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
| <a name="con-iso8859_15"></a>`Iso8859_15` |  |  |
| <a name="con-iso8859_16"></a>`Iso8859_16` |  |  |
| <a name="con-koi8r"></a>`Koi8R` |  |  |
| <a name="con-koi8u"></a>`Koi8U` |  |  |
| <a name="con-macintosh"></a>`Macintosh` |  |  |
| <a name="con-windows874"></a>`Windows874` |  |  |
| <a name="con-windows1250"></a>`Windows1250` |  |  |
| <a name="con-windows1251"></a>`Windows1251` |  |  |
| <a name="con-windows1252"></a>`Windows1252` |  |  |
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
| <a name="con-shiftjis"></a>`ShiftJis` |  |  |
| <a name="con-euckr"></a>`EucKr` |  |  |
| <a name="con-replacement"></a>`Replacement` |  |  |
| <a name="con-utf16be"></a>`Utf16BE` |  |  |
| <a name="con-utf16le"></a>`Utf16LE` |  |  |
| <a name="con-xuserdefined"></a>`XUserDefined` |  |  |

### <a name="type-error_mode"></a>`error_mode`

```sml
datatype error_mode = Replace | Fatal
```

Error handling mode for byte decoding: [`Replace`](#con-replace) emits U+FFFD, [`Fatal`](#con-fatal) raises.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-replace"></a>`Replace` |  |  |
| <a name="con-fatal"></a>`Fatal` |  |  |

### <a name="type-encode_error_mode"></a>`encode_error_mode`

```sml
datatype encode_error_mode = EncodeFatal | EncodeHtmlNumeric
```

Error handling mode for string encoding: [`EncodeFatal`](#con-encodefatal) raises, [`EncodeHtmlNumeric`](#con-encodehtmlnumeric) emits `&#D;`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-encodefatal"></a>`EncodeFatal` |  |  |
| <a name="con-encodehtmlnumeric"></a>`EncodeHtmlNumeric` |  |  |

### <a name="exn-whatwgencodingerror"></a>`WhatwgEncodingError`

```sml
exception WhatwgEncodingError of {
  offset : int,
  encoding : encoding,
  message : string
}
```

Raised on ill-formed input bytes or unencodable characters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-whatwgencodingerror.offset"></a>`offset` | `int` |  |
| <a name="fld-whatwgencodingerror.encoding"></a>`encoding` | `encoding` |  |
| <a name="fld-whatwgencodingerror.message"></a>`message` | `string` |  |

### <a name="val-fromlabel"></a>`fromLabel`

```sml
val fromLabel : string -> encoding option
```

`fromLabel label` resolves `label` per WHATWG Encoding §4.2 by trimming
leading/trailing ASCII whitespace and ASCII lowercasing across all \~215
official labels.

**Example** `fromLabel "  latin1\n" = SOME Windows1252 andalso fromLabel "gb2312" = SOME Gbk`

### <a name="val-name"></a>`name`

```sml
val name : encoding -> string
```

`name enc` is the canonical WHATWG name string of `enc`.

**Example** `name Windows1252 = "windows-1252" andalso name Utf8 = "UTF-8"`

### <a name="val-isasciicompatible"></a>`isAsciiCompatible`

```sml
val isAsciiCompatible : encoding -> bool
```

`isAsciiCompatible enc` is false only for Utf16BE, Utf16LE, Iso2022Jp, and Replacement.

**Example** `isAsciiCompatible Utf8 = true andalso isAsciiCompatible Utf16LE = false`

### <a name="val-sniffbom"></a>`sniffBom`

```sml
val sniffBom : Word8VectorSlice.slice -> (encoding * int) option
```

`sniffBom slice` inspects `slice` for a UTF-8 or UTF-16 BOM.

Follows WHATWG Encoding §6; returns the detected encoding and the byte
count to skip (3 for UTF-8, 2 for UTF-16).

**Example** `sniffBom (Word8VectorSlice.full (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx61])) = SOME (Utf8, 3)`

### <a name="type-decoder"></a>`decoder`

```sml
type decoder
```

Pure immutable streaming decoder state.

### <a name="val-decoder"></a>`decoder`

```sml
val decoder : encoding -> decoder
```

`decoder enc` is a decoder in Replace mode.

### <a name="val-decoderwith"></a>`decoderWith`

```sml
val decoderWith : encoding * error_mode -> decoder
```

`decoderWith (enc, mode)` is a decoder in the given error handling mode.

### <a name="val-decodechunk"></a>`decodeChunk`

```sml
val decodeChunk : decoder * Word8VectorSlice.slice -> string * decoder
```

`decodeChunk (dec, slice)` decodes the bytes in `slice`, returning the
decoded UTF-8 string chunk and the next decoder state.

### <a name="val-finishdecode"></a>`finishDecode`

```sml
val finishDecode : decoder -> string
```

`finishDecode dec` flushes any buffered state at end of stream, emitting
replacement characters or raising per error mode if incomplete.

### <a name="val-decodebytes"></a>`decodeBytes`

```sml
val decodeBytes : encoding * Word8Vector.vector -> string
```

`decodeBytes (enc, bytes)` decodes `bytes` in Replace mode.

### <a name="val-decodebyteswith"></a>`decodeBytesWith`

```sml
val decodeBytesWith : encoding * error_mode * Word8Vector.vector -> string
```

`decodeBytesWith (enc, mode, bytes)` decodes `bytes` in `mode`.

### <a name="val-decodewithbom"></a>`decodeWithBom`

```sml
val decodeWithBom : encoding * Word8Vector.vector -> encoding * string
```

`decodeWithBom (enc, bytes)` implements WHATWG §6 `decode`: checks for BOM,
overrides `enc` if found, strips BOM, and decodes the remainder.

### <a name="val-encodestring"></a>`encodeString`

```sml
val encodeString : encoding * encode_error_mode * string -> Word8Vector.vector
```

`encodeString (enc, mode, s)` encodes UTF-8 string `s` into `enc`.

---

<sub>Generated by runedoc from lib/encoding/whatwg\_encoding\_sig.sml; do not edit.</sub>
