(* Pure sans-I/O RFC 9000 / 9001 / 9002 / 9369 / 9221 QUIC connection state
   machine (zero sockets, explicit monotonic clock instants, explicit
   `CryptoRandom.source`, bounded buffers).

   Area: Networking and protocols

   See also: `QUIC`, `QUIC_TYPES`, `QUIC_FRAME`, `QUIC_PACKET`, `QUIC_RECOVERY` *)
signature QUIC_CONN =
sig
  (* Mutable sans-I/O QUIC client or server connection state. *)
  type conn

  (* Connection lifecycle events drained via `pollEvents`. *)
  datatype event =
      HandshakeComplete of TlsTypes.connection_info
    | StreamReadable of QuicTypes.stream_id
    | StreamFinished of QuicTypes.stream_id
    | StreamReset of QuicTypes.stream_id * IntInf.int
    | StopSending of QuicTypes.stream_id * IntInf.int
    | DatagramReceived of Word8Vector.vector
    | Closed of {isApp : bool, errorCode : IntInf.int, reason : string}

  (* Client connection configuration for `newClient`. *)
  type client_config = {
    tls : TlsConfig.client_config,
    host : string option,
    version : Word32.word,
    transportParams : QuicTypes.transport_params,
    rng : CryptoRandom.source
  }

  (* Server connection configuration for `newServer`. *)
  type server_config = {
    tls : TlsConfig.server_config,
    version : Word32.word,
    transportParams : QuicTypes.transport_params,
    rng : CryptoRandom.source,
    addrValidated : bool
  }

  (* `newClient cfg` initializes a client QUIC connection and queues the Initial `ClientHello`. *)
  val newClient : client_config -> conn

  (* `newServer (cfg, {clientDcid, clientScid})` initializes a server QUIC connection from the client's first Initial header. *)
  val newServer : server_config * {clientDcid : Word8Vector.vector, clientScid : Word8Vector.vector} -> conn

  (* `localCid c` returns this endpoint's active Source Connection ID. *)
  val localCid : conn -> Word8Vector.vector

  (* `remoteCid c` returns the peer's active Destination Connection ID. *)
  val remoteCid : conn -> Word8Vector.vector

  (* `version c` returns the active QUIC wire version (`quicVersion1` or `quicVersion2`). *)
  val version : conn -> Word32.word

  (* `feedDatagram (c, datagram, now)` decrypts and processes all coalesced QUIC packets inside `datagram` at monotonic instant `now`. *)
  val feedDatagram : conn * Word8Vector.vector * Time.time -> unit

  (* `pollDatagrams (c, now)` produces all outgoing UDP datagrams ready to transmit at monotonic instant `now`, obeying cwnd and 3x anti-amplification limits. *)
  val pollDatagrams : conn * Time.time -> Word8Vector.vector list

  (* `nextTimeout c` returns the earliest monotonic deadline (RFC 9002 loss/PTO or idle timeout) requiring `onTimeout`. *)
  val nextTimeout : conn -> Time.time option

  (* `onTimeout (c, now)` handles expired RFC 9002 loss/PTO or idle timers at monotonic instant `now`. *)
  val onTimeout : conn * Time.time -> unit

  (* `openBidiStream c` allocates the next locally-initiated bidirectional stream ID.

     Raises: `QuicTypes.QuicError` (`STREAM_LIMIT_ERROR`) if the peer's bidirectional stream limit is exhausted. *)
  val openBidiStream : conn -> QuicTypes.stream_id

  (* `openUniStream c` allocates the next locally-initiated unidirectional stream ID.

     Raises: `QuicTypes.QuicError` (`STREAM_LIMIT_ERROR`) if the peer's unidirectional stream limit is exhausted. *)
  val openUniStream : conn -> QuicTypes.stream_id

  (* `writeStream (c, sid, data, fin)` appends `data` (and optional `FIN`) to stream `sid`'s outbound buffer. *)
  val writeStream : conn * QuicTypes.stream_id * Word8Vector.vector * bool -> unit

  (* `readStream (c, sid, maxBytes)` reads up to `maxBytes` contiguous received bytes from stream `sid`, returning `(bytes, finished)`. *)
  val readStream : conn * QuicTypes.stream_id * int -> Word8Vector.vector * bool

  (* `resetStream (c, sid, appErrorCode)` abruptly terminates sending on stream `sid` via `RESET_STREAM`. *)
  val resetStream : conn * QuicTypes.stream_id * IntInf.int -> unit

  (* `stopSending (c, sid, appErrorCode)` requests the peer stop transmitting on stream `sid` via `STOP_SENDING`. *)
  val stopSending : conn * QuicTypes.stream_id * IntInf.int -> unit

  (* `sendDatagram (c, data)` queues an unreliable RFC 9221 `DATAGRAM` frame for transmission. *)
  val sendDatagram : conn * Word8Vector.vector -> unit

  (* `recvDatagram c` pops the next received RFC 9221 datagram, if any. *)
  val recvDatagram : conn -> Word8Vector.vector option

  (* `sendPathChallenge (c, data8)` queues an 8-byte RFC 9000 `PATH_CHALLENGE` frame (for path validation / connection migration). *)
  val sendPathChallenge : conn * Word8Vector.vector -> unit

  (* `initiateKeyUpdate c` initiates an RFC 9001 section 6 1-RTT key phase update. *)
  val initiateKeyUpdate : conn -> unit

  (* `pollEvents c` drains all queued connection events in FIFO order. *)
  val pollEvents : conn -> event list

  (* `close (c, {isApp, errorCode, reason})` transitions the connection to closing state and queues a `CONNECTION_CLOSE` frame. *)
  val close : conn * {isApp : bool, errorCode : IntInf.int, reason : string} -> unit

  (* `isClosed c` returns `true` once the connection is closing or closed. *)
  val isClosed : conn -> bool

  (* `isEstablished c` returns `true` once the TLS 1.3 QUIC handshake is complete. *)
  val isEstablished : conn -> bool

  (* `connectionInfo c` returns `SOME info` once the QUIC-TLS handshake completes. *)
  val connectionInfo : conn -> TlsTypes.connection_info option

  (* `peerTransportParams c` returns the peer's decoded transport parameters once received. *)
  val peerTransportParams : conn -> QuicTypes.transport_params option

  (* `bytesSentUnvalidated c` returns total bytes sent while peer address validation was incomplete (for 3x anti-amplification testing). *)
  val bytesSentUnvalidated : conn -> int

  (* `authenticatedPackets c` returns the count of newly authenticated QUIC packets accepted on `c`. *)
  val authenticatedPackets : conn -> int

  (* `popPathResponses c` drains all `PATH_RESPONSE` 8-byte tokens received on `c` since the last call. *)
  val popPathResponses : conn -> Word8Vector.vector list
end
