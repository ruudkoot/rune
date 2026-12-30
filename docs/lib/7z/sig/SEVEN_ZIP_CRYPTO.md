# signature SEVEN_ZIP_CRYPTO

[7z archives](../README.md) &rsaquo; Compression and archives &rsaquo; **SEVEN_ZIP_CRYPTO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/7z/seven\_zip\_crypto\_sig.sml](../../../../lib/7z/seven_zip_crypto_sig.sml) |

## Synopsis

```sml
signature SEVEN_ZIP_CRYPTO
structure SevenZipCrypto :> SEVEN_ZIP_CRYPTO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SevenZipCrypto`](../str/SevenZipCrypto.md) | 7z `7zAES` (Method `06 F1 07 01`) encryption and decryption over Aes and lib/digest Sha256 (docs/plans/lib/7zip.md, M6). | [lib/7z/seven\_zip\_crypto.sml](../../../../lib/7z/seven_zip_crypto.sml) |

7z `7zAES` (Method `06 F1 07 01`) encryption and decryption over [`Aes`](../../crypto/str/Aes.md).

Provides the variable-length salt/IV/cycles property codec, UTF-16LE
password `2^N`\-round SHA-256 KDF with DoS cap, and zero-padded AES-256-CBC.

## Interface

<pre>
signature SEVEN_ZIP_CRYPTO =
sig
  type <a href="#type-aes_props">aes_props</a> = {
    <a href="#fld-aes_props.numcyclespower">numCyclesPower</a> : int,
    <a href="#fld-aes_props.salt">salt</a> : Word8Vector.vector,
    <a href="#fld-aes_props.iv">iv</a> : Word8Vector.vector
  }
  exception <a href="#exn-cryptoerror">CryptoError</a> of {<a href="#fld-cryptoerror.code">code</a> : string, <a href="#fld-cryptoerror.message">message</a> : string}
  val <a href="#val-defaultcyclespower">defaultCyclesPower</a> : int
  val <a href="#val-defaultmaxcyclespower">defaultMaxCyclesPower</a> : int
  val <a href="#val-decodeprops">decodeProps</a> : Word8Vector.vector -&gt; aes_props
  val <a href="#val-encodeprops">encodeProps</a> : aes_props -&gt; Word8Vector.vector
  val <a href="#val-derivekey">deriveKey</a> : {<a href="#fld-derivekey.password">password</a> : string, <a href="#fld-derivekey.props">props</a> : aes_props, <a href="#fld-derivekey.maxcyclespower">maxCyclesPower</a> : int} -&gt; Word8Vector.vector
  val <a href="#val-encrypt">encrypt</a> : {<a href="#fld-encrypt.password">password</a> : string, <a href="#fld-encrypt.props">props</a> : aes_props, <a href="#fld-encrypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-decrypt">decrypt</a> : {
    <a href="#fld-decrypt.password">password</a> : string,
    <a href="#fld-decrypt.props">props</a> : aes_props,
    <a href="#fld-decrypt.maxcyclespower">maxCyclesPower</a> : int,
    <a href="#fld-decrypt.unpacksize">unpackSize</a> : IntInf.int,
    <a href="#fld-decrypt.data">data</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-makerandomprops">makeRandomProps</a> : {<a href="#fld-makerandomprops.cyclespower">cyclesPower</a> : int, <a href="#fld-makerandomprops.saltlen">saltLen</a> : int, <a href="#fld-makerandomprops.ivlen">ivLen</a> : int, <a href="#fld-makerandomprops.seed">seed</a> : Word64.word option} -&gt; aes_props
end
</pre>

### <a name="type-aes_props"></a>`aes_props`

```sml
type aes_props = {
  numCyclesPower : int,
  salt : Word8Vector.vector,
  iv : Word8Vector.vector
}
```

Decoded `06 F1 07 01` `7zAES` coder properties.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aes_props.numcyclespower"></a>`numCyclesPower` | `int` |  |
| <a name="fld-aes_props.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-aes_props.iv"></a>`iv` | `Word8Vector.vector` |  |

### <a name="exn-cryptoerror"></a>`CryptoError`

```sml
exception CryptoError of {code : string, message : string}
```

Raised on malformed `7zAES` property bytes, KDF cycle limit exceeded, or block alignment errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cryptoerror.code"></a>`code` | `string` |  |
| <a name="fld-cryptoerror.message"></a>`message` | `string` |  |

### <a name="val-defaultcyclespower"></a>`defaultCyclesPower`

```sml
val defaultCyclesPower : int
```

Default `numCyclesPower` (`19` \= `524,288` SHA-256 iterations, matching official 7-Zip).

### <a name="val-defaultmaxcyclespower"></a>`defaultMaxCyclesPower`

```sml
val defaultMaxCyclesPower : int
```

Default maximum `numCyclesPower` accepted on read (`24` \= `16,777,216` iterations) against KDF DoS bombs.

### <a name="val-decodeprops"></a>`decodeProps`

```sml
val decodeProps : Word8Vector.vector -> aes_props
```

`decodeProps v` parses the 1..34-byte `06 F1 07 01` property block.

### <a name="val-encodeprops"></a>`encodeProps`

```sml
val encodeProps : aes_props -> Word8Vector.vector
```

`encodeProps p` serializes [`aes_props`](#type-aes_props) into minimal canonical 7z wire bytes.

**Example** `decodeProps (encodeProps {numCyclesPower = 19, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, Word8.fromInt)}) = {numCyclesPower = 19, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, Word8.fromInt)}`

### <a name="val-derivekey"></a>`deriveKey`

```sml
val deriveKey : {password : string, props : aes_props, maxCyclesPower : int} -> Word8Vector.vector
```

`deriveKey {password, props, maxCyclesPower}` derives the 32-byte AES-256 key via UTF-16LE + `2^numCyclesPower` SHA-256 rounds.

**Raises** [`CryptoError`](#exn-cryptoerror) with `"KDF-LIMIT"` if `numCyclesPower <> 63` and `numCyclesPower > maxCyclesPower`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-derivekey.password"></a>`password` | `string` |  |
| <a name="fld-derivekey.props"></a>`props` | `aes_props` |  |
| <a name="fld-derivekey.maxcyclespower"></a>`maxCyclesPower` | `int` |  |

### <a name="val-encrypt"></a>`encrypt`

```sml
val encrypt : {password : string, props : aes_props, data : Word8Vector.vector} -> Word8Vector.vector
```

`encrypt {password, props, data}` encrypts `data` under 7zAES zero-padded AES-256-CBC.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encrypt.password"></a>`password` | `string` |  |
| <a name="fld-encrypt.props"></a>`props` | `aes_props` |  |
| <a name="fld-encrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-decrypt"></a>`decrypt`

```sml
val decrypt : {
  password : string,
  props : aes_props,
  maxCyclesPower : int,
  unpackSize : IntInf.int,
  data : Word8Vector.vector
} -> Word8Vector.vector
```

`decrypt {password, props, maxCyclesPower, unpackSize, data}` decrypts 7zAES ciphertext and trims to `unpackSize`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decrypt.password"></a>`password` | `string` |  |
| <a name="fld-decrypt.props"></a>`props` | `aes_props` |  |
| <a name="fld-decrypt.maxcyclespower"></a>`maxCyclesPower` | `int` |  |
| <a name="fld-decrypt.unpacksize"></a>`unpackSize` | `IntInf.int` |  |
| <a name="fld-decrypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-makerandomprops"></a>`makeRandomProps`

```sml
val makeRandomProps : {cyclesPower : int, saltLen : int, ivLen : int, seed : Word64.word option} -> aes_props
```

`makeRandomProps {cyclesPower, saltLen, ivLen, seed}` generates [`aes_props`](#type-aes_props) with fresh salt and IV (16-byte padded).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makerandomprops.cyclespower"></a>`cyclesPower` | `int` |  |
| <a name="fld-makerandomprops.saltlen"></a>`saltLen` | `int` |  |
| <a name="fld-makerandomprops.ivlen"></a>`ivLen` | `int` |  |
| <a name="fld-makerandomprops.seed"></a>`seed` | `Word64.word option` |  |

---

<sub>Generated by runedoc from lib/7z/seven\_zip\_crypto\_sig.sml; do not edit.</sub>
