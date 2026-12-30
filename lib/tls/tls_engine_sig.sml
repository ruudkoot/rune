(* Pure sans-I/O TLS 1.3 (RFC 8446) and TLS 1.2 PFS+AEAD (RFC 5246) protocol
   state machine with zero socket or system-call dependencies
   (docs/plans/lib/net.md, D12; docs/plans/lib/tls.md, D2).

   Drives direct-style `Tls`, non-blocking `TlsLoop`, and deterministic
   `SimNet` or scripted tests through one unified state machine.

   Area: Networking and protocols

   See also: `TLS_CONFIG`, `TLS`, `TLS_LOOP`, `TLS_QUIC` *)
signature TLS_ENGINE =
sig
  (* Mutable sans-I/O TLS client or server protocol engine. *)
  type engine

  (* `newClient (cfg, {host})` creates a client TLS engine and immediately queues the initial `ClientHello` for `takeWire`. *)
  val newClient : TlsConfig.client_config * {host : string option} -> engine

  (* `newServer cfg` creates a server TLS engine awaiting the peer's `ClientHello`. *)
  val newServer : TlsConfig.server_config -> engine

  (* `feedWire (e, slice)` feeds encrypted/plaintext TLS record bytes received from the transport, advancing the handshake or decrypting application data.

     Raises: `TlsError.Error` after queuing any fatal outgoing alert into `takeWire`. *)
  val feedWire : engine * Word8VectorSlice.slice -> unit

  (* `takeWire e` drains all pending outbound TLS record bytes (handshake flights, alerts, encrypted application data) ready to send on the transport. *)
  val takeWire : engine -> Word8Vector.vector

  (* `hasWireOut e` is `true` iff `takeWire e` has unsent outbound bytes queued. *)
  val hasWireOut : engine -> bool

  (* `wantWireRead e` is `true` iff `e` needs additional peer bytes to advance the handshake or deliver application data. *)
  val wantWireRead : engine -> bool

  (* `writeApp (e, slice)` encrypts `slice` into bounded TLS records (respecting `record_size_limit` and auto-rotating keys before AEAD limits), returning bytes accepted. *)
  val writeApp : engine * Word8VectorSlice.slice -> int

  (* `writeEarlyData (e, slice)` encrypts opt-in TLS 1.3 0-RTT early data on a resuming client before `ServerHello` arrives. *)
  val writeEarlyData : engine * Word8VectorSlice.slice -> int

  (* `takeApp (e, maxBytes)` drains up to `maxBytes` of decrypted application plaintext. *)
  val takeApp : engine * int -> Word8Vector.vector

  (* `takeEarlyData (e, maxBytes)` drains up to `maxBytes` of decrypted server-side 0-RTT early data (kept distinct from 1-RTT `takeApp`). *)
  val takeEarlyData : engine * int -> Word8Vector.vector

  (* `availableApp e` returns the number of decrypted 1-RTT application bytes currently buffered. *)
  val availableApp : engine -> int

  (* `isHandshaking e` is `true` while the initial TLS handshake has not yet completed and `e` is not closed/failed. *)
  val isHandshaking : engine -> bool

  (* `isEstablished e` is `true` once the TLS handshake has completed and verified the peer. *)
  val isEstablished : engine -> bool

  (* `isClosed e` is `true` once `sendCloseNotify` was sent and peer `close_notify` received, or a fatal error/alert terminated `e`. *)
  val isClosed : engine -> bool

  (* `peerSentCloseNotify e` is `true` iff the peer delivered a clean TLS `close_notify` alert. *)
  val peerSentCloseNotify : engine -> bool

  (* `hasPartialData e` is `true` iff incomplete record or handshake bytes remain buffered in `e`. *)
  val hasPartialData : engine -> bool

  (* `connectionInfo e` returns `SOME info` once established, or `NONE` during handshake. *)
  val connectionInfo : engine -> TlsTypes.connection_info option

  (* `sendCloseNotify e` queues a TLS `close_notify` warning alert (idempotent). *)
  val sendCloseNotify : engine -> unit

  (* `requestKeyUpdate (e, {requestPeerUpdate})` initiates an RFC 8446 section 4.6.3 TLS 1.3 `KeyUpdate` (rotating write keys immediately). *)
  val requestKeyUpdate : engine * {requestPeerUpdate : bool} -> unit

  (* `requestPostHandshakeAuth e` sends a server-side RFC 8446 section 4.6.2 post-handshake `CertificateRequest` (forbidden when ALPN is `"h2"`). *)
  val requestPostHandshakeAuth : engine -> unit

  (* `exportKeyingMaterial (e, {label, context, length})` derives `length` bytes of RFC 8446 / RFC 5705 keying material (e.g. RFC 9266 `tls-exporter`). *)
  val exportKeyingMaterial : engine * {label : string, context : Word8Vector.vector option, length : int} -> Word8Vector.vector
end
