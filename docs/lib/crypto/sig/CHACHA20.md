# signature CHACHA20

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography &rsaquo; **CHACHA20**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/crypto/chacha20\_sig.sml](../../../../lib/crypto/chacha20_sig.sml) |

## Synopsis

```sml
signature CHACHA20
structure ChaCha20 :> CHACHA20
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChaCha20`](../str/ChaCha20.md) | ChaCha20: RFC 8439 ChaCha20, XChaCha20, Poly1305, and ChaCha20-Poly1305 AEAD (docs/plans/lib/pki.md, M2). | [lib/crypto/chacha20.sml](../../../../lib/crypto/chacha20.sml) |

RFC 8439 ChaCha20 stream cipher, XChaCha20 (192-bit nonce), Poly1305
one-time authenticator, and ChaCha20-Poly1305 AEAD (`TLS_CHACHA20_POLY1305_SHA256`).

## Interface

<pre>
signature CHACHA20 =
sig
  exception <a href="#exn-chachaerror">ChaChaError</a> of {<a href="#fld-chachaerror.code">code</a> : string, <a href="#fld-chachaerror.message">message</a> : string}
  val <a href="#val-block">block</a> : {<a href="#fld-block.key">key</a> : Word8Vector.vector, <a href="#fld-block.counter">counter</a> : Word32.word, <a href="#fld-block.nonce12">nonce12</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-crypt">crypt</a> : {<a href="#fld-crypt.key">key</a> : Word8Vector.vector, <a href="#fld-crypt.counter">counter</a> : Word32.word, <a href="#fld-crypt.nonce12">nonce12</a> : Word8Vector.vector, <a href="#fld-crypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-hchacha20">hchacha20</a> : {<a href="#fld-hchacha20.key">key</a> : Word8Vector.vector, <a href="#fld-hchacha20.nonce16">nonce16</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-xchacha20crypt">xchacha20Crypt</a> : {<a href="#fld-xchacha20crypt.key">key</a> : Word8Vector.vector, <a href="#fld-xchacha20crypt.counter">counter</a> : Word32.word, <a href="#fld-xchacha20crypt.nonce24">nonce24</a> : Word8Vector.vector, <a href="#fld-xchacha20crypt.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-poly1305">poly1305</a> : {<a href="#fld-poly1305.key32">key32</a> : Word8Vector.vector, <a href="#fld-poly1305.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-aeadencrypt">aeadEncrypt</a> : {
    <a href="#fld-aeadencrypt.key">key</a> : Word8Vector.vector,
    <a href="#fld-aeadencrypt.nonce12">nonce12</a> : Word8Vector.vector,
    <a href="#fld-aeadencrypt.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-aeadencrypt.plaintext">plaintext</a> : Word8Vector.vector
  } -&gt; {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
  val <a href="#val-aeaddecrypt">aeadDecrypt</a> : {
    <a href="#fld-aeaddecrypt.key">key</a> : Word8Vector.vector,
    <a href="#fld-aeaddecrypt.nonce12">nonce12</a> : Word8Vector.vector,
    <a href="#fld-aeaddecrypt.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-aeaddecrypt.ciphertext">ciphertext</a> : Word8Vector.vector,
    <a href="#fld-aeaddecrypt.tag">tag</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
end
</pre>

### <a name="exn-chachaerror"></a>`ChaChaError`

```sml
exception ChaChaError of {code : string, message : string}
```

Raised on invalid key/nonce/tag length or AEAD authentication failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chachaerror.code"></a>`code` | `string` |  |
| <a name="fld-chachaerror.message"></a>`message` | `string` |  |

### <a name="val-block"></a>`block`

```sml
val block : {key : Word8Vector.vector, counter : Word32.word, nonce12 : Word8Vector.vector} -> Word8Vector.vector
```

`block {key, counter, nonce12}` generates one raw 64-byte ChaCha20 keystream block (also used for QUIC RFC 9001 header protection).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-block.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-block.counter"></a>`counter` | `Word32.word` |  |
| <a name="fld-block.nonce12"></a>`nonce12` | `Word8Vector.vector` |  |

### <a name="val-crypt"></a>`crypt`

```sml
val crypt : {key : Word8Vector.vector, counter : Word32.word, nonce12 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`crypt {key, counter, nonce12, data}` XORs `data` with the RFC 8439 ChaCha20 keystream starting at `counter`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-crypt.counter"></a>`counter` | `Word32.word` |  |
| <a name="fld-crypt.nonce12"></a>`nonce12` | `Word8Vector.vector` |  |
| <a name="fld-crypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-hchacha20"></a>`hchacha20`

```sml
val hchacha20 : {key : Word8Vector.vector, nonce16 : Word8Vector.vector} -> Word8Vector.vector
```

`hchacha20 {key, nonce16}` derives a 32-byte subkey per draft-irtf-cfrg-xchacha.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hchacha20.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-hchacha20.nonce16"></a>`nonce16` | `Word8Vector.vector` |  |

### <a name="val-xchacha20crypt"></a>`xchacha20Crypt`

```sml
val xchacha20Crypt : {key : Word8Vector.vector, counter : Word32.word, nonce24 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`xchacha20Crypt {key, counter, nonce24, data}` XORs `data` with the XChaCha20 keystream (192-bit nonce).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xchacha20crypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-xchacha20crypt.counter"></a>`counter` | `Word32.word` |  |
| <a name="fld-xchacha20crypt.nonce24"></a>`nonce24` | `Word8Vector.vector` |  |
| <a name="fld-xchacha20crypt.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-poly1305"></a>`poly1305`

```sml
val poly1305 : {key32 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`poly1305 {key32, data}` computes the 16-byte RFC 8439 section 2.5 Poly1305 authentication tag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-poly1305.key32"></a>`key32` | `Word8Vector.vector` |  |
| <a name="fld-poly1305.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-aeadencrypt"></a>`aeadEncrypt`

```sml
val aeadEncrypt : {
  key : Word8Vector.vector,
  nonce12 : Word8Vector.vector,
  aad : Word8Vector.vector,
  plaintext : Word8Vector.vector
} -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
```

`aeadEncrypt {key, nonce12, aad, plaintext}` encrypts and authenticates under RFC 8439 section 2.8 ChaCha20-Poly1305.

**Example** `let val k = Word8Vector.tabulate (32, Word8.fromInt) val n = Word8Vector.tabulate (12, Word8.fromInt) val p = Byte.stringToBytes "hello" val {ciphertext, tag} = ChaCha20.aeadEncrypt {key = k, nonce12 = n, aad = Word8Vector.fromList [], plaintext = p} in ChaCha20.aeadDecrypt {key = k, nonce12 = n, aad = Word8Vector.fromList [], ciphertext = ciphertext, tag = tag} = p end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aeadencrypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-aeadencrypt.nonce12"></a>`nonce12` | `Word8Vector.vector` |  |
| <a name="fld-aeadencrypt.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-aeadencrypt.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-aeaddecrypt"></a>`aeadDecrypt`

```sml
val aeadDecrypt : {
  key : Word8Vector.vector,
  nonce12 : Word8Vector.vector,
  aad : Word8Vector.vector,
  ciphertext : Word8Vector.vector,
  tag : Word8Vector.vector
} -> Word8Vector.vector
```

`aeadDecrypt {key, nonce12, aad, ciphertext, tag}` authenticates `tag` in constant time and decrypts ChaCha20-Poly1305 ciphertext.

**Raises** [`ChaChaError`](#exn-chachaerror) (`"CHACHA-TAG"`) on authentication failure without releasing plaintext.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aeaddecrypt.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-aeaddecrypt.nonce12"></a>`nonce12` | `Word8Vector.vector` |  |
| <a name="fld-aeaddecrypt.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-aeaddecrypt.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |
| <a name="fld-aeaddecrypt.tag"></a>`tag` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/crypto/chacha20\_sig.sml; do not edit.</sub>
