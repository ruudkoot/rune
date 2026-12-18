# structure TlsKeySchedule

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **TlsKeySchedule**

|  |  |
| --- | --- |
| Signature | [`TLS_KEY_SCHEDULE`](../sig/TLS_KEY_SCHEDULE.md) |
| Status | required |
| Members | 28 |
| Tests | not listed |
| Source | [lib/tls/tls\_key\_schedule.sml](../../../../lib/tls/tls_key_schedule.sml) |

## Synopsis

```sml
structure TlsKeySchedule :> TLS_KEY_SCHEDULE
```

TlsKeySchedule: Pure TLS 1.3 (RFC 8446) and TLS 1.2 (RFC 5246/7627/5705)
key schedules and O(1)-memory immutable dual-hash transcripts
(docs/plans/lib/tls.md, M4).

## Members

What each means is on [`TLS_KEY_SCHEDULE`](../sig/TLS_KEY_SCHEDULE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`transcript`](../sig/TLS_KEY_SCHEDULE.md#type-transcript) | *a type of its own* |
| val | [`appTrafficSecrets`](../sig/TLS_KEY_SCHEDULE.md#val-apptrafficsecrets) | `{chToSfHash : Word8Vector.vector, hash : CryptoHash.alg, masterSecret : Word8Vector.vector} -> {client : Word8Vector.vector, exporter : Word8Vector.vector, server : Word8Vector.vector}` |
| val | [`binderKey`](../sig/TLS_KEY_SCHEDULE.md#val-binderkey) | `{earlySecret : Word8Vector.vector, external : bool, hash : CryptoHash.alg} -> Word8Vector.vector` |
| val | [`certVerifyInput`](../sig/TLS_KEY_SCHEDULE.md#val-certverifyinput) | `{isServer : bool, transcriptHash : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`clientEarlyTrafficSecret`](../sig/TLS_KEY_SCHEDULE.md#val-clientearlytrafficsecret) | `{chHash : Word8Vector.vector, earlySecret : Word8Vector.vector, hash : CryptoHash.alg} -> Word8Vector.vector` |
| val | [`earlyExporterMasterSecret`](../sig/TLS_KEY_SCHEDULE.md#val-earlyexportermastersecret) | `{chHash : Word8Vector.vector, earlySecret : Word8Vector.vector, hash : CryptoHash.alg} -> Word8Vector.vector` |
| val | [`earlySecret`](../sig/TLS_KEY_SCHEDULE.md#val-earlysecret) | `{hash : CryptoHash.alg, psk : Word8Vector.vector option} -> Word8Vector.vector` |
| val | [`emptyHash`](../sig/TLS_KEY_SCHEDULE.md#val-emptyhash) | `CryptoHash.alg -> Word8Vector.vector` |
| val | [`emptyTranscript`](../sig/TLS_KEY_SCHEDULE.md#val-emptytranscript) | `transcript` |
| val | [`exportKeyingMaterial12`](../sig/TLS_KEY_SCHEDULE.md#val-exportkeyingmaterial12) | `{clientRandom : Word8Vector.vector, context : Word8Vector.vector option, hash : CryptoHash.alg, label : string, length : int, masterSecret : Word8Vector.vector, serverRandom : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`exportKeyingMaterial13`](../sig/TLS_KEY_SCHEDULE.md#val-exportkeyingmaterial13) | `{context : Word8Vector.vector, exporterMaster : Word8Vector.vector, hash : CryptoHash.alg, label : string, length : int} -> Word8Vector.vector` |
| val | [`finishedKey`](../sig/TLS_KEY_SCHEDULE.md#val-finishedkey) | `{baseKey : Word8Vector.vector, hash : CryptoHash.alg} -> Word8Vector.vector` |
| val | [`finishedVerifyData`](../sig/TLS_KEY_SCHEDULE.md#val-finishedverifydata) | `{finishedKey : Word8Vector.vector, hash : CryptoHash.alg, transcriptHash : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`formatKeyLogLine`](../sig/TLS_KEY_SCHEDULE.md#val-formatkeylogline) | `{clientRandom : Word8Vector.vector, label : string, secret : Word8Vector.vector} -> string` |
| val | [`handshakeSecret`](../sig/TLS_KEY_SCHEDULE.md#val-handshakesecret) | `{earlySecret : Word8Vector.vector, hash : CryptoHash.alg, sharedSecret : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`handshakeTrafficSecrets`](../sig/TLS_KEY_SCHEDULE.md#val-handshaketrafficsecrets) | `{chToShHash : Word8Vector.vector, handshakeSecret : Word8Vector.vector, hash : CryptoHash.alg} -> {client : Word8Vector.vector, server : Word8Vector.vector}` |
| val | [`masterSecret`](../sig/TLS_KEY_SCHEDULE.md#val-mastersecret) | `{handshakeSecret : Word8Vector.vector, hash : CryptoHash.alg} -> Word8Vector.vector` |
| val | [`nextTrafficSecret`](../sig/TLS_KEY_SCHEDULE.md#val-nexttrafficsecret) | `{hash : CryptoHash.alg, secret : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`replaceWithMessageHash`](../sig/TLS_KEY_SCHEDULE.md#val-replacewithmessagehash) | `transcript * CryptoHash.alg -> transcript` |
| val | [`resumptionMasterSecret`](../sig/TLS_KEY_SCHEDULE.md#val-resumptionmastersecret) | `{chToCfHash : Word8Vector.vector, hash : CryptoHash.alg, masterSecret : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`resumptionPsk`](../sig/TLS_KEY_SCHEDULE.md#val-resumptionpsk) | `{hash : CryptoHash.alg, resumptionMaster : Word8Vector.vector, ticketNonce : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`tls12ExtendedMasterSecret`](../sig/TLS_KEY_SCHEDULE.md#val-tls12extendedmastersecret) | `{hash : CryptoHash.alg, preMaster : Word8Vector.vector, sessionHash : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`tls12KeyBlock`](../sig/TLS_KEY_SCHEDULE.md#val-tls12keyblock) | `{clientRandom : Word8Vector.vector, masterSecret : Word8Vector.vector, serverRandom : Word8Vector.vector, suite : TlsTypes.cipher_suite} -> {clientIv : Word8Vector.vector, clientKey : Word8Vector.vector, serverIv : Word8Vector.vector, serverKey : Word8Vector.vector}` |
| val | [`tls12MasterSecret`](../sig/TLS_KEY_SCHEDULE.md#val-tls12mastersecret) | `{clientRandom : Word8Vector.vector, hash : CryptoHash.alg, preMaster : Word8Vector.vector, serverRandom : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`tls12VerifyData`](../sig/TLS_KEY_SCHEDULE.md#val-tls12verifydata) | `{hash : CryptoHash.alg, isClient : bool, masterSecret : Word8Vector.vector, transcriptHash : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`trafficKeyIv`](../sig/TLS_KEY_SCHEDULE.md#val-traffickeyiv) | `{secret : Word8Vector.vector, suite : TlsTypes.cipher_suite} -> {iv : Word8Vector.vector, key : Word8Vector.vector}` |
| val | [`transcriptHash`](../sig/TLS_KEY_SCHEDULE.md#val-transcripthash) | `transcript * CryptoHash.alg -> Word8Vector.vector` |
| val | [`updateTranscript`](../sig/TLS_KEY_SCHEDULE.md#val-updatetranscript) | `transcript * Word8Vector.vector -> transcript` |

---

<sub>Generated by runedoc from lib/tls/tls\_key\_schedule.sml; do not edit.</sub>
