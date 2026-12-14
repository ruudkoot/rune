# signature LEGACY_CIPHER

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography &rsaquo; **LEGACY_CIPHER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/crypto/legacy\_cipher\_sig.sml](../../../../lib/crypto/legacy_cipher_sig.sml) |

## Synopsis

```sml
signature LEGACY_CIPHER
structure LegacyCipher :> LEGACY_CIPHER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LegacyCipher`](../str/LegacyCipher.md) | LegacyCipher: Quarantined legacy symmetric ciphers (DES, 3DES-EDE-CBC, RC2-CBC, RC4, Blowfish-CFB/CBC) for legacy PKCS\#12/PKCS\#8/ODF interop (docs/plans/lib/pki.md, M2). | [lib/crypto/legacy\_cipher.sml](../../../../lib/crypto/legacy_cipher.sml) |

Explicitly quarantined legacy symmetric ciphers for decrypting historical
PKCS\#12 (`.p12`/`.pfx`), legacy PKCS\#5/PKCS\#8 encrypted keys, and legacy
ODF 1.0–1.2 archives: DES, Triple-DES (3DES-EDE-CBC), RC2-CBC, RC4, and
Blowfish-CFB-64 / Blowfish-CBC.

NEVER use these algorithms for new encryption; prefer [`Aes`](../str/Aes.md) or [`ChaCha20`](../str/ChaCha20.md).

## Contents

[DES &amp; Triple-DES (FIPS 46-3 / SP 800-67)](#des--triple-des-fips-46-3--sp-800-67) &middot;
[RC2-CBC (RFC 2268, PKCS\#12 pbeWithSHAAnd40BitRC2-CBC)](#rc2-cbc-rfc-2268-pkcs12-pbewithshaand40bitrc2-cbc) &middot;
[RC4 (ARC4)](#rc4-arc4) &middot;
[Blowfish (Legacy ODF 1.0-1.2)](#blowfish-legacy-odf-10-12)

## Interface

<pre>
signature LEGACY_CIPHER =
sig
  exception <a href="#exn-legacyciphererror">LegacyCipherError</a> of {<a href="#fld-legacyciphererror.code">code</a> : string, <a href="#fld-legacyciphererror.message">message</a> : string}
  val <a href="#val-desencryptblock">desEncryptBlock</a> : Word8Vector.vector * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-desdecryptblock">desDecryptBlock</a> : Word8Vector.vector * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-tripledescbcencrypt">tripleDesCbcEncrypt</a> : {<a href="#fld-tripledescbcencrypt.key24">key24</a> : Word8Vector.vector, <a href="#fld-tripledescbcencrypt.iv8">iv8</a> : Word8Vector.vector, <a href="#fld-tripledescbcencrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-tripledescbcdecrypt">tripleDesCbcDecrypt</a> : {<a href="#fld-tripledescbcdecrypt.key24">key24</a> : Word8Vector.vector, <a href="#fld-tripledescbcdecrypt.iv8">iv8</a> : Word8Vector.vector, <a href="#fld-tripledescbcdecrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-rc2cbcencrypt">rc2CbcEncrypt</a> : {<a href="#fld-rc2cbcencrypt.key">key</a> : Word8Vector.vector, <a href="#fld-rc2cbcencrypt.effectivebits">effectiveBits</a> : int, <a href="#fld-rc2cbcencrypt.iv8">iv8</a> : Word8Vector.vector, <a href="#fld-rc2cbcencrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-rc2cbcdecrypt">rc2CbcDecrypt</a> : {<a href="#fld-rc2cbcdecrypt.key">key</a> : Word8Vector.vector, <a href="#fld-rc2cbcdecrypt.effectivebits">effectiveBits</a> : int, <a href="#fld-rc2cbcdecrypt.iv8">iv8</a> : Word8Vector.vector, <a href="#fld-rc2cbcdecrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-rc4crypt">rc4Crypt</a> : {<a href="#fld-rc4crypt.key">key</a> : Word8Vector.vector, <a href="#fld-rc4crypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-blowfishcfb64encrypt">blowfishCfb64Encrypt</a> : {<a href="#fld-blowfishcfb64encrypt.key">key</a> : Word8Vector.vector, <a href="#fld-blowfishcfb64encrypt.iv8">iv8</a> : Word8Vector.vector, <a href="#fld-blowfishcfb64encrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-blowfishcfb64decrypt">blowfishCfb64Decrypt</a> : {<a href="#fld-blowfishcfb64decrypt.key">key</a> : Word8Vector.vector, <a href="#fld-blowfishcfb64decrypt.iv8">iv8</a> : Word8Vector.vector, <a href="#fld-blowfishcfb64decrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-blowfishcbcencrypt">blowfishCbcEncrypt</a> : {<a href="#fld-blowfishcbcencrypt.key">key</a> : Word8Vector.vector, <a href="#fld-blowfishcbcencrypt.iv8">iv8</a> : Word8Vector.vector, <a href="#fld-blowfishcbcencrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-blowfishcbcdecrypt">blowfishCbcDecrypt</a> : {<a href="#fld-blowfishcbcdecrypt.key">key</a> : Word8Vector.vector, <a href="#fld-blowfishcbcdecrypt.iv8">iv8</a> : Word8Vector.vector, <a href="#fld-blowfishcbcdecrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
end
</pre>

### <a name="exn-legacyciphererror"></a>`LegacyCipherError`

```sml
exception LegacyCipherError of {code : string, message : string}
```

Raised on invalid key/IV length or invalid PKCS\#7 padding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-legacyciphererror.code"></a>`code` | `string` |  |
| <a name="fld-legacyciphererror.message"></a>`message` | `string` |  |

## DES &amp; Triple-DES (FIPS 46-3 / SP 800-67)

### <a name="val-desencryptblock"></a>`desEncryptBlock`

```sml
val desEncryptBlock : Word8Vector.vector * Word8Vector.vector -> Word8Vector.vector
```

`desEncryptBlock (key8, block8)` encrypts one 8-byte DES block.

### <a name="val-desdecryptblock"></a>`desDecryptBlock`

```sml
val desDecryptBlock : Word8Vector.vector * Word8Vector.vector -> Word8Vector.vector
```

`desDecryptBlock (key8, block8)` decrypts one 8-byte DES block.

### <a name="val-tripledescbcencrypt"></a>`tripleDesCbcEncrypt`

```sml
val tripleDesCbcEncrypt : {key24 : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`tripleDesCbcEncrypt {key24, iv8, data}` encrypts `data` under 3-key EDE 3DES-CBC with PKCS\#7 padding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tripledescbcencrypt.key24"></a>`key24` | `Word8Vector.vector` |  |
| <a name="fld-tripledescbcencrypt.iv8"></a>`iv8` | `Word8Vector.vector` |  |
| <a name="fld-tripledescbcencrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-tripledescbcdecrypt"></a>`tripleDesCbcDecrypt`

```sml
val tripleDesCbcDecrypt : {key24 : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`tripleDesCbcDecrypt {key24, iv8, data}` decrypts PKCS\#7-padded 3-key EDE 3DES-CBC ciphertext.

**Example** `let val k = Word8Vector.tabulate (24, Word8.fromInt) val iv = Word8Vector.tabulate (8, Word8.fromInt) val p = Byte.stringToBytes "legacy-p12" in LegacyCipher.tripleDesCbcDecrypt {key24 = k, iv8 = iv, data = LegacyCipher.tripleDesCbcEncrypt {key24 = k, iv8 = iv, data = p}} = p end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tripledescbcdecrypt.key24"></a>`key24` | `Word8Vector.vector` |  |
| <a name="fld-tripledescbcdecrypt.iv8"></a>`iv8` | `Word8Vector.vector` |  |
| <a name="fld-tripledescbcdecrypt.data"></a>`data` | `Word8Vector.vector` |  |

## RC2-CBC (RFC 2268, PKCS\#12 pbeWithSHAAnd40BitRC2-CBC)

### <a name="val-rc2cbcencrypt"></a>`rc2CbcEncrypt`

```sml
val rc2CbcEncrypt : {key : Word8Vector.vector, effectiveBits : int, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`rc2CbcEncrypt {key, effectiveBits, iv8, data}` encrypts `data` under RFC 2268 RC2-CBC with PKCS\#7 padding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rc2cbcencrypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-rc2cbcencrypt.effectivebits"></a>`effectiveBits` | `int` |  |
| <a name="fld-rc2cbcencrypt.iv8"></a>`iv8` | `Word8Vector.vector` |  |
| <a name="fld-rc2cbcencrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-rc2cbcdecrypt"></a>`rc2CbcDecrypt`

```sml
val rc2CbcDecrypt : {key : Word8Vector.vector, effectiveBits : int, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`rc2CbcDecrypt {key, effectiveBits, iv8, data}` decrypts PKCS\#7-padded RC2-CBC ciphertext.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rc2cbcdecrypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-rc2cbcdecrypt.effectivebits"></a>`effectiveBits` | `int` |  |
| <a name="fld-rc2cbcdecrypt.iv8"></a>`iv8` | `Word8Vector.vector` |  |
| <a name="fld-rc2cbcdecrypt.data"></a>`data` | `Word8Vector.vector` |  |

## RC4 (ARC4)

### <a name="val-rc4crypt"></a>`rc4Crypt`

```sml
val rc4Crypt : {key : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`rc4Crypt {key, data}` applies the RC4 keystream to `data`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rc4crypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-rc4crypt.data"></a>`data` | `Word8Vector.vector` |  |

## Blowfish (Legacy ODF 1.0-1.2)

### <a name="val-blowfishcfb64encrypt"></a>`blowfishCfb64Encrypt`

```sml
val blowfishCfb64Encrypt : {key : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`blowfishCfb64Encrypt {key, iv8, data}` encrypts `data` under 64-bit Blowfish-CFB (ODF 1.0–1.2 legacy profile).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blowfishcfb64encrypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-blowfishcfb64encrypt.iv8"></a>`iv8` | `Word8Vector.vector` |  |
| <a name="fld-blowfishcfb64encrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-blowfishcfb64decrypt"></a>`blowfishCfb64Decrypt`

```sml
val blowfishCfb64Decrypt : {key : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`blowfishCfb64Decrypt {key, iv8, data}` decrypts 64-bit Blowfish-CFB ciphertext.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blowfishcfb64decrypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-blowfishcfb64decrypt.iv8"></a>`iv8` | `Word8Vector.vector` |  |
| <a name="fld-blowfishcfb64decrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-blowfishcbcencrypt"></a>`blowfishCbcEncrypt`

```sml
val blowfishCbcEncrypt : {key : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`blowfishCbcEncrypt {key, iv8, data}` encrypts `data` under PKCS\#7-padded Blowfish-CBC.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blowfishcbcencrypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-blowfishcbcencrypt.iv8"></a>`iv8` | `Word8Vector.vector` |  |
| <a name="fld-blowfishcbcencrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-blowfishcbcdecrypt"></a>`blowfishCbcDecrypt`

```sml
val blowfishCbcDecrypt : {key : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`blowfishCbcDecrypt {key, iv8, data}` decrypts PKCS\#7-padded Blowfish-CBC ciphertext.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blowfishcbcdecrypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-blowfishcbcdecrypt.iv8"></a>`iv8` | `Word8Vector.vector` |  |
| <a name="fld-blowfishcbcdecrypt.data"></a>`data` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/crypto/legacy\_cipher\_sig.sml; do not edit.</sub>
