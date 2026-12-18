# signature TLS_RECORD

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; **TLS_RECORD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_record\_sig.sml](../../../../lib/tls/tls_record_sig.sml) |

## Synopsis

```sml
signature TLS_RECORD
structure TlsRecord :> TLS_RECORD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TlsRecord`](../str/TlsRecord.md) | TlsRecord: TLS 1.3 and TLS 1.2 AEAD record protection using pre-expanded CryptoAead.ctx plus bounded streaming deframer (docs/plans/lib/tls.md, M3). | [lib/tls/tls\_record.sml](../../../../lib/tls/tls_record.sml) |

TLS 1.3 (RFC 8446 section 5) and TLS 1.2 AEAD (RFC 5246/5288/7905) record
layer protection, pre-expanded [`CryptoAead.ctx`](../../crypto/sig/CRYPTO_AEAD.md#type-ctx) cipher state, automatic
record-limit tracking, and bounded 1-byte streaming record deframing.

## Interface

<pre>
signature TLS_RECORD =
sig
  type <a href="#type-cipher_state">cipher_state</a>
  type <a href="#type-deframer">deframer</a>
  type <a href="#type-record">record</a> = {
    <a href="#fld-record.contenttype">contentType</a> : TlsWire.content_type,
    <a href="#fld-record.legacyversion">legacyVersion</a> : Word16.word,
    <a href="#fld-record.fragment">fragment</a> : Word8Vector.vector
  }
  val <a href="#val-maxplaintextlen">maxPlaintextLen</a> : int
  val <a href="#val-maxtls13ciphertextlen">maxTls13CiphertextLen</a> : int
  val <a href="#val-plaintextstate">plaintextState</a> : unit -&gt; cipher_state
  val <a href="#val-tls13state">tls13State</a> : {<a href="#fld-tls13state.aead">aead</a> : CryptoAead.alg, <a href="#fld-tls13state.key">key</a> : Word8Vector.vector, <a href="#fld-tls13state.iv">iv</a> : Word8Vector.vector} -&gt; cipher_state
  val <a href="#val-tls12aeadstate">tls12AeadState</a> : {
    <a href="#fld-tls12aeadstate.aead">aead</a> : CryptoAead.alg,
    <a href="#fld-tls12aeadstate.key">key</a> : Word8Vector.vector,
    <a href="#fld-tls12aeadstate.implicitiv">implicitIv</a> : Word8Vector.vector,
    <a href="#fld-tls12aeadstate.explicitnoncestart">explicitNonceStart</a> : Word64.word
  } -&gt; cipher_state
  val <a href="#val-isencrypted">isEncrypted</a> : cipher_state -&gt; bool
  val <a href="#val-seqnum">seqNum</a> : cipher_state -&gt; Word64.word
  val <a href="#val-needskeyupdate">needsKeyUpdate</a> : cipher_state -&gt; bool
  val <a href="#val-sealrecord">sealRecord</a> : {
    <a href="#fld-sealrecord.state">state</a> : cipher_state,
    <a href="#fld-sealrecord.contenttype">contentType</a> : TlsWire.content_type,
    <a href="#fld-sealrecord.legacyversion">legacyVersion</a> : Word16.word,
    <a href="#fld-sealrecord.plaintext">plaintext</a> : Word8Vector.vector,
    <a href="#fld-sealrecord.padlen">padLen</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-openrecord">openRecord</a> : {
    <a href="#fld-openrecord.state">state</a> : cipher_state,
    <a href="#fld-openrecord.maxfragmentlen">maxFragmentLen</a> : int,
    <a href="#fld-openrecord.rawrecord">rawRecord</a> : record
  } -&gt; record
  val <a href="#val-newdeframer">newDeframer</a> : {<a href="#fld-newdeframer.maxciphertextlen">maxCiphertextLen</a> : int} -&gt; deframer
  val <a href="#val-setmaxciphertextlen">setMaxCiphertextLen</a> : deframer * int -&gt; unit
  val <a href="#val-feeddeframer">feedDeframer</a> : deframer * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-nextrecord">nextRecord</a> : deframer -&gt; record option
  val <a href="#val-bufferedbytes">bufferedBytes</a> : deframer -&gt; int
end
</pre>

### <a name="type-cipher_state"></a>`cipher_state`

```sml
type cipher_state
```

Per-direction record protection state (plaintext or pre-expanded TLS 1.3 / TLS 1.2 AEAD keys + 64-bit sequence counter).

### <a name="type-deframer"></a>`deframer`

```sml
type deframer
```

Incremental streaming TLS record deframer accepting arbitrary 1-byte or multi-record wire slices.

### <a name="type-record"></a>`record`

```sml
type record = {
  contentType : TlsWire.content_type,
  legacyVersion : Word16.word,
  fragment : Word8Vector.vector
}
```

Decrypted or plaintext TLS record returned by [`openRecord`](#val-openrecord).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-record.contenttype"></a>`contentType` | `TlsWire.content_type` |  |
| <a name="fld-record.legacyversion"></a>`legacyVersion` | `Word16.word` |  |
| <a name="fld-record.fragment"></a>`fragment` | `Word8Vector.vector` |  |

### <a name="val-maxplaintextlen"></a>`maxPlaintextLen`

```sml
val maxPlaintextLen : int
```

Maximum TLS plaintext fragment length (`16384` bytes, RFC 8446 section 5.1).

**Example** `TlsRecord.maxPlaintextLen = 16384`

### <a name="val-maxtls13ciphertextlen"></a>`maxTls13CiphertextLen`

```sml
val maxTls13CiphertextLen : int
```

Maximum TLS 1.3 `TLSCiphertext` payload length (`16384 + 256 = 16640`, RFC 8446 section 5.2).

### <a name="val-plaintextstate"></a>`plaintextState`

```sml
val plaintextState : unit -> cipher_state
```

`plaintextState ()` creates an unprotected initial record cipher state.

### <a name="val-tls13state"></a>`tls13State`

```sml
val tls13State : {aead : CryptoAead.alg, key : Word8Vector.vector, iv : Word8Vector.vector} -> cipher_state
```

`tls13State {aead, key, iv}` creates a pre-expanded TLS 1.3 AEAD traffic key state with sequence counter `0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls13state.aead"></a>`aead` | `CryptoAead.alg` |  |
| <a name="fld-tls13state.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-tls13state.iv"></a>`iv` | `Word8Vector.vector` |  |

### <a name="val-tls12aeadstate"></a>`tls12AeadState`

```sml
val tls12AeadState : {
  aead : CryptoAead.alg,
  key : Word8Vector.vector,
  implicitIv : Word8Vector.vector,
  explicitNonceStart : Word64.word
} -> cipher_state
```

`tls12AeadState {aead, key, implicitIv, explicitNonceStart}` creates a pre-expanded TLS 1.2 AEAD (AES-GCM or ChaCha20-Poly1305) state with sequence counter `0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls12aeadstate.aead"></a>`aead` | `CryptoAead.alg` |  |
| <a name="fld-tls12aeadstate.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-tls12aeadstate.implicitiv"></a>`implicitIv` | `Word8Vector.vector` |  |
| <a name="fld-tls12aeadstate.explicitnoncestart"></a>`explicitNonceStart` | `Word64.word` |  |

### <a name="val-isencrypted"></a>`isEncrypted`

```sml
val isEncrypted : cipher_state -> bool
```

`isEncrypted st` is `true` iff `st` has active AEAD traffic keys installed.

### <a name="val-seqnum"></a>`seqNum`

```sml
val seqNum : cipher_state -> Word64.word
```

`seqNum st` returns the current 64-bit record sequence number on `st`.

### <a name="val-needskeyupdate"></a>`needsKeyUpdate`

```sml
val needsKeyUpdate : cipher_state -> bool
```

`needsKeyUpdate st` is `true` when `st` is approaching the AEAD safe confidentiality/integrity record limit (triggering TLS 1.3 `KeyUpdate`).

### <a name="val-sealrecord"></a>`sealRecord`

```sml
val sealRecord : {
  state : cipher_state,
  contentType : TlsWire.content_type,
  legacyVersion : Word16.word,
  plaintext : Word8Vector.vector,
  padLen : int
} -> Word8Vector.vector
```

`sealRecord spec` protects `plaintext` into a 5-byte-header TLS record and advances `state`'s sequence counter.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sealrecord.state"></a>`state` | `cipher_state` |  |
| <a name="fld-sealrecord.contenttype"></a>`contentType` | `TlsWire.content_type` |  |
| <a name="fld-sealrecord.legacyversion"></a>`legacyVersion` | `Word16.word` |  |
| <a name="fld-sealrecord.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |
| <a name="fld-sealrecord.padlen"></a>`padLen` | `int` |  |

### <a name="val-openrecord"></a>`openRecord`

```sml
val openRecord : {
  state : cipher_state,
  maxFragmentLen : int,
  rawRecord : record
} -> record
```

`openRecord spec` authenticates and decrypts one record, stripping TLS 1.3 inner padding and advancing sequence numbers.

**Raises** [`TlsError.Error`](../sig/TLS_ERROR.md#exn-error) (`BadRecordMac`, `RecordOverflow`, `UnexpectedMessage`, `DecodeError`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openrecord.state"></a>`state` | `cipher_state` |  |
| <a name="fld-openrecord.maxfragmentlen"></a>`maxFragmentLen` | `int` |  |
| <a name="fld-openrecord.rawrecord"></a>`rawRecord` | `record` |  |

### <a name="val-newdeframer"></a>`newDeframer`

```sml
val newDeframer : {maxCiphertextLen : int} -> deframer
```

`newDeframer {maxCiphertextLen}` creates a bounded streaming TLS record deframer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newdeframer.maxciphertextlen"></a>`maxCiphertextLen` | `int` |  |

### <a name="val-setmaxciphertextlen"></a>`setMaxCiphertextLen`

```sml
val setMaxCiphertextLen : deframer * int -> unit
```

`setMaxCiphertextLen (df, n)` updates the deframer's ciphertext overflow limit (e.g. tightening to `16640` once TLS 1.3 is negotiated).

### <a name="val-feeddeframer"></a>`feedDeframer`

```sml
val feedDeframer : deframer * Word8VectorSlice.slice -> unit
```

`feedDeframer (df, slice)` appends wire bytes into `df` without unbounded allocation.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : deframer -> record option
```

`nextRecord df` extracts the next complete 5-byte-framed record if available, or [`NONE`](../../net/sig/NET_DEADLINE.md#val-never) if more bytes are needed.

**Raises** [`TlsError.Error`](../sig/TLS_ERROR.md#exn-error) (`RecordOverflow`, `UnexpectedMessage`, `ProtocolVersion`) on invalid record headers.

### <a name="val-bufferedbytes"></a>`bufferedBytes`

```sml
val bufferedBytes : deframer -> int
```

`bufferedBytes df` returns the number of unconsumed wire bytes currently buffered in `df`.

## See also

[`TLS_WIRE`](../sig/TLS_WIRE.md), [`TLS_KEY_SCHEDULE`](../sig/TLS_KEY_SCHEDULE.md), [`TLS_ENGINE`](../sig/TLS_ENGINE.md)

---

<sub>Generated by runedoc from lib/tls/tls\_record\_sig.sml; do not edit.</sub>
