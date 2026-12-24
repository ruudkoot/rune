# signature DCT

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **DCT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/fft/dct\_sig.sml](../../../../lib/fft/dct_sig.sml) |

## Synopsis

```sml
signature DCT
structure Dct :> DCT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Dct`](../str/Dct.md) | Discrete Cosine and Sine Transforms (DCT I-IV, DST I-IV) in 1-D, 2-D, and N-D over `F64` and `F32` tensors, plus 50%-overlap TDAC Modified Discrete Cosine Transform ([`mdct`](#val-mdct), [`imdct`](#val-imdct), [`mdctFrames`](#val-mdctframes), [`imdctFrames`](#val-imdctframes)). | [lib/fft/dct.sml](../../../../lib/fft/dct.sml) |

Discrete Cosine and Sine Transforms (DCT I-IV, DST I-IV) in 1-D, 2-D,
and N-D over `F64` and `F32` tensors, plus 50%-overlap TDAC Modified Discrete
Cosine Transform ([`mdct`](#val-mdct), [`imdct`](#val-imdct), [`mdctFrames`](#val-mdctframes), [`imdctFrames`](#val-imdctframes)).

**Equivalents** `scipy.fft.{dct,idct,dst,idst}`, FFTW `fftw_plan_r2r`
(`REDFT00/10/01/11`, `RODFT00/10/01/11`), and Rust `rustdct`.

## Contents

[Discrete Cosine Transforms (\`F64\` and \`F32\`)](#discrete-cosine-transforms-f64-and-f32) &middot;
[Discrete Sine Transforms (\`F64\` and \`F32\`)](#discrete-sine-transforms-f64-and-f32) &middot;
[Modified Discrete Cosine Transform (\`MDCT\` / \`IMDCT\`, 50%-Overlap TDAC)](#modified-discrete-cosine-transform-mdct--imdct-50-overlap-tdac)

## Interface

<pre>
signature DCT =
sig
  datatype <a href="#type-kind">kind</a> =
      <a href="#con-type1">Type1</a>
    | <a href="#con-type2">Type2</a>
    | <a href="#con-type3">Type3</a>
    | <a href="#con-type4">Type4</a>
  datatype <a href="#type-norm">norm</a> = datatype FftPlan.norm
  datatype <a href="#type-mdct_window">mdct_window</a> =
      <a href="#con-mdctsine">MdctSine</a>
    | <a href="#con-mdctkbd">MdctKbd</a> of real
    | <a href="#con-mdctvorbis">MdctVorbis</a>
    | <a href="#con-mdctcustom">MdctCustom</a> of Tensor.f64
  type <a href="#type-opts1d">opts1d</a> = {
    <a href="#fld-opts1d.kind">kind</a> : kind,
    <a href="#fld-opts1d.n">n</a> : int option,
    <a href="#fld-opts1d.axis">axis</a> : int,
    <a href="#fld-opts1d.norm">norm</a> : norm,
    <a href="#fld-opts1d.limits">limits</a> : FftError.limits
  }
  type <a href="#type-optsnd">optsNd</a> = {
    <a href="#fld-optsnd.kind">kind</a> : kind,
    <a href="#fld-optsnd.s">s</a> : int list option,
    <a href="#fld-optsnd.axes">axes</a> : int list option,
    <a href="#fld-optsnd.norm">norm</a> : norm,
    <a href="#fld-optsnd.limits">limits</a> : FftError.limits
  }
  val <a href="#val-defaultopts1d">defaultOpts1d</a> : opts1d
  val <a href="#val-defaultoptsnd">defaultOptsNd</a> : optsNd
  val <a href="#val-dct">dct</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idct">idct</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dctopts">dctOpts</a> : opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idctopts">idctOpts</a> : opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dct2">dct2</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idct2">idct2</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dctn">dctn</a> : optsNd -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idctn">idctn</a> : optsNd -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dctf32">dctF32</a> : Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-idctf32">idctF32</a> : Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-dctoptsf32">dctOptsF32</a> : opts1d -&gt; Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-idctoptsf32">idctOptsF32</a> : opts1d -&gt; Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-dctnf32">dctnF32</a> : optsNd -&gt; Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-idctnf32">idctnF32</a> : optsNd -&gt; Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-dst">dst</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idst">idst</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dstopts">dstOpts</a> : opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idstopts">idstOpts</a> : opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dst2">dst2</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idst2">idst2</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dstn">dstn</a> : optsNd -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idstn">idstn</a> : optsNd -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dstf32">dstF32</a> : Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-idstf32">idstF32</a> : Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-dstoptsf32">dstOptsF32</a> : opts1d -&gt; Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-idstoptsf32">idstOptsF32</a> : opts1d -&gt; Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-dstnf32">dstnF32</a> : optsNd -&gt; Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-idstnf32">idstnF32</a> : optsNd -&gt; Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-mdct">mdct</a> : mdct_window -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-imdct">imdct</a> : mdct_window -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-mdctframes">mdctFrames</a> : mdct_window * int -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-imdctframes">imdctFrames</a> : mdct_window * int -&gt; Tensor.f64 -&gt; Tensor.f64
end
</pre>

### <a name="type-kind"></a>`kind`

```sml
datatype kind =
    Type1
  | Type2
  | Type3
  | Type4
```

Trigonometric transform family type selector (Types I through IV).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-type1"></a>`Type1` |  | Type-I DCT/DST (even/odd symmetry around endpoints; DCT-I requires `n >= 2`). |
| <a name="con-type2"></a>`Type2` |  | Type-II DCT/DST (standard half-sample symmetric/antisymmetric transform). |
| <a name="con-type3"></a>`Type3` |  | Type-III DCT/DST (exact transpose/inverse of Type-II). |
| <a name="con-type4"></a>`Type4` |  | Type-IV DCT/DST (half-sample shifted, self-inverse under `Ortho`). |

### <a name="type-norm"></a>`norm`

```sml
datatype norm = datatype FftPlan.norm
```

Normalization convention shared with [`FftPlan.norm`](../sig/FFT_PLAN.md#type-norm).

### <a name="type-mdct_window"></a>`mdct_window`

```sml
datatype mdct_window =
    MdctSine
  | MdctKbd of real
  | MdctVorbis
  | MdctCustom of Tensor.f64
```

Analysis/synthesis window selector for 50%-overlap TDAC MDCT/IMDCT.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mdctsine"></a>`MdctSine` |  | Sine Princen-Bradley window `sin(pi * (n + 0.5) / (2*M))`. |
| <a name="con-mdctkbd"></a>`MdctKbd` | `real` | Kaiser-Bessel-Derived window with Kaiser shape parameter `beta >= 0`. |
| <a name="con-mdctvorbis"></a>`MdctVorbis` |  | Vorbis window `sin(pi/2 * sin^2(pi * (n + 0.5) / (2*M)))`. |
| <a name="con-mdctcustom"></a>`MdctCustom` | `Tensor.f64` | Caller-supplied 1-D window tensor of length `2 * M`. |

### <a name="type-opts1d"></a>`opts1d`

```sml
type opts1d = {
  kind : kind,
  n : int option,
  axis : int,
  norm : norm,
  limits : FftError.limits
}
```

Options for 1-D DCT/DST transforms specifying [`kind`](#type-kind), optional length `n`, `axis`, [`norm`](#type-norm), and `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opts1d.kind"></a>`kind` | `kind` |  |
| <a name="fld-opts1d.n"></a>`n` | `int option` |  |
| <a name="fld-opts1d.axis"></a>`axis` | `int` |  |
| <a name="fld-opts1d.norm"></a>`norm` | `norm` |  |
| <a name="fld-opts1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-optsnd"></a>`optsNd`

```sml
type optsNd = {
  kind : kind,
  s : int list option,
  axes : int list option,
  norm : norm,
  limits : FftError.limits
}
```

Options for N-D DCT/DST transforms specifying [`kind`](#type-kind), optional lengths `s`, `axes`, [`norm`](#type-norm), and `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-optsnd.kind"></a>`kind` | `kind` |  |
| <a name="fld-optsnd.s"></a>`s` | `int list option` |  |
| <a name="fld-optsnd.axes"></a>`axes` | `int list option` |  |
| <a name="fld-optsnd.norm"></a>`norm` | `norm` |  |
| <a name="fld-optsnd.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-defaultopts1d"></a>`defaultOpts1d`

```sml
val defaultOpts1d : opts1d
```

Default 1-D transform options (`kind = Type2`, `n = NONE`, `axis = ~1`, `norm = Backward`, `limits = FftError.defaultLimits`).

**Example** `#kind defaultOpts1d = Type2`

### <a name="val-defaultoptsnd"></a>`defaultOptsNd`

```sml
val defaultOptsNd : optsNd
```

Default N-D transform options (`kind = Type2`, `s = NONE`, `axes = NONE`, `norm = Backward`, `limits = FftError.defaultLimits`).

**Example** `#norm defaultOptsNd = Backward`

## Discrete Cosine Transforms (\`F64\` and \`F32\`)

### <a name="val-dct"></a>`dct`

```sml
val dct : Tensor.f64 -> Tensor.f64
```

`dct x` computes the 1-D Type-II forward DCT along the last axis of `x` with `Backward` normalization.

**Equivalents** `scipy.fft.dct`, FFTW `FFTW_REDFT10`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (dct (Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 3.0, 4.0]))) = [4]`

### <a name="val-idct"></a>`idct`

```sml
val idct : Tensor.f64 -> Tensor.f64
```

`idct x` computes the 1-D Type-II inverse DCT along the last axis of `x` with `Backward` normalization.

**Equivalents** `scipy.fft.idct`, FFTW `FFTW_REDFT01`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dctopts"></a>`dctOpts`

```sml
val dctOpts : opts1d -> Tensor.f64 -> Tensor.f64
```

`dctOpts opts x` computes the 1-D forward DCT (Types I-IV) of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idctopts"></a>`idctOpts`

```sml
val idctOpts : opts1d -> Tensor.f64 -> Tensor.f64
```

`idctOpts opts x` computes the 1-D inverse DCT (Types I-IV) of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dct2"></a>`dct2`

```sml
val dct2 : Tensor.f64 -> Tensor.f64
```

`dct2 x` computes the 2-D Type-II forward DCT over the last two axes of `x`.

**Equivalents** `scipy.fft.dctn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idct2"></a>`idct2`

```sml
val idct2 : Tensor.f64 -> Tensor.f64
```

`idct2 x` computes the 2-D Type-II inverse DCT over the last two axes of `x`.

**Equivalents** `scipy.fft.idctn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dctn"></a>`dctn`

```sml
val dctn : optsNd -> Tensor.f64 -> Tensor.f64
```

`dctn opts x` computes the N-D forward DCT of `x` over `axes` and target sizes `s` in `opts`.

**Equivalents** `scipy.fft.dctn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idctn"></a>`idctn`

```sml
val idctn : optsNd -> Tensor.f64 -> Tensor.f64
```

`idctn opts x` computes the N-D inverse DCT of `x` over `axes` and target sizes `s` in `opts`.

**Equivalents** `scipy.fft.idctn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dctf32"></a>`dctF32`

```sml
val dctF32 : Tensor.f32 -> Tensor.f32
```

`dctF32 x` computes the 1-D Type-II forward DCT of single-precision tensor `x` along its last axis.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idctf32"></a>`idctF32`

```sml
val idctF32 : Tensor.f32 -> Tensor.f32
```

`idctF32 x` computes the 1-D Type-II inverse DCT of single-precision tensor `x` along its last axis.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dctoptsf32"></a>`dctOptsF32`

```sml
val dctOptsF32 : opts1d -> Tensor.f32 -> Tensor.f32
```

`dctOptsF32 opts x` computes the 1-D forward DCT of single-precision tensor `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idctoptsf32"></a>`idctOptsF32`

```sml
val idctOptsF32 : opts1d -> Tensor.f32 -> Tensor.f32
```

`idctOptsF32 opts x` computes the 1-D inverse DCT of single-precision tensor `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dctnf32"></a>`dctnF32`

```sml
val dctnF32 : optsNd -> Tensor.f32 -> Tensor.f32
```

`dctnF32 opts x` computes the N-D forward DCT of single-precision tensor `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idctnf32"></a>`idctnF32`

```sml
val idctnF32 : optsNd -> Tensor.f32 -> Tensor.f32
```

`idctnF32 opts x` computes the N-D inverse DCT of single-precision tensor `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

## Discrete Sine Transforms (\`F64\` and \`F32\`)

### <a name="val-dst"></a>`dst`

```sml
val dst : Tensor.f64 -> Tensor.f64
```

`dst x` computes the 1-D Type-II forward DST along the last axis of `x` with `Backward` normalization.

**Equivalents** `scipy.fft.dst`, FFTW `FFTW_RODFT10`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (dst (Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 3.0, 4.0]))) = [4]`

### <a name="val-idst"></a>`idst`

```sml
val idst : Tensor.f64 -> Tensor.f64
```

`idst x` computes the 1-D Type-II inverse DST along the last axis of `x` with `Backward` normalization.

**Equivalents** `scipy.fft.idst`, FFTW `FFTW_RODFT01`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dstopts"></a>`dstOpts`

```sml
val dstOpts : opts1d -> Tensor.f64 -> Tensor.f64
```

`dstOpts opts x` computes the 1-D forward DST (Types I-IV) of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idstopts"></a>`idstOpts`

```sml
val idstOpts : opts1d -> Tensor.f64 -> Tensor.f64
```

`idstOpts opts x` computes the 1-D inverse DST (Types I-IV) of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dst2"></a>`dst2`

```sml
val dst2 : Tensor.f64 -> Tensor.f64
```

`dst2 x` computes the 2-D Type-II forward DST over the last two axes of `x`.

**Equivalents** `scipy.fft.dstn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idst2"></a>`idst2`

```sml
val idst2 : Tensor.f64 -> Tensor.f64
```

`idst2 x` computes the 2-D Type-II inverse DST over the last two axes of `x`.

**Equivalents** `scipy.fft.idstn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dstn"></a>`dstn`

```sml
val dstn : optsNd -> Tensor.f64 -> Tensor.f64
```

`dstn opts x` computes the N-D forward DST of `x` over `axes` and target sizes `s` in `opts`.

**Equivalents** `scipy.fft.dstn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idstn"></a>`idstn`

```sml
val idstn : optsNd -> Tensor.f64 -> Tensor.f64
```

`idstn opts x` computes the N-D inverse DST of `x` over `axes` and target sizes `s` in `opts`.

**Equivalents** `scipy.fft.idstn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dstf32"></a>`dstF32`

```sml
val dstF32 : Tensor.f32 -> Tensor.f32
```

`dstF32 x` computes the 1-D Type-II forward DST of single-precision tensor `x` along its last axis.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idstf32"></a>`idstF32`

```sml
val idstF32 : Tensor.f32 -> Tensor.f32
```

`idstF32 x` computes the 1-D Type-II inverse DST of single-precision tensor `x` along its last axis.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dstoptsf32"></a>`dstOptsF32`

```sml
val dstOptsF32 : opts1d -> Tensor.f32 -> Tensor.f32
```

`dstOptsF32 opts x` computes the 1-D forward DST of single-precision tensor `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idstoptsf32"></a>`idstOptsF32`

```sml
val idstOptsF32 : opts1d -> Tensor.f32 -> Tensor.f32
```

`idstOptsF32 opts x` computes the 1-D inverse DST of single-precision tensor `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dstnf32"></a>`dstnF32`

```sml
val dstnF32 : optsNd -> Tensor.f32 -> Tensor.f32
```

`dstnF32 opts x` computes the N-D forward DST of single-precision tensor `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idstnf32"></a>`idstnF32`

```sml
val idstnF32 : optsNd -> Tensor.f32 -> Tensor.f32
```

`idstnF32 opts x` computes the N-D inverse DST of single-precision tensor `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

## Modified Discrete Cosine Transform (\`MDCT\` / \`IMDCT\`, 50%-Overlap TDAC)

### <a name="val-mdct"></a>`mdct`

```sml
val mdct : mdct_window -> Tensor.f64 -> Tensor.f64
```

`mdct win x` applies window `win` and computes the MDCT along the last axis (`2 * M -> M`) via Malvar DCT-IV folding.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)).

### <a name="val-imdct"></a>`imdct`

```sml
val imdct : mdct_window -> Tensor.f64 -> Tensor.f64
```

`imdct win coeffs` computes the IMDCT along the last axis (`M -> 2 * M`) and applies synthesis window `win`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)).

### <a name="val-mdctframes"></a>`mdctFrames`

```sml
val mdctFrames : mdct_window * int -> Tensor.f64 -> Tensor.f64
```

`mdctFrames (win, frameLen) x` pads `x` and computes 50%-overlapping MDCT frames of size `frameLen = 2 * M` (`(..., L) -> (..., numFrames, M)`).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-imdctframes"></a>`imdctFrames`

```sml
val imdctFrames : mdct_window * int -> Tensor.f64 -> Tensor.f64
```

`imdctFrames (win, frameLen) frames` overlap-adds 50%-overlapping IMDCT frames (`(..., numFrames, M) -> (..., (numFrames - 1) * M)`) with exact TDAC.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

---

<sub>Generated by runedoc from lib/fft/dct\_sig.sml; do not edit.</sub>
