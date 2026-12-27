# signature RIFF

[RIFF, RIFX, and RF64 Container Framing](../README.md) &rsaquo; Audio and MIDI &rsaquo; **RIFF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/riff/riff\_sig.sml](../../../../lib/riff/riff_sig.sml) |

## Synopsis

```sml
signature RIFF
structure Riff :> RIFF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Riff`](../str/Riff.md) | Shared Microsoft RIFF/RIFX and EBU Tech 3306 RF64/ds64 chunked container codec and LIST/INFO metadata (docs/plans/lib/audio.md, M1). | [lib/riff/riff.sml](../../../../lib/riff/riff.sml) |

Microsoft RIFF, RIFX, and EBU Tech 3306 RF64 ([`ds64`](#type-ds64)) container codec.

Provides zero-copy scanning, strict/lenient parsing and encoding, recursive
[`LIST`](../../basis/sig/LIST.md) container helpers, and `LIST/INFO` metadata over `lib/binary` and
`lib/encoding`.

Shared identically by `lib/wav` (`WAVE`) and `lib/midi` (`MidiRiff` `RMID`).

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Header Inspection, Zero-Copy Scanning &amp; Materialized Parsing](#header-inspection-zero-copy-scanning--materialized-parsing) &middot;
[Encoding &amp; Chunk Framing](#encoding--chunk-framing) &middot;
[EBU Tech 3306 ds64 Helpers](#ebu-tech-3306-ds64-helpers) &middot;
[LIST &amp; LIST/INFO Metadata Helpers](#list--listinfo-metadata-helpers) &middot;
[Surgical Chunk Helpers](#surgical-chunk-helpers)

## Interface

<pre>
signature RIFF =
sig
  datatype <a href="#type-container_kind">container_kind</a> =
      <a href="#con-riff32">Riff32</a>
    | <a href="#con-rifx32">Rifx32</a>
    | <a href="#con-rf64">Rf64</a>
  datatype <a href="#type-parse_mode">parse_mode</a> =
      <a href="#con-strict">Strict</a>
    | <a href="#con-lenient">Lenient</a>
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.mode">mode</a> : parse_mode,
    <a href="#fld-limits.maxfilebytes">maxFileBytes</a> : int,
    <a href="#fld-limits.maxchunkbytes">maxChunkBytes</a> : int,
    <a href="#fld-limits.maxchunks">maxChunks</a> : int,
    <a href="#fld-limits.maxdepth">maxDepth</a> : int
  }
  type <a href="#type-chunk_view">chunk_view</a> = {
    <a href="#fld-chunk_view.fourcc">fourcc</a> : string,
    <a href="#fld-chunk_view.offset">offset</a> : int,
    <a href="#fld-chunk_view.length">length</a> : int,
    <a href="#fld-chunk_view.size64">size64</a> : IntInf.int
  }
  type <a href="#type-raw_chunk">raw_chunk</a> = {
    <a href="#fld-raw_chunk.fourcc">fourcc</a> : string,
    <a href="#fld-raw_chunk.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-ds64">ds64</a> = {
    <a href="#fld-ds64.riffsize">riffSize</a> : IntInf.int,
    <a href="#fld-ds64.datasize">dataSize</a> : IntInf.int,
    <a href="#fld-ds64.samplecount">sampleCount</a> : IntInf.int,
    <a href="#fld-ds64.table">table</a> : (string * IntInf.int) list
  }
  type <a href="#type-header_info">header_info</a> = {
    <a href="#fld-header_info.kind">kind</a> : container_kind,
    <a href="#fld-header_info.formtype">formType</a> : string,
    <a href="#fld-header_info.declaredsize">declaredSize</a> : IntInf.int,
    <a href="#fld-header_info.ds64">ds64</a> : ds64 option
  }
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.kind">kind</a> : container_kind,
    <a href="#fld-document.formtype">formType</a> : string,
    <a href="#fld-document.ds64">ds64</a> : ds64 option,
    <a href="#fld-document.chunks">chunks</a> : raw_chunk list
  }
  type <a href="#type-info">info</a> = {
    <a href="#fld-info.name">name</a> : string option,
    <a href="#fld-info.artist">artist</a> : string option,
    <a href="#fld-info.product">product</a> : string option,
    <a href="#fld-info.created">created</a> : string option,
    <a href="#fld-info.comment">comment</a> : string option,
    <a href="#fld-info.genre">genre</a> : string option,
    <a href="#fld-info.software">software</a> : string option,
    <a href="#fld-info.copyright">copyright</a> : string option,
    <a href="#fld-info.engineer">engineer</a> : string option,
    <a href="#fld-info.technician">technician</a> : string option,
    <a href="#fld-info.source">source</a> : string option,
    <a href="#fld-info.subject">subject</a> : string option,
    <a href="#fld-info.keywords">keywords</a> : string option,
    <a href="#fld-info.medium">medium</a> : string option,
    <a href="#fld-info.track">track</a> : string option,
    <a href="#fld-info.commissioned">commissioned</a> : string option,
    <a href="#fld-info.extra">extra</a> : (string * string) list
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidheader">InvalidHeader</a>
    | <a href="#con-invalidchunk">InvalidChunk</a>
    | <a href="#con-invalidds64">InvalidDs64</a>
    | <a href="#con-invalidfourcc">InvalidFourcc</a>
    | <a href="#con-truncateddata">TruncatedData</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
  exception <a href="#exn-rifferror">RiffError</a> of {<a href="#fld-rifferror.code">code</a> : error_code, <a href="#fld-rifferror.offset">offset</a> : int option, <a href="#fld-rifferror.message">message</a> : string}
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-emptyinfo">emptyInfo</a> : info
  val <a href="#val-byteorder">byteOrder</a> : container_kind -&gt; Binary.order
  val <a href="#val-inspectheader">inspectHeader</a> : Word8Vector.vector -&gt; header_info
  val <a href="#val-scanchunks">scanChunks</a> : limits -&gt; Word8Vector.vector -&gt; header_info * chunk_view list
  val <a href="#val-parse">parse</a> : limits -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-pushchunk">pushChunk</a> : Binary.order -&gt; ByteBuf.t * raw_chunk -&gt; unit
  val <a href="#val-encodechunk">encodeChunk</a> : Binary.order -&gt; raw_chunk -&gt; Word8Vector.vector
  val <a href="#val-encode">encode</a> : document -&gt; Word8Vector.vector
  val <a href="#val-parseds64">parseDs64</a> : Word8Vector.vector -&gt; ds64
  val <a href="#val-encodeds64">encodeDs64</a> : ds64 -&gt; raw_chunk
  val <a href="#val-parselistchunks">parseListChunks</a> : limits -&gt; Binary.order -&gt; Word8Vector.vector -&gt; string * raw_chunk list
  val <a href="#val-encodelistchunk">encodeListChunk</a> : Binary.order -&gt; string * raw_chunk list -&gt; raw_chunk
  val <a href="#val-parseinfo">parseInfo</a> : Word8Vector.vector -&gt; info
  val <a href="#val-encodeinfo">encodeInfo</a> : info -&gt; raw_chunk option
  val <a href="#val-findchunk">findChunk</a> : string * raw_chunk list -&gt; raw_chunk option
  val <a href="#val-findchunks">findChunks</a> : string * raw_chunk list -&gt; raw_chunk list
  val <a href="#val-replacechunk">replaceChunk</a> : raw_chunk * raw_chunk list -&gt; raw_chunk list
  val <a href="#val-removechunks">removeChunks</a> : string * raw_chunk list -&gt; raw_chunk list
  val <a href="#val-appendchunk">appendChunk</a> : raw_chunk * raw_chunk list -&gt; raw_chunk list
end
</pre>

## Types

### <a name="type-container_kind"></a>`container_kind`

```sml
datatype container_kind =
    Riff32
  | Rifx32
  | Rf64
```

Top-level RIFF container flavor and byte order.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-riff32"></a>`Riff32` |  | Standard 32-bit little-endian [`RIFF`](RIFF.md) container. |
| <a name="con-rifx32"></a>`Rifx32` |  | 32-bit big-endian `RIFX` container. |
| <a name="con-rf64"></a>`Rf64` |  | EBU Tech 3306 64-bit little-endian `RF64` / `BW64` container. |

### <a name="type-parse_mode"></a>`parse_mode`

```sml
datatype parse_mode =
    Strict
  | Lenient
```

Parsing strictness for malformed chunk lengths or missing alignment pad bytes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  | Reject truncated chunks, missing 2-byte pad bytes, or overflowing declared sizes. |
| <a name="con-lenient"></a>`Lenient` |  | Tolerate missing final pad bytes and clamp truncated EOF chunks cleanly. |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  mode : parse_mode,
  maxFileBytes : int,
  maxChunkBytes : int,
  maxChunks : int,
  maxDepth : int
}
```

Pre-allocation resource bounds enforced while scanning or parsing RIFF streams.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.mode"></a>`mode` | `parse_mode` | Strict or lenient chunk framing policy. |
| <a name="fld-limits.maxfilebytes"></a>`maxFileBytes` | `int` | Maximum accepted input byte length. |
| <a name="fld-limits.maxchunkbytes"></a>`maxChunkBytes` | `int` | Maximum payload length of a single materialized chunk. |
| <a name="fld-limits.maxchunks"></a>`maxChunks` | `int` | Maximum number of top-level or nested chunks accepted. |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int` | Maximum `LIST` nesting depth accepted. |

### <a name="type-chunk_view"></a>`chunk_view`

```sml
type chunk_view = {
  fourcc : string,
  offset : int,
  length : int,
  size64 : IntInf.int
}
```

Zero-copy view of one RIFF chunk inside a backing byte vector.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chunk_view.fourcc"></a>`fourcc` | `string` | 4-character ASCII FourCC chunk tag. |
| <a name="fld-chunk_view.offset"></a>`offset` | `int` | Byte offset of chunk payload inside the input vector. |
| <a name="fld-chunk_view.length"></a>`length` | `int` | Available payload byte length inside the input vector. |
| <a name="fld-chunk_view.size64"></a>`size64` | `IntInf.int` | Effective 64-bit declared chunk size (applying [`ds64`](#type-ds64) overrides). |

### <a name="type-raw_chunk"></a>`raw_chunk`

```sml
type raw_chunk = {
  fourcc : string,
  data : Word8Vector.vector
}
```

Materialized RIFF chunk with its 4-byte ASCII tag and raw payload bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_chunk.fourcc"></a>`fourcc` | `string` | 4-character ASCII FourCC chunk tag. |
| <a name="fld-raw_chunk.data"></a>`data` | `Word8Vector.vector` | Raw chunk payload bytes (excluding 8-byte header and pad byte). |

### <a name="type-ds64"></a>`ds64`

```sml
type ds64 = {
  riffSize : IntInf.int,
  dataSize : IntInf.int,
  sampleCount : IntInf.int,
  table : (string * IntInf.int) list
}
```

EBU Tech 3306 [`ds64`](#type-ds64) 64-bit chunk size override table for `RF64`/`BW64`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ds64.riffsize"></a>`riffSize` | `IntInf.int` | 64-bit size of the `RF64` container payload. |
| <a name="fld-ds64.datasize"></a>`dataSize` | `IntInf.int` | 64-bit size of the `data` chunk payload. |
| <a name="fld-ds64.samplecount"></a>`sampleCount` | `IntInf.int` | 64-bit sample frame count (replaces `fact` in RF64). |
| <a name="fld-ds64.table"></a>`table` | `(string * IntInf.int) list` | Extra `(fourcc, size64)` overrides for other \>4 GiB chunks. |

### <a name="type-header_info"></a>`header_info`

```sml
type header_info = {
  kind : container_kind,
  formType : string,
  declaredSize : IntInf.int,
  ds64 : ds64 option
}
```

Decoded top-level RIFF header metadata returned by [`inspectHeader`](#val-inspectheader) and [`scanChunks`](#val-scanchunks).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header_info.kind"></a>`kind` | `container_kind` | [`Riff32`](#con-riff32), [`Rifx32`](#con-rifx32), or [`Rf64`](#con-rf64). |
| <a name="fld-header_info.formtype"></a>`formType` | `string` | 4-byte form type tag (e.g. `"WAVE"`, `"RMID"`, `"AVI "`). |
| <a name="fld-header_info.declaredsize"></a>`declaredSize` | `IntInf.int` | Effective declared container payload size (64-bit for `RF64`). |
| <a name="fld-header_info.ds64"></a>`ds64` | `ds64 option` | Parsed [`ds64`](#type-ds64) chunk when `kind = Rf64`. |

### <a name="type-document"></a>`document`

```sml
type document = {
  kind : container_kind,
  formType : string,
  ds64 : ds64 option,
  chunks : raw_chunk list
}
```

Complete materialized RIFF document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.kind"></a>`kind` | `container_kind` | Container flavor ([`Riff32`](#con-riff32), [`Rifx32`](#con-rifx32), [`Rf64`](#con-rf64)). |
| <a name="fld-document.formtype"></a>`formType` | `string` | 4-byte form type tag (e.g. `"WAVE"`, `"RMID"`). |
| <a name="fld-document.ds64"></a>`ds64` | `ds64 option` | Optional [`ds64`](#type-ds64) chunk for `RF64`. |
| <a name="fld-document.chunks"></a>`chunks` | `raw_chunk list` | Ordered top-level sub-chunks (excluding [`ds64`](#type-ds64) header). |

### <a name="type-info"></a>`info`

```sml
type info = {
  name : string option,
  artist : string option,
  product : string option,
  created : string option,
  comment : string option,
  genre : string option,
  software : string option,
  copyright : string option,
  engineer : string option,
  technician : string option,
  source : string option,
  subject : string option,
  keywords : string option,
  medium : string option,
  track : string option,
  commissioned : string option,
  extra : (string * string) list
}
```

Canonical RIFF `LIST/INFO` textual metadata fields.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.name"></a>`name` | `string option` | `INAM` title / name. |
| <a name="fld-info.artist"></a>`artist` | `string option` | `IART` artist / creator. |
| <a name="fld-info.product"></a>`product` | `string option` | `IPRD` product / album. |
| <a name="fld-info.created"></a>`created` | `string option` | `ICRD` creation date. |
| <a name="fld-info.comment"></a>`comment` | `string option` | `ICMT` comment. |
| <a name="fld-info.genre"></a>`genre` | `string option` | `IGNR` genre. |
| <a name="fld-info.software"></a>`software` | `string option` | `ISFT` creating software. |
| <a name="fld-info.copyright"></a>`copyright` | `string option` | `ICOP` copyright notice. |
| <a name="fld-info.engineer"></a>`engineer` | `string option` | `IENG` engineer. |
| <a name="fld-info.technician"></a>`technician` | `string option` | `ITCH` technician. |
| <a name="fld-info.source"></a>`source` | `string option` | `ISRC` source. |
| <a name="fld-info.subject"></a>`subject` | `string option` | `ISBJ` subject. |
| <a name="fld-info.keywords"></a>`keywords` | `string option` | `IKEY` keywords. |
| <a name="fld-info.medium"></a>`medium` | `string option` | `IMED` original medium. |
| <a name="fld-info.track"></a>`track` | `string option` | `ITRK` / `IPRT` track number. |
| <a name="fld-info.commissioned"></a>`commissioned` | `string option` | `ICMS` commissioner. |
| <a name="fld-info.extra"></a>`extra` | `(string * string) list` | Unrecognized `(fourcc, text)` INFO items in order. |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidHeader
  | InvalidChunk
  | InvalidDs64
  | InvalidFourcc
  | TruncatedData
  | LimitExceeded
```

Structured diagnostic categories carried by [`RiffError`](#exn-rifferror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidheader"></a>`InvalidHeader` |  | Missing or unrecognized [`RIFF`](RIFF.md)/`RIFX`/`RF64`/`BW64` header. |
| <a name="con-invalidchunk"></a>`InvalidChunk` |  | Malformed chunk framing, `LIST` header, or odd-size pad byte violation. |
| <a name="con-invalidds64"></a>`InvalidDs64` |  | Missing or malformed [`ds64`](#type-ds64) chunk in an `RF64` stream. |
| <a name="con-invalidfourcc"></a>`InvalidFourcc` |  | FourCC string is not exactly 4 bytes. |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Input ended before declared header or chunk bytes completed. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Input exceeded `maxFileBytes`, `maxChunkBytes`, `maxChunks`, or `maxDepth`. |

### <a name="exn-rifferror"></a>`RiffError`

```sml
exception RiffError of {code : error_code, offset : int option, message : string}
```

Raised on malformed RIFF/RF64 input, invalid FourCCs, or security limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rifferror.code"></a>`code` | `error_code` |  |
| <a name="fld-rifferror.offset"></a>`offset` | `int option` |  |
| <a name="fld-rifferror.message"></a>`message` | `string` |  |

## Defaults

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default lenient pre-allocation limits (256 MiB file/chunk, 4096 chunks, depth 16).

**Example** `#mode defaultLimits = Lenient andalso #maxChunks defaultLimits = 4096`

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Strict pre-allocation limits rejecting truncation and missing 2-byte pad bytes.

**Example** `#mode strictLimits = Strict`

### <a name="val-emptyinfo"></a>`emptyInfo`

```sml
val emptyInfo : info
```

Empty [`info`](#type-info) metadata record with all fields set to `NONE` and empty `extra`.

**Example** `not (Option.isSome (#name emptyInfo)) andalso null (#extra emptyInfo)`

### <a name="val-byteorder"></a>`byteOrder`

```sml
val byteOrder : container_kind -> Binary.order
```

`byteOrder kind` returns [`Binary.BigEndian`](../../binary/sig/BINARY.md#con-bigendian) for [`Rifx32`](#con-rifx32) and [`Binary.LittleEndian`](../../binary/sig/BINARY.md#con-littleendian) otherwise.

**Example** `byteOrder Riff32 = Binary.LittleEndian andalso byteOrder Rifx32 = Binary.BigEndian`

## Header Inspection, Zero-Copy Scanning &amp; Materialized Parsing

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : Word8Vector.vector -> header_info
```

`inspectHeader bytes` validates the RIFF/RIFX/RF64 12-byte header (and [`ds64`](#type-ds64) if `RF64`) in O(1).

**Raises** [`RiffError`](#exn-rifferror) on invalid signature, truncation, or malformed [`ds64`](#type-ds64).

**Example** `let val raw = encode {kind = Riff32, formType = "WAVE", ds64 = NONE, chunks = []} val h = inspectHeader raw in #kind h = Riff32 andalso #formType h = "WAVE" end`

### <a name="val-scanchunks"></a>`scanChunks`

```sml
val scanChunks : limits -> Word8Vector.vector -> header_info * chunk_view list
```

`scanChunks limits bytes` validates the container header and returns zero-copy [`chunk_view`](#type-chunk_view) descriptors for every top-level chunk.

Applies [`ds64`](#type-ds64) 64-bit size overrides automatically when `kind = Rf64` without copying chunk payloads.

**Raises** [`RiffError`](#exn-rifferror) on malformed framing or limit violations.

### <a name="val-parse"></a>`parse`

```sml
val parse : limits -> Word8Vector.vector -> document
```

`parse limits bytes` parses a RIFF/RIFX/RF64 buffer into a materialized [`document`](#type-document).

**Raises** [`RiffError`](#exn-rifferror) on malformed framing or limit violations.

## Encoding &amp; Chunk Framing

### <a name="val-pushchunk"></a>`pushChunk`

```sml
val pushChunk : Binary.order -> ByteBuf.t * raw_chunk -> unit
```

`pushChunk ord (buf, chunk)` appends one FourCC + 32-bit length + payload + optional 2-byte pad byte to `buf`.

**Raises** [`RiffError`](#exn-rifferror) ([`InvalidFourcc`](#con-invalidfourcc)) if `String.size (#fourcc chunk) <> 4`.

### <a name="val-encodechunk"></a>`encodeChunk`

```sml
val encodeChunk : Binary.order -> raw_chunk -> Word8Vector.vector
```

`encodeChunk ord chunk` encodes one standalone RIFF chunk with its 8-byte header and alignment pad byte.

### <a name="val-encode"></a>`encode`

```sml
val encode : document -> Word8Vector.vector
```

`encode doc` serializes `doc` into a compliant [`RIFF`](RIFF.md), `RIFX`, or `RF64` byte vector.

Automatically emits the [`ds64`](#type-ds64) chunk first when `kind = Rf64`.

**Raises** [`RiffError`](#exn-rifferror) ([`InvalidFourcc`](#con-invalidfourcc)) if `formType` or any chunk tag is not 4 bytes.

**Example** `let val b = encode {kind = Riff32, formType = "TEST", ds64 = NONE, chunks = [{fourcc = "data", data = Byte.stringToBytes "abc"}]} val d = parse strictLimits b in #formType d = "TEST" andalso length (#chunks d) = 1 end`

## EBU Tech 3306 ds64 Helpers

### <a name="val-parseds64"></a>`parseDs64`

```sml
val parseDs64 : Word8Vector.vector -> ds64
```

`parseDs64 payload` decodes a [`ds64`](#type-ds64) chunk payload (`>= 28` bytes).

**Raises** [`RiffError`](#exn-rifferror) ([`InvalidDs64`](#con-invalidds64)) on truncation or invalid table length.

### <a name="val-encodeds64"></a>`encodeDs64`

```sml
val encodeDs64 : ds64 -> raw_chunk
```

`encodeDs64 d` encodes a [`ds64`](#type-ds64) record as a `{fourcc = "ds64", data}` chunk.

## LIST &amp; LIST/INFO Metadata Helpers

### <a name="val-parselistchunks"></a>`parseListChunks`

```sml
val parseListChunks : limits -> Binary.order -> Word8Vector.vector -> string * raw_chunk list
```

`parseListChunks limits ord listPayload` decodes a [`LIST`](../../basis/sig/LIST.md) chunk payload into `(listType, subChunks)`.

### <a name="val-encodelistchunk"></a>`encodeListChunk`

```sml
val encodeListChunk : Binary.order -> string * raw_chunk list -> raw_chunk
```

`encodeListChunk ord (listType, subChunks)` builds a [`LIST`](../../basis/sig/LIST.md) chunk wrapping `listType` and `subChunks`.

### <a name="val-parseinfo"></a>`parseInfo`

```sml
val parseInfo : Word8Vector.vector -> info
```

`parseInfo listPayload` decodes a `LIST/INFO` payload (starting with `"INFO"`) into [`info`](#type-info) using `lib/encoding`.

### <a name="val-encodeinfo"></a>`encodeInfo`

```sml
val encodeInfo : info -> raw_chunk option
```

`encodeInfo info` encodes non-empty `info` fields as `SOME {fourcc = "LIST", ...}`, or `NONE` if all fields are empty.

**Example** `let val i = {name = SOME "Song", artist = SOME "Rune", product = NONE, created = NONE, comment = NONE, genre = NONE, software = NONE, copyright = NONE, engineer = NONE, technician = NONE, source = NONE, subject = NONE, keywords = NONE, medium = NONE, track = NONE, commissioned = NONE, extra = []} val c = Option.valOf (encodeInfo i) val i2 = parseInfo (#data c) in #name i2 = SOME "Song" andalso #artist i2 = SOME "Rune" end`

## Surgical Chunk Helpers

### <a name="val-findchunk"></a>`findChunk`

```sml
val findChunk : string * raw_chunk list -> raw_chunk option
```

`findChunk (tag, chunks)` returns the first chunk matching `tag`, if any.

### <a name="val-findchunks"></a>`findChunks`

```sml
val findChunks : string * raw_chunk list -> raw_chunk list
```

`findChunks (tag, chunks)` returns all chunks matching `tag` in stream order.

### <a name="val-replacechunk"></a>`replaceChunk`

```sml
val replaceChunk : raw_chunk * raw_chunk list -> raw_chunk list
```

`replaceChunk (chunk, chunks)` replaces the first chunk with matching `fourcc`, or appends `chunk` if absent.

### <a name="val-removechunks"></a>`removeChunks`

```sml
val removeChunks : string * raw_chunk list -> raw_chunk list
```

`removeChunks (tag, chunks)` removes every chunk whose `fourcc` equals `tag`.

### <a name="val-appendchunk"></a>`appendChunk`

```sml
val appendChunk : raw_chunk * raw_chunk list -> raw_chunk list
```

`appendChunk (chunk, chunks)` appends `chunk` to the end of `chunks`.

## See also

`BINARY`, `BYTE_BUF`, `ENCODING`

---

<sub>Generated by runedoc from lib/riff/riff\_sig.sml; do not edit.</sub>
