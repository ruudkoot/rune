# signature TLS_KEY_SCHEDULE

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; **TLS_KEY_SCHEDULE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_key\_schedule\_sig.sml](../../../../lib/tls/tls_key_schedule_sig.sml) |

## Synopsis

```sml
signature TLS_KEY_SCHEDULE
structure TlsKeySchedule :> TLS_KEY_SCHEDULE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TlsKeySchedule`](../str/TlsKeySchedule.md) | TlsKeySchedule: Pure TLS 1.3 (RFC 8446) and TLS 1.2 (RFC 5246/7627/5705) key schedules and O(1)-memory immutable dual-hash transcripts (docs/plans/lib/tls.md, M4). | [lib/tls/tls\_key\_schedule.sml](../../../../lib/tls/tls_key_schedule.sml) |

Pure TLS 1.3 (RFC 8446 section 7) and TLS 1.2 (RFC 5246 section 5, RFC 7627
Extended Master Secret, RFC 5705 Keying Material Exporter) key schedules and
immutable streaming handshake transcripts.

## Contents

[TLS 1.3 Key Schedule (RFC 8446 sections 7.1-7.5)](#tls-13-key-schedule-rfc-8446-sections-71-75) &middot;
[TLS 1.2 Key Schedule (RFC 5246 / RFC 7627 / RFC 5705)](#tls-12-key-schedule-rfc-5246--rfc-7627--rfc-5705) &middot;
[Diagnostics](#diagnostics)

## Interface

<pre>
signature TLS_KEY_SCHEDULE =
sig
  type <a href="#type-transcript">transcript</a>
  val <a href="#val-emptytranscript">emptyTranscript</a> : transcript
  val <a href="#val-updatetranscript">updateTranscript</a> : transcript * Word8Vector.vector -&gt; transcript
  val <a href="#val-transcripthash">transcriptHash</a> : transcript * CryptoHash.alg -&gt; Word8Vector.vector
  val <a href="#val-replacewithmessagehash">replaceWithMessageHash</a> : transcript * CryptoHash.alg -&gt; transcript
  val <a href="#val-emptyhash">emptyHash</a> : CryptoHash.alg -&gt; Word8Vector.vector
  val <a href="#val-earlysecret">earlySecret</a> : {<a href="#fld-earlysecret.hash">hash</a> : CryptoHash.alg, <a href="#fld-earlysecret.psk">psk</a> : Word8Vector.vector option} -&gt; Word8Vector.vector
  val <a href="#val-binderkey">binderKey</a> : {<a href="#fld-binderkey.hash">hash</a> : CryptoHash.alg, <a href="#fld-binderkey.earlysecret">earlySecret</a> : Word8Vector.vector, <a href="#fld-binderkey.external">external</a> : bool} -&gt; Word8Vector.vector
  val <a href="#val-clientearlytrafficsecret">clientEarlyTrafficSecret</a> : {<a href="#fld-clientearlytrafficsecret.hash">hash</a> : CryptoHash.alg, <a href="#fld-clientearlytrafficsecret.earlysecret">earlySecret</a> : Word8Vector.vector, <a href="#fld-clientearlytrafficsecret.chhash">chHash</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-earlyexportermastersecret">earlyExporterMasterSecret</a> : {<a href="#fld-earlyexportermastersecret.hash">hash</a> : CryptoHash.alg, <a href="#fld-earlyexportermastersecret.earlysecret">earlySecret</a> : Word8Vector.vector, <a href="#fld-earlyexportermastersecret.chhash">chHash</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-handshakesecret">handshakeSecret</a> : {<a href="#fld-handshakesecret.hash">hash</a> : CryptoHash.alg, <a href="#fld-handshakesecret.earlysecret">earlySecret</a> : Word8Vector.vector, <a href="#fld-handshakesecret.sharedsecret">sharedSecret</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-handshaketrafficsecrets">handshakeTrafficSecrets</a> : {
    <a href="#fld-handshaketrafficsecrets.hash">hash</a> : CryptoHash.alg,
    <a href="#fld-handshaketrafficsecrets.handshakesecret">handshakeSecret</a> : Word8Vector.vector,
    <a href="#fld-handshaketrafficsecrets.chtoshhash">chToShHash</a> : Word8Vector.vector
  } -&gt; {client : Word8Vector.vector, server : Word8Vector.vector}
  val <a href="#val-mastersecret">masterSecret</a> : {<a href="#fld-mastersecret.hash">hash</a> : CryptoHash.alg, <a href="#fld-mastersecret.handshakesecret">handshakeSecret</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-apptrafficsecrets">appTrafficSecrets</a> : {
    <a href="#fld-apptrafficsecrets.hash">hash</a> : CryptoHash.alg,
    <a href="#fld-apptrafficsecrets.mastersecret">masterSecret</a> : Word8Vector.vector,
    <a href="#fld-apptrafficsecrets.chtosfhash">chToSfHash</a> : Word8Vector.vector
  } -&gt; {client : Word8Vector.vector, server : Word8Vector.vector, exporter : Word8Vector.vector}
  val <a href="#val-resumptionmastersecret">resumptionMasterSecret</a> : {<a href="#fld-resumptionmastersecret.hash">hash</a> : CryptoHash.alg, <a href="#fld-resumptionmastersecret.mastersecret">masterSecret</a> : Word8Vector.vector, <a href="#fld-resumptionmastersecret.chtocfhash">chToCfHash</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-resumptionpsk">resumptionPsk</a> : {<a href="#fld-resumptionpsk.hash">hash</a> : CryptoHash.alg, <a href="#fld-resumptionpsk.resumptionmaster">resumptionMaster</a> : Word8Vector.vector, <a href="#fld-resumptionpsk.ticketnonce">ticketNonce</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-traffickeyiv">trafficKeyIv</a> : {<a href="#fld-traffickeyiv.suite">suite</a> : TlsTypes.cipher_suite, <a href="#fld-traffickeyiv.secret">secret</a> : Word8Vector.vector} -&gt; {key : Word8Vector.vector, iv : Word8Vector.vector}
  val <a href="#val-nexttrafficsecret">nextTrafficSecret</a> : {<a href="#fld-nexttrafficsecret.hash">hash</a> : CryptoHash.alg, <a href="#fld-nexttrafficsecret.secret">secret</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-finishedkey">finishedKey</a> : {<a href="#fld-finishedkey.hash">hash</a> : CryptoHash.alg, <a href="#fld-finishedkey.basekey">baseKey</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-finishedverifydata">finishedVerifyData</a> : {<a href="#fld-finishedverifydata.hash">hash</a> : CryptoHash.alg, <a href="#fld-finishedverifydata.finishedkey">finishedKey</a> : Word8Vector.vector, <a href="#fld-finishedverifydata.transcripthash">transcriptHash</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-certverifyinput">certVerifyInput</a> : {<a href="#fld-certverifyinput.isserver">isServer</a> : bool, <a href="#fld-certverifyinput.transcripthash">transcriptHash</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-exportkeyingmaterial13">exportKeyingMaterial13</a> : {
    <a href="#fld-exportkeyingmaterial13.hash">hash</a> : CryptoHash.alg,
    <a href="#fld-exportkeyingmaterial13.exportermaster">exporterMaster</a> : Word8Vector.vector,
    <a href="#fld-exportkeyingmaterial13.label">label</a> : string,
    <a href="#fld-exportkeyingmaterial13.context">context</a> : Word8Vector.vector,
    <a href="#fld-exportkeyingmaterial13.length">length</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-tls12mastersecret">tls12MasterSecret</a> : {
    <a href="#fld-tls12mastersecret.hash">hash</a> : CryptoHash.alg,
    <a href="#fld-tls12mastersecret.premaster">preMaster</a> : Word8Vector.vector,
    <a href="#fld-tls12mastersecret.clientrandom">clientRandom</a> : Word8Vector.vector,
    <a href="#fld-tls12mastersecret.serverrandom">serverRandom</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-tls12extendedmastersecret">tls12ExtendedMasterSecret</a> : {
    <a href="#fld-tls12extendedmastersecret.hash">hash</a> : CryptoHash.alg,
    <a href="#fld-tls12extendedmastersecret.premaster">preMaster</a> : Word8Vector.vector,
    <a href="#fld-tls12extendedmastersecret.sessionhash">sessionHash</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-tls12keyblock">tls12KeyBlock</a> : {
    <a href="#fld-tls12keyblock.suite">suite</a> : TlsTypes.cipher_suite,
    <a href="#fld-tls12keyblock.mastersecret">masterSecret</a> : Word8Vector.vector,
    <a href="#fld-tls12keyblock.clientrandom">clientRandom</a> : Word8Vector.vector,
    <a href="#fld-tls12keyblock.serverrandom">serverRandom</a> : Word8Vector.vector
  } -&gt; {
    clientKey : Word8Vector.vector,
    serverKey : Word8Vector.vector,
    clientIv : Word8Vector.vector,
    serverIv : Word8Vector.vector
  }
  val <a href="#val-tls12verifydata">tls12VerifyData</a> : {
    <a href="#fld-tls12verifydata.hash">hash</a> : CryptoHash.alg,
    <a href="#fld-tls12verifydata.mastersecret">masterSecret</a> : Word8Vector.vector,
    <a href="#fld-tls12verifydata.isclient">isClient</a> : bool,
    <a href="#fld-tls12verifydata.transcripthash">transcriptHash</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-exportkeyingmaterial12">exportKeyingMaterial12</a> : {
    <a href="#fld-exportkeyingmaterial12.hash">hash</a> : CryptoHash.alg,
    <a href="#fld-exportkeyingmaterial12.mastersecret">masterSecret</a> : Word8Vector.vector,
    <a href="#fld-exportkeyingmaterial12.clientrandom">clientRandom</a> : Word8Vector.vector,
    <a href="#fld-exportkeyingmaterial12.serverrandom">serverRandom</a> : Word8Vector.vector,
    <a href="#fld-exportkeyingmaterial12.label">label</a> : string,
    <a href="#fld-exportkeyingmaterial12.context">context</a> : Word8Vector.vector option,
    <a href="#fld-exportkeyingmaterial12.length">length</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-formatkeylogline">formatKeyLogLine</a> : {
    <a href="#fld-formatkeylogline.label">label</a> : string,
    <a href="#fld-formatkeylogline.clientrandom">clientRandom</a> : Word8Vector.vector,
    <a href="#fld-formatkeylogline.secret">secret</a> : Word8Vector.vector
  } -&gt; string
end
</pre>

### <a name="type-transcript"></a>`transcript`

```sml
type transcript
```

Immutable running handshake transcript tracking both SHA-256 and SHA-384 in \$O(1)\$ space.

### <a name="val-emptytranscript"></a>`emptyTranscript`

```sml
val emptyTranscript : transcript
```

Empty initial handshake transcript.

### <a name="val-updatetranscript"></a>`updateTranscript`

```sml
val updateTranscript : transcript * Word8Vector.vector -> transcript
```

`updateTranscript (tr, msgBytes)` appends a framed handshake message into `tr`.

### <a name="val-transcripthash"></a>`transcriptHash`

```sml
val transcriptHash : transcript * CryptoHash.alg -> Word8Vector.vector
```

`transcriptHash (tr, hash)` computes the current transcript digest under `hash` ([`CryptoHash.Sha256`](../../crypto/sig/CRYPTO_HASH.md#con-sha256) or [`CryptoHash.Sha384`](../../crypto/sig/CRYPTO_HASH.md#con-sha384)).

### <a name="val-replacewithmessagehash"></a>`replaceWithMessageHash`

```sml
val replaceWithMessageHash : transcript * CryptoHash.alg -> transcript
```

`replaceWithMessageHash (tr, hash)` applies RFC 8446 section 4.4.1 `HelloRetryRequest` `message_hash` compression.

## TLS 1.3 Key Schedule (RFC 8446 sections 7.1-7.5)

### <a name="val-emptyhash"></a>`emptyHash`

```sml
val emptyHash : CryptoHash.alg -> Word8Vector.vector
```

`emptyHash hash` returns `Hash("")` for `hash`.

### <a name="val-earlysecret"></a>`earlySecret`

```sml
val earlySecret : {hash : CryptoHash.alg, psk : Word8Vector.vector option} -> Word8Vector.vector
```

`earlySecret {hash, psk}` computes `HKDF-Extract(0, psk or 0)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-earlysecret.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-earlysecret.psk"></a>`psk` | `Word8Vector.vector option` |  |

### <a name="val-binderkey"></a>`binderKey`

```sml
val binderKey : {hash : CryptoHash.alg, earlySecret : Word8Vector.vector, external : bool} -> Word8Vector.vector
```

`binderKey {hash, earlySecret, external}` computes `Derive-Secret(earlySecret, "ext binder" | "res binder", "")`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-binderkey.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-binderkey.earlysecret"></a>`earlySecret` | `Word8Vector.vector` |  |
| <a name="fld-binderkey.external"></a>`external` | `bool` |  |

### <a name="val-clientearlytrafficsecret"></a>`clientEarlyTrafficSecret`

```sml
val clientEarlyTrafficSecret : {hash : CryptoHash.alg, earlySecret : Word8Vector.vector, chHash : Word8Vector.vector} -> Word8Vector.vector
```

`clientEarlyTrafficSecret {hash, earlySecret, chHash}` computes `Derive-Secret(earlySecret, "c e traffic", chHash)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clientearlytrafficsecret.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-clientearlytrafficsecret.earlysecret"></a>`earlySecret` | `Word8Vector.vector` |  |
| <a name="fld-clientearlytrafficsecret.chhash"></a>`chHash` | `Word8Vector.vector` |  |

### <a name="val-earlyexportermastersecret"></a>`earlyExporterMasterSecret`

```sml
val earlyExporterMasterSecret : {hash : CryptoHash.alg, earlySecret : Word8Vector.vector, chHash : Word8Vector.vector} -> Word8Vector.vector
```

`earlyExporterMasterSecret {hash, earlySecret, chHash}` computes `Derive-Secret(earlySecret, "e exp master", chHash)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-earlyexportermastersecret.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-earlyexportermastersecret.earlysecret"></a>`earlySecret` | `Word8Vector.vector` |  |
| <a name="fld-earlyexportermastersecret.chhash"></a>`chHash` | `Word8Vector.vector` |  |

### <a name="val-handshakesecret"></a>`handshakeSecret`

```sml
val handshakeSecret : {hash : CryptoHash.alg, earlySecret : Word8Vector.vector, sharedSecret : Word8Vector.vector} -> Word8Vector.vector
```

`handshakeSecret {hash, earlySecret, sharedSecret}` computes `HKDF-Extract(Derive-Secret(earlySecret, "derived", ""), sharedSecret)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-handshakesecret.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-handshakesecret.earlysecret"></a>`earlySecret` | `Word8Vector.vector` |  |
| <a name="fld-handshakesecret.sharedsecret"></a>`sharedSecret` | `Word8Vector.vector` |  |

### <a name="val-handshaketrafficsecrets"></a>`handshakeTrafficSecrets`

```sml
val handshakeTrafficSecrets : {
  hash : CryptoHash.alg,
  handshakeSecret : Word8Vector.vector,
  chToShHash : Word8Vector.vector
} -> {client : Word8Vector.vector, server : Word8Vector.vector}
```

`handshakeTrafficSecrets {hash, handshakeSecret, chToShHash}` returns `{client, server}` handshake traffic secrets.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-handshaketrafficsecrets.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-handshaketrafficsecrets.handshakesecret"></a>`handshakeSecret` | `Word8Vector.vector` |  |
| <a name="fld-handshaketrafficsecrets.chtoshhash"></a>`chToShHash` | `Word8Vector.vector` |  |

### <a name="val-mastersecret"></a>`masterSecret`

```sml
val masterSecret : {hash : CryptoHash.alg, handshakeSecret : Word8Vector.vector} -> Word8Vector.vector
```

`masterSecret {hash, handshakeSecret}` computes `HKDF-Extract(Derive-Secret(handshakeSecret, "derived", ""), 0)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mastersecret.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-mastersecret.handshakesecret"></a>`handshakeSecret` | `Word8Vector.vector` |  |

### <a name="val-apptrafficsecrets"></a>`appTrafficSecrets`

```sml
val appTrafficSecrets : {
  hash : CryptoHash.alg,
  masterSecret : Word8Vector.vector,
  chToSfHash : Word8Vector.vector
} -> {client : Word8Vector.vector, server : Word8Vector.vector, exporter : Word8Vector.vector}
```

`appTrafficSecrets {hash, masterSecret, chToSfHash}` returns `{client, server, exporter}` application secrets.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-apptrafficsecrets.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-apptrafficsecrets.mastersecret"></a>`masterSecret` | `Word8Vector.vector` |  |
| <a name="fld-apptrafficsecrets.chtosfhash"></a>`chToSfHash` | `Word8Vector.vector` |  |

### <a name="val-resumptionmastersecret"></a>`resumptionMasterSecret`

```sml
val resumptionMasterSecret : {hash : CryptoHash.alg, masterSecret : Word8Vector.vector, chToCfHash : Word8Vector.vector} -> Word8Vector.vector
```

`resumptionMasterSecret {hash, masterSecret, chToCfHash}` computes `Derive-Secret(masterSecret, "res master", chToCfHash)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resumptionmastersecret.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-resumptionmastersecret.mastersecret"></a>`masterSecret` | `Word8Vector.vector` |  |
| <a name="fld-resumptionmastersecret.chtocfhash"></a>`chToCfHash` | `Word8Vector.vector` |  |

### <a name="val-resumptionpsk"></a>`resumptionPsk`

```sml
val resumptionPsk : {hash : CryptoHash.alg, resumptionMaster : Word8Vector.vector, ticketNonce : Word8Vector.vector} -> Word8Vector.vector
```

`resumptionPsk {hash, resumptionMaster, ticketNonce}` computes the per-ticket PSK (`"resumption"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resumptionpsk.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-resumptionpsk.resumptionmaster"></a>`resumptionMaster` | `Word8Vector.vector` |  |
| <a name="fld-resumptionpsk.ticketnonce"></a>`ticketNonce` | `Word8Vector.vector` |  |

### <a name="val-traffickeyiv"></a>`trafficKeyIv`

```sml
val trafficKeyIv : {suite : TlsTypes.cipher_suite, secret : Word8Vector.vector} -> {key : Word8Vector.vector, iv : Word8Vector.vector}
```

`trafficKeyIv {suite, secret}` expands TLS 1.3 AEAD `{key, iv}` (`"key"`, `"iv"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traffickeyiv.suite"></a>`suite` | `TlsTypes.cipher_suite` |  |
| <a name="fld-traffickeyiv.secret"></a>`secret` | `Word8Vector.vector` |  |

### <a name="val-nexttrafficsecret"></a>`nextTrafficSecret`

```sml
val nextTrafficSecret : {hash : CryptoHash.alg, secret : Word8Vector.vector} -> Word8Vector.vector
```

`nextTrafficSecret {hash, secret}` rotates a TLS 1.3 application traffic secret (`"traffic upd"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nexttrafficsecret.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-nexttrafficsecret.secret"></a>`secret` | `Word8Vector.vector` |  |

### <a name="val-finishedkey"></a>`finishedKey`

```sml
val finishedKey : {hash : CryptoHash.alg, baseKey : Word8Vector.vector} -> Word8Vector.vector
```

`finishedKey {hash, baseKey}` computes `HKDF-Expand-Label(baseKey, "finished", "", Hash.length)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-finishedkey.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-finishedkey.basekey"></a>`baseKey` | `Word8Vector.vector` |  |

### <a name="val-finishedverifydata"></a>`finishedVerifyData`

```sml
val finishedVerifyData : {hash : CryptoHash.alg, finishedKey : Word8Vector.vector, transcriptHash : Word8Vector.vector} -> Word8Vector.vector
```

`finishedVerifyData {hash, finishedKey, transcriptHash}` computes `HMAC(finishedKey, transcriptHash)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-finishedverifydata.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-finishedverifydata.finishedkey"></a>`finishedKey` | `Word8Vector.vector` |  |
| <a name="fld-finishedverifydata.transcripthash"></a>`transcriptHash` | `Word8Vector.vector` |  |

### <a name="val-certverifyinput"></a>`certVerifyInput`

```sml
val certVerifyInput : {isServer : bool, transcriptHash : Word8Vector.vector} -> Word8Vector.vector
```

`certVerifyInput {isServer, transcriptHash}` constructs the exact RFC 8446 section 4.4.3 `CertificateVerify` signing input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-certverifyinput.isserver"></a>`isServer` | `bool` |  |
| <a name="fld-certverifyinput.transcripthash"></a>`transcriptHash` | `Word8Vector.vector` |  |

### <a name="val-exportkeyingmaterial13"></a>`exportKeyingMaterial13`

```sml
val exportKeyingMaterial13 : {
  hash : CryptoHash.alg,
  exporterMaster : Word8Vector.vector,
  label : string,
  context : Word8Vector.vector,
  length : int
} -> Word8Vector.vector
```

`exportKeyingMaterial13 spec` derives [`length`](../../basis/sig/LIST.md#val-length) bytes per RFC 8446 section 7.5 (`"exporter"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportkeyingmaterial13.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-exportkeyingmaterial13.exportermaster"></a>`exporterMaster` | `Word8Vector.vector` |  |
| <a name="fld-exportkeyingmaterial13.label"></a>`label` | `string` |  |
| <a name="fld-exportkeyingmaterial13.context"></a>`context` | `Word8Vector.vector` |  |
| <a name="fld-exportkeyingmaterial13.length"></a>`length` | `int` |  |

## TLS 1.2 Key Schedule (RFC 5246 / RFC 7627 / RFC 5705)

### <a name="val-tls12mastersecret"></a>`tls12MasterSecret`

```sml
val tls12MasterSecret : {
  hash : CryptoHash.alg,
  preMaster : Word8Vector.vector,
  clientRandom : Word8Vector.vector,
  serverRandom : Word8Vector.vector
} -> Word8Vector.vector
```

`tls12MasterSecret spec` derives the 48-byte TLS 1.2 master secret (`"master secret"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls12mastersecret.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-tls12mastersecret.premaster"></a>`preMaster` | `Word8Vector.vector` |  |
| <a name="fld-tls12mastersecret.clientrandom"></a>`clientRandom` | `Word8Vector.vector` |  |
| <a name="fld-tls12mastersecret.serverrandom"></a>`serverRandom` | `Word8Vector.vector` |  |

### <a name="val-tls12extendedmastersecret"></a>`tls12ExtendedMasterSecret`

```sml
val tls12ExtendedMasterSecret : {
  hash : CryptoHash.alg,
  preMaster : Word8Vector.vector,
  sessionHash : Word8Vector.vector
} -> Word8Vector.vector
```

`tls12ExtendedMasterSecret spec` derives the 48-byte RFC 7627 Extended Master Secret (`"extended master secret"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls12extendedmastersecret.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-tls12extendedmastersecret.premaster"></a>`preMaster` | `Word8Vector.vector` |  |
| <a name="fld-tls12extendedmastersecret.sessionhash"></a>`sessionHash` | `Word8Vector.vector` |  |

### <a name="val-tls12keyblock"></a>`tls12KeyBlock`

```sml
val tls12KeyBlock : {
  suite : TlsTypes.cipher_suite,
  masterSecret : Word8Vector.vector,
  clientRandom : Word8Vector.vector,
  serverRandom : Word8Vector.vector
} -> {
  clientKey : Word8Vector.vector,
  serverKey : Word8Vector.vector,
  clientIv : Word8Vector.vector,
  serverIv : Word8Vector.vector
}
```

`tls12KeyBlock spec` expands client/server AEAD keys and implicit IVs/salts (`"key expansion"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls12keyblock.suite"></a>`suite` | `TlsTypes.cipher_suite` |  |
| <a name="fld-tls12keyblock.mastersecret"></a>`masterSecret` | `Word8Vector.vector` |  |
| <a name="fld-tls12keyblock.clientrandom"></a>`clientRandom` | `Word8Vector.vector` |  |
| <a name="fld-tls12keyblock.serverrandom"></a>`serverRandom` | `Word8Vector.vector` |  |

### <a name="val-tls12verifydata"></a>`tls12VerifyData`

```sml
val tls12VerifyData : {
  hash : CryptoHash.alg,
  masterSecret : Word8Vector.vector,
  isClient : bool,
  transcriptHash : Word8Vector.vector
} -> Word8Vector.vector
```

`tls12VerifyData spec` derives the 12-byte TLS 1.2 `Finished` `verify_data`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls12verifydata.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-tls12verifydata.mastersecret"></a>`masterSecret` | `Word8Vector.vector` |  |
| <a name="fld-tls12verifydata.isclient"></a>`isClient` | `bool` |  |
| <a name="fld-tls12verifydata.transcripthash"></a>`transcriptHash` | `Word8Vector.vector` |  |

### <a name="val-exportkeyingmaterial12"></a>`exportKeyingMaterial12`

```sml
val exportKeyingMaterial12 : {
  hash : CryptoHash.alg,
  masterSecret : Word8Vector.vector,
  clientRandom : Word8Vector.vector,
  serverRandom : Word8Vector.vector,
  label : string,
  context : Word8Vector.vector option,
  length : int
} -> Word8Vector.vector
```

`exportKeyingMaterial12 spec` derives [`length`](../../basis/sig/LIST.md#val-length) bytes per RFC 5705.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportkeyingmaterial12.hash"></a>`hash` | `CryptoHash.alg` |  |
| <a name="fld-exportkeyingmaterial12.mastersecret"></a>`masterSecret` | `Word8Vector.vector` |  |
| <a name="fld-exportkeyingmaterial12.clientrandom"></a>`clientRandom` | `Word8Vector.vector` |  |
| <a name="fld-exportkeyingmaterial12.serverrandom"></a>`serverRandom` | `Word8Vector.vector` |  |
| <a name="fld-exportkeyingmaterial12.label"></a>`label` | `string` |  |
| <a name="fld-exportkeyingmaterial12.context"></a>`context` | `Word8Vector.vector option` |  |
| <a name="fld-exportkeyingmaterial12.length"></a>`length` | `int` |  |

## Diagnostics

### <a name="val-formatkeylogline"></a>`formatKeyLogLine`

```sml
val formatKeyLogLine : {
  label : string,
  clientRandom : Word8Vector.vector,
  secret : Word8Vector.vector
} -> string
```

`formatKeyLogLine {label, clientRandom, secret}` formats one NSS `SSLKEYLOGFILE` line.

**Example** `String.isPrefix "CLIENT_RANDOM " (TlsKeySchedule.formatKeyLogLine {label = "CLIENT_RANDOM", clientRandom = Word8Vector.fromList [0w1], secret = Word8Vector.fromList [0w2]})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatkeylogline.label"></a>`label` | `string` |  |
| <a name="fld-formatkeylogline.clientrandom"></a>`clientRandom` | `Word8Vector.vector` |  |
| <a name="fld-formatkeylogline.secret"></a>`secret` | `Word8Vector.vector` |  |

## See also

[`TLS_TYPES`](../sig/TLS_TYPES.md), [`TLS_RECORD`](../sig/TLS_RECORD.md), [`TLS_ENGINE`](../sig/TLS_ENGINE.md), [`TLS_QUIC`](../sig/TLS_QUIC.md)

---

<sub>Generated by runedoc from lib/tls/tls\_key\_schedule\_sig.sml; do not edit.</sub>
