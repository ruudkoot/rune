# signature FFT_PLAN

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **FFT_PLAN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/fft/fft\_plan\_sig.sml](../../../../lib/fft/fft_plan_sig.sml) |

## Synopsis

```sml
signature FFT_PLAN
structure FftPlan :> FFT_PLAN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FftPlan`](../str/FftPlan.md) | Reusable immutable 1-D FFT plans, prime/smooth length helpers, and zero-allocation in-place / out-of-place execution over unboxed arrays and mutable tensors. | [lib/fft/fft\_plan.sml](../../../../lib/fft/fft_plan.sml) |

Reusable immutable 1-D FFT plans, prime/smooth length helpers, and
zero-allocation in-place / out-of-place execution over unboxed arrays and
mutable tensors.

**Equivalents** FFTW `fftw_plan_dft_1d` / `fftw_plan_dft_r2c_1d`,
Rust `rustfft::FftPlanner`, and `scipy.fft.next_fast_len`.

## Interface

<pre>
signature FFT_PLAN =
sig
  datatype <a href="#type-norm">norm</a> =
      <a href="#con-backward">Backward</a>
    | <a href="#con-ortho">Ortho</a>
    | <a href="#con-forward">Forward</a>
    | <a href="#con-unnormalized">Unnormalized</a>
  datatype <a href="#type-algorithm">algorithm</a> =
      <a href="#con-splitradix">SplitRadix</a>
    | <a href="#con-mixedradix">MixedRadix</a>
    | <a href="#con-rader">Rader</a>
    | <a href="#con-bluestein">Bluestein</a>
  type <a href="#type-plan_info">plan_info</a> = {
    <a href="#fld-plan_info.length">length</a> : int,
    <a href="#fld-plan_info.factors">factors</a> : int list,
    <a href="#fld-plan_info.algorithm">algorithm</a> : algorithm,
    <a href="#fld-plan_info.estimatedbytes">estimatedBytes</a> : int
  }
  type <a href="#type-c128_plan">c128_plan</a>
  type <a href="#type-rfft_plan">rfft_plan</a>
  type <a href="#type-c128_scratch">c128_scratch</a>
  val <a href="#val-factorize">factorize</a> : int -&gt; int list
  val <a href="#val-nextfastlen">nextFastLen</a> : int -&gt; int
  val <a href="#val-nextfastlen7">nextFastLen7</a> : int -&gt; int
  val <a href="#val-prevfastlen">prevFastLen</a> : int -&gt; int
  val <a href="#val-planc128">planC128</a> : int -&gt; c128_plan
  val <a href="#val-planc128withlimits">planC128WithLimits</a> : FftError.limits -&gt; int -&gt; c128_plan
  val <a href="#val-planrfft">planRfft</a> : int -&gt; rfft_plan
  val <a href="#val-planrfftwithlimits">planRfftWithLimits</a> : FftError.limits -&gt; int -&gt; rfft_plan
  val <a href="#val-c128info">c128Info</a> : c128_plan -&gt; plan_info
  val <a href="#val-rfftinfo">rfftInfo</a> : rfft_plan -&gt; plan_info
  val <a href="#val-allocscratch">allocScratch</a> : c128_plan -&gt; c128_scratch
  val <a href="#val-allocrfftscratch">allocRfftScratch</a> : rfft_plan -&gt; c128_scratch
  val <a href="#val-execc128inplace">execC128InPlace</a> : c128_plan * c128_scratch -&gt; {<a href="#fld-execc128inplace.forward">forward</a> : bool, <a href="#fld-execc128inplace.norm">norm</a> : norm} -&gt; RealArray.array -&gt; unit
  val <a href="#val-execc128splitinplace">execC128SplitInPlace</a> : c128_plan * c128_scratch -&gt; {<a href="#fld-execc128splitinplace.forward">forward</a> : bool, <a href="#fld-execc128splitinplace.norm">norm</a> : norm} -&gt; RealArray.array * RealArray.array -&gt; unit
  val <a href="#val-execrfftinto">execRfftInto</a> : rfft_plan * c128_scratch -&gt; {<a href="#fld-execrfftinto.norm">norm</a> : norm} -&gt; {src : RealVector.vector, dst : RealArray.array} -&gt; unit
  val <a href="#val-execirfftinto">execIrfftInto</a> : rfft_plan * c128_scratch -&gt; {<a href="#fld-execirfftinto.norm">norm</a> : norm} -&gt; {src : RealVector.vector, dst : RealArray.array} -&gt; unit
  val <a href="#val-execmutc128">execMutC128</a> : c128_plan -&gt; {<a href="#fld-execmutc128.forward">forward</a> : bool, <a href="#fld-execmutc128.norm">norm</a> : norm} -&gt; TensorDtype.complex128 Tensor.Mut.t -&gt; unit
end
</pre>

### <a name="type-norm"></a>`norm`

```sml
datatype norm =
    Backward
  | Ortho
  | Forward
  | Unnormalized
```

Normalization convention shared by complex and real transforms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-backward"></a>`Backward` |  | Forward unscaled; inverse scaled by `1 / n` (NumPy/SciPy default). |
| <a name="con-ortho"></a>`Ortho` |  | Both forward and inverse scaled by `1 / sqrt(n)` (unitary Parseval). |
| <a name="con-forward"></a>`Forward` |  | Forward scaled by `1 / n`; inverse unscaled. |
| <a name="con-unnormalized"></a>`Unnormalized` |  | Both forward and inverse unscaled (FFTW raw DFT; round-trip scales by `n`). |

### <a name="type-algorithm"></a>`algorithm`

```sml
datatype algorithm =
    SplitRadix
  | MixedRadix
  | Rader
  | Bluestein
```

Primary algorithmic strategy selected for a planned transform length.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-splitradix"></a>`SplitRadix` |  | Recursive decimation-in-frequency split-radix for powers of two `>= 64`. |
| <a name="con-mixedradix"></a>`MixedRadix` |  | Auto-sorting Stockham mixed-radix with unrolled `{2, 3, 4, 5, 7, 8}` codelets. |
| <a name="con-rader"></a>`Rader` |  | Rader cyclic convolution for medium prime factors (`11 <= p <= 2048` or smooth `p - 1`). |
| <a name="con-bluestein"></a>`Bluestein` |  | Bluestein chirp-z transform via smooth convolution for large prime lengths. |

### <a name="type-plan_info"></a>`plan_info`

```sml
type plan_info = {
  length : int,
  factors : int list,
  algorithm : algorithm,
  estimatedBytes : int
}
```

Diagnostic summary describing a compiled [`c128_plan`](#type-c128_plan) or [`rfft_plan`](#type-rfft_plan).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plan_info.length"></a>`length` | `int` |  |
| <a name="fld-plan_info.factors"></a>`factors` | `int list` |  |
| <a name="fld-plan_info.algorithm"></a>`algorithm` | `algorithm` |  |
| <a name="fld-plan_info.estimatedbytes"></a>`estimatedBytes` | `int` |  |

### <a name="type-c128_plan"></a>`c128_plan`

```sml
type c128_plan
```

Opaque immutable plan for arbitrary-length 1-D `C128` transforms.

### <a name="type-rfft_plan"></a>`rfft_plan`

```sml
type rfft_plan
```

Opaque immutable plan for arbitrary-length 1-D `F64 <-> C128` real-to-complex transforms.

### <a name="type-c128_scratch"></a>`c128_scratch`

```sml
type c128_scratch
```

Opaque reusable scratch workspace allocated once per plan for zero-allocation execution.

### <a name="val-factorize"></a>`factorize`

```sml
val factorize : int -> int list
```

`factorize n` decomposes positive integer `n` into execution radices prioritizing `{8, 4, 2, 5, 3, 7}`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength)) if `n <= 0`.

**Example** `factorize 12 = [4, 3]`

### <a name="val-nextfastlen"></a>`nextFastLen`

```sml
val nextFastLen : int -> int
```

`nextFastLen n` returns the smallest 5-smooth integer `>= n` (for `n >= 1`).

**Equivalents** `scipy.fft.next_fast_len`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength)) if `n < 0`.

**Example** `nextFastLen 7 = 8`

### <a name="val-nextfastlen7"></a>`nextFastLen7`

```sml
val nextFastLen7 : int -> int
```

`nextFastLen7 n` returns the smallest 7-smooth integer `>= n`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength)) if `n < 0`.

**Example** `nextFastLen7 7 = 7`

### <a name="val-prevfastlen"></a>`prevFastLen`

```sml
val prevFastLen : int -> int
```

`prevFastLen n` returns the largest 5-smooth integer `<= n`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength)) if `n <= 0`.

**Example** `prevFastLen 7 = 6`

### <a name="val-planc128"></a>`planC128`

```sml
val planC128 : int -> c128_plan
```

`planC128 n` builds a reusable 1-D complex FFT plan of length `n` under [`FftError.defaultLimits`](../sig/FFT_ERROR.md#val-defaultlimits).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-planc128withlimits"></a>`planC128WithLimits`

```sml
val planC128WithLimits : FftError.limits -> int -> c128_plan
```

`planC128WithLimits limits n` builds a 1-D complex FFT plan of length `n` enforcing `limits` pre-allocation.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-planrfft"></a>`planRfft`

```sml
val planRfft : int -> rfft_plan
```

`planRfft n` builds a reusable 1-D real-to-complex FFT plan of length `n` under [`FftError.defaultLimits`](../sig/FFT_ERROR.md#val-defaultlimits).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-planrfftwithlimits"></a>`planRfftWithLimits`

```sml
val planRfftWithLimits : FftError.limits -> int -> rfft_plan
```

`planRfftWithLimits limits n` builds a 1-D real-to-complex FFT plan of length `n` enforcing `limits` pre-allocation.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-c128info"></a>`c128Info`

```sml
val c128Info : c128_plan -> plan_info
```

`c128Info plan` returns the diagnostic length, factors, algorithm, and memory footprint of `plan`.

### <a name="val-rfftinfo"></a>`rfftInfo`

```sml
val rfftInfo : rfft_plan -> plan_info
```

`rfftInfo plan` returns the diagnostic length, factors, algorithm, and memory footprint of `plan`.

### <a name="val-allocscratch"></a>`allocScratch`

```sml
val allocScratch : c128_plan -> c128_scratch
```

`allocScratch plan` allocates a reusable scratch workspace compatible with `plan`.

### <a name="val-allocrfftscratch"></a>`allocRfftScratch`

```sml
val allocRfftScratch : rfft_plan -> c128_scratch
```

`allocRfftScratch plan` allocates a reusable scratch workspace compatible with `plan`.

### <a name="val-execc128inplace"></a>`execC128InPlace`

```sml
val execC128InPlace : c128_plan * c128_scratch -> {forward : bool, norm : norm} -> RealArray.array -> unit
```

`execC128InPlace (plan, scratch) {forward, norm} arr` transforms interleaved `arr[0 .. 2*n-1]` in place without heap allocation.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)) if `arr` or `scratch` is smaller than required.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-execc128inplace.forward"></a>`forward` | `bool` |  |
| <a name="fld-execc128inplace.norm"></a>`norm` | `norm` |  |

### <a name="val-execc128splitinplace"></a>`execC128SplitInPlace`

```sml
val execC128SplitInPlace : c128_plan * c128_scratch -> {forward : bool, norm : norm} -> RealArray.array * RealArray.array -> unit
```

`execC128SplitInPlace (plan, scratch) {forward, norm} (re, im)` transforms `re[0 .. n-1]` and `im[0 .. n-1]` in place, leaving indices `>= n` untouched.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)) if either array has length `< n` or `scratch` is undersized.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-execc128splitinplace.forward"></a>`forward` | `bool` |  |
| <a name="fld-execc128splitinplace.norm"></a>`norm` | `norm` |  |

### <a name="val-execrfftinto"></a>`execRfftInto`

```sml
val execRfftInto : rfft_plan * c128_scratch -> {norm : norm} -> {src : RealVector.vector, dst : RealArray.array} -> unit
```

`execRfftInto (plan, scratch) {norm} {src, dst}` computes the real-to-complex FFT of `src[0 .. n-1]` into interleaved `dst[0 .. 2*(n div 2 + 1)-1]`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)) on mismatched vector/array or scratch lengths.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-execrfftinto.norm"></a>`norm` | `norm` |  |

### <a name="val-execirfftinto"></a>`execIrfftInto`

```sml
val execIrfftInto : rfft_plan * c128_scratch -> {norm : norm} -> {src : RealVector.vector, dst : RealArray.array} -> unit
```

`execIrfftInto (plan, scratch) {norm} {src, dst}` computes the complex-to-real inverse FFT of `src` into `dst[0 .. n-1]`, ignoring imaginary DC/Nyquist parts.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)) on mismatched vector/array or scratch lengths.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-execirfftinto.norm"></a>`norm` | `norm` |  |

### <a name="val-execmutc128"></a>`execMutC128`

```sml
val execMutC128 : c128_plan -> {forward : bool, norm : norm} -> TensorDtype.complex128 Tensor.Mut.t -> unit
```

`execMutC128 plan {forward, norm} m` executes the 1-D C128 transform in place along the last axis of mutable tensor `m`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape) or [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)) if `m` is 0-D or its last axis differs from `plan` length.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-execmutc128.forward"></a>`forward` | `bool` |  |
| <a name="fld-execmutc128.norm"></a>`norm` | `norm` |  |

---

<sub>Generated by runedoc from lib/fft/fft\_plan\_sig.sml; do not edit.</sub>
