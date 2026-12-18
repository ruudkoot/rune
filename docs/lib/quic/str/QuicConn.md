# structure QuicConn

[QUIC](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **QuicConn**

|  |  |
| --- | --- |
| Signature | [`QUIC_CONN`](../sig/QUIC_CONN.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/quic/quic\_conn.sml](../../../../lib/quic/quic_conn.sml) |

## Synopsis

```sml
structure QuicConn :> QUIC_CONN
```

QuicConn: Pure sans-I/O RFC 9000 / 9001 / 9002 / 9369 / 9221 QUIC connection
state machine (docs/plans/lib/http.md, M3).

## Members

What each means is on [`QUIC_CONN`](../sig/QUIC_CONN.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`client_config`](../sig/QUIC_CONN.md#type-client_config) | `{host : string option, rng : CryptoRandom.source, tls : TlsConfig.client_config, transportParams : {ackDelayExponent : int, activeConnectionIdLimit : int, disableActiveMigration : bool, initialMaxData : IntInf.int, initialMaxStreamDataBidiLocal : IntInf.int, initialMaxStreamDataBidiRemote : IntInf.int, initialMaxStreamDataUni : IntInf.int, initialMaxStreamsBidi : IntInf.int, initialMaxStreamsUni : IntInf.int, initialSourceCid : Word8Vector.vector option, maxAckDelayMs : int, maxDatagramFrameSize : IntInf.int option, maxIdleTimeoutMs : IntInf.int, maxUdpPayloadSize : int, originalDcid : Word8Vector.vector option, retrySourceCid : Word8Vector.vector option, statelessResetToken : Word8Vector.vector option}, version : Word32.word}` |
| type | [`conn`](../sig/QUIC_CONN.md#type-conn) | *a type of its own* |
| datatype | [`event`](../sig/QUIC_CONN.md#type-event) | `HandshakeComplete` &#124; `StreamReadable` &#124; `StreamFinished` &#124; `StreamReset` &#124; `StopSending` &#124; `DatagramReceived` &#124; `Closed` |
| type | [`server_config`](../sig/QUIC_CONN.md#type-server_config) | `{addrValidated : bool, rng : CryptoRandom.source, tls : TlsConfig.server_config, transportParams : {ackDelayExponent : int, activeConnectionIdLimit : int, disableActiveMigration : bool, initialMaxData : IntInf.int, initialMaxStreamDataBidiLocal : IntInf.int, initialMaxStreamDataBidiRemote : IntInf.int, initialMaxStreamDataUni : IntInf.int, initialMaxStreamsBidi : IntInf.int, initialMaxStreamsUni : IntInf.int, initialSourceCid : Word8Vector.vector option, maxAckDelayMs : int, maxDatagramFrameSize : IntInf.int option, maxIdleTimeoutMs : IntInf.int, maxUdpPayloadSize : int, originalDcid : Word8Vector.vector option, retrySourceCid : Word8Vector.vector option, statelessResetToken : Word8Vector.vector option}, version : Word32.word}` |
| val | [`authenticatedPackets`](../sig/QUIC_CONN.md#val-authenticatedpackets) | `conn -> int` |
| val | [`bytesSentUnvalidated`](../sig/QUIC_CONN.md#val-bytessentunvalidated) | `conn -> int` |
| val | [`close`](../sig/QUIC_CONN.md#val-close) | `conn * {errorCode : IntInf.int, isApp : bool, reason : string} -> unit` |
| val | [`connectionInfo`](../sig/QUIC_CONN.md#val-connectioninfo) | `conn -> {alpnProtocol : string option, cipherSuite : TlsTypes.cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : TlsTypes.named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : TlsTypes.version} option` |
| val | [`feedDatagram`](../sig/QUIC_CONN.md#val-feeddatagram) | `conn * Word8Vector.vector * Time.time -> unit` |
| val | [`initiateKeyUpdate`](../sig/QUIC_CONN.md#val-initiatekeyupdate) | `conn -> unit` |
| val | [`isClosed`](../sig/QUIC_CONN.md#val-isclosed) | `conn -> bool` |
| val | [`isEstablished`](../sig/QUIC_CONN.md#val-isestablished) | `conn -> bool` |
| val | [`localCid`](../sig/QUIC_CONN.md#val-localcid) | `conn -> Word8Vector.vector` |
| val | [`newClient`](../sig/QUIC_CONN.md#val-newclient) | `client_config -> conn` |
| val | [`newServer`](../sig/QUIC_CONN.md#val-newserver) | `server_config * {clientDcid : Word8Vector.vector, clientScid : Word8Vector.vector} -> conn` |
| val | [`nextTimeout`](../sig/QUIC_CONN.md#val-nexttimeout) | `conn -> Time.time option` |
| val | [`onTimeout`](../sig/QUIC_CONN.md#val-ontimeout) | `conn * Time.time -> unit` |
| val | [`openBidiStream`](../sig/QUIC_CONN.md#val-openbidistream) | `conn -> IntInf.int` |
| val | [`openUniStream`](../sig/QUIC_CONN.md#val-openunistream) | `conn -> IntInf.int` |
| val | [`peerTransportParams`](../sig/QUIC_CONN.md#val-peertransportparams) | `conn -> {ackDelayExponent : int, activeConnectionIdLimit : int, disableActiveMigration : bool, initialMaxData : IntInf.int, initialMaxStreamDataBidiLocal : IntInf.int, initialMaxStreamDataBidiRemote : IntInf.int, initialMaxStreamDataUni : IntInf.int, initialMaxStreamsBidi : IntInf.int, initialMaxStreamsUni : IntInf.int, initialSourceCid : Word8Vector.vector option, maxAckDelayMs : int, maxDatagramFrameSize : IntInf.int option, maxIdleTimeoutMs : IntInf.int, maxUdpPayloadSize : int, originalDcid : Word8Vector.vector option, retrySourceCid : Word8Vector.vector option, statelessResetToken : Word8Vector.vector option} option` |
| val | [`pollDatagrams`](../sig/QUIC_CONN.md#val-polldatagrams) | `conn * Time.time -> Word8Vector.vector list` |
| val | [`pollEvents`](../sig/QUIC_CONN.md#val-pollevents) | `conn -> event list` |
| val | [`popPathResponses`](../sig/QUIC_CONN.md#val-poppathresponses) | `conn -> Word8Vector.vector list` |
| val | [`readStream`](../sig/QUIC_CONN.md#val-readstream) | `conn * IntInf.int * int -> Word8Vector.vector * bool` |
| val | [`recvDatagram`](../sig/QUIC_CONN.md#val-recvdatagram) | `conn -> Word8Vector.vector option` |
| val | [`remoteCid`](../sig/QUIC_CONN.md#val-remotecid) | `conn -> Word8Vector.vector` |
| val | [`resetStream`](../sig/QUIC_CONN.md#val-resetstream) | `conn * IntInf.int * IntInf.int -> unit` |
| val | [`sendDatagram`](../sig/QUIC_CONN.md#val-senddatagram) | `conn * Word8Vector.vector -> unit` |
| val | [`sendPathChallenge`](../sig/QUIC_CONN.md#val-sendpathchallenge) | `conn * Word8Vector.vector -> unit` |
| val | [`stopSending`](../sig/QUIC_CONN.md#val-stopsending) | `conn * IntInf.int * IntInf.int -> unit` |
| val | [`version`](../sig/QUIC_CONN.md#val-version) | `conn -> Word32.word` |
| val | [`writeStream`](../sig/QUIC_CONN.md#val-writestream) | `conn * IntInf.int * Word8Vector.vector * bool -> unit` |

---

<sub>Generated by runedoc from lib/quic/quic\_conn.sml; do not edit.</sub>
