# signature NAG_C06

[NAG Compatibility: Sparse Linear Algebra, FFT &amp; Wavelets](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_C06**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/sparsefft/nag\_c06\_sig.sml](../../../../../lib/compat/nag/sparsefft/nag_c06_sig.sml) |

## Synopsis

```sml
signature NAG_C06
structure NagC06 :> NAG_C06
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagC06`](../str/NagC06.md) | NAG Mark 31.1 Chapter C06 compatibility facade. | [lib/compat/nag/sparsefft/nag\_c06.sml](../../../../../lib/compat/nag/sparsefft/nag_c06.sml) |

NAG Mark 31.1 Chapter `C06` FFT, DCT/DST, circular convolution/correlation,
and Fast Gauss Transform ([`c06sa`](#val-c06sa)) compatibility facade.

**Equivalents** NAG Mark 31.1 `C06` ([`c06pa`](#val-c06pa), [`c06pb`](#val-c06pb), [`c06pc`](#val-c06pc), [`c06pe`](#val-c06pe),
[`c06pf`](#val-c06pf), [`c06pq`](#val-c06pq), [`c06pu`](#val-c06pu), [`c06pv`](#val-c06pv), [`c06fk`](#val-c06fk), [`c06fl`](#val-c06fl), [`c06ha`](#val-c06ha), [`c06hb`](#val-c06hb),
[`c06hc`](#val-c06hc), [`c06hd`](#val-c06hd), [`c06sa`](#val-c06sa), [`c06sb`](#val-c06sb)); [`Fft`](../../../fft/str/Fft.md), [`Dct`](../../../fft/str/Dct.md), [`FftConv`](../../../fft/str/FftConv.md), [`Fgt`](../../../fft/str/Fgt.md).

## Contents

[1-D, 2-D, and N-D Real &amp; Complex FFTs](#1-d-2-d-and-n-d-real--complex-ffts) &middot;
[Circular Convolution, Correlation &amp; Trigonometric Transforms](#circular-convolution-correlation--trigonometric-transforms) &middot;
[Fast Gauss Transform (\`c06sa\`)](#fast-gauss-transform-c06sa)

## Interface

<pre>
signature NAG_C06 =
sig
  type <a href="#type-opts1d">opts1d</a> = Fft.opts1d
  type <a href="#type-optsnd">optsNd</a> = Fft.optsNd
  type <a href="#type-dct_opts1d">dct_opts1d</a> = Dct.opts1d
  type <a href="#type-fgt_options">fgt_options</a> = Fgt.options
  val <a href="#val-c06pa">c06pa</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-nag_fft_real_1d">nag_fft_real_1d</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-c06pb">c06pb</a> : int option -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-nag_ifft_hermitian_1d">nag_ifft_hermitian_1d</a> : int option -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-c06pc">c06pc</a> : {<a href="#fld-c06pc.forward">forward</a> : bool} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-nag_fft_complex_1d">nag_fft_complex_1d</a> : {<a href="#fld-nag_fft_complex_1d.forward">forward</a> : bool} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-c06pe">c06pe</a> : opts1d -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-nag_fft_real_multi_1d">nag_fft_real_multi_1d</a> : opts1d -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-c06pf">c06pf</a> : {<a href="#fld-c06pf.forward">forward</a> : bool, <a href="#fld-c06pf.opts">opts</a> : opts1d} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-nag_fft_complex_multi_1d">nag_fft_complex_multi_1d</a> : {<a href="#fld-nag_fft_complex_multi_1d.forward">forward</a> : bool, <a href="#fld-nag_fft_complex_multi_1d.opts">opts</a> : opts1d} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-c06pq">c06pq</a> : {<a href="#fld-c06pq.forward">forward</a> : bool} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-nag_fft_complex_2d">nag_fft_complex_2d</a> : {<a href="#fld-nag_fft_complex_2d.forward">forward</a> : bool} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-c06pu">c06pu</a> : {<a href="#fld-c06pu.forward">forward</a> : bool, <a href="#fld-c06pu.opts">opts</a> : optsNd} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-nag_fft_complex_nd">nag_fft_complex_nd</a> : {<a href="#fld-nag_fft_complex_nd.forward">forward</a> : bool, <a href="#fld-nag_fft_complex_nd.opts">opts</a> : optsNd} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-c06pv">c06pv</a> : optsNd -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-nag_fft_real_nd">nag_fft_real_nd</a> : optsNd -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-c06pw">c06pw</a> : optsNd -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-nag_ifft_real_nd">nag_ifft_real_nd</a> : optsNd -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-c06fk">c06fk</a> : Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_circular_convolution">nag_circular_convolution</a> : Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-c06fl">c06fl</a> : Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_circular_correlation">nag_circular_correlation</a> : Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-c06ha">c06ha</a> : dct_opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_dst_1d">nag_dst_1d</a> : dct_opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-c06hb">c06hb</a> : dct_opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_dct_1d">nag_dct_1d</a> : dct_opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-c06hc">c06hc</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_qwave_dst">nag_qwave_dst</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-c06hd">c06hd</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_qwave_dct">nag_qwave_dct</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-c06sa">c06sa</a> : fgt_options -&gt; {<a href="#fld-c06sa.sources">sources</a> : Tensor.f64, <a href="#fld-c06sa.weights">weights</a> : Tensor.f64, <a href="#fld-c06sa.targets">targets</a> : Tensor.f64} -&gt; Tensor.f64
  val <a href="#val-nag_fast_gauss_transform">nag_fast_gauss_transform</a> : fgt_options -&gt; {<a href="#fld-nag_fast_gauss_transform.sources">sources</a> : Tensor.f64, <a href="#fld-nag_fast_gauss_transform.weights">weights</a> : Tensor.f64, <a href="#fld-nag_fast_gauss_transform.targets">targets</a> : Tensor.f64} -&gt; Tensor.f64
  val <a href="#val-c06sb">c06sb</a> : {<a href="#fld-c06sb.h">h</a> : real, <a href="#fld-c06sb.limits">limits</a> : FftError.limits} -&gt; {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -&gt; Tensor.f64
  val <a href="#val-nag_fast_gauss_transform_direct">nag_fast_gauss_transform_direct</a> : {<a href="#fld-nag_fast_gauss_transform_direct.h">h</a> : real, <a href="#fld-nag_fast_gauss_transform_direct.limits">limits</a> : FftError.limits} -&gt; {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -&gt; Tensor.f64
end
</pre>

### <a name="type-opts1d"></a>`opts1d`

```sml
type opts1d = Fft.opts1d
```

1-D FFT options ([`Fft.opts1d`](../../../fft/sig/FFT.md#type-opts1d)).

### <a name="type-optsnd"></a>`optsNd`

```sml
type optsNd = Fft.optsNd
```

N-D FFT options ([`Fft.optsNd`](../../../fft/sig/FFT.md#type-optsnd)).

### <a name="type-dct_opts1d"></a>`dct_opts1d`

```sml
type dct_opts1d = Dct.opts1d
```

DCT/DST 1-D options ([`Dct.opts1d`](../../../fft/sig/DCT.md#type-opts1d)).

### <a name="type-fgt_options"></a>`fgt_options`

```sml
type fgt_options = Fgt.options
```

Fast Gauss Transform options ([`Fgt.options`](../../../fft/sig/FGT.md#type-options)).

## 1-D, 2-D, and N-D Real &amp; Complex FFTs

### <a name="val-c06pa"></a>`c06pa`

```sml
val c06pa : Tensor.f64 -> Tensor.c128
```

`c06pa x` computes the 1-D forward real-to-complex FFT of `x`.

**Equivalents** NAG [`c06pa`](#val-c06pa) ([`nag_fft_real_1d`](#val-nag_fft_real_1d)); [`Fft.rfft`](../../../fft/sig/FFT.md#val-rfft).

### <a name="val-nag_fft_real_1d"></a>`nag_fft_real_1d`

```sml
val nag_fft_real_1d : Tensor.f64 -> Tensor.c128
```

`nag_fft_real_1d x` computes 1-D forward real FFT ([`c06pa`](#val-c06pa)).

### <a name="val-c06pb"></a>`c06pb`

```sml
val c06pb : int option -> Tensor.c128 -> Tensor.f64
```

`c06pb nOpt z` computes the 1-D inverse Hermitian complex-to-real FFT of `z`.

**Equivalents** NAG [`c06pb`](#val-c06pb) ([`nag_ifft_hermitian_1d`](#val-nag_ifft_hermitian_1d)); [`Fft.irfft`](../../../fft/sig/FFT.md#val-irfft).

### <a name="val-nag_ifft_hermitian_1d"></a>`nag_ifft_hermitian_1d`

```sml
val nag_ifft_hermitian_1d : int option -> Tensor.c128 -> Tensor.f64
```

`nag_ifft_hermitian_1d nOpt z` computes 1-D inverse Hermitian FFT ([`c06pb`](#val-c06pb)).

### <a name="val-c06pc"></a>`c06pc`

```sml
val c06pc : {forward : bool} -> Tensor.c128 -> Tensor.c128
```

`c06pc {forward} z` computes the 1-D complex FFT (forward when `forward = true`, else inverse).

**Equivalents** NAG [`c06pc`](#val-c06pc) ([`nag_fft_complex_1d`](#val-nag_fft_complex_1d)); [`Fft.fft`](../../../fft/sig/FFT.md#val-fft) / [`Fft.ifft`](../../../fft/sig/FFT.md#val-ifft).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c06pc.forward"></a>`forward` | `bool` |  |

### <a name="val-nag_fft_complex_1d"></a>`nag_fft_complex_1d`

```sml
val nag_fft_complex_1d : {forward : bool} -> Tensor.c128 -> Tensor.c128
```

`nag_fft_complex_1d {forward} z` computes 1-D complex FFT ([`c06pc`](#val-c06pc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_fft_complex_1d.forward"></a>`forward` | `bool` |  |

### <a name="val-c06pe"></a>`c06pe`

```sml
val c06pe : opts1d -> Tensor.f64 -> Tensor.c128
```

`c06pe opts x` computes batched 1-D real-to-complex FFTs with options `opts`.

**Equivalents** NAG [`c06pe`](#val-c06pe) ([`nag_fft_real_multi_1d`](#val-nag_fft_real_multi_1d)); [`Fft.rfftOpts`](../../../fft/sig/FFT.md#val-rfftopts).

### <a name="val-nag_fft_real_multi_1d"></a>`nag_fft_real_multi_1d`

```sml
val nag_fft_real_multi_1d : opts1d -> Tensor.f64 -> Tensor.c128
```

`nag_fft_real_multi_1d opts x` computes batched 1-D real FFTs ([`c06pe`](#val-c06pe)).

### <a name="val-c06pf"></a>`c06pf`

```sml
val c06pf : {forward : bool, opts : opts1d} -> Tensor.c128 -> Tensor.c128
```

`c06pf {forward, opts} z` computes batched 1-D complex FFTs with options `opts`.

**Equivalents** NAG [`c06pf`](#val-c06pf) ([`nag_fft_complex_multi_1d`](#val-nag_fft_complex_multi_1d)); [`Fft.fftOpts`](../../../fft/sig/FFT.md#val-fftopts) / [`Fft.ifftOpts`](../../../fft/sig/FFT.md#val-ifftopts).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c06pf.forward"></a>`forward` | `bool` |  |
| <a name="fld-c06pf.opts"></a>`opts` | `opts1d` |  |

### <a name="val-nag_fft_complex_multi_1d"></a>`nag_fft_complex_multi_1d`

```sml
val nag_fft_complex_multi_1d : {forward : bool, opts : opts1d} -> Tensor.c128 -> Tensor.c128
```

`nag_fft_complex_multi_1d {forward, opts} z` computes batched 1-D complex FFTs ([`c06pf`](#val-c06pf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_fft_complex_multi_1d.forward"></a>`forward` | `bool` |  |
| <a name="fld-nag_fft_complex_multi_1d.opts"></a>`opts` | `opts1d` |  |

### <a name="val-c06pq"></a>`c06pq`

```sml
val c06pq : {forward : bool} -> Tensor.c128 -> Tensor.c128
```

`c06pq {forward} z` computes the 2-D complex FFT over the last two axes of `z`.

**Equivalents** NAG [`c06pq`](#val-c06pq) ([`nag_fft_complex_2d`](#val-nag_fft_complex_2d)); [`Fft.fft2`](../../../fft/sig/FFT.md#val-fft2) / [`Fft.ifft2`](../../../fft/sig/FFT.md#val-ifft2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c06pq.forward"></a>`forward` | `bool` |  |

### <a name="val-nag_fft_complex_2d"></a>`nag_fft_complex_2d`

```sml
val nag_fft_complex_2d : {forward : bool} -> Tensor.c128 -> Tensor.c128
```

`nag_fft_complex_2d {forward} z` computes 2-D complex FFT ([`c06pq`](#val-c06pq)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_fft_complex_2d.forward"></a>`forward` | `bool` |  |

### <a name="val-c06pu"></a>`c06pu`

```sml
val c06pu : {forward : bool, opts : optsNd} -> Tensor.c128 -> Tensor.c128
```

`c06pu {forward, opts} z` computes the N-D complex FFT of `z`.

**Equivalents** NAG [`c06pu`](#val-c06pu) ([`nag_fft_complex_nd`](#val-nag_fft_complex_nd)); [`Fft.fftn`](../../../fft/sig/FFT.md#val-fftn) / [`Fft.ifftn`](../../../fft/sig/FFT.md#val-ifftn).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c06pu.forward"></a>`forward` | `bool` |  |
| <a name="fld-c06pu.opts"></a>`opts` | `optsNd` |  |

### <a name="val-nag_fft_complex_nd"></a>`nag_fft_complex_nd`

```sml
val nag_fft_complex_nd : {forward : bool, opts : optsNd} -> Tensor.c128 -> Tensor.c128
```

`nag_fft_complex_nd {forward, opts} z` computes N-D complex FFT ([`c06pu`](#val-c06pu)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_fft_complex_nd.forward"></a>`forward` | `bool` |  |
| <a name="fld-nag_fft_complex_nd.opts"></a>`opts` | `optsNd` |  |

### <a name="val-c06pv"></a>`c06pv`

```sml
val c06pv : optsNd -> Tensor.f64 -> Tensor.c128
```

`c06pv opts x` computes the N-D real-to-complex forward FFT of `x`.

**Equivalents** NAG [`c06pv`](#val-c06pv) ([`nag_fft_real_nd`](#val-nag_fft_real_nd)); [`Fft.rfftn`](../../../fft/sig/FFT.md#val-rfftn).

### <a name="val-nag_fft_real_nd"></a>`nag_fft_real_nd`

```sml
val nag_fft_real_nd : optsNd -> Tensor.f64 -> Tensor.c128
```

`nag_fft_real_nd opts x` computes N-D real-to-complex FFT ([`c06pv`](#val-c06pv)).

### <a name="val-c06pw"></a>`c06pw`

```sml
val c06pw : optsNd -> Tensor.c128 -> Tensor.f64
```

`c06pw opts z` computes the N-D complex-to-real inverse FFT of `z`.

**Equivalents** NAG [`c06pw`](#val-c06pw) ([`nag_ifft_real_nd`](#val-nag_ifft_real_nd)); [`Fft.irfftn`](../../../fft/sig/FFT.md#val-irfftn).

### <a name="val-nag_ifft_real_nd"></a>`nag_ifft_real_nd`

```sml
val nag_ifft_real_nd : optsNd -> Tensor.c128 -> Tensor.f64
```

`nag_ifft_real_nd opts z` computes N-D inverse real FFT ([`c06pw`](#val-c06pw)).

## Circular Convolution, Correlation &amp; Trigonometric Transforms

### <a name="val-c06fk"></a>`c06fk`

```sml
val c06fk : Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`c06fk (a, b)` computes the circular convolution of equal-length real tensors `a` and `b`.

**Equivalents** NAG [`c06fk`](#val-c06fk) ([`nag_circular_convolution`](#val-nag_circular_convolution)); [`FftConv.convolve`](../../../fft/sig/FFT_CONV.md#val-convolve).

### <a name="val-nag_circular_convolution"></a>`nag_circular_convolution`

```sml
val nag_circular_convolution : Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`nag_circular_convolution (a, b)` computes circular convolution ([`c06fk`](#val-c06fk)).

### <a name="val-c06fl"></a>`c06fl`

```sml
val c06fl : Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`c06fl (a, b)` computes the circular cross-correlation of equal-length real tensors `a` and `b`.

**Equivalents** NAG [`c06fl`](#val-c06fl) ([`nag_circular_correlation`](#val-nag_circular_correlation)); [`FftConv.correlate`](../../../fft/sig/FFT_CONV.md#val-correlate).

### <a name="val-nag_circular_correlation"></a>`nag_circular_correlation`

```sml
val nag_circular_correlation : Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`nag_circular_correlation (a, b)` computes circular correlation ([`c06fl`](#val-c06fl)).

### <a name="val-c06ha"></a>`c06ha`

```sml
val c06ha : dct_opts1d -> Tensor.f64 -> Tensor.f64
```

`c06ha opts x` computes the 1-D Discrete Sine Transform of `x` with options `opts`.

**Equivalents** NAG [`c06ha`](#val-c06ha) ([`nag_dst_1d`](#val-nag_dst_1d)); [`Dct.dstOpts`](../../../fft/sig/DCT.md#val-dstopts).

### <a name="val-nag_dst_1d"></a>`nag_dst_1d`

```sml
val nag_dst_1d : dct_opts1d -> Tensor.f64 -> Tensor.f64
```

`nag_dst_1d opts x` computes 1-D DST ([`c06ha`](#val-c06ha)).

### <a name="val-c06hb"></a>`c06hb`

```sml
val c06hb : dct_opts1d -> Tensor.f64 -> Tensor.f64
```

`c06hb opts x` computes the 1-D Discrete Cosine Transform of `x` with options `opts`.

**Equivalents** NAG [`c06hb`](#val-c06hb) ([`nag_dct_1d`](#val-nag_dct_1d)); [`Dct.dctOpts`](../../../fft/sig/DCT.md#val-dctopts).

### <a name="val-nag_dct_1d"></a>`nag_dct_1d`

```sml
val nag_dct_1d : dct_opts1d -> Tensor.f64 -> Tensor.f64
```

`nag_dct_1d opts x` computes 1-D DCT ([`c06hb`](#val-c06hb)).

### <a name="val-c06hc"></a>`c06hc`

```sml
val c06hc : Tensor.f64 -> Tensor.f64
```

`c06hc x` computes the quarter-wave Type-IV Discrete Sine Transform of `x`.

**Equivalents** NAG [`c06hc`](#val-c06hc) ([`nag_qwave_dst`](#val-nag_qwave_dst)); [`Dct.dstOpts`](../../../fft/sig/DCT.md#val-dstopts) ([`Dct.Type4`](../../../fft/sig/DCT.md#con-type4)).

### <a name="val-nag_qwave_dst"></a>`nag_qwave_dst`

```sml
val nag_qwave_dst : Tensor.f64 -> Tensor.f64
```

`nag_qwave_dst x` computes quarter-wave Type-IV DST ([`c06hc`](#val-c06hc)).

### <a name="val-c06hd"></a>`c06hd`

```sml
val c06hd : Tensor.f64 -> Tensor.f64
```

`c06hd x` computes the quarter-wave Type-IV Discrete Cosine Transform of `x`.

**Equivalents** NAG [`c06hd`](#val-c06hd) ([`nag_qwave_dct`](#val-nag_qwave_dct)); [`Dct.dctOpts`](../../../fft/sig/DCT.md#val-dctopts) ([`Dct.Type4`](../../../fft/sig/DCT.md#con-type4)).

### <a name="val-nag_qwave_dct"></a>`nag_qwave_dct`

```sml
val nag_qwave_dct : Tensor.f64 -> Tensor.f64
```

`nag_qwave_dct x` computes quarter-wave Type-IV DCT ([`c06hd`](#val-c06hd)).

## Fast Gauss Transform (\`c06sa\`)

### <a name="val-c06sa"></a>`c06sa`

```sml
val c06sa : fgt_options -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64
```

`c06sa opts args` evaluates the Fast Gauss Transform `sum_i q_i exp(-||y_j - x_i||^2 / h^2)`.

**Equivalents** NAG [`c06sa`](#val-c06sa) ([`nag_fast_gauss_transform`](#val-nag_fast_gauss_transform)); [`Fgt.evaluate`](../../../fft/sig/FGT.md#val-evaluate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c06sa.sources"></a>`sources` | `Tensor.f64` |  |
| <a name="fld-c06sa.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-c06sa.targets"></a>`targets` | `Tensor.f64` |  |

### <a name="val-nag_fast_gauss_transform"></a>`nag_fast_gauss_transform`

```sml
val nag_fast_gauss_transform : fgt_options -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64
```

`nag_fast_gauss_transform opts args` evaluates the Fast Gauss Transform ([`c06sa`](#val-c06sa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_fast_gauss_transform.sources"></a>`sources` | `Tensor.f64` |  |
| <a name="fld-nag_fast_gauss_transform.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-nag_fast_gauss_transform.targets"></a>`targets` | `Tensor.f64` |  |

### <a name="val-c06sb"></a>`c06sb`

```sml
val c06sb : {h : real, limits : FftError.limits} -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64
```

`c06sb opts args` evaluates the exact [`DotAcc`](../../../math/float/str/DotAcc.md)\-compensated direct Gauss transform.

**Equivalents** [`Fgt.evaluateDirect`](../../../fft/sig/FGT.md#val-evaluatedirect).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c06sb.h"></a>`h` | `real` |  |
| <a name="fld-c06sb.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_fast_gauss_transform_direct"></a>`nag_fast_gauss_transform_direct`

```sml
val nag_fast_gauss_transform_direct : {h : real, limits : FftError.limits} -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64
```

`nag_fast_gauss_transform_direct opts args` evaluates direct Gauss transform ([`c06sb`](#val-c06sb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_fast_gauss_transform_direct.h"></a>`h` | `real` |  |
| <a name="fld-nag_fast_gauss_transform_direct.limits"></a>`limits` | `FftError.limits` |  |

---

<sub>Generated by runedoc from lib/compat/nag/sparsefft/nag\_c06\_sig.sml; do not edit.</sub>
