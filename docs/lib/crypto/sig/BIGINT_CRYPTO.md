# signature BIGINT_CRYPTO

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography and digests &rsaquo; **BIGINT_CRYPTO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/crypto/bigint\_crypto\_sig.sml](../../../../lib/crypto/bigint_crypto_sig.sml) |

## Synopsis

```sml
signature BIGINT_CRYPTO
structure BigIntCrypto :> BIGINT_CRYPTO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BigIntCrypto`](../str/BigIntCrypto.md) | BigIntCrypto: modular arithmetic, OS2IP/I2OSP, Tonelli-Shanks modSqrt, and Miller-Rabin prime generation over GMP IntInf (docs/plans/lib/pki.md, M3). | [lib/crypto/bigint\_crypto.sml](../../../../lib/crypto/bigint_crypto.sml) |

Arbitrary-precision modular arithmetic, RFC 8017 octet-string conversions,
Tonelli-Shanks modular square roots, and strong Miller-Rabin prime
generation over Rune's GMP-backed [`IntInf.int`](../../basis/sig/INTEGER.md#type-int).

## Interface

<pre>
signature BIGINT_CRYPTO =
sig
  val <a href="#val-bitlength">bitLength</a> : IntInf.int -&gt; int
  val <a href="#val-bytelength">byteLength</a> : IntInf.int -&gt; int
  val <a href="#val-os2ip">os2ip</a> : Word8Vector.vector -&gt; IntInf.int
  val <a href="#val-i2osp">i2osp</a> : IntInf.int * int -&gt; Word8Vector.vector
  val <a href="#val-os2iple">os2ipLE</a> : Word8Vector.vector -&gt; IntInf.int
  val <a href="#val-i2osple">i2ospLE</a> : IntInf.int * int -&gt; Word8Vector.vector
  val <a href="#val-gcd">gcd</a> : IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-modpow">modPow</a> : IntInf.int * IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-modinv">modInv</a> : IntInf.int * IntInf.int -&gt; IntInf.int option
  val <a href="#val-modsqrt">modSqrt</a> : IntInf.int * IntInf.int -&gt; IntInf.int option
  val <a href="#val-isprobableprime">isProbablePrime</a> : CryptoRandom.source -&gt; {<a href="#fld-isprobableprime.n">n</a> : IntInf.int, <a href="#fld-isprobableprime.rounds">rounds</a> : int} -&gt; bool
  val <a href="#val-generateprime">generatePrime</a> : CryptoRandom.source -&gt; int -&gt; IntInf.int
end
</pre>

### <a name="val-bitlength"></a>`bitLength`

```sml
val bitLength : IntInf.int -> int
```

`bitLength n` returns the minimum number of bits required to represent non-negative `n` (`0` for `0`).

**Example** `BigIntCrypto.bitLength (IntInf.fromInt 255) = 8`

### <a name="val-bytelength"></a>`byteLength`

```sml
val byteLength : IntInf.int -> int
```

`byteLength n` returns `(bitLength n + 7) div 8` (`0` for `0`).

### <a name="val-os2ip"></a>`os2ip`

```sml
val os2ip : Word8Vector.vector -> IntInf.int
```

`os2ip bv` decodes big-endian unsigned bytes `bv` into a non-negative [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) (RFC 8017 section 4.2).

### <a name="val-i2osp"></a>`i2osp`

```sml
val i2osp : IntInf.int * int -> Word8Vector.vector
```

`i2osp (x, len)` encodes non-negative `x` as an exact `len`\-byte big-endian octet string (RFC 8017 section 4.1).

**Raises** [`Overflow`](../../basis/sig/GENERAL.md#exn-overflow) if `x < 0` or `x >= 256^len`.

### <a name="val-os2iple"></a>`os2ipLE`

```sml
val os2ipLE : Word8Vector.vector -> IntInf.int
```

`os2ipLE bv` decodes little-endian unsigned bytes `bv` into a non-negative [`IntInf.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-i2osple"></a>`i2ospLE`

```sml
val i2ospLE : IntInf.int * int -> Word8Vector.vector
```

`i2ospLE (x, len)` encodes non-negative `x` as an exact `len`\-byte little-endian octet string.

### <a name="val-gcd"></a>`gcd`

```sml
val gcd : IntInf.int * IntInf.int -> IntInf.int
```

`gcd (a, b)` computes the non-negative greatest common divisor of `a` and `b`.

### <a name="val-modpow"></a>`modPow`

```sml
val modPow : IntInf.int * IntInf.int * IntInf.int -> IntInf.int
```

`modPow (base, exp, modulus)` computes `base^exp mod modulus` for `exp >= 0, modulus > 0`.

**Example** `BigIntCrypto.modPow (IntInf.fromInt 2, IntInf.fromInt 10, IntInf.fromInt 1000) = IntInf.fromInt 24`

### <a name="val-modinv"></a>`modInv`

```sml
val modInv : IntInf.int * IntInf.int -> IntInf.int option
```

`modInv (a, m)` computes the multiplicative inverse `x in [0, m)` with `a * x = 1 (mod m)`, or `NONE` if `gcd (a, m) <> 1`.

**Example** `BigIntCrypto.modInv (IntInf.fromInt 3, IntInf.fromInt 11) = SOME (IntInf.fromInt 4)`

### <a name="val-modsqrt"></a>`modSqrt`

```sml
val modSqrt : IntInf.int * IntInf.int -> IntInf.int option
```

`modSqrt (a, p)` computes a square root `r` satisfying `r^2 = a (mod p)` for odd prime `p` via Tonelli-Shanks, or `NONE` if `a` is a quadratic non-residue.

### <a name="val-isprobableprime"></a>`isProbablePrime`

```sml
val isProbablePrime : CryptoRandom.source -> {n : IntInf.int, rounds : int} -> bool
```

`isProbablePrime rng {n, rounds}` tests whether `n` is prime via small-prime trial division followed by `rounds` Miller-Rabin bases.

**Example** `BigIntCrypto.isProbablePrime (CryptoRandom.drbgFromSeed (Byte.stringToBytes "p")) {n = IntInf.fromInt 65537, rounds = 16}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isprobableprime.n"></a>`n` | `IntInf.int` |  |
| <a name="fld-isprobableprime.rounds"></a>`rounds` | `int` |  |

### <a name="val-generateprime"></a>`generatePrime`

```sml
val generatePrime : CryptoRandom.source -> int -> IntInf.int
```

`generatePrime rng bits` generates a random `bits`\-bit probable prime with top two bits set (`bits >= 16`).

---

<sub>Generated by runedoc from lib/crypto/bigint\_crypto\_sig.sml; do not edit.</sub>
