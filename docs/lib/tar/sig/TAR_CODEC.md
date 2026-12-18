# signature TAR_CODEC

[TAR Archives](../README.md) &rsaquo; Compression and archives &rsaquo; **TAR_CODEC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/tar/tar\_codec\_sig.sml](../../../../lib/tar/tar_codec_sig.sml) |

## Synopsis

```sml
signature TAR_CODEC
structure TarCodec :> TAR_CODEC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TarCodec`](../str/TarCodec.md) | Outer compression auto-detection and unified streaming wrap/unwrap layer for `lib/tar`. | [lib/tar/tar\_codec.sml](../../../../lib/tar/tar_codec.sml) |

Outer compression auto-detection and streaming wrap/unwrap for `lib/tar`.

Supports [`Uncompressed`](#con-uncompressed), [`Gzip`](#con-gzip), [`Bzip2`](#con-bzip2), [`Xz`](#con-xz), [`Zstd`](#con-zstd), [`Lz4`](#con-lz4), [`Lzma`](#con-lzma), and
Unix `.Z` (`compress`) with unified bomb caps.

## Interface

<pre>
signature TAR_CODEC =
sig
  datatype <a href="#type-compression">compression</a> =
      <a href="#con-uncompressed">Uncompressed</a>
    | <a href="#con-gzip">Gzip</a> of Deflate.level
    | <a href="#con-bzip2">Bzip2</a> of int
    | <a href="#con-xz">Xz</a> of Xz.encode_options
    | <a href="#con-zstd">Zstd</a> of Zstd.encode_options
    | <a href="#con-lz4">Lz4</a> of Lz4.encode_options
    | <a href="#con-lzma">Lzma</a> of Lzma.encode_options
    | <a href="#con-unixcompress">UnixCompress</a>
  type <a href="#type-decoder">decoder</a>
  type <a href="#type-encoder">encoder</a>
  type <a href="#type-decode_limits">decode_limits</a> = {
    <a href="#fld-decode_limits.maxstreambytes">maxStreamBytes</a> : IntInf.int option,
    <a href="#fld-decode_limits.maxdictsize">maxDictSize</a> : int,
    <a href="#fld-decode_limits.maxlz4blocksize">maxLz4BlockSize</a> : int
  }
  val <a href="#val-defaultdecodelimits">defaultDecodeLimits</a> : decode_limits
  val <a href="#val-compressionname">compressionName</a> : compression -&gt; string
  val <a href="#val-detectcompression">detectCompression</a> : Word8Vector.vector -&gt; compression
  val <a href="#val-compressionfrompath">compressionFromPath</a> : string -&gt; compression
  val <a href="#val-compressbytes">compressBytes</a> : compression -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressbytes">decompressBytes</a> : {<a href="#fld-decompressbytes.compression">compression</a> : compression, <a href="#fld-decompressbytes.limits">limits</a> : decode_limits} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-newdecoder">newDecoder</a> : {<a href="#fld-newdecoder.compression">compression</a> : compression, <a href="#fld-newdecoder.limits">limits</a> : decode_limits} -&gt; decoder
  val <a href="#val-decodechunk">decodeChunk</a> : decoder * Word8VectorSlice.slice -&gt; {<a href="#fld-decodechunk.out">out</a> : Word8Vector.vector, <a href="#fld-decodechunk.consumed">consumed</a> : int, <a href="#fld-decodechunk.finished">finished</a> : bool}
  val <a href="#val-finishdecode">finishDecode</a> : decoder -&gt; unit
  val <a href="#val-newencoder">newEncoder</a> : compression -&gt; encoder
  val <a href="#val-encodechunk">encodeChunk</a> : encoder * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishencode">finishEncode</a> : encoder -&gt; Word8Vector.vector
end
</pre>

### <a name="type-compression"></a>`compression`

```sml
datatype compression =
    Uncompressed
  | Gzip of Deflate.level
  | Bzip2 of int
  | Xz of Xz.encode_options
  | Zstd of Zstd.encode_options
  | Lz4 of Lz4.encode_options
  | Lzma of Lzma.encode_options
  | UnixCompress
```

Outer compression format wrapping a TAR byte stream.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-uncompressed"></a>`Uncompressed` |  |  |
| <a name="con-gzip"></a>`Gzip` | `Deflate.level` |  |
| <a name="con-bzip2"></a>`Bzip2` | `int` |  |
| <a name="con-xz"></a>`Xz` | `Xz.encode_options` |  |
| <a name="con-zstd"></a>`Zstd` | `Zstd.encode_options` |  |
| <a name="con-lz4"></a>`Lz4` | `Lz4.encode_options` |  |
| <a name="con-lzma"></a>`Lzma` | `Lzma.encode_options` |  |
| <a name="con-unixcompress"></a>`UnixCompress` |  |  |

### <a name="type-decoder"></a>`decoder`

```sml
type decoder
```

Mutable streaming outer decoder state.

### <a name="type-encoder"></a>`encoder`

```sml
type encoder
```

Mutable streaming outer encoder state.

### <a name="type-decode_limits"></a>`decode_limits`

```sml
type decode_limits = {
  maxStreamBytes : IntInf.int option,
  maxDictSize : int,
  maxLz4BlockSize : int
}
```

Bounds enforced during outer stream decompression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_limits.maxstreambytes"></a>`maxStreamBytes` | `IntInf.int option` |  |
| <a name="fld-decode_limits.maxdictsize"></a>`maxDictSize` | `int` |  |
| <a name="fld-decode_limits.maxlz4blocksize"></a>`maxLz4BlockSize` | `int` |  |

### <a name="val-defaultdecodelimits"></a>`defaultDecodeLimits`

```sml
val defaultDecodeLimits : decode_limits
```

Default decode limits: `maxStreamBytes = SOME 1 GiB`, `maxDictSize = 64 MiB`, `maxLz4BlockSize = 4 MiB`.

### <a name="val-compressionname"></a>`compressionName`

```sml
val compressionName : compression -> string
```

`compressionName c` returns a short display name (`"none"`, `"gzip"`, `"bzip2"`, `"xz"`, `"zstd"`, `"lz4"`, `"lzma"`, `"compress"`).

### <a name="val-detectcompression"></a>`detectCompression`

```sml
val detectCompression : Word8Vector.vector -> compression
```

`detectCompression headerBytes` sniffs outer compression from the leading magic bytes (first \>= 6 bytes).

**Example** `compressionName (detectCompression (Gzip.compress Deflate.Default (Byte.stringToBytes "tar"))) = "gzip"`

### <a name="val-compressionfrompath"></a>`compressionFromPath`

```sml
val compressionFromPath : string -> compression
```

`compressionFromPath path` infers outer compression from common tarball suffixes.

Recognizes `.tar.gz`, `.tgz`, `.tar.xz`, `.txz`, `.tar.bz2`, `.tar.zst`,
`.tar.lz4`, `.tar.lzma`, `.tar.Z`, `.taz`, and `.tar`.

**Example** `compressionName (compressionFromPath "release.tar.xz") = "xz"`

### <a name="val-compressbytes"></a>`compressBytes`

```sml
val compressBytes : compression -> Word8Vector.vector -> Word8Vector.vector
```

`compressBytes c data` wraps raw TAR bytes `data` in outer compression `c`.

### <a name="val-decompressbytes"></a>`decompressBytes`

```sml
val decompressBytes : {compression : compression, limits : decode_limits} -> Word8Vector.vector -> Word8Vector.vector
```

`decompressBytes {compression, limits} data` unwraps outer compression `compression` under `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressbytes.compression"></a>`compression` | `compression` |  |
| <a name="fld-decompressbytes.limits"></a>`limits` | `decode_limits` |  |

### <a name="val-newdecoder"></a>`newDecoder`

```sml
val newDecoder : {compression : compression, limits : decode_limits} -> decoder
```

`newDecoder {compression, limits}` allocates a streaming outer decoder for `compression`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newdecoder.compression"></a>`compression` | `compression` |  |
| <a name="fld-newdecoder.limits"></a>`limits` | `decode_limits` |  |

### <a name="val-decodechunk"></a>`decodeChunk`

```sml
val decodeChunk : decoder * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`decodeChunk (dec, sl)` feeds compressed bytes `sl` and returns decoded TAR bytes + completion flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodechunk.out"></a>`out` | `Word8Vector.vector` |  |
| <a name="fld-decodechunk.consumed"></a>`consumed` | `int` |  |
| <a name="fld-decodechunk.finished"></a>`finished` | `bool` |  |

### <a name="val-finishdecode"></a>`finishDecode`

```sml
val finishDecode : decoder -> unit
```

`finishDecode dec` asserts clean stream termination and verified outer checksums.

### <a name="val-newencoder"></a>`newEncoder`

```sml
val newEncoder : compression -> encoder
```

`newEncoder c` allocates a streaming outer encoder for `c`.

### <a name="val-encodechunk"></a>`encodeChunk`

```sml
val encodeChunk : encoder * Word8VectorSlice.slice -> Word8Vector.vector
```

`encodeChunk (enc, sl)` feeds raw TAR bytes `sl` and returns compressed output chunks.

### <a name="val-finishencode"></a>`finishEncode`

```sml
val finishEncode : encoder -> Word8Vector.vector
```

`finishEncode enc` flushes the outer stream, writes its footer/checksum, and seals `enc`.

---

<sub>Generated by runedoc from lib/tar/tar\_codec\_sig.sml; do not edit.</sub>
