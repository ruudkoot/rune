# signature TLS_SESSION

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; **TLS_SESSION**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_session\_sig.sml](../../../../lib/tls/tls_session_sig.sml) |

## Synopsis

```sml
signature TLS_SESSION
structure TlsSession :> TLS_SESSION
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TlsSession`](../str/TlsSession.md) | TlsSession: Client/server session ticket caches, stateless AES-256-GCM ticket key rings, and 0-RTT anti-replay filter (docs/plans/lib/tls.md, M2). | [lib/tls/tls\_session.sml](../../../../lib/tls/tls_session.sml) |

TLS 1.3 and TLS 1.2 session resumption caches, stateless AES-256-GCM
rotating ticket key rings, and bounded 0-RTT anti-replay strike registers.

## Interface

<pre>
signature TLS_SESSION =
sig
  type <a href="#type-client_ticket">client_ticket</a> = {
    <a href="#fld-client_ticket.version">version</a> : TlsTypes.version,
    <a href="#fld-client_ticket.ciphersuite">cipherSuite</a> : TlsTypes.cipher_suite,
    <a href="#fld-client_ticket.ticket">ticket</a> : Word8Vector.vector,
    <a href="#fld-client_ticket.sessionid">sessionId</a> : Word8Vector.vector,
    <a href="#fld-client_ticket.secret">secret</a> : Word8Vector.vector,
    <a href="#fld-client_ticket.ageadd">ageAdd</a> : Word32.word,
    <a href="#fld-client_ticket.lifetimesecs">lifetimeSecs</a> : int,
    <a href="#fld-client_ticket.issuedmonotonic">issuedMonotonic</a> : Time.time,
    <a href="#fld-client_ticket.issuedwall">issuedWall</a> : DateTime.instant,
    <a href="#fld-client_ticket.maxearlydata">maxEarlyData</a> : int,
    <a href="#fld-client_ticket.alpnprotocol">alpnProtocol</a> : string option,
    <a href="#fld-client_ticket.servername">serverName</a> : string option,
    <a href="#fld-client_ticket.extendedmastersecret">extendedMasterSecret</a> : bool,
    <a href="#fld-client_ticket.peercertificates">peerCertificates</a> : X509.certificate list
  }
  type <a href="#type-ticket_state">ticket_state</a> = {
    <a href="#fld-ticket_state.version">version</a> : TlsTypes.version,
    <a href="#fld-ticket_state.ciphersuite">cipherSuite</a> : TlsTypes.cipher_suite,
    <a href="#fld-ticket_state.secret">secret</a> : Word8Vector.vector,
    <a href="#fld-ticket_state.issuedepochsecs">issuedEpochSecs</a> : IntInf.int,
    <a href="#fld-ticket_state.lifetimesecs">lifetimeSecs</a> : int,
    <a href="#fld-ticket_state.ageadd">ageAdd</a> : Word32.word,
    <a href="#fld-ticket_state.maxearlydata">maxEarlyData</a> : int,
    <a href="#fld-ticket_state.alpnprotocol">alpnProtocol</a> : string option,
    <a href="#fld-ticket_state.servername">serverName</a> : string option,
    <a href="#fld-ticket_state.extendedmastersecret">extendedMasterSecret</a> : bool,
    <a href="#fld-ticket_state.clientcertder">clientCertDer</a> : Word8Vector.vector option
  }
  type <a href="#type-client_cache">client_cache</a> = {
    <a href="#fld-client_cache.get">get</a> : string -&gt; client_ticket option,
    <a href="#fld-client_cache.put">put</a> : string * client_ticket -&gt; unit,
    <a href="#fld-client_cache.remove">remove</a> : string -&gt; unit
  }
  type <a href="#type-ticket_key_ring">ticket_key_ring</a>
  type <a href="#type-anti_replay">anti_replay</a>
  type <a href="#type-server_session_cache">server_session_cache</a>
  val <a href="#val-inmemoryclientcache">inMemoryClientCache</a> : {<a href="#fld-inmemoryclientcache.maxentries">maxEntries</a> : int} -&gt; client_cache
  val <a href="#val-newticketkeyring">newTicketKeyRing</a> : CryptoRandom.source -&gt; ticket_key_ring
  val <a href="#val-fromticketkeys">fromTicketKeys</a> : {<a href="#fld-fromticketkeys.current">current</a> : Word8Vector.vector, <a href="#fld-fromticketkeys.previous">previous</a> : Word8Vector.vector list} -&gt; ticket_key_ring
  val <a href="#val-rotateticketkey">rotateTicketKey</a> : CryptoRandom.source * ticket_key_ring -&gt; ticket_key_ring
  val <a href="#val-sealticket">sealTicket</a> : CryptoRandom.source * ticket_key_ring * ticket_state -&gt; Word8Vector.vector
  val <a href="#val-openticket">openTicket</a> : ticket_key_ring * Word8Vector.vector * IntInf.int -&gt; ticket_state option
  val <a href="#val-newantireplay">newAntiReplay</a> : {<a href="#fld-newantireplay.windowsecs">windowSecs</a> : int, <a href="#fld-newantireplay.maxentries">maxEntries</a> : int} -&gt; anti_replay
  val <a href="#val-checkandrecordreplay">checkAndRecordReplay</a> : anti_replay * Word8Vector.vector * Time.time -&gt; bool
  val <a href="#val-inmemoryserversessioncache">inMemoryServerSessionCache</a> : {<a href="#fld-inmemoryserversessioncache.maxentries">maxEntries</a> : int, <a href="#fld-inmemoryserversessioncache.ttlsecs">ttlSecs</a> : int} -&gt; server_session_cache
  val <a href="#val-servercacheput">serverCachePut</a> : server_session_cache * Word8Vector.vector * ticket_state -&gt; unit
  val <a href="#val-servercacheget">serverCacheGet</a> : server_session_cache * Word8Vector.vector * IntInf.int -&gt; ticket_state option
  val <a href="#val-servercacheremove">serverCacheRemove</a> : server_session_cache * Word8Vector.vector -&gt; unit
end
</pre>

### <a name="type-client_ticket"></a>`client_ticket`

```sml
type client_ticket = {
  version : TlsTypes.version,
  cipherSuite : TlsTypes.cipher_suite,
  ticket : Word8Vector.vector,
  sessionId : Word8Vector.vector,
  secret : Word8Vector.vector,
  ageAdd : Word32.word,
  lifetimeSecs : int,
  issuedMonotonic : Time.time,
  issuedWall : DateTime.instant,
  maxEarlyData : int,
  alpnProtocol : string option,
  serverName : string option,
  extendedMasterSecret : bool,
  peerCertificates : X509.certificate list
}
```

Client-side resumable session ticket (TLS 1.3 PSK or TLS 1.2 ticket/session ID).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-client_ticket.version"></a>`version` | `TlsTypes.version` |  |
| <a name="fld-client_ticket.ciphersuite"></a>`cipherSuite` | `TlsTypes.cipher_suite` |  |
| <a name="fld-client_ticket.ticket"></a>`ticket` | `Word8Vector.vector` |  |
| <a name="fld-client_ticket.sessionid"></a>`sessionId` | `Word8Vector.vector` |  |
| <a name="fld-client_ticket.secret"></a>`secret` | `Word8Vector.vector` |  |
| <a name="fld-client_ticket.ageadd"></a>`ageAdd` | `Word32.word` |  |
| <a name="fld-client_ticket.lifetimesecs"></a>`lifetimeSecs` | `int` |  |
| <a name="fld-client_ticket.issuedmonotonic"></a>`issuedMonotonic` | `Time.time` |  |
| <a name="fld-client_ticket.issuedwall"></a>`issuedWall` | `DateTime.instant` |  |
| <a name="fld-client_ticket.maxearlydata"></a>`maxEarlyData` | `int` |  |
| <a name="fld-client_ticket.alpnprotocol"></a>`alpnProtocol` | `string option` |  |
| <a name="fld-client_ticket.servername"></a>`serverName` | `string option` |  |
| <a name="fld-client_ticket.extendedmastersecret"></a>`extendedMasterSecret` | `bool` |  |
| <a name="fld-client_ticket.peercertificates"></a>`peerCertificates` | `X509.certificate list` |  |

### <a name="type-ticket_state"></a>`ticket_state`

```sml
type ticket_state = {
  version : TlsTypes.version,
  cipherSuite : TlsTypes.cipher_suite,
  secret : Word8Vector.vector,
  issuedEpochSecs : IntInf.int,
  lifetimeSecs : int,
  ageAdd : Word32.word,
  maxEarlyData : int,
  alpnProtocol : string option,
  serverName : string option,
  extendedMasterSecret : bool,
  clientCertDer : Word8Vector.vector option
}
```

Server-side decrypted session payload encoded inside stateless tickets or session cache entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ticket_state.version"></a>`version` | `TlsTypes.version` |  |
| <a name="fld-ticket_state.ciphersuite"></a>`cipherSuite` | `TlsTypes.cipher_suite` |  |
| <a name="fld-ticket_state.secret"></a>`secret` | `Word8Vector.vector` |  |
| <a name="fld-ticket_state.issuedepochsecs"></a>`issuedEpochSecs` | `IntInf.int` |  |
| <a name="fld-ticket_state.lifetimesecs"></a>`lifetimeSecs` | `int` |  |
| <a name="fld-ticket_state.ageadd"></a>`ageAdd` | `Word32.word` |  |
| <a name="fld-ticket_state.maxearlydata"></a>`maxEarlyData` | `int` |  |
| <a name="fld-ticket_state.alpnprotocol"></a>`alpnProtocol` | `string option` |  |
| <a name="fld-ticket_state.servername"></a>`serverName` | `string option` |  |
| <a name="fld-ticket_state.extendedmastersecret"></a>`extendedMasterSecret` | `bool` |  |
| <a name="fld-ticket_state.clientcertder"></a>`clientCertDer` | `Word8Vector.vector option` |  |

### <a name="type-client_cache"></a>`client_cache`

```sml
type client_cache = {
  get : string -> client_ticket option,
  put : string * client_ticket -> unit,
  remove : string -> unit
}
```

Pluggable client session cache (`get` consumes TLS 1.3 tickets single-use to reduce linkability).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-client_cache.get"></a>`get` | `string -> client_ticket option` |  |
| <a name="fld-client_cache.put"></a>`put` | `string * client_ticket -> unit` |  |
| <a name="fld-client_cache.remove"></a>`remove` | `string -> unit` |  |

### <a name="type-ticket_key_ring"></a>`ticket_key_ring`

```sml
type ticket_key_ring
```

Rotating AES-256-GCM key ring for stateless server session tickets (RFC 8446 / RFC 5077).

### <a name="type-anti_replay"></a>`anti_replay`

```sml
type anti_replay
```

Bounded sliding-window anti-replay strike register for opt-in TLS 1.3 0-RTT early data.

### <a name="type-server_session_cache"></a>`server_session_cache`

```sml
type server_session_cache
```

Bounded server-side in-memory cache for TLS 1.2 `session_id` resumption.

### <a name="val-inmemoryclientcache"></a>`inMemoryClientCache`

```sml
val inMemoryClientCache : {maxEntries : int} -> client_cache
```

`inMemoryClientCache {maxEntries}` creates a bounded LRU client ticket cache consuming TLS 1.3 tickets once per `get`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inmemoryclientcache.maxentries"></a>`maxEntries` | `int` |  |

### <a name="val-newticketkeyring"></a>`newTicketKeyRing`

```sml
val newTicketKeyRing : CryptoRandom.source -> ticket_key_ring
```

`newTicketKeyRing rng` generates a fresh random 32-byte AES-256-GCM ticket sealing key ring.

### <a name="val-fromticketkeys"></a>`fromTicketKeys`

```sml
val fromTicketKeys : {current : Word8Vector.vector, previous : Word8Vector.vector list} -> ticket_key_ring
```

`fromTicketKeys {current, previous}` constructs a ticket key ring from explicit 32-byte AES-256 keys (e.g. shared across servers).

**Raises** [`TlsError.Error`](../sig/TLS_ERROR.md#exn-error) (`InvalidConfig`) if any key is not 32 bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromticketkeys.current"></a>`current` | `Word8Vector.vector` |  |
| <a name="fld-fromticketkeys.previous"></a>`previous` | `Word8Vector.vector list` |  |

### <a name="val-rotateticketkey"></a>`rotateTicketKey`

```sml
val rotateTicketKey : CryptoRandom.source * ticket_key_ring -> ticket_key_ring
```

`rotateTicketKey (rng, ring)` promotes a fresh random sealing key while keeping prior keys for decryption.

### <a name="val-sealticket"></a>`sealTicket`

```sml
val sealTicket : CryptoRandom.source * ticket_key_ring * ticket_state -> Word8Vector.vector
```

`sealTicket (rng, ring, st)` encrypts and authenticates `st` into an opaque stateless wire ticket.

### <a name="val-openticket"></a>`openTicket`

```sml
val openTicket : ticket_key_ring * Word8Vector.vector * IntInf.int -> ticket_state option
```

`openTicket (ring, raw, nowEpochSecs)` decrypts, authenticates, and checks wall-clock expiry of `raw`, returning [`NONE`](../../net/sig/NET_DEADLINE.md#val-never) if invalid or expired.

### <a name="val-newantireplay"></a>`newAntiReplay`

```sml
val newAntiReplay : {windowSecs : int, maxEntries : int} -> anti_replay
```

`newAntiReplay {windowSecs, maxEntries}` creates a bounded sliding-window 0-RTT anti-replay filter.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newantireplay.windowsecs"></a>`windowSecs` | `int` |  |
| <a name="fld-newantireplay.maxentries"></a>`maxEntries` | `int` |  |

### <a name="val-checkandrecordreplay"></a>`checkAndRecordReplay`

```sml
val checkAndRecordReplay : anti_replay * Word8Vector.vector * Time.time -> bool
```

`checkAndRecordReplay (ar, key, nowMonotonic)` returns `true` if `key` is fresh (recording it), or `false` if already seen within the window.

### <a name="val-inmemoryserversessioncache"></a>`inMemoryServerSessionCache`

```sml
val inMemoryServerSessionCache : {maxEntries : int, ttlSecs : int} -> server_session_cache
```

`inMemoryServerSessionCache {maxEntries, ttlSecs}` creates a bounded server-side TLS 1.2 session ID cache.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inmemoryserversessioncache.maxentries"></a>`maxEntries` | `int` |  |
| <a name="fld-inmemoryserversessioncache.ttlsecs"></a>`ttlSecs` | `int` |  |

### <a name="val-servercacheput"></a>`serverCachePut`

```sml
val serverCachePut : server_session_cache * Word8Vector.vector * ticket_state -> unit
```

`serverCachePut (cache, sessionId, st)` stores `st` under `sessionId`.

### <a name="val-servercacheget"></a>`serverCacheGet`

```sml
val serverCacheGet : server_session_cache * Word8Vector.vector * IntInf.int -> ticket_state option
```

`serverCacheGet (cache, sessionId, nowEpochSecs)` looks up a non-expired session by `sessionId`.

### <a name="val-servercacheremove"></a>`serverCacheRemove`

```sml
val serverCacheRemove : server_session_cache * Word8Vector.vector -> unit
```

`serverCacheRemove (cache, sessionId)` deletes any entry for `sessionId`.

## See also

[`TLS_CONFIG`](../sig/TLS_CONFIG.md), [`TLS_ENGINE`](../sig/TLS_ENGINE.md), [`TLS`](../sig/TLS.md)

---

<sub>Generated by runedoc from lib/tls/tls\_session\_sig.sml; do not edit.</sub>
