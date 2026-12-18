# signature LZMA2

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **LZMA2**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/compress/lzma2\_sig.sml](../../../../lib/compress/lzma2_sig.sml) |

## Synopsis

```sml
signature LZMA2
structure Lzma2 :> LZMA2
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lzma2`](../str/Lzma2.md) | Pure Standard ML LZMA2 framing codec (7z Method `21` and XZ LZMA2 filter) built over shared internal `LzmaCore` (docs/plans/lib/7zip.md, M2). | [lib/compress/lzma2.sml](../../../../lib/compress/lzma2.sml) |

Pure Standard ML LZMA2 framing codec (7z Method `21` and XZ LZMA2 filter).

Shares the underlying LZMA1 engine with [`Lzma`](../str/Lzma.md) via internal `LzmaCore`,
supporting all five LZMA2 chunk control types (end-of-payload `0x00`,
uncompressed chunks `0x01`/`0x02`, and LZMA1 chunks `0x80..0xFF` with
dictionary-preserving state and property resets), bounded dictionary
allocation (`maxDictSize`), and bounded output (`maxOutput`).

## Interface

<pre>
signature LZMA2 =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.props">props</a> : Lzma.props,
    <a href="#fld-encode_options.level">level</a> : Deflate.level
  }
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.dictprop">dictProp</a> : Word8.word,
    <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option,
    <a href="#fld-decode_options.maxdictsize">maxDictSize</a> : int option
  }
  val <a href="#val-encodedictsizeprop">encodeDictSizeProp</a> : int -&gt; Word8.word
  val <a href="#val-decodedictsizeprop">decodeDictSizeProp</a> : Word8.word -&gt; IntInf.int
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : Word8.word -&gt; decode_options
  val <a href="#val-compress">compress</a> : encode_options -&gt; Word8Vector.vector -&gt; {<a href="#fld-compress.data">data</a> : Word8Vector.vector, <a href="#fld-compress.dictprop">dictProp</a> : Word8.word}
  val <a href="#val-decompress">decompress</a> : Word8.word -&gt; Word8Vector.vector -&gt; Word8Vector.vector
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
  val <a href="#val-newdeflater">newDeflater</a> : encode_options -&gt; deflater * Word8.word
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable streaming LZMA2 decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable streaming LZMA2 encoder state.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming LZMA2 codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  props : Lzma.props,
  level : Deflate.level
}
```

Options for LZMA2 compression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.props"></a>`props` | `Lzma.props` |  |
| <a name="fld-encode_options.level"></a>`level` | `Deflate.level` |  |

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default LZMA2 encode options: [`Lzma.defaultProps`](../sig/LZMA.md#val-defaultprops) (`lc=3, lp=0, pb=2, dictSize=1 MiB`), [`Deflate.Default`](../sig/DEFLATE.md#con-default).

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  dictProp : Word8.word,
  maxOutput : IntInf.int option,
  maxDictSize : int option
}
```

Options for bounded LZMA2 decompression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.dictprop"></a>`dictProp` | `Word8.word` |  |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |
| <a name="fld-decode_options.maxdictsize"></a>`maxDictSize` | `int option` |  |

### <a name="val-encodedictsizeprop"></a>`encodeDictSizeProp`

```sml
val encodeDictSizeProp : int -> Word8.word
```

`encodeDictSizeProp dictSize` encodes `dictSize` into the 1-byte LZMA2 dictionary size property (`0..40`).

**Example** `decodeDictSizeProp (encodeDictSizeProp 1048576) = IntInf.fromInt 1048576`

### <a name="val-decodedictsizeprop"></a>`decodeDictSizeProp`

```sml
val decodeDictSizeProp : Word8.word -> IntInf.int
```

`decodeDictSizeProp propByte` decodes 1-byte LZMA2 property `0..40` into exact dictionary byte size (`4096 .. 4294967295`).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"LZMA2-HEADER"` if `propByte > 0wx28`.

**Example** `decodeDictSizeProp 0w0 = IntInf.fromInt 4096 andalso decodeDictSizeProp 0w40 = Option.valOf (IntInf.fromString "4294967295")`

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : Word8.word -> decode_options
```

`defaultDecodeOptions dictProp` builds safe default decode options for 1-byte `dictProp`.

### <a name="val-compress"></a>`compress`

```sml
val compress : encode_options -> Word8Vector.vector -> {data : Word8Vector.vector, dictProp : Word8.word}
```

`compress opts data` compresses `data` into a complete LZMA2 stream terminated by `0x00`, returning `{data, dictProp}`.

**Example** `let val {data, dictProp} = compress defaultEncodeOptions (Byte.stringToBytes "lzma2 test lzma2 test") in decompress dictProp data = Byte.stringToBytes "lzma2 test lzma2 test" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compress.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-compress.dictprop"></a>`dictProp` | `Word8.word` |  |

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8.word -> Word8Vector.vector -> Word8Vector.vector
```

`decompress dictProp data` decompresses an LZMA2 stream under `defaultDecodeOptions dictProp`.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith opts data` decompresses an LZMA2 stream under explicit `opts`.

### <a name="val-decompressslice"></a>`decompressSlice`

```sml
val decompressSlice :
  decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
```

`decompressSlice opts sl` decompresses one LZMA2 stream from `sl`, returning `{data, consumed}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressslice.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompressslice.consumed"></a>`consumed` | `int` |  |

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : decode_options -> inflater
```

`newInflater opts` allocates a constant-memory streaming LZMA2 decoder, checking `maxDictSize` BEFORE allocation.

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk :
  inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted bytes, consumed input, and completion flag.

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

`inflateInto (inf, sl, emit)` streams decoded slices directly to `emit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflateinto.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflateinto.finished"></a>`finished` | `bool` |  |

### <a name="val-finishinflate"></a>`finishInflate`

```sml
val finishInflate : inflater -> unit
```

`finishInflate inf` asserts that `inf` reached the `0x00` end-of-payload marker cleanly.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns input/output byte counts and completion flag of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : encode_options -> deflater * Word8.word
```

`newDeflater opts` allocates a constant-memory streaming LZMA2 encoder and returns `(def, dictProp)`.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns completed LZMA2 chunks.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes buffered bytes, emits the `0x00` terminator, and seals `def`.

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns input/output byte counts and completion flag of `def`.

---

<sub>Generated by runedoc from lib/compress/lzma2\_sig.sml; do not edit.</sub>
