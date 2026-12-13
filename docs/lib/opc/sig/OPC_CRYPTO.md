# signature OPC_CRYPTO

[Open Packaging Conventions](../README.md) &rsaquo; Data formats &rsaquo; **OPC_CRYPTO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/opc/opc\_crypto\_sig.sml](../../../../lib/opc/opc_crypto_sig.sml) |

## Synopsis

```sml
signature OPC_CRYPTO
structure OpcCrypto :> OPC_CRYPTO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OpcCrypto`](../str/OpcCrypto.md) | Microsoft \[MS-OFFCRYPTO\] Agile (v4.4) and Standard (v2.2/3.2/4.2) Office Document Cryptography over OpcCfb, ArchiveAes, and lib/digest (docs/plans/lib/ooxml.md, M3). | [lib/opc/opc\_crypto.sml](../../../../lib/opc/opc_crypto.sml) |

Microsoft \[MS-OFFCRYPTO\] Office Document Cryptography:
Agile Encryption (v4.4: AES-128/192/256-CBC + SHA-1/256/384/512 + HMAC)
and Standard Encryption (v2.2/3.2/4.2: AES-128/192/256-ECB + SHA-1)
over [`OpcCfb`](../str/OpcCfb.md).

## Interface

<pre>
signature OPC_CRYPTO =
sig
  datatype <a href="#type-hash_alg">hash_alg</a> = <a href="#con-sha1">Sha1</a> | <a href="#con-sha256">Sha256</a> | <a href="#con-sha384">Sha384</a> | <a href="#con-sha512">Sha512</a>
  datatype <a href="#type-scheme">scheme</a> =
      <a href="#con-standardaes128sha1">StandardAes128Sha1</a>
    | <a href="#con-standardaes192sha1">StandardAes192Sha1</a>
    | <a href="#con-standardaes256sha1">StandardAes256Sha1</a>
    | <a href="#con-agile">Agile</a> of {
        <a href="#fld-agile.keybits">keyBits</a> : int,
        <a href="#fld-agile.hashalg">hashAlg</a> : hash_alg,
        <a href="#fld-agile.spincount">spinCount</a> : int
      }
  type <a href="#type-decrypt_options">decrypt_options</a> = {
    <a href="#fld-decrypt_options.maxspincount">maxSpinCount</a> : int,
    <a href="#fld-decrypt_options.maxoutputbytes">maxOutputBytes</a> : IntInf.int option,
    <a href="#fld-decrypt_options.verifydataintegrity">verifyDataIntegrity</a> : bool
  }
  val <a href="#val-defaultdecryptoptions">defaultDecryptOptions</a> : decrypt_options
  type <a href="#type-encrypt_options">encrypt_options</a> = {
    <a href="#fld-encrypt_options.scheme">scheme</a> : scheme,
    <a href="#fld-encrypt_options.rngseed">rngSeed</a> : Word64.word option
  }
  val <a href="#val-defaultencryptoptions">defaultEncryptOptions</a> : encrypt_options
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-notencryptedcontainer">NotEncryptedContainer</a>
    | <a href="#con-unsupportedencryption">UnsupportedEncryption</a>
    | <a href="#con-corruptencryptioninfo">CorruptEncryptionInfo</a>
    | <a href="#con-spincountexceeded">SpinCountExceeded</a>
    | <a href="#con-wrongpassword">WrongPassword</a>
    | <a href="#con-integritycheckfailed">IntegrityCheckFailed</a>
    | <a href="#con-outputlimitexceeded">OutputLimitExceeded</a>
  exception <a href="#exn-cryptoerror">CryptoError</a> of {<a href="#fld-cryptoerror.kind">kind</a> : error_kind, <a href="#fld-cryptoerror.message">message</a> : string}
  val <a href="#val-isencryptedpackage">isEncryptedPackage</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-inspectbytes">inspectBytes</a> : Word8Vector.vector -&gt; scheme
  val <a href="#val-decryptbytes">decryptBytes</a> : decrypt_options -&gt; {<a href="#fld-decryptbytes.container">container</a> : Word8Vector.vector, <a href="#fld-decryptbytes.password">password</a> : string} -&gt; Word8Vector.vector
  val <a href="#val-decryptfile">decryptFile</a> : decrypt_options -&gt; {<a href="#fld-decryptfile.path">path</a> : string, <a href="#fld-decryptfile.password">password</a> : string} -&gt; Word8Vector.vector
  val <a href="#val-encryptbytes">encryptBytes</a> : encrypt_options -&gt; {<a href="#fld-encryptbytes.packagebytes">packageBytes</a> : Word8Vector.vector, <a href="#fld-encryptbytes.password">password</a> : string} -&gt; Word8Vector.vector
  val <a href="#val-encryptfile">encryptFile</a> : encrypt_options -&gt; {<a href="#fld-encryptfile.packagebytes">packageBytes</a> : Word8Vector.vector, <a href="#fld-encryptfile.password">password</a> : string, <a href="#fld-encryptfile.outpath">outPath</a> : string} -&gt; unit
end
</pre>

### <a name="type-hash_alg"></a>`hash_alg`

```sml
datatype hash_alg = Sha1 | Sha256 | Sha384 | Sha512
```

Hash algorithm used for Agile password KDF, segment IVs, and HMAC integrity.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sha1"></a>`Sha1` |  |  |
| <a name="con-sha256"></a>`Sha256` |  |  |
| <a name="con-sha384"></a>`Sha384` |  |  |
| <a name="con-sha512"></a>`Sha512` |  |  |

### <a name="type-scheme"></a>`scheme`

```sml
datatype scheme =
    StandardAes128Sha1
  | StandardAes192Sha1
  | StandardAes256Sha1
  | Agile of {
      keyBits : int,
      hashAlg : hash_alg,
      spinCount : int
    }
```

Supported `[MS-OFFCRYPTO]` encryption schemes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-standardaes128sha1"></a>`StandardAes128Sha1` |  |  |
| <a name="con-standardaes192sha1"></a>`StandardAes192Sha1` |  |  |
| <a name="con-standardaes256sha1"></a>`StandardAes256Sha1` |  |  |
| <a name="con-agile"></a>`Agile` | `{ keyBits : int, hashAlg : hash_alg, spinCount : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-agile.keybits"></a>`keyBits` | `int` | 128, 192, or 256 |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-agile.hashalg"></a>`hashAlg` | `hash_alg` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-agile.spincount"></a>`spinCount` | `int` | Office 365 default: 100000 |

### <a name="type-decrypt_options"></a>`decrypt_options`

```sml
type decrypt_options = {
  maxSpinCount : int,
  maxOutputBytes : IntInf.int option,
  verifyDataIntegrity : bool
}
```

Decryption security limits and integrity options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decrypt_options.maxspincount"></a>`maxSpinCount` | `int` |  |
| <a name="fld-decrypt_options.maxoutputbytes"></a>`maxOutputBytes` | `IntInf.int option` |  |
| <a name="fld-decrypt_options.verifydataintegrity"></a>`verifyDataIntegrity` | `bool` |  |

### <a name="val-defaultdecryptoptions"></a>`defaultDecryptOptions`

```sml
val defaultDecryptOptions : decrypt_options
```

Safe defaults (`maxSpinCount = 1000000`, `maxOutputBytes = 256 MiB`, `verifyDataIntegrity = true`).

### <a name="type-encrypt_options"></a>`encrypt_options`

```sml
type encrypt_options = {
  scheme : scheme,
  rngSeed : Word64.word option
}
```

Encryption parameters (`rngSeed = NONE` draws fresh entropy; `SOME s` yields reproducible output).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encrypt_options.scheme"></a>`scheme` | `scheme` |  |
| <a name="fld-encrypt_options.rngseed"></a>`rngSeed` | `Word64.word option` |  |

### <a name="val-defaultencryptoptions"></a>`defaultEncryptOptions`

```sml
val defaultEncryptOptions : encrypt_options
```

Office 365 default: Agile AES-256-CBC, SHA-512, 100,000 spins.

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    NotEncryptedContainer
  | UnsupportedEncryption
  | CorruptEncryptionInfo
  | SpinCountExceeded
  | WrongPassword
  | IntegrityCheckFailed
  | OutputLimitExceeded
```

Failure categories for `[MS-OFFCRYPTO]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notencryptedcontainer"></a>`NotEncryptedContainer` |  |  |
| <a name="con-unsupportedencryption"></a>`UnsupportedEncryption` |  |  |
| <a name="con-corruptencryptioninfo"></a>`CorruptEncryptionInfo` |  |  |
| <a name="con-spincountexceeded"></a>`SpinCountExceeded` |  |  |
| <a name="con-wrongpassword"></a>`WrongPassword` |  |  |
| <a name="con-integritycheckfailed"></a>`IntegrityCheckFailed` |  |  |
| <a name="con-outputlimitexceeded"></a>`OutputLimitExceeded` |  |  |

### <a name="exn-cryptoerror"></a>`CryptoError`

```sml
exception CryptoError of {kind : error_kind, message : string}
```

Raised on invalid encrypted containers, wrong passwords, tampered HMACs, or DoS limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cryptoerror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-cryptoerror.message"></a>`message` | `string` |  |

### <a name="val-isencryptedpackage"></a>`isEncryptedPackage`

```sml
val isEncryptedPackage : Word8Vector.vector -> bool
```

`isEncryptedPackage bytes` is `true` iff `bytes` is an OLE2 CFB container
carrying `EncryptionInfo` and `EncryptedPackage` streams.

### <a name="val-inspectbytes"></a>`inspectBytes`

```sml
val inspectBytes : Word8Vector.vector -> scheme
```

`inspectBytes bytes` inspects the `[MS-OFFCRYPTO]` scheme without requiring a password.

### <a name="val-decryptbytes"></a>`decryptBytes`

```sml
val decryptBytes : decrypt_options -> {container : Word8Vector.vector, password : string} -> Word8Vector.vector
```

`decryptBytes opts {container, password}` verifies password and HMAC integrity
and returns the decrypted OPC ZIP bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decryptbytes.container"></a>`container` | `Word8Vector.vector` |  |
| <a name="fld-decryptbytes.password"></a>`password` | `string` |  |

### <a name="val-decryptfile"></a>`decryptFile`

```sml
val decryptFile : decrypt_options -> {path : string, password : string} -> Word8Vector.vector
```

`decryptFile opts {path, password}` decrypts an on-disk encrypted Office file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decryptfile.path"></a>`path` | `string` |  |
| <a name="fld-decryptfile.password"></a>`password` | `string` |  |

### <a name="val-encryptbytes"></a>`encryptBytes`

```sml
val encryptBytes : encrypt_options -> {packageBytes : Word8Vector.vector, password : string} -> Word8Vector.vector
```

`encryptBytes opts {packageBytes, password}` encrypts OPC ZIP bytes into an
OLE2 CFB `[MS-OFFCRYPTO]` container interoperable with Office 365.

**Example** `let val opts = {scheme = Agile {keyBits = 128, hashAlg = Sha256, spinCount = 100}, rngSeed = SOME 0w42} val pt = Byte.stringToBytes "PK-test-payload" val enc = encryptBytes opts {packageBytes = pt, password = "secret"} in decryptBytes defaultDecryptOptions {container = enc, password = "secret"} = pt end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encryptbytes.packagebytes"></a>`packageBytes` | `Word8Vector.vector` |  |
| <a name="fld-encryptbytes.password"></a>`password` | `string` |  |

### <a name="val-encryptfile"></a>`encryptFile`

```sml
val encryptFile : encrypt_options -> {packageBytes : Word8Vector.vector, password : string, outPath : string} -> unit
```

`encryptFile opts {packageBytes, password, outPath}` writes an encrypted Office file atomically.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encryptfile.packagebytes"></a>`packageBytes` | `Word8Vector.vector` |  |
| <a name="fld-encryptfile.password"></a>`password` | `string` |  |
| <a name="fld-encryptfile.outpath"></a>`outPath` | `string` |  |

---

<sub>Generated by runedoc from lib/opc/opc\_crypto\_sig.sml; do not edit.</sub>
