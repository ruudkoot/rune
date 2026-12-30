# signature BCJ

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **BCJ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/compress/bcj\_sig.sml](../../../../lib/compress/bcj_sig.sml) |

## Synopsis

```sml
signature BCJ
structure Bcj :> BCJ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bcj`](../str/Bcj.md) | Pure Standard ML reversible pre-compression executable and signal filters (7z and XZ BCJ x86/ARM/ARMThumb/ARM64/PPC/SPARC/IA64/RISC-V, Delta, Swap2/Swap4, and 4-stream BCJ2) (docs/plans/lib/7zip.md, M3). | [lib/compress/bcj.sml](../../../../lib/compress/bcj.sml) |

Pure Standard ML reversible pre-compression executable and signal filters.

Covers 7z and XZ BCJ (x86, ARM, ARMThumb, ARM64, PowerPC, SPARC, IA64,
RISC-V), Delta, Swap2/Swap4, and 4-stream BCJ2.

## Contents

[4-Stream BCJ2 (7z Method \`03 03 01 1B\`)](#4-stream-bcj2-7z-method-03-03-01-1b)

## Interface

<pre>
signature BCJ =
sig
  datatype <a href="#type-filter">filter</a> =
      <a href="#con-x86">X86</a>
    | <a href="#con-arm">Arm</a>
    | <a href="#con-armthumb">ArmThumb</a>
    | <a href="#con-arm64">Arm64</a>
    | <a href="#con-powerpc">PowerPc</a>
    | <a href="#con-sparc">Sparc</a>
    | <a href="#con-ia64">Ia64</a>
    | <a href="#con-riscv">RiscV</a>
    | <a href="#con-delta">Delta</a> of int
    | <a href="#con-swap2">Swap2</a>
    | <a href="#con-swap4">Swap4</a>
  type <a href="#type-state">state</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  val <a href="#val-encode">encode</a> : filter * Word32.word -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decode">decode</a> : filter * Word32.word -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-newencoder">newEncoder</a> : filter * Word32.word -&gt; state
  val <a href="#val-newdecoder">newDecoder</a> : filter * Word32.word -&gt; state
  val <a href="#val-processchunk">processChunk</a> : state * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finish">finish</a> : state -&gt; Word8Vector.vector
  val <a href="#val-statestats">stateStats</a> : state -&gt; stats
  type <a href="#type-bcj2_streams">bcj2_streams</a> = {
    <a href="#fld-bcj2_streams.main">main</a> : Word8Vector.vector,
    <a href="#fld-bcj2_streams.call">call</a> : Word8Vector.vector,
    <a href="#fld-bcj2_streams.jump">jump</a> : Word8Vector.vector,
    <a href="#fld-bcj2_streams.range">range</a> : Word8Vector.vector
  }
  val <a href="#val-encodebcj2">encodeBcj2</a> : Word8Vector.vector -&gt; bcj2_streams
  val <a href="#val-decodebcj2">decodeBcj2</a> : {
    <a href="#fld-decodebcj2.streams">streams</a> : bcj2_streams,
    <a href="#fld-decodebcj2.outsize">outSize</a> : IntInf.int,
    <a href="#fld-decodebcj2.maxoutput">maxOutput</a> : IntInf.int option
  } -&gt; Word8Vector.vector
end
</pre>

### <a name="type-filter"></a>`filter`

```sml
datatype filter =
    X86
  | Arm
  | ArmThumb
  | Arm64
  | PowerPc
  | Sparc
  | Ia64
  | RiscV
  | Delta of int
  | Swap2
  | Swap4
```

Single-stream reversible pre-compression filter identifier.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-x86"></a>`X86` |  | 7z 03 03 01 03: x86 E8/E9 CALL/JMP filter |
| <a name="con-arm"></a>`Arm` |  | 7z 03 03 05 01: ARM 32-bit LE BL filter |
| <a name="con-armthumb"></a>`ArmThumb` |  | 7z 03 03 07 01: ARM Thumb-2 BL filter |
| <a name="con-arm64"></a>`Arm64` |  | 7z 0A: AArch64 BL/ADRP filter |
| <a name="con-powerpc"></a>`PowerPc` |  | 7z 03 03 02 05: PowerPC BE branch filter |
| <a name="con-sparc"></a>`Sparc` |  | 7z 03 03 08 05: SPARC BE CALL filter |
| <a name="con-ia64"></a>`Ia64` |  | 7z 03 03 04 01: Itanium 16-byte bundle branch filter |
| <a name="con-riscv"></a>`RiscV` |  | 7z 0B: RISC-V JAL/AUIPC filter |
| <a name="con-delta"></a>`Delta` | `int` | 7z 03: byte delta filter, distance 1..256 |
| <a name="con-swap2"></a>`Swap2` |  | 7z 02 03 02: 16-bit byte-order swap |
| <a name="con-swap4"></a>`Swap4` |  | 7z 02 03 04: 32-bit byte-order swap |

### <a name="type-state"></a>`state`

```sml
type state
```

Mutable streaming state for single-stream filters.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming BCJ filter.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="val-encode"></a>`encode`

```sml
val encode : filter * Word32.word -> Word8Vector.vector -> Word8Vector.vector
```

`encode (f, startOffset) data` applies forward filter `f` starting at virtual offset `startOffset`.

**Example** `decode (Delta 4, 0w0) (encode (Delta 4, 0w0) (Byte.stringToBytes "0123456789abcdef")) = Byte.stringToBytes "0123456789abcdef"`

### <a name="val-decode"></a>`decode`

```sml
val decode : filter * Word32.word -> Word8Vector.vector -> Word8Vector.vector
```

`decode (f, startOffset) data` applies inverse filter `f` starting at virtual offset `startOffset`.

**Example** `decode (Swap4, 0w0) (encode (Swap4, 0w0) (Byte.stringToBytes "ABCDEFGH12")) = Byte.stringToBytes "ABCDEFGH12"`

### <a name="val-newencoder"></a>`newEncoder`

```sml
val newEncoder : filter * Word32.word -> state
```

`newEncoder (f, startOffset)` allocates a streaming forward filter state.

### <a name="val-newdecoder"></a>`newDecoder`

```sml
val newDecoder : filter * Word32.word -> state
```

`newDecoder (f, startOffset)` allocates a streaming inverse filter state.

### <a name="val-processchunk"></a>`processChunk`

```sml
val processChunk : state * Word8VectorSlice.slice -> Word8Vector.vector
```

`processChunk (st, sl)` filters slice `sl`, holding any incomplete trailing instruction bytes in `st`.

### <a name="val-finish"></a>`finish`

```sml
val finish : state -> Word8Vector.vector
```

`finish st` flushes any trailing unaligned bytes buffered in `st`.

### <a name="val-statestats"></a>`stateStats`

```sml
val stateStats : state -> stats
```

`stateStats st` returns total input/output byte counts and completion status of `st`.

## 4-Stream BCJ2 (7z Method \`03 03 01 1B\`)

### <a name="type-bcj2_streams"></a>`bcj2_streams`

```sml
type bcj2_streams = {
  main : Word8Vector.vector,
  call : Word8Vector.vector,
  jump : Word8Vector.vector,
  range : Word8Vector.vector
}
```

Four constituent streams of a BCJ2-encoded x86 binary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bcj2_streams.main"></a>`main` | `Word8Vector.vector` |  |
| <a name="fld-bcj2_streams.call"></a>`call` | `Word8Vector.vector` |  |
| <a name="fld-bcj2_streams.jump"></a>`jump` | `Word8Vector.vector` |  |
| <a name="fld-bcj2_streams.range"></a>`range` | `Word8Vector.vector` |  |

### <a name="val-encodebcj2"></a>`encodeBcj2`

```sml
val encodeBcj2 : Word8Vector.vector -> bcj2_streams
```

`encodeBcj2 data` splits x86 binary `data` into 4 BCJ2 streams (`main`, `call`, `jump`, `range`).

**Example** `let val raw = Byte.stringToBytes "\232\016\000\000\000\144\233\032\000\000\000\195" in decodeBcj2 {streams = encodeBcj2 raw, outSize = IntInf.fromInt (Word8Vector.length raw), maxOutput = SOME (IntInf.fromInt 1024)} = raw end`

### <a name="val-decodebcj2"></a>`decodeBcj2`

```sml
val decodeBcj2 : {
  streams : bcj2_streams,
  outSize : IntInf.int,
  maxOutput : IntInf.int option
} -> Word8Vector.vector
```

`decodeBcj2 {streams, outSize, maxOutput}` reassembles a 4-stream BCJ2 payload to exact `outSize` bytes.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on `"OUTPUT-LIMIT"`, `"TRUNCATED"`, or malformed BCJ2 streams.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodebcj2.streams"></a>`streams` | `bcj2_streams` |  |
| <a name="fld-decodebcj2.outsize"></a>`outSize` | `IntInf.int` |  |
| <a name="fld-decodebcj2.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |

---

<sub>Generated by runedoc from lib/compress/bcj\_sig.sml; do not edit.</sub>
