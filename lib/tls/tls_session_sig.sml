(* TLS 1.3 and TLS 1.2 session resumption caches, stateless AES-256-GCM
   rotating ticket key rings, and bounded 0-RTT anti-replay strike registers.

   Area: Networking and protocols

   See also: `TLS_CONFIG`, `TLS_ENGINE`, `TLS` *)
signature TLS_SESSION =
sig
  (* Client-side resumable session ticket (TLS 1.3 PSK or TLS 1.2 ticket/session ID). *)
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

  (* Server-side decrypted session payload encoded inside stateless tickets or session cache entries. *)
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

  (* Pluggable client session cache (`get` consumes TLS 1.3 tickets single-use to reduce linkability). *)
  type client_cache = {
    get : string -> client_ticket option,
    put : string * client_ticket -> unit,
    remove : string -> unit
  }

  (* Rotating AES-256-GCM key ring for stateless server session tickets (RFC 8446 / RFC 5077). *)
  type ticket_key_ring

  (* Bounded sliding-window anti-replay strike register for opt-in TLS 1.3 0-RTT early data. *)
  type anti_replay

  (* Bounded server-side in-memory cache for TLS 1.2 `session_id` resumption. *)
  type server_session_cache

  (* `inMemoryClientCache {maxEntries}` creates a bounded LRU client ticket cache consuming TLS 1.3 tickets once per `get`. *)
  val inMemoryClientCache : {maxEntries : int} -> client_cache

  (* `newTicketKeyRing rng` generates a fresh random 32-byte AES-256-GCM ticket sealing key ring. *)
  val newTicketKeyRing : CryptoRandom.source -> ticket_key_ring

  (* `fromTicketKeys {current, previous}` constructs a ticket key ring from explicit 32-byte AES-256 keys (e.g. shared across servers).

     Raises: `TlsError.Error` (`InvalidConfig`) if any key is not 32 bytes. *)
  val fromTicketKeys : {current : Word8Vector.vector, previous : Word8Vector.vector list} -> ticket_key_ring

  (* `rotateTicketKey (rng, ring)` promotes a fresh random sealing key while keeping prior keys for decryption. *)
  val rotateTicketKey : CryptoRandom.source * ticket_key_ring -> ticket_key_ring

  (* `sealTicket (rng, ring, st)` encrypts and authenticates `st` into an opaque stateless wire ticket. *)
  val sealTicket : CryptoRandom.source * ticket_key_ring * ticket_state -> Word8Vector.vector

  (* `openTicket (ring, raw, nowEpochSecs)` decrypts, authenticates, and checks wall-clock expiry of `raw`, returning `NONE` if invalid or expired. *)
  val openTicket : ticket_key_ring * Word8Vector.vector * IntInf.int -> ticket_state option

  (* `newAntiReplay {windowSecs, maxEntries}` creates a bounded sliding-window 0-RTT anti-replay filter. *)
  val newAntiReplay : {windowSecs : int, maxEntries : int} -> anti_replay

  (* `checkAndRecordReplay (ar, key, nowMonotonic)` returns `true` if `key` is fresh (recording it), or `false` if already seen within the window. *)
  val checkAndRecordReplay : anti_replay * Word8Vector.vector * Time.time -> bool

  (* `inMemoryServerSessionCache {maxEntries, ttlSecs}` creates a bounded server-side TLS 1.2 session ID cache. *)
  val inMemoryServerSessionCache : {maxEntries : int, ttlSecs : int} -> server_session_cache

  (* `serverCachePut (cache, sessionId, st)` stores `st` under `sessionId`. *)
  val serverCachePut : server_session_cache * Word8Vector.vector * ticket_state -> unit

  (* `serverCacheGet (cache, sessionId, nowEpochSecs)` looks up a non-expired session by `sessionId`. *)
  val serverCacheGet : server_session_cache * Word8Vector.vector * IntInf.int -> ticket_state option

  (* `serverCacheRemove (cache, sessionId)` deletes any entry for `sessionId`. *)
  val serverCacheRemove : server_session_cache * Word8Vector.vector -> unit
end
