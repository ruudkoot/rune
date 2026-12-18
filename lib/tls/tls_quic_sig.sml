(* RFC 9001 (QUIC-TLS v1) and RFC 9369 (QUIC v2) TLS 1.3 handshake engine over
   QUIC `CRYPTO` frames (QUIC packet protection lives in `lib/quic`).

   Area: Networking and protocols

   See also: `TLS_ENGINE`, `TLS_KEY_SCHEDULE`, `TLS_CONFIG` *)
signature TLS_QUIC =
sig
  (* QUIC packet number space / encryption level (RFC 9001 section 2.1). *)
  datatype enc_level = Initial | EarlyData | Handshake | Application

  (* Events produced by the sans-I/O QUIC-TLS handshake engine. *)
  datatype quic_event =
      CryptoData of enc_level * Word8Vector.vector
    | WriteSecret of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
    | ReadSecret of enc_level * TlsTypes.cipher_suite * Word8Vector.vector
    | HandshakeComplete of TlsTypes.connection_info
    | Alert of TlsError.alert_description

  (* Mutable sans-I/O RFC 9001 QUIC-TLS handshake engine. *)
  type quic_engine

  (* QUIC version 1 wire identifier (`0x00000001`, RFC 9000 / RFC 9001). *)
  val quicVersion1 : Word32.word

  (* QUIC version 2 wire identifier (`0x6b3343cf`, RFC 9369). *)
  val quicVersion2 : Word32.word

  (* `newClient (cfg, {host, transportParams})` creates a QUIC-TLS client engine carrying `quic_transport_parameters` (`0x0039`). *)
  val newClient : TlsConfig.client_config * {host : string option, transportParams : Word8Vector.vector} -> quic_engine

  (* `newServer (cfg, {transportParams})` creates a QUIC-TLS server engine carrying `quic_transport_parameters` (`0x0039`). *)
  val newServer : TlsConfig.server_config * {transportParams : Word8Vector.vector} -> quic_engine

  (* `feedCrypto (q, level, slice)` feeds incoming QUIC `CRYPTO` frame bytes at encryption level `level`. *)
  val feedCrypto : quic_engine * enc_level * Word8VectorSlice.slice -> unit

  (* `pollEvents q` drains all queued `quic_event` values produced since the last poll. *)
  val pollEvents : quic_engine -> quic_event list

  (* `peerTransportParams q` returns the peer's raw `quic_transport_parameters` extension bytes once received. *)
  val peerTransportParams : quic_engine -> Word8Vector.vector option

  (* `connectionInfo q` returns `SOME info` once the QUIC-TLS handshake completes. *)
  val connectionInfo : quic_engine -> TlsTypes.connection_info option

  (* `exportKeyingMaterial (q, spec)` derives RFC 8446 section 7.5 exporter keying material once established. *)
  val exportKeyingMaterial : quic_engine * {label : string, context : Word8Vector.vector option, length : int} -> Word8Vector.vector
end
