# signature AES

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography &rsaquo; **AES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/crypto/aes\_sig.sml](../../../../lib/crypto/aes_sig.sml) |

## Synopsis

```sml
signature AES
structure Aes :> AES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Aes`](../str/Aes.md) | Aes: Pure Standard ML FIPS 197 AES-128/192/256 with 32-bit T-tables, ECB/CBC/CTR-BE/CTR-LE, constant-time PKCS\#7 unpad, W3C XML Enc 1.1 pad, NIST SP 800-38D GCM (4-bit Shoup GHASH), RFC 3610 CCM/CCM\_8, and RFC 3394 / 5649 AES Key Wrap (docs/plans/lib/pki.md, M2). | [lib/crypto/aes.sml](../../../../lib/crypto/aes.sml) |

Pure Standard ML FIPS 197 AES-128 / AES-192 / AES-256 block cipher with
word-level T-tables, ECB, CBC (raw, zero-pad, constant-time PKCS\#7, W3C XML
Enc 1.1, streaming), big-endian and little-endian CTR, NIST SP 800-38D GCM
(with 4-bit Shoup GHASH table), RFC 3610 CCM / CCM\_8, and RFC 3394 / 5649
AES Key Wrap.

## Contents

[ECB and CBC Modes](#ecb-and-cbc-modes) &middot;
[Counter (CTR) Modes](#counter-ctr-modes) &middot;
[Authenticated Encryption (GCM &amp; CCM)](#authenticated-encryption-gcm--ccm) &middot;
[Key Wrap (RFC 3394 &amp; RFC 5649)](#key-wrap-rfc-3394--rfc-5649)

## Interface

<pre>
signature AES =
sig
  type <a href="#type-key">key</a>
  type <a href="#type-gcm_key">gcm_key</a>
  type <a href="#type-cbc_state">cbc_state</a>
  exception <a href="#exn-aeserror">AesError</a> of {<a href="#fld-aeserror.code">code</a> : string, <a href="#fld-aeserror.message">message</a> : string}
  val <a href="#val-expandkey">expandKey</a> : Word8Vector.vector -&gt; key
  val <a href="#val-encryptblock">encryptBlock</a> : key * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decryptblock">decryptBlock</a> : key * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encryptblockinto">encryptBlockInto</a> : key * Word8Array.array * Word8Array.array -&gt; unit
  val <a href="#val-decryptblockinto">decryptBlockInto</a> : key * Word8Array.array * Word8Array.array -&gt; unit
  val <a href="#val-ecbencrypt">ecbEncrypt</a> : {<a href="#fld-ecbencrypt.key">key</a> : key, <a href="#fld-ecbencrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-ecbencryptzeropad">ecbEncryptZeroPad</a> : {<a href="#fld-ecbencryptzeropad.key">key</a> : key, <a href="#fld-ecbencryptzeropad.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-ecbdecrypt">ecbDecrypt</a> : {<a href="#fld-ecbdecrypt.key">key</a> : key, <a href="#fld-ecbdecrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-cbcencrypt">cbcEncrypt</a> : {<a href="#fld-cbcencrypt.key">key</a> : key, <a href="#fld-cbcencrypt.iv">iv</a> : Word8Vector.vector, <a href="#fld-cbcencrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-cbcencryptzeropad">cbcEncryptZeroPad</a> : {<a href="#fld-cbcencryptzeropad.key">key</a> : key, <a href="#fld-cbcencryptzeropad.iv">iv</a> : Word8Vector.vector, <a href="#fld-cbcencryptzeropad.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-cbcdecrypt">cbcDecrypt</a> : {<a href="#fld-cbcdecrypt.key">key</a> : key, <a href="#fld-cbcdecrypt.iv">iv</a> : Word8Vector.vector, <a href="#fld-cbcdecrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-cbcencryptpkcs7">cbcEncryptPkcs7</a> : {<a href="#fld-cbcencryptpkcs7.key">key</a> : key, <a href="#fld-cbcencryptpkcs7.iv">iv</a> : Word8Vector.vector, <a href="#fld-cbcencryptpkcs7.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-cbcdecryptpkcs7">cbcDecryptPkcs7</a> : {<a href="#fld-cbcdecryptpkcs7.key">key</a> : key, <a href="#fld-cbcdecryptpkcs7.iv">iv</a> : Word8Vector.vector, <a href="#fld-cbcdecryptpkcs7.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-cbcencryptw3cpad">cbcEncryptW3cPad</a> : {
    <a href="#fld-cbcencryptw3cpad.key">key</a> : key,
    <a href="#fld-cbcencryptw3cpad.iv">iv</a> : Word8Vector.vector,
    <a href="#fld-cbcencryptw3cpad.padbytes">padBytes</a> : Word8Vector.vector,
    <a href="#fld-cbcencryptw3cpad.data">data</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-cbcdecryptw3cpad">cbcDecryptW3cPad</a> : {<a href="#fld-cbcdecryptw3cpad.key">key</a> : key, <a href="#fld-cbcdecryptw3cpad.iv">iv</a> : Word8Vector.vector, <a href="#fld-cbcdecryptw3cpad.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-newcbcstate">newCbcState</a> : {<a href="#fld-newcbcstate.key">key</a> : key, <a href="#fld-newcbcstate.iv">iv</a> : Word8Vector.vector} -&gt; cbc_state
  val <a href="#val-cbcencryptblocks">cbcEncryptBlocks</a> : cbc_state * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-cbcdecryptblocks">cbcDecryptBlocks</a> : cbc_state * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-ctrcryptbe">ctrCryptBE</a> : {<a href="#fld-ctrcryptbe.key">key</a> : key, <a href="#fld-ctrcryptbe.iv16">iv16</a> : Word8Vector.vector, <a href="#fld-ctrcryptbe.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-ctrcryptle">ctrCryptLE</a> : {<a href="#fld-ctrcryptle.key">key</a> : key, <a href="#fld-ctrcryptle.initialcounter">initialCounter</a> : IntInf.int, <a href="#fld-ctrcryptle.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-expandgcmkey">expandGcmKey</a> : key -&gt; gcm_key
  val <a href="#val-gcmencryptwith">gcmEncryptWith</a> : {
    <a href="#fld-gcmencryptwith.gcmkey">gcmKey</a> : gcm_key,
    <a href="#fld-gcmencryptwith.iv">iv</a> : Word8Vector.vector,
    <a href="#fld-gcmencryptwith.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-gcmencryptwith.plaintext">plaintext</a> : Word8Vector.vector
  } -&gt; {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
  val <a href="#val-gcmdecryptwith">gcmDecryptWith</a> : {
    <a href="#fld-gcmdecryptwith.gcmkey">gcmKey</a> : gcm_key,
    <a href="#fld-gcmdecryptwith.iv">iv</a> : Word8Vector.vector,
    <a href="#fld-gcmdecryptwith.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-gcmdecryptwith.ciphertext">ciphertext</a> : Word8Vector.vector,
    <a href="#fld-gcmdecryptwith.tag">tag</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-gcmencrypt">gcmEncrypt</a> : {
    <a href="#fld-gcmencrypt.key">key</a> : key,
    <a href="#fld-gcmencrypt.iv">iv</a> : Word8Vector.vector,
    <a href="#fld-gcmencrypt.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-gcmencrypt.plaintext">plaintext</a> : Word8Vector.vector
  } -&gt; {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
  val <a href="#val-gcmdecrypt">gcmDecrypt</a> : {
    <a href="#fld-gcmdecrypt.key">key</a> : key,
    <a href="#fld-gcmdecrypt.iv">iv</a> : Word8Vector.vector,
    <a href="#fld-gcmdecrypt.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-gcmdecrypt.ciphertext">ciphertext</a> : Word8Vector.vector,
    <a href="#fld-gcmdecrypt.tag">tag</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-ccmencrypt">ccmEncrypt</a> : {
    <a href="#fld-ccmencrypt.key">key</a> : key,
    <a href="#fld-ccmencrypt.nonce">nonce</a> : Word8Vector.vector,
    <a href="#fld-ccmencrypt.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-ccmencrypt.plaintext">plaintext</a> : Word8Vector.vector,
    <a href="#fld-ccmencrypt.taglen">tagLen</a> : int
  } -&gt; {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
  val <a href="#val-ccmdecrypt">ccmDecrypt</a> : {
    <a href="#fld-ccmdecrypt.key">key</a> : key,
    <a href="#fld-ccmdecrypt.nonce">nonce</a> : Word8Vector.vector,
    <a href="#fld-ccmdecrypt.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-ccmdecrypt.ciphertext">ciphertext</a> : Word8Vector.vector,
    <a href="#fld-ccmdecrypt.tag">tag</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-keywrap">keyWrap</a> : {<a href="#fld-keywrap.kek">kek</a> : key, <a href="#fld-keywrap.plaintext">plaintext</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-keyunwrap">keyUnwrap</a> : {<a href="#fld-keyunwrap.kek">kek</a> : key, <a href="#fld-keyunwrap.ciphertext">ciphertext</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-keywrappad">keyWrapPad</a> : {<a href="#fld-keywrappad.kek">kek</a> : key, <a href="#fld-keywrappad.plaintext">plaintext</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-keyunwrappad">keyUnwrapPad</a> : {<a href="#fld-keyunwrappad.kek">kek</a> : key, <a href="#fld-keyunwrappad.ciphertext">ciphertext</a> : Word8Vector.vector} -&gt; Word8Vector.vector
end
</pre>

### <a name="type-key"></a>`key`

```sml
type key
```

Expanded FIPS 197 AES round-key schedule (10, 12, or 14 rounds).

### <a name="type-gcm_key"></a>`gcm_key`

```sml
type gcm_key
```

Pre-expanded AES-GCM key holding the AES round-key schedule and 4-bit Shoup GHASH table for fast per-record AEAD.

### <a name="type-cbc_state"></a>`cbc_state`

```sml
type cbc_state
```

Mutable streaming AES-CBC encryption or decryption state.

### <a name="exn-aeserror"></a>`AesError`

```sml
exception AesError of {code : string, message : string}
```

Raised on invalid key/IV/nonce/tag length, non-block-aligned input, bad padding, or AEAD/KW authentication failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aeserror.code"></a>`code` | `string` |  |
| <a name="fld-aeserror.message"></a>`message` | `string` |  |

### <a name="val-expandkey"></a>`expandKey`

```sml
val expandKey : Word8Vector.vector -> key
```

`expandKey rawKey` expands a 16-, 24-, or 32-byte key into an AES key schedule.

**Raises** [`AesError`](#exn-aeserror) (`"AES-KEY-LEN"`) if length is not 16, 24, or 32.

### <a name="val-encryptblock"></a>`encryptBlock`

```sml
val encryptBlock : key * Word8Vector.vector -> Word8Vector.vector
```

`encryptBlock (k, plain16)` encrypts one 16-byte block under `k` (FIPS 197 Cipher; also used for QUIC header protection).

### <a name="val-decryptblock"></a>`decryptBlock`

```sml
val decryptBlock : key * Word8Vector.vector -> Word8Vector.vector
```

`decryptBlock (k, cipher16)` decrypts one 16-byte block under `k` (FIPS 197 InvCipher).

**Example** `let val k = Aes.expandKey (Word8Vector.tabulate (16, Word8.fromInt)) val p = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 17)) in Aes.decryptBlock (k, Aes.encryptBlock (k, p)) = p end`

### <a name="val-encryptblockinto"></a>`encryptBlockInto`

```sml
val encryptBlockInto : key * Word8Array.array * Word8Array.array -> unit
```

`encryptBlockInto (k, src, dst)` encrypts 16 bytes from `src` into `dst`.

### <a name="val-decryptblockinto"></a>`decryptBlockInto`

```sml
val decryptBlockInto : key * Word8Array.array * Word8Array.array -> unit
```

`decryptBlockInto (k, src, dst)` decrypts 16 bytes from `src` into `dst`.

## ECB and CBC Modes

### <a name="val-ecbencrypt"></a>`ecbEncrypt`

```sml
val ecbEncrypt : {key : key, data : Word8Vector.vector} -> Word8Vector.vector
```

`ecbEncrypt {key, data}` encrypts 16-byte-aligned `data` under AES-ECB.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecbencrypt.key"></a>`key` | `key` |  |
| <a name="fld-ecbencrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-ecbencryptzeropad"></a>`ecbEncryptZeroPad`

```sml
val ecbEncryptZeroPad : {key : key, data : Word8Vector.vector} -> Word8Vector.vector
```

`ecbEncryptZeroPad {key, data}` encrypts `data` under AES-ECB, zero-padding any partial final block to 16 bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecbencryptzeropad.key"></a>`key` | `key` |  |
| <a name="fld-ecbencryptzeropad.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-ecbdecrypt"></a>`ecbDecrypt`

```sml
val ecbDecrypt : {key : key, data : Word8Vector.vector} -> Word8Vector.vector
```

`ecbDecrypt {key, data}` decrypts 16-byte-aligned ciphertext `data` under AES-ECB.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecbdecrypt.key"></a>`key` | `key` |  |
| <a name="fld-ecbdecrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-cbcencrypt"></a>`cbcEncrypt`

```sml
val cbcEncrypt : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`cbcEncrypt {key, iv, data}` encrypts 16-byte-aligned `data` under AES-CBC without adding padding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cbcencrypt.key"></a>`key` | `key` |  |
| <a name="fld-cbcencrypt.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-cbcencrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-cbcencryptzeropad"></a>`cbcEncryptZeroPad`

```sml
val cbcEncryptZeroPad : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`cbcEncryptZeroPad {key, iv, data}` encrypts `data` under AES-CBC, zero-padding any partial final block to 16 bytes (7z `7zAES`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cbcencryptzeropad.key"></a>`key` | `key` |  |
| <a name="fld-cbcencryptzeropad.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-cbcencryptzeropad.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-cbcdecrypt"></a>`cbcDecrypt`

```sml
val cbcDecrypt : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`cbcDecrypt {key, iv, data}` decrypts 16-byte-aligned ciphertext `data` under AES-CBC.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cbcdecrypt.key"></a>`key` | `key` |  |
| <a name="fld-cbcdecrypt.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-cbcdecrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-cbcencryptpkcs7"></a>`cbcEncryptPkcs7`

```sml
val cbcEncryptPkcs7 : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`cbcEncryptPkcs7 {key, iv, data}` encrypts `data` under AES-CBC with RFC 5652 PKCS\#7 padding (`1..16` bytes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cbcencryptpkcs7.key"></a>`key` | `key` |  |
| <a name="fld-cbcencryptpkcs7.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-cbcencryptpkcs7.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-cbcdecryptpkcs7"></a>`cbcDecryptPkcs7`

```sml
val cbcDecryptPkcs7 : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`cbcDecryptPkcs7 {key, iv, data}` decrypts PKCS\#7-padded AES-CBC ciphertext using constant-time padding validation.

**Raises** [`AesError`](#exn-aeserror) (`"AES-PAD"`) if padding is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cbcdecryptpkcs7.key"></a>`key` | `key` |  |
| <a name="fld-cbcdecryptpkcs7.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-cbcdecryptpkcs7.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-cbcencryptw3cpad"></a>`cbcEncryptW3cPad`

```sml
val cbcEncryptW3cPad : {
  key : key,
  iv : Word8Vector.vector,
  padBytes : Word8Vector.vector,
  data : Word8Vector.vector
} -> Word8Vector.vector
```

`cbcEncryptW3cPad {key, iv, padBytes, data}` encrypts `data` under AES-CBC with W3C XML Encryption 1.1 section 5.2 padding (OASIS ODF 1.2/1.3).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cbcencryptw3cpad.key"></a>`key` | `key` |  |
| <a name="fld-cbcencryptw3cpad.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-cbcencryptw3cpad.padbytes"></a>`padBytes` | `Word8Vector.vector` |  |
| <a name="fld-cbcencryptw3cpad.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-cbcdecryptw3cpad"></a>`cbcDecryptW3cPad`

```sml
val cbcDecryptW3cPad : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`cbcDecryptW3cPad {key, iv, data}` decrypts W3C XML Encryption 1.1 padded AES-CBC ciphertext.

**Raises** [`AesError`](#exn-aeserror) (`"AES-PAD"`) if the final length byte is outside `1..16`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cbcdecryptw3cpad.key"></a>`key` | `key` |  |
| <a name="fld-cbcdecryptw3cpad.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-cbcdecryptw3cpad.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-newcbcstate"></a>`newCbcState`

```sml
val newCbcState : {key : key, iv : Word8Vector.vector} -> cbc_state
```

`newCbcState {key, iv}` allocates streaming AES-CBC state initialized with 16-byte `iv`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newcbcstate.key"></a>`key` | `key` |  |
| <a name="fld-newcbcstate.iv"></a>`iv` | `Word8Vector.vector` |  |

### <a name="val-cbcencryptblocks"></a>`cbcEncryptBlocks`

```sml
val cbcEncryptBlocks : cbc_state * Word8VectorSlice.slice -> Word8Vector.vector
```

`cbcEncryptBlocks (st, sl)` encrypts 16-byte-aligned slice `sl` in streaming CBC mode.

### <a name="val-cbcdecryptblocks"></a>`cbcDecryptBlocks`

```sml
val cbcDecryptBlocks : cbc_state * Word8VectorSlice.slice -> Word8Vector.vector
```

`cbcDecryptBlocks (st, sl)` decrypts 16-byte-aligned slice `sl` in streaming CBC mode.

## Counter (CTR) Modes

### <a name="val-ctrcryptbe"></a>`ctrCryptBE`

```sml
val ctrCryptBE : {key : key, iv16 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`ctrCryptBE {key, iv16, data}` applies NIST SP 800-38A big-endian 128-bit counter mode AES keystream.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctrcryptbe.key"></a>`key` | `key` |  |
| <a name="fld-ctrcryptbe.iv16"></a>`iv16` | `Word8Vector.vector` |  |
| <a name="fld-ctrcryptbe.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-ctrcryptle"></a>`ctrCryptLE`

```sml
val ctrCryptLE : {key : key, initialCounter : IntInf.int, data : Word8Vector.vector} -> Word8Vector.vector
```

`ctrCryptLE {key, initialCounter, data}` applies little-endian 128-bit counter mode AES keystream (WinZip AE-1/AE-2 starts at `1`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctrcryptle.key"></a>`key` | `key` |  |
| <a name="fld-ctrcryptle.initialcounter"></a>`initialCounter` | `IntInf.int` |  |
| <a name="fld-ctrcryptle.data"></a>`data` | `Word8Vector.vector` |  |

## Authenticated Encryption (GCM &amp; CCM)

### <a name="val-expandgcmkey"></a>`expandGcmKey`

```sml
val expandGcmKey : key -> gcm_key
```

`expandGcmKey k` precomputes the 4-bit Shoup GHASH multiplication table from `k` for amortized multi-record AES-GCM.

### <a name="val-gcmencryptwith"></a>`gcmEncryptWith`

```sml
val gcmEncryptWith : {
  gcmKey : gcm_key,
  iv : Word8Vector.vector,
  aad : Word8Vector.vector,
  plaintext : Word8Vector.vector
} -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
```

`gcmEncryptWith {gcmKey, iv, aad, plaintext}` encrypts and authenticates `plaintext` using pre-expanded `gcmKey`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gcmencryptwith.gcmkey"></a>`gcmKey` | `gcm_key` |  |
| <a name="fld-gcmencryptwith.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-gcmencryptwith.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-gcmencryptwith.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-gcmdecryptwith"></a>`gcmDecryptWith`

```sml
val gcmDecryptWith : {
  gcmKey : gcm_key,
  iv : Word8Vector.vector,
  aad : Word8Vector.vector,
  ciphertext : Word8Vector.vector,
  tag : Word8Vector.vector
} -> Word8Vector.vector
```

`gcmDecryptWith {gcmKey, iv, aad, ciphertext, tag}` authenticates `tag` in constant time and decrypts using pre-expanded `gcmKey`.

**Raises** [`AesError`](#exn-aeserror) (`"AES-GCM-TAG"`) on authentication failure without releasing plaintext.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gcmdecryptwith.gcmkey"></a>`gcmKey` | `gcm_key` |  |
| <a name="fld-gcmdecryptwith.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-gcmdecryptwith.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-gcmdecryptwith.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |
| <a name="fld-gcmdecryptwith.tag"></a>`tag` | `Word8Vector.vector` |  |

### <a name="val-gcmencrypt"></a>`gcmEncrypt`

```sml
val gcmEncrypt : {
  key : key,
  iv : Word8Vector.vector,
  aad : Word8Vector.vector,
  plaintext : Word8Vector.vector
} -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
```

`gcmEncrypt {key, iv, aad, plaintext}` encrypts `plaintext` under NIST SP 800-38D AES-GCM returning `ciphertext` and 16-byte `tag`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gcmencrypt.key"></a>`key` | `key` |  |
| <a name="fld-gcmencrypt.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-gcmencrypt.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-gcmencrypt.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-gcmdecrypt"></a>`gcmDecrypt`

```sml
val gcmDecrypt : {
  key : key,
  iv : Word8Vector.vector,
  aad : Word8Vector.vector,
  ciphertext : Word8Vector.vector,
  tag : Word8Vector.vector
} -> Word8Vector.vector
```

`gcmDecrypt {key, iv, aad, ciphertext, tag}` authenticates `tag` in constant time and decrypts AES-GCM ciphertext.

**Raises** [`AesError`](#exn-aeserror) (`"AES-GCM-TAG"`) on authentication failure without releasing plaintext.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gcmdecrypt.key"></a>`key` | `key` |  |
| <a name="fld-gcmdecrypt.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-gcmdecrypt.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-gcmdecrypt.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |
| <a name="fld-gcmdecrypt.tag"></a>`tag` | `Word8Vector.vector` |  |

### <a name="val-ccmencrypt"></a>`ccmEncrypt`

```sml
val ccmEncrypt : {
  key : key,
  nonce : Word8Vector.vector,
  aad : Word8Vector.vector,
  plaintext : Word8Vector.vector,
  tagLen : int
} -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
```

`ccmEncrypt spec` encrypts under RFC 3610 AES-CCM (`nonce` 7\..13 bytes, even `tagLen` in 4..16, e.g. 16 or 8 for TLS 1.3).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ccmencrypt.key"></a>`key` | `key` |  |
| <a name="fld-ccmencrypt.nonce"></a>`nonce` | `Word8Vector.vector` |  |
| <a name="fld-ccmencrypt.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-ccmencrypt.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |
| <a name="fld-ccmencrypt.taglen"></a>`tagLen` | `int` |  |

### <a name="val-ccmdecrypt"></a>`ccmDecrypt`

```sml
val ccmDecrypt : {
  key : key,
  nonce : Word8Vector.vector,
  aad : Word8Vector.vector,
  ciphertext : Word8Vector.vector,
  tag : Word8Vector.vector
} -> Word8Vector.vector
```

`ccmDecrypt {key, nonce, aad, ciphertext, tag}` authenticates `tag` in constant time and decrypts RFC 3610 AES-CCM ciphertext.

**Raises** [`AesError`](#exn-aeserror) (`"AES-CCM-TAG"`) on authentication failure without releasing plaintext.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ccmdecrypt.key"></a>`key` | `key` |  |
| <a name="fld-ccmdecrypt.nonce"></a>`nonce` | `Word8Vector.vector` |  |
| <a name="fld-ccmdecrypt.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-ccmdecrypt.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |
| <a name="fld-ccmdecrypt.tag"></a>`tag` | `Word8Vector.vector` |  |

## Key Wrap (RFC 3394 &amp; RFC 5649)

### <a name="val-keywrap"></a>`keyWrap`

```sml
val keyWrap : {kek : key, plaintext : Word8Vector.vector} -> Word8Vector.vector
```

`keyWrap {kek, plaintext}` wraps 8-byte-aligned `plaintext` (`>= 16` bytes) under RFC 3394 AES Key Wrap.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keywrap.kek"></a>`kek` | `key` |  |
| <a name="fld-keywrap.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-keyunwrap"></a>`keyUnwrap`

```sml
val keyUnwrap : {kek : key, ciphertext : Word8Vector.vector} -> Word8Vector.vector
```

`keyUnwrap {kek, ciphertext}` unwraps and verifies RFC 3394 AES Key Wrap ciphertext.

**Raises** [`AesError`](#exn-aeserror) (`"AES-KW-TAG"`) if integrity check value does not match `0xA6A6A6A6A6A6A6A6`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keyunwrap.kek"></a>`kek` | `key` |  |
| <a name="fld-keyunwrap.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |

### <a name="val-keywrappad"></a>`keyWrapPad`

```sml
val keyWrapPad : {kek : key, plaintext : Word8Vector.vector} -> Word8Vector.vector
```

`keyWrapPad {kek, plaintext}` wraps arbitrary-length `plaintext` (`>= 1` byte) under RFC 5649 AES Key Wrap with Padding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keywrappad.kek"></a>`kek` | `key` |  |
| <a name="fld-keywrappad.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-keyunwrappad"></a>`keyUnwrapPad`

```sml
val keyUnwrapPad : {kek : key, ciphertext : Word8Vector.vector} -> Word8Vector.vector
```

`keyUnwrapPad {kek, ciphertext}` unwraps and verifies RFC 5649 AES-KWP ciphertext.

**Raises** [`AesError`](#exn-aeserror) (`"AES-KWP-TAG"`) if integrity check value or padding is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keyunwrappad.kek"></a>`kek` | `key` |  |
| <a name="fld-keyunwrappad.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/crypto/aes\_sig.sml; do not edit.</sub>
