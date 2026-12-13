# signature ARCHIVE_AES

[Archive foundations](../README.md) &rsaquo; Compression &rsaquo; **ARCHIVE_AES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/archive/archive\_aes\_sig.sml](../../../../lib/archive/archive_aes_sig.sml) |

## Synopsis

```sml
signature ARCHIVE_AES
structure ArchiveAes :> ARCHIVE_AES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArchiveAes`](../str/ArchiveAes.md) | Pure Standard ML FIPS 197 AES-128 / AES-192 / AES-256 block cipher, CBC mode, and little-endian CTR mode shared by lib/zip and lib/7z (docs/plans/lib/7zip.md, M1). | [lib/archive/archive\_aes.sml](../../../../lib/archive/archive_aes.sml) |

Pure Standard ML FIPS 197 AES-128 / AES-192 / AES-256 block cipher,
CBC mode (used by 7z `7zAES`), and little-endian 1-based CTR mode (used by
ZIP WinZip AE-1 / AE-2).

## Interface

<pre>
signature ARCHIVE_AES =
sig
  type <a href="#type-key">key</a>
  type <a href="#type-cbc_state">cbc_state</a>
  exception <a href="#exn-aeserror">AesError</a> of {<a href="#fld-aeserror.code">code</a> : string, <a href="#fld-aeserror.message">message</a> : string}
  val <a href="#val-expandkey">expandKey</a> : Word8Vector.vector -&gt; key
  val <a href="#val-encryptblock">encryptBlock</a> : key * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decryptblock">decryptBlock</a> : key * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encryptblockinto">encryptBlockInto</a> : key * Word8Array.array * Word8Array.array -&gt; unit
  val <a href="#val-decryptblockinto">decryptBlockInto</a> : key * Word8Array.array * Word8Array.array -&gt; unit
  val <a href="#val-cbcencrypt">cbcEncrypt</a> : {<a href="#fld-cbcencrypt.key">key</a> : key, <a href="#fld-cbcencrypt.iv">iv</a> : Word8Vector.vector, <a href="#fld-cbcencrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-cbcencryptzeropad">cbcEncryptZeroPad</a> : {<a href="#fld-cbcencryptzeropad.key">key</a> : key, <a href="#fld-cbcencryptzeropad.iv">iv</a> : Word8Vector.vector, <a href="#fld-cbcencryptzeropad.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-cbcdecrypt">cbcDecrypt</a> : {<a href="#fld-cbcdecrypt.key">key</a> : key, <a href="#fld-cbcdecrypt.iv">iv</a> : Word8Vector.vector, <a href="#fld-cbcdecrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-ecbencryptzeropad">ecbEncryptZeroPad</a> : {<a href="#fld-ecbencryptzeropad.key">key</a> : key, <a href="#fld-ecbencryptzeropad.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-ecbdecrypt">ecbDecrypt</a> : {<a href="#fld-ecbdecrypt.key">key</a> : key, <a href="#fld-ecbdecrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-newcbcstate">newCbcState</a> : {<a href="#fld-newcbcstate.key">key</a> : key, <a href="#fld-newcbcstate.iv">iv</a> : Word8Vector.vector} -&gt; cbc_state
  val <a href="#val-cbcencryptblocks">cbcEncryptBlocks</a> : cbc_state * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-cbcdecryptblocks">cbcDecryptBlocks</a> : cbc_state * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-ctrcryptle">ctrCryptLE</a> : {<a href="#fld-ctrcryptle.key">key</a> : key, <a href="#fld-ctrcryptle.initialcounter">initialCounter</a> : IntInf.int, <a href="#fld-ctrcryptle.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
end
</pre>

### <a name="type-key"></a>`key`

```sml
type key
```

Expanded FIPS 197 AES round-key schedule (10, 12, or 14 rounds).

### <a name="type-cbc_state"></a>`cbc_state`

```sml
type cbc_state
```

Mutable streaming AES-CBC encryption or decryption state.

### <a name="exn-aeserror"></a>`AesError`

```sml
exception AesError of {code : string, message : string}
```

Raised on invalid AES key length (must be 16, 24, or 32 bytes), invalid IV length (must be 16 bytes), or non-block-aligned CBC input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aeserror.code"></a>`code` | `string` |  |
| <a name="fld-aeserror.message"></a>`message` | `string` |  |

### <a name="val-expandkey"></a>`expandKey`

```sml
val expandKey : Word8Vector.vector -> key
```

`expandKey rawKey` expands a 16-, 24-, or 32-byte key into an AES key schedule.

**Raises** [`AesError`](#exn-aeserror) with `"AES-KEY-LEN"` if `Word8Vector.length rawKey` is not 16, 24, or 32.

### <a name="val-encryptblock"></a>`encryptBlock`

```sml
val encryptBlock : key * Word8Vector.vector -> Word8Vector.vector
```

`encryptBlock (k, plain16)` encrypts one 16-byte block under `k` (FIPS 197 Cipher).

### <a name="val-decryptblock"></a>`decryptBlock`

```sml
val decryptBlock : key * Word8Vector.vector -> Word8Vector.vector
```

`decryptBlock (k, cipher16)` decrypts one 16-byte block under `k` (FIPS 197 InvCipher).

**Example** `let val k = expandKey (Word8Vector.tabulate (16, Word8.fromInt)) val p = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 17)) in decryptBlock (k, encryptBlock (k, p)) = p end`

### <a name="val-encryptblockinto"></a>`encryptBlockInto`

```sml
val encryptBlockInto : key * Word8Array.array * Word8Array.array -> unit
```

`encryptBlockInto (k, src, dst)` encrypts 16 bytes from `src` into `dst` with zero allocation.

### <a name="val-decryptblockinto"></a>`decryptBlockInto`

```sml
val decryptBlockInto : key * Word8Array.array * Word8Array.array -> unit
```

`decryptBlockInto (k, src, dst)` decrypts 16 bytes from `src` into `dst` with zero allocation.

### <a name="val-cbcencrypt"></a>`cbcEncrypt`

```sml
val cbcEncrypt : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`cbcEncrypt {key, iv, data}` encrypts 16-byte-aligned `data` under AES-CBC without adding extra padding.

**Raises** [`AesError`](#exn-aeserror) with `"AES-BLOCK-LEN"` if `Word8Vector.length data mod 16 <> 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cbcencrypt.key"></a>`key` | `key` |  |
| <a name="fld-cbcencrypt.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-cbcencrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-cbcencryptzeropad"></a>`cbcEncryptZeroPad`

```sml
val cbcEncryptZeroPad : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`cbcEncryptZeroPad {key, iv, data}` encrypts `data` under AES-CBC, zero-padding the final partial block to 16 bytes (7z `7zAES` framing).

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

**Raises** [`AesError`](#exn-aeserror) with `"AES-BLOCK-LEN"` if `Word8Vector.length data mod 16 <> 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cbcdecrypt.key"></a>`key` | `key` |  |
| <a name="fld-cbcdecrypt.iv"></a>`iv` | `Word8Vector.vector` |  |
| <a name="fld-cbcdecrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-ecbencryptzeropad"></a>`ecbEncryptZeroPad`

```sml
val ecbEncryptZeroPad : {key : key, data : Word8Vector.vector} -> Word8Vector.vector
```

`ecbEncryptZeroPad {key, data}` encrypts `data` under AES-ECB, zero-padding the final partial block to 16 bytes (`[MS-OFFCRYPTO]` Standard Encryption).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecbencryptzeropad.key"></a>`key` | `key` |  |
| <a name="fld-ecbencryptzeropad.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-ecbdecrypt"></a>`ecbDecrypt`

```sml
val ecbDecrypt : {key : key, data : Word8Vector.vector} -> Word8Vector.vector
```

`ecbDecrypt {key, data}` decrypts 16-byte-aligned ciphertext `data` under AES-ECB.

**Raises** [`AesError`](#exn-aeserror) with `"AES-BLOCK-LEN"` if `Word8Vector.length data mod 16 <> 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecbdecrypt.key"></a>`key` | `key` |  |
| <a name="fld-ecbdecrypt.data"></a>`data` | `Word8Vector.vector` |  |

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

`cbcEncryptBlocks (st, sl)` encrypts 16-byte-aligned slice `sl` in streaming CBC mode, advancing `st`.

### <a name="val-cbcdecryptblocks"></a>`cbcDecryptBlocks`

```sml
val cbcDecryptBlocks : cbc_state * Word8VectorSlice.slice -> Word8Vector.vector
```

`cbcDecryptBlocks (st, sl)` decrypts 16-byte-aligned slice `sl` in streaming CBC mode, advancing `st`.

### <a name="val-ctrcryptle"></a>`ctrCryptLE`

```sml
val ctrCryptLE : {key : key, initialCounter : IntInf.int, data : Word8Vector.vector} -> Word8Vector.vector
```

`ctrCryptLE {key, initialCounter, data}` applies little-endian 128-bit counter-mode AES keystream (WinZip AE-1/AE-2 starts at `1`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctrcryptle.key"></a>`key` | `key` |  |
| <a name="fld-ctrcryptle.initialcounter"></a>`initialCounter` | `IntInf.int` |  |
| <a name="fld-ctrcryptle.data"></a>`data` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/archive/archive\_aes\_sig.sml; do not edit.</sub>
