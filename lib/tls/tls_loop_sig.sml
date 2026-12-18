(* Non-blocking concurrent TLS 1.3 and TLS 1.2 client and server driver built
   over `NetLoop` and `TlsEngine` (docs/plans/lib/net.md, D12;
   docs/plans/lib/tls.md, M9).

   Enables high-concurrency single-threaded HTTPS/1.1 and HTTP/2 servers and
   multi-peer clients today, and runs deterministically inside `lib/net/sim`
   (`SimNet`).

   Area: Networking and protocols

   See also: `TLS`, `TLS_ENGINE`, `NET_LOOP`, `SIM_NET` *)
signature TLS_LOOP =
sig
  (* A non-blocking TLS connection driven by a `NetLoop.loop`. *)
  type conn

  (* Completion result preserving both transport (`NetError.error`) and TLS/PKI (`TlsError.error`) diagnostics. *)
  datatype 'a outcome =
      Done of 'a
    | NetFailed of NetError.error
    | TlsFailed of TlsError.error

  (* `upgradeClient (loop, cfg, {host, conn, deadline}, k)` runs a non-blocking client TLS handshake over an existing `NetConn.conn`. *)
  val upgradeClient : NetLoop.loop * TlsConfig.client_config * {
    host : string option,
    conn : NetConn.conn,
    deadline : NetDeadline.t
  } * (conn outcome -> unit) -> NetLoop.ticket

  (* `upgradeServer (loop, cfg, {conn, deadline}, k)` runs a non-blocking server TLS handshake over an accepted `NetConn.conn`. *)
  val upgradeServer : NetLoop.loop * TlsConfig.server_config * {
    conn : NetConn.conn,
    deadline : NetDeadline.t
  } * (conn outcome -> unit) -> NetLoop.ticket

  (* `accept (loop, cfg, listener, {handshakeDeadline}, k)` accepts one TCP connection on `listener` and completes its TLS handshake asynchronously. *)
  val accept : NetLoop.loop * TlsConfig.server_config * NetConn.listener * {
    handshakeDeadline : NetDeadline.t
  } * (conn outcome -> unit) -> NetLoop.ticket

  (* `acceptEach (loop, cfg, listener, {handshakeTimeout}, k)` accepts incoming TCP connections and runs concurrent TLS handshakes until cancelled. *)
  val acceptEach : NetLoop.loop * TlsConfig.server_config * NetConn.listener * {
    handshakeTimeout : Time.time
  } * (conn outcome -> unit) -> NetLoop.ticket

  (* `connect (loop, cfg, {host, remote, deadline, settings}, k)` connects TCP to `remote` and completes the TLS handshake asynchronously. *)
  val connect : NetLoop.loop * TlsConfig.client_config * {
    host : string option,
    remote : SockAddr.t,
    deadline : NetDeadline.t,
    settings : SockOpt.setting list
  } * (conn outcome -> unit) -> NetLoop.ticket

  (* `connectHost (loop, cfg, {host, port, resolver, deadline}, k)` resolves `host`, races addresses, and completes the TLS handshake verifying `host`. *)
  val connectHost : NetLoop.loop * TlsConfig.client_config * {
    host : string,
    port : int,
    resolver : NetResolver.resolver,
    deadline : NetDeadline.t
  } * (conn outcome -> unit) -> NetLoop.ticket

  (* `read (loop, c, slice, k)` reads decrypted application bytes into `slice`, calling `k` with `Done n` (`0` at clean EOF), `NetFailed`, or `TlsFailed`. *)
  val read : NetLoop.loop * conn * Word8ArraySlice.slice * (int outcome -> unit) -> NetLoop.ticket

  (* `write (loop, c, slices, k)` encrypts and writes all slices in order, calling `k` when flushed to the transport. *)
  val write : NetLoop.loop * conn * Word8VectorSlice.slice list * (unit outcome -> unit) -> NetLoop.ticket

  (* `shutdownWrite (loop, c, k)` flushes a TLS `close_notify` alert and half-closes writing on the underlying socket. *)
  val shutdownWrite : NetLoop.loop * conn * (unit outcome -> unit) -> NetLoop.ticket

  (* `close c` immediately fails pending operations with `Closed` and closes the underlying TCP connection (idempotent). *)
  val close : conn -> unit

  (* `abort c` resets the underlying TCP connection without waiting for `close_notify`. *)
  val abort : conn -> unit

  (* `isClosed c` is `true` once `c` has been closed. *)
  val isClosed : conn -> bool

  (* `peerSentCloseNotify c` is `true` iff the peer delivered a TLS `close_notify` alert. *)
  val peerSentCloseNotify : conn -> bool

  (* `setReadDeadline (c, d)` sets the read deadline on `c`'s underlying socket. *)
  val setReadDeadline : conn * NetDeadline.t -> unit

  (* `setWriteDeadline (c, d)` sets the write deadline on `c`'s underlying socket. *)
  val setWriteDeadline : conn * NetDeadline.t -> unit

  (* `setDeadline (c, d)` sets both read and write deadlines on `c`. *)
  val setDeadline : conn * NetDeadline.t -> unit

  (* `localAddr c` returns the local socket address of `c`. *)
  val localAddr : conn -> SockAddr.t

  (* `peerAddr c` returns the peer socket address of `c`. *)
  val peerAddr : conn -> SockAddr.t

  (* `connectionInfo c` returns the negotiated TLS parameters and peer certificates. *)
  val connectionInfo : conn -> TlsTypes.connection_info

  (* `keyUpdate (loop, c, {requestPeerUpdate}, k)` initiates a TLS 1.3 `KeyUpdate` and flushes it asynchronously. *)
  val keyUpdate : NetLoop.loop * conn * {requestPeerUpdate : bool} * (unit outcome -> unit) -> NetLoop.ticket

  (* `exportKeyingMaterial (c, {label, context, length})` derives RFC 8446 / RFC 5705 exporter keying material. *)
  val exportKeyingMaterial : conn * {label : string, context : Word8Vector.vector option, length : int} -> Word8Vector.vector
end
