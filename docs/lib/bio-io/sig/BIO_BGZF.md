# signature BIO_BGZF

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_BGZF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_bgzf\_sig.sml](../../../../lib/bio/io/bio_bgzf_sig.sml) |

## Synopsis

```sml
signature BIO_BGZF
structure BioBgzf :> BIO_BGZF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioBgzf`](../str/BioBgzf.md) |  | [lib/bio/io/bio\_bgzf.sml](../../../../lib/bio/io/bio_bgzf.sml) |

Pure-SML SAMv1 Blocked GNU Zip Format (BGZF) streaming and random-access
codec, 64-bit virtual file offsets, `.gzi` index I/O, and transparent
plain / GZIP / BGZF auto-detecting byte streams.

Every BGZF block is an RFC 1952 GZIP member carrying the 6-byte `BC` extra
subfield (`BSIZE = block_size - 1`) with uncompressed payload \<= 65,536 bytes
and compressed block size \<= 65,536 bytes, terminated by the canonical 28-byte
empty BGZF EOF marker.

## Contents

[Types](#types) &middot;
[Constants &amp; Virtual Offsets](#constants--virtual-offsets) &middot;
[Detection &amp; One-Shot Helpers](#detection--one-shot-helpers) &middot;
[Streaming &amp; Random-Access BGZF Reader](#streaming--random-access-bgzf-reader) &middot;
[Streaming BGZF Writer](#streaming-bgzf-writer) &middot;
[.gzi Index Codecs &amp; Lookup](#gzi-index-codecs--lookup) &middot;
[Transparent Plain / GZIP / BGZF Auto-Detecting Reader](#transparent-plain--gzip--bgzf-auto-detecting-reader)

## Interface

<pre>
signature BIO_BGZF =
sig
  eqtype <a href="#type-voffset">voffset</a>
  datatype <a href="#type-stream_kind">stream_kind</a> =
      <a href="#con-plain">Plain</a>
    | <a href="#con-gzip">Gzip</a>
    | <a href="#con-bgzf">Bgzf</a>
  type <a href="#type-gzi_entry">gzi_entry</a> = {
    <a href="#fld-gzi_entry.compressedoffset">compressedOffset</a> : IntInf.int,
    <a href="#fld-gzi_entry.uncompressedoffset">uncompressedOffset</a> : IntInf.int
  }
  type <a href="#type-gzi_index">gzi_index</a> = {
    <a href="#fld-gzi_index.entries">entries</a> : gzi_entry vector
  }
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  type <a href="#type-auto_reader">auto_reader</a>
  val <a href="#val-maxblockpayload">maxBlockPayload</a> : int
  val <a href="#val-eofmarker">eofMarker</a> : Word8Vector.vector
  val <a href="#val-makevoffset">makeVoffset</a> : {<a href="#fld-makevoffset.coffset">coffset</a> : IntInf.int, <a href="#fld-makevoffset.uoffset">uoffset</a> : int} -&gt; voffset
  val <a href="#val-voffsetfromword64">voffsetFromWord64</a> : Word64.word -&gt; voffset
  val <a href="#val-voffsettoword64">voffsetToWord64</a> : voffset -&gt; Word64.word
  val <a href="#val-voffsetcoffset">voffsetCoffset</a> : voffset -&gt; IntInf.int
  val <a href="#val-voffsetuoffset">voffsetUoffset</a> : voffset -&gt; int
  val <a href="#val-comparevoffset">compareVoffset</a> : voffset * voffset -&gt; order
  val <a href="#val-sniffkind">sniffKind</a> : Word8Vector.vector -&gt; stream_kind
  val <a href="#val-compress">compress</a> : Deflate.level -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : BioLimits.limits -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-openreader">openReader</a> : BioLimits.limits -&gt; ByteSource.source -&gt; reader
  val <a href="#val-readbytes">readBytes</a> : reader * int -&gt; Word8Vector.vector
  val <a href="#val-readexact">readExact</a> : reader * int -&gt; Word8Vector.vector
  val <a href="#val-readline">readLine</a> : reader -&gt; string option
  val <a href="#val-currentvoffset">currentVoffset</a> : reader -&gt; voffset
  val <a href="#val-seekvoffset">seekVoffset</a> : reader * voffset -&gt; unit
  val <a href="#val-haseofmarker">hasEofMarker</a> : reader -&gt; bool
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : {<a href="#fld-openwriter.level">level</a> : Deflate.level, <a href="#fld-openwriter.buildgzi">buildGzi</a> : bool} -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writebytes">writeBytes</a> : writer * Word8Vector.vector -&gt; unit
  val <a href="#val-writeslice">writeSlice</a> : writer * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-writestring">writeString</a> : writer * string -&gt; unit
  val <a href="#val-flushblock">flushBlock</a> : writer -&gt; unit
  val <a href="#val-writervoffset">writerVoffset</a> : writer -&gt; voffset
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; gzi_index option
  val <a href="#val-decodegzi">decodeGzi</a> : Word8Vector.vector -&gt; gzi_index
  val <a href="#val-encodegzi">encodeGzi</a> : gzi_index -&gt; Word8Vector.vector
  val <a href="#val-buildgzi">buildGzi</a> : BioLimits.limits -&gt; ByteSource.source -&gt; gzi_index
  val <a href="#val-uncompressedtovoffset">uncompressedToVoffset</a> : gzi_index * IntInf.int -&gt; voffset
  val <a href="#val-openautoreader">openAutoReader</a> : BioLimits.limits -&gt; ByteSource.source -&gt; auto_reader
  val <a href="#val-autokind">autoKind</a> : auto_reader -&gt; stream_kind
  val <a href="#val-autoreadbytes">autoReadBytes</a> : auto_reader * int -&gt; Word8Vector.vector
  val <a href="#val-autoreadline">autoReadLine</a> : auto_reader -&gt; string option
  val <a href="#val-autoclose">autoClose</a> : auto_reader -&gt; unit
end
</pre>

## Types

### <a name="type-voffset"></a>`voffset`

```sml
eqtype voffset
```

64-bit BGZF virtual file offset: `(coffset << 16) | uoffset`.

### <a name="type-stream_kind"></a>`stream_kind`

```sml
datatype stream_kind =
    Plain
  | Gzip
  | Bgzf
```

Detected compression container format for auto-detecting readers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-plain"></a>`Plain` |  | Uncompressed raw bytes. |
| <a name="con-gzip"></a>`Gzip` |  | Standard RFC 1952 GZIP stream without BGZF `BC` subfield. |
| <a name="con-bgzf"></a>`Bgzf` |  | SAMv1 BGZF blocked GZIP stream supporting virtual-offset seeking. |

### <a name="type-gzi_entry"></a>`gzi_entry`

```sml
type gzi_entry = {
  compressedOffset : IntInf.int,
  uncompressedOffset : IntInf.int
}
```

Single block mapping entry in a `.gzi` BGZF index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gzi_entry.compressedoffset"></a>`compressedOffset` | `IntInf.int` |  |
| <a name="fld-gzi_entry.uncompressedoffset"></a>`uncompressedOffset` | `IntInf.int` |  |

### <a name="type-gzi_index"></a>`gzi_index`

```sml
type gzi_index = {
  entries : gzi_entry vector
}
```

Parsed `.gzi` BGZF random-access index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gzi_index.entries"></a>`entries` | `gzi_entry vector` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-memory BGZF reader supporting sequential reads and [`seekVoffset`](#val-seekvoffset).

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable O(1)-memory BGZF writer tracking exact virtual offsets per write.

### <a name="type-auto_reader"></a>`auto_reader`

```sml
type auto_reader
```

Mutable O(1)-memory transparent reader over plain, standard GZIP, or BGZF input.

## Constants &amp; Virtual Offsets

### <a name="val-maxblockpayload"></a>`maxBlockPayload`

```sml
val maxBlockPayload : int
```

Maximum uncompressed bytes per BGZF block (`65536`).

### <a name="val-eofmarker"></a>`eofMarker`

```sml
val eofMarker : Word8Vector.vector
```

Canonical 28-byte empty BGZF EOF marker block.

### <a name="val-makevoffset"></a>`makeVoffset`

```sml
val makeVoffset : {coffset : IntInf.int, uoffset : int} -> voffset
```

`makeVoffset {coffset, uoffset}` packs compressed block offset `coffset` and intra-block offset `uoffset in 0..65535`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` if `coffset < 0`, `coffset >= 2^48`, or `uoffset` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makevoffset.coffset"></a>`coffset` | `IntInf.int` |  |
| <a name="fld-makevoffset.uoffset"></a>`uoffset` | `int` |  |

### <a name="val-voffsetfromword64"></a>`voffsetFromWord64`

```sml
val voffsetFromWord64 : Word64.word -> voffset
```

`voffsetFromWord64 w` wraps raw 64-bit BGZF virtual offset `w`.

### <a name="val-voffsettoword64"></a>`voffsetToWord64`

```sml
val voffsetToWord64 : voffset -> Word64.word
```

`voffsetToWord64 v` returns the raw 64-bit encoding of `v`.

### <a name="val-voffsetcoffset"></a>`voffsetCoffset`

```sml
val voffsetCoffset : voffset -> IntInf.int
```

`voffsetCoffset v` extracts the 48-bit compressed block byte offset of `v`.

### <a name="val-voffsetuoffset"></a>`voffsetUoffset`

```sml
val voffsetUoffset : voffset -> int
```

`voffsetUoffset v` extracts the 16-bit uncompressed intra-block byte offset of `v`.

### <a name="val-comparevoffset"></a>`compareVoffset`

```sml
val compareVoffset : voffset * voffset -> order
```

`compareVoffset (a, b)` compares virtual offsets in stream order.

## Detection &amp; One-Shot Helpers

### <a name="val-sniffkind"></a>`sniffKind`

```sml
val sniffKind : Word8Vector.vector -> stream_kind
```

`sniffKind prefix` inspects the leading header bytes to classify [`Plain`](#con-plain), [`Gzip`](#con-gzip), or [`Bgzf`](#con-bgzf).

### <a name="val-compress"></a>`compress`

```sml
val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector
```

`compress level data` compresses `data` into valid BGZF blocks terminated by [`eofMarker`](#val-eofmarker).

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : BioLimits.limits -> Word8Vector.vector -> Word8Vector.vector
```

`decompress lim data` inflates all BGZF blocks in `data`, checking every CRC-32 and `maxBgzfDecompressedBytes`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Codec`, `Checksum`, or `LimitExceeded`.

## Streaming &amp; Random-Access BGZF Reader

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : BioLimits.limits -> ByteSource.source -> reader
```

`openReader lim src` opens a BGZF reader over seekable [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) `src` under caps `lim`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) if `src` does not begin with a valid BGZF block.

### <a name="val-readbytes"></a>`readBytes`

```sml
val readBytes : reader * int -> Word8Vector.vector
```

`readBytes (r, n)` reads up to `n` uncompressed bytes from `r` (empty vector on EOF).

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) on corrupt blocks, CRC mismatch, or decompressed byte cap.

### <a name="val-readexact"></a>`readExact`

```sml
val readExact : reader * int -> Word8Vector.vector
```

`readExact (r, n)` reads exactly `n` uncompressed bytes from `r`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` if EOF occurs before `n` bytes are read.

### <a name="val-readline"></a>`readLine`

```sml
val readLine : reader -> string option
```

`readLine r` reads the next LF or CRLF terminated line (stripping line endings), or `NONE` at EOF.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `LimitExceeded` if the line exceeds `#maxLineBytes`.

### <a name="val-currentvoffset"></a>`currentVoffset`

```sml
val currentVoffset : reader -> voffset
```

`currentVoffset r` returns the current BGZF virtual offset of `r`.

### <a name="val-seekvoffset"></a>`seekVoffset`

```sml
val seekVoffset : reader * voffset -> unit
```

`seekVoffset (r, vo)` jumps `r` in O(1) directly to virtual offset `vo`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Codec` or `Coordinate` if `vo` does not land on a valid BGZF block.

### <a name="val-haseofmarker"></a>`hasEofMarker`

```sml
val hasEofMarker : reader -> bool
```

`hasEofMarker r` checks in O(1) whether the underlying source ends with the 28-byte [`eofMarker`](#val-eofmarker).

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` releases buffers and closes the underlying source (idempotent).

## Streaming BGZF Writer

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : {level : Deflate.level, buildGzi : bool} -> ByteSink.sink -> writer
```

`openWriter {level, buildGzi} sink` opens a streaming BGZF writer writing to `sink`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openwriter.level"></a>`level` | `Deflate.level` |  |
| <a name="fld-openwriter.buildgzi"></a>`buildGzi` | `bool` |  |

### <a name="val-writebytes"></a>`writeBytes`

```sml
val writeBytes : writer * Word8Vector.vector -> unit
```

`writeBytes (w, bv)` appends uncompressed bytes `bv`, flushing BGZF blocks as needed.

### <a name="val-writeslice"></a>`writeSlice`

```sml
val writeSlice : writer * Word8VectorSlice.slice -> unit
```

`writeSlice (w, sl)` appends uncompressed slice `sl`.

### <a name="val-writestring"></a>`writeString`

```sml
val writeString : writer * string -> unit
```

`writeString (w, s)` appends raw bytes of `s`.

### <a name="val-flushblock"></a>`flushBlock`

```sml
val flushBlock : writer -> unit
```

`flushBlock w` forces the current buffered payload out as a complete BGZF block.

### <a name="val-writervoffset"></a>`writerVoffset`

```sml
val writerVoffset : writer -> voffset
```

`writerVoffset w` returns the virtual offset where the next written byte will reside.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> gzi_index option
```

`finishWriter w` flushes any pending payload, emits [`eofMarker`](#val-eofmarker), closes `w`, and returns the built `.gzi` index when `buildGzi = true`.

## .gzi Index Codecs &amp; Lookup

### <a name="val-decodegzi"></a>`decodeGzi`

```sml
val decodeGzi : Word8Vector.vector -> gzi_index
```

`decodeGzi bytes` parses a binary `.gzi` BGZF index.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Index` on malformed or non-monotonic entries.

### <a name="val-encodegzi"></a>`encodeGzi`

```sml
val encodeGzi : gzi_index -> Word8Vector.vector
```

`encodeGzi idx` encodes `idx` to binary `.gzi` format.

### <a name="val-buildgzi"></a>`buildGzi`

```sml
val buildGzi : BioLimits.limits -> ByteSource.source -> gzi_index
```

`buildGzi lim src` scans BGZF headers in `src` in O(1) memory to build a `.gzi` index.

### <a name="val-uncompressedtovoffset"></a>`uncompressedToVoffset`

```sml
val uncompressedToVoffset : gzi_index * IntInf.int -> voffset
```

`uncompressedToVoffset (idx, uoff)` maps an uncompressed 64-bit byte offset to its exact BGZF [`voffset`](#type-voffset) via binary search.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` if `uoff < 0`.

## Transparent Plain / GZIP / BGZF Auto-Detecting Reader

### <a name="val-openautoreader"></a>`openAutoReader`

```sml
val openAutoReader : BioLimits.limits -> ByteSource.source -> auto_reader
```

`openAutoReader lim src` detects [`Plain`](#con-plain), [`Gzip`](#con-gzip), or [`Bgzf`](#con-bgzf) and returns a unified streaming reader.

### <a name="val-autokind"></a>`autoKind`

```sml
val autoKind : auto_reader -> stream_kind
```

`autoKind r` returns the detected [`stream_kind`](#type-stream_kind) of `r`.

### <a name="val-autoreadbytes"></a>`autoReadBytes`

```sml
val autoReadBytes : auto_reader * int -> Word8Vector.vector
```

`autoReadBytes (r, n)` reads up to `n` uncompressed bytes from `r`.

### <a name="val-autoreadline"></a>`autoReadLine`

```sml
val autoReadLine : auto_reader -> string option
```

`autoReadLine r` reads the next stripped text line from `r`, or `NONE` at EOF.

### <a name="val-autoclose"></a>`autoClose`

```sml
val autoClose : auto_reader -> unit
```

`autoClose r` closes `r` and its underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

---

<sub>Generated by runedoc from lib/bio/io/bio\_bgzf\_sig.sml; do not edit.</sub>
