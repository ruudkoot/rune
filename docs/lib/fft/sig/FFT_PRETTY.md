# signature FFT_PRETTY

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **FFT_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 57 of 57 entries documented |
| Tests | not listed |
| Source | [lib/fft/fft\_pretty\_sig.sml](../../../../lib/fft/fft_pretty_sig.sml) |

## Synopsis

```sml
signature FFT_PRETTY
structure FftPretty :> FFT_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FftPretty`](../str/FftPretty.md) | Structured `lib/pretty` layout formatters and string summaries for FFT plans, resource limits, backend descriptors, NTT moduli, window metrics, wavelet families and packet trees, streaming state, and spectral peak tables. | [lib/fft/fft\_pretty.sml](../../../../lib/fft/fft_pretty.sml) |

Structured `lib/pretty` layout formatters and string summaries for FFT
plans, resource limits, backend descriptors, NTT moduli, window metrics,
wavelet families and packet trees, streaming state, and spectral peak
tables.

**Equivalents** NumPy/SciPy plan and window repr summaries, FFTW
`fftw_sprint_plan`, and PyWavelets [`Wavelet`](../str/Wavelet.md) / `WaveletPacket` summaries.

## Contents

[Types &amp; Options](#types--options) &middot;
[Enumeration Label Helpers](#enumeration-label-helpers) &middot;
[FFT Plans, Errors, Limits &amp; Backends](#fft-plans-errors-limits--backends) &middot;
[Harmonic, NUFFT &amp; NTT Summaries](#harmonic-nufft--ntt-summaries) &middot;
[Spectral Window Metrics](#spectral-window-metrics) &middot;
[Wavelet Families &amp; Packet Trees](#wavelet-families--packet-trees) &middot;
[Streaming Convolution &amp; STFT State](#streaming-convolution--stft-state) &middot;
[Spectral Peak Tables](#spectral-peak-tables)

## Interface

<pre>
signature FFT_PRETTY =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.maxrows">maxRows</a> : int,
    <a href="#fld-print_options.linewidth">lineWidth</a> : int,
    <a href="#fld-print_options.unicode">unicode</a> : bool
  }
  type <a href="#type-window_metrics">window_metrics</a> = {
    <a href="#fld-window_metrics.name">name</a> : string,
    <a href="#fld-window_metrics.length">length</a> : int,
    <a href="#fld-window_metrics.coherentgain">coherentGain</a> : real,
    <a href="#fld-window_metrics.enbw">enbw</a> : real,
    <a href="#fld-window_metrics.processinggaindb">processingGainDb</a> : real,
    <a href="#fld-window_metrics.scallopinglossdb">scallopingLossDb</a> : real,
    <a href="#fld-window_metrics.cola">cola</a> : bool option,
    <a href="#fld-window_metrics.nola">nola</a> : bool option
  }
  type <a href="#type-spectral_peak">spectral_peak</a> = {
    <a href="#fld-spectral_peak.bin">bin</a> : int,
    <a href="#fld-spectral_peak.frequency">frequency</a> : real,
    <a href="#fld-spectral_peak.magnitude">magnitude</a> : real,
    <a href="#fld-spectral_peak.powerdb">powerDb</a> : real
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-render">render</a> : int -&gt; unit Pretty.doc -&gt; string
  val <a href="#val-renderwith">renderWith</a> : print_options -&gt; unit Pretty.doc -&gt; string
  val <a href="#val-algorithmtostring">algorithmToString</a> : FftPlan.algorithm -&gt; string
  val <a href="#val-normtostring">normToString</a> : FftPlan.norm -&gt; string
  val <a href="#val-windowkindtostring">windowKindToString</a> : SpectralWindow.window_kind -&gt; string
  val <a href="#val-symmetrytostring">symmetryToString</a> : SpectralWindow.symmetry -&gt; string
  val <a href="#val-waveletfamilytostring">waveletFamilyToString</a> : Wavelet.family -&gt; string
  val <a href="#val-bordermodetostring">borderModeToString</a> : Wavelet.border_mode -&gt; string
  val <a href="#val-docplaninfo">docPlanInfo</a> : print_options -&gt; FftPlan.plan_info -&gt; unit Pretty.doc
  val <a href="#val-formatplaninfo">formatPlanInfo</a> : FftPlan.plan_info -&gt; string
  val <a href="#val-docc128plan">docC128Plan</a> : print_options -&gt; FftPlan.c128_plan -&gt; unit Pretty.doc
  val <a href="#val-formatc128plan">formatC128Plan</a> : FftPlan.c128_plan -&gt; string
  val <a href="#val-docrfftplan">docRfftPlan</a> : print_options -&gt; FftPlan.rfft_plan -&gt; unit Pretty.doc
  val <a href="#val-formatrfftplan">formatRfftPlan</a> : FftPlan.rfft_plan -&gt; string
  val <a href="#val-docerrorcode">docErrorCode</a> : FftError.error_code -&gt; unit Pretty.doc
  val <a href="#val-formaterrorcode">formatErrorCode</a> : FftError.error_code -&gt; string
  val <a href="#val-doclimits">docLimits</a> : print_options -&gt; FftError.limits -&gt; unit Pretty.doc
  val <a href="#val-formatlimits">formatLimits</a> : FftError.limits -&gt; string
  val <a href="#val-docbackend">docBackend</a> : print_options -&gt; FftBackend.backend -&gt; unit Pretty.doc
  val <a href="#val-formatbackend">formatBackend</a> : FftBackend.backend -&gt; string
  val <a href="#val-doccztplan">docCztPlan</a> : print_options -&gt; Harmonic.czt_plan -&gt; unit Pretty.doc
  val <a href="#val-formatcztplan">formatCztPlan</a> : Harmonic.czt_plan -&gt; string
  val <a href="#val-docnufftplan1d">docNufftPlan1d</a> : print_options -&gt; Nufft.plan1d -&gt; unit Pretty.doc
  val <a href="#val-formatnufftplan1d">formatNufftPlan1d</a> : Nufft.plan1d -&gt; string
  val <a href="#val-docnufftplan2d">docNufftPlan2d</a> : print_options -&gt; Nufft.plan2d -&gt; unit Pretty.doc
  val <a href="#val-formatnufftplan2d">formatNufftPlan2d</a> : Nufft.plan2d -&gt; string
  val <a href="#val-docnufftplan3d">docNufftPlan3d</a> : print_options -&gt; Nufft.plan3d -&gt; unit Pretty.doc
  val <a href="#val-formatnufftplan3d">formatNufftPlan3d</a> : Nufft.plan3d -&gt; string
  val <a href="#val-docnttmodulus">docNttModulus</a> : print_options -&gt; Ntt.modulus -&gt; unit Pretty.doc
  val <a href="#val-formatnttmodulus">formatNttModulus</a> : Ntt.modulus -&gt; string
  val <a href="#val-computewindowmetrics">computeWindowMetrics</a> : {
    <a href="#fld-computewindowmetrics.kind">kind</a> : SpectralWindow.window_kind,
    <a href="#fld-computewindowmetrics.n">n</a> : int,
    <a href="#fld-computewindowmetrics.sym">sym</a> : SpectralWindow.symmetry,
    <a href="#fld-computewindowmetrics.noverlap">noverlap</a> : int option
  } -&gt; window_metrics
  val <a href="#val-windowmetricsfromtensor">windowMetricsFromTensor</a> : {
    <a href="#fld-windowmetricsfromtensor.name">name</a> : string,
    <a href="#fld-windowmetricsfromtensor.window">window</a> : Tensor.f64,
    <a href="#fld-windowmetricsfromtensor.noverlap">noverlap</a> : int option
  } -&gt; window_metrics
  val <a href="#val-docwindowmetrics">docWindowMetrics</a> : print_options -&gt; window_metrics -&gt; unit Pretty.doc
  val <a href="#val-formatwindowmetrics">formatWindowMetrics</a> : window_metrics -&gt; string
  val <a href="#val-docwindowsummary">docWindowSummary</a> : print_options -&gt; {
    <a href="#fld-docwindowsummary.kind">kind</a> : SpectralWindow.window_kind,
    <a href="#fld-docwindowsummary.n">n</a> : int,
    <a href="#fld-docwindowsummary.sym">sym</a> : SpectralWindow.symmetry
  } -&gt; unit Pretty.doc
  val <a href="#val-formatwindowsummary">formatWindowSummary</a> : {
    <a href="#fld-formatwindowsummary.kind">kind</a> : SpectralWindow.window_kind,
    <a href="#fld-formatwindowsummary.n">n</a> : int,
    <a href="#fld-formatwindowsummary.sym">sym</a> : SpectralWindow.symmetry
  } -&gt; string
  val <a href="#val-docwindowcomparison">docWindowComparison</a> : print_options -&gt; window_metrics list -&gt; unit Pretty.doc
  val <a href="#val-formatwindowcomparison">formatWindowComparison</a> : window_metrics list -&gt; string
  val <a href="#val-docwaveletfamily">docWaveletFamily</a> : print_options -&gt; Wavelet.family -&gt; unit Pretty.doc
  val <a href="#val-formatwaveletfamily">formatWaveletFamily</a> : Wavelet.family -&gt; string
  val <a href="#val-docwptree">docWpTree</a> : print_options -&gt; Wavelet.wp_tree -&gt; unit Pretty.doc
  val <a href="#val-formatwptree">formatWpTree</a> : Wavelet.wp_tree -&gt; string
  val <a href="#val-docpartitionedconv">docPartitionedConv</a> : print_options -&gt; FftConv.PartitionedConv.state -&gt; unit Pretty.doc
  val <a href="#val-formatpartitionedconv">formatPartitionedConv</a> : FftConv.PartitionedConv.state -&gt; string
  val <a href="#val-docstftanalyzer">docStftAnalyzer</a> : print_options -&gt; Stft.StftStream.analyzer -&gt; unit Pretty.doc
  val <a href="#val-formatstftanalyzer">formatStftAnalyzer</a> : Stft.StftStream.analyzer -&gt; string
  val <a href="#val-docstftsynthesizer">docStftSynthesizer</a> : print_options -&gt; Stft.StftStream.synthesizer -&gt; unit Pretty.doc
  val <a href="#val-formatstftsynthesizer">formatStftSynthesizer</a> : Stft.StftStream.synthesizer -&gt; string
  val <a href="#val-extractpeaks">extractPeaks</a> : {
    <a href="#fld-extractpeaks.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-extractpeaks.spectrum">spectrum</a> : Tensor.f64,
    <a href="#fld-extractpeaks.ispower">isPower</a> : bool,
    <a href="#fld-extractpeaks.maxpeaks">maxPeaks</a> : int,
    <a href="#fld-extractpeaks.mindb">minDb</a> : real option
  } -&gt; spectral_peak list
  val <a href="#val-docpeaktable">docPeakTable</a> : print_options -&gt; spectral_peak list -&gt; unit Pretty.doc
  val <a href="#val-formatpeaktable">formatPeakTable</a> : spectral_peak list -&gt; string
  val <a href="#val-docspectrumpeaks">docSpectrumPeaks</a> : print_options -&gt; {
    <a href="#fld-docspectrumpeaks.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-docspectrumpeaks.spectrum">spectrum</a> : Tensor.f64,
    <a href="#fld-docspectrumpeaks.ispower">isPower</a> : bool,
    <a href="#fld-docspectrumpeaks.maxpeaks">maxPeaks</a> : int,
    <a href="#fld-docspectrumpeaks.mindb">minDb</a> : real option
  } -&gt; unit Pretty.doc
  val <a href="#val-formatspectrumpeaks">formatSpectrumPeaks</a> : {
    <a href="#fld-formatspectrumpeaks.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-formatspectrumpeaks.spectrum">spectrum</a> : Tensor.f64,
    <a href="#fld-formatspectrumpeaks.ispower">isPower</a> : bool,
    <a href="#fld-formatspectrumpeaks.maxpeaks">maxPeaks</a> : int,
    <a href="#fld-formatspectrumpeaks.mindb">minDb</a> : real option
  } -&gt; string
end
</pre>

## Types &amp; Options

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  maxRows : int,
  lineWidth : int,
  unicode : bool
}
```

Formatting options controlling numeric precision, row truncation, line width, and Unicode output.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` |  |
| <a name="fld-print_options.maxrows"></a>`maxRows` | `int` |  |
| <a name="fld-print_options.linewidth"></a>`lineWidth` | `int` |  |
| <a name="fld-print_options.unicode"></a>`unicode` | `bool` |  |

### <a name="type-window_metrics"></a>`window_metrics`

```sml
type window_metrics = {
  name : string,
  length : int,
  coherentGain : real,
  enbw : real,
  processingGainDb : real,
  scallopingLossDb : real,
  cola : bool option,
  nola : bool option
}
```

Window figures of merit and overlap-add compatibility flags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-window_metrics.name"></a>`name` | `string` |  |
| <a name="fld-window_metrics.length"></a>`length` | `int` |  |
| <a name="fld-window_metrics.coherentgain"></a>`coherentGain` | `real` |  |
| <a name="fld-window_metrics.enbw"></a>`enbw` | `real` |  |
| <a name="fld-window_metrics.processinggaindb"></a>`processingGainDb` | `real` |  |
| <a name="fld-window_metrics.scallopinglossdb"></a>`scallopingLossDb` | `real` |  |
| <a name="fld-window_metrics.cola"></a>`cola` | `bool option` |  |
| <a name="fld-window_metrics.nola"></a>`nola` | `bool option` |  |

### <a name="type-spectral_peak"></a>`spectral_peak`

```sml
type spectral_peak = {
  bin : int,
  frequency : real,
  magnitude : real,
  powerDb : real
}
```

Single spectral peak entry linking bin index, frequency, linear magnitude, and dB power.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectral_peak.bin"></a>`bin` | `int` |  |
| <a name="fld-spectral_peak.frequency"></a>`frequency` | `real` |  |
| <a name="fld-spectral_peak.magnitude"></a>`magnitude` | `real` |  |
| <a name="fld-spectral_peak.powerdb"></a>`powerDb` | `real` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default pretty-printing options (`precision = 4`, `maxRows = 20`, `lineWidth = 80`, `unicode = false`).

**Example** `#precision defaultOptions = 4 andalso #lineWidth defaultOptions = 80`

### <a name="val-render"></a>`render`

```sml
val render : int -> unit Pretty.doc -> string
```

`render width doc` renders `doc` to a string wrapped at `width` columns (minimum 20).

**Example** `render 40 (Pretty.text "fft") = "fft"`

### <a name="val-renderwith"></a>`renderWith`

```sml
val renderWith : print_options -> unit Pretty.doc -> string
```

`renderWith opts doc` renders `doc` to a string using `#lineWidth opts`.

**Example** `renderWith defaultOptions (Pretty.text "ok") = "ok"`

## Enumeration Label Helpers

### <a name="val-algorithmtostring"></a>`algorithmToString`

```sml
val algorithmToString : FftPlan.algorithm -> string
```

`algorithmToString alg` returns the human-readable name of FFT plan strategy `alg`.

**Example** `algorithmToString FftPlan.SplitRadix = "SplitRadix"`

### <a name="val-normtostring"></a>`normToString`

```sml
val normToString : FftPlan.norm -> string
```

`normToString norm` returns the canonical name of normalization convention `norm`.

**Example** `normToString FftPlan.Ortho = "Ortho"`

### <a name="val-windowkindtostring"></a>`windowKindToString`

```sml
val windowKindToString : SpectralWindow.window_kind -> string
```

`windowKindToString kind` returns a concise label for window specification `kind`.

**Example** `windowKindToString SpectralWindow.Hann = "Hann"`

### <a name="val-symmetrytostring"></a>`symmetryToString`

```sml
val symmetryToString : SpectralWindow.symmetry -> string
```

`symmetryToString sym` returns `"Periodic"` or `"Symmetric"` for window symmetry `sym`.

**Example** `symmetryToString SpectralWindow.Periodic = "Periodic"`

### <a name="val-waveletfamilytostring"></a>`waveletFamilyToString`

```sml
val waveletFamilyToString : Wavelet.family -> string
```

`waveletFamilyToString fam` returns a short identifier for discrete wavelet family `fam`.

**Example** `waveletFamilyToString (Wavelet.Db 4) = "db4"`

### <a name="val-bordermodetostring"></a>`borderModeToString`

```sml
val borderModeToString : Wavelet.border_mode -> string
```

`borderModeToString mode` returns the canonical name of boundary extension `mode`.

**Example** `borderModeToString Wavelet.Symmetric = "Symmetric"`

## FFT Plans, Errors, Limits &amp; Backends

### <a name="val-docplaninfo"></a>`docPlanInfo`

```sml
val docPlanInfo : print_options -> FftPlan.plan_info -> unit Pretty.doc
```

`docPlanInfo opts info` formats [`FftPlan.plan_info`](../sig/FFT_PLAN.md#type-plan_info) (length, factorization, algorithm, and estimated bytes).

### <a name="val-formatplaninfo"></a>`formatPlanInfo`

```sml
val formatPlanInfo : FftPlan.plan_info -> string
```

`formatPlanInfo info` renders `info` to a string using [`defaultOptions`](#val-defaultoptions).

**Example** `String.isSubstring "MixedRadix" (formatPlanInfo {length = 12, factors = [4, 3], algorithm = FftPlan.MixedRadix, estimatedBytes = 512})`

### <a name="val-docc128plan"></a>`docC128Plan`

```sml
val docC128Plan : print_options -> FftPlan.c128_plan -> unit Pretty.doc
```

`docC128Plan opts plan` formats a `C128` 1-D FFT plan summary using [`FftPlan.c128Info`](../sig/FFT_PLAN.md#val-c128info).

### <a name="val-formatc128plan"></a>`formatC128Plan`

```sml
val formatC128Plan : FftPlan.c128_plan -> string
```

`formatC128Plan plan` renders `plan` to a string using [`defaultOptions`](#val-defaultoptions).

**Example** `String.isSubstring "n=16" (formatC128Plan (FftPlan.planC128 16))`

### <a name="val-docrfftplan"></a>`docRfftPlan`

```sml
val docRfftPlan : print_options -> FftPlan.rfft_plan -> unit Pretty.doc
```

`docRfftPlan opts plan` formats a real-to-complex 1-D FFT plan summary using [`FftPlan.rfftInfo`](../sig/FFT_PLAN.md#val-rfftinfo).

### <a name="val-formatrfftplan"></a>`formatRfftPlan`

```sml
val formatRfftPlan : FftPlan.rfft_plan -> string
```

`formatRfftPlan plan` renders `plan` to a string using [`defaultOptions`](#val-defaultoptions).

**Example** `String.isSubstring "n=16" (formatRfftPlan (FftPlan.planRfft 16))`

### <a name="val-docerrorcode"></a>`docErrorCode`

```sml
val docErrorCode : FftError.error_code -> unit Pretty.doc
```

`docErrorCode code` formats an [`FftError.error_code`](../sig/FFT_ERROR.md#type-error_code) value as a [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc).

### <a name="val-formaterrorcode"></a>`formatErrorCode`

```sml
val formatErrorCode : FftError.error_code -> string
```

`formatErrorCode code` returns the string representation of `code`.

**Example** `formatErrorCode FftError.LimitExceeded = "LimitExceeded"`

### <a name="val-doclimits"></a>`docLimits`

```sml
val docLimits : print_options -> FftError.limits -> unit Pretty.doc
```

`docLimits opts limits` formats an [`FftError.limits`](../sig/FFT_ERROR.md#type-limits) resource-bounds record.

### <a name="val-formatlimits"></a>`formatLimits`

```sml
val formatLimits : FftError.limits -> string
```

`formatLimits limits` renders `limits` to a string using [`defaultOptions`](#val-defaultoptions).

**Example** `String.isSubstring "maxRank=32" (formatLimits FftError.defaultLimits)`

### <a name="val-docbackend"></a>`docBackend`

```sml
val docBackend : print_options -> FftBackend.backend -> unit Pretty.doc
```

`docBackend opts backend` formats an [`FftBackend.backend`](../sig/FFT_BACKEND.md#type-backend) descriptor and its active callback hooks.

### <a name="val-formatbackend"></a>`formatBackend`

```sml
val formatBackend : FftBackend.backend -> string
```

`formatBackend backend` renders `backend` to a string using [`defaultOptions`](#val-defaultoptions).

**Example** `String.isSubstring "pure-sml" (formatBackend FftBackend.pureBackend)`

## Harmonic, NUFFT &amp; NTT Summaries

### <a name="val-doccztplan"></a>`docCztPlan`

```sml
val docCztPlan : print_options -> Harmonic.czt_plan -> unit Pretty.doc
```

`docCztPlan opts plan` formats a Chirp-Z Transform plan (lengths, Bluestein FFT size, contour `a`, and step `w`).

### <a name="val-formatcztplan"></a>`formatCztPlan`

```sml
val formatCztPlan : Harmonic.czt_plan -> string
```

`formatCztPlan plan` renders `plan` to a string using [`defaultOptions`](#val-defaultoptions).

**Example** `String.isSubstring "n=8" (formatCztPlan (Harmonic.cztPlan {n = 8, m = SOME 4, w = NONE, a = Complex.one, limits = FftError.defaultLimits}))`

### <a name="val-docnufftplan1d"></a>`docNufftPlan1d`

```sml
val docNufftPlan1d : print_options -> Nufft.plan1d -> unit Pretty.doc
```

`docNufftPlan1d opts plan` formats a 1-D NUFFT plan descriptor.

### <a name="val-formatnufftplan1d"></a>`formatNufftPlan1d`

```sml
val formatNufftPlan1d : Nufft.plan1d -> string
```

`formatNufftPlan1d plan` renders `plan` to a string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-docnufftplan2d"></a>`docNufftPlan2d`

```sml
val docNufftPlan2d : print_options -> Nufft.plan2d -> unit Pretty.doc
```

`docNufftPlan2d opts plan` formats a 2-D NUFFT plan descriptor.

### <a name="val-formatnufftplan2d"></a>`formatNufftPlan2d`

```sml
val formatNufftPlan2d : Nufft.plan2d -> string
```

`formatNufftPlan2d plan` renders `plan` to a string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-docnufftplan3d"></a>`docNufftPlan3d`

```sml
val docNufftPlan3d : print_options -> Nufft.plan3d -> unit Pretty.doc
```

`docNufftPlan3d opts plan` formats a 3-D NUFFT plan descriptor.

### <a name="val-formatnufftplan3d"></a>`formatNufftPlan3d`

```sml
val formatNufftPlan3d : Nufft.plan3d -> string
```

`formatNufftPlan3d plan` renders `plan` to a string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-docnttmodulus"></a>`docNttModulus`

```sml
val docNttModulus : print_options -> Ntt.modulus -> unit Pretty.doc
```

`docNttModulus opts m` formats an [`Ntt.modulus`](../sig/NTT.md#type-modulus) showing prime, bit width, arithmetic tier, and primitive root.

### <a name="val-formatnttmodulus"></a>`formatNttModulus`

```sml
val formatNttModulus : Ntt.modulus -> string
```

`formatNttModulus m` renders `m` to a string using [`defaultOptions`](#val-defaultoptions).

**Example** `String.isSubstring "998244353" (formatNttModulus Ntt.prime998244353)`

## Spectral Window Metrics

### <a name="val-computewindowmetrics"></a>`computeWindowMetrics`

```sml
val computeWindowMetrics : {
  kind : SpectralWindow.window_kind,
  n : int,
  sym : SpectralWindow.symmetry,
  noverlap : int option
} -> window_metrics
```

`computeWindowMetrics {kind, n, sym, noverlap}` generates a window and computes its figures of merit and optional COLA/NOLA checks.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) on invalid window length, parameters, or overlap.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-computewindowmetrics.kind"></a>`kind` | `SpectralWindow.window_kind` |  |
| <a name="fld-computewindowmetrics.n"></a>`n` | `int` |  |
| <a name="fld-computewindowmetrics.sym"></a>`sym` | `SpectralWindow.symmetry` |  |
| <a name="fld-computewindowmetrics.noverlap"></a>`noverlap` | `int option` |  |

### <a name="val-windowmetricsfromtensor"></a>`windowMetricsFromTensor`

```sml
val windowMetricsFromTensor : {
  name : string,
  window : Tensor.f64,
  noverlap : int option
} -> window_metrics
```

`windowMetricsFromTensor {name, window, noverlap}` computes figures of merit for an existing 1-D window tensor `window`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) on invalid tensor shape, length, non-finite elements, or overlap.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-windowmetricsfromtensor.name"></a>`name` | `string` |  |
| <a name="fld-windowmetricsfromtensor.window"></a>`window` | `Tensor.f64` |  |
| <a name="fld-windowmetricsfromtensor.noverlap"></a>`noverlap` | `int option` |  |

### <a name="val-docwindowmetrics"></a>`docWindowMetrics`

```sml
val docWindowMetrics : print_options -> window_metrics -> unit Pretty.doc
```

`docWindowMetrics opts metrics` formats a [`window_metrics`](#type-window_metrics) record as a compact structured summary.

### <a name="val-formatwindowmetrics"></a>`formatWindowMetrics`

```sml
val formatWindowMetrics : window_metrics -> string
```

`formatWindowMetrics metrics` renders `metrics` to a string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-docwindowsummary"></a>`docWindowSummary`

```sml
val docWindowSummary : print_options -> {
  kind : SpectralWindow.window_kind,
  n : int,
  sym : SpectralWindow.symmetry
} -> unit Pretty.doc
```

`docWindowSummary opts {kind, n, sym}` generates the window and formats its [`window_metrics`](#type-window_metrics) summary.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) on invalid window length or parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docwindowsummary.kind"></a>`kind` | `SpectralWindow.window_kind` |  |
| <a name="fld-docwindowsummary.n"></a>`n` | `int` |  |
| <a name="fld-docwindowsummary.sym"></a>`sym` | `SpectralWindow.symmetry` |  |

### <a name="val-formatwindowsummary"></a>`formatWindowSummary`

```sml
val formatWindowSummary : {
  kind : SpectralWindow.window_kind,
  n : int,
  sym : SpectralWindow.symmetry
} -> string
```

`formatWindowSummary cfg` generates and formats a window metrics summary string using [`defaultOptions`](#val-defaultoptions).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) on invalid window length or parameters.

**Example** `String.isSubstring "Hann" (formatWindowSummary {kind = SpectralWindow.Hann, n = 16, sym = SpectralWindow.Periodic})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatwindowsummary.kind"></a>`kind` | `SpectralWindow.window_kind` |  |
| <a name="fld-formatwindowsummary.n"></a>`n` | `int` |  |
| <a name="fld-formatwindowsummary.sym"></a>`sym` | `SpectralWindow.symmetry` |  |

### <a name="val-docwindowcomparison"></a>`docWindowComparison`

```sml
val docWindowComparison : print_options -> window_metrics list -> unit Pretty.doc
```

`docWindowComparison opts rows` formats a list of [`window_metrics`](#type-window_metrics) records as an aligned comparison table.

### <a name="val-formatwindowcomparison"></a>`formatWindowComparison`

```sml
val formatWindowComparison : window_metrics list -> string
```

`formatWindowComparison rows` renders a window comparison table string using [`defaultOptions`](#val-defaultoptions).

## Wavelet Families &amp; Packet Trees

### <a name="val-docwaveletfamily"></a>`docWaveletFamily`

```sml
val docWaveletFamily : print_options -> Wavelet.family -> unit Pretty.doc
```

`docWaveletFamily opts fam` formats discrete wavelet family `fam` with filter tap length when valid.

### <a name="val-formatwaveletfamily"></a>`formatWaveletFamily`

```sml
val formatWaveletFamily : Wavelet.family -> string
```

`formatWaveletFamily fam` renders `fam` to a string using [`defaultOptions`](#val-defaultoptions).

**Example** `String.isSubstring "taps=8" (formatWaveletFamily (Wavelet.Db 4))`

### <a name="val-docwptree"></a>`docWpTree`

```sml
val docWpTree : print_options -> Wavelet.wp_tree -> unit Pretty.doc
```

`docWpTree opts tree` formats a wavelet packet tree summary with depth, signal length, and packet paths per level.

### <a name="val-formatwptree"></a>`formatWpTree`

```sml
val formatWpTree : Wavelet.wp_tree -> string
```

`formatWpTree tree` renders `tree` to a string using [`defaultOptions`](#val-defaultoptions).

## Streaming Convolution &amp; STFT State

### <a name="val-docpartitionedconv"></a>`docPartitionedConv`

```sml
val docPartitionedConv : print_options -> FftConv.PartitionedConv.state -> unit Pretty.doc
```

`docPartitionedConv opts st` formats an opaque [`FftConv.PartitionedConv.state`](../sig/FFT_CONV.md#type-partitionedconv.state) descriptor.

### <a name="val-formatpartitionedconv"></a>`formatPartitionedConv`

```sml
val formatPartitionedConv : FftConv.PartitionedConv.state -> string
```

`formatPartitionedConv st` renders `st` to a string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-docstftanalyzer"></a>`docStftAnalyzer`

```sml
val docStftAnalyzer : print_options -> Stft.StftStream.analyzer -> unit Pretty.doc
```

`docStftAnalyzer opts st` formats an opaque [`Stft.StftStream.analyzer`](../sig/STFT.md#type-stftstream.analyzer) descriptor.

### <a name="val-formatstftanalyzer"></a>`formatStftAnalyzer`

```sml
val formatStftAnalyzer : Stft.StftStream.analyzer -> string
```

`formatStftAnalyzer st` renders `st` to a string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-docstftsynthesizer"></a>`docStftSynthesizer`

```sml
val docStftSynthesizer : print_options -> Stft.StftStream.synthesizer -> unit Pretty.doc
```

`docStftSynthesizer opts st` formats an opaque [`Stft.StftStream.synthesizer`](../sig/STFT.md#type-stftstream.synthesizer) descriptor.

### <a name="val-formatstftsynthesizer"></a>`formatStftSynthesizer`

```sml
val formatStftSynthesizer : Stft.StftStream.synthesizer -> string
```

`formatStftSynthesizer st` renders `st` to a string using [`defaultOptions`](#val-defaultoptions).

## Spectral Peak Tables

### <a name="val-extractpeaks"></a>`extractPeaks`

```sml
val extractPeaks : {
  freqs : Tensor.f64,
  spectrum : Tensor.f64,
  isPower : bool,
  maxPeaks : int,
  minDb : real option
} -> spectral_peak list
```

`extractPeaks {freqs, spectrum, isPower, maxPeaks, minDb}` detects local spectral maxima sorted by descending magnitude.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractpeaks.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-extractpeaks.spectrum"></a>`spectrum` | `Tensor.f64` |  |
| <a name="fld-extractpeaks.ispower"></a>`isPower` | `bool` |  |
| <a name="fld-extractpeaks.maxpeaks"></a>`maxPeaks` | `int` |  |
| <a name="fld-extractpeaks.mindb"></a>`minDb` | `real option` |  |

### <a name="val-docpeaktable"></a>`docPeakTable`

```sml
val docPeakTable : print_options -> spectral_peak list -> unit Pretty.doc
```

`docPeakTable opts peaks` formats `peaks` as an aligned table of rank, bin, frequency, magnitude, and power in dB.

### <a name="val-formatpeaktable"></a>`formatPeakTable`

```sml
val formatPeakTable : spectral_peak list -> string
```

`formatPeakTable peaks` renders `peaks` as an aligned table string using [`defaultOptions`](#val-defaultoptions).

**Example** `String.isSubstring "440" (formatPeakTable [{bin = 4, frequency = 440.0, magnitude = 1.0, powerDb = 0.0}])`

### <a name="val-docspectrumpeaks"></a>`docSpectrumPeaks`

```sml
val docSpectrumPeaks : print_options -> {
  freqs : Tensor.f64,
  spectrum : Tensor.f64,
  isPower : bool,
  maxPeaks : int,
  minDb : real option
} -> unit Pretty.doc
```

`docSpectrumPeaks opts cfg` extracts local spectral peaks from `cfg` and formats them as an aligned peak table.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docspectrumpeaks.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-docspectrumpeaks.spectrum"></a>`spectrum` | `Tensor.f64` |  |
| <a name="fld-docspectrumpeaks.ispower"></a>`isPower` | `bool` |  |
| <a name="fld-docspectrumpeaks.maxpeaks"></a>`maxPeaks` | `int` |  |
| <a name="fld-docspectrumpeaks.mindb"></a>`minDb` | `real option` |  |

### <a name="val-formatspectrumpeaks"></a>`formatSpectrumPeaks`

```sml
val formatSpectrumPeaks : {
  freqs : Tensor.f64,
  spectrum : Tensor.f64,
  isPower : bool,
  maxPeaks : int,
  minDb : real option
} -> string
```

`formatSpectrumPeaks cfg` extracts peaks and renders the table string using [`defaultOptions`](#val-defaultoptions).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatspectrumpeaks.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-formatspectrumpeaks.spectrum"></a>`spectrum` | `Tensor.f64` |  |
| <a name="fld-formatspectrumpeaks.ispower"></a>`isPower` | `bool` |  |
| <a name="fld-formatspectrumpeaks.maxpeaks"></a>`maxPeaks` | `int` |  |
| <a name="fld-formatspectrumpeaks.mindb"></a>`minDb` | `real option` |  |

---

<sub>Generated by runedoc from lib/fft/fft\_pretty\_sig.sml; do not edit.</sub>
