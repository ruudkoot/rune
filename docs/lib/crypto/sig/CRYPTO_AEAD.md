# signature CRYPTO_AEAD

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography and digests &rsaquo; **CRYPTO_AEAD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/crypto/crypto\_aead\_sig.sml](../../../../lib/crypto/crypto_aead_sig.sml) |

## Synopsis

```sml
signature CRYPTO_AEAD
structure CryptoAead :> CRYPTO_AEAD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CryptoAead`](../str/CryptoAead.md) | CryptoAead: unified 5-suite TLS 1.3 AEAD facade over Aes and ChaCha20 (docs/plans/lib/pki.md, M2). | [lib/crypto/crypto\_aead.sml](../../../../lib/crypto/crypto_aead.sml) |

Unified Authenticated Encryption with Associated Data (AEAD) facade covering
all five TLS 1.3 RFC 8446 section B.4 cipher suites.

## Interface

<pre>
signature CRYPTO_AEAD =
sig
  datatype <a href="#type-alg">alg</a> =
      <a href="#con-aes128gcm">Aes128Gcm</a>
    | <a href="#con-aes256gcm">Aes256Gcm</a>
    | <a href="#con-chacha20poly1305">ChaCha20Poly1305</a>
    | <a href="#con-aes128ccm">Aes128Ccm</a>
    | <a href="#con-aes128ccm8">Aes128Ccm8</a>
  val <a href="#val-keylen">keyLen</a> : alg -&gt; int
  val <a href="#val-noncelen">nonceLen</a> : alg -&gt; int
  val <a href="#val-taglen">tagLen</a> : alg -&gt; int
  type <a href="#type-ctx">ctx</a>
  val <a href="#val-prepare">prepare</a> : alg * Word8Vector.vector -&gt; ctx
  val <a href="#val-algof">algOf</a> : ctx -&gt; alg
  val <a href="#val-sealctx">sealCtx</a> : ctx * {
    <a href="#fld-sealctx.nonce">nonce</a> : Word8Vector.vector,
    <a href="#fld-sealctx.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-sealctx.plaintext">plaintext</a> : Word8Vector.vector
  } -&gt; {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
  val <a href="#val-openctx">openCtx</a> : ctx * {
    <a href="#fld-openctx.nonce">nonce</a> : Word8Vector.vector,
    <a href="#fld-openctx.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-openctx.ciphertext">ciphertext</a> : Word8Vector.vector,
    <a href="#fld-openctx.tag">tag</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector option
  val <a href="#val-seal">seal</a> : {
    <a href="#fld-seal.alg">alg</a> : alg,
    <a href="#fld-seal.key">key</a> : Word8Vector.vector,
    <a href="#fld-seal.nonce">nonce</a> : Word8Vector.vector,
    <a href="#fld-seal.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-seal.plaintext">plaintext</a> : Word8Vector.vector
  } -&gt; {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
  val <a href="#val-openbox">openBox</a> : {
    <a href="#fld-openbox.alg">alg</a> : alg,
    <a href="#fld-openbox.key">key</a> : Word8Vector.vector,
    <a href="#fld-openbox.nonce">nonce</a> : Word8Vector.vector,
    <a href="#fld-openbox.aad">aad</a> : Word8Vector.vector,
    <a href="#fld-openbox.ciphertext">ciphertext</a> : Word8Vector.vector,
    <a href="#fld-openbox.tag">tag</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector option
end
</pre>

### <a name="type-alg"></a>`alg`

```sml
datatype alg =
    Aes128Gcm
  | Aes256Gcm
  | ChaCha20Poly1305
  | Aes128Ccm
  | Aes128Ccm8
```

All five TLS 1.3 RFC 8446 AEAD algorithms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-aes128gcm"></a>`Aes128Gcm` |  |  |
| <a name="con-aes256gcm"></a>`Aes256Gcm` |  |  |
| <a name="con-chacha20poly1305"></a>`ChaCha20Poly1305` |  |  |
| <a name="con-aes128ccm"></a>`Aes128Ccm` |  |  |
| <a name="con-aes128ccm8"></a>`Aes128Ccm8` |  |  |

### <a name="val-keylen"></a>`keyLen`

```sml
val keyLen : alg -> int
```

`keyLen a` returns the required key length in bytes (`16` or `32`).

**Example** `CryptoAead.keyLen CryptoAead.Aes256Gcm = 32`

### <a name="val-noncelen"></a>`nonceLen`

```sml
val nonceLen : alg -> int
```

`nonceLen a` returns the standard TLS 1.3 nonce length in bytes (`12`).

### <a name="val-taglen"></a>`tagLen`

```sml
val tagLen : alg -> int
```

`tagLen a` returns the authentication tag length in bytes (`16`, or `8` for [`Aes128Ccm8`](#con-aes128ccm8)).

### <a name="type-ctx"></a>`ctx`

```sml
type ctx
```

Pre-expanded per-key AEAD context amortizing AES key expansion and GHASH tables across records.

### <a name="val-prepare"></a>`prepare`

```sml
val prepare : alg * Word8Vector.vector -> ctx
```

`prepare (alg, key)` validates `key` length and pre-expands per-key state for `alg`.

**Raises** [`CryptoError.CryptoError`](../sig/CRYPTO_ERROR.md#exn-cryptoerror) (`"AEAD-KEY-LEN"`) if key length is invalid.

### <a name="val-algof"></a>`algOf`

```sml
val algOf : ctx -> alg
```

`algOf c` returns the AEAD algorithm bound to `c`.

### <a name="val-sealctx"></a>`sealCtx`

```sml
val sealCtx : ctx * {
  nonce : Word8Vector.vector,
  aad : Word8Vector.vector,
  plaintext : Word8Vector.vector
} -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
```

`sealCtx (c, {nonce, aad, plaintext})` encrypts and authenticates `plaintext` using pre-expanded `c`.

**Raises** [`CryptoError.CryptoError`](../sig/CRYPTO_ERROR.md#exn-cryptoerror) (`"AEAD-NONCE-LEN"`) if `nonce` is not 12 bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sealctx.nonce"></a>`nonce` | `Word8Vector.vector` |  |
| <a name="fld-sealctx.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-sealctx.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-openctx"></a>`openCtx`

```sml
val openCtx : ctx * {
  nonce : Word8Vector.vector,
  aad : Word8Vector.vector,
  ciphertext : Word8Vector.vector,
  tag : Word8Vector.vector
} -> Word8Vector.vector option
```

`openCtx (c, {nonce, aad, ciphertext, tag})` verifies `tag` in constant time and decrypts using `c`.

Returns `NONE` on verification failure or invalid `nonce`/`tag` length.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openctx.nonce"></a>`nonce` | `Word8Vector.vector` |  |
| <a name="fld-openctx.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-openctx.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |
| <a name="fld-openctx.tag"></a>`tag` | `Word8Vector.vector` |  |

### <a name="val-seal"></a>`seal`

```sml
val seal : {
  alg : alg,
  key : Word8Vector.vector,
  nonce : Word8Vector.vector,
  aad : Word8Vector.vector,
  plaintext : Word8Vector.vector
} -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}
```

`seal {alg, key, nonce, aad, plaintext}` encrypts and authenticates `plaintext` under `alg`.

**Raises** [`CryptoError.CryptoError`](../sig/CRYPTO_ERROR.md#exn-cryptoerror) (`"AEAD-KEY-LEN"` or `"AEAD-NONCE-LEN"`) if key or nonce length is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-seal.alg"></a>`alg` | `alg` |  |
| <a name="fld-seal.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-seal.nonce"></a>`nonce` | `Word8Vector.vector` |  |
| <a name="fld-seal.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-seal.plaintext"></a>`plaintext` | `Word8Vector.vector` |  |

### <a name="val-openbox"></a>`openBox`

```sml
val openBox : {
  alg : alg,
  key : Word8Vector.vector,
  nonce : Word8Vector.vector,
  aad : Word8Vector.vector,
  ciphertext : Word8Vector.vector,
  tag : Word8Vector.vector
} -> Word8Vector.vector option
```

`openBox {alg, key, nonce, aad, ciphertext, tag}` verifies `tag` in constant time and returns `SOME plaintext`, or `NONE` on authentication failure.

**Example** `let val k = Word8Vector.tabulate (16, Word8.fromInt) val n = Word8Vector.tabulate (12, Word8.fromInt) val p = Byte.stringToBytes "tls13" val {ciphertext, tag} = CryptoAead.seal {alg = CryptoAead.Aes128Gcm, key = k, nonce = n, aad = Word8Vector.fromList [], plaintext = p} in CryptoAead.openBox {alg = CryptoAead.Aes128Gcm, key = k, nonce = n, aad = Word8Vector.fromList [], ciphertext = ciphertext, tag = tag} = SOME p end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openbox.alg"></a>`alg` | `alg` |  |
| <a name="fld-openbox.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-openbox.nonce"></a>`nonce` | `Word8Vector.vector` |  |
| <a name="fld-openbox.aad"></a>`aad` | `Word8Vector.vector` |  |
| <a name="fld-openbox.ciphertext"></a>`ciphertext` | `Word8Vector.vector` |  |
| <a name="fld-openbox.tag"></a>`tag` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/crypto/crypto\_aead\_sig.sml; do not edit.</sub>
