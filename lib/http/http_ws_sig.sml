(* RFC 6455 and RFC 8441 WebSocket wire framing, masking, fragmentation
   reassembly, and HTTP/1.1 `Upgrade` + HTTP/2 Extended `CONNECT` handshake
   helpers.

   Area: Networking and protocols

   See also: `HTTP_TYPES`, `HTTP1`, `HTTP2`, `HTTP_LIMITS` *)
signature HTTP_WS =
sig
  (* RFC 6455 section 5.2 WebSocket frame opcodes. *)
  datatype opcode =
      Continuation
    | Text
    | Binary
    | Close
    | Ping
    | Pong

  (* A decoded or outbound RFC 6455 WebSocket frame. *)
  type frame = {
    fin : bool,
    opcode : opcode,
    masked : bool,
    maskKey : Word8Vector.vector option,
    payload : Word8Vector.vector
  }

  (* Reassembled high-level WebSocket message or control frame. *)
  datatype message =
      TextMsg of string
    | BinaryMsg of Word8Vector.vector
    | PingMsg of Word8Vector.vector
    | PongMsg of Word8Vector.vector
    | CloseMsg of {code : int option, reason : string}

  (* Stateful incremental WebSocket frame decoder and fragment reassembler. *)
  type decoder

  (* `computeAcceptKey secWebSocketKey` computes RFC 6455 section 1.3 `Base64(SHA-1(key || GUID))`.

     Example: `HttpWs.computeAcceptKey "dGhlIHNhbXBsZSBub25jZQ==" = "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="` *)
  val computeAcceptKey : string -> string

  (* `generateClientKey rng` generates a random 16-byte Base64 `Sec-WebSocket-Key`. *)
  val generateClientKey : CryptoRandom.source -> string

  (* `clientUpgradeHeaders {key, protocols}` builds RFC 6455 HTTP/1.1 `Upgrade: websocket` request headers. *)
  val clientUpgradeHeaders : {key : string, protocols : string list} -> HttpTypes.headers

  (* `serverUpgradeResponse {requestHeaders, selectedProtocol}` validates a WebSocket upgrade request and returns `101 Switching Protocols` or `NONE`. *)
  val serverUpgradeResponse : {requestHeaders : HttpTypes.headers, selectedProtocol : string option} -> HttpTypes.response option

  (* `verifyServerUpgrade {responseStatus, responseHeaders, expectedKey}` verifies a server's `101 Switching Protocols` response against `expectedKey`. *)
  val verifyServerUpgrade : {responseStatus : HttpTypes.status, responseHeaders : HttpTypes.headers, expectedKey : string} -> bool

  (* `encodeFrame f` encodes an RFC 6455 frame to wire bytes (applying 4-byte XOR mask if `#masked f` is `true`). *)
  val encodeFrame : frame -> Word8Vector.vector

  (* `encodeMessage {asClient, rng} msg` encodes a high-level `message` (client frames are always masked with fresh CSPRNG keys; server frames are unmasked). *)
  val encodeMessage : {asClient : bool, rng : CryptoRandom.source} -> message -> Word8Vector.vector

  (* `newDecoder {isServer, maxMessageBytes}` allocates an incremental RFC 6455 decoder (`isServer = true` strictly enforces that client frames are masked). *)
  val newDecoder : {isServer : bool, maxMessageBytes : int} -> decoder

  (* `feed (dec, slice)` feeds incoming transport bytes into `dec` (1-byte chunk invariant) and returns all complete reassembled `message`s.

     Raises: `HttpError.Error` (`WebSocketError` or `LimitExceeded`) on protocol violations, unmasked client frames, RSV bits, fragmented control frames, or size-cap breach. *)
  val feed : decoder * Word8VectorSlice.slice -> message list
end
