# signature PULL_BUF

[I/O](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **PULL_BUF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/io/pull\_buf\_sig.sml](../../../../lib/io/pull_buf_sig.sml) |

## Synopsis

```sml
signature PULL_BUF
structure PullBuf :> PULL_BUF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PullBuf`](../str/PullBuf.md) | 1-byte-chunk-invariant incremental byte pull buffer for streaming parsers and archive readers. | [lib/io/pull\_buf.sml](../../../../lib/io/pull_buf.sml) |

1-byte-chunk-invariant incremental byte pull buffer for streaming parsers
and archive readers.

## Interface

<pre>
signature PULL_BUF =
sig
  type <a href="#type-t">t</a>
  exception <a href="#exn-unexpectedeof">UnexpectedEof</a> of {<a href="#fld-unexpectedeof.wanted">wanted</a> : int, <a href="#fld-unexpectedeof.got">got</a> : int}
  exception <a href="#exn-streamlimitexceeded">StreamLimitExceeded</a> of {<a href="#fld-streamlimitexceeded.limit">limit</a> : IntInf.int}
  val <a href="#val-fromchunks">fromChunks</a> : {
    <a href="#fld-fromchunks.nextchunk">nextChunk</a> : unit -&gt; Word8VectorSlice.slice option,
    <a href="#fld-fromchunks.maxbytes">maxBytes</a> : IntInf.int option
  } -&gt; t
  val <a href="#val-frombytes">fromBytes</a> : Word8Vector.vector -&gt; t
  val <a href="#val-frominstream">fromInstream</a> : {
    <a href="#fld-frominstream.instream">instream</a> : BinIO.instream,
    <a href="#fld-frominstream.chunksize">chunkSize</a> : int,
    <a href="#fld-frominstream.maxbytes">maxBytes</a> : IntInf.int option
  } -&gt; t
  val <a href="#val-available">available</a> : t -&gt; int
  val <a href="#val-iseof">isEof</a> : t -&gt; bool
  val <a href="#val-totalread">totalRead</a> : t -&gt; IntInf.int
  val <a href="#val-ensure">ensure</a> : t * int -&gt; int
  val <a href="#val-peekbyte">peekByte</a> : t * int -&gt; Word8.word option
  val <a href="#val-takeexact">takeExact</a> : t * int -&gt; Word8Vector.vector
  val <a href="#val-takeupto">takeUpTo</a> : t * int -&gt; Word8Vector.vector
  val <a href="#val-drop">drop</a> : t * IntInf.int -&gt; IntInf.int
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

A mutable incremental byte pull buffer.

### <a name="exn-unexpectedeof"></a>`UnexpectedEof`

```sml
exception UnexpectedEof of {wanted : int, got : int}
```

Raised when [`takeExact`](#val-takeexact) reaches end-of-stream with fewer than requested bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unexpectedeof.wanted"></a>`wanted` | `int` |  |
| <a name="fld-unexpectedeof.got"></a>`got` | `int` |  |

### <a name="exn-streamlimitexceeded"></a>`StreamLimitExceeded`

```sml
exception StreamLimitExceeded of {limit : IntInf.int}
```

Raised when total bytes read would exceed a configured `maxBytes` cap.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streamlimitexceeded.limit"></a>`limit` | `IntInf.int` |  |

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : {
  nextChunk : unit -> Word8VectorSlice.slice option,
  maxBytes : IntInf.int option
} -> t
```

`fromChunks {nextChunk, maxBytes}` creates a pull buffer reading slices from `nextChunk`, capped at `maxBytes` if `SOME`.

**Example** `let val done = ref false val pb = PullBuf.fromChunks {nextChunk = fn () => if !done then NONE else (done := true; SOME (Word8VectorSlice.full (Byte.stringToBytes "ab"))), maxBytes = NONE} in Word8Vector.length (PullBuf.takeExact (pb, 2)) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromchunks.nextchunk"></a>`nextChunk` | `unit -> Word8VectorSlice.slice option` |  |
| <a name="fld-fromchunks.maxbytes"></a>`maxBytes` | `IntInf.int option` |  |

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : Word8Vector.vector -> t
```

`fromBytes v` wraps byte vector `v` as a pull buffer.

### <a name="val-frominstream"></a>`fromInstream`

```sml
val fromInstream : {
  instream : BinIO.instream,
  chunkSize : int,
  maxBytes : IntInf.int option
} -> t
```

`fromInstream {instream, chunkSize, maxBytes}` wraps [`BinIO.instream`](../../basis/sig/IMPERATIVE_IO.md#type-instream) as a pull buffer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frominstream.instream"></a>`instream` | `BinIO.instream` |  |
| <a name="fld-frominstream.chunksize"></a>`chunkSize` | `int` |  |
| <a name="fld-frominstream.maxbytes"></a>`maxBytes` | `IntInf.int option` |  |

### <a name="val-available"></a>`available`

```sml
val available : t -> int
```

`available pb` returns the number of currently buffered unread bytes.

### <a name="val-iseof"></a>`isEof`

```sml
val isEof : t -> bool
```

`isEof pb` returns `true` iff no unread bytes remain and the source has ended.

### <a name="val-totalread"></a>`totalRead`

```sml
val totalRead : t -> IntInf.int
```

`totalRead pb` returns total bytes consumed from `pb` so far.

### <a name="val-ensure"></a>`ensure`

```sml
val ensure : t * int -> int
```

`ensure (pb, n)` pulls chunks until at least `n` bytes are buffered or EOF is reached; returns actual buffered count.

### <a name="val-peekbyte"></a>`peekByte`

```sml
val peekByte : t * int -> Word8.word option
```

`peekByte (pb, i)` peeks at buffered byte `i` (`0`\-based), pulling chunks if needed, or `NONE` at EOF.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0`.

### <a name="val-takeexact"></a>`takeExact`

```sml
val takeExact : t * int -> Word8Vector.vector
```

`takeExact (pb, n)` consumes and returns exactly `n` bytes.

**Raises** [`UnexpectedEof`](#exn-unexpectedeof) if fewer than `n` bytes remain; [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-takeupto"></a>`takeUpTo`

```sml
val takeUpTo : t * int -> Word8Vector.vector
```

`takeUpTo (pb, n)` consumes and returns up to `n` bytes (`0` bytes only at EOF).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-drop"></a>`drop`

```sml
val drop : t * IntInf.int -> IntInf.int
```

`drop (pb, n)` skips up to `n` bytes and returns the number of bytes actually skipped.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

---

<sub>Generated by runedoc from lib/io/pull\_buf\_sig.sml; do not edit.</sub>
