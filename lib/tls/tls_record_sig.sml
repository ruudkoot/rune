(* TLS 1.3 (RFC 8446 section 5) and TLS 1.2 AEAD (RFC 5246/5288/7905) record
   layer protection, pre-expanded `CryptoAead.ctx` cipher state, automatic
   record-limit tracking, and bounded 1-byte streaming record deframing.

   Area: Networking and protocols

   See also: `TLS_WIRE`, `TLS_KEY_SCHEDULE`, `TLS_ENGINE` *)
signature TLS_RECORD =
sig
  (* Per-direction record protection state (plaintext or pre-expanded TLS 1.3 / TLS 1.2 AEAD keys + 64-bit sequence counter). *)
  type cipher_state

  (* Incremental streaming TLS record deframer accepting arbitrary 1-byte or multi-record wire slices. *)
  type deframer

  (* Decrypted or plaintext TLS record returned by `openRecord`. *)
  type record = {
    contentType : TlsWire.content_type,
    legacyVersion : Word16.word,
    fragment : Word8Vector.vector
  }

  (* Maximum TLS plaintext fragment length (`16384` bytes, RFC 8446 section 5.1).

     Example: `TlsRecord.maxPlaintextLen = 16384` *)
  val maxPlaintextLen : int

  (* Maximum TLS 1.3 `TLSCiphertext` payload length (`16384 + 256 = 16640`, RFC 8446 section 5.2). *)
  val maxTls13CiphertextLen : int

  (* `plaintextState ()` creates an unprotected initial record cipher state. *)
  val plaintextState : unit -> cipher_state

  (* `tls13State {aead, key, iv}` creates a pre-expanded TLS 1.3 AEAD traffic key state with sequence counter `0`. *)
  val tls13State : {aead : CryptoAead.alg, key : Word8Vector.vector, iv : Word8Vector.vector} -> cipher_state

  (* `tls12AeadState {aead, key, implicitIv, explicitNonceStart}` creates a pre-expanded TLS 1.2 AEAD (AES-GCM or ChaCha20-Poly1305) state with sequence counter `0`. *)
  val tls12AeadState : {
    aead : CryptoAead.alg,
    key : Word8Vector.vector,
    implicitIv : Word8Vector.vector,
    explicitNonceStart : Word64.word
  } -> cipher_state

  (* `isEncrypted st` is `true` iff `st` has active AEAD traffic keys installed. *)
  val isEncrypted : cipher_state -> bool

  (* `seqNum st` returns the current 64-bit record sequence number on `st`. *)
  val seqNum : cipher_state -> Word64.word

  (* `needsKeyUpdate st` is `true` when `st` is approaching the AEAD safe confidentiality/integrity record limit (triggering TLS 1.3 `KeyUpdate`). *)
  val needsKeyUpdate : cipher_state -> bool

  (* `sealRecord spec` protects `plaintext` into a 5-byte-header TLS record and advances `state`'s sequence counter. *)
  val sealRecord : {
    state : cipher_state,
    contentType : TlsWire.content_type,
    legacyVersion : Word16.word,
    plaintext : Word8Vector.vector,
    padLen : int
  } -> Word8Vector.vector

  (* `openRecord spec` authenticates and decrypts one record, stripping TLS 1.3 inner padding and advancing sequence numbers.

     Raises: `TlsError.Error` (`BadRecordMac`, `RecordOverflow`, `UnexpectedMessage`, `DecodeError`). *)
  val openRecord : {
    state : cipher_state,
    maxFragmentLen : int,
    rawRecord : record
  } -> record

  (* `newDeframer {maxCiphertextLen}` creates a bounded streaming TLS record deframer. *)
  val newDeframer : {maxCiphertextLen : int} -> deframer

  (* `setMaxCiphertextLen (df, n)` updates the deframer's ciphertext overflow limit (e.g. tightening to `16640` once TLS 1.3 is negotiated). *)
  val setMaxCiphertextLen : deframer * int -> unit

  (* `feedDeframer (df, slice)` appends wire bytes into `df` without unbounded allocation. *)
  val feedDeframer : deframer * Word8VectorSlice.slice -> unit

  (* `nextRecord df` extracts the next complete 5-byte-framed record if available, or `NONE` if more bytes are needed.

     Raises: `TlsError.Error` (`RecordOverflow`, `UnexpectedMessage`, `ProtocolVersion`) on invalid record headers. *)
  val nextRecord : deframer -> record option

  (* `bufferedBytes df` returns the number of unconsumed wire bytes currently buffered in `df`. *)
  val bufferedBytes : deframer -> int
end
