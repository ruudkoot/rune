# signature LZW

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **LZW**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/compress/lzw\_sig.sml](../../../../lib/compress/lzw_sig.sml) |

## Synopsis

```sml
signature LZW
structure Lzw :> LZW
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lzw`](../str/Lzw.md) | MSB-first 9..12-bit variable-width LZW codec (TIFF 6.0 Tag 5 and PDF LZWDecode). | [lib/compress/lzw.sml](../../../../lib/compress/lzw.sml) |

MSB-first 9..12-bit variable-width LZW codec for TIFF and PDF streams.

Implements TIFF 6.0 (Tag 5) and PDF LZWDecode (ISO 32000-2 section 7.4.4)
with configurable `earlyChange` width transitions, Clear (256), EOI (257),
KwKwK handling, and bounded output against decompression bombs.

## Contents

[Unix \`compress\` \`.Z\` (\`1F 9D\` LSB-First 9..16-Bit LZW)](#unix-compress-z-1f-9d-lsb-first-916-bit-lzw)

## Interface

<pre>
signature LZW =
sig
  type <a href="#type-options">options</a> = {<a href="#fld-options.earlychange">earlyChange</a> : bool, <a href="#fld-options.maxoutput">maxOutput</a> : int option}
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-compress">compress</a> : {<a href="#fld-compress.earlychange">earlyChange</a> : bool} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-isunixcompress">isUnixCompress</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-compressunix">compressUnix</a> : {<a href="#fld-compressunix.maxbits">maxBits</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressunix">decompressUnix</a> : {<a href="#fld-decompressunix.maxoutput">maxOutput</a> : IntInf.int option} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
end
</pre>

### <a name="type-options"></a>`options`

```sml
type options = {earlyChange : bool, maxOutput : int option}
```

Decompression options for MSB-first LZW streams.

`earlyChange` selects whether bit widths increase one code early (`true`
for TIFF 6.0 and PDF default `/EarlyChange 1`, `false` for PDF
`/EarlyChange 0`). `maxOutput` caps decoded output bytes (`SOME n`) or
disables the cap (`NONE`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.earlychange"></a>`earlyChange` | `bool` |  |
| <a name="fld-options.maxoutput"></a>`maxOutput` | `int option` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default LZW options: `earlyChange = true` and `maxOutput = SOME Deflate.defaultMaxOutput`.

**Example** `#earlyChange defaultOptions andalso #maxOutput defaultOptions = SOME Deflate.defaultMaxOutput`

### <a name="val-compress"></a>`compress`

```sml
val compress : {earlyChange : bool} -> Word8Vector.vector -> Word8Vector.vector
```

`compress {earlyChange} data` encodes `data` as an MSB-first 9..12-bit LZW stream.

Emits a leading Clear code (256), clears the dictionary when full, and
terminates with EOI (257).

**Example** `decompress defaultOptions (compress {earlyChange = true} (Byte.stringToBytes "TOBEORNOTTOBEORTOBEORNOT")) = Byte.stringToBytes "TOBEORNOTTOBEORTOBEORNOT"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compress.earlychange"></a>`earlyChange` | `bool` |  |

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : options -> Word8Vector.vector -> Word8Vector.vector
```

`decompress opts data` decodes an MSB-first 9..12-bit LZW stream under `opts`.

Tolerates streams ending cleanly without a trailing EOI code as well as
explicit EOI and multiple Clear codes.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on negative `maxOutput` (`"INVALID-LIMIT"`),
invalid codes (`"LZW-CODE"`), or exceeded `maxOutput` (`"OUTPUT-LIMIT"`).

**Example** `decompress {earlyChange = false, maxOutput = SOME 64} (compress {earlyChange = false} (Byte.stringToBytes "ABABABABAB")) = Byte.stringToBytes "ABABABABAB"`

## Unix \`compress\` \`.Z\` (\`1F 9D\` LSB-First 9..16-Bit LZW)

### <a name="val-isunixcompress"></a>`isUnixCompress`

```sml
val isUnixCompress : Word8Vector.vector -> bool
```

`isUnixCompress data` is `true` iff `data` begins with Unix [`compress`](#val-compress) `.Z` magic `1F 9D`.

### <a name="val-compressunix"></a>`compressUnix`

```sml
val compressUnix : {maxBits : int} -> Word8Vector.vector -> Word8Vector.vector
```

`compressUnix {maxBits} data` encodes `data` in Unix [`compress`](#val-compress) `.Z` (`1F 9D` LSB-first 9..16-bit block-mode LZW) format.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"LZW-PARAM"` if `maxBits < 9` or `maxBits > 16`.

**Example** `decompressUnix {maxOutput = SOME (IntInf.fromInt 1024)} (compressUnix {maxBits = 16} (Byte.stringToBytes "unix compress .Z unix compress .Z")) = Byte.stringToBytes "unix compress .Z unix compress .Z"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compressunix.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-decompressunix"></a>`decompressUnix`

```sml
val decompressUnix : {maxOutput : IntInf.int option} -> Word8Vector.vector -> Word8Vector.vector
```

`decompressUnix {maxOutput} data` decodes a Unix [`compress`](#val-compress) `.Z` (`1F 9D`) stream bounded by `maxOutput`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers (`"LZW-HEADER"`),
invalid codes (`"LZW-CODE"`), negative limit (`"INVALID-LIMIT"`), or
`"OUTPUT-LIMIT"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressunix.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |

---

<sub>Generated by runedoc from lib/compress/lzw\_sig.sml; do not edit.</sub>
