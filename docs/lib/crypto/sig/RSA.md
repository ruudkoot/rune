# signature RSA

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography &rsaquo; **RSA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/crypto/rsa\_sig.sml](../../../../lib/crypto/rsa_sig.sml) |

## Synopsis

```sml
signature RSA
structure Rsa :> RSA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Rsa`](../str/Rsa.md) | Rsa: Full RFC 8017 (PKCS\#1 v2.2) RSA keygen, CRT + blinding, PKCS\#1 v1.5, RSASSA-PSS (MGF1), RSAES-OAEP, and RSAES-PKCS1-v1\_5 (docs/plans/lib/pki.md, M3). | [lib/crypto/rsa.sml](../../../../lib/crypto/rsa.sml) |

Full RFC 8017 (PKCS\#1 v2.2) RSA cryptography: key generation with CRT
parameters, CRT-accelerated private operations with blinding, strict
RSASSA-PKCS1-v1\_5, RSASSA-PSS (MGF1), RSAES-OAEP, and RSAES-PKCS1-v1\_5.

## Contents

[RSASSA-PKCS1-v1\_5 (RFC 8017 section 8.2)](#rsassa-pkcs1-v15-rfc-8017-section-82) &middot;
[RSASSA-PSS (RFC 8017 section 8.1, mandatory for TLS 1.3)](#rsassa-pss-rfc-8017-section-81-mandatory-for-tls-13) &middot;
[RSAES-OAEP &amp; RSAES-PKCS1-v1\_5 (RFC 8017 section 7)](#rsaes-oaep--rsaes-pkcs1-v15-rfc-8017-section-7)

## Interface

<pre>
signature RSA =
sig
  exception <a href="#exn-rsaerror">RsaError</a> of {<a href="#fld-rsaerror.code">code</a> : string, <a href="#fld-rsaerror.message">message</a> : string}
  datatype <a href="#type-hash_alg">hash_alg</a> = <a href="#con-sha1">Sha1</a> | <a href="#con-sha224">Sha224</a> | <a href="#con-sha256">Sha256</a> | <a href="#con-sha384">Sha384</a> | <a href="#con-sha512">Sha512</a>
  type <a href="#type-public_key">public_key</a> = {
    <a href="#fld-public_key.n">n</a> : IntInf.int,
    <a href="#fld-public_key.e">e</a> : IntInf.int
  }
  type <a href="#type-private_key">private_key</a> = {
    <a href="#fld-private_key.n">n</a> : IntInf.int,
    <a href="#fld-private_key.e">e</a> : IntInf.int,
    <a href="#fld-private_key.d">d</a> : IntInf.int,
    <a href="#fld-private_key.p">p</a> : IntInf.int option,
    <a href="#fld-private_key.q">q</a> : IntInf.int option,
    <a href="#fld-private_key.dp">dP</a> : IntInf.int option,
    <a href="#fld-private_key.dq">dQ</a> : IntInf.int option,
    <a href="#fld-private_key.qinv">qInv</a> : IntInf.int option
  }
  val <a href="#val-publicof">publicOf</a> : private_key -&gt; public_key
  val <a href="#val-keybits">keyBits</a> : public_key -&gt; int
  val <a href="#val-validatepublickey">validatePublicKey</a> : {<a href="#fld-validatepublickey.minbits">minBits</a> : int, <a href="#fld-validatepublickey.maxbits">maxBits</a> : int} -&gt; public_key -&gt; bool
  val <a href="#val-validateprivatekey">validatePrivateKey</a> : private_key -&gt; bool
  val <a href="#val-fromcrt">fromCrt</a> : {<a href="#fld-fromcrt.n">n</a> : IntInf.int, <a href="#fld-fromcrt.e">e</a> : IntInf.int, <a href="#fld-fromcrt.d">d</a> : IntInf.int, <a href="#fld-fromcrt.p">p</a> : IntInf.int, <a href="#fld-fromcrt.q">q</a> : IntInf.int} -&gt; private_key
  val <a href="#val-generatekey">generateKey</a> : CryptoRandom.source -&gt; {<a href="#fld-generatekey.bits">bits</a> : int, <a href="#fld-generatekey.e">e</a> : IntInf.int} -&gt; private_key
  val <a href="#val-signpkcs1v15">signPkcs1v15</a> : CryptoRandom.source -&gt; {<a href="#fld-signpkcs1v15.key">key</a> : private_key, <a href="#fld-signpkcs1v15.hash">hash</a> : hash_alg, <a href="#fld-signpkcs1v15.message">message</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-verifypkcs1v15">verifyPkcs1v15</a> : {<a href="#fld-verifypkcs1v15.key">key</a> : public_key, <a href="#fld-verifypkcs1v15.hash">hash</a> : hash_alg, <a href="#fld-verifypkcs1v15.message">message</a> : Word8Vector.vector, <a href="#fld-verifypkcs1v15.sigbytes">sigBytes</a> : Word8Vector.vector} -&gt; bool
  val <a href="#val-signpss">signPss</a> : CryptoRandom.source -&gt; {
    <a href="#fld-signpss.key">key</a> : private_key,
    <a href="#fld-signpss.hash">hash</a> : hash_alg,
    <a href="#fld-signpss.mgfhash">mgfHash</a> : hash_alg,
    <a href="#fld-signpss.saltlen">saltLen</a> : int,
    <a href="#fld-signpss.message">message</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-verifypss">verifyPss</a> : {
    <a href="#fld-verifypss.key">key</a> : public_key,
    <a href="#fld-verifypss.hash">hash</a> : hash_alg,
    <a href="#fld-verifypss.mgfhash">mgfHash</a> : hash_alg,
    <a href="#fld-verifypss.saltlen">saltLen</a> : int option,
    <a href="#fld-verifypss.message">message</a> : Word8Vector.vector,
    <a href="#fld-verifypss.sigbytes">sigBytes</a> : Word8Vector.vector
  } -&gt; bool
  val <a href="#val-encryptoaep">encryptOaep</a> : CryptoRandom.source -&gt; {
    <a href="#fld-encryptoaep.key">key</a> : public_key,
    <a href="#fld-encryptoaep.hash">hash</a> : hash_alg,
    <a href="#fld-encryptoaep.mgfhash">mgfHash</a> : hash_alg,
    <a href="#fld-encryptoaep.label">label</a> : Word8Vector.vector,
    <a href="#fld-encryptoaep.plaintext">plaintext</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-decryptoaep">decryptOaep</a> : CryptoRandom.source -&gt; {
    <a href="#fld-decryptoaep.key">key</a> : private_key,
    <a href="#fld-decryptoaep.hash">hash</a> : hash_alg,
    <a href="#fld-decryptoaep.mgfhash">mgfHash</a> : hash_alg,
    <a href="#fld-decryptoaep.label">label</a> : Word8Vector.vector,
    <a href="#fld-decryptoaep.ciphertext">ciphertext</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector option
  val <a href="#val-encryptpkcs1v15">encryptPkcs1v15</a> : CryptoRandom.source -&gt; {<a href="#fld-encryptpkcs1v15.key">key</a> : public_key, <a href="#fld-encryptpkcs1v15.plaintext">plaintext</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-decryptpkcs1v15">decryptPkcs1v15</a> : CryptoRandom.source -&gt; {<a href="#fld-decryptpkcs1v15.key">key</a> : private_key, <a href="#fld-decryptpkcs1v15.ciphertext">ciphertext</a> : Word8Vector.vector} -&gt; Word8Vector.vector option
end
</pre>

### <a name="exn-rsaerror"></a>`RsaError`

```sml
exception RsaError of {code : string, message : string}
```

Raised on invalid RSA keys, unsupported parameters, or encryption/decryption failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rsaerror.code"></a>`code` | `string` |  |
| <a name="fld-rsaerror.message"></a>`message` | `string` |  |

### <a name="type-hash_alg"></a>`hash_alg`

```sml
datatype hash_alg = Sha1 | Sha224 | Sha256 | Sha384 | Sha512
```

Hash algorithms supported by RSA PKCS\#1 v1.5, PSS/MGF1, and OAEP.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sha1"></a>`Sha1` |  |  |
| <a name="con-sha224"></a>`Sha224` |  |  |
| <a name="con-sha256"></a>`Sha256` |  |  |
| <a name="con-sha384"></a>`Sha384` |  |  |
| <a name="con-sha512"></a>`Sha512` |  |  |

### <a name="type-public_key"></a>`public_key`

```sml
type public_key = {
  n : IntInf.int,
  e : IntInf.int
}
```

RSA public key `(n, e)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-public_key.n"></a>`n` | `IntInf.int` |  |
| <a name="fld-public_key.e"></a>`e` | `IntInf.int` |  |

### <a name="type-private_key"></a>`private_key`

```sml
type private_key = {
  n : IntInf.int,
  e : IntInf.int,
  d : IntInf.int,
  p : IntInf.int option,
  q : IntInf.int option,
  dP : IntInf.int option,
  dQ : IntInf.int option,
  qInv : IntInf.int option
}
```

RSA private key with optional precomputed CRT parameters (`p, q, dP, dQ, qInv`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-private_key.n"></a>`n` | `IntInf.int` |  |
| <a name="fld-private_key.e"></a>`e` | `IntInf.int` |  |
| <a name="fld-private_key.d"></a>`d` | `IntInf.int` |  |
| <a name="fld-private_key.p"></a>`p` | `IntInf.int option` |  |
| <a name="fld-private_key.q"></a>`q` | `IntInf.int option` |  |
| <a name="fld-private_key.dp"></a>`dP` | `IntInf.int option` |  |
| <a name="fld-private_key.dq"></a>`dQ` | `IntInf.int option` |  |
| <a name="fld-private_key.qinv"></a>`qInv` | `IntInf.int option` |  |

### <a name="val-publicof"></a>`publicOf`

```sml
val publicOf : private_key -> public_key
```

`publicOf priv` projects the public key `(n, e)` from `priv`.

### <a name="val-keybits"></a>`keyBits`

```sml
val keyBits : public_key -> int
```

`keyBits pub` returns the bit length of modulus `n`.

### <a name="val-validatepublickey"></a>`validatePublicKey`

```sml
val validatePublicKey : {minBits : int, maxBits : int} -> public_key -> bool
```

`validatePublicKey {minBits, maxBits} pub` validates modulus parity, exponent `e >= 3` odd, and bit bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validatepublickey.minbits"></a>`minBits` | `int` |  |
| <a name="fld-validatepublickey.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-validateprivatekey"></a>`validatePrivateKey`

```sml
val validatePrivateKey : private_key -> bool
```

`validatePrivateKey priv` checks algebraic consistency of `priv` (and CRT components if present).

### <a name="val-fromcrt"></a>`fromCrt`

```sml
val fromCrt : {n : IntInf.int, e : IntInf.int, d : IntInf.int, p : IntInf.int, q : IntInf.int} -> private_key
```

`fromCrt {n, e, d, p, q}` builds a [`private_key`](#type-private_key) automatically computing `dP`, `dQ`, and `qInv`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcrt.n"></a>`n` | `IntInf.int` |  |
| <a name="fld-fromcrt.e"></a>`e` | `IntInf.int` |  |
| <a name="fld-fromcrt.d"></a>`d` | `IntInf.int` |  |
| <a name="fld-fromcrt.p"></a>`p` | `IntInf.int` |  |
| <a name="fld-fromcrt.q"></a>`q` | `IntInf.int` |  |

### <a name="val-generatekey"></a>`generateKey`

```sml
val generateKey : CryptoRandom.source -> {bits : int, e : IntInf.int} -> private_key
```

`generateKey rng {bits, e}` generates a random RSA keypair (`bits >= 512`, `e >= 3` odd, typically `65537`) with full CRT parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-generatekey.bits"></a>`bits` | `int` |  |
| <a name="fld-generatekey.e"></a>`e` | `IntInf.int` |  |

## RSASSA-PKCS1-v1\_5 (RFC 8017 section 8.2)

### <a name="val-signpkcs1v15"></a>`signPkcs1v15`

```sml
val signPkcs1v15 : CryptoRandom.source -> {key : private_key, hash : hash_alg, message : Word8Vector.vector} -> Word8Vector.vector
```

`signPkcs1v15 rng {key, hash, message}` produces an RSASSA-PKCS1-v1\_5 signature using CRT blinding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signpkcs1v15.key"></a>`key` | `private_key` |  |
| <a name="fld-signpkcs1v15.hash"></a>`hash` | `hash_alg` |  |
| <a name="fld-signpkcs1v15.message"></a>`message` | `Word8Vector.vector` |  |

### <a name="val-verifypkcs1v15"></a>`verifyPkcs1v15`

```sml
val verifyPkcs1v15 : {key : public_key, hash : hash_alg, message : Word8Vector.vector, sigBytes : Word8Vector.vector} -> bool
```

`verifyPkcs1v15 spec` strictly verifies an RSASSA-PKCS1-v1\_5 signature (exact DER `DigestInfo`, immune to Bleichenbacher forgery).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifypkcs1v15.key"></a>`key` | `public_key` |  |
| <a name="fld-verifypkcs1v15.hash"></a>`hash` | `hash_alg` |  |
| <a name="fld-verifypkcs1v15.message"></a>`message` | `Word8Vector.vector` |  |
| <a name="fld-verifypkcs1v15.sigbytes"></a>`sigBytes` | `Word8Vector.vector` |  |

## RSASSA-PSS (RFC 8017 section 8.1, mandatory for TLS 1.3)

### <a name="val-signpss"></a>`signPss`

```sml
val signPss : CryptoRandom.source -> {
  key : private_key,
  hash : hash_alg,
  mgfHash : hash_alg,
  saltLen : int,
  message : Word8Vector.vector
} -> Word8Vector.vector
```

`signPss rng {key, hash, mgfHash, saltLen, message}` produces an RSASSA-PSS signature.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signpss.key"></a>`key` | `private_key` |  |
| <a name="fld-signpss.hash"></a>`hash` | `hash_alg` |  |
| <a name="fld-signpss.mgfhash"></a>`mgfHash` | `hash_alg` |  |
| <a name="fld-signpss.saltlen"></a>`saltLen` | `int` |  |
| <a name="fld-signpss.message"></a>`message` | `Word8Vector.vector` |  |

### <a name="val-verifypss"></a>`verifyPss`

```sml
val verifyPss : {
  key : public_key,
  hash : hash_alg,
  mgfHash : hash_alg,
  saltLen : int option,
  message : Word8Vector.vector,
  sigBytes : Word8Vector.vector
} -> bool
```

`verifyPss spec` verifies an RSASSA-PSS signature (`saltLen = NONE` auto-detects per RFC 8017; `SOME k` requires exact salt length `k`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifypss.key"></a>`key` | `public_key` |  |
| <a name="fld-verifypss.hash"></a>`hash` | `hash_alg` |  |
| <a name="fld-verifypss.mgfhash"></a>`mgfHash` | `hash_alg` |  |
| <a name="fld-verifypss.saltlen"></a>`saltLen` | `int option` |  |
| <a name="fld-verifypss.message"></a>`message` | `Word8Vector.vector` |  |
| <a name="fld-verifypss.sigbytes"></a>`sigBytes` | `Word8Vector.vector` |  |

## RSAES-OAEP &amp; RSAES-PKCS1-v1\_5 (RFC 8017 section 7)

### <a name="val-encryptoaep"></a>`encryptOaep`

```sml
val encryptOaep : CryptoRandom.source -> {
  key : public_key,
  hash : hash_alg,
  mgfHash : hash_alg,
  label : Word8Vector.vector,
  plaintext : Word8Vector.vector
} -> Word8Vector.vector
```

`encryptOaep rng {key, hash, mgfHash, label, plaintext}` encrypts under RFC 8017 section 7.1 RSAES-OAEP.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encryptoaep.key"></a>`key` | `public_key` |  |
| <a name="fld-encryptoaep.hash"></a>`hash` | `hash_alg` |  |
| <a name="fld-encryptoaep.mgfhash"></a>`mgfHash` | `hash_alg` |  |
| <a name="fld-encryptoaep.label"></a>`label` | `Word8Vector.vector` |  |
| <a name="fld-encryptoaep.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-decryptoaep"></a>`decryptOaep`

```sml
val decryptOaep : CryptoRandom.source -> {
  key : private_key,
  hash : hash_alg,
  mgfHash : hash_alg,
  label : Word8Vector.vector,
  ciphertext : Word8Vector.vector
} -> Word8Vector.vector option
```

`decryptOaep rng {key, hash, mgfHash, label, ciphertext}` decrypts RSAES-OAEP ciphertext, returning `NONE` on invalid padding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decryptoaep.key"></a>`key` | `private_key` |  |
| <a name="fld-decryptoaep.hash"></a>`hash` | `hash_alg` |  |
| <a name="fld-decryptoaep.mgfhash"></a>`mgfHash` | `hash_alg` |  |
| <a name="fld-decryptoaep.label"></a>`label` | `Word8Vector.vector` |  |
| <a name="fld-decryptoaep.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |

### <a name="val-encryptpkcs1v15"></a>`encryptPkcs1v15`

```sml
val encryptPkcs1v15 : CryptoRandom.source -> {key : public_key, plaintext : Word8Vector.vector} -> Word8Vector.vector
```

`encryptPkcs1v15 rng {key, plaintext}` encrypts under RFC 8017 section 7.2 RSAES-PKCS1-v1\_5.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encryptpkcs1v15.key"></a>`key` | `public_key` |  |
| <a name="fld-encryptpkcs1v15.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-decryptpkcs1v15"></a>`decryptPkcs1v15`

```sml
val decryptPkcs1v15 : CryptoRandom.source -> {key : private_key, ciphertext : Word8Vector.vector} -> Word8Vector.vector option
```

`decryptPkcs1v15 rng {key, ciphertext}` decrypts RSAES-PKCS1-v1\_5 ciphertext with CRT blinding and constant-time padding validation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decryptpkcs1v15.key"></a>`key` | `private_key` |  |
| <a name="fld-decryptpkcs1v15.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/crypto/rsa\_sig.sml; do not edit.</sub>
