# signature CRYPTO_RANDOM

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography and digests &rsaquo; **CRYPTO_RANDOM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/crypto/crypto\_random\_sig.sml](../../../../lib/crypto/crypto_random_sig.sml) |

## Synopsis

```sml
signature CRYPTO_RANDOM
structure CryptoRandom :> CRYPTO_RANDOM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CryptoRandom`](../str/CryptoRandom.md) | CryptoRandom: fail-closed OS CSPRNG over Runtime.randomBytes and NIST SP 800-90A HMAC\_DRBG(SHA-256) (docs/plans/lib/pki.md, M2). | [lib/crypto/crypto\_random.sml](../../../../lib/crypto/crypto_random.sml) |

Fail-closed operating-system CSPRNG ([`Runtime.randomBytes`](../../basis/sig/RUNTIME.md#val-randombytes)) and deterministic
NIST SP 800-90A `HMAC_DRBG(SHA-256)` for reproducible tests and KATs.

## Interface

<pre>
signature CRYPTO_RANDOM =
sig
  type <a href="#type-drbg">drbg</a>
  datatype <a href="#type-source">source</a> =
      <a href="#con-osrandom">OsRandom</a>
    | <a href="#con-drbg">Drbg</a> of drbg
  exception <a href="#exn-entropyunavailable">EntropyUnavailable</a> of string
  val <a href="#val-osbytes">osBytes</a> : int -&gt; Word8Vector.vector
  val <a href="#val-newhmacdrbg">newHmacDrbg</a> : {
    <a href="#fld-newhmacdrbg.entropy">entropy</a> : Word8Vector.vector,
    <a href="#fld-newhmacdrbg.nonce">nonce</a> : Word8Vector.vector,
    <a href="#fld-newhmacdrbg.personalization">personalization</a> : Word8Vector.vector
  } -&gt; drbg
  val <a href="#val-drbgfromseed">drbgFromSeed</a> : Word8Vector.vector -&gt; source
  val <a href="#val-reseeddrbg">reseedDrbg</a> : drbg * Word8Vector.vector * Word8Vector.vector -&gt; unit
  val <a href="#val-bytes">bytes</a> : source -&gt; int -&gt; Word8Vector.vector
  val <a href="#val-intinfbelow">intInfBelow</a> : source -&gt; IntInf.int -&gt; IntInf.int
  val <a href="#val-intinfrange">intInfRange</a> : source -&gt; IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-wipearray">wipeArray</a> : Word8Array.array -&gt; unit
end
</pre>

### <a name="type-drbg"></a>`drbg`

```sml
type drbg
```

Mutable deterministic NIST SP 800-90A `HMAC_DRBG(SHA-256)` state.

### <a name="type-source"></a>`source`

```sml
datatype source =
    OsRandom
  | Drbg of drbg
```

Cryptographic randomness source passed explicitly to randomized algorithms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-osrandom"></a>`OsRandom` |  | Operating-system CSPRNG (`/dev/urandom` or Windows `RtlGenRandom`); fails closed if unavailable. |
| <a name="con-drbg"></a>`Drbg` | `drbg` | Deterministic NIST SP 800-90A `HMAC_DRBG(SHA-256)` for reproducible tests/KATs. |

### <a name="exn-entropyunavailable"></a>`EntropyUnavailable`

```sml
exception EntropyUnavailable of string
```

Raised when the operating system provides no cryptographic entropy or returns a short read.

### <a name="val-osbytes"></a>`osBytes`

```sml
val osBytes : int -> Word8Vector.vector
```

`osBytes n` returns `n` cryptographic random bytes from the operating system.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `n < 0`; [`EntropyUnavailable`](#exn-entropyunavailable) if OS entropy is unavailable.

**Example** `Word8Vector.length (CryptoRandom.osBytes 32) = 32`

### <a name="val-newhmacdrbg"></a>`newHmacDrbg`

```sml
val newHmacDrbg : {
  entropy : Word8Vector.vector,
  nonce : Word8Vector.vector,
  personalization : Word8Vector.vector
} -> drbg
```

`newHmacDrbg {entropy, nonce, personalization}` instantiates a NIST SP 800-90A `HMAC_DRBG(SHA-256)`.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `Word8Vector.length entropy < 16`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newhmacdrbg.entropy"></a>`entropy` | `Word8Vector.vector` |  |
| <a name="fld-newhmacdrbg.nonce"></a>`nonce` | `Word8Vector.vector` |  |
| <a name="fld-newhmacdrbg.personalization"></a>`personalization` | `Word8Vector.vector` |  |

### <a name="val-drbgfromseed"></a>`drbgFromSeed`

```sml
val drbgFromSeed : Word8Vector.vector -> source
```

`drbgFromSeed seed` creates a deterministic [`source`](#type-source) seeded from 32+ bytes (or hashes shorter seeds via SHA-256) for tests.

**Example** `let val s = CryptoRandom.drbgFromSeed (Byte.stringToBytes "test-seed") in Word8Vector.length (CryptoRandom.bytes s 16) = 16 end`

### <a name="val-reseeddrbg"></a>`reseedDrbg`

```sml
val reseedDrbg : drbg * Word8Vector.vector * Word8Vector.vector -> unit
```

`reseedDrbg (d, entropy, additional)` reseeds `d` with fresh entropy per SP 800-90A section 10.1.2.4.

### <a name="val-bytes"></a>`bytes`

```sml
val bytes : source -> int -> Word8Vector.vector
```

`bytes src n` generates `n` cryptographic random bytes from `src`.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `n < 0`; [`EntropyUnavailable`](#exn-entropyunavailable) if `src = OsRandom` and OS entropy fails.

### <a name="val-intinfbelow"></a>`intInfBelow`

```sml
val intInfBelow : source -> IntInf.int -> IntInf.int
```

`intInfBelow src bound` samples a uniform unbiased integer in `[0, bound)` via rejection sampling.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `bound <= 0`.

### <a name="val-intinfrange"></a>`intInfRange`

```sml
val intInfRange : source -> IntInf.int * IntInf.int -> IntInf.int
```

`intInfRange src (lo, hi)` samples a uniform unbiased integer in `[lo, hi]` inclusive.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `lo > hi`.

### <a name="val-wipearray"></a>`wipeArray`

```sml
val wipeArray : Word8Array.array -> unit
```

`wipeArray arr` overwrites every byte of mutable buffer `arr` with zero.

---

<sub>Generated by runedoc from lib/crypto/crypto\_random\_sig.sml; do not edit.</sub>
