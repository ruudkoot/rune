# signature SPECTRAL_WINDOW

[Fast Fourier Transforms, Harmonic Analysis, NUFFT, and Wavelets](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **SPECTRAL_WINDOW**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/fft/spectral\_window\_sig.sml](../../../../lib/fft/spectral_window_sig.sml) |

## Synopsis

```sml
signature SPECTRAL_WINDOW
structure SpectralWindow :> SPECTRAL_WINDOW
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpectralWindow`](../str/SpectralWindow.md) | Window functions (scipy.signal.windows catalog plus Planck-taper, Sine, Kaiser-Bessel-Derived, Vorbis, and Custom), Slepian DPSS tapers via `Lapack.eigh`, window figures of merit, and COLA/NOLA overlap checks. | [lib/fft/spectral\_window.sml](../../../../lib/fft/spectral_window.sml) |

Window functions (scipy.signal.windows catalog plus Planck-taper, Sine,
Kaiser-Bessel-Derived, Vorbis, and Custom), Slepian DPSS tapers via
[`Lapack.eigh`](../../tensor/sig/LAPACK.md#val-eigh), window figures of merit, and COLA/NOLA overlap checks.

**Equivalents** `scipy.signal.windows`, `scipy.signal.check_COLA`,
`scipy.signal.check_NOLA`, `DSP.jl` [`Windows`](../../basis/str/Windows.md), `multitaper::dpss`.

## Interface

<pre>
signature SPECTRAL_WINDOW =
sig
  datatype <a href="#type-symmetry">symmetry</a> =
      <a href="#con-periodic">Periodic</a>
    | <a href="#con-symmetric">Symmetric</a>
  datatype <a href="#type-window_kind">window_kind</a> =
      <a href="#con-boxcar">Boxcar</a>
    | <a href="#con-triangular">Triangular</a>
    | <a href="#con-bartlett">Bartlett</a>
    | <a href="#con-hann">Hann</a>
    | <a href="#con-povey">Povey</a>
    | <a href="#con-hamming">Hamming</a>
    | <a href="#con-blackman">Blackman</a>
    | <a href="#con-blackmanharris">BlackmanHarris</a>
    | <a href="#con-nuttall">Nuttall</a>
    | <a href="#con-flattop">FlatTop</a>
    | <a href="#con-bartletthann">BartlettHann</a>
    | <a href="#con-bohman">Bohman</a>
    | <a href="#con-parzen">Parzen</a>
    | <a href="#con-cosine">Cosine</a>
    | <a href="#con-tukey">Tukey</a> of real
    | <a href="#con-kaiser">Kaiser</a> of real
    | <a href="#con-gaussian">Gaussian</a> of real
    | <a href="#con-generalgaussian">GeneralGaussian</a> of {<a href="#fld-generalgaussian.p">p</a> : real, <a href="#fld-generalgaussian.sigma">sigma</a> : real}
    | <a href="#con-generalhamming">GeneralHamming</a> of real
    | <a href="#con-generalcosine">GeneralCosine</a> of real list
    | <a href="#con-dolphchebyshev">DolphChebyshev</a> of real
    | <a href="#con-lanczos">Lanczos</a>
    | <a href="#con-exponential">Exponential</a> of {<a href="#fld-exponential.center">center</a> : real option, <a href="#fld-exponential.tau">tau</a> : real}
    | <a href="#con-taylor">Taylor</a> of {<a href="#fld-taylor.nbar">nbar</a> : int, <a href="#fld-taylor.sll">sll</a> : real, <a href="#fld-taylor.norm">norm</a> : bool}
    | <a href="#con-planckstaper">PlancksTaper</a> of real
    | <a href="#con-sine">Sine</a>
    | <a href="#con-kbd">Kbd</a> of real
    | <a href="#con-vorbis">Vorbis</a>
    | <a href="#con-custom">Custom</a> of Tensor.f64
  val <a href="#val-window">window</a> : window_kind * int * symmetry -&gt; Tensor.f64
  val <a href="#val-windowwithlimits">windowWithLimits</a> : FftError.limits -&gt; window_kind * int * symmetry -&gt; Tensor.f64
  val <a href="#val-dpss">dpss</a> : {<a href="#fld-dpss.n">n</a> : int, <a href="#fld-dpss.nw">nw</a> : real, <a href="#fld-dpss.kmax">kmax</a> : int, <a href="#fld-dpss.sym">sym</a> : symmetry} -&gt; {tapers : Tensor.f64, ratios : Tensor.f64}
  val <a href="#val-dpsswithlimits">dpssWithLimits</a> : FftError.limits -&gt; {<a href="#fld-dpsswithlimits.n">n</a> : int, <a href="#fld-dpsswithlimits.nw">nw</a> : real, <a href="#fld-dpsswithlimits.kmax">kmax</a> : int, <a href="#fld-dpsswithlimits.sym">sym</a> : symmetry} -&gt; {tapers : Tensor.f64, ratios : Tensor.f64}
  val <a href="#val-coherentgain">coherentGain</a> : Tensor.f64 -&gt; real
  val <a href="#val-enbw">enbw</a> : Tensor.f64 -&gt; real
  val <a href="#val-processinggain">processingGain</a> : Tensor.f64 -&gt; real
  val <a href="#val-scallopingloss">scallopingLoss</a> : Tensor.f64 -&gt; real
  val <a href="#val-checkcola">checkCola</a> : {<a href="#fld-checkcola.window">window</a> : Tensor.f64, <a href="#fld-checkcola.nperseg">nperseg</a> : int, <a href="#fld-checkcola.noverlap">noverlap</a> : int, <a href="#fld-checkcola.tol">tol</a> : real} -&gt; bool
  val <a href="#val-checknola">checkNola</a> : {<a href="#fld-checknola.window">window</a> : Tensor.f64, <a href="#fld-checknola.nperseg">nperseg</a> : int, <a href="#fld-checknola.noverlap">noverlap</a> : int, <a href="#fld-checknola.tol">tol</a> : real} -&gt; bool
end
</pre>

### <a name="type-symmetry"></a>`symmetry`

```sml
datatype symmetry =
    Periodic
  | Symmetric
```

Window symmetry convention controlling DFT-even vs filter-design endpoints.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-periodic"></a>`Periodic` |  | DFT-even periodic window (computes length `n + 1` and drops final sample). |
| <a name="con-symmetric"></a>`Symmetric` |  | Symmetric window including both endpoints (standard for FIR filter design). |

### <a name="type-window_kind"></a>`window_kind`

```sml
datatype window_kind =
    Boxcar
  | Triangular
  | Bartlett
  | Hann
  | Povey
  | Hamming
  | Blackman
  | BlackmanHarris
  | Nuttall
  | FlatTop
  | BartlettHann
  | Bohman
  | Parzen
  | Cosine
  | Tukey of real
  | Kaiser of real
  | Gaussian of real
  | GeneralGaussian of {p : real, sigma : real}
  | GeneralHamming of real
  | GeneralCosine of real list
  | DolphChebyshev of real
  | Lanczos
  | Exponential of {center : real option, tau : real}
  | Taylor of {nbar : int, sll : real, norm : bool}
  | PlancksTaper of real
  | Sine
  | Kbd of real
  | Vorbis
  | Custom of Tensor.f64
```

Catalog of 29 spectral analysis, filter-design, and MDCT window functions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-boxcar"></a>`Boxcar` |  | Rectangular (uniform) window `w[n] = 1`. |
| <a name="con-triangular"></a>`Triangular` |  | Triangular window with non-zero endpoints. |
| <a name="con-bartlett"></a>`Bartlett` |  | Triangular window with zero endpoints. |
| <a name="con-hann"></a>`Hann` |  | Raised cosine Hann window (`0.5 - 0.5 cos(...)`). |
| <a name="con-povey"></a>`Povey` |  | Kaldi Povey window (`(0.5 - 0.5 cos(...))^0.85`). |
| <a name="con-hamming"></a>`Hamming` |  | Raised cosine Hamming window (`0.54 - 0.46 cos(...)`). |
| <a name="con-blackman"></a>`Blackman` |  | 3-term Blackman cosine-sum window. |
| <a name="con-blackmanharris"></a>`BlackmanHarris` |  | Minimum 4-term Blackman-Harris window. |
| <a name="con-nuttall"></a>`Nuttall` |  | Minimum 4-term Nuttall4c Blackman-Harris window. |
| <a name="con-flattop"></a>`FlatTop` |  | 5-term maximally flat-top amplitude-calibration window. |
| <a name="con-bartletthann"></a>`BartlettHann` |  | Modified Bartlett-Hann hybrid window. |
| <a name="con-bohman"></a>`Bohman` |  | Convolution of two half-duration cosine lobes. |
| <a name="con-parzen"></a>`Parzen` |  | Piecewise-cubic B-spline Parzen window. |
| <a name="con-cosine"></a>`Cosine` |  | Half-cycle sine/cosine window `sin(pi * (n + 0.5) / M)`. |
| <a name="con-tukey"></a>`Tukey` | `real` | Tapered cosine window with cosine fraction `alpha` in `[0, 1]`. |
| <a name="con-kaiser"></a>`Kaiser` | `real` | Kaiser-Bessel window with shape parameter `beta`. |
| <a name="con-gaussian"></a>`Gaussian` | `real` | Gaussian window with standard deviation `std > 0`. |
| <a name="con-generalgaussian"></a>`GeneralGaussian` | `{p : real, sigma : real}` | Generalized Gaussian `exp(-0.5 * \|n / sigma\|^(2*p))`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-generalgaussian.p"></a>`p` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-generalgaussian.sigma"></a>`sigma` | `real` |  |
| <a name="con-generalhamming"></a>`GeneralHamming` | `real` | Generalized Hamming `alpha - (1 - alpha) cos(...)`. |
| <a name="con-generalcosine"></a>`GeneralCosine` | `real list` | Weighted sum of cosines `sum a_k cos(k * x)`. |
| <a name="con-dolphchebyshev"></a>`DolphChebyshev` | `real` | Equiripple Dolph-Chebyshev window with `at` dB attenuation. |
| <a name="con-lanczos"></a>`Lanczos` |  | Lanczos `sinc` window `sincPi(2*n/(M-1) - 1)`. |
| <a name="con-exponential"></a>`Exponential` | `{center : real option, tau : real}` | Exponential (Poisson) window `exp(-\|n - center\| / tau)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-exponential.center"></a>`center` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-exponential.tau"></a>`tau` | `real` |  |
| <a name="con-taylor"></a>`Taylor` | `{nbar : int, sll : real, norm : bool}` | Taylor radar taper with `nbar` nearly constant sidelobes at `-sll` dB. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-taylor.nbar"></a>`nbar` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-taylor.sll"></a>`sll` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-taylor.norm"></a>`norm` | `bool` |  |
| <a name="con-planckstaper"></a>`PlancksTaper` | `real` | Smooth C-infinity Planck-taper window with taper fraction `eps` in `[0, 0.5]`. |
| <a name="con-sine"></a>`Sine` |  | Princen-Bradley MDCT sine window `sin(pi * (n + 0.5) / M)`. |
| <a name="con-kbd"></a>`Kbd` | `real` | Princen-Bradley Kaiser-Bessel-Derived window for even lengths ([`Symmetric`](#con-symmetric)). |
| <a name="con-vorbis"></a>`Vorbis` |  | Princen-Bradley Vorbis MDCT window `sin(pi/2 * sin^2(pi*(n+0.5)/M))`. |
| <a name="con-custom"></a>`Custom` | `Tensor.f64` | User-supplied 1-D window tensor validated against length `n`. |

### <a name="val-window"></a>`window`

```sml
val window : window_kind * int * symmetry -> Tensor.f64
```

`window (kind, n, sym)` generates a 1-D [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) window of length `n` using [`FftError.defaultLimits`](../sig/FFT_ERROR.md#val-defaultlimits).

**Equivalents** `scipy.signal.windows.get_window`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (window (Hann, 8, Periodic)) = [8]`

### <a name="val-windowwithlimits"></a>`windowWithLimits`

```sml
val windowWithLimits : FftError.limits -> window_kind * int * symmetry -> Tensor.f64
```

`windowWithLimits limits (kind, n, sym)` generates a 1-D [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) window enforcing resource bounds `limits`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dpss"></a>`dpss`

```sml
val dpss : {n : int, nw : real, kmax : int, sym : symmetry} -> {tapers : Tensor.f64, ratios : Tensor.f64}
```

`dpss {n, nw, kmax, sym}` computes `kmax` Slepian DPSS tapers of shape `[kmax, n]` and concentration ratios `[kmax]`.

**Equivalents** `scipy.signal.windows.dpss`, `multitaper::dpss`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (#tapers (dpss {n = 16, nw = 2.5, kmax = 4, sym = Symmetric})) = [4, 16]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dpss.n"></a>`n` | `int` |  |
| <a name="fld-dpss.nw"></a>`nw` | `real` |  |
| <a name="fld-dpss.kmax"></a>`kmax` | `int` |  |
| <a name="fld-dpss.sym"></a>`sym` | `symmetry` |  |

### <a name="val-dpsswithlimits"></a>`dpssWithLimits`

```sml
val dpssWithLimits : FftError.limits -> {n : int, nw : real, kmax : int, sym : symmetry} -> {tapers : Tensor.f64, ratios : Tensor.f64}
```

`dpssWithLimits limits {n, nw, kmax, sym}` computes Slepian tapers and concentration ratios while enforcing `limits`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dpsswithlimits.n"></a>`n` | `int` |  |
| <a name="fld-dpsswithlimits.nw"></a>`nw` | `real` |  |
| <a name="fld-dpsswithlimits.kmax"></a>`kmax` | `int` |  |
| <a name="fld-dpsswithlimits.sym"></a>`sym` | `symmetry` |  |

### <a name="val-coherentgain"></a>`coherentGain`

```sml
val coherentGain : Tensor.f64 -> real
```

`coherentGain w` returns the normalized coherent DC gain `(1 / N) * sum_n w[n]` of 1-D window `w`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Real.abs (coherentGain (window (Hann, 16, Periodic)) - 0.5) < 1.0e~14`

### <a name="val-enbw"></a>`enbw`

```sml
val enbw : Tensor.f64 -> real
```

`enbw w` returns the Equivalent Noise Bandwidth in DFT bins `N * sum_n w[n]^2 / (sum_n w[n])^2`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Real.abs (enbw (window (Hann, 16, Periodic)) - 1.5) < 1.0e~14`

### <a name="val-processinggain"></a>`processingGain`

```sml
val processingGain : Tensor.f64 -> real
```

`processingGain w` returns the DFT processing gain in decibels `10 * log10 ((sum_n w[n])^2 / sum_n w[n]^2)`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Real.abs (processingGain (window (Boxcar, 100, Periodic)) - 20.0) < 1.0e~13`

### <a name="val-scallopingloss"></a>`scallopingLoss`

```sml
val scallopingLoss : Tensor.f64 -> real
```

`scallopingLoss w` returns the worst-case half-bin scalloping loss in decibels `-20 * log10(|sum_n w[n] * exp(-i*pi*n/N)| / |sum_n w[n]|)`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `scallopingLoss (window (Boxcar, 64, Periodic)) > 3.9`

### <a name="val-checkcola"></a>`checkCola`

```sml
val checkCola : {window : Tensor.f64, nperseg : int, noverlap : int, tol : real} -> bool
```

`checkCola {window, nperseg, noverlap, tol}` tests whether `window` satisfies the Constant OverLap-Add (COLA) constraint within `tol`.

**Equivalents** `scipy.signal.check_COLA`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `checkCola {window = window (Hann, 64, Periodic), nperseg = 64, noverlap = 32, tol = 1.0e~10}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkcola.window"></a>`window` | `Tensor.f64` |  |
| <a name="fld-checkcola.nperseg"></a>`nperseg` | `int` |  |
| <a name="fld-checkcola.noverlap"></a>`noverlap` | `int` |  |
| <a name="fld-checkcola.tol"></a>`tol` | `real` |  |

### <a name="val-checknola"></a>`checkNola`

```sml
val checkNola : {window : Tensor.f64, nperseg : int, noverlap : int, tol : real} -> bool
```

`checkNola {window, nperseg, noverlap, tol}` tests whether `window` satisfies the Nonzero OverLap-Add (NOLA) constraint above `tol`.

**Equivalents** `scipy.signal.check_NOLA`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `checkNola {window = window (Hann, 64, Symmetric), nperseg = 64, noverlap = 32, tol = 1.0e~10}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checknola.window"></a>`window` | `Tensor.f64` |  |
| <a name="fld-checknola.nperseg"></a>`nperseg` | `int` |  |
| <a name="fld-checknola.noverlap"></a>`noverlap` | `int` |  |
| <a name="fld-checknola.tol"></a>`tol` | `real` |  |

---

<sub>Generated by runedoc from lib/fft/spectral\_window\_sig.sml; do not edit.</sub>
