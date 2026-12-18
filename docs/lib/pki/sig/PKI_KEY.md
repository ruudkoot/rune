# signature PKI_KEY

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI_KEY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_key\_sig.sml](../../../../lib/pki/pki_key_sig.sml) |

## Synopsis

```sml
signature PKI_KEY
structure PkiKey :> PKI_KEY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PkiKey`](../str/PkiKey.md) | PkiKey: SPKI, PKCS\#8 v1/v2, PKCS\#1, SEC 1, RFC 8410, PBES2 + legacy OpenSSL encrypted PEM codecs, JWK export, and unified X.509/TLS signing &amp; verification (docs/plans/lib/pki.md, M6). | [lib/pki/pki\_key.sml](../../../../lib/pki/pki_key.sml) |

PKI asymmetric key codecs (SPKI, PKCS\#8 v1/v2, PKCS\#1, SEC 1, RFC 8410,
PBES2 encrypted PKCS\#8, legacy OpenSSL encrypted PEM), JWK export, and
unified signing/verification including TLS 1.3 `SignatureScheme` dispatch.

## Contents

[SPKI &amp; Public Key Codecs](#spki--public-key-codecs) &middot;
[Private Key Codecs (PKCS\#8, PKCS\#1, SEC 1, PBES2, Encrypted PEM)](#private-key-codecs-pkcs8-pkcs1-sec-1-pbes2-encrypted-pem) &middot;
[Unified Signing &amp; Verification (X.509/PKIX, Raw, and TLS 1.3 SignatureScheme)](#unified-signing--verification-x509pkix-raw-and-tls-13-signaturescheme)

## Interface

<pre>
signature PKI_KEY =
sig
  datatype <a href="#type-public_key">public_key</a> =
      <a href="#con-pubrsa">PubRsa</a> of Rsa.public_key
    | <a href="#con-pubec">PubEc</a> of {<a href="#fld-pubec.curve">curve</a> : Ec.curve, <a href="#fld-pubec.point">point</a> : Ec.point}
    | <a href="#con-pubed25519">PubEd25519</a> of Word8Vector.vector
    | <a href="#con-pubed448">PubEd448</a> of Word8Vector.vector
    | <a href="#con-pubx25519">PubX25519</a> of Word8Vector.vector
    | <a href="#con-pubx448">PubX448</a> of Word8Vector.vector
  datatype <a href="#type-private_key">private_key</a> =
      <a href="#con-privrsa">PrivRsa</a> of Rsa.private_key
    | <a href="#con-privec">PrivEc</a> of {<a href="#fld-privec.curve">curve</a> : Ec.curve, <a href="#fld-privec.d">d</a> : IntInf.int, <a href="#fld-privec.pub">pub</a> : Ec.point}
    | <a href="#con-prived25519">PrivEd25519</a> of {<a href="#fld-prived25519.seed">seed</a> : Word8Vector.vector, <a href="#fld-prived25519.pub">pub</a> : Word8Vector.vector}
    | <a href="#con-prived448">PrivEd448</a> of {<a href="#fld-prived448.seed">seed</a> : Word8Vector.vector, <a href="#fld-prived448.pub">pub</a> : Word8Vector.vector}
    | <a href="#con-privx25519">PrivX25519</a> of {<a href="#fld-privx25519.priv">priv</a> : Word8Vector.vector, <a href="#fld-privx25519.pub">pub</a> : Word8Vector.vector}
    | <a href="#con-privx448">PrivX448</a> of {<a href="#fld-privx448.priv">priv</a> : Word8Vector.vector, <a href="#fld-privx448.pub">pub</a> : Word8Vector.vector}
  val <a href="#val-publicof">publicOf</a> : private_key -&gt; public_key
  val <a href="#val-keybits">keyBits</a> : public_key -&gt; int
  val <a href="#val-equalpublic">equalPublic</a> : public_key * public_key -&gt; bool
  val <a href="#val-parsespkitlv">parseSpkiTlv</a> : PkiConfig.limits -&gt; Asn1.tlv -&gt; public_key
  val <a href="#val-parsespkider">parseSpkiDer</a> : PkiConfig.limits -&gt; Word8Vector.vector -&gt; public_key
  val <a href="#val-encodespkitlv">encodeSpkiTlv</a> : public_key -&gt; Asn1.tlv
  val <a href="#val-encodespkider">encodeSpkiDer</a> : public_key -&gt; Word8Vector.vector
  val <a href="#val-parsepublicpem">parsePublicPem</a> : PkiConfig.limits -&gt; string -&gt; public_key
  val <a href="#val-encodepublicpem">encodePublicPem</a> : public_key -&gt; string
  val <a href="#val-spkisha256">spkiSha256</a> : public_key -&gt; Word8Vector.vector
  val <a href="#val-subjectkeyidsha1">subjectKeyIdSha1</a> : public_key -&gt; Word8Vector.vector
  val <a href="#val-tojwkparams">toJwkParams</a> : public_key -&gt; (string * string) list
  val <a href="#val-parseprivateder">parsePrivateDer</a> : PkiConfig.limits -&gt; Word8Vector.vector -&gt; private_key
  val <a href="#val-parseencryptedprivateder">parseEncryptedPrivateDer</a> : {<a href="#fld-parseencryptedprivateder.password">password</a> : string, <a href="#fld-parseencryptedprivateder.der">der</a> : Word8Vector.vector, <a href="#fld-parseencryptedprivateder.limits">limits</a> : PkiConfig.limits} -&gt; private_key
  val <a href="#val-parseprivatepem">parsePrivatePem</a> : {<a href="#fld-parseprivatepem.password">password</a> : string option, <a href="#fld-parseprivatepem.pem">pem</a> : string, <a href="#fld-parseprivatepem.limits">limits</a> : PkiConfig.limits} -&gt; private_key
  val <a href="#val-encodepkcs8der">encodePkcs8Der</a> : private_key -&gt; Word8Vector.vector
  val <a href="#val-encodeencryptedpkcs8der">encodeEncryptedPkcs8Der</a> : CryptoRandom.source -&gt; {<a href="#fld-encodeencryptedpkcs8der.password">password</a> : string, <a href="#fld-encodeencryptedpkcs8der.iterations">iterations</a> : int, <a href="#fld-encodeencryptedpkcs8der.priv">priv</a> : private_key} -&gt; Word8Vector.vector
  val <a href="#val-encodeprivatepem">encodePrivatePem</a> : private_key -&gt; string
  val <a href="#val-encodeencryptedprivatepem">encodeEncryptedPrivatePem</a> : CryptoRandom.source -&gt; {<a href="#fld-encodeencryptedprivatepem.password">password</a> : string, <a href="#fld-encodeencryptedprivatepem.iterations">iterations</a> : int, <a href="#fld-encodeencryptedprivatepem.priv">priv</a> : private_key} -&gt; string
  val <a href="#val-sign">sign</a> : CryptoRandom.source -&gt; {<a href="#fld-sign.key">key</a> : private_key, <a href="#fld-sign.alg">alg</a> : PkiAlg.sig_alg, <a href="#fld-sign.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-verify">verify</a> : {<a href="#fld-verify.key">key</a> : public_key, <a href="#fld-verify.alg">alg</a> : PkiAlg.sig_alg, <a href="#fld-verify.data">data</a> : Word8Vector.vector, <a href="#fld-verify.sigbytes">sigBytes</a> : Word8Vector.vector} -&gt; bool
  val <a href="#val-signraw">signRaw</a> : CryptoRandom.source -&gt; {<a href="#fld-signraw.key">key</a> : private_key, <a href="#fld-signraw.alg">alg</a> : PkiAlg.sig_alg, <a href="#fld-signraw.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-verifyraw">verifyRaw</a> : {<a href="#fld-verifyraw.key">key</a> : public_key, <a href="#fld-verifyraw.alg">alg</a> : PkiAlg.sig_alg, <a href="#fld-verifyraw.data">data</a> : Word8Vector.vector, <a href="#fld-verifyraw.sigbytes">sigBytes</a> : Word8Vector.vector} -&gt; bool
  val <a href="#val-signtlsscheme">signTlsScheme</a> : CryptoRandom.source -&gt; {<a href="#fld-signtlsscheme.key">key</a> : private_key, <a href="#fld-signtlsscheme.scheme">scheme</a> : PkiAlg.tls_sig_scheme, <a href="#fld-signtlsscheme.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-verifytlsscheme">verifyTlsScheme</a> : {<a href="#fld-verifytlsscheme.key">key</a> : public_key, <a href="#fld-verifytlsscheme.scheme">scheme</a> : PkiAlg.tls_sig_scheme, <a href="#fld-verifytlsscheme.data">data</a> : Word8Vector.vector, <a href="#fld-verifytlsscheme.sigbytes">sigBytes</a> : Word8Vector.vector} -&gt; bool
end
</pre>

### <a name="type-public_key"></a>`public_key`

```sml
datatype public_key =
    PubRsa of Rsa.public_key
  | PubEc of {curve : Ec.curve, point : Ec.point}
  | PubEd25519 of Word8Vector.vector
  | PubEd448 of Word8Vector.vector
  | PubX25519 of Word8Vector.vector
  | PubX448 of Word8Vector.vector
```

Public key decoded from `SubjectPublicKeyInfo` or generated from a private key.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pubrsa"></a>`PubRsa` | `Rsa.public_key` |  |
| <a name="con-pubec"></a>`PubEc` | `{curve : Ec.curve, point : Ec.point}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pubec.curve"></a>`curve` | `Ec.curve` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pubec.point"></a>`point` | `Ec.point` |  |
| <a name="con-pubed25519"></a>`PubEd25519` | `Word8Vector.vector` |  |
| <a name="con-pubed448"></a>`PubEd448` | `Word8Vector.vector` |  |
| <a name="con-pubx25519"></a>`PubX25519` | `Word8Vector.vector` |  |
| <a name="con-pubx448"></a>`PubX448` | `Word8Vector.vector` |  |

### <a name="type-private_key"></a>`private_key`

```sml
datatype private_key =
    PrivRsa of Rsa.private_key
  | PrivEc of {curve : Ec.curve, d : IntInf.int, pub : Ec.point}
  | PrivEd25519 of {seed : Word8Vector.vector, pub : Word8Vector.vector}
  | PrivEd448 of {seed : Word8Vector.vector, pub : Word8Vector.vector}
  | PrivX25519 of {priv : Word8Vector.vector, pub : Word8Vector.vector}
  | PrivX448 of {priv : Word8Vector.vector, pub : Word8Vector.vector}
```

Private key decoded from PKCS\#8 / PKCS\#1 / SEC 1 or freshly generated.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-privrsa"></a>`PrivRsa` | `Rsa.private_key` |  |
| <a name="con-privec"></a>`PrivEc` | `{curve : Ec.curve, d : IntInf.int, pub : Ec.point}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-privec.curve"></a>`curve` | `Ec.curve` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-privec.d"></a>`d` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-privec.pub"></a>`pub` | `Ec.point` |  |
| <a name="con-prived25519"></a>`PrivEd25519` | `{seed : Word8Vector.vector, pub : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-prived25519.seed"></a>`seed` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-prived25519.pub"></a>`pub` | `Word8Vector.vector` |  |
| <a name="con-prived448"></a>`PrivEd448` | `{seed : Word8Vector.vector, pub : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-prived448.seed"></a>`seed` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-prived448.pub"></a>`pub` | `Word8Vector.vector` |  |
| <a name="con-privx25519"></a>`PrivX25519` | `{priv : Word8Vector.vector, pub : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-privx25519.priv"></a>`priv` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-privx25519.pub"></a>`pub` | `Word8Vector.vector` |  |
| <a name="con-privx448"></a>`PrivX448` | `{priv : Word8Vector.vector, pub : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-privx448.priv"></a>`priv` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-privx448.pub"></a>`pub` | `Word8Vector.vector` |  |

### <a name="val-publicof"></a>`publicOf`

```sml
val publicOf : private_key -> public_key
```

`publicOf priv` projects the corresponding [`public_key`](#type-public_key).

### <a name="val-keybits"></a>`keyBits`

```sml
val keyBits : public_key -> int
```

`keyBits pub` returns the nominal bit strength (`n` bit length for RSA, curve bits for EC/Ed/X).

### <a name="val-equalpublic"></a>`equalPublic`

```sml
val equalPublic : public_key * public_key -> bool
```

`equalPublic (a, b)` tests exact structural equality of two public keys.

## SPKI &amp; Public Key Codecs

### <a name="val-parsespkitlv"></a>`parseSpkiTlv`

```sml
val parseSpkiTlv : PkiConfig.limits -> Asn1.tlv -> public_key
```

`parseSpkiTlv limits tlv` decodes a DER `SubjectPublicKeyInfo` TLV enforcing `maxRsaBits`.

### <a name="val-parsespkider"></a>`parseSpkiDer`

```sml
val parseSpkiDer : PkiConfig.limits -> Word8Vector.vector -> public_key
```

`parseSpkiDer limits der` decodes a DER `SubjectPublicKeyInfo`.

### <a name="val-encodespkitlv"></a>`encodeSpkiTlv`

```sml
val encodeSpkiTlv : public_key -> Asn1.tlv
```

`encodeSpkiTlv pub` encodes `pub` as a canonical DER `SubjectPublicKeyInfo` TLV.

### <a name="val-encodespkider"></a>`encodeSpkiDer`

```sml
val encodeSpkiDer : public_key -> Word8Vector.vector
```

`encodeSpkiDer pub` encodes `pub` as canonical DER `SubjectPublicKeyInfo` bytes.

### <a name="val-parsepublicpem"></a>`parsePublicPem`

```sml
val parsePublicPem : PkiConfig.limits -> string -> public_key
```

`parsePublicPem limits pem` decodes a `"PUBLIC KEY"` or `"RSA PUBLIC KEY"` PEM block.

### <a name="val-encodepublicpem"></a>`encodePublicPem`

```sml
val encodePublicPem : public_key -> string
```

`encodePublicPem pub` emits a canonical RFC 7468 `"PUBLIC KEY"` PEM block.

### <a name="val-spkisha256"></a>`spkiSha256`

```sml
val spkiSha256 : public_key -> Word8Vector.vector
```

`spkiSha256 pub` computes the SHA-256 fingerprint of `encodeSpkiDer pub` (used for HPKP / SPKI pinning).

**Example** `let val kp = Ec.ed25519GenerateKey (CryptoRandom.drbgFromSeed (Byte.stringToBytes "spki")) in Word8Vector.length (PkiKey.spkiSha256 (PkiKey.PubEd25519 (#publicKey kp))) = 32 end`

### <a name="val-subjectkeyidsha1"></a>`subjectKeyIdSha1`

```sml
val subjectKeyIdSha1 : public_key -> Word8Vector.vector
```

`subjectKeyIdSha1 pub` computes RFC 5280 section 4.2.1.2 method 1 SKID (SHA-1 of the `subjectPublicKey` bit string bytes).

### <a name="val-tojwkparams"></a>`toJwkParams`

```sml
val toJwkParams : public_key -> (string * string) list
```

`toJwkParams pub` exports RFC 7517 / RFC 8037 base64url JWK fields (`kty`, `crv`/`n`/`e`/`x`/`y`) for ACME and HTTP Signatures.

## Private Key Codecs (PKCS\#8, PKCS\#1, SEC 1, PBES2, Encrypted PEM)

### <a name="val-parseprivateder"></a>`parsePrivateDer`

```sml
val parsePrivateDer : PkiConfig.limits -> Word8Vector.vector -> private_key
```

`parsePrivateDer limits der` decodes unencrypted PKCS\#8, PKCS\#1 RSA, or SEC 1 EC private key DER.

### <a name="val-parseencryptedprivateder"></a>`parseEncryptedPrivateDer`

```sml
val parseEncryptedPrivateDer : {password : string, der : Word8Vector.vector, limits : PkiConfig.limits} -> private_key
```

`parseEncryptedPrivateDer {password, der, limits}` decrypts an RFC 5958 / RFC 8018 PBES2 `EncryptedPrivateKeyInfo`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parseencryptedprivateder.password"></a>`password` | `string` |  |
| <a name="fld-parseencryptedprivateder.der"></a>`der` | `Word8Vector.vector` |  |
| <a name="fld-parseencryptedprivateder.limits"></a>`limits` | `PkiConfig.limits` |  |

### <a name="val-parseprivatepem"></a>`parsePrivatePem`

```sml
val parsePrivatePem : {password : string option, pem : string, limits : PkiConfig.limits} -> private_key
```

`parsePrivatePem spec` parses PEM private keys (PKCS\#8, PBES2 encrypted PKCS\#8, PKCS\#1, SEC 1, and legacy OpenSSL `Proc-Type: 4,ENCRYPTED`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parseprivatepem.password"></a>`password` | `string option` |  |
| <a name="fld-parseprivatepem.pem"></a>`pem` | `string` |  |
| <a name="fld-parseprivatepem.limits"></a>`limits` | `PkiConfig.limits` |  |

### <a name="val-encodepkcs8der"></a>`encodePkcs8Der`

```sml
val encodePkcs8Der : private_key -> Word8Vector.vector
```

`encodePkcs8Der priv` encodes `priv` as canonical unencrypted RFC 5958 PKCS\#8 `PrivateKeyInfo` DER.

### <a name="val-encodeencryptedpkcs8der"></a>`encodeEncryptedPkcs8Der`

```sml
val encodeEncryptedPkcs8Der : CryptoRandom.source -> {password : string, iterations : int, priv : private_key} -> Word8Vector.vector
```

`encodeEncryptedPkcs8Der rng {password, iterations, priv}` encrypts `priv` as RFC 8018 PBES2 (PBKDF2-HMAC-SHA256 + AES-256-CBC) `EncryptedPrivateKeyInfo` DER.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeencryptedpkcs8der.password"></a>`password` | `string` |  |
| <a name="fld-encodeencryptedpkcs8der.iterations"></a>`iterations` | `int` |  |
| <a name="fld-encodeencryptedpkcs8der.priv"></a>`priv` | `private_key` |  |

### <a name="val-encodeprivatepem"></a>`encodePrivatePem`

```sml
val encodePrivatePem : private_key -> string
```

`encodePrivatePem priv` emits a canonical RFC 7468 `"PRIVATE KEY"` PEM block.

### <a name="val-encodeencryptedprivatepem"></a>`encodeEncryptedPrivatePem`

```sml
val encodeEncryptedPrivatePem : CryptoRandom.source -> {password : string, iterations : int, priv : private_key} -> string
```

`encodeEncryptedPrivatePem rng {password, iterations, priv}` emits a PBES2 `"ENCRYPTED PRIVATE KEY"` PEM block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeencryptedprivatepem.password"></a>`password` | `string` |  |
| <a name="fld-encodeencryptedprivatepem.iterations"></a>`iterations` | `int` |  |
| <a name="fld-encodeencryptedprivatepem.priv"></a>`priv` | `private_key` |  |

## Unified Signing &amp; Verification (X.509/PKIX, Raw, and TLS 1.3 SignatureScheme)

### <a name="val-sign"></a>`sign`

```sml
val sign : CryptoRandom.source -> {key : private_key, alg : PkiAlg.sig_alg, data : Word8Vector.vector} -> Word8Vector.vector
```

`sign rng {key, alg, data}` signs `data` using X.509/TLS wire format (DER `Ecdsa-Sig-Value` for ECDSA).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sign.key"></a>`key` | `private_key` |  |
| <a name="fld-sign.alg"></a>`alg` | `PkiAlg.sig_alg` |  |
| <a name="fld-sign.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-verify"></a>`verify`

```sml
val verify : {key : public_key, alg : PkiAlg.sig_alg, data : Word8Vector.vector, sigBytes : Word8Vector.vector} -> bool
```

`verify {key, alg, data, sigBytes}` verifies an X.509/TLS signature (strict canonical DER for ECDSA).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verify.key"></a>`key` | `public_key` |  |
| <a name="fld-verify.alg"></a>`alg` | `PkiAlg.sig_alg` |  |
| <a name="fld-verify.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-verify.sigbytes"></a>`sigBytes` | `Word8Vector.vector` |  |

### <a name="val-signraw"></a>`signRaw`

```sml
val signRaw : CryptoRandom.source -> {key : private_key, alg : PkiAlg.sig_alg, data : Word8Vector.vector} -> Word8Vector.vector
```

`signRaw rng {key, alg, data}` signs `data` using fixed-width `r || s` for ECDSA (XMLDSig / JWS).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signraw.key"></a>`key` | `private_key` |  |
| <a name="fld-signraw.alg"></a>`alg` | `PkiAlg.sig_alg` |  |
| <a name="fld-signraw.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-verifyraw"></a>`verifyRaw`

```sml
val verifyRaw : {key : public_key, alg : PkiAlg.sig_alg, data : Word8Vector.vector, sigBytes : Word8Vector.vector} -> bool
```

`verifyRaw {key, alg, data, sigBytes}` verifies a raw signature (`r || s` for ECDSA).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyraw.key"></a>`key` | `public_key` |  |
| <a name="fld-verifyraw.alg"></a>`alg` | `PkiAlg.sig_alg` |  |
| <a name="fld-verifyraw.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-verifyraw.sigbytes"></a>`sigBytes` | `Word8Vector.vector` |  |

### <a name="val-signtlsscheme"></a>`signTlsScheme`

```sml
val signTlsScheme : CryptoRandom.source -> {key : private_key, scheme : PkiAlg.tls_sig_scheme, data : Word8Vector.vector} -> Word8Vector.vector
```

`signTlsScheme rng {key, scheme, data}` signs `data` under RFC 8446 TLS 1.3 `SignatureScheme`, checking key-curve compatibility.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signtlsscheme.key"></a>`key` | `private_key` |  |
| <a name="fld-signtlsscheme.scheme"></a>`scheme` | `PkiAlg.tls_sig_scheme` |  |
| <a name="fld-signtlsscheme.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-verifytlsscheme"></a>`verifyTlsScheme`

```sml
val verifyTlsScheme : {key : public_key, scheme : PkiAlg.tls_sig_scheme, data : Word8Vector.vector, sigBytes : Word8Vector.vector} -> bool
```

`verifyTlsScheme {key, scheme, data, sigBytes}` verifies a TLS 1.3 `CertificateVerify` signature, enforcing strict key-curve binding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifytlsscheme.key"></a>`key` | `public_key` |  |
| <a name="fld-verifytlsscheme.scheme"></a>`scheme` | `PkiAlg.tls_sig_scheme` |  |
| <a name="fld-verifytlsscheme.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-verifytlsscheme.sigbytes"></a>`sigBytes` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/pki/pki\_key\_sig.sml; do not edit.</sub>
