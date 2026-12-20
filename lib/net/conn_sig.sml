(* Connections of stream sockets -- TCP's (`Tcp`) and the file system's
   (`UnixSocket`) -- and the listeners that accept them: reading into a slice
   in place, writing some or all of what is given, half-closing, deadlines
   and options.

   Each operation waits, if it must, until it is done, its deadline passes
   (`NetDeadline`; `NetError.TimedOut`) or the connection fails, and then
   the system no longer holds its buffer. A connection keeps its reading
   and its writing apart: one reader and one writer may use it at once;
   `close` ends both. A closed connection raises `NetError.Closed` and never
   reaches a descriptor the system has given to another socket since.

   Area: Networking and protocols

   See also: `TCP`, `UNIX_SOCKET`, `NET_STREAM`, `NET_LOOP` *)
signature NET_CONN =
sig
  (* A connection. *)
  type conn

  (* A listener: one socket, or several that accept together (`Tcp.listenAny`). *)
  type listener

  (* `accept l` is the next connection made to `l`, waiting for one.

     Raises: `NetError.Error` with `TooManyOpen` where the program has no
     descriptor left, and `Closed` once `l` is closed. *)
  val accept : listener -> conn

  (* `accept' (l, deadline)` is `accept` that waits no later than `deadline`. *)
  val accept' : listener * NetDeadline.t -> conn

  (* `listenerAddresses l` is the addresses `l` listens on. *)
  val listenerAddresses : listener -> SockAddr.t list

  (* `closeListener l` closes `l`; again, it does nothing. *)
  val closeListener : listener -> unit

  (* `read (c, slice)` reads at least one byte into `slice` in place: how
     many, 0 at the end of the stream (and for an empty slice). *)
  val read : conn * Word8ArraySlice.slice -> int

  (* `readVec (c, n)` is at most `n` bytes read; empty at the end. *)
  val readVec : conn * int -> Word8Vector.vector

  (* `readExactly (c, slice)` fills all of `slice`.

     Raises: `NetError.Error` with `UnexpectedEnd` where the stream ends
     first. *)
  val readExactly : conn * Word8ArraySlice.slice -> unit

  (* `write (c, slices)` writes some of `slices`: how many bytes went. *)
  val write : conn * Word8VectorSlice.slice list -> int

  (* `writeArr (c, slice)` is `write` from an array's slice. *)
  val writeArr : conn * Word8ArraySlice.slice -> int

  (* `writeAll (c, slices)` writes all of the slices, in order, gathered
     into one call of the system where it can.

     Raises: `NetError.Error`, whose `transferred` says how much went. *)
  val writeAll : conn * Word8VectorSlice.slice list -> unit

  (* `writeString (c, text)` writes all of `text`. *)
  val writeString : conn * string -> unit

  (* `sendFile (c, {file, offset, length})` sends `length` bytes of `file`
     from `offset`: how many went, fewer only at the file's end.

     The system copies them itself where it can (Linux's sendfile); where it
     cannot, they are read and written. *)
  val sendFile : conn * {file : Posix.FileSys.file_desc, offset : Position.int, length : int} -> int

  (* `shutdownWrite c` sends the end of the stream; reading goes on. *)
  val shutdownWrite : conn -> unit

  (* `close c` closes `c`; again, it does nothing. *)
  val close : conn -> unit

  (* `abort c` resets the connection: no linger, then close. *)
  val abort : conn -> unit

  (* `isClosed c` is whether `c` has been closed. *)
  val isClosed : conn -> bool

  (* `localAddr c` is the address of this end. *)
  val localAddr : conn -> SockAddr.t

  (* `peerAddr c` is the address of the other end. *)
  val peerAddr : conn -> SockAddr.t

  (* `getReadDeadline c` is the current read deadline on `c`. *)
  val getReadDeadline : conn -> NetDeadline.t

  (* `getWriteDeadline c` is the current write deadline on `c`. *)
  val getWriteDeadline : conn -> NetDeadline.t

  (* `setReadDeadline (c, d)` sets the deadline of every read until it is
     set again. *)
  val setReadDeadline : conn * NetDeadline.t -> unit

  (* `setWriteDeadline (c, d)` sets the deadline of every write. *)
  val setWriteDeadline : conn * NetDeadline.t -> unit

  (* `setDeadline (c, d)` sets both. *)
  val setDeadline : conn * NetDeadline.t -> unit

  (* `get (c, k)` is the value of the option `k` on `c`. *)
  val get : conn * 'a SockOpt.key -> 'a

  (* `set (c, k, v)` sets it. *)
  val set : conn * 'a SockOpt.key * 'a -> unit

  (* `getListener (l, k)` is the value of `k` on the first socket of `l`. *)
  val getListener : listener * 'a SockOpt.key -> 'a

  (* `toStream c` is `c` as a stream of bytes. *)
  val toStream : conn -> NetStream.stream
end
