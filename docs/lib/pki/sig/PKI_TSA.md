# signature PKI_TSA

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI_TSA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_tsa\_sig.sml](../../../../lib/pki/pki_tsa_sig.sml) |

## Synopsis

```sml
signature PKI_TSA
structure PkiTsa :> PKI_TSA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PkiTsa`](../str/PkiTsa.md) | PkiTsa: RFC 3161 Time-Stamp Protocol (TimeStampReq, TimeStampResp, TSTInfo) over PkiCms (docs/plans/lib/pki.md, M10). | [lib/pki/pki\_tsa.sml](../../../../lib/pki/pki_tsa.sml) |

RFC 3161 Time-Stamp Protocol (TSP / TSA): `TimeStampReq` builder,
`TimeStampResp` and `TSTInfo` parser, and cryptographic timestamp token
verification over [`PkiCms`](../str/PkiCms.md).

## Interface

<pre>
signature PKI_TSA =
sig
  type <a href="#type-tst_info">tst_info</a> = {
    <a href="#fld-tst_info.version">version</a> : int,
    <a href="#fld-tst_info.policy">policy</a> : Asn1Oid.oid,
    <a href="#fld-tst_info.hashalgorithm">hashAlgorithm</a> : PkiAlg.hash_alg,
    <a href="#fld-tst_info.hashedmessage">hashedMessage</a> : Word8Vector.vector,
    <a href="#fld-tst_info.serialnumber">serialNumber</a> : IntInf.int,
    <a href="#fld-tst_info.gentime">genTime</a> : DateTime.instant,
    <a href="#fld-tst_info.nonce">nonce</a> : IntInf.int option
  }
  type <a href="#type-timestamp_resp">timestamp_resp</a> = {
    <a href="#fld-timestamp_resp.status">status</a> : int,
    <a href="#fld-timestamp_resp.tstinfo">tstInfo</a> : tst_info option,
    <a href="#fld-timestamp_resp.cmsinfo">cmsInfo</a> : PkiCms.signed_data_info option
  }
  val <a href="#val-buildrequest">buildRequest</a> : {
    <a href="#fld-buildrequest.hash">hash</a> : PkiAlg.hash_alg,
    <a href="#fld-buildrequest.message">message</a> : Word8Vector.vector,
    <a href="#fld-buildrequest.nonce">nonce</a> : IntInf.int option,
    <a href="#fld-buildrequest.certreq">certReq</a> : bool
  } -&gt; Word8Vector.vector
  val <a href="#val-parseresponse">parseResponse</a> : Word8Vector.vector -&gt; timestamp_resp
  val <a href="#val-verifyresponse">verifyResponse</a> : {
    <a href="#fld-verifyresponse.respder">respDer</a> : Word8Vector.vector,
    <a href="#fld-verifyresponse.message">message</a> : Word8Vector.vector,
    <a href="#fld-verifyresponse.expectednonce">expectedNonce</a> : IntInf.int option,
    <a href="#fld-verifyresponse.extracerts">extraCerts</a> : X509.certificate list
  } -&gt; tst_info option
  val <a href="#val-issueresponse">issueResponse</a> : CryptoRandom.source -&gt; {
    <a href="#fld-issueresponse.tsacert">tsaCert</a> : X509.certificate,
    <a href="#fld-issueresponse.tsakey">tsaKey</a> : PkiKey.private_key,
    <a href="#fld-issueresponse.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-issueresponse.policy">policy</a> : Asn1Oid.oid,
    <a href="#fld-issueresponse.hash">hash</a> : PkiAlg.hash_alg,
    <a href="#fld-issueresponse.message">message</a> : Word8Vector.vector,
    <a href="#fld-issueresponse.serialnumber">serialNumber</a> : IntInf.int,
    <a href="#fld-issueresponse.gentime">genTime</a> : DateTime.instant,
    <a href="#fld-issueresponse.nonce">nonce</a> : IntInf.int option
  } -&gt; Word8Vector.vector
end
</pre>

### <a name="type-tst_info"></a>`tst_info`

```sml
type tst_info = {
  version : int,
  policy : Asn1Oid.oid,
  hashAlgorithm : PkiAlg.hash_alg,
  hashedMessage : Word8Vector.vector,
  serialNumber : IntInf.int,
  genTime : DateTime.instant,
  nonce : IntInf.int option
}
```

Decoded RFC 3161 section 2.4.2 `TSTInfo` payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tst_info.version"></a>`version` | `int` |  |
| <a name="fld-tst_info.policy"></a>`policy` | `Asn1Oid.oid` |  |
| <a name="fld-tst_info.hashalgorithm"></a>`hashAlgorithm` | `PkiAlg.hash_alg` |  |
| <a name="fld-tst_info.hashedmessage"></a>`hashedMessage` | `Word8Vector.vector` |  |
| <a name="fld-tst_info.serialnumber"></a>`serialNumber` | `IntInf.int` |  |
| <a name="fld-tst_info.gentime"></a>`genTime` | `DateTime.instant` |  |
| <a name="fld-tst_info.nonce"></a>`nonce` | `IntInf.int option` |  |

### <a name="type-timestamp_resp"></a>`timestamp_resp`

```sml
type timestamp_resp = {
  status : int,
  tstInfo : tst_info option,
  cmsInfo : PkiCms.signed_data_info option
}
```

Parsed RFC 3161 `TimeStampResp`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-timestamp_resp.status"></a>`status` | `int` |  |
| <a name="fld-timestamp_resp.tstinfo"></a>`tstInfo` | `tst_info option` |  |
| <a name="fld-timestamp_resp.cmsinfo"></a>`cmsInfo` | `PkiCms.signed_data_info option` |  |

### <a name="val-buildrequest"></a>`buildRequest`

```sml
val buildRequest : {
  hash : PkiAlg.hash_alg,
  message : Word8Vector.vector,
  nonce : IntInf.int option,
  certReq : bool
} -> Word8Vector.vector
```

`buildRequest {hash, message, nonce, certReq}` encodes a DER RFC 3161 `TimeStampReq`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildrequest.hash"></a>`hash` | `PkiAlg.hash_alg` |  |
| <a name="fld-buildrequest.message"></a>`message` | `Word8Vector.vector` |  |
| <a name="fld-buildrequest.nonce"></a>`nonce` | `IntInf.int option` |  |
| <a name="fld-buildrequest.certreq"></a>`certReq` | `bool` |  |

### <a name="val-parseresponse"></a>`parseResponse`

```sml
val parseResponse : Word8Vector.vector -> timestamp_resp
```

`parseResponse der` decodes a DER RFC 3161 `TimeStampResp` (and embedded `TSTInfo` \+ CMS signature).

### <a name="val-verifyresponse"></a>`verifyResponse`

```sml
val verifyResponse : {
  respDer : Word8Vector.vector,
  message : Word8Vector.vector,
  expectedNonce : IntInf.int option,
  extraCerts : X509.certificate list
} -> tst_info option
```

`verifyResponse spec` verifies the TSA CMS signature, message imprint hash, and optional nonce, returning `SOME tstInfo` if valid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyresponse.respder"></a>`respDer` | `Word8Vector.vector` |  |
| <a name="fld-verifyresponse.message"></a>`message` | `Word8Vector.vector` |  |
| <a name="fld-verifyresponse.expectednonce"></a>`expectedNonce` | `IntInf.int option` |  |
| <a name="fld-verifyresponse.extracerts"></a>`extraCerts` | `X509.certificate list` |  |

### <a name="val-issueresponse"></a>`issueResponse`

```sml
val issueResponse : CryptoRandom.source -> {
  tsaCert : X509.certificate,
  tsaKey : PkiKey.private_key,
  sigAlg : PkiAlg.sig_alg,
  policy : Asn1Oid.oid,
  hash : PkiAlg.hash_alg,
  message : Word8Vector.vector,
  serialNumber : IntInf.int,
  genTime : DateTime.instant,
  nonce : IntInf.int option
} -> Word8Vector.vector
```

`issueResponse rng spec` constructs and signs a valid RFC 3161 `TimeStampResp` (for testing &amp; TSA tooling).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issueresponse.tsacert"></a>`tsaCert` | `X509.certificate` |  |
| <a name="fld-issueresponse.tsakey"></a>`tsaKey` | `PkiKey.private_key` |  |
| <a name="fld-issueresponse.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-issueresponse.policy"></a>`policy` | `Asn1Oid.oid` |  |
| <a name="fld-issueresponse.hash"></a>`hash` | `PkiAlg.hash_alg` |  |
| <a name="fld-issueresponse.message"></a>`message` | `Word8Vector.vector` |  |
| <a name="fld-issueresponse.serialnumber"></a>`serialNumber` | `IntInf.int` |  |
| <a name="fld-issueresponse.gentime"></a>`genTime` | `DateTime.instant` |  |
| <a name="fld-issueresponse.nonce"></a>`nonce` | `IntInf.int option` |  |

---

<sub>Generated by runedoc from lib/pki/pki\_tsa\_sig.sml; do not edit.</sub>
