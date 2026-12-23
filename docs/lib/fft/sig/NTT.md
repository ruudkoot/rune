# signature NTT

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **NTT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/fft/ntt\_sig.sml](../../../../lib/fft/ntt_sig.sml) |

## Synopsis

```sml
signature NTT
structure Ntt :> NTT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ntt`](../str/Ntt.md) | Exact modular Number-Theoretic Transforms (NTT) over prime fields and exact / arbitrary-modulus integer polynomial convolution via 3-prime CRT. | [lib/fft/ntt.sml](../../../../lib/fft/ntt.sml) |

Exact modular Number-Theoretic Transforms (NTT) over prime fields and
exact / arbitrary-modulus integer polynomial convolution via 3-prime CRT.

Provides native zero-[`IntInf`](../../basis/str/IntInf.md)\-allocation [`Word64`](../../basis/str/Word64.md) modular arithmetic for
primes `< 2^62`, arbitrary-precision [`IntInf`](../../basis/str/IntInf.md) NTT for larger primes,
mixed-radix support for any transform length dividing `p - 1`, and
exact signed [`IntInf`](../../basis/str/IntInf.md) convolution via Garner CRT with automatic 24-bit
limb chunking for huge coefficients.

**Equivalents** `sympy.ntt`, `sympy.intt`, FLINT `nmod_poly_mul_fft`, and
PARI/GP `Flx_mul`.

## Interface

<pre>
signature NTT =
sig
  type <a href="#type-modulus">modulus</a>
  val <a href="#val-prime998244353">prime998244353</a> : modulus
  val <a href="#val-prime2281701377">prime2281701377</a> : modulus
  val <a href="#val-prime2013265921">prime2013265921</a> : modulus
  val <a href="#val-prime469762049">prime469762049</a> : modulus
  val <a href="#val-prime60bit">prime60Bit</a> : modulus
  val <a href="#val-makemodulus">makeModulus</a> : {<a href="#fld-makemodulus.p">p</a> : IntInf.int, <a href="#fld-makemodulus.root">root</a> : IntInf.int option} -&gt; modulus
  val <a href="#val-modulusprime">modulusPrime</a> : modulus -&gt; IntInf.int
  val <a href="#val-primitiveroot">primitiveRoot</a> : modulus -&gt; IntInf.int
  val <a href="#val-nttword64">nttWord64</a> : modulus -&gt; Word64.word vector -&gt; Word64.word vector
  val <a href="#val-inttword64">inttWord64</a> : modulus -&gt; Word64.word vector -&gt; Word64.word vector
  val <a href="#val-convolvemodword64">convolveModWord64</a> : modulus -&gt; Word64.word vector * Word64.word vector -&gt; Word64.word vector
  val <a href="#val-ntt">ntt</a> : modulus -&gt; IntInf.int vector -&gt; IntInf.int vector
  val <a href="#val-intt">intt</a> : modulus -&gt; IntInf.int vector -&gt; IntInf.int vector
  val <a href="#val-convolvemod">convolveMod</a> : modulus -&gt; IntInf.int vector * IntInf.int vector -&gt; IntInf.int vector
  val <a href="#val-convolveexact">convolveExact</a> : IntInf.int vector * IntInf.int vector -&gt; IntInf.int vector
  val <a href="#val-convolvearbitrarymod">convolveArbitraryMod</a> : IntInf.int -&gt; IntInf.int vector * IntInf.int vector -&gt; IntInf.int vector
end
</pre>

### <a name="type-modulus"></a>`modulus`

```sml
type modulus
```

Opaque NTT prime modulus carrying validated prime, primitive root, and Word64 arithmetic metadata.

### <a name="val-prime998244353"></a>`prime998244353`

```sml
val prime998244353 : modulus
```

Standard 30-bit NTT prime `998244353 = 119 * 2^23 + 1` with primitive root `3`.

### <a name="val-prime2281701377"></a>`prime2281701377`

```sml
val prime2281701377 : modulus
```

Standard 32-bit NTT prime `2281701377 = 17 * 2^27 + 1` with primitive root `3`.

### <a name="val-prime2013265921"></a>`prime2013265921`

```sml
val prime2013265921 : modulus
```

Standard 31-bit NTT prime `2013265921 = 15 * 2^27 + 1` with primitive root `31`.

### <a name="val-prime469762049"></a>`prime469762049`

```sml
val prime469762049 : modulus
```

Standard 29-bit NTT prime `469762049 = 7 * 2^26 + 1` with primitive root `3`.

### <a name="val-prime60bit"></a>`prime60Bit`

```sml
val prime60Bit : modulus
```

Standard 60-bit NTT prime `1152921504606830593 = 2^60 - 2^14 + 1` with primitive root `10`.

### <a name="val-makemodulus"></a>`makeModulus`

```sml
val makeModulus : {p : IntInf.int, root : IntInf.int option} -> modulus
```

`makeModulus {p, root}` validates that `p >= 2` is prime and returns a modulus with primitive root `g`.

If `root = SOME g`, verifies `0 < g < p` and that `g` generates `(Z/pZ)*`; if `NONE`, finds the smallest primitive root.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.SingularModulus`](../sig/FFT_ERROR.md#con-singularmodulus)) if `p < 2`, `p` is composite, or `root` is not a primitive root.

**Example** `modulusPrime (makeModulus {p = IntInf.fromInt 17, root = NONE}) = IntInf.fromInt 17`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makemodulus.p"></a>`p` | `IntInf.int` |  |
| <a name="fld-makemodulus.root"></a>`root` | `IntInf.int option` |  |

### <a name="val-modulusprime"></a>`modulusPrime`

```sml
val modulusPrime : modulus -> IntInf.int
```

`modulusPrime m` returns the prime `p` of modulus `m`.

**Example** `modulusPrime prime998244353 = IntInf.fromInt 998244353`

### <a name="val-primitiveroot"></a>`primitiveRoot`

```sml
val primitiveRoot : modulus -> IntInf.int
```

`primitiveRoot m` returns the validated primitive root modulo `p` of `m`.

**Example** `primitiveRoot prime998244353 = IntInf.fromInt 3`

### <a name="val-nttword64"></a>`nttWord64`

```sml
val nttWord64 : modulus -> Word64.word vector -> Word64.word vector
```

`nttWord64 m v` computes the forward NTT of `v` modulo `m` using zero-[`IntInf`](../../basis/str/IntInf.md)\-allocation [`Word64`](../../basis/str/Word64.md) arithmetic.

Requires `p < 2^62`, `n = Vector.length v > 0`, and `n` dividing `p - 1`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.SingularModulus`](../sig/FFT_ERROR.md#con-singularmodulus), [`FftError.InvalidDtype`](../sig/FFT_ERROR.md#con-invaliddtype), [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-inttword64"></a>`inttWord64`

```sml
val inttWord64 : modulus -> Word64.word vector -> Word64.word vector
```

`inttWord64 m v` computes the inverse NTT of `v` modulo `m` using zero-[`IntInf`](../../basis/str/IntInf.md)\-allocation [`Word64`](../../basis/str/Word64.md) arithmetic.

Requires `p < 2^62`, `n = Vector.length v > 0`, and `n` dividing `p - 1`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.SingularModulus`](../sig/FFT_ERROR.md#con-singularmodulus), [`FftError.InvalidDtype`](../sig/FFT_ERROR.md#con-invaliddtype), [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-convolvemodword64"></a>`convolveModWord64`

```sml
val convolveModWord64 : modulus -> Word64.word vector * Word64.word vector -> Word64.word vector
```

`convolveModWord64 m (a, b)` computes the exact linear polynomial product of `a` and `b` modulo `m` in [`Word64`](../../basis/str/Word64.md).

Returns an empty vector if either input is empty; otherwise returns length `|a| + |b| - 1`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.SingularModulus`](../sig/FFT_ERROR.md#con-singularmodulus), [`FftError.InvalidDtype`](../sig/FFT_ERROR.md#con-invaliddtype), [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ntt"></a>`ntt`

```sml
val ntt : modulus -> IntInf.int vector -> IntInf.int vector
```

`ntt m v` computes the forward NTT of arbitrary-precision vector `v` modulo `m`.

**Equivalents** `sympy.ntt`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.SingularModulus`](../sig/FFT_ERROR.md#con-singularmodulus), [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-intt"></a>`intt`

```sml
val intt : modulus -> IntInf.int vector -> IntInf.int vector
```

`intt m v` computes the inverse NTT of arbitrary-precision vector `v` modulo `m`.

**Equivalents** `sympy.intt`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.SingularModulus`](../sig/FFT_ERROR.md#con-singularmodulus), [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-convolvemod"></a>`convolveMod`

```sml
val convolveMod : modulus -> IntInf.int vector * IntInf.int vector -> IntInf.int vector
```

`convolveMod m (a, b)` computes the exact linear polynomial product of `a` and `b` modulo `m`.

**Equivalents** FLINT `nmod_poly_mul_fft`, PARI/GP `Flx_mul`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.SingularModulus`](../sig/FFT_ERROR.md#con-singularmodulus), [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-convolveexact"></a>`convolveExact`

```sml
val convolveExact : IntInf.int vector * IntInf.int vector -> IntInf.int vector
```

`convolveExact (a, b)` computes the exact signed [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) polynomial product of `a` and `b`.

Uses 3-prime Garner CRT over `[998244353, 2281701377, 2013265921]` and automatic 24-bit limb chunking for huge coefficients.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)) if output or intermediate size exceeds [`FftError.defaultLimits`](../sig/FFT_ERROR.md#val-defaultlimits).

**Example** `convolveExact (Vector.fromList [IntInf.fromInt 1, IntInf.fromInt ~2], Vector.fromList [IntInf.fromInt 3, IntInf.fromInt 4]) = Vector.fromList [IntInf.fromInt 3, IntInf.fromInt ~2, IntInf.fromInt ~8]`

### <a name="val-convolvearbitrarymod"></a>`convolveArbitraryMod`

```sml
val convolveArbitraryMod : IntInf.int -> IntInf.int vector * IntInf.int vector -> IntInf.int vector
```

`convolveArbitraryMod modVal (a, b)` computes the linear polynomial product of `a` and `b` modulo `modVal` in `[0, modVal)`.

Supports any integer `modVal >= 1` (prime or composite) via exact CRT convolution.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.SingularModulus`](../sig/FFT_ERROR.md#con-singularmodulus), [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

---

<sub>Generated by runedoc from lib/fft/ntt\_sig.sml; do not edit.</sub>
