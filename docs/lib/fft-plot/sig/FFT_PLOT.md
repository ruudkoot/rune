# signature FFT_PLOT

[Spectral, time-frequency, and wavelet plots](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **FFT_PLOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/fft/plot/fft\_plot\_sig.sml](../../../../lib/fft/plot/fft_plot_sig.sml) |

## Synopsis

```sml
signature FFT_PLOT
structure FftPlot :> FFT_PLOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FftPlot`](../str/FftPlot.md) | Publication-grade spectral, time-frequency, harmonic, and wavelet visualizations over `lib/fft`, `lib/plot`, and `lib/viz`. | [lib/fft/plot/fft\_plot.sml](../../../../lib/fft/plot/fft_plot.sml) |

Publication-grade spectral, time-frequency, harmonic, and wavelet
visualizations over `lib/fft`, `lib/plot`, and `lib/viz`.

Provides [`Plot.figure`](../../plot/sig/PLOT.md#type-figure) ([`VizFigure.t`](../../viz/sig/VIZ_FIGURE.md#type-t)) builders for PSD curves with
confidence bands and peak markers, dual-panel Bode magnitude/phase/group-delay
diagrams, magnitude-squared coherence plots, rasterized STFT/CQT/Mel
spectrograms, CWT scalograms with Torrence-Compo Cone-of-Influence overlays,
stacked DWT subband waterfalls, dual-panel window time/dB frequency-response
comparisons, and 2-D shifted log-magnitude spectra.

**Equivalents** `scipy.signal` / `matplotlib` spectral figures, `librosa.display`,
and `PyWavelets` scalogram/subband plots.

## Contents

[Types &amp; Configuration](#types--configuration) &middot;
[1-D Spectral &amp; Frequency-Response Plots](#1-d-spectral--frequency-response-plots) &middot;
[Time-Frequency, Scalogram &amp; Wavelet Plots](#time-frequency-scalogram--wavelet-plots) &middot;
[Window &amp; 2-D Spectrum Plots](#window--2-d-spectrum-plots) &middot;
[Rendering Convenience](#rendering-convenience)

## Interface

<pre>
signature FFT_PLOT =
sig
  type <a href="#type-plot_opts">plot_opts</a> = {
    <a href="#fld-plot_opts.title">title</a> : string option,
    <a href="#fld-plot_opts.xlabel">xLabel</a> : string option,
    <a href="#fld-plot_opts.ylabel">yLabel</a> : string option,
    <a href="#fld-plot_opts.widthpt">widthPt</a> : real,
    <a href="#fld-plot_opts.heightpt">heightPt</a> : real,
    <a href="#fld-plot_opts.theme">theme</a> : FftPlotTheme.t
  }
  val <a href="#val-defaultopts">defaultOpts</a> : plot_opts
  val <a href="#val-psdplot">psdPlot</a> : plot_opts -&gt; {
    <a href="#fld-psdplot.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-psdplot.psd">psd</a> : Tensor.f64,
    <a href="#fld-psdplot.cilow">ciLow</a> : Tensor.f64 option,
    <a href="#fld-psdplot.cihigh">ciHigh</a> : Tensor.f64 option,
    <a href="#fld-psdplot.db">db</a> : bool,
    <a href="#fld-psdplot.logx">logX</a> : bool,
    <a href="#fld-psdplot.peaks">peaks</a> : int list option,
    <a href="#fld-psdplot.label">label</a> : string option
  } -&gt; Plot.figure
  val <a href="#val-bodeplot">bodePlot</a> : plot_opts -&gt; {
    <a href="#fld-bodeplot.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-bodeplot.response">response</a> : Tensor.c128,
    <a href="#fld-bodeplot.groupdelay">groupDelay</a> : Tensor.f64 option,
    <a href="#fld-bodeplot.unwrapphase">unwrapPhase</a> : bool,
    <a href="#fld-bodeplot.logx">logX</a> : bool,
    <a href="#fld-bodeplot.label">label</a> : string option
  } -&gt; Plot.figure
  val <a href="#val-coherenceplot">coherencePlot</a> : plot_opts -&gt; {
    <a href="#fld-coherenceplot.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-coherenceplot.coherence">coherence</a> : Tensor.f64,
    <a href="#fld-coherenceplot.threshold">threshold</a> : real option,
    <a href="#fld-coherenceplot.logx">logX</a> : bool,
    <a href="#fld-coherenceplot.label">label</a> : string option
  } -&gt; Plot.figure
  val <a href="#val-spectrogramplot">spectrogramPlot</a> : plot_opts -&gt; {
    <a href="#fld-spectrogramplot.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-spectrogramplot.times">times</a> : Tensor.f64,
    <a href="#fld-spectrogramplot.values">values</a> : Tensor.f64,
    <a href="#fld-spectrogramplot.db">db</a> : bool,
    <a href="#fld-spectrogramplot.dynamicrangedb">dynamicRangeDb</a> : real option,
    <a href="#fld-spectrogramplot.logy">logY</a> : bool,
    <a href="#fld-spectrogramplot.unitlabel">unitLabel</a> : string option
  } -&gt; Plot.figure
  val <a href="#val-scalogramplot">scalogramPlot</a> : plot_opts -&gt; {
    <a href="#fld-scalogramplot.times">times</a> : Tensor.f64,
    <a href="#fld-scalogramplot.frequencies">frequencies</a> : Tensor.f64,
    <a href="#fld-scalogramplot.coeffs">coeffs</a> : Tensor.c128,
    <a href="#fld-scalogramplot.coi">coi</a> : Tensor.f64 option,
    <a href="#fld-scalogramplot.logy">logY</a> : bool,
    <a href="#fld-scalogramplot.power">power</a> : bool,
    <a href="#fld-scalogramplot.unitlabel">unitLabel</a> : string option
  } -&gt; Plot.figure
  val <a href="#val-waveletsubbandsplot">waveletSubbandsPlot</a> : plot_opts -&gt; {
    <a href="#fld-waveletsubbandsplot.coeffs">coeffs</a> : Tensor.f64 list,
    <a href="#fld-waveletsubbandsplot.labels">labels</a> : string list option
  } -&gt; Plot.figure
  val <a href="#val-windowresponseplot">windowResponsePlot</a> : plot_opts -&gt; {
    <a href="#fld-windowresponseplot.windows">windows</a> : (string * Tensor.f64) list,
    <a href="#fld-windowresponseplot.nfft">nfft</a> : int option,
    <a href="#fld-windowresponseplot.floordb">floorDb</a> : real
  } -&gt; Plot.figure
  val <a href="#val-spectrum2dplot">spectrum2dPlot</a> : plot_opts -&gt; {
    <a href="#fld-spectrum2dplot.spectrum">spectrum</a> : Tensor.c128,
    <a href="#fld-spectrum2dplot.shifted">shifted</a> : bool,
    <a href="#fld-spectrum2dplot.logmagnitude">logMagnitude</a> : bool,
    <a href="#fld-spectrum2dplot.unitlabel">unitLabel</a> : string option
  } -&gt; Plot.figure
  val <a href="#val-todraw">toDraw</a> : FontBook.t -&gt; Plot.figure -&gt; Draw.scene
  val <a href="#val-toimage">toImage</a> : FontBook.t * {<a href="#fld-toimage.dpi">dpi</a> : real} -&gt; Plot.figure -&gt; Image.t
end
</pre>

## Types &amp; Configuration

### <a name="type-plot_opts"></a>`plot_opts`

```sml
type plot_opts = {
  title : string option,
  xLabel : string option,
  yLabel : string option,
  widthPt : real,
  heightPt : real,
  theme : FftPlotTheme.t
}
```

Shared figure layout, label overrides, and theme options for all [`FftPlot`](../str/FftPlot.md) charts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plot_opts.title"></a>`title` | `string option` |  |
| <a name="fld-plot_opts.xlabel"></a>`xLabel` | `string option` |  |
| <a name="fld-plot_opts.ylabel"></a>`yLabel` | `string option` |  |
| <a name="fld-plot_opts.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-plot_opts.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-plot_opts.theme"></a>`theme` | `FftPlotTheme.t` |  |

### <a name="val-defaultopts"></a>`defaultOpts`

```sml
val defaultOpts : plot_opts
```

Default [`plot_opts`](#type-plot_opts) (`460 x 300 pt`, [`FftPlotTheme.publication`](../sig/FFT_PLOT_THEME.md#val-publication), automatic titles and axis labels).

**Example** `Real.== (#widthPt defaultOpts, 460.0) andalso Real.== (#heightPt defaultOpts, 300.0)`

## 1-D Spectral &amp; Frequency-Response Plots

### <a name="val-psdplot"></a>`psdPlot`

```sml
val psdPlot : plot_opts -> {
  freqs : Tensor.f64,
  psd : Tensor.f64,
  ciLow : Tensor.f64 option,
  ciHigh : Tensor.f64 option,
  db : bool,
  logX : bool,
  peaks : int list option,
  label : string option
} -> Plot.figure
```

`psdPlot opts spec` plots a Welch, multitaper, Lomb-Scargle, or periodogram PSD with optional confidence ribbon and peak markers.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `let val f = Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 3.0, 4.0]) val p = Tensor.fromList TensorDtype.f64 ([4], [0.1, 1.0, 0.2, 0.05]) val sc = toDraw (FontBook.default ()) (psdPlot defaultOpts {freqs = f, psd = p, ciLow = NONE, ciHigh = NONE, db = true, logX = false, peaks = SOME [1], label = SOME "Welch"}) in #widthPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-psdplot.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-psdplot.psd"></a>`psd` | `Tensor.f64` |  |
| <a name="fld-psdplot.cilow"></a>`ciLow` | `Tensor.f64 option` |  |
| <a name="fld-psdplot.cihigh"></a>`ciHigh` | `Tensor.f64 option` |  |
| <a name="fld-psdplot.db"></a>`db` | `bool` |  |
| <a name="fld-psdplot.logx"></a>`logX` | `bool` |  |
| <a name="fld-psdplot.peaks"></a>`peaks` | `int list option` |  |
| <a name="fld-psdplot.label"></a>`label` | `string option` |  |

### <a name="val-bodeplot"></a>`bodePlot`

```sml
val bodePlot : plot_opts -> {
  freqs : Tensor.f64,
  response : Tensor.c128,
  groupDelay : Tensor.f64 option,
  unwrapPhase : bool,
  logX : bool,
  label : string option
} -> Plot.figure
```

`bodePlot opts spec` plots a stacked multi-panel Bode magnitude (dB) and phase (degrees) diagram with optional group delay.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `let val f = Tensor.fromList TensorDtype.f64 ([3], [1.0, 10.0, 100.0]) val h = Tensor.fromList TensorDtype.c128 ([3], [{re = 1.0, im = 0.0}, {re = 0.707, im = ~0.707}, {re = 0.1, im = ~0.99}]) val sc = toDraw (FontBook.default ()) (bodePlot defaultOpts {freqs = f, response = h, groupDelay = NONE, unwrapPhase = true, logX = true, label = NONE}) in #heightPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bodeplot.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-bodeplot.response"></a>`response` | `Tensor.c128` |  |
| <a name="fld-bodeplot.groupdelay"></a>`groupDelay` | `Tensor.f64 option` |  |
| <a name="fld-bodeplot.unwrapphase"></a>`unwrapPhase` | `bool` |  |
| <a name="fld-bodeplot.logx"></a>`logX` | `bool` |  |
| <a name="fld-bodeplot.label"></a>`label` | `string option` |  |

### <a name="val-coherenceplot"></a>`coherencePlot`

```sml
val coherencePlot : plot_opts -> {
  freqs : Tensor.f64,
  coherence : Tensor.f64,
  threshold : real option,
  logX : bool,
  label : string option
} -> Plot.figure
```

`coherencePlot opts spec` plots magnitude-squared coherence `gamma^2_{xy}(f)` in `[0, 1]` with an optional threshold line.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `let val f = Tensor.fromList TensorDtype.f64 ([4], [0.0, 10.0, 20.0, 30.0]) val c = Tensor.fromList TensorDtype.f64 ([4], [0.9, 0.85, 0.3, 0.1]) val sc = toDraw (FontBook.default ()) (coherencePlot defaultOpts {freqs = f, coherence = c, threshold = SOME 0.5, logX = false, label = NONE}) in #widthPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coherenceplot.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-coherenceplot.coherence"></a>`coherence` | `Tensor.f64` |  |
| <a name="fld-coherenceplot.threshold"></a>`threshold` | `real option` |  |
| <a name="fld-coherenceplot.logx"></a>`logX` | `bool` |  |
| <a name="fld-coherenceplot.label"></a>`label` | `string option` |  |

## Time-Frequency, Scalogram &amp; Wavelet Plots

### <a name="val-spectrogramplot"></a>`spectrogramPlot`

```sml
val spectrogramPlot : plot_opts -> {
  freqs : Tensor.f64,
  times : Tensor.f64,
  values : Tensor.f64,
  db : bool,
  dynamicRangeDb : real option,
  logY : bool,
  unitLabel : string option
} -> Plot.figure
```

`spectrogramPlot opts spec` renders a 2-D STFT, reassigned, CQT, or Mel spectrogram heatmap with a colorbar.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `let val f = Tensor.fromList TensorDtype.f64 ([3], [10.0, 20.0, 30.0]) val t = Tensor.fromList TensorDtype.f64 ([2], [0.0, 0.5]) val v = Tensor.fromList TensorDtype.f64 ([3, 2], [0.1, 0.2, 1.0, 0.8, 0.05, 0.1]) val sc = toDraw (FontBook.default ()) (spectrogramPlot defaultOpts {freqs = f, times = t, values = v, db = true, dynamicRangeDb = SOME 60.0, logY = false, unitLabel = NONE}) in #widthPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectrogramplot.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-spectrogramplot.times"></a>`times` | `Tensor.f64` |  |
| <a name="fld-spectrogramplot.values"></a>`values` | `Tensor.f64` |  |
| <a name="fld-spectrogramplot.db"></a>`db` | `bool` |  |
| <a name="fld-spectrogramplot.dynamicrangedb"></a>`dynamicRangeDb` | `real option` |  |
| <a name="fld-spectrogramplot.logy"></a>`logY` | `bool` |  |
| <a name="fld-spectrogramplot.unitlabel"></a>`unitLabel` | `string option` |  |

### <a name="val-scalogramplot"></a>`scalogramPlot`

```sml
val scalogramPlot : plot_opts -> {
  times : Tensor.f64,
  frequencies : Tensor.f64,
  coeffs : Tensor.c128,
  coi : Tensor.f64 option,
  logY : bool,
  power : bool,
  unitLabel : string option
} -> Plot.figure
```

`scalogramPlot opts spec` renders a CWT magnitude or power scalogram heatmap with optional Torrence-Compo Cone-of-Influence overlay.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `let val t = Tensor.fromList TensorDtype.f64 ([3], [0.0, 0.25, 0.5]) val f = Tensor.fromList TensorDtype.f64 ([2], [40.0, 10.0]) val c = Tensor.fromList TensorDtype.c128 ([2, 3], [{re = 1.0, im = 0.0}, {re = 0.5, im = 0.5}, {re = 0.2, im = 0.1}, {re = 0.3, im = 0.4}, {re = 0.9, im = 0.1}, {re = 0.4, im = 0.2}]) val coi = Tensor.fromList TensorDtype.f64 ([3], [30.0, 12.0, 30.0]) val sc = toDraw (FontBook.default ()) (scalogramPlot defaultOpts {times = t, frequencies = f, coeffs = c, coi = SOME coi, logY = true, power = false, unitLabel = NONE}) in #widthPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scalogramplot.times"></a>`times` | `Tensor.f64` |  |
| <a name="fld-scalogramplot.frequencies"></a>`frequencies` | `Tensor.f64` |  |
| <a name="fld-scalogramplot.coeffs"></a>`coeffs` | `Tensor.c128` |  |
| <a name="fld-scalogramplot.coi"></a>`coi` | `Tensor.f64 option` |  |
| <a name="fld-scalogramplot.logy"></a>`logY` | `bool` |  |
| <a name="fld-scalogramplot.power"></a>`power` | `bool` |  |
| <a name="fld-scalogramplot.unitlabel"></a>`unitLabel` | `string option` |  |

### <a name="val-waveletsubbandsplot"></a>`waveletSubbandsPlot`

```sml
val waveletSubbandsPlot : plot_opts -> {
  coeffs : Tensor.f64 list,
  labels : string list option
} -> Plot.figure
```

`waveletSubbandsPlot opts spec` plots vertically stacked multi-level DWT approximation and detail coefficient panels.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `let val a1 = Tensor.fromList TensorDtype.f64 ([4], [1.0, 1.2, 0.8, 1.1]) val d1 = Tensor.fromList TensorDtype.f64 ([4], [0.1, ~0.2, 0.15, ~0.05]) val sc = toDraw (FontBook.default ()) (waveletSubbandsPlot defaultOpts {coeffs = [a1, d1], labels = NONE}) in #heightPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-waveletsubbandsplot.coeffs"></a>`coeffs` | `Tensor.f64 list` |  |
| <a name="fld-waveletsubbandsplot.labels"></a>`labels` | `string list option` |  |

## Window &amp; 2-D Spectrum Plots

### <a name="val-windowresponseplot"></a>`windowResponsePlot`

```sml
val windowResponsePlot : plot_opts -> {
  windows : (string * Tensor.f64) list,
  nfft : int option,
  floorDb : real
} -> Plot.figure
```

`windowResponsePlot opts spec` builds a dual-panel comparison of window time envelopes and zero-padded dB sidelobe frequency responses.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `let val w1 = SpectralWindow.window (SpectralWindow.Hann, 16, SpectralWindow.Periodic) val w2 = SpectralWindow.window (SpectralWindow.Hamming, 16, SpectralWindow.Periodic) val sc = toDraw (FontBook.default ()) (windowResponsePlot defaultOpts {windows = [("Hann", w1), ("Hamming", w2)], nfft = SOME 128, floorDb = ~100.0}) in #widthPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-windowresponseplot.windows"></a>`windows` | `(string * Tensor.f64) list` |  |
| <a name="fld-windowresponseplot.nfft"></a>`nfft` | `int option` |  |
| <a name="fld-windowresponseplot.floordb"></a>`floorDb` | `real` |  |

### <a name="val-spectrum2dplot"></a>`spectrum2dPlot`

```sml
val spectrum2dPlot : plot_opts -> {
  spectrum : Tensor.c128,
  shifted : bool,
  logMagnitude : bool,
  unitLabel : string option
} -> Plot.figure
```

`spectrum2dPlot opts spec` renders a centered 2-D shifted magnitude or log-magnitude FFT heatmap with a colorbar.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `let val s = Tensor.fromList TensorDtype.c128 ([4, 4], List.tabulate (16, fn i => {re = Real.fromInt (i + 1), im = 0.0})) val sc = toDraw (FontBook.default ()) (spectrum2dPlot defaultOpts {spectrum = s, shifted = false, logMagnitude = true, unitLabel = NONE}) in #widthPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectrum2dplot.spectrum"></a>`spectrum` | `Tensor.c128` |  |
| <a name="fld-spectrum2dplot.shifted"></a>`shifted` | `bool` |  |
| <a name="fld-spectrum2dplot.logmagnitude"></a>`logMagnitude` | `bool` |  |
| <a name="fld-spectrum2dplot.unitlabel"></a>`unitLabel` | `string option` |  |

## Rendering Convenience

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : FontBook.t -> Plot.figure -> Draw.scene
```

`toDraw book fig` compiles `fig` and returns its pure native [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) for SVG or PDF export.

**Example** `let val f = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0]) val c = Tensor.fromList TensorDtype.f64 ([3], [0.8, 0.5, 0.2]) val sc = toDraw (FontBook.default ()) (coherencePlot defaultOpts {freqs = f, coherence = c, threshold = NONE, logX = false, label = NONE}) in #widthPt sc > 0.0 end`

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : FontBook.t * {dpi : real} -> Plot.figure -> Image.t
```

`toImage (book, cfg) fig` compiles `fig` and rasterizes it at `#dpi cfg` into a pure native [`Image.t`](../../image/sig/IMAGE.md#type-t) for PNG export.

**Example** `let val f = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0]) val c = Tensor.fromList TensorDtype.f64 ([3], [0.8, 0.5, 0.2]) val img = toImage (FontBook.default (), {dpi = 72.0}) (coherencePlot defaultOpts {freqs = f, coherence = c, threshold = NONE, logX = false, label = NONE}) in Image.width img > 0 andalso Image.height img > 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toimage.dpi"></a>`dpi` | `real` |  |

---

<sub>Generated by runedoc from lib/fft/plot/fft\_plot\_sig.sml; do not edit.</sub>
