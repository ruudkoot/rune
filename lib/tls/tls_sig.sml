(* Direct-style TLS 1.3 and TLS 1.2 client and server connections and listeners
   integrating seamlessly with `lib/net` (`NetStream`, `NetConn`, `Tcp`,
   `NetDeadline`, `NetResolver`, `SockOpt`).

   `clientStream`/`serverStream` layer TLS over any `NetStream.stream` (TCP,
   Unix sockets, HTTP `CONNECT` tunnels, STARTTLS, `NetStream.scripted`,
   `SimNet`), and `toStream` projects any TLS connection back to a
   `NetStream.stream` so higher-level protocols (`lib/http`) are written once
   over `NetStream.stream` (docs/plans/lib/net.md, D11).

   Area: Networking and protocols

   See also: `TLS_CONFIG`, `TLS_LOOP`, `TLS_ENGINE`, `NET_STREAM`, `TCP` *)
signature TLS =
sig
  (* A direct-style TLS client or server connection. *)
  type conn

  (* A TLS server listener accepting and upgrading incoming TCP connections. *)
  type listener

  (* ---- Stream & Connection Wrapping ---- *)

  (* `clientStream (cfg, {host, stream})` wraps `stream` as a TLS client connection (handshake runs on `handshake` or first I/O). *)
  val clientStream : TlsConfig.client_config * {host : string option, stream : NetStream.stream} -> conn

  (* `serverStream (cfg, stream)` wraps `stream` as a TLS server connection. *)
  val serverStream : TlsConfig.server_config * NetStream.stream -> conn

  (* `clientConn (cfg, {host, conn})` wraps an existing `NetConn.conn` as a TLS client connection. *)
  val clientConn : TlsConfig.client_config * {host : string option, conn : NetConn.conn} -> conn

  (* `serverConn (cfg, conn)` wraps an existing `NetConn.conn` as a TLS server connection. *)
  val serverConn : TlsConfig.server_config * NetConn.conn -> conn

  (* `toStream c` projects `c` as a `NetStream.stream` for `NetStream.Reader`/`Writer`, `BinIO`/`TextIO`, and `lib/http`. *)
  val toStream : conn -> NetStream.stream

  (* ---- Direct TCP Client & Server Convenience ---- *)

  (* `connect (cfg, {host, remote, deadline})` connects TCP to `remote` (with `TCP_NODELAY`) and completes the TLS handshake by `deadline`. *)
  val connect : TlsConfig.client_config * {
    host : string option,
    remote : SockAddr.t,
    deadline : NetDeadline.t
  } -> conn

  (* `connectHost (cfg, {host, port})` dials `host:port` via RFC 8305 Happy Eyeballs v2 and completes the TLS handshake verifying `host`. *)
  val connectHost : TlsConfig.client_config * {host : string, port : int} -> conn

  (* `connectHost' (cfg, spec)` is `connectHost` with explicit resolver, address family, deadline, attempt delay, and socket options. *)
  val connectHost' : TlsConfig.client_config * {
    host : string,
    port : int,
    resolver : NetResolver.resolver,
    family : NetResolver.family,
    deadline : NetDeadline.t,
    attemptDelay : Time.time,
    settings : SockOpt.setting list
  } -> conn

  (* `listen (cfg, addr)` creates a TLS TCP listener on `addr`. *)
  val listen : TlsConfig.server_config * SockAddr.t -> listener

  (* `listen' (cfg, {addr, backlog, settings})` creates a TLS TCP listener with explicit backlog and socket options. *)
  val listen' : TlsConfig.server_config * {
    addr : SockAddr.t,
    backlog : int,
    settings : SockOpt.setting list
  } -> listener

  (* `listenAny (cfg, port)` listens on all addresses of the machine on `port`. *)
  val listenAny : TlsConfig.server_config * int -> listener

  (* `wrapListener (cfg, tcpListener)` wraps an existing `NetConn.listener` with TLS server configuration `cfg`. *)
  val wrapListener : TlsConfig.server_config * NetConn.listener -> listener

  (* `accept l` accepts the next TCP connection on `l` and completes the TLS handshake. *)
  val accept : listener -> conn

  (* `accept' (l, deadline)` accepts and completes the TLS handshake no later than `deadline`. *)
  val accept' : listener * NetDeadline.t -> conn

  (* `listenerAddresses l` returns the socket addresses `l` listens on. *)
  val listenerAddresses : listener -> SockAddr.t list

  (* `closeListener l` closes `l` (idempotent). *)
  val closeListener : listener -> unit

  (* ---- Handshake, I/O, Shutdown & Inspection ---- *)

  (* `handshake c` completes the TLS handshake if not yet established, using `c`'s current deadlines. *)
  val handshake : conn -> unit

  (* `handshake' (c, deadline)` completes the TLS handshake by `deadline`, restoring `c`'s prior deadlines afterward. *)
  val handshake' : conn * NetDeadline.t -> unit

  (* `read (c, slice)` reads at least one decrypted byte into `slice`, or `0` at clean end-of-stream. *)
  val read : conn * Word8ArraySlice.slice -> int

  (* `readVec (c, n)` reads up to `n` decrypted bytes (empty vector at end-of-stream). *)
  val readVec : conn * int -> Word8Vector.vector

  (* `readExactly (c, slice)` fills all of `slice` with decrypted bytes, raising `NetError.UnexpectedEnd` on early EOF. *)
  val readExactly : conn * Word8ArraySlice.slice -> unit

  (* `write (c, slices)` encrypts and sends all slices in order, returning total plaintext bytes written. *)
  val write : conn * Word8VectorSlice.slice list -> int

  (* `writeAll (c, slices)` encrypts and sends all slices in order. *)
  val writeAll : conn * Word8VectorSlice.slice list -> unit

  (* `writeString (c, text)` encrypts and sends all bytes of `text`. *)
  val writeString : conn * string -> unit

  (* `writeEarlyData (c, slice)` sends opt-in TLS 1.3 0-RTT early data prior to completing the handshake. *)
  val writeEarlyData : conn * Word8VectorSlice.slice -> int

  (* `readEarlyData (c, maxBytes)` reads server-side decrypted 0-RTT early data received during handshake. *)
  val readEarlyData : conn * int -> Word8Vector.vector

  (* `shutdownWrite c` sends a TLS `close_notify` alert and half-closes writing while keeping reads open. *)
  val shutdownWrite : conn -> unit

  (* `close c` sends `close_notify` (best-effort) and closes the underlying stream (idempotent). *)
  val close : conn -> unit

  (* `isClosed c` is `true` once `c` has been closed. *)
  val isClosed : conn -> bool

  (* `peerSentCloseNotify c` is `true` iff the peer delivered a TLS `close_notify` alert. *)
  val peerSentCloseNotify : conn -> bool

  (* `setReadDeadline (c, d)` sets the read deadline on `c` and its underlying stream. *)
  val setReadDeadline : conn * NetDeadline.t -> unit

  (* `setWriteDeadline (c, d)` sets the write deadline on `c` and its underlying stream. *)
  val setWriteDeadline : conn * NetDeadline.t -> unit

  (* `setDeadline (c, d)` sets both read and write deadlines on `c`. *)
  val setDeadline : conn * NetDeadline.t -> unit

  (* `getReadDeadline c` returns the current read deadline on `c`. *)
  val getReadDeadline : conn -> NetDeadline.t

  (* `getWriteDeadline c` returns the current write deadline on `c`. *)
  val getWriteDeadline : conn -> NetDeadline.t

  (* `localAddr c` returns the local socket address if backed by a `NetConn.conn`. *)
  val localAddr : conn -> SockAddr.t option

  (* `peerAddr c` returns the peer socket address if backed by a `NetConn.conn`. *)
  val peerAddr : conn -> SockAddr.t option

  (* `connectionInfo c` returns negotiated TLS parameters and peer certificates (completing handshake first if needed). *)
  val connectionInfo : conn -> TlsTypes.connection_info

  (* `keyUpdate (c, {requestPeerUpdate})` triggers an RFC 8446 section 4.6.3 TLS 1.3 `KeyUpdate` and flushes it. *)
  val keyUpdate : conn * {requestPeerUpdate : bool} -> unit

  (* `requestPostHandshakeAuth c` sends a server-side RFC 8446 section 4.6.2 post-handshake `CertificateRequest`. *)
  val requestPostHandshakeAuth : conn -> unit

  (* `exportKeyingMaterial (c, {label, context, length})` derives RFC 8446 / RFC 5705 exporter keying material. *)
  val exportKeyingMaterial : conn * {label : string, context : Word8Vector.vector option, length : int} -> Word8Vector.vector
end
