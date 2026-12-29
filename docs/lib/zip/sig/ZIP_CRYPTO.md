# signature ZIP_CRYPTO

[ZIP archives](../README.md) &rsaquo; Compression and archives &rsaquo; **ZIP_CRYPTO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/zip/zip\_crypto\_sig.sml](../../../../lib/zip/zip_crypto_sig.sml) |

## Synopsis

```sml
signature ZIP_CRYPTO
structure ZipCrypto :> ZIP_CRYPTO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ZipCrypto`](../str/ZipCrypto.md) | ZIP entry encryption and decryption: Traditional PKWARE ZipCrypto (APPNOTE section 6.1) and WinZip AE-1 / AE-2 (FIPS 197 AES-128/192/256 little-endian 1-based CTR + PBKDF2-HMAC-SHA1 via lib/digest's Pbkdf2Sha1 + constant-time HMAC-SHA1-80 via lib/digest's Sha1 and ConstantTime.equal). | [lib/zip/zip\_crypto.sml](../../../../lib/zip/zip_crypto.sml) |

ZIP entry encryption and decryption: Traditional ZipCrypto and WinZip AES.

Implements Traditional PKWARE ZipCrypto (APPNOTE section 6.1) and WinZip
AE-1 / AE-2 (AES-128/192/256-CTR + PBKDF2-HMAC-SHA1 + constant-time
HMAC-SHA1-80 authentication).

## Contents

[Traditional PKWARE ZipCrypto](#traditional-pkware-zipcrypto) &middot;
[WinZip AE-1 / AE-2 (AES-128 / 192 / 256 CTR + HMAC-SHA1-80)](#winzip-ae-1--ae-2-aes-128--192--256-ctr--hmac-sha1-80) &middot;
[Exposed Primitives for Known-Answer Tests](#exposed-primitives-for-known-answer-tests)

## Interface

<pre>
signature ZIP_CRYPTO =
sig
  exception <a href="#exn-cryptoerror">CryptoError</a> of {<a href="#fld-cryptoerror.code">code</a> : string, <a href="#fld-cryptoerror.message">message</a> : string}
  type <a href="#type-cipher">cipher</a>
  val <a href="#val-newtraditionaldecryptor">newTraditionalDecryptor</a> :
    {<a href="#fld-newtraditionaldecryptor.password">password</a> : string, <a href="#fld-newtraditionaldecryptor.header12">header12</a> : Word8Vector.vector, <a href="#fld-newtraditionaldecryptor.checkbyte">checkByte</a> : Word8.word} -&gt; cipher
  val <a href="#val-newtraditionalencryptor">newTraditionalEncryptor</a> :
    {<a href="#fld-newtraditionalencryptor.password">password</a> : string, <a href="#fld-newtraditionalencryptor.checkbyte">checkByte</a> : Word8.word, <a href="#fld-newtraditionalencryptor.rng">rng</a> : Random.gen}
    -&gt; {cipher : cipher, header12 : Word8Vector.vector, rng : Random.gen}
  val <a href="#val-newtraditionalencryptorwith">newTraditionalEncryptorWith</a> :
    {<a href="#fld-newtraditionalencryptorwith.password">password</a> : string, <a href="#fld-newtraditionalencryptorwith.checkbyte">checkByte</a> : Word8.word, <a href="#fld-newtraditionalencryptorwith.rng">rng</a> : Random.gen option}
    -&gt; {cipher : cipher, header12 : Word8Vector.vector, rng : Random.gen option}
  val <a href="#val-saltlength">saltLength</a> : ZipFormat.aes_strength -&gt; int
  val <a href="#val-newaesdecryptor">newAesDecryptor</a> :
    {<a href="#fld-newaesdecryptor.password">password</a> : string, <a href="#fld-newaesdecryptor.strength">strength</a> : ZipFormat.aes_strength, <a href="#fld-newaesdecryptor.salt">salt</a> : Word8Vector.vector, <a href="#fld-newaesdecryptor.pwdverify">pwdVerify</a> : Word8Vector.vector}
    -&gt; cipher
  val <a href="#val-newaesencryptor">newAesEncryptor</a> :
    {<a href="#fld-newaesencryptor.password">password</a> : string, <a href="#fld-newaesencryptor.strength">strength</a> : ZipFormat.aes_strength, <a href="#fld-newaesencryptor.rng">rng</a> : Random.gen}
    -&gt; {cipher : cipher, salt : Word8Vector.vector, pwdVerify : Word8Vector.vector, rng : Random.gen}
  val <a href="#val-newaesencryptorwith">newAesEncryptorWith</a> :
    {<a href="#fld-newaesencryptorwith.password">password</a> : string, <a href="#fld-newaesencryptorwith.strength">strength</a> : ZipFormat.aes_strength, <a href="#fld-newaesencryptorwith.rng">rng</a> : Random.gen option}
    -&gt; {cipher : cipher, salt : Word8Vector.vector, pwdVerify : Word8Vector.vector, rng : Random.gen option}
  val <a href="#val-processchunk">processChunk</a> : cipher * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishauthtag">finishAuthTag</a> : cipher -&gt; Word8Vector.vector
  val <a href="#val-verifyauthtag">verifyAuthTag</a> : cipher * Word8Vector.vector -&gt; unit
  val <a href="#val-preverifyaesauthtag">preverifyAesAuthTag</a> : {
    <a href="#fld-preverifyaesauthtag.cipher">cipher</a> : cipher,
    <a href="#fld-preverifyaesauthtag.feedciphertext">feedCiphertext</a> : (Word8VectorSlice.slice -&gt; unit) -&gt; unit,
    <a href="#fld-preverifyaesauthtag.expectedtag10">expectedTag10</a> : Word8Vector.vector
  } -&gt; unit
  val <a href="#val-pbkdf2hmacsha1">pbkdf2HmacSha1</a> : {<a href="#fld-pbkdf2hmacsha1.password">password</a> : string, <a href="#fld-pbkdf2hmacsha1.salt">salt</a> : Word8Vector.vector, <a href="#fld-pbkdf2hmacsha1.iterations">iterations</a> : int, <a href="#fld-pbkdf2hmacsha1.dklen">dkLen</a> : int} -&gt; Word8Vector.vector
end
</pre>

### <a name="exn-cryptoerror"></a>`CryptoError`

```sml
exception CryptoError of {code : string, message : string}
```

Raised on wrong password, failed HMAC authentication, or truncated cipher streams.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cryptoerror.code"></a>`code` | `string` |  |
| <a name="fld-cryptoerror.message"></a>`message` | `string` |  |

### <a name="type-cipher"></a>`cipher`

```sml
type cipher
```

Mutable streaming cipher state for decrypting or encrypting a ZIP entry payload.

## Traditional PKWARE ZipCrypto

### <a name="val-newtraditionaldecryptor"></a>`newTraditionalDecryptor`

```sml
val newTraditionalDecryptor :
  {password : string, header12 : Word8Vector.vector, checkByte : Word8.word} -> cipher
```

`newTraditionalDecryptor {password, header12, checkByte}` validates the 12-byte ZipCrypto header and returns a streaming decryptor.

`checkByte` is `(crc32 >> 24)` when bit 3 is clear or `(dosTime >> 8) & 0xFF`
when bit 3 (Data Descriptor) is set.

**Raises** [`CryptoError`](#exn-cryptoerror) with `"BAD-PASSWORD"` if the header check byte fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newtraditionaldecryptor.password"></a>`password` | `string` |  |
| <a name="fld-newtraditionaldecryptor.header12"></a>`header12` | `Word8Vector.vector` |  |
| <a name="fld-newtraditionaldecryptor.checkbyte"></a>`checkByte` | `Word8.word` |  |

### <a name="val-newtraditionalencryptor"></a>`newTraditionalEncryptor`

```sml
val newTraditionalEncryptor :
  {password : string, checkByte : Word8.word, rng : Random.gen}
  -> {cipher : cipher, header12 : Word8Vector.vector, rng : Random.gen}
```

`newTraditionalEncryptor {password, checkByte, rng}` creates a streaming ZipCrypto encryptor and its 12-byte header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newtraditionalencryptor.password"></a>`password` | `string` |  |
| <a name="fld-newtraditionalencryptor.checkbyte"></a>`checkByte` | `Word8.word` |  |
| <a name="fld-newtraditionalencryptor.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-newtraditionalencryptorwith"></a>`newTraditionalEncryptorWith`

```sml
val newTraditionalEncryptorWith :
  {password : string, checkByte : Word8.word, rng : Random.gen option}
  -> {cipher : cipher, header12 : Word8Vector.vector, rng : Random.gen option}
```

`newTraditionalEncryptorWith {password, checkByte, rng}` creates a ZipCrypto encryptor using [`CryptoRandom.osBytes`](../../crypto/sig/CRYPTO_RANDOM.md#val-osbytes) when `rng = NONE`, or `rng` when `SOME`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newtraditionalencryptorwith.password"></a>`password` | `string` |  |
| <a name="fld-newtraditionalencryptorwith.checkbyte"></a>`checkByte` | `Word8.word` |  |
| <a name="fld-newtraditionalencryptorwith.rng"></a>`rng` | `Random.gen option` |  |

## WinZip AE-1 / AE-2 (AES-128 / 192 / 256 CTR + HMAC-SHA1-80)

### <a name="val-saltlength"></a>`saltLength`

```sml
val saltLength : ZipFormat.aes_strength -> int
```

`saltLength s` is `8` for `Aes128`, `12` for `Aes192`, and `16` for `Aes256`.

**Example** `saltLength ZipFormat.Aes256 = 16`

### <a name="val-newaesdecryptor"></a>`newAesDecryptor`

```sml
val newAesDecryptor :
  {password : string, strength : ZipFormat.aes_strength, salt : Word8Vector.vector, pwdVerify : Word8Vector.vector}
  -> cipher
```

`newAesDecryptor {password, strength, salt, pwdVerify}` derives AES + HMAC keys via PBKDF2-HMAC-SHA1 (1000 rounds) and verifies `pwdVerify` in constant time.

**Raises** [`CryptoError`](#exn-cryptoerror) with `"BAD-PASSWORD"` if `pwdVerify` mismatches.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newaesdecryptor.password"></a>`password` | `string` |  |
| <a name="fld-newaesdecryptor.strength"></a>`strength` | `ZipFormat.aes_strength` |  |
| <a name="fld-newaesdecryptor.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-newaesdecryptor.pwdverify"></a>`pwdVerify` | `Word8Vector.vector` |  |

### <a name="val-newaesencryptor"></a>`newAesEncryptor`

```sml
val newAesEncryptor :
  {password : string, strength : ZipFormat.aes_strength, rng : Random.gen}
  -> {cipher : cipher, salt : Word8Vector.vector, pwdVerify : Word8Vector.vector, rng : Random.gen}
```

`newAesEncryptor {password, strength, rng}` generates a salt, derives keys, and returns the streaming encryptor + salt + 2-byte password verifier.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newaesencryptor.password"></a>`password` | `string` |  |
| <a name="fld-newaesencryptor.strength"></a>`strength` | `ZipFormat.aes_strength` |  |
| <a name="fld-newaesencryptor.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-newaesencryptorwith"></a>`newAesEncryptorWith`

```sml
val newAesEncryptorWith :
  {password : string, strength : ZipFormat.aes_strength, rng : Random.gen option}
  -> {cipher : cipher, salt : Word8Vector.vector, pwdVerify : Word8Vector.vector, rng : Random.gen option}
```

`newAesEncryptorWith {password, strength, rng}` generates the AES salt using [`CryptoRandom.osBytes`](../../crypto/sig/CRYPTO_RANDOM.md#val-osbytes) when `rng = NONE`, or `rng` when `SOME`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newaesencryptorwith.password"></a>`password` | `string` |  |
| <a name="fld-newaesencryptorwith.strength"></a>`strength` | `ZipFormat.aes_strength` |  |
| <a name="fld-newaesencryptorwith.rng"></a>`rng` | `Random.gen option` |  |

### <a name="val-processchunk"></a>`processChunk`

```sml
val processChunk : cipher * Word8VectorSlice.slice -> Word8Vector.vector
```

`processChunk (c, sl)` encrypts or decrypts `sl`, updating running HMAC state on WinZip AES ciphers.

### <a name="val-finishauthtag"></a>`finishAuthTag`

```sml
val finishAuthTag : cipher -> Word8Vector.vector
```

`finishAuthTag c` computes the 10-byte WinZip HMAC-SHA1-80 authentication code (empty vector for Traditional ZipCrypto).

### <a name="val-verifyauthtag"></a>`verifyAuthTag`

```sml
val verifyAuthTag : cipher * Word8Vector.vector -> unit
```

`verifyAuthTag (c, expectedTag10)` verifies the 10-byte WinZip HMAC-SHA1-80 tag in constant time.

**Raises** [`CryptoError`](#exn-cryptoerror) with `"BAD-MAC"` if authentication fails.

### <a name="val-preverifyaesauthtag"></a>`preverifyAesAuthTag`

```sml
val preverifyAesAuthTag : {
  cipher : cipher,
  feedCiphertext : (Word8VectorSlice.slice -> unit) -> unit,
  expectedTag10 : Word8Vector.vector
} -> unit
```

`preverifyAesAuthTag {cipher, feedCiphertext, expectedTag10}` authenticates WinZip AES ciphertext in constant time prior to decryption.

Streams raw ciphertext slices via `feedCiphertext`, verifies the 10-byte
HMAC-SHA1-80 tag, and skips redundant HMAC hashing during subsequent
[`processChunk`](#val-processchunk) calls on `cipher`.

**Raises** [`CryptoError`](#exn-cryptoerror) with `"BAD-MAC"` if authentication fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-preverifyaesauthtag.cipher"></a>`cipher` | `cipher` |  |
| <a name="fld-preverifyaesauthtag.feedciphertext"></a>`feedCiphertext` | `(Word8VectorSlice.slice -> unit) -> unit` |  |
| <a name="fld-preverifyaesauthtag.expectedtag10"></a>`expectedTag10` | `Word8Vector.vector` |  |

## Exposed Primitives for Known-Answer Tests

### <a name="val-pbkdf2hmacsha1"></a>`pbkdf2HmacSha1`

```sml
val pbkdf2HmacSha1 : {password : string, salt : Word8Vector.vector, iterations : int, dkLen : int} -> Word8Vector.vector
```

`pbkdf2HmacSha1 {password, salt, iterations, dkLen}` computes RFC 2898 / RFC 8018 PBKDF2-HMAC-SHA1.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pbkdf2hmacsha1.password"></a>`password` | `string` |  |
| <a name="fld-pbkdf2hmacsha1.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-pbkdf2hmacsha1.iterations"></a>`iterations` | `int` |  |
| <a name="fld-pbkdf2hmacsha1.dklen"></a>`dkLen` | `int` |  |

---

<sub>Generated by runedoc from lib/zip/zip\_crypto\_sig.sml; do not edit.</sub>
