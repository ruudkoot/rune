# signature NET_STREAM

[Networking](../README.md) &rsaquo; Networking and protocols &rsaquo; **NET_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/net/stream\_sig.sml](../../../../lib/net/stream_sig.sml) |

## Synopsis

```sml
signature NET_STREAM
structure NetStream :> NET_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NetStream`](../str/NetStream.md) |  | [lib/net/stream.sml](../../../../lib/net/stream.sml) |

Streams of bytes as values: a connection's two directions behind
functions, so that what reads and writes bytes -- a protocol, a log, a
count -- is written once for TCP, a Unix socket, a future TLS session or
a test's script (docs/plans/lib/net.md, D11). A read waits until there is
a byte, the end of the stream (0) or the read deadline; a write moves
some of what it is given.

[`Reader`](#str-reader) reads lines, delimited runs and counts with a limit on what it
holds, which is how a protocol keeps a peer from making it hold too much.
[`toBinIO`](#val-tobinio) and [`toTextIO`](#val-totextio) make the Basis's streams of a stream.

## Interface

<pre>
signature NET_STREAM =
sig
  type <a href="#type-stream">stream</a>
  val <a href="#val-make">make</a> : {<a href="#fld-make.name">name</a> : string,
              <a href="#fld-make.read">read</a> : Word8ArraySlice.slice -&gt; int,
              <a href="#fld-make.write">write</a> : Word8VectorSlice.slice list -&gt; int,
              <a href="#fld-make.shutdownwrite">shutdownWrite</a> : unit -&gt; unit,
              <a href="#fld-make.close">close</a> : unit -&gt; unit,
              <a href="#fld-make.setreaddeadline">setReadDeadline</a> : NetDeadline.t -&gt; unit,
              <a href="#fld-make.setwritedeadline">setWriteDeadline</a> : NetDeadline.t -&gt; unit} -&gt; stream
  val <a href="#val-name">name</a> : stream -&gt; string
  val <a href="#val-read">read</a> : stream * Word8ArraySlice.slice -&gt; int
  val <a href="#val-readexactly">readExactly</a> : stream * Word8ArraySlice.slice -&gt; unit
  val <a href="#val-readall">readAll</a> : {<a href="#fld-readall.maxbytes">maxBytes</a> : int} -&gt; stream -&gt; Word8Vector.vector
  val <a href="#val-write">write</a> : stream * Word8VectorSlice.slice list -&gt; int
  val <a href="#val-writeall">writeAll</a> : stream * Word8VectorSlice.slice list -&gt; unit
  val <a href="#val-writestring">writeString</a> : stream * string -&gt; unit
  val <a href="#val-shutdownwrite">shutdownWrite</a> : stream -&gt; unit
  val <a href="#val-close">close</a> : stream -&gt; unit
  val <a href="#val-setreaddeadline">setReadDeadline</a> : stream * NetDeadline.t -&gt; unit
  val <a href="#val-setwritedeadline">setWriteDeadline</a> : stream * NetDeadline.t -&gt; unit
  val <a href="#val-limit">limit</a> : stream * Position.int -&gt; stream
  val <a href="#val-copy">copy</a> : stream * stream -&gt; Position.int
  val <a href="#val-scripted">scripted</a> : Word8Vector.vector list -&gt; stream * (unit -&gt; Word8Vector.vector)
  structure <a href="#str-reader">Reader</a> :
  sig
    type <a href="#type-reader.reader">reader</a>
    val <a href="#val-reader.new">new</a> : stream * int -&gt; reader
    val <a href="#val-reader.read">read</a> : reader * Word8ArraySlice.slice -&gt; int
    val <a href="#val-reader.line">line</a> : reader * int -&gt; string option
    val <a href="#val-reader.until">until</a> : reader * Word8Vector.vector * int -&gt; Word8Vector.vector option
    val <a href="#val-reader.exactly">exactly</a> : reader * int -&gt; Word8Vector.vector
    val <a href="#val-reader.peek">peek</a> : reader * int -&gt; Word8Vector.vector
    val <a href="#val-reader.buffered">buffered</a> : reader -&gt; int
    val <a href="#val-reader.rest">rest</a> : reader -&gt; stream
  end
  structure <a href="#str-writer">Writer</a> :
  sig
    type <a href="#type-writer.writer">writer</a>
    val <a href="#val-writer.new">new</a> : stream * int -&gt; writer
    val <a href="#val-writer.write">write</a> : writer * Word8VectorSlice.slice -&gt; unit
    val <a href="#val-writer.writestring">writeString</a> : writer * string -&gt; unit
    val <a href="#val-writer.flush">flush</a> : writer -&gt; unit
    val <a href="#val-writer.buffered">buffered</a> : writer -&gt; int
  end
  val <a href="#val-tobinio">toBinIO</a> : stream -&gt; BinIO.instream * BinIO.outstream
  val <a href="#val-totextio">toTextIO</a> : stream -&gt; TextIO.instream * TextIO.outstream
end
</pre>

### <a name="type-stream"></a>`stream`

```sml
type stream
```

A stream of bytes, both ways.

### <a name="val-make"></a>`make`

```sml
val make : {name : string,
            read : Word8ArraySlice.slice -> int,
            write : Word8VectorSlice.slice list -> int,
            shutdownWrite : unit -> unit,
            close : unit -> unit,
            setReadDeadline : NetDeadline.t -> unit,
            setWriteDeadline : NetDeadline.t -> unit} -> stream
```

`make {name, read, write, shutdownWrite, close, setReadDeadline, setWriteDeadline}` is the stream of the functions.

`read` fills some of a slice (0 at the end), `write` sends some of the
slices in order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.name"></a>`name` | `string` |  |
| <a name="fld-make.read"></a>`read` | `Word8ArraySlice.slice -> int` |  |
| <a name="fld-make.write"></a>`write` | `Word8VectorSlice.slice list -> int` |  |
| <a name="fld-make.shutdownwrite"></a>`shutdownWrite` | `unit -> unit` |  |
| <a name="fld-make.close"></a>`close` | `unit -> unit` |  |
| <a name="fld-make.setreaddeadline"></a>`setReadDeadline` | `NetDeadline.t -> unit` |  |
| <a name="fld-make.setwritedeadline"></a>`setWriteDeadline` | `NetDeadline.t -> unit` |  |

### <a name="val-name"></a>`name`

```sml
val name : stream -> string
```

`name s` is the stream's name, for messages.

### <a name="val-read"></a>`read`

```sml
val read : stream * Word8ArraySlice.slice -> int
```

`read (s, slice)` reads at least one byte into `slice`, or 0 at the end;
an empty slice reads nothing.

### <a name="val-readexactly"></a>`readExactly`

```sml
val readExactly : stream * Word8ArraySlice.slice -> unit
```

`readExactly (s, slice)` fills all of `slice`.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with `UnexpectedEnd` where the stream ends
first.

### <a name="val-readall"></a>`readAll`

```sml
val readAll : {maxBytes : int} -> stream -> Word8Vector.vector
```

`readAll {maxBytes} s` reads everything until the end of `s`, up to `maxBytes` bytes.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with [`NetError.LimitExceeded`](../sig/NET_ERROR.md#con-limitexceeded) if more than `maxBytes` bytes arrive before end of stream, or [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxBytes < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readall.maxbytes"></a>`maxBytes` | `int` |  |

### <a name="val-write"></a>`write`

```sml
val write : stream * Word8VectorSlice.slice list -> int
```

`write (s, slices)` writes some of the slices, in order: how many bytes.

### <a name="val-writeall"></a>`writeAll`

```sml
val writeAll : stream * Word8VectorSlice.slice list -> unit
```

`writeAll (s, slices)` writes all of them.

### <a name="val-writestring"></a>`writeString`

```sml
val writeString : stream * string -> unit
```

`writeString (s, text)` writes all of `text`.

### <a name="val-shutdownwrite"></a>`shutdownWrite`

```sml
val shutdownWrite : stream -> unit
```

`shutdownWrite s` ends what is written; reading goes on.

### <a name="val-close"></a>`close`

```sml
val close : stream -> unit
```

`close s` closes both ways.

### <a name="val-setreaddeadline"></a>`setReadDeadline`

```sml
val setReadDeadline : stream * NetDeadline.t -> unit
```

`setReadDeadline (s, d)` sets the deadline of the reads.

### <a name="val-setwritedeadline"></a>`setWriteDeadline`

```sml
val setWriteDeadline : stream * NetDeadline.t -> unit
```

`setWriteDeadline (s, d)` sets the deadline of the writes.

### <a name="val-limit"></a>`limit`

```sml
val limit : stream * Position.int -> stream
```

`limit (s, n)` is `s` read for at most `n` more bytes, then ended: a
body of a known length. Writes go to `s`.

### <a name="val-copy"></a>`copy`

```sml
val copy : stream * stream -> Position.int
```

`copy (from, to)` copies what `from` gives until its end: how many
bytes.

### <a name="val-scripted"></a>`scripted`

```sml
val scripted : Word8Vector.vector list -> stream * (unit -> Word8Vector.vector)
```

`scripted pieces` is a stream whose reads give the pieces, then the end,
and the function that gives what was written to it: a peer for a test.

A read gives at most one piece.

**Example** `let val (s, written) = scripted [Byte.stringToBytes "hi"] in writeString (s, "yo"); Byte.bytesToString (readAll {maxBytes = 1024} s) = "hi" andalso Byte.bytesToString (written ()) = "yo" end = true`

### <a name="str-reader"></a>`Reader`

Reading with a buffer that holds what came beyond what was asked for.

#### <a name="type-reader.reader"></a>`reader`

```sml
type reader
```

A reader of a stream.

#### <a name="val-reader.new"></a>`new`

```sml
val new : stream * int -> reader
```

`new (s, size)` is a reader of `s` that reads `size` bytes at a time.

#### <a name="val-reader.read"></a>`read`

```sml
val read : reader * Word8ArraySlice.slice -> int
```

`read (r, slice)` reads as [`NetStream.read`](#val-read) does, what is held first.

#### <a name="val-reader.line"></a>`line`

```sml
val line : reader * int -> string option
```

`line (r, max)` is the next line, without its LF or CRLF, or [`NONE`](../sig/NET_DEADLINE.md#val-never) at
the end; the last line need not end with LF.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) when `max` is negative, and [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with
`LimitExceeded` where no LF comes in `max` bytes.

**Example** `let val (s, _) = scripted [Byte.stringToBytes "a\r\nb"] val r = new (s, 8) in line (r, 80) = SOME "a" andalso line (r, 80) = SOME "b" andalso line (r, 80) = NONE end = true`

#### <a name="val-reader.until"></a>`until`

```sml
val until : reader * Word8Vector.vector * int -> Word8Vector.vector option
```

`until (r, delimiter, max)` is what comes before the next `delimiter`,
which is read and dropped, or [`NONE`](../sig/NET_DEADLINE.md#val-never) at the end.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) when `max` is negative, [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with
`LimitExceeded` where it does not come in `max` bytes, and
`UnexpectedEnd` where the stream ends after some bytes and before it.

#### <a name="val-reader.exactly"></a>`exactly`

```sml
val exactly : reader * int -> Word8Vector.vector
```

`exactly (r, n)` is the next `n` bytes.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with `UnexpectedEnd` where the stream ends
first.

#### <a name="val-reader.peek"></a>`peek`

```sml
val peek : reader * int -> Word8Vector.vector
```

`peek (r, n)` is up to `n` bytes that come next, read but not taken:
fewer only at the end.

#### <a name="val-reader.buffered"></a>`buffered`

```sml
val buffered : reader -> int
```

`buffered r` is how many bytes the reader holds.

#### <a name="val-reader.rest"></a>`rest`

```sml
val rest : reader -> stream
```

`rest r` is the rest of the stream, the bytes held first.

### <a name="str-writer"></a>`Writer`

Writing with a buffer, sent when full or flushed.

#### <a name="type-writer.writer"></a>`writer`

```sml
type writer
```

A writer to a stream.

#### <a name="val-writer.new"></a>`new`

```sml
val new : stream * int -> writer
```

`new (s, size)` buffers up to `size` bytes for `s`.

#### <a name="val-writer.write"></a>`write`

```sml
val write : writer * Word8VectorSlice.slice -> unit
```

`write (w, slice)` adds `slice` to what is sent.

#### <a name="val-writer.writestring"></a>`writeString`

```sml
val writeString : writer * string -> unit
```

`writeString (w, text)` adds `text`.

#### <a name="val-writer.flush"></a>`flush`

```sml
val flush : writer -> unit
```

`flush w` sends what is buffered.

#### <a name="val-writer.buffered"></a>`buffered`

```sml
val buffered : writer -> int
```

`buffered w` is how many bytes wait to be sent.

### <a name="val-tobinio"></a>`toBinIO`

```sml
val toBinIO : stream -> BinIO.instream * BinIO.outstream
```

`toBinIO s` is a stream of [`BinIO`](../../basis/str/BinIO.md) for each direction of `s`.

Closing the output ends what is written, closing the input closes `s`. A
failure arrives as [`IO.Io`](../../basis/sig/IO.md#exn-io) with [`NetError.Error`](../sig/NET_ERROR.md#exn-error) as its cause.

### <a name="val-totextio"></a>`toTextIO`

```sml
val toTextIO : stream -> TextIO.instream * TextIO.outstream
```

`toTextIO s` is the same for [`TextIO`](../../basis/str/TextIO.md): bytes as characters, with no
translation of lines.

## See also

[`NET_CONN`](../sig/NET_CONN.md), [`NET_ERROR`](../sig/NET_ERROR.md)

---

<sub>Generated by runedoc from lib/net/stream\_sig.sml; do not edit.</sub>
