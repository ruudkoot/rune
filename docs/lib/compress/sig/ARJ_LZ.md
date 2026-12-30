# signature ARJ_LZ

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **ARJ_LZ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/compress/arj\_lz\_sig.sml](../../../../lib/compress/arj_lz_sig.sml) |

## Synopsis

```sml
signature ARJ_LZ
structure ArjLz :> ARJ_LZ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArjLz`](../str/ArjLz.md) | Pure Standard ML ARJ Methods 1-3 (delegating to shared internal `LzhHuff`) and Method 4 (`encode_f` / `decode_f` fast LZSS) codecs (docs/plans/lib/arj.md M1; refactored onto LzhHuff in docs/plans/lib/lha.md M2). | [lib/compress/arj\_lz.sml](../../../../lib/compress/arj_lz.sml) |

Pure Standard ML ARJ Methods 1-4 compression and bounded decompression codecs.

Implements ARJ Methods 1-3 (LH6/LH7-family LZSS with block-adaptive 3-tree
MSB-first canonical Huffman coding) and ARJ Method 4 (`encode_f` / `decode_f`
fast LZSS with truncated unary+binary length and distance codes).

Maintains a fixed sliding window with constant-memory streaming, 1-byte
chunk invariance, strict output caps, and Huffman/distance validation
against decompression bombs.

## Interface

<pre>
signature ARJ_LZ =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  datatype <a href="#type-method">method</a> =
      <a href="#con-method1">Method1</a>
    | <a href="#con-method2">Method2</a>
    | <a href="#con-method3">Method3</a>
    | <a href="#con-method4">Method4</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.method">method</a> : method,
    <a href="#fld-decode_options.expectedsize">expectedSize</a> : IntInf.int,
    <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option,
    <a href="#fld-decode_options.windowsize">windowSize</a> : int,
    <a href="#fld-decode_options.strictdistances">strictDistances</a> : bool,
    <a href="#fld-decode_options.oldmethod4">oldMethod4</a> : bool
  }
  val <a href="#val-defaultwindowsize">defaultWindowSize</a> : int
  val <a href="#val-extendedwindowsize">extendedWindowSize</a> : int
  val <a href="#val-arjzwindowsize">arjzWindowSize</a> : int
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : method * IntInf.int -&gt; decode_options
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

Mutable streaming ARJ decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable streaming ARJ encoder state.

### <a name="type-method"></a>`method`

```sml
datatype method =
    Method1
  | Method2
  | Method3
  | Method4
```

ARJ compression method and effort selector.

[`Method1`](#con-method1) ("Compressed Most", 26,622-byte window, lazy deep search),
[`Method2`](#con-method2) ("Compressed", 20,480-byte window, lazy medium search),
[`Method3`](#con-method3) ("Compressed Faster", 8,192-byte window, greedy search),
[`Method4`](#con-method4) ("Compressed Fastest", 15,800-byte window, no Huffman tables).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-method1"></a>`Method1` |  |  |
| <a name="con-method2"></a>`Method2` |  |  |
| <a name="con-method3"></a>`Method3` |  |  |
| <a name="con-method4"></a>`Method4` |  |  |

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming ARJ codec.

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
  maxOutput : IntInf.int option,
  windowSize : int,
  strictDistances : bool,
  oldMethod4 : bool
}
```

Options for bounded ARJ decompression.

[`method`](#type-method) selects the wire algorithm ([`Method1`](#con-method1)/[`Method2`](#con-method2)/[`Method3`](#con-method3) share
the 3-tree Huffman decoder; [`Method4`](#con-method4) selects `decode_f`).
`expectedSize` is the exact uncompressed byte count from the ARJ file
header (ARJ streams carry no EOF marker).
`maxOutput` caps decoded output bytes (`SOME n` or `NONE`).
`windowSize` selects the dictionary ring size (`26624` standard, `32750`
for open-source ARJ `-hdd32750`, up to `65536` for ARJZ `ver=51`).
`strictDistances` rejects LZSS distances referencing bytes prior to stream
start when `true` (default), or zero-fills them when `false`.
`oldMethod4` enables the legacy ARJ `0.13-0.14` (`archiverVer = 1`)
Method 4 extra-zero-bit quirk when `true`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.method"></a>`method` | `method` |  |
| <a name="fld-decode_options.expectedsize"></a>`expectedSize` | `IntInf.int` |  |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |
| <a name="fld-decode_options.windowsize"></a>`windowSize` | `int` |  |
| <a name="fld-decode_options.strictdistances"></a>`strictDistances` | `bool` |  |
| <a name="fld-decode_options.oldmethod4"></a>`oldMethod4` | `bool` |  |

### <a name="val-defaultwindowsize"></a>`defaultWindowSize`

```sml
val defaultWindowSize : int
```

Standard ARJ Methods 1-3 dictionary size (`26624` bytes).

**Example** `defaultWindowSize = 26624`

### <a name="val-extendedwindowsize"></a>`extendedWindowSize`

```sml
val extendedWindowSize : int
```

Extended ARJ dictionary size for open-source ARJ `-hdd32750` (`32750` bytes).

### <a name="val-arjzwindowsize"></a>`arjzWindowSize`

```sml
val arjzWindowSize : int
```

ARJZ LH7-compatible dictionary size (`65536` bytes).

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : method * IntInf.int -> decode_options
```

`defaultDecodeOptions (m, expectedSize)` builds safe default decode options for method `m` and exact output length `expectedSize`.

**Example** `#windowSize (defaultDecodeOptions (Method1, IntInf.fromInt 100)) = 26624`

### <a name="val-compress"></a>`compress`

```sml
val compress : method -> Word8Vector.vector -> Word8Vector.vector
```

`compress m data` compresses `data` using ARJ method `m` ([`Method1`](#con-method1)..[`Method4`](#con-method4)).

**Example** `decompress (Method1, IntInf.fromInt 19) (compress Method1 (Byte.stringToBytes "hello arj hello arj")) = Byte.stringToBytes "hello arj hello arj"`

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : method * IntInf.int -> Word8Vector.vector -> Word8Vector.vector
```

`decompress (m, expectedSize) data` decompresses one ARJ stream using `defaultDecodeOptions (m, expectedSize)`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on malformed trees/bitstreams, `"ARJ-BAD-TABLE"`,
`"ARJ-BAD-DISTANCE"`, `"TRUNCATED"`, or `"OUTPUT-LIMIT"`.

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

`decompressSlice opts sl` decompresses one ARJ stream from `sl`, returning `{data, consumed}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressslice.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompressslice.consumed"></a>`consumed` | `int` |  |

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : decode_options -> inflater
```

`newInflater opts` allocates a constant-memory streaming ARJ decoder configured by `opts`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"INVALID-LIMIT"` if `expectedSize < 0`,
`maxOutput` is negative, or `windowSize < 16384 orelse windowSize > 65536`.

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

`newDeflater m` allocates a constant-memory streaming ARJ encoder for method `m`.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns completed compressed output bytes.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"ARJ-FINISHED"` if called after [`finishDeflate`](#val-finishdeflate).

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes any buffered tokens, zero-pads the final byte, and seals `def`.

**Example** `let val d = newDeflater Method4 val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "fast arj fast arj")) val b = finishDeflate d in decompress (Method4, IntInf.fromInt 17) (Word8Vector.concat [a, b]) = Byte.stringToBytes "fast arj fast arj" end`

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns total input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/arj\_lz\_sig.sml; do not edit.</sub>
