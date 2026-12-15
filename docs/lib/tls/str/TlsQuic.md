# structure TlsQuic

[Transport Layer Security](../README.md) &rsaquo; Protocols &rsaquo; [Structures](../structures.md) &rsaquo; **TlsQuic**

|  |  |
| --- | --- |
| Signature | [`TLS_QUIC`](../sig/TLS_QUIC.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/tls/tls\_quic.sml](../../../../lib/tls/tls_quic.sml) |

## Synopsis

```sml
structure TlsQuic :> TLS_QUIC
```

TlsQuic: RFC 9001 (QUIC v1) and RFC 9369 (QUIC v2) TLS 1.3 handshake adapter
reusing TlsHs13 over per-encryption-level CRYPTO frames, plus Initial/packet/
key-update/Retry Integrity Tag/pre-expanded packet cipher derivation
(docs/plans/lib/tls.md, M7; docs/plans/lib/http.md, M1).

## Members

What each means is on [`TLS_QUIC`](../sig/TLS_QUIC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`enc_level`](../sig/TLS_QUIC.md#type-enc_level) | `Initial` &#124; `EarlyData` &#124; `Handshake` &#124; `Application` |
| type | [`packet_cipher`](../sig/TLS_QUIC.md#type-packet_cipher) | *a type of its own* |
| type | [`quic_engine`](../sig/TLS_QUIC.md#type-quic_engine) | *a type of its own* |
| datatype | [`quic_event`](../sig/TLS_QUIC.md#type-quic_event) | `CryptoData` &#124; `WriteSecret` &#124; `ReadSecret` &#124; `HandshakeComplete` &#124; `Alert` |
| val | [`connectionInfo`](../sig/TLS_QUIC.md#val-connectioninfo) | `quic_engine -> {alpnProtocol : string option, cipherSuite : TlsTypes.cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : TlsTypes.named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : TlsTypes.version} option` |
| val | [`deriveInitialSecrets`](../sig/TLS_QUIC.md#val-deriveinitialsecrets) | `{dcid : Word8Vector.vector, version : Word32.word} -> {clientInitialSecret : Word8Vector.vector, serverInitialSecret : Word8Vector.vector}` |
| val | [`derivePacketKeys`](../sig/TLS_QUIC.md#val-derivepacketkeys) | `{secret : Word8Vector.vector, suite : TlsTypes.cipher_suite, version : Word32.word} -> {hp : Word8Vector.vector, iv : Word8Vector.vector, key : Word8Vector.vector}` |
| val | [`exportKeyingMaterial`](../sig/TLS_QUIC.md#val-exportkeyingmaterial) | `quic_engine * {context : Word8Vector.vector option, label : string, length : int} -> Word8Vector.vector` |
| val | [`feedCrypto`](../sig/TLS_QUIC.md#val-feedcrypto) | `quic_engine * enc_level * Word8VectorSlice.slice -> unit` |
| val | [`headerProtectMask`](../sig/TLS_QUIC.md#val-headerprotectmask) | `{hpKey : Word8Vector.vector, sample16 : Word8Vector.vector, suite : TlsTypes.cipher_suite} -> Word8Vector.vector` |
| val | [`newClient`](../sig/TLS_QUIC.md#val-newclient) | `TlsConfig.client_config * {host : string option, transportParams : Word8Vector.vector} -> quic_engine` |
| val | [`newServer`](../sig/TLS_QUIC.md#val-newserver) | `TlsConfig.server_config * {transportParams : Word8Vector.vector} -> quic_engine` |
| val | [`nextPacketSecret`](../sig/TLS_QUIC.md#val-nextpacketsecret) | `{secret : Word8Vector.vector, suite : TlsTypes.cipher_suite, version : Word32.word} -> Word8Vector.vector` |
| val | [`openPacket`](../sig/TLS_QUIC.md#val-openpacket) | `packet_cipher * {ciphertextAndTag : Word8Vector.vector, header : Word8Vector.vector, packetNumber : Word64.word} -> Word8Vector.vector option` |
| val | [`packetHpMask`](../sig/TLS_QUIC.md#val-packethpmask) | `packet_cipher * Word8Vector.vector -> Word8Vector.vector` |
| val | [`peerTransportParams`](../sig/TLS_QUIC.md#val-peertransportparams) | `quic_engine -> Word8Vector.vector option` |
| val | [`pollEvents`](../sig/TLS_QUIC.md#val-pollevents) | `quic_engine -> quic_event list` |
| val | [`preparePacketCipher`](../sig/TLS_QUIC.md#val-preparepacketcipher) | `{secret : Word8Vector.vector, suite : TlsTypes.cipher_suite, version : Word32.word} -> packet_cipher` |
| val | [`quicVersion1`](../sig/TLS_QUIC.md#val-quicversion1) | `Word32.word` |
| val | [`quicVersion2`](../sig/TLS_QUIC.md#val-quicversion2) | `Word32.word` |
| val | [`retryIntegrityTag`](../sig/TLS_QUIC.md#val-retryintegritytag) | `{origDcid : Word8Vector.vector, retryPacketWithoutTag : Word8Vector.vector, version : Word32.word} -> Word8Vector.vector` |
| val | [`sealPacket`](../sig/TLS_QUIC.md#val-sealpacket) | `packet_cipher * {header : Word8Vector.vector, packetNumber : Word64.word, plaintext : Word8Vector.vector} -> Word8Vector.vector` |

---

<sub>Generated by runedoc from lib/tls/tls\_quic.sml; do not edit.</sub>
