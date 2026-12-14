# signature ODF_CRYPTO

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; **ODF_CRYPTO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/odf/odf\_crypto\_sig.sml](../../../../lib/odf/odf_crypto_sig.sml) |

## Synopsis

```sml
signature ODF_CRYPTO
structure OdfCrypto :> ODF_CRYPTO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfCrypto`](../str/OdfCrypto.md) | OASIS ODF Part 2 per-entry encryption across all 3 ODF eras: \- Era 1: Pure-SML Blowfish-CFB-64 + PBKDF2-SHA1 + SHA1/1K \- Era 2: ArchiveAes AES-128/192/256-CBC (W3C pad) + PBKDF2-SHA1/SHA256 + SHA256/1K \- Era 3: ArchiveAes AES-256-GCM + pure-SML RFC 9106 Argon2id (BLAKE2b-512) (docs/plans/lib/odf.md, M3). | [lib/odf/odf\_crypto.sml](../../../../lib/odf/odf_crypto.sml) |

OASIS ODF Part 2 sections 3.4 and 4.8 per-entry package encryption across
all three ODF cryptographic eras: Blowfish-CFB-64 + PBKDF2-SHA1,
AES-256-CBC (W3C pad) + PBKDF2-SHA1/SHA256, and ODF 1.3/1.4 AES-256-GCM +
RFC 9106 Argon2id.

## Interface

<pre>
signature ODF_CRYPTO =
sig
  datatype <a href="#type-cipher_alg">cipher_alg</a> =
      <a href="#con-blowfishcfb">BlowfishCfb</a>
    | <a href="#con-aes128cbc">Aes128Cbc</a>
    | <a href="#con-aes192cbc">Aes192Cbc</a>
    | <a href="#con-aes256cbc">Aes256Cbc</a>
    | <a href="#con-aes256gcm">Aes256Gcm</a>
  datatype <a href="#type-kdf_alg">kdf_alg</a> =
      <a href="#con-pbkdf2sha1">Pbkdf2Sha1</a> of {<a href="#fld-pbkdf2sha1.iterations">iterations</a> : int}
    | <a href="#con-pbkdf2sha256">Pbkdf2Sha256</a> of {<a href="#fld-pbkdf2sha256.iterations">iterations</a> : int}
    | <a href="#con-argon2id">Argon2id</a> of {<a href="#fld-argon2id.iterations">iterations</a> : int, <a href="#fld-argon2id.memorykib">memoryKiB</a> : int, <a href="#fld-argon2id.lanes">lanes</a> : int}
  datatype <a href="#type-start_key_alg">start_key_alg</a> = <a href="#con-startsha1">StartSha1</a> | <a href="#con-startsha256">StartSha256</a> | <a href="#con-startnone">StartNone</a>
  datatype <a href="#type-checksum_alg">checksum_alg</a> = <a href="#con-checksumsha1_1k">ChecksumSha1_1K</a> | <a href="#con-checksumsha256_1k">ChecksumSha256_1K</a> | <a href="#con-checksumnone">ChecksumNone</a>
  type <a href="#type-entry_encryption">entry_encryption</a> = {
    <a href="#fld-entry_encryption.cipher">cipher</a> : cipher_alg,
    <a href="#fld-entry_encryption.kdf">kdf</a> : kdf_alg,
    <a href="#fld-entry_encryption.startkey">startKey</a> : start_key_alg,
    <a href="#fld-entry_encryption.checksum">checksum</a> : checksum_alg,
    <a href="#fld-entry_encryption.checksumbytes">checksumBytes</a> : Word8Vector.vector option,
    <a href="#fld-entry_encryption.salt">salt</a> : Word8Vector.vector,
    <a href="#fld-entry_encryption.iv">iv</a> : Word8Vector.vector,
    <a href="#fld-entry_encryption.keysize">keySize</a> : int,
    <a href="#fld-entry_encryption.uncompressedsize">uncompressedSize</a> : IntInf.int
  }
  type <a href="#type-decrypt_limits">decrypt_limits</a> = {
    <a href="#fld-decrypt_limits.maxpbkdf2iterations">maxPbkdf2Iterations</a> : int,
    <a href="#fld-decrypt_limits.maxargon2memorykib">maxArgon2MemoryKiB</a> : int,
    <a href="#fld-decrypt_limits.maxargon2iterations">maxArgon2Iterations</a> : int,
    <a href="#fld-decrypt_limits.maxuncompressedbytes">maxUncompressedBytes</a> : IntInf.int option
  }
  val <a href="#val-defaultdecryptlimits">defaultDecryptLimits</a> : decrypt_limits
  type <a href="#type-encrypt_profile">encrypt_profile</a> = {
    <a href="#fld-encrypt_profile.cipher">cipher</a> : cipher_alg,
    <a href="#fld-encrypt_profile.kdf">kdf</a> : kdf_alg,
    <a href="#fld-encrypt_profile.rngseed">rngSeed</a> : Word64.word option
  }
  val <a href="#val-odf13defaultprofile">odf13DefaultProfile</a> : encrypt_profile
  val <a href="#val-odf14aeadprofile">odf14AeadProfile</a> : encrypt_profile
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-unsupportedalgorithm">UnsupportedAlgorithm</a>
    | <a href="#con-corruptencryptiondata">CorruptEncryptionData</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-wrongpassword">WrongPassword</a>
    | <a href="#con-integritycheckfailed">IntegrityCheckFailed</a>
  exception <a href="#exn-odfcryptoerror">OdfCryptoError</a> of {<a href="#fld-odfcryptoerror.kind">kind</a> : error_kind, <a href="#fld-odfcryptoerror.message">message</a> : string}
  val <a href="#val-deriveargon2id">deriveArgon2id</a> : {
    <a href="#fld-deriveargon2id.password">password</a> : Word8Vector.vector,
    <a href="#fld-deriveargon2id.salt">salt</a> : Word8Vector.vector,
    <a href="#fld-deriveargon2id.iterations">iterations</a> : int,
    <a href="#fld-deriveargon2id.memorykib">memoryKiB</a> : int,
    <a href="#fld-deriveargon2id.lanes">lanes</a> : int,
    <a href="#fld-deriveargon2id.dklen">dkLen</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-argon2idfull">argon2idFull</a> : {
    <a href="#fld-argon2idfull.password">password</a> : Word8Vector.vector,
    <a href="#fld-argon2idfull.salt">salt</a> : Word8Vector.vector,
    <a href="#fld-argon2idfull.secret">secret</a> : Word8Vector.vector,
    <a href="#fld-argon2idfull.associateddata">associatedData</a> : Word8Vector.vector,
    <a href="#fld-argon2idfull.iterations">iterations</a> : int,
    <a href="#fld-argon2idfull.memorykib">memoryKiB</a> : int,
    <a href="#fld-argon2idfull.lanes">lanes</a> : int,
    <a href="#fld-argon2idfull.dklen">dkLen</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-parseencryptiondata">parseEncryptionData</a> : {<a href="#fld-parseencryptiondata.elem">elem</a> : Xml.element, <a href="#fld-parseencryptiondata.uncompressedsize">uncompressedSize</a> : IntInf.int} -&gt; entry_encryption
  val <a href="#val-writeencryptiondata">writeEncryptionData</a> : entry_encryption -&gt; Xml.element
  val <a href="#val-encryptentry">encryptEntry</a> : encrypt_profile -&gt; {
    <a href="#fld-encryptentry.password">password</a> : string,
    <a href="#fld-encryptentry.plaintext">plaintext</a> : Word8Vector.vector
  } -&gt; {ciphertext : Word8Vector.vector, meta : entry_encryption}
  val <a href="#val-decryptentry">decryptEntry</a> : decrypt_limits -&gt; {
    <a href="#fld-decryptentry.password">password</a> : string,
    <a href="#fld-decryptentry.ciphertext">ciphertext</a> : Word8Vector.vector,
    <a href="#fld-decryptentry.meta">meta</a> : entry_encryption
  } -&gt; Word8Vector.vector
end
</pre>

### <a name="type-cipher_alg"></a>`cipher_alg`

```sml
datatype cipher_alg =
    BlowfishCfb
  | Aes128Cbc
  | Aes192Cbc
  | Aes256Cbc
  | Aes256Gcm
```

ODF per-entry cipher algorithm.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-blowfishcfb"></a>`BlowfishCfb` |  |  |
| <a name="con-aes128cbc"></a>`Aes128Cbc` |  |  |
| <a name="con-aes192cbc"></a>`Aes192Cbc` |  |  |
| <a name="con-aes256cbc"></a>`Aes256Cbc` |  |  |
| <a name="con-aes256gcm"></a>`Aes256Gcm` |  |  |

### <a name="type-kdf_alg"></a>`kdf_alg`

```sml
datatype kdf_alg =
    Pbkdf2Sha1 of {iterations : int}
  | Pbkdf2Sha256 of {iterations : int}
  | Argon2id of {iterations : int, memoryKiB : int, lanes : int}
```

ODF key derivation function.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pbkdf2sha1"></a>`Pbkdf2Sha1` | `{iterations : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pbkdf2sha1.iterations"></a>`iterations` | `int` |  |
| <a name="con-pbkdf2sha256"></a>`Pbkdf2Sha256` | `{iterations : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pbkdf2sha256.iterations"></a>`iterations` | `int` |  |
| <a name="con-argon2id"></a>`Argon2id` | `{iterations : int, memoryKiB : int, lanes : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-argon2id.iterations"></a>`iterations` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-argon2id.memorykib"></a>`memoryKiB` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-argon2id.lanes"></a>`lanes` | `int` |  |

### <a name="type-start_key_alg"></a>`start_key_alg`

```sml
datatype start_key_alg = StartSha1 | StartSha256 | StartNone
```

Password pre-hash start-key generation algorithm.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-startsha1"></a>`StartSha1` |  |  |
| <a name="con-startsha256"></a>`StartSha256` |  |  |
| <a name="con-startnone"></a>`StartNone` |  |  |

### <a name="type-checksum_alg"></a>`checksum_alg`

```sml
datatype checksum_alg = ChecksumSha1_1K | ChecksumSha256_1K | ChecksumNone
```

Compressed-stream prefix checksum algorithm (omitted for AEAD AES-GCM).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-checksumsha1_1k"></a>`ChecksumSha1_1K` |  |  |
| <a name="con-checksumsha256_1k"></a>`ChecksumSha256_1K` |  |  |
| <a name="con-checksumnone"></a>`ChecksumNone` |  |  |

### <a name="type-entry_encryption"></a>`entry_encryption`

```sml
type entry_encryption = {
  cipher : cipher_alg,
  kdf : kdf_alg,
  startKey : start_key_alg,
  checksum : checksum_alg,
  checksumBytes : Word8Vector.vector option,
  salt : Word8Vector.vector,
  iv : Word8Vector.vector,
  keySize : int,
  uncompressedSize : IntInf.int
}
```

Parsed `<manifest:encryption-data>` metadata for one encrypted ZIP entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry_encryption.cipher"></a>`cipher` | `cipher_alg` |  |
| <a name="fld-entry_encryption.kdf"></a>`kdf` | `kdf_alg` |  |
| <a name="fld-entry_encryption.startkey"></a>`startKey` | `start_key_alg` |  |
| <a name="fld-entry_encryption.checksum"></a>`checksum` | `checksum_alg` |  |
| <a name="fld-entry_encryption.checksumbytes"></a>`checksumBytes` | `Word8Vector.vector option` |  |
| <a name="fld-entry_encryption.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-entry_encryption.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-entry_encryption.keysize"></a>`keySize` | `int` |  |
| <a name="fld-entry_encryption.uncompressedsize"></a>`uncompressedSize` | `IntInf.int` |  |

### <a name="type-decrypt_limits"></a>`decrypt_limits`

```sml
type decrypt_limits = {
  maxPbkdf2Iterations : int,
  maxArgon2MemoryKiB : int,
  maxArgon2Iterations : int,
  maxUncompressedBytes : IntInf.int option
}
```

Resource caps guarding KDF CPU/memory and decompression against DoS bombs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decrypt_limits.maxpbkdf2iterations"></a>`maxPbkdf2Iterations` | `int` |  |
| <a name="fld-decrypt_limits.maxargon2memorykib"></a>`maxArgon2MemoryKiB` | `int` |  |
| <a name="fld-decrypt_limits.maxargon2iterations"></a>`maxArgon2Iterations` | `int` |  |
| <a name="fld-decrypt_limits.maxuncompressedbytes"></a>`maxUncompressedBytes` | `IntInf.int option` |  |

### <a name="val-defaultdecryptlimits"></a>`defaultDecryptLimits`

```sml
val defaultDecryptLimits : decrypt_limits
```

Default safe decryption limits.

**Example** `#maxPbkdf2Iterations defaultDecryptLimits > 0 andalso #maxArgon2MemoryKiB defaultDecryptLimits > 0`

### <a name="type-encrypt_profile"></a>`encrypt_profile`

```sml
type encrypt_profile = {
  cipher : cipher_alg,
  kdf : kdf_alg,
  rngSeed : Word64.word option
}
```

Parameters controlling encryption of newly created or updated ODF entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encrypt_profile.cipher"></a>`cipher` | `cipher_alg` |  |
| <a name="fld-encrypt_profile.kdf"></a>`kdf` | `kdf_alg` |  |
| <a name="fld-encrypt_profile.rngseed"></a>`rngSeed` | `Word64.word option` |  |

### <a name="val-odf13defaultprofile"></a>`odf13DefaultProfile`

```sml
val odf13DefaultProfile : encrypt_profile
```

Widely interoperable ODF 1.3 default: AES-256-CBC (W3C pad) + PBKDF2-SHA256 (100,000 iterations).

### <a name="val-odf14aeadprofile"></a>`odf14AeadProfile`

```sml
val odf14AeadProfile : encrypt_profile
```

Modern ODF 1.4 / LibreOffice 24.2+ AEAD profile: AES-256-GCM + Argon2id (t=3, m=65536 KiB, p=4).

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    UnsupportedAlgorithm
  | CorruptEncryptionData
  | LimitExceeded
  | WrongPassword
  | IntegrityCheckFailed
```

Error categories raised by [`OdfCrypto`](../str/OdfCrypto.md).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unsupportedalgorithm"></a>`UnsupportedAlgorithm` |  |  |
| <a name="con-corruptencryptiondata"></a>`CorruptEncryptionData` |  |  |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  |  |
| <a name="con-wrongpassword"></a>`WrongPassword` |  |  |
| <a name="con-integritycheckfailed"></a>`IntegrityCheckFailed` |  |  |

### <a name="exn-odfcryptoerror"></a>`OdfCryptoError`

```sml
exception OdfCryptoError of {kind : error_kind, message : string}
```

Raised on encryption, decryption, KDF limit, or authentication failures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-odfcryptoerror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-odfcryptoerror.message"></a>`message` | `string` |  |

### <a name="val-deriveargon2id"></a>`deriveArgon2id`

```sml
val deriveArgon2id : {
  password : Word8Vector.vector,
  salt : Word8Vector.vector,
  iterations : int,
  memoryKiB : int,
  lanes : int,
  dkLen : int
} -> Word8Vector.vector
```

`deriveArgon2id spec` computes RFC 9106 Argon2id with empty secret and associated data.

**Example** `Word8Vector.length (deriveArgon2id {password = Byte.stringToBytes "pw", salt = Byte.stringToBytes "12345678", iterations = 1, memoryKiB = 32, lanes = 1, dkLen = 32}) = 32`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deriveargon2id.password"></a>`password` | `Word8Vector.vector` |  |
| <a name="fld-deriveargon2id.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-deriveargon2id.iterations"></a>`iterations` | `int` |  |
| <a name="fld-deriveargon2id.memorykib"></a>`memoryKiB` | `int` |  |
| <a name="fld-deriveargon2id.lanes"></a>`lanes` | `int` |  |
| <a name="fld-deriveargon2id.dklen"></a>`dkLen` | `int` |  |

### <a name="val-argon2idfull"></a>`argon2idFull`

```sml
val argon2idFull : {
  password : Word8Vector.vector,
  salt : Word8Vector.vector,
  secret : Word8Vector.vector,
  associatedData : Word8Vector.vector,
  iterations : int,
  memoryKiB : int,
  lanes : int,
  dkLen : int
} -> Word8Vector.vector
```

`argon2idFull spec` computes RFC 9106 Argon2id with optional `secret` and `associatedData` (for RFC 9106 section 5.3 KATs).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-argon2idfull.password"></a>`password` | `Word8Vector.vector` |  |
| <a name="fld-argon2idfull.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-argon2idfull.secret"></a>`secret` | `Word8Vector.vector` |  |
| <a name="fld-argon2idfull.associateddata"></a>`associatedData` | `Word8Vector.vector` |  |
| <a name="fld-argon2idfull.iterations"></a>`iterations` | `int` |  |
| <a name="fld-argon2idfull.memorykib"></a>`memoryKiB` | `int` |  |
| <a name="fld-argon2idfull.lanes"></a>`lanes` | `int` |  |
| <a name="fld-argon2idfull.dklen"></a>`dkLen` | `int` |  |

### <a name="val-parseencryptiondata"></a>`parseEncryptionData`

```sml
val parseEncryptionData : {elem : Xml.element, uncompressedSize : IntInf.int} -> entry_encryption
```

`parseEncryptionData elem` parses a `<manifest:encryption-data>` element paired with `uncompressedSize`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parseencryptiondata.elem"></a>`elem` | `Xml.element` |  |
| <a name="fld-parseencryptiondata.uncompressedsize"></a>`uncompressedSize` | `IntInf.int` |  |

### <a name="val-writeencryptiondata"></a>`writeEncryptionData`

```sml
val writeEncryptionData : entry_encryption -> Xml.element
```

`writeEncryptionData meta` builds a `<manifest:encryption-data>` XML element.

### <a name="val-encryptentry"></a>`encryptEntry`

```sml
val encryptEntry : encrypt_profile -> {
  password : string,
  plaintext : Word8Vector.vector
} -> {ciphertext : Word8Vector.vector, meta : entry_encryption}
```

`encryptEntry profile {password, plaintext}` compresses and encrypts `plaintext` per ODF Part 2 section 3.4.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encryptentry.password"></a>`password` | `string` |  |
| <a name="fld-encryptentry.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-decryptentry"></a>`decryptEntry`

```sml
val decryptEntry : decrypt_limits -> {
  password : string,
  ciphertext : Word8Vector.vector,
  meta : entry_encryption
} -> Word8Vector.vector
```

`decryptEntry limits {password, ciphertext, meta}` verifies integrity, decrypts, and inflates `ciphertext`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decryptentry.password"></a>`password` | `string` |  |
| <a name="fld-decryptentry.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |
| <a name="fld-decryptentry.meta"></a>`meta` | `entry_encryption` |  |

---

<sub>Generated by runedoc from lib/odf/odf\_crypto\_sig.sml; do not edit.</sub>
