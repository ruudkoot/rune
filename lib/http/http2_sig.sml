(* Pure sans-I/O RFC 9113 HTTP/2 connection and stream engine with complete
   HPACK header compression, `CONTINUATION` assembly, connection/stream flow
   control, RFC 8441 Extended `CONNECT`, and CVE-2023-44487 Rapid Reset flood
   protection.

   Area: Networking and protocols

   See also: `HTTP_HPACK`, `HTTP_TYPES`, `HTTP_LIMITS`, `HTTP_CLIENT`, `HTTP_SERVER` *)
signature HTTP2 =
sig
  (* `NO_ERROR` (`0x0`): graceful shutdown. *)
  val errNoError : IntInf.int
  (* `PROTOCOL_ERROR` (`0x1`): protocol violation. *)
  val errProtocolError : IntInf.int
  (* `INTERNAL_ERROR` (`0x2`): internal implementation error. *)
  val errInternalError : IntInf.int
  (* `FLOW_CONTROL_ERROR` (`0x3`): flow-control limits exceeded. *)
  val errFlowControlError : IntInf.int
  (* `SETTINGS_TIMEOUT` (`0x4`): `SETTINGS` acknowledgment not timely. *)
  val errSettingsTimeout : IntInf.int
  (* `STREAM_CLOSED` (`0x5`): frame received for half-closed stream. *)
  val errStreamClosed : IntInf.int
  (* `FRAME_SIZE_ERROR` (`0x6`): frame length invalid or exceeds `SETTINGS_MAX_FRAME_SIZE`. *)
  val errFrameSizeError : IntInf.int
  (* `REFUSED_STREAM` (`0x7`): stream refused prior to processing. *)
  val errRefusedStream : IntInf.int
  (* `CANCEL` (`0x8`): stream cancelled by sender. *)
  val errCancel : IntInf.int
  (* `COMPRESSION_ERROR` (`0x9`): HPACK decompression state error. *)
  val errCompressionError : IntInf.int
  (* `CONNECT_ERROR` (`0xa`): TCP connection for `CONNECT` failed. *)
  val errConnectError : IntInf.int
  (* `ENHANCE_YOUR_CALM` (`0xb`): peer generating excessive load or Rapid Reset flood. *)
  val errEnhanceYourCalm : IntInf.int
  (* `INADEQUATE_SECURITY` (`0xc`): transport TLS parameters fail RFC 9113 requirements. *)
  val errInadequateSecurity : IntInf.int
  (* `HTTP_1_1_REQUIRED` (`0xd`): endpoint requires HTTP/1.1 instead of HTTP/2. *)
  val errHttp11Required : IntInf.int

  (* The 24-byte RFC 9113 HTTP/2 client connection preface (`"PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n"`). *)
  val clientPreface : Word8Vector.vector

  (* Events produced by the sans-I/O HTTP/2 engine. *)
  datatype event =
      RequestHead of {
        streamId : int,
        method : HttpTypes.method,
        scheme : string,
        authority : string,
        target : string,
        protocol : string option,
        headers : HttpTypes.headers,
        endStream : bool
      }
    | ResponseHead of {
        streamId : int,
        status : HttpTypes.status,
        headers : HttpTypes.headers,
        endStream : bool
      }
    | DataChunk of {streamId : int, data : Word8Vector.vector, endStream : bool}
    | Trailers of {streamId : int, headers : HttpTypes.headers}
    | StreamReset of {streamId : int, errorCode : IntInf.int}
    | GoAway of {lastStreamId : int, errorCode : IntInf.int, debugData : Word8Vector.vector}
    | PingAck of Word8Vector.vector
    | SettingsAck

  (* Mutable sans-I/O HTTP/2 client or server connection state. *)
  type conn

  (* `newClient limits` creates a client HTTP/2 connection and queues the 24-byte connection preface + initial `SETTINGS`. *)
  val newClient : HttpLimits.limits -> conn

  (* `newServer limits` creates a server HTTP/2 connection expecting the client preface and queuing initial `SETTINGS` (with `SETTINGS_ENABLE_CONNECT_PROTOCOL = 1`). *)
  val newServer : HttpLimits.limits -> conn

  (* `feed (c, slice)` feeds incoming TCP/TLS bytes into `c` (1-byte chunk invariant) and returns parsed events. *)
  val feed : conn * Word8VectorSlice.slice -> event list

  (* `takeOutput c` drains all queued outbound HTTP/2 wire bytes from `c`. *)
  val takeOutput : conn -> Word8Vector.vector

  (* `openRequest (c, req, {protocol, endStream})` allocates the next client odd stream ID, sends `HEADERS` (and `CONTINUATION` if needed), and returns the stream ID. *)
  val openRequest : conn * HttpTypes.request * {protocol : string option, endStream : bool} -> int

  (* `sendResponseHead (c, streamId, resp, {endStream})` sends HTTP/2 response `HEADERS` on `streamId`. *)
  val sendResponseHead : conn * int * HttpTypes.response * {endStream : bool} -> unit

  (* `sendData (c, streamId, data, {endStream})` queues `DATA` frames respecting connection and stream flow-control windows and peer `MAX_FRAME_SIZE`. *)
  val sendData : conn * int * Word8Vector.vector * {endStream : bool} -> unit

  (* `sendTrailers (c, streamId, trailers)` sends trailing `HEADERS` with `END_STREAM` on `streamId`. *)
  val sendTrailers : conn * int * HttpTypes.headers -> unit

  (* `resetStream (c, streamId, errorCode)` sends `RST_STREAM` for `streamId`. *)
  val resetStream : conn * int * IntInf.int -> unit

  (* `sendPing (c, opaque8)` sends an 8-byte HTTP/2 `PING` frame. *)
  val sendPing : conn * Word8Vector.vector -> unit

  (* `sendGoAway (c, errorCode, debugMsg)` sends a `GOAWAY` frame and stops accepting new streams. *)
  val sendGoAway : conn * IntInf.int * string -> unit

  (* `peerSupportsExtendedConnect c` returns `true` if the peer advertised `SETTINGS_ENABLE_CONNECT_PROTOCOL = 1` (RFC 8441). *)
  val peerSupportsExtendedConnect : conn -> bool

  (* `isClosed c` returns `true` once `GOAWAY` has been sent or received. *)
  val isClosed : conn -> bool
end
