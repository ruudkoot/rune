# signature ENCODING

[Character encodings](../README.md) &rsaquo; Text and terminals &rsaquo; **ENCODING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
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
BOM detection, and IANA charset alias lookup.

Decoders are immutable values: [`decodeChunk`](#val-decodechunk) reads a slice of bytes and
returns the UTF-8 decoded so far together with the updated decoder holding
any incomplete trailing bytes or pending UTF-16 high surrogate. In [`Strict`](#con-strict)
mode (the default), all malformed byte sequences, overlong UTF-8 forms, lone
surrogates, code points above 0x10FFFF, non-ASCII bytes in [`Ascii`](#con-ascii), undefined
Windows-1252 bytes and truncated trailing sequences raise [`EncodingError`](#exn-encodingerror). In
[`Replace`](#con-replace) mode ([`decoderWith`](#val-decoderwith), [`decodeBytesWith`](#val-decodebyteswith)), each ill-formed maximal
subpart or unpaired code unit is replaced with U+FFFD.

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
  datatype <a href="#type-error_mode">error_mode</a> = <a href="#con-strict">Strict</a> | <a href="#con-replace">Replace</a>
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
  val <a href="#val-name">name</a> : scheme -&gt; string
  val <a href="#val-sniffbom">sniffBom</a> : Word8VectorSlice.slice -&gt; (bom * int) option
  type <a href="#type-decoder">decoder</a>
  val <a href="#val-decoder">decoder</a> : scheme -&gt; decoder
  val <a href="#val-decoderwith">decoderWith</a> : scheme * error_mode -&gt; decoder
  val <a href="#val-decodechunk">decodeChunk</a> : decoder * Word8VectorSlice.slice -&gt; string * decoder
  val <a href="#val-finishdecode">finishDecode</a> : decoder -&gt; string
  val <a href="#val-decodebytes">decodeBytes</a> : scheme * Word8Vector.vector -&gt; string
  val <a href="#val-decodebyteswith">decodeBytesWith</a> : scheme * error_mode * Word8Vector.vector -&gt; string
  val <a href="#val-encodestring">encodeString</a> : scheme * string -&gt; Word8Vector.vector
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

### <a name="type-error_mode"></a>`error_mode`

```sml
datatype error_mode = Strict | Replace
```

Error handling policy for byte decoding.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  |  |
| <a name="con-replace"></a>`Replace` |  |  |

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

### <a name="val-name"></a>`name`

```sml
val name : scheme -> string
```

`name s` is the canonical IANA charset name of `s`.

**Example** `name Utf8 = "UTF-8" andalso name Iso8859_1 = "ISO-8859-1"`

### <a name="val-sniffbom"></a>`sniffBom`

```sml
val sniffBom : Word8VectorSlice.slice -> (bom * int) option
```

`sniffBom slice` is `SOME (b, n)` if `slice` begins with the `n`\-byte
Unicode Byte Order Mark `b`, or `NONE` otherwise.

Four-byte UTF-32 BOMs are checked before two-byte UTF-16 BOMs.

**Example** `sniffBom (Word8VectorSlice.full (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx41])) = SOME (BomUtf8, 3)`

**Example** `sniffBom (Word8VectorSlice.full (Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wx00])) = SOME (BomUtf32LE, 4)`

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

---

<sub>Generated by runedoc from lib/encoding/encoding\_sig.sml; do not edit.</sub>
