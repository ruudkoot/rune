(* Direct-style (`Udp`) and event-loop (`NetLoop`) QUIC client and server
   drivers built over the sans-I/O `QuicConn` core, compatible with both OS UDP
   sockets and deterministic `SimNet`.

   Area: Networking and protocols

   See also: `QUIC_CONN`, `UDP`, `NET_LOOP` *)
signature QUIC =
sig
  (* Direct-style blocking QUIC client over a connected `Udp.socket`. *)
  type client

  (* Event-loop-driven QUIC client or accepted server connection on a `NetLoop.loop`. *)
  type loop_conn

  (* Multi-connection UDP QUIC server running on a `NetLoop.loop`. *)
  type server

  (* ---- Direct-Style Client ---- *)

  (* `connect spec` binds a UDP socket to `remote`, completes the QUIC-TLS 1.3 handshake by `deadline`, and returns the established `client`.

     Raises: `QuicTypes.QuicError` or `NetError.Error` on handshake failure or timeout. *)
  val connect : {
    remote : SockAddr.t,
    host : string option,
    tls : TlsConfig.client_config,
    version : Word32.word,
    transportParams : QuicTypes.transport_params,
    deadline : NetDeadline.t
  } -> client

  (* `connectHost spec` resolves `host` via `resolver` and connects over QUIC to `port` by `deadline`. *)
  val connectHost : {
    host : string,
    port : int,
    resolver : NetResolver.resolver,
    tls : TlsConfig.client_config,
    version : Word32.word,
    transportParams : QuicTypes.transport_params,
    deadline : NetDeadline.t
  } -> client

  (* `clientConn cli` exposes the underlying `QuicConn.conn` for stream and datagram operations. *)
  val clientConn : client -> QuicConn.conn

  (* `clientLocalAddr cli` returns the local UDP socket address bound by `cli`. *)
  val clientLocalAddr : client -> SockAddr.t

  (* `flush cli` transmits all queued outbound QUIC datagrams from `cli`. *)
  val flush : client -> unit

  (* `step (cli, deadline)` flushes outbound packets, handles the next incoming datagram or RFC 9002 timer up to `deadline`, and returns connection events. *)
  val step : client * NetDeadline.t -> QuicConn.event list

  (* `readStreamAll (cli, sid, {maxBytes, deadline})` drives `cli` until stream `sid` finishes (`FIN`) or exceeds `maxBytes`. *)
  val readStreamAll : client * QuicTypes.stream_id * {maxBytes : int, deadline : NetDeadline.t} -> Word8Vector.vector

  (* `toStream (cli, sid)` projects stream `sid` on `cli` as a `NetStream.stream`. *)
  val toStream : client * QuicTypes.stream_id -> NetStream.stream

  (* `closeClient (cli, spec)` queues and transmits `CONNECTION_CLOSE` and closes the UDP socket. *)
  val closeClient : client * {isApp : bool, errorCode : IntInf.int, reason : string} -> unit

  (* ---- Event-Loop Client and Multi-Connection Server ---- *)

  (* `loopConn lc` exposes the underlying sans-I/O `QuicConn.conn` of `lc`. *)
  val loopConn : loop_conn -> QuicConn.conn

  (* `loopPeer lc` returns the current peer UDP address of `lc` (updated on active connection migration). *)
  val loopPeer : loop_conn -> SockAddr.t

  (* `loopFlush lc` schedules immediate transmission of pending outbound datagrams and re-arms the RFC 9002 timer for `lc`. *)
  val loopFlush : loop_conn -> unit

  (* `loopClose (lc, spec)` sends `CONNECTION_CLOSE` on `lc` and cancels its loop timer. *)
  val loopClose : loop_conn * {isApp : bool, errorCode : IntInf.int, reason : string} -> unit

  (* `loopConnect (lp, spec)` initiates a non-blocking QUIC client connection on `lp`, invoking `onEvent` as handshake, stream, and datagram events arrive. *)
  val loopConnect : NetLoop.loop * {
    remote : SockAddr.t,
    host : string option,
    tls : TlsConfig.client_config,
    version : Word32.word,
    transportParams : QuicTypes.transport_params,
    onEvent : loop_conn * QuicConn.event -> unit
  } -> loop_conn

  (* `listen (lp, spec)` binds a UDP QUIC server on `addr`, demultiplexing connections by DCID with optional stateless Retry validation and active connection migration. *)
  val listen : NetLoop.loop * {
    addr : SockAddr.t,
    tls : TlsConfig.server_config,
    versions : Word32.word list,
    transportParams : QuicTypes.transport_params,
    requireRetry : bool,
    onConn : loop_conn -> (loop_conn * QuicConn.event -> unit)
  } -> server

  (* `serverAddr srv` returns the local UDP address bound by `srv`. *)
  val serverAddr : server -> SockAddr.t

  (* `closeServer srv` stops receiving datagrams, cancels active timers, and closes the server's UDP socket. *)
  val closeServer : server -> unit
end
