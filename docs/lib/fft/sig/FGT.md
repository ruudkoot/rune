# signature FGT

[Fast Fourier Transforms, Harmonic Analysis, NUFFT, and Wavelets](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **FGT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/fft/fgt\_sig.sml](../../../../lib/fft/fgt_sig.sml) |

## Synopsis

```sml
signature FGT
structure Fgt :> FGT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Fgt`](../str/Fgt.md) | Fast Gauss Transform ([`FGT`](FGT.md)) and Improved Fast Gauss Transform (`IFGT`) implementing Greengard-Strain 1-D/2-D/3-D Hermite/Taylor box expansions and Yang-Duraiswami-Gumerov `k`\-center clustering + multivariate Taylor truncation for arbitrary dimension `d >= 1`. | [lib/fft/fgt.sml](../../../../lib/fft/fgt.sml) |

Fast Gauss Transform ([`FGT`](FGT.md)) and Improved Fast Gauss Transform (`IFGT`)
evaluating `G(y_j) = sum_i q_i * exp(-||y_j - x_i||_2^2 / h^2)` in `O(N + M)`
time within a requested error tolerance `eps`.

Combines Greengard-Strain Hermite/Taylor box expansions for 1-D, 2-D, and
3-D point clouds with Yang-Duraiswami-Gumerov `k`\-center clustering and
multivariate Taylor truncation for arbitrary dimension `d >= 1`, plus a
[`DotAcc`](../../math/float/str/DotAcc.md)\-compensated direct `O(N * M)` reference evaluator.

**Equivalents** NAG Mark 31.1 `C06` (`c06sa`), Greengard &amp; Strain (1991),
Yang, Duraiswami &amp; Gumerov (2003, 2005), `figtree`.

## Interface

<pre>
signature FGT =
sig
  datatype <a href="#type-method">method</a> =
      <a href="#con-auto">Auto</a>
    | <a href="#con-direct">Direct</a>
    | <a href="#con-boxhermite">BoxHermite</a>
    | <a href="#con-improvedfgt">ImprovedFgt</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.h">h</a> : real,
    <a href="#fld-options.eps">eps</a> : real,
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.maxclusters">maxClusters</a> : int option,
    <a href="#fld-options.maxorder">maxOrder</a> : int option,
    <a href="#fld-options.limits">limits</a> : FftError.limits
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : {<a href="#fld-defaultoptions.h">h</a> : real, <a href="#fld-defaultoptions.eps">eps</a> : real} -&gt; options
  val <a href="#val-evaluate">evaluate</a> : options -&gt; {<a href="#fld-evaluate.sources">sources</a> : Tensor.f64, <a href="#fld-evaluate.weights">weights</a> : Tensor.f64, <a href="#fld-evaluate.targets">targets</a> : Tensor.f64} -&gt; Tensor.f64
  val <a href="#val-evaluateself">evaluateSelf</a> : options -&gt; {<a href="#fld-evaluateself.points">points</a> : Tensor.f64, <a href="#fld-evaluateself.weights">weights</a> : Tensor.f64} -&gt; Tensor.f64
  val <a href="#val-evaluate1d">evaluate1d</a> : options -&gt; {<a href="#fld-evaluate1d.sources">sources</a> : Tensor.f64, <a href="#fld-evaluate1d.weights">weights</a> : Tensor.f64, <a href="#fld-evaluate1d.targets">targets</a> : Tensor.f64} -&gt; Tensor.f64
  val <a href="#val-evaluatedirect">evaluateDirect</a> : {<a href="#fld-evaluatedirect.h">h</a> : real, <a href="#fld-evaluatedirect.limits">limits</a> : FftError.limits} -&gt; {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -&gt; Tensor.f64
end
</pre>

### <a name="type-method"></a>`method`

```sml
datatype method =
    Auto
  | Direct
  | BoxHermite
  | ImprovedFgt
```

Evaluation algorithm strategy for Fast Gauss Transform queries.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-auto"></a>`Auto` |  | Automatically select [`Direct`](#con-direct) (tiny inputs), [`BoxHermite`](#con-boxhermite) (`d <= 3`), or [`ImprovedFgt`](#con-improvedfgt) (`d >= 4`). |
| <a name="con-direct"></a>`Direct` |  | Exact `O(N * M)` evaluation using `DotAcc.sum2` compensated summation. |
| <a name="con-boxhermite"></a>`BoxHermite` |  | Greengard-Strain Hermite/Taylor box expansion for `d in {1, 2, 3}`. |
| <a name="con-improvedfgt"></a>`ImprovedFgt` |  | Yang-Duraiswami-Gumerov `k`\-center clustering + multivariate Taylor expansion for any `d >= 1`. |

### <a name="type-options"></a>`options`

```sml
type options = {
  h : real,
  eps : real,
  method : method,
  maxClusters : int option,
  maxOrder : int option,
  limits : FftError.limits
}
```

Configuration record controlling bandwidth `h`, accuracy `eps`, method, and resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.h"></a>`h` | `real` | Positive Gaussian bandwidth `h > 0.0` in `exp(-\|\|y - x\|\|^2 / h^2)`. |
| <a name="fld-options.eps"></a>`eps` | `real` | Target error tolerance `eps > 0.0` bounding `\|G_hat - G\| <= eps * \|\|q\|\|_1`. |
| <a name="fld-options.method"></a>`method` | `method` | Algorithm selector ([`Auto`](#con-auto), [`Direct`](#con-direct), [`BoxHermite`](#con-boxhermite), or [`ImprovedFgt`](#con-improvedfgt)). |
| <a name="fld-options.maxclusters"></a>`maxClusters` | `int option` | Optional cap on `k`\-center clusters used by [`ImprovedFgt`](#con-improvedfgt). |
| <a name="fld-options.maxorder"></a>`maxOrder` | `int option` | Optional cap on Hermite / Taylor truncation order `p >= 1`. |
| <a name="fld-options.limits"></a>`limits` | `FftError.limits` | Resource limits guarding allocation size against memory bombs. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : {h : real, eps : real} -> options
```

`defaultOptions {h, eps}` builds default [`Auto`](#con-auto) FGT options with [`FftError.defaultLimits`](../sig/FFT_ERROR.md#val-defaultlimits).

**Example** `Real.== (#h (defaultOptions {h = 0.5, eps = 1.0e~6}), 0.5)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultoptions.h"></a>`h` | `real` |  |
| <a name="fld-defaultoptions.eps"></a>`eps` | `real` |  |

### <a name="val-evaluate"></a>`evaluate`

```sml
val evaluate : options -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64
```

`evaluate opts {sources, weights, targets}` evaluates the Gauss transform of `sources` at `targets`.

Accepts 1-D `[N]` / `[M]` tensors for `d = 1` or 2-D `[N, d]` / `[M, d]`
tensors for arbitrary `d >= 1`, returning a 1-D `[M]` [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64).

**Equivalents** NAG `c06sa` (`nag_fast_gauss_transform`).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch),
[`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluate.sources"></a>`sources` | `Tensor.f64` |  |
| <a name="fld-evaluate.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-evaluate.targets"></a>`targets` | `Tensor.f64` |  |

### <a name="val-evaluateself"></a>`evaluateSelf`

```sml
val evaluateSelf : options -> {points : Tensor.f64, weights : Tensor.f64} -> Tensor.f64
```

`evaluateSelf opts {points, weights}` evaluates the Gauss transform at the source locations themselves.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch),
[`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluateself.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-evaluateself.weights"></a>`weights` | `Tensor.f64` |  |

### <a name="val-evaluate1d"></a>`evaluate1d`

```sml
val evaluate1d : options -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64
```

`evaluate1d opts {sources, weights, targets}` evaluates the 1-D Fast Gauss Transform over 1-D `[N]` and `[M]` tensors.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch),
[`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluate1d.sources"></a>`sources` | `Tensor.f64` |  |
| <a name="fld-evaluate1d.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-evaluate1d.targets"></a>`targets` | `Tensor.f64` |  |

### <a name="val-evaluatedirect"></a>`evaluateDirect`

```sml
val evaluateDirect : {h : real, limits : FftError.limits} -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64
```

`evaluateDirect {h, limits} {sources, weights, targets}` evaluates the exact `O(N * M)` Gauss transform via [`DotAcc.sum2`](../../math/float/sig/DOT_ACC.md#val-sum2).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch),
[`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluatedirect.h"></a>`h` | `real` |  |
| <a name="fld-evaluatedirect.limits"></a>`limits` | `FftError.limits` |  |

---

<sub>Generated by runedoc from lib/fft/fgt\_sig.sml; do not edit.</sub>
