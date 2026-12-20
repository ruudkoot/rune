# signature NET_CONN

[Networking](../README.md) &rsaquo; Networking and protocols &rsaquo; **NET_CONN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/net/conn\_sig.sml](../../../../lib/net/conn_sig.sml) |

## Synopsis

```sml
signature NET_CONN
structure NetConn :> NET_CONN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NetConn`](../str/NetConn.md) |  | [lib/net/conn.sml](../../../../lib/net/conn.sml) |

Connections of stream sockets -- TCP's ([`Tcp`](../str/Tcp.md)) and the file system's
([`UnixSocket`](../str/UnixSocket.md)) -- and the listeners that accept them: reading into a slice
in place, writing some or all of what is given, half-closing, deadlines
and options.

Each operation waits, if it must, until it is done, its deadline passes
([`NetDeadline`](../str/NetDeadline.md); [`NetError.TimedOut`](../sig/NET_ERROR.md#con-timedout)) or the connection fails, and then
the system no longer holds its buffer. A connection keeps its reading
and its writing apart: one reader and one writer may use it at once;
[`close`](#val-close) ends both. A closed connection raises [`NetError.Closed`](../sig/NET_ERROR.md#con-closed) and never
reaches a descriptor the system has given to another socket since.

## Interface

<pre>
signature NET_CONN =
sig
  type <a href="#type-conn">conn</a>
  type <a href="#type-listener">listener</a>
  val <a href="#val-accept">accept</a> : listener -&gt; conn
  val <a href="#val-accept-prime">accept'</a> : listener * NetDeadline.t -&gt; conn
  val <a href="#val-listeneraddresses">listenerAddresses</a> : listener -&gt; SockAddr.t list
  val <a href="#val-closelistener">closeListener</a> : listener -&gt; unit
  val <a href="#val-read">read</a> : conn * Word8ArraySlice.slice -&gt; int
  val <a href="#val-readvec">readVec</a> : conn * int -&gt; Word8Vector.vector
  val <a href="#val-readexactly">readExactly</a> : conn * Word8ArraySlice.slice -&gt; unit
  val <a href="#val-write">write</a> : conn * Word8VectorSlice.slice list -&gt; int
  val <a href="#val-writearr">writeArr</a> : conn * Word8ArraySlice.slice -&gt; int
  val <a href="#val-writeall">writeAll</a> : conn * Word8VectorSlice.slice list -&gt; unit
  val <a href="#val-writestring">writeString</a> : conn * string -&gt; unit
  val <a href="#val-sendfile">sendFile</a> : conn * {<a href="#fld-sendfile.file">file</a> : Posix.FileSys.file_desc, <a href="#fld-sendfile.offset">offset</a> : Position.int, <a href="#fld-sendfile.length">length</a> : int} -&gt; int
  val <a href="#val-shutdownwrite">shutdownWrite</a> : conn -&gt; unit
  val <a href="#val-close">close</a> : conn -&gt; unit
  val <a href="#val-abort">abort</a> : conn -&gt; unit
  val <a href="#val-isclosed">isClosed</a> : conn -&gt; bool
  val <a href="#val-localaddr">localAddr</a> : conn -&gt; SockAddr.t
  val <a href="#val-peeraddr">peerAddr</a> : conn -&gt; SockAddr.t
  val <a href="#val-getreaddeadline">getReadDeadline</a> : conn -&gt; NetDeadline.t
  val <a href="#val-getwritedeadline">getWriteDeadline</a> : conn -&gt; NetDeadline.t
  val <a href="#val-setreaddeadline">setReadDeadline</a> : conn * NetDeadline.t -&gt; unit
  val <a href="#val-setwritedeadline">setWriteDeadline</a> : conn * NetDeadline.t -&gt; unit
  val <a href="#val-setdeadline">setDeadline</a> : conn * NetDeadline.t -&gt; unit
  val <a href="#val-get">get</a> : conn * 'a SockOpt.key -&gt; 'a
  val <a href="#val-set">set</a> : conn * 'a SockOpt.key * 'a -&gt; unit
  val <a href="#val-getlistener">getListener</a> : listener * 'a SockOpt.key -&gt; 'a
  val <a href="#val-tostream">toStream</a> : conn -&gt; NetStream.stream
end
</pre>

### <a name="type-conn"></a>`conn`

```sml
type conn
```

A connection.

### <a name="type-listener"></a>`listener`

```sml
type listener
```

A listener: one socket, or several that accept together ([`Tcp.listenAny`](../sig/TCP.md#val-listenany)).

### <a name="val-accept"></a>`accept`

```sml
val accept : listener -> conn
```

`accept l` is the next connection made to `l`, waiting for one.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with `TooManyOpen` where the program has no
descriptor left, and `Closed` once `l` is closed.

### <a name="val-accept-prime"></a>`accept'`

```sml
val accept' : listener * NetDeadline.t -> conn
```

`accept' (l, deadline)` is [`accept`](#val-accept) that waits no later than `deadline`.

### <a name="val-listeneraddresses"></a>`listenerAddresses`

```sml
val listenerAddresses : listener -> SockAddr.t list
```

`listenerAddresses l` is the addresses `l` listens on.

### <a name="val-closelistener"></a>`closeListener`

```sml
val closeListener : listener -> unit
```

`closeListener l` closes `l`; again, it does nothing.

### <a name="val-read"></a>`read`

```sml
val read : conn * Word8ArraySlice.slice -> int
```

`read (c, slice)` reads at least one byte into `slice` in place: how
many, 0 at the end of the stream (and for an empty slice).

### <a name="val-readvec"></a>`readVec`

```sml
val readVec : conn * int -> Word8Vector.vector
```

`readVec (c, n)` is at most `n` bytes read; empty at the end.

### <a name="val-readexactly"></a>`readExactly`

```sml
val readExactly : conn * Word8ArraySlice.slice -> unit
```

`readExactly (c, slice)` fills all of `slice`.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with `UnexpectedEnd` where the stream ends
first.

### <a name="val-write"></a>`write`

```sml
val write : conn * Word8VectorSlice.slice list -> int
```

`write (c, slices)` writes some of `slices`: how many bytes went.

### <a name="val-writearr"></a>`writeArr`

```sml
val writeArr : conn * Word8ArraySlice.slice -> int
```

`writeArr (c, slice)` is [`write`](#val-write) from an array's slice.

### <a name="val-writeall"></a>`writeAll`

```sml
val writeAll : conn * Word8VectorSlice.slice list -> unit
```

`writeAll (c, slices)` writes all of the slices, in order, gathered
into one call of the system where it can.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error), whose `transferred` says how much went.

### <a name="val-writestring"></a>`writeString`

```sml
val writeString : conn * string -> unit
```

`writeString (c, text)` writes all of `text`.

### <a name="val-sendfile"></a>`sendFile`

```sml
val sendFile : conn * {file : Posix.FileSys.file_desc, offset : Position.int, length : int} -> int
```

`sendFile (c, {file, offset, length})` sends `length` bytes of `file`
from `offset`: how many went, fewer only at the file's end.

The system copies them itself where it can (Linux's sendfile); where it
cannot, they are read and written.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sendfile.file"></a>`file` | `Posix.FileSys.file_desc` |  |
| <a name="fld-sendfile.offset"></a>`offset` | `Position.int` |  |
| <a name="fld-sendfile.length"></a>`length` | `int` |  |

### <a name="val-shutdownwrite"></a>`shutdownWrite`

```sml
val shutdownWrite : conn -> unit
```

`shutdownWrite c` sends the end of the stream; reading goes on.

### <a name="val-close"></a>`close`

```sml
val close : conn -> unit
```

`close c` closes `c`; again, it does nothing.

### <a name="val-abort"></a>`abort`

```sml
val abort : conn -> unit
```

`abort c` resets the connection: no linger, then close.

### <a name="val-isclosed"></a>`isClosed`

```sml
val isClosed : conn -> bool
```

`isClosed c` is whether `c` has been closed.

### <a name="val-localaddr"></a>`localAddr`

```sml
val localAddr : conn -> SockAddr.t
```

`localAddr c` is the address of this end.

### <a name="val-peeraddr"></a>`peerAddr`

```sml
val peerAddr : conn -> SockAddr.t
```

`peerAddr c` is the address of the other end.

### <a name="val-getreaddeadline"></a>`getReadDeadline`

```sml
val getReadDeadline : conn -> NetDeadline.t
```

`getReadDeadline c` is the current read deadline on `c`.

### <a name="val-getwritedeadline"></a>`getWriteDeadline`

```sml
val getWriteDeadline : conn -> NetDeadline.t
```

`getWriteDeadline c` is the current write deadline on `c`.

### <a name="val-setreaddeadline"></a>`setReadDeadline`

```sml
val setReadDeadline : conn * NetDeadline.t -> unit
```

`setReadDeadline (c, d)` sets the deadline of every read until it is
set again.

### <a name="val-setwritedeadline"></a>`setWriteDeadline`

```sml
val setWriteDeadline : conn * NetDeadline.t -> unit
```

`setWriteDeadline (c, d)` sets the deadline of every write.

### <a name="val-setdeadline"></a>`setDeadline`

```sml
val setDeadline : conn * NetDeadline.t -> unit
```

`setDeadline (c, d)` sets both.

### <a name="val-get"></a>`get`

```sml
val get : conn * 'a SockOpt.key -> 'a
```

`get (c, k)` is the value of the option `k` on `c`.

### <a name="val-set"></a>`set`

```sml
val set : conn * 'a SockOpt.key * 'a -> unit
```

`set (c, k, v)` sets it.

### <a name="val-getlistener"></a>`getListener`

```sml
val getListener : listener * 'a SockOpt.key -> 'a
```

`getListener (l, k)` is the value of `k` on the first socket of `l`.

### <a name="val-tostream"></a>`toStream`

```sml
val toStream : conn -> NetStream.stream
```

`toStream c` is `c` as a stream of bytes.

## See also

[`TCP`](../sig/TCP.md), [`UNIX_SOCKET`](../sig/UNIX_SOCKET.md), [`NET_STREAM`](../sig/NET_STREAM.md), [`NET_LOOP`](../sig/NET_LOOP.md)

---

<sub>Generated by runedoc from lib/net/conn\_sig.sml; do not edit.</sub>
