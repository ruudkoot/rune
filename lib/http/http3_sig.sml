(* Pure sans-I/O RFC 9114 HTTP/3 protocol engine over `QuicConn`: control
   stream (`SETTINGS`, `GOAWAY`), QPACK encoder/decoder unidirectional streams,
   request/response bidirectional stream `HEADERS`/`DATA`/trailers framing, and
   strict pseudo-header validation.

   Area: Networking and protocols

   See also: `HTTP_QPACK`, `QUIC_CONN`, `HTTP_TYPES`, `HTTP_CLIENT`, `HTTP_SERVER` *)
signature HTTP3 =
sig
  (* `H3_NO_ERROR` (`0x100`): graceful closure. *)
  val errNoError : IntInf.int
  (* `H3_GENERAL_PROTOCOL_ERROR` (`0x101`): general HTTP/3 protocol violation. *)
  val errGeneralProtocolError : IntInf.int
  (* `H3_INTERNAL_ERROR` (`0x102`): internal HTTP/3 error. *)
  val errInternalError : IntInf.int
  (* `H3_STREAM_CREATION_ERROR` (`0x103`): duplicate or illegal critical unidirectional stream. *)
  val errStreamCreationError : IntInf.int
  (* `H3_CLOSED_CRITICAL_STREAM` (`0x104`): peer closed control or QPACK critical stream. *)
  val errClosedCriticalStream : IntInf.int
  (* `H3_FRAME_UNEXPECTED` (`0x105`): frame not permitted on this stream type or state. *)
  val errFrameUnexpected : IntInf.int
  (* `H3_FRAME_ERROR` (`0x106`): malformed HTTP/3 frame encoding. *)
  val errFrameError : IntInf.int
  (* `H3_EXCESSIVE_LOAD` (`0x107`): peer exceeded HTTP/3 load or body limits. *)
  val errExcessiveLoad : IntInf.int
  (* `H3_ID_ERROR` (`0x108`): invalid or exceeded stream or push ID. *)
  val errIdError : IntInf.int
  (* `H3_SETTINGS_ERROR` (`0x109`): invalid or forbidden HTTP/3 `SETTINGS` parameter. *)
  val errSettingsError : IntInf.int
  (* `H3_MISSING_SETTINGS` (`0x10a`): control stream did not begin with `SETTINGS`. *)
  val errMissingSettings : IntInf.int
  (* `H3_REQUEST_REJECTED` (`0x10b`): request rejected before application processing. *)
  val errRequestRejected : IntInf.int
  (* `H3_REQUEST_CANCELLED` (`0x10c`): client cancelled request. *)
  val errRequestCancelled : IntInf.int
  (* `H3_REQUEST_INCOMPLETE` (`0x10d`): request stream terminated before complete message. *)
  val errRequestIncomplete : IntInf.int
  (* `H3_MESSAGE_ERROR` (`0x10e`): malformed HTTP/3 message headers or pseudo-headers. *)
  val errMessageError : IntInf.int
  (* `H3_CONNECT_ERROR` (`0x10f`): `CONNECT` tunnel error. *)
  val errConnectError : IntInf.int
  (* `H3_VERSION_FALLBACK` (`0x110`): retry request over HTTP/1.1. *)
  val errVersionFallback : IntInf.int
  (* `QPACK_DECOMPRESSION_FAILED` (`0x200`): QPACK decoding or blocked-streams limit failure. *)
  val errQpackDecompressionFailed : IntInf.int

  (* Events produced by the sans-I/O HTTP/3 session. *)
  datatype event =
      RequestHead of {
        streamId : QuicTypes.stream_id,
        method : HttpTypes.method,
        scheme : string,
        authority : string,
        target : string,
        headers : HttpTypes.headers,
        endStream : bool
      }
    | ResponseHead of {
        streamId : QuicTypes.stream_id,
        status : HttpTypes.status,
        headers : HttpTypes.headers,
        endStream : bool
      }
    | DataChunk of {streamId : QuicTypes.stream_id, data : Word8Vector.vector, endStream : bool}
    | Trailers of {streamId : QuicTypes.stream_id, headers : HttpTypes.headers}
    | StreamReset of {streamId : QuicTypes.stream_id, errorCode : IntInf.int}
    | GoAway of {streamId : QuicTypes.stream_id}

  (* Mutable sans-I/O HTTP/3 session layered over a `QuicConn.conn`. *)
  type session

  (* `newClient (qconn, limits)` initializes an HTTP/3 client session over `qconn`, opening Control and QPACK streams once established. *)
  val newClient : QuicConn.conn * HttpLimits.limits -> session

  (* `newServer (qconn, limits)` initializes an HTTP/3 server session over `qconn`. *)
  val newServer : QuicConn.conn * HttpLimits.limits -> session

  (* `ensureControlStreams sess` ensures local Control, QPACK Encoder, and QPACK Decoder unidirectional streams have been opened and `SETTINGS` queued. *)
  val ensureControlStreams : session -> unit

  (* `onQuicEvent (sess, ev)` feeds a `QuicConn.event` into `sess`, reading QUIC stream data and returning decoded HTTP/3 events. *)
  val onQuicEvent : session * QuicConn.event -> event list

  (* `openRequest (sess, req, {endStream})` allocates a QUIC bidirectional stream and writes the HTTP/3 `HEADERS` frame, returning the stream ID. *)
  val openRequest : session * HttpTypes.request * {endStream : bool} -> QuicTypes.stream_id

  (* `sendResponseHead (sess, streamId, resp, {endStream})` writes an HTTP/3 `HEADERS` frame on `streamId`. *)
  val sendResponseHead : session * QuicTypes.stream_id * HttpTypes.response * {endStream : bool} -> unit

  (* `sendData (sess, streamId, data, {endStream})` writes an HTTP/3 `DATA` frame (or `FIN`) on `streamId`. *)
  val sendData : session * QuicTypes.stream_id * Word8Vector.vector * {endStream : bool} -> unit

  (* `sendTrailers (sess, streamId, trailers)` writes trailing HTTP/3 `HEADERS` with `FIN` on `streamId`. *)
  val sendTrailers : session * QuicTypes.stream_id * HttpTypes.headers -> unit

  (* `sendGoAway (sess, lastStreamId)` sends an HTTP/3 `GOAWAY` frame on the local control stream. *)
  val sendGoAway : session * QuicTypes.stream_id -> unit
end
