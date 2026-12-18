# signature LZH

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **LZH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/compress/lzh\_sig.sml](../../../../lib/compress/lzh_sig.sml) |

## Synopsis

```sml
signature LZH
structure Lzh :> LZH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lzh`](../str/Lzh.md) | Pure Standard ML LHA / LHarc / LArc / PMarc byte-stream compression and bounded decompression codecs (docs/plans/lib/lha.md, M2). | [lib/compress/lzh.sml](../../../../lib/compress/lzh.sml) |

Pure Standard ML LHA / LHarc / LArc / PMarc byte-stream compression and
bounded decompression codecs.

Supports encoding and bounded streaming decompression for `-lh4-` (4 KiB),
`-lh5-` (8 KiB), `-lh6-` (32 KiB), `-lh7-` (64 KiB), `-lhx-` (512 KiB),
`-lh1-` (classic LHarc 4 KiB adaptive Huffman), `-lzs-` (LArc 2 KiB), and
`-lz5-` (LArc 4 KiB), plus bounded streaming decompression for `-pm2-`
(PMarc2 8 KiB) and `-lk7-` (LHARK 64 KiB).

## Interface

<pre>
signature LZH =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  datatype <a href="#type-method">method</a> =
      <a href="#con-lh1">Lh1</a>
    | <a href="#con-lh4">Lh4</a>
    | <a href="#con-lh5">Lh5</a>
    | <a href="#con-lh6">Lh6</a>
    | <a href="#con-lh7">Lh7</a>
    | <a href="#con-lhx">Lhx</a>
    | <a href="#con-lk7">Lk7</a>
    | <a href="#con-lzs">Lzs</a>
    | <a href="#con-lz5">Lz5</a>
    | <a href="#con-pm2">Pm2</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.method">method</a> : method,
    <a href="#fld-decode_options.expectedsize">expectedSize</a> : IntInf.int,
    <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option
  }
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : method * IntInf.int -&gt; decode_options
  val <a href="#val-canencode">canEncode</a> : method -&gt; bool
  val <a href="#val-compress">compress</a> : method -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : method * IntInf.int -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : decode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressslice">decompressSlice</a> :
    decode_options -&gt; Word8VectorSlice.slice -&gt; {<a href="#fld-decompressslice.data">data</a> : Word8Vector.vector, <a href="#fld-decompressslice.consumed">consumed</a> : int}
  val <a href="#val-newinflater">newInflater</a> : decode_options -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> :
    inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; unit
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-newdeflater">newDeflater</a> : method -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable streaming LZH decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable streaming LZH encoder state.

### <a name="type-method"></a>`method`

```sml
datatype method =
    Lh1
  | Lh4
  | Lh5
  | Lh6
  | Lh7
  | Lhx
  | Lk7
  | Lzs
  | Lz5
  | Pm2
```

LHA / LHarc / LArc / PMarc byte-stream compression algorithm.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lh1"></a>`Lh1` |  | \-lh1-: 4 KiB LZSS + 314-symbol dynamic/adaptive Huffman |
| <a name="con-lh4"></a>`Lh4` |  | \-lh4-: 4 KiB LZSS + 3-tree block canonical Huffman |
| <a name="con-lh5"></a>`Lh5` |  | \-lh5-: 8 KiB LZSS + 3-tree block canonical Huffman (standard default) |
| <a name="con-lh6"></a>`Lh6` |  | \-lh6-: 32 KiB LZSS + 3-tree block canonical Huffman |
| <a name="con-lh7"></a>`Lh7` |  | \-lh7-: 64 KiB LZSS + 3-tree block canonical Huffman |
| <a name="con-lhx"></a>`Lhx` |  | \-lhx-: 512 KiB UNLHA32 LZSS + 3-tree block canonical Huffman |
| <a name="con-lk7"></a>`Lk7` |  | \-lk7-: 64 KiB LHARK variant (decode) |
| <a name="con-lzs"></a>`Lzs` |  | \-lzs-: 2 KiB LArc LZSS |
| <a name="con-lz5"></a>`Lz5` |  | \-lz5-: 4 KiB LArc 3.x LZSS |
| <a name="con-pm2"></a>`Pm2` |  | \-pm2-: 8 KiB MSX PMarc2 (decode) |

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming LZH codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  method : method,
  expectedSize : IntInf.int,
  maxOutput : IntInf.int option
}
```

Options for bounded LZH decompression.

[`method`](#type-method) selects the codec algorithm.
`expectedSize` is the exact uncompressed byte count from the LHA header
(LZH streams carry no EOF symbol).
`maxOutput` bounds decoded output bytes (`SOME n` or `NONE`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.method"></a>`method` | `method` |  |
| <a name="fld-decode_options.expectedsize"></a>`expectedSize` | `IntInf.int` |  |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : method * IntInf.int -> decode_options
```

`defaultDecodeOptions (m, expectedSize)` builds safe default decode options for `m` and `expectedSize`.

**Example** `#method (defaultDecodeOptions (Lh5, IntInf.fromInt 64)) = Lh5`

### <a name="val-canencode"></a>`canEncode`

```sml
val canEncode : method -> bool
```

`canEncode m` is `true` iff [`Lzh`](../str/Lzh.md) supports encoding for method `m`.

**Example** `canEncode Lh5 andalso canEncode Lh1 andalso not (canEncode Pm2)`

### <a name="val-compress"></a>`compress`

```sml
val compress : method -> Word8Vector.vector -> Word8Vector.vector
```

`compress m data` compresses `data` using LZH method `m`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"LZH-UNSUPPORTED"` if `not (canEncode m)`.

**Example** `decompress (Lh5, IntInf.fromInt 19) (compress Lh5 (Byte.stringToBytes "hello lha hello lha")) = Byte.stringToBytes "hello lha hello lha"`

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : method * IntInf.int -> Word8Vector.vector -> Word8Vector.vector
```

`decompress (m, expectedSize) data` decompresses one LZH stream under `defaultDecodeOptions (m, expectedSize)`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on malformed trees/bitstreams, `"LZH-BAD-TABLE"`,
`"LZH-BAD-STREAM"`, `"TRUNCATED"`, or `"OUTPUT-LIMIT"`.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith opts data` decompresses `data` under explicit `opts`.

### <a name="val-decompressslice"></a>`decompressSlice`

```sml
val decompressSlice :
  decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
```

`decompressSlice opts sl` decompresses one LZH stream from `sl`, returning `{data, consumed}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressslice.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompressslice.consumed"></a>`consumed` | `int` |  |

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : decode_options -> inflater
```

`newInflater opts` allocates a constant-memory streaming LZH decoder configured by `opts`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"INVALID-LIMIT"` if `expectedSize < 0` or `maxOutput` is negative.

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk :
  inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` feeds compressed slice `sl` into `inf`, returning emitted output, bytes consumed, and completion flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflatechunk.out"></a>`out` | `Word8Vector.vector` |  |
| <a name="fld-inflatechunk.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflatechunk.finished"></a>`finished` | `bool` |  |

### <a name="val-inflateinto"></a>`inflateInto`

```sml
val inflateInto :
  inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}
```

`inflateInto (inf, sl, emit)` inflates `sl` while streaming output slices directly to `emit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflateinto.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflateinto.finished"></a>`finished` | `bool` |  |

### <a name="val-finishinflate"></a>`finishInflate`

```sml
val finishInflate : inflater -> unit
```

`finishInflate inf` asserts that `inf` produced exactly `expectedSize` bytes.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"TRUNCATED"` if fewer bytes were produced.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns total input/output byte counts and completion status of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : method -> deflater
```

`newDeflater m` allocates a constant-memory streaming LZH encoder for method `m`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"LZH-UNSUPPORTED"` if `not (canEncode m)`.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns completed compressed bytes.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"LZH-FINISHED"` if called after [`finishDeflate`](#val-finishdeflate).

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes any buffered tokens, byte-aligns, and seals `def`.

**Example** `let val d = newDeflater Lz5 val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "larc lz5 larc lz5")) val b = finishDeflate d in decompress (Lz5, IntInf.fromInt 17) (Word8Vector.concat [a, b]) = Byte.stringToBytes "larc lz5 larc lz5" end`

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns total input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/lzh\_sig.sml; do not edit.</sub>
