# signature HTTP_WS

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP_WS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/http/http\_ws\_sig.sml](../../../../lib/http/http_ws_sig.sml) |

## Synopsis

```sml
signature HTTP_WS
structure HttpWs :> HTTP_WS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HttpWs`](../str/HttpWs.md) | HttpWs: RFC 6455 &amp; RFC 8441 WebSocket framing, masking, fragmentation, and handshake helpers (docs/plans/lib/http.md, M9). | [lib/http/http\_ws.sml](../../../../lib/http/http_ws.sml) |

RFC 6455 and RFC 8441 WebSocket wire framing, masking, fragmentation
reassembly, and HTTP/1.1 `Upgrade` \+ HTTP/2 Extended `CONNECT` handshake
helpers.

## Interface

<pre>
signature HTTP_WS =
sig
  datatype <a href="#type-opcode">opcode</a> =
      <a href="#con-continuation">Continuation</a>
    | <a href="#con-text">Text</a>
    | <a href="#con-binary">Binary</a>
    | <a href="#con-close">Close</a>
    | <a href="#con-ping">Ping</a>
    | <a href="#con-pong">Pong</a>
  type <a href="#type-frame">frame</a> = {
    <a href="#fld-frame.fin">fin</a> : bool,
    <a href="#fld-frame.opcode">opcode</a> : opcode,
    <a href="#fld-frame.masked">masked</a> : bool,
    <a href="#fld-frame.maskkey">maskKey</a> : Word8Vector.vector option,
    <a href="#fld-frame.payload">payload</a> : Word8Vector.vector
  }
  datatype <a href="#type-message">message</a> =
      <a href="#con-textmsg">TextMsg</a> of string
    | <a href="#con-binarymsg">BinaryMsg</a> of Word8Vector.vector
    | <a href="#con-pingmsg">PingMsg</a> of Word8Vector.vector
    | <a href="#con-pongmsg">PongMsg</a> of Word8Vector.vector
    | <a href="#con-closemsg">CloseMsg</a> of {<a href="#fld-closemsg.code">code</a> : int option, <a href="#fld-closemsg.reason">reason</a> : string}
  type <a href="#type-decoder">decoder</a>
  val <a href="#val-computeacceptkey">computeAcceptKey</a> : string -&gt; string
  val <a href="#val-generateclientkey">generateClientKey</a> : CryptoRandom.source -&gt; string
  val <a href="#val-clientupgradeheaders">clientUpgradeHeaders</a> : {<a href="#fld-clientupgradeheaders.key">key</a> : string, <a href="#fld-clientupgradeheaders.protocols">protocols</a> : string list} -&gt; HttpTypes.headers
  val <a href="#val-serverupgraderesponse">serverUpgradeResponse</a> : {<a href="#fld-serverupgraderesponse.requestheaders">requestHeaders</a> : HttpTypes.headers, <a href="#fld-serverupgraderesponse.selectedprotocol">selectedProtocol</a> : string option} -&gt; HttpTypes.response option
  val <a href="#val-verifyserverupgrade">verifyServerUpgrade</a> : {<a href="#fld-verifyserverupgrade.responsestatus">responseStatus</a> : HttpTypes.status, <a href="#fld-verifyserverupgrade.responseheaders">responseHeaders</a> : HttpTypes.headers, <a href="#fld-verifyserverupgrade.expectedkey">expectedKey</a> : string} -&gt; bool
  val <a href="#val-encodeframe">encodeFrame</a> : frame -&gt; Word8Vector.vector
  val <a href="#val-encodemessage">encodeMessage</a> : {<a href="#fld-encodemessage.asclient">asClient</a> : bool, <a href="#fld-encodemessage.rng">rng</a> : CryptoRandom.source} -&gt; message -&gt; Word8Vector.vector
  val <a href="#val-newdecoder">newDecoder</a> : {<a href="#fld-newdecoder.isserver">isServer</a> : bool, <a href="#fld-newdecoder.maxmessagebytes">maxMessageBytes</a> : int} -&gt; decoder
  val <a href="#val-feed">feed</a> : decoder * Word8VectorSlice.slice -&gt; message list
end
</pre>

### <a name="type-opcode"></a>`opcode`

```sml
datatype opcode =
    Continuation
  | Text
  | Binary
  | Close
  | Ping
  | Pong
```

RFC 6455 section 5.2 WebSocket frame opcodes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-continuation"></a>`Continuation` |  |  |
| <a name="con-text"></a>`Text` |  |  |
| <a name="con-binary"></a>`Binary` |  |  |
| <a name="con-close"></a>`Close` |  |  |
| <a name="con-ping"></a>`Ping` |  |  |
| <a name="con-pong"></a>`Pong` |  |  |

### <a name="type-frame"></a>`frame`

```sml
type frame = {
  fin : bool,
  opcode : opcode,
  masked : bool,
  maskKey : Word8Vector.vector option,
  payload : Word8Vector.vector
}
```

A decoded or outbound RFC 6455 WebSocket frame.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frame.fin"></a>`fin` | `bool` |  |
| <a name="fld-frame.opcode"></a>`opcode` | `opcode` |  |
| <a name="fld-frame.masked"></a>`masked` | `bool` |  |
| <a name="fld-frame.maskkey"></a>`maskKey` | `Word8Vector.vector option` |  |
| <a name="fld-frame.payload"></a>`payload` | `Word8Vector.vector` |  |

### <a name="type-message"></a>`message`

```sml
datatype message =
    TextMsg of string
  | BinaryMsg of Word8Vector.vector
  | PingMsg of Word8Vector.vector
  | PongMsg of Word8Vector.vector
  | CloseMsg of {code : int option, reason : string}
```

Reassembled high-level WebSocket message or control frame.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-textmsg"></a>`TextMsg` | `string` |  |
| <a name="con-binarymsg"></a>`BinaryMsg` | `Word8Vector.vector` |  |
| <a name="con-pingmsg"></a>`PingMsg` | `Word8Vector.vector` |  |
| <a name="con-pongmsg"></a>`PongMsg` | `Word8Vector.vector` |  |
| <a name="con-closemsg"></a>`CloseMsg` | `{code : int option, reason : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-closemsg.code"></a>`code` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-closemsg.reason"></a>`reason` | `string` |  |

### <a name="type-decoder"></a>`decoder`

```sml
type decoder
```

Stateful incremental WebSocket frame decoder and fragment reassembler.

### <a name="val-computeacceptkey"></a>`computeAcceptKey`

```sml
val computeAcceptKey : string -> string
```

`computeAcceptKey secWebSocketKey` computes RFC 6455 section 1.3 `Base64(SHA-1(key || GUID))`.

**Example** `HttpWs.computeAcceptKey "dGhlIHNhbXBsZSBub25jZQ==" = "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="`

### <a name="val-generateclientkey"></a>`generateClientKey`

```sml
val generateClientKey : CryptoRandom.source -> string
```

`generateClientKey rng` generates a random 16-byte Base64 `Sec-WebSocket-Key`.

### <a name="val-clientupgradeheaders"></a>`clientUpgradeHeaders`

```sml
val clientUpgradeHeaders : {key : string, protocols : string list} -> HttpTypes.headers
```

`clientUpgradeHeaders {key, protocols}` builds RFC 6455 HTTP/1.1 `Upgrade: websocket` request headers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clientupgradeheaders.key"></a>`key` | `string` |  |
| <a name="fld-clientupgradeheaders.protocols"></a>`protocols` | `string list` |  |

### <a name="val-serverupgraderesponse"></a>`serverUpgradeResponse`

```sml
val serverUpgradeResponse : {requestHeaders : HttpTypes.headers, selectedProtocol : string option} -> HttpTypes.response option
```

`serverUpgradeResponse {requestHeaders, selectedProtocol}` validates a WebSocket upgrade request and returns `101 Switching Protocols` or [`NONE`](../../net/sig/NET_DEADLINE.md#val-never).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-serverupgraderesponse.requestheaders"></a>`requestHeaders` | `HttpTypes.headers` |  |
| <a name="fld-serverupgraderesponse.selectedprotocol"></a>`selectedProtocol` | `string option` |  |

### <a name="val-verifyserverupgrade"></a>`verifyServerUpgrade`

```sml
val verifyServerUpgrade : {responseStatus : HttpTypes.status, responseHeaders : HttpTypes.headers, expectedKey : string} -> bool
```

`verifyServerUpgrade {responseStatus, responseHeaders, expectedKey}` verifies a server's `101 Switching Protocols` response against `expectedKey`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyserverupgrade.responsestatus"></a>`responseStatus` | `HttpTypes.status` |  |
| <a name="fld-verifyserverupgrade.responseheaders"></a>`responseHeaders` | `HttpTypes.headers` |  |
| <a name="fld-verifyserverupgrade.expectedkey"></a>`expectedKey` | `string` |  |

### <a name="val-encodeframe"></a>`encodeFrame`

```sml
val encodeFrame : frame -> Word8Vector.vector
```

`encodeFrame f` encodes an RFC 6455 frame to wire bytes (applying 4-byte XOR mask if `#masked f` is `true`).

### <a name="val-encodemessage"></a>`encodeMessage`

```sml
val encodeMessage : {asClient : bool, rng : CryptoRandom.source} -> message -> Word8Vector.vector
```

`encodeMessage {asClient, rng} msg` encodes a high-level [`message`](#type-message) (client frames are always masked with fresh CSPRNG keys; server frames are unmasked).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodemessage.asclient"></a>`asClient` | `bool` |  |
| <a name="fld-encodemessage.rng"></a>`rng` | `CryptoRandom.source` |  |

### <a name="val-newdecoder"></a>`newDecoder`

```sml
val newDecoder : {isServer : bool, maxMessageBytes : int} -> decoder
```

`newDecoder {isServer, maxMessageBytes}` allocates an incremental RFC 6455 decoder (`isServer = true` strictly enforces that client frames are masked).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newdecoder.isserver"></a>`isServer` | `bool` |  |
| <a name="fld-newdecoder.maxmessagebytes"></a>`maxMessageBytes` | `int` |  |

### <a name="val-feed"></a>`feed`

```sml
val feed : decoder * Word8VectorSlice.slice -> message list
```

`feed (dec, slice)` feeds incoming transport bytes into `dec` (1-byte chunk invariant) and returns all complete reassembled [`message`](#type-message)s.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`WebSocketError` or `LimitExceeded`) on protocol violations, unmasked client frames, RSV bits, fragmented control frames, or size-cap breach.

## See also

[`HTTP_TYPES`](../sig/HTTP_TYPES.md), [`HTTP1`](../sig/HTTP1.md), [`HTTP2`](../sig/HTTP2.md), [`HTTP_LIMITS`](../sig/HTTP_LIMITS.md)

---

<sub>Generated by runedoc from lib/http/http\_ws\_sig.sml; do not edit.</sub>
