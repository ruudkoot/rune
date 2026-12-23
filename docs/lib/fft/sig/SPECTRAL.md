# signature SPECTRAL

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPECTRAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/fft/spectral\_sig.sml](../../../../lib/fft/spectral_sig.sml) |

## Synopsis

```sml
signature SPECTRAL
structure Spectral :> SPECTRAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Spectral`](../str/Spectral.md) | Spectral estimation ([`periodogram`](#val-periodogram), [`welch`](#val-welch), [`csd`](#val-csd), [`coherence`](#val-coherence), [`tfestimate`](#val-tfestimate), [`multitaperPsd`](#val-multitaperpsd)), unevenly sampled periodograms ([`lombScargle`](#val-lombscargle), [`lombScargleFast`](#val-lombscarglefast), [`lombScargleFap`](#val-lombscarglefap)), analytic signals ([`hilbert`](#val-hilbert), [`envelope`](#val-envelope), [`instantaneousFreq`](#val-instantaneousfreq)), cepstral and phase tools ([`realCepstrum`](#val-realcepstrum), [`complexCepstrum`](#val-complexcepstrum), [`minimumPhase`](#val-minimumphase), [`unwrap`](#val-unwrap), [`groupDelay`](#val-groupdelay), [`resample`](#val-resample)), and spectral descriptors ([`spectralCentroid`](#val-spectralcentroid), [`spectralBandwidth`](#val-spectralbandwidth), [`spectralRolloff`](#val-spectralrolloff), [`spectralFlatness`](#val-spectralflatness), [`spectralEntropy`](#val-spectralentropy)). | [lib/fft/spectral.sml](../../../../lib/fft/spectral.sml) |

Spectral estimation ([`periodogram`](#val-periodogram), [`welch`](#val-welch), [`csd`](#val-csd), [`coherence`](#val-coherence), [`tfestimate`](#val-tfestimate),
[`multitaperPsd`](#val-multitaperpsd)), unevenly sampled periodograms ([`lombScargle`](#val-lombscargle),
[`lombScargleFast`](#val-lombscarglefast), [`lombScargleFap`](#val-lombscarglefap)), analytic signals ([`hilbert`](#val-hilbert), [`envelope`](#val-envelope),
[`instantaneousFreq`](#val-instantaneousfreq)), cepstral and phase tools ([`realCepstrum`](#val-realcepstrum),
[`complexCepstrum`](#val-complexcepstrum), [`minimumPhase`](#val-minimumphase), [`unwrap`](#val-unwrap), [`groupDelay`](#val-groupdelay), [`resample`](#val-resample)), and
spectral descriptors ([`spectralCentroid`](#val-spectralcentroid), [`spectralBandwidth`](#val-spectralbandwidth),
[`spectralRolloff`](#val-spectralrolloff), [`spectralFlatness`](#val-spectralflatness), [`spectralEntropy`](#val-spectralentropy)).

**Equivalents** `scipy.signal.periodogram`, `scipy.signal.welch`,
`scipy.signal.csd`, `scipy.signal.coherence`, `scipy.signal.lombscargle`,
`scipy.signal.hilbert`, `scipy.signal.minimum_phase`,
`scipy.signal.group_delay`, `scipy.signal.resample`, `numpy.unwrap`,
`nitime`, and `librosa.feature`.

## Contents

[Periodogram, Welch, CSD, Coherence &amp; Transfer Function](#periodogram-welch-csd-coherence--transfer-function) &middot;
[Thomson Multitaper Spectral Estimation](#thomson-multitaper-spectral-estimation) &middot;
[Lomb-Scargle Unevenly Sampled Periodogram](#lomb-scargle-unevenly-sampled-periodogram) &middot;
[Analytic Signals, Cepstrum, Phase &amp; Resampling](#analytic-signals-cepstrum-phase--resampling) &middot;
[Spectral Descriptors](#spectral-descriptors)

## Interface

<pre>
signature SPECTRAL =
sig
  datatype <a href="#type-psd_scaling">psd_scaling</a> =
      <a href="#con-density">Density</a>
    | <a href="#con-spectrum">Spectrum</a>
  datatype <a href="#type-detrend_mode">detrend_mode</a> =
      <a href="#con-detrendnone">DetrendNone</a>
    | <a href="#con-detrendconstant">DetrendConstant</a>
    | <a href="#con-detrendlinear">DetrendLinear</a>
  datatype <a href="#type-avg_mode">avg_mode</a> =
      <a href="#con-avgmean">AvgMean</a>
    | <a href="#con-avgmedian">AvgMedian</a>
  datatype <a href="#type-mt_weighting">mt_weighting</a> =
      <a href="#con-mtuniform">MtUniform</a>
    | <a href="#con-mtadaptive">MtAdaptive</a>
  datatype <a href="#type-tf_estimator">tf_estimator</a> =
      <a href="#con-h1">H1</a>
    | <a href="#con-h2">H2</a>
  datatype <a href="#type-min_phase_method">min_phase_method</a> =
      <a href="#con-homomorphic">Homomorphic</a>
    | <a href="#con-hilbert">Hilbert</a>
  type <a href="#type-periodogram_opts">periodogram_opts</a> = {
    <a href="#fld-periodogram_opts.fs">fs</a> : real,
    <a href="#fld-periodogram_opts.window">window</a> : SpectralWindow.window_kind,
    <a href="#fld-periodogram_opts.windowsym">windowSym</a> : SpectralWindow.symmetry,
    <a href="#fld-periodogram_opts.nfft">nfft</a> : int option,
    <a href="#fld-periodogram_opts.detrend">detrend</a> : detrend_mode,
    <a href="#fld-periodogram_opts.onesided">onesided</a> : bool,
    <a href="#fld-periodogram_opts.scaling">scaling</a> : psd_scaling,
    <a href="#fld-periodogram_opts.axis">axis</a> : int,
    <a href="#fld-periodogram_opts.limits">limits</a> : FftError.limits
  }
  type <a href="#type-welch_opts">welch_opts</a> = {
    <a href="#fld-welch_opts.fs">fs</a> : real,
    <a href="#fld-welch_opts.window">window</a> : SpectralWindow.window_kind,
    <a href="#fld-welch_opts.windowsym">windowSym</a> : SpectralWindow.symmetry,
    <a href="#fld-welch_opts.nperseg">nperseg</a> : int option,
    <a href="#fld-welch_opts.noverlap">noverlap</a> : int option,
    <a href="#fld-welch_opts.nfft">nfft</a> : int option,
    <a href="#fld-welch_opts.detrend">detrend</a> : detrend_mode,
    <a href="#fld-welch_opts.onesided">onesided</a> : bool,
    <a href="#fld-welch_opts.scaling">scaling</a> : psd_scaling,
    <a href="#fld-welch_opts.average">average</a> : avg_mode,
    <a href="#fld-welch_opts.cialpha">ciAlpha</a> : real option,
    <a href="#fld-welch_opts.axis">axis</a> : int,
    <a href="#fld-welch_opts.limits">limits</a> : FftError.limits
  }
  type <a href="#type-csd_opts">csd_opts</a> = {
    <a href="#fld-csd_opts.fs">fs</a> : real,
    <a href="#fld-csd_opts.window">window</a> : SpectralWindow.window_kind,
    <a href="#fld-csd_opts.windowsym">windowSym</a> : SpectralWindow.symmetry,
    <a href="#fld-csd_opts.nperseg">nperseg</a> : int option,
    <a href="#fld-csd_opts.noverlap">noverlap</a> : int option,
    <a href="#fld-csd_opts.nfft">nfft</a> : int option,
    <a href="#fld-csd_opts.detrend">detrend</a> : detrend_mode,
    <a href="#fld-csd_opts.onesided">onesided</a> : bool,
    <a href="#fld-csd_opts.scaling">scaling</a> : psd_scaling,
    <a href="#fld-csd_opts.average">average</a> : avg_mode,
    <a href="#fld-csd_opts.axis">axis</a> : int,
    <a href="#fld-csd_opts.limits">limits</a> : FftError.limits
  }
  type <a href="#type-multitaper_opts">multitaper_opts</a> = {
    <a href="#fld-multitaper_opts.fs">fs</a> : real,
    <a href="#fld-multitaper_opts.nw">nw</a> : real,
    <a href="#fld-multitaper_opts.kmax">kmax</a> : int option,
    <a href="#fld-multitaper_opts.nfft">nfft</a> : int option,
    <a href="#fld-multitaper_opts.detrend">detrend</a> : detrend_mode,
    <a href="#fld-multitaper_opts.onesided">onesided</a> : bool,
    <a href="#fld-multitaper_opts.scaling">scaling</a> : psd_scaling,
    <a href="#fld-multitaper_opts.weighting">weighting</a> : mt_weighting,
    <a href="#fld-multitaper_opts.computeftest">computeFTest</a> : bool,
    <a href="#fld-multitaper_opts.axis">axis</a> : int,
    <a href="#fld-multitaper_opts.limits">limits</a> : FftError.limits
  }
  type <a href="#type-lomb_scargle_opts">lomb_scargle_opts</a> = {
    <a href="#fld-lomb_scargle_opts.precenter">precenter</a> : bool,
    <a href="#fld-lomb_scargle_opts.fitmean">fitMean</a> : bool,
    <a href="#fld-lomb_scargle_opts.normalize">normalize</a> : bool,
    <a href="#fld-lomb_scargle_opts.limits">limits</a> : FftError.limits
  }
  type <a href="#type-lomb_scargle_fast_opts">lomb_scargle_fast_opts</a> = {
    <a href="#fld-lomb_scargle_fast_opts.precenter">precenter</a> : bool,
    <a href="#fld-lomb_scargle_fast_opts.fitmean">fitMean</a> : bool,
    <a href="#fld-lomb_scargle_fast_opts.normalize">normalize</a> : bool,
    <a href="#fld-lomb_scargle_fast_opts.oversampling">oversampling</a> : int,
    <a href="#fld-lomb_scargle_fast_opts.macc">macc</a> : int,
    <a href="#fld-lomb_scargle_fast_opts.limits">limits</a> : FftError.limits
  }
  val <a href="#val-defaultperiodogramopts">defaultPeriodogramOpts</a> : periodogram_opts
  val <a href="#val-defaultwelchopts">defaultWelchOpts</a> : welch_opts
  val <a href="#val-defaultcsdopts">defaultCsdOpts</a> : csd_opts
  val <a href="#val-defaultmultitaperopts">defaultMultitaperOpts</a> : multitaper_opts
  val <a href="#val-defaultlombscargleopts">defaultLombScargleOpts</a> : lomb_scargle_opts
  val <a href="#val-defaultlombscarglefastopts">defaultLombScargleFastOpts</a> : lomb_scargle_fast_opts
  val <a href="#val-periodogram">periodogram</a> : periodogram_opts -&gt; Tensor.f64 -&gt; {<a href="#fld-periodogram.freqs">freqs</a> : Tensor.f64, <a href="#fld-periodogram.psd">psd</a> : Tensor.f64}
  val <a href="#val-welch">welch</a> : welch_opts -&gt; Tensor.f64 -&gt; {
    <a href="#fld-welch.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-welch.psd">psd</a> : Tensor.f64,
    <a href="#fld-welch.cilow">ciLow</a> : Tensor.f64 option,
    <a href="#fld-welch.cihigh">ciHigh</a> : Tensor.f64 option
  }
  val <a href="#val-csd">csd</a> : csd_opts -&gt; Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-csd.freqs">freqs</a> : Tensor.f64, <a href="#fld-csd.csd">csd</a> : Tensor.c128}
  val <a href="#val-coherence">coherence</a> : csd_opts -&gt; Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-coherence.freqs">freqs</a> : Tensor.f64, <a href="#fld-coherence.coherence">coherence</a> : Tensor.f64}
  val <a href="#val-tfestimate">tfestimate</a> : tf_estimator -&gt; csd_opts -&gt; Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-tfestimate.freqs">freqs</a> : Tensor.f64, <a href="#fld-tfestimate.h">h</a> : Tensor.c128}
  val <a href="#val-multitaperpsd">multitaperPsd</a> : multitaper_opts -&gt; Tensor.f64 -&gt; {
    <a href="#fld-multitaperpsd.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-multitaperpsd.psd">psd</a> : Tensor.f64,
    <a href="#fld-multitaperpsd.ftest">fTest</a> : Tensor.f64 option
  }
  val <a href="#val-lombscargle">lombScargle</a> : lomb_scargle_opts -&gt; {
    <a href="#fld-lombscargle.times">times</a> : Tensor.f64,
    <a href="#fld-lombscargle.values">values</a> : Tensor.f64,
    <a href="#fld-lombscargle.freqs">freqs</a> : Tensor.f64
  } -&gt; Tensor.f64
  val <a href="#val-lombscarglefast">lombScargleFast</a> : lomb_scargle_fast_opts -&gt; {
    <a href="#fld-lombscarglefast.times">times</a> : Tensor.f64,
    <a href="#fld-lombscarglefast.values">values</a> : Tensor.f64,
    <a href="#fld-lombscarglefast.freqs">freqs</a> : Tensor.f64
  } -&gt; Tensor.f64
  val <a href="#val-lombscarglefap">lombScargleFap</a> : {
    <a href="#fld-lombscarglefap.power">power</a> : real,
    <a href="#fld-lombscarglefap.nsamples">nSamples</a> : int,
    <a href="#fld-lombscarglefap.maxfreq">maxFreq</a> : real,
    <a href="#fld-lombscarglefap.timesvar">timesVar</a> : real,
    <a href="#fld-lombscarglefap.fitmean">fitMean</a> : bool
  } -&gt; real
  val <a href="#val-hilbert">hilbert</a> : {<a href="#fld-hilbert.n">n</a> : int option, <a href="#fld-hilbert.axis">axis</a> : int, <a href="#fld-hilbert.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-envelope">envelope</a> : {<a href="#fld-envelope.n">n</a> : int option, <a href="#fld-envelope.axis">axis</a> : int, <a href="#fld-envelope.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-instantaneousfreq">instantaneousFreq</a> : {<a href="#fld-instantaneousfreq.fs">fs</a> : real, <a href="#fld-instantaneousfreq.n">n</a> : int option, <a href="#fld-instantaneousfreq.axis">axis</a> : int, <a href="#fld-instantaneousfreq.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-realcepstrum">realCepstrum</a> : {<a href="#fld-realcepstrum.n">n</a> : int option, <a href="#fld-realcepstrum.axis">axis</a> : int, <a href="#fld-realcepstrum.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-complexcepstrum">complexCepstrum</a> : {<a href="#fld-complexcepstrum.n">n</a> : int option, <a href="#fld-complexcepstrum.axis">axis</a> : int, <a href="#fld-complexcepstrum.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cepstrum : Tensor.f64, delay : int}
  val <a href="#val-minimumphase">minimumPhase</a> : {<a href="#fld-minimumphase.method">method</a> : min_phase_method, <a href="#fld-minimumphase.nfft">nfft</a> : int option, <a href="#fld-minimumphase.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-unwrap">unwrap</a> : {<a href="#fld-unwrap.discont">discont</a> : real option, <a href="#fld-unwrap.period">period</a> : real, <a href="#fld-unwrap.axis">axis</a> : int} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-groupdelay">groupDelay</a> : {
    <a href="#fld-groupdelay.b">b</a> : Tensor.f64,
    <a href="#fld-groupdelay.a">a</a> : Tensor.f64,
    <a href="#fld-groupdelay.freqs">freqs</a> : Tensor.f64 option,
    <a href="#fld-groupdelay.nfreqs">nFreqs</a> : int,
    <a href="#fld-groupdelay.whole">whole</a> : bool,
    <a href="#fld-groupdelay.fs">fs</a> : real
  } -&gt; {freqs : Tensor.f64, delay : Tensor.f64}
  val <a href="#val-resample">resample</a> : {
    <a href="#fld-resample.num">num</a> : int,
    <a href="#fld-resample.axis">axis</a> : int,
    <a href="#fld-resample.window">window</a> : SpectralWindow.window_kind option,
    <a href="#fld-resample.limits">limits</a> : FftError.limits
  } -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-resamplec128">resampleC128</a> : {
    <a href="#fld-resamplec128.num">num</a> : int,
    <a href="#fld-resamplec128.axis">axis</a> : int,
    <a href="#fld-resamplec128.window">window</a> : SpectralWindow.window_kind option,
    <a href="#fld-resamplec128.limits">limits</a> : FftError.limits
  } -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-spectralcentroid">spectralCentroid</a> : {<a href="#fld-spectralcentroid.freqs">freqs</a> : Tensor.f64, <a href="#fld-spectralcentroid.axis">axis</a> : int} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-spectralbandwidth">spectralBandwidth</a> : {
    <a href="#fld-spectralbandwidth.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-spectralbandwidth.centroid">centroid</a> : Tensor.f64 option,
    <a href="#fld-spectralbandwidth.p">p</a> : real,
    <a href="#fld-spectralbandwidth.axis">axis</a> : int
  } -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-spectralrolloff">spectralRolloff</a> : {<a href="#fld-spectralrolloff.freqs">freqs</a> : Tensor.f64, <a href="#fld-spectralrolloff.rollpercent">rollPercent</a> : real, <a href="#fld-spectralrolloff.axis">axis</a> : int} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-spectralflatness">spectralFlatness</a> : {<a href="#fld-spectralflatness.amin">amin</a> : real, <a href="#fld-spectralflatness.power">power</a> : real, <a href="#fld-spectralflatness.axis">axis</a> : int} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-spectralentropy">spectralEntropy</a> : {
    <a href="#fld-spectralentropy.base">base</a> : real option,
    <a href="#fld-spectralentropy.normalize">normalize</a> : bool,
    <a href="#fld-spectralentropy.amin">amin</a> : real,
    <a href="#fld-spectralentropy.axis">axis</a> : int
  } -&gt; Tensor.f64 -&gt; Tensor.f64
end
</pre>

### <a name="type-psd_scaling"></a>`psd_scaling`

```sml
datatype psd_scaling =
    Density
  | Spectrum
```

Output scaling convention for power and cross-spectral density estimates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-density"></a>`Density` |  | Power spectral density normalized by `fs * sum(w^2)` (`V^2 / Hz`). |
| <a name="con-spectrum"></a>`Spectrum` |  | Power spectrum normalized by `(sum w)^2` (`V^2`). |

### <a name="type-detrend_mode"></a>`detrend_mode`

```sml
datatype detrend_mode =
    DetrendNone
  | DetrendConstant
  | DetrendLinear
```

Per-segment trend removal mode applied before windowing and FFT.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-detrendnone"></a>`DetrendNone` |  | Leave each segment unmodified. |
| <a name="con-detrendconstant"></a>`DetrendConstant` |  | Subtract the arithmetic mean of each segment. |
| <a name="con-detrendlinear"></a>`DetrendLinear` |  | Subtract the ordinary least-squares linear trend of each segment. |

### <a name="type-avg_mode"></a>`avg_mode`

```sml
datatype avg_mode =
    AvgMean
  | AvgMedian
```

Segment averaging strategy for Welch PSD and cross-spectral estimation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-avgmean"></a>`AvgMean` |  | Arithmetic mean across segments (standard Welch estimator). |
| <a name="con-avgmedian"></a>`AvgMedian` |  | Sample median across segments divided by the Rayleigh median bias factor. |

### <a name="type-mt_weighting"></a>`mt_weighting`

```sml
datatype mt_weighting =
    MtUniform
  | MtAdaptive
```

Taper weighting strategy for Thomson multitaper spectral estimation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mtuniform"></a>`MtUniform` |  | Concentration-ratio weighted average `sum(lambda_k * S_k) / sum(lambda_k)`. |
| <a name="con-mtadaptive"></a>`MtAdaptive` |  | Thomson iterative adaptive weighting balancing bias and broadband leakage. |

### <a name="type-tf_estimator"></a>`tf_estimator`

```sml
datatype tf_estimator =
    H1
  | H2
```

Transfer function estimator variant for [`tfestimate`](#val-tfestimate).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-h1"></a>`H1` |  | `Pxy / Pxx`, unbiased in the presence of output measurement noise. |
| <a name="con-h2"></a>`H2` |  | `Pyy / Pyx`, unbiased in the presence of input measurement noise. |

### <a name="type-min_phase_method"></a>`min_phase_method`

```sml
datatype min_phase_method =
    Homomorphic
  | Hilbert
```

Minimum-phase conversion algorithm selector for [`minimumPhase`](#val-minimumphase).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-homomorphic"></a>`Homomorphic` |  | Homomorphic complex-cepstrum folding (matching `scipy.signal.minimum_phase`). |
| <a name="con-hilbert"></a>`Hilbert` |  | Damera-Venkata modified discrete Hilbert transform on log magnitude. |

### <a name="type-periodogram_opts"></a>`periodogram_opts`

```sml
type periodogram_opts = {
  fs : real,
  window : SpectralWindow.window_kind,
  windowSym : SpectralWindow.symmetry,
  nfft : int option,
  detrend : detrend_mode,
  onesided : bool,
  scaling : psd_scaling,
  axis : int,
  limits : FftError.limits
}
```

Configuration for single-segment [`periodogram`](#val-periodogram).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-periodogram_opts.fs"></a>`fs` | `real` |  |
| <a name="fld-periodogram_opts.window"></a>`window` | `SpectralWindow.window_kind` |  |
| <a name="fld-periodogram_opts.windowsym"></a>`windowSym` | `SpectralWindow.symmetry` |  |
| <a name="fld-periodogram_opts.nfft"></a>`nfft` | `int option` |  |
| <a name="fld-periodogram_opts.detrend"></a>`detrend` | `detrend_mode` |  |
| <a name="fld-periodogram_opts.onesided"></a>`onesided` | `bool` |  |
| <a name="fld-periodogram_opts.scaling"></a>`scaling` | `psd_scaling` |  |
| <a name="fld-periodogram_opts.axis"></a>`axis` | `int` |  |
| <a name="fld-periodogram_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-welch_opts"></a>`welch_opts`

```sml
type welch_opts = {
  fs : real,
  window : SpectralWindow.window_kind,
  windowSym : SpectralWindow.symmetry,
  nperseg : int option,
  noverlap : int option,
  nfft : int option,
  detrend : detrend_mode,
  onesided : bool,
  scaling : psd_scaling,
  average : avg_mode,
  ciAlpha : real option,
  axis : int,
  limits : FftError.limits
}
```

Configuration for Welch PSD estimation ([`welch`](#val-welch)) including optional chi-square confidence intervals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-welch_opts.fs"></a>`fs` | `real` |  |
| <a name="fld-welch_opts.window"></a>`window` | `SpectralWindow.window_kind` |  |
| <a name="fld-welch_opts.windowsym"></a>`windowSym` | `SpectralWindow.symmetry` |  |
| <a name="fld-welch_opts.nperseg"></a>`nperseg` | `int option` |  |
| <a name="fld-welch_opts.noverlap"></a>`noverlap` | `int option` |  |
| <a name="fld-welch_opts.nfft"></a>`nfft` | `int option` |  |
| <a name="fld-welch_opts.detrend"></a>`detrend` | `detrend_mode` |  |
| <a name="fld-welch_opts.onesided"></a>`onesided` | `bool` |  |
| <a name="fld-welch_opts.scaling"></a>`scaling` | `psd_scaling` |  |
| <a name="fld-welch_opts.average"></a>`average` | `avg_mode` |  |
| <a name="fld-welch_opts.cialpha"></a>`ciAlpha` | `real option` |  |
| <a name="fld-welch_opts.axis"></a>`axis` | `int` |  |
| <a name="fld-welch_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-csd_opts"></a>`csd_opts`

```sml
type csd_opts = {
  fs : real,
  window : SpectralWindow.window_kind,
  windowSym : SpectralWindow.symmetry,
  nperseg : int option,
  noverlap : int option,
  nfft : int option,
  detrend : detrend_mode,
  onesided : bool,
  scaling : psd_scaling,
  average : avg_mode,
  axis : int,
  limits : FftError.limits
}
```

Configuration for [`csd`](#val-csd), [`coherence`](#val-coherence), and [`tfestimate`](#val-tfestimate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csd_opts.fs"></a>`fs` | `real` |  |
| <a name="fld-csd_opts.window"></a>`window` | `SpectralWindow.window_kind` |  |
| <a name="fld-csd_opts.windowsym"></a>`windowSym` | `SpectralWindow.symmetry` |  |
| <a name="fld-csd_opts.nperseg"></a>`nperseg` | `int option` |  |
| <a name="fld-csd_opts.noverlap"></a>`noverlap` | `int option` |  |
| <a name="fld-csd_opts.nfft"></a>`nfft` | `int option` |  |
| <a name="fld-csd_opts.detrend"></a>`detrend` | `detrend_mode` |  |
| <a name="fld-csd_opts.onesided"></a>`onesided` | `bool` |  |
| <a name="fld-csd_opts.scaling"></a>`scaling` | `psd_scaling` |  |
| <a name="fld-csd_opts.average"></a>`average` | `avg_mode` |  |
| <a name="fld-csd_opts.axis"></a>`axis` | `int` |  |
| <a name="fld-csd_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-multitaper_opts"></a>`multitaper_opts`

```sml
type multitaper_opts = {
  fs : real,
  nw : real,
  kmax : int option,
  nfft : int option,
  detrend : detrend_mode,
  onesided : bool,
  scaling : psd_scaling,
  weighting : mt_weighting,
  computeFTest : bool,
  axis : int,
  limits : FftError.limits
}
```

Configuration for Thomson multitaper PSD estimation ([`multitaperPsd`](#val-multitaperpsd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multitaper_opts.fs"></a>`fs` | `real` |  |
| <a name="fld-multitaper_opts.nw"></a>`nw` | `real` |  |
| <a name="fld-multitaper_opts.kmax"></a>`kmax` | `int option` |  |
| <a name="fld-multitaper_opts.nfft"></a>`nfft` | `int option` |  |
| <a name="fld-multitaper_opts.detrend"></a>`detrend` | `detrend_mode` |  |
| <a name="fld-multitaper_opts.onesided"></a>`onesided` | `bool` |  |
| <a name="fld-multitaper_opts.scaling"></a>`scaling` | `psd_scaling` |  |
| <a name="fld-multitaper_opts.weighting"></a>`weighting` | `mt_weighting` |  |
| <a name="fld-multitaper_opts.computeftest"></a>`computeFTest` | `bool` |  |
| <a name="fld-multitaper_opts.axis"></a>`axis` | `int` |  |
| <a name="fld-multitaper_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-lomb_scargle_opts"></a>`lomb_scargle_opts`

```sml
type lomb_scargle_opts = {
  precenter : bool,
  fitMean : bool,
  normalize : bool,
  limits : FftError.limits
}
```

Configuration for exact O(N \* M) Lomb-Scargle periodogram ([`lombScargle`](#val-lombscargle)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lomb_scargle_opts.precenter"></a>`precenter` | `bool` |  |
| <a name="fld-lomb_scargle_opts.fitmean"></a>`fitMean` | `bool` |  |
| <a name="fld-lomb_scargle_opts.normalize"></a>`normalize` | `bool` |  |
| <a name="fld-lomb_scargle_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-lomb_scargle_fast_opts"></a>`lomb_scargle_fast_opts`

```sml
type lomb_scargle_fast_opts = {
  precenter : bool,
  fitMean : bool,
  normalize : bool,
  oversampling : int,
  macc : int,
  limits : FftError.limits
}
```

Configuration for Press-Rybicki O((N + M) log(N + M)) fast Lomb-Scargle ([`lombScargleFast`](#val-lombscarglefast)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lomb_scargle_fast_opts.precenter"></a>`precenter` | `bool` |  |
| <a name="fld-lomb_scargle_fast_opts.fitmean"></a>`fitMean` | `bool` |  |
| <a name="fld-lomb_scargle_fast_opts.normalize"></a>`normalize` | `bool` |  |
| <a name="fld-lomb_scargle_fast_opts.oversampling"></a>`oversampling` | `int` |  |
| <a name="fld-lomb_scargle_fast_opts.macc"></a>`macc` | `int` |  |
| <a name="fld-lomb_scargle_fast_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-defaultperiodogramopts"></a>`defaultPeriodogramOpts`

```sml
val defaultPeriodogramOpts : periodogram_opts
```

Default [`periodogram`](#val-periodogram) options (`fs = 1.0`, `Boxcar`, `Periodic`, [`DetrendConstant`](#con-detrendconstant), `onesided = true`, [`Density`](#con-density)).

**Example** `Real.== (#fs defaultPeriodogramOpts, 1.0) andalso #onesided defaultPeriodogramOpts`

### <a name="val-defaultwelchopts"></a>`defaultWelchOpts`

```sml
val defaultWelchOpts : welch_opts
```

Default [`welch`](#val-welch) options (`fs = 1.0`, `Hann`, `Periodic`, [`DetrendConstant`](#con-detrendconstant), `onesided = true`, [`Density`](#con-density), [`AvgMean`](#con-avgmean), `ciAlpha = NONE`).

**Example** `Real.== (#fs defaultWelchOpts, 1.0) andalso #axis defaultWelchOpts = ~1`

### <a name="val-defaultcsdopts"></a>`defaultCsdOpts`

```sml
val defaultCsdOpts : csd_opts
```

Default [`csd`](#val-csd), [`coherence`](#val-coherence), and [`tfestimate`](#val-tfestimate) options (`fs = 1.0`, `Hann`, `Periodic`, [`DetrendConstant`](#con-detrendconstant), `onesided = true`, [`Density`](#con-density), [`AvgMean`](#con-avgmean)).

**Example** `#average defaultCsdOpts = AvgMean`

### <a name="val-defaultmultitaperopts"></a>`defaultMultitaperOpts`

```sml
val defaultMultitaperOpts : multitaper_opts
```

Default Thomson multitaper options (`fs = 1.0`, `nw = 4.0`, [`DetrendConstant`](#con-detrendconstant), [`MtAdaptive`](#con-mtadaptive), `computeFTest = false`).

**Example** `Real.== (#nw defaultMultitaperOpts, 4.0)`

### <a name="val-defaultlombscargleopts"></a>`defaultLombScargleOpts`

```sml
val defaultLombScargleOpts : lomb_scargle_opts
```

Default exact Lomb-Scargle options (`precenter = true`, `fitMean = false`, `normalize = false`).

**Example** `#precenter defaultLombScargleOpts andalso not (#fitMean defaultLombScargleOpts)`

### <a name="val-defaultlombscarglefastopts"></a>`defaultLombScargleFastOpts`

```sml
val defaultLombScargleFastOpts : lomb_scargle_fast_opts
```

Default Press-Rybicki fast Lomb-Scargle options (`oversampling = 16`, `macc = 8`, `precenter = true`, `fitMean = false`, `normalize = false`).

**Example** `#oversampling defaultLombScargleFastOpts = 16 andalso #macc defaultLombScargleFastOpts = 8`

## Periodogram, Welch, CSD, Coherence &amp; Transfer Function

### <a name="val-periodogram"></a>`periodogram`

```sml
val periodogram : periodogram_opts -> Tensor.f64 -> {freqs : Tensor.f64, psd : Tensor.f64}
```

`periodogram opts x` estimates the power spectral density or power spectrum along `axis` of `x`.

**Equivalents** `scipy.signal.periodogram`, `stats::spec.pgram`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (#psd (periodogram defaultPeriodogramOpts (Tensor.ones TensorDtype.f64 [16]))) = [9]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-periodogram.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-periodogram.psd"></a>`psd` | `Tensor.f64` |  |

### <a name="val-welch"></a>`welch`

```sml
val welch : welch_opts -> Tensor.f64 -> {
  freqs : Tensor.f64,
  psd : Tensor.f64,
  ciLow : Tensor.f64 option,
  ciHigh : Tensor.f64 option
}
```

`welch opts x` estimates the PSD along `axis` via Welch's overlapped segment averaging.

Optionally computes chi-square confidence intervals `(ciLow, ciHigh)` when `ciAlpha` is `SOME alpha`.

**Equivalents** `scipy.signal.welch`, `DSP.jl` `welch_pgram`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (#psd (welch defaultWelchOpts (Tensor.ones TensorDtype.f64 [64]))) = [33]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-welch.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-welch.psd"></a>`psd` | `Tensor.f64` |  |
| <a name="fld-welch.cilow"></a>`ciLow` | `Tensor.f64 option` |  |
| <a name="fld-welch.cihigh"></a>`ciHigh` | `Tensor.f64 option` |  |

### <a name="val-csd"></a>`csd`

```sml
val csd : csd_opts -> Tensor.f64 * Tensor.f64 -> {freqs : Tensor.f64, csd : Tensor.c128}
```

`csd opts (x, y)` estimates the cross-spectral density `Pxy = conj(X) * Y` along `axis` using Welch's averaged periodogram.

**Equivalents** `scipy.signal.csd`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csd.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-csd.csd"></a>`csd` | `Tensor.c128` |  |

### <a name="val-coherence"></a>`coherence`

```sml
val coherence : csd_opts -> Tensor.f64 * Tensor.f64 -> {freqs : Tensor.f64, coherence : Tensor.f64}
```

`coherence opts (x, y)` estimates the magnitude-squared coherence `|Pxy|^2 / (Pxx * Pyy)` in `[0, 1]` along `axis`.

**Equivalents** `scipy.signal.coherence`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coherence.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-coherence.coherence"></a>`coherence` | `Tensor.f64` |  |

### <a name="val-tfestimate"></a>`tfestimate`

```sml
val tfestimate : tf_estimator -> csd_opts -> Tensor.f64 * Tensor.f64 -> {freqs : Tensor.f64, h : Tensor.c128}
```

`tfestimate est opts (x, y)` estimates the empirical frequency response function (`H1 = Pxy / Pxx` or `H2 = Pyy / Pyx`) from input `x` to output `y`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tfestimate.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-tfestimate.h"></a>`h` | `Tensor.c128` |  |

## Thomson Multitaper Spectral Estimation

### <a name="val-multitaperpsd"></a>`multitaperPsd`

```sml
val multitaperPsd : multitaper_opts -> Tensor.f64 -> {
  freqs : Tensor.f64,
  psd : Tensor.f64,
  fTest : Tensor.f64 option
}
```

`multitaperPsd opts x` computes Thomson's DPSS multitaper PSD along `axis`, with optional harmonic F-test line-component statistic.

**Equivalents** `nitime.algorithms.spectral.multi_taper_psd`, `multitaper::spec.mtm`, `DSP.jl` `mt_pgram`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multitaperpsd.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-multitaperpsd.psd"></a>`psd` | `Tensor.f64` |  |
| <a name="fld-multitaperpsd.ftest"></a>`fTest` | `Tensor.f64 option` |  |

## Lomb-Scargle Unevenly Sampled Periodogram

### <a name="val-lombscargle"></a>`lombScargle`

```sml
val lombScargle : lomb_scargle_opts -> {
  times : Tensor.f64,
  values : Tensor.f64,
  freqs : Tensor.f64
} -> Tensor.f64
```

`lombScargle opts {times, values, freqs}` evaluates the exact O(N \* M) Lomb-Scargle periodogram at angular frequencies `freqs`.

Supports precentering, Zechmeister-Kurster floating-mean fitting (`fitMean`), and variance normalization.

**Equivalents** `scipy.signal.lombscargle`, `astropy.timeseries.LombScargle`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lombscargle.times"></a>`times` | `Tensor.f64` |  |
| <a name="fld-lombscargle.values"></a>`values` | `Tensor.f64` |  |
| <a name="fld-lombscargle.freqs"></a>`freqs` | `Tensor.f64` |  |

### <a name="val-lombscarglefast"></a>`lombScargleFast`

```sml
val lombScargleFast : lomb_scargle_fast_opts -> {
  times : Tensor.f64,
  values : Tensor.f64,
  freqs : Tensor.f64
} -> Tensor.f64
```

`lombScargleFast opts {times, values, freqs}` evaluates the O((N + M) log(N + M)) Press-Rybicki fast Lomb-Scargle periodogram.

Uses Lagrange extirpolation onto an oversampled RFFT grid followed by spectral interpolation at angular frequencies `freqs`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lombscarglefast.times"></a>`times` | `Tensor.f64` |  |
| <a name="fld-lombscarglefast.values"></a>`values` | `Tensor.f64` |  |
| <a name="fld-lombscarglefast.freqs"></a>`freqs` | `Tensor.f64` |  |

### <a name="val-lombscarglefap"></a>`lombScargleFap`

```sml
val lombScargleFap : {
  power : real,
  nSamples : int,
  maxFreq : real,
  timesVar : real,
  fitMean : bool
} -> real
```

`lombScargleFap {power, nSamples, maxFreq, timesVar, fitMean}` computes Baluev's false-alarm probability upper bound for normalized `power`.

`maxFreq` is the maximum angular frequency searched (rad per unit time) and `timesVar` is the sample variance of the observation times.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `let val f = lombScargleFap {power = 0.8, nSamples = 64, maxFreq = 10.0, timesVar = 4.0, fitMean = true} in f > 0.0 andalso f < 1.0e~6 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lombscarglefap.power"></a>`power` | `real` |  |
| <a name="fld-lombscarglefap.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-lombscarglefap.maxfreq"></a>`maxFreq` | `real` |  |
| <a name="fld-lombscarglefap.timesvar"></a>`timesVar` | `real` |  |
| <a name="fld-lombscarglefap.fitmean"></a>`fitMean` | `bool` |  |

## Analytic Signals, Cepstrum, Phase &amp; Resampling

### <a name="val-hilbert"></a>`hilbert`

```sml
val hilbert : {n : int option, axis : int, limits : FftError.limits} -> Tensor.f64 -> Tensor.c128
```

`hilbert opts x` computes the analytic signal `x + i * H{x}` along `axis` of real tensor `x`.

**Equivalents** `scipy.signal.hilbert`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (hilbert {n = NONE, axis = ~1, limits = FftError.defaultLimits} (Tensor.ones TensorDtype.f64 [8])) = [8]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbert.n"></a>`n` | `int option` |  |
| <a name="fld-hilbert.axis"></a>`axis` | `int` |  |
| <a name="fld-hilbert.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-envelope"></a>`envelope`

```sml
val envelope : {n : int option, axis : int, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64
```

`envelope opts x` computes the instantaneous amplitude envelope `|hilbert opts x|` along `axis`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-envelope.n"></a>`n` | `int option` |  |
| <a name="fld-envelope.axis"></a>`axis` | `int` |  |
| <a name="fld-envelope.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-instantaneousfreq"></a>`instantaneousFreq`

```sml
val instantaneousFreq : {fs : real, n : int option, axis : int, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64
```

`instantaneousFreq opts x` computes the forward-difference instantaneous frequency in Hz (`n - 1` samples along `axis`) from the unwrapped analytic phase.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-instantaneousfreq.fs"></a>`fs` | `real` |  |
| <a name="fld-instantaneousfreq.n"></a>`n` | `int option` |  |
| <a name="fld-instantaneousfreq.axis"></a>`axis` | `int` |  |
| <a name="fld-instantaneousfreq.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-realcepstrum"></a>`realCepstrum`

```sml
val realCepstrum : {n : int option, axis : int, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64
```

`realCepstrum opts x` computes the real cepstrum `Re(IFFT(ln |FFT(x)|))` along `axis`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-realcepstrum.n"></a>`n` | `int option` |  |
| <a name="fld-realcepstrum.axis"></a>`axis` | `int` |  |
| <a name="fld-realcepstrum.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-complexcepstrum"></a>`complexCepstrum`

```sml
val complexCepstrum : {n : int option, axis : int, limits : FftError.limits} -> Tensor.f64 -> {cepstrum : Tensor.f64, delay : int}
```

`complexCepstrum opts x` computes the 1-D complex cepstrum and removed integer linear-phase sample `delay`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complexcepstrum.n"></a>`n` | `int option` |  |
| <a name="fld-complexcepstrum.axis"></a>`axis` | `int` |  |
| <a name="fld-complexcepstrum.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-minimumphase"></a>`minimumPhase`

```sml
val minimumPhase : {method : min_phase_method, nfft : int option, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64
```

`minimumPhase opts h` converts a 1-D symmetric linear-phase FIR filter `h` of length `>= 3` to a causal minimum-phase filter of length `(len + 1) div 2`.

**Equivalents** `scipy.signal.minimum_phase`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minimumphase.method"></a>`method` | `min_phase_method` |  |
| <a name="fld-minimumphase.nfft"></a>`nfft` | `int option` |  |
| <a name="fld-minimumphase.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-unwrap"></a>`unwrap`

```sml
val unwrap : {discont : real option, period : real, axis : int} -> Tensor.f64 -> Tensor.f64
```

`unwrap opts p` unwraps phase discontinuities larger than `discont` (defaulting to `period / 2`) across `period` along `axis`.

**Equivalents** `numpy.unwrap`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (unwrap {discont = NONE, period = 2.0 * Math.pi, axis = ~1} (Tensor.fromList TensorDtype.f64 ([3], [0.0, ~3.0, 3.0])), Tensor.fromList TensorDtype.f64 ([3], [0.0, ~3.0, 3.0 - 2.0 * Math.pi]))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unwrap.discont"></a>`discont` | `real option` |  |
| <a name="fld-unwrap.period"></a>`period` | `real` |  |
| <a name="fld-unwrap.axis"></a>`axis` | `int` |  |

### <a name="val-groupdelay"></a>`groupDelay`

```sml
val groupDelay : {
  b : Tensor.f64,
  a : Tensor.f64,
  freqs : Tensor.f64 option,
  nFreqs : int,
  whole : bool,
  fs : real
} -> {freqs : Tensor.f64, delay : Tensor.f64}
```

`groupDelay opts` computes the group delay `-d(phase)/dw` in samples for rational filter `(b, a)` at `freqs` (or `nFreqs` uniform points).

**Equivalents** `scipy.signal.group_delay`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-groupdelay.b"></a>`b` | `Tensor.f64` |  |
| <a name="fld-groupdelay.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-groupdelay.freqs"></a>`freqs` | `Tensor.f64 option` |  |
| <a name="fld-groupdelay.nfreqs"></a>`nFreqs` | `int` |  |
| <a name="fld-groupdelay.whole"></a>`whole` | `bool` |  |
| <a name="fld-groupdelay.fs"></a>`fs` | `real` |  |

### <a name="val-resample"></a>`resample`

```sml
val resample : {
  num : int,
  axis : int,
  window : SpectralWindow.window_kind option,
  limits : FftError.limits
} -> Tensor.f64 -> Tensor.f64
```

`resample opts x` resamples real tensor `x` to `num` samples along `axis` via bandlimited Fourier interpolation with optional frequency-domain `window`.

**Equivalents** `scipy.signal.resample`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (resample {num = 12, axis = ~1, window = NONE, limits = FftError.defaultLimits} (Tensor.ones TensorDtype.f64 [8])) = [12]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resample.num"></a>`num` | `int` |  |
| <a name="fld-resample.axis"></a>`axis` | `int` |  |
| <a name="fld-resample.window"></a>`window` | `SpectralWindow.window_kind option` |  |
| <a name="fld-resample.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-resamplec128"></a>`resampleC128`

```sml
val resampleC128 : {
  num : int,
  axis : int,
  window : SpectralWindow.window_kind option,
  limits : FftError.limits
} -> Tensor.c128 -> Tensor.c128
```

`resampleC128 opts z` resamples complex tensor `z` to `num` samples along `axis` via bandlimited Fourier interpolation.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resamplec128.num"></a>`num` | `int` |  |
| <a name="fld-resamplec128.axis"></a>`axis` | `int` |  |
| <a name="fld-resamplec128.window"></a>`window` | `SpectralWindow.window_kind option` |  |
| <a name="fld-resamplec128.limits"></a>`limits` | `FftError.limits` |  |

## Spectral Descriptors

### <a name="val-spectralcentroid"></a>`spectralCentroid`

```sml
val spectralCentroid : {freqs : Tensor.f64, axis : int} -> Tensor.f64 -> Tensor.f64
```

`spectralCentroid opts s` computes the frequency-weighted centroid `sum(f_k * s_k) / sum(s_k)` along `axis`, reducing that axis.

**Equivalents** `librosa.feature.spectral_centroid`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectralcentroid.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-spectralcentroid.axis"></a>`axis` | `int` |  |

### <a name="val-spectralbandwidth"></a>`spectralBandwidth`

```sml
val spectralBandwidth : {
  freqs : Tensor.f64,
  centroid : Tensor.f64 option,
  p : real,
  axis : int
} -> Tensor.f64 -> Tensor.f64
```

`spectralBandwidth opts s` computes the `p`\-order spectral spread `(sum(s_k * |f_k - c|^p) / sum(s_k))^(1/p)` along `axis`.

**Equivalents** `librosa.feature.spectral_bandwidth`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectralbandwidth.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-spectralbandwidth.centroid"></a>`centroid` | `Tensor.f64 option` |  |
| <a name="fld-spectralbandwidth.p"></a>`p` | `real` |  |
| <a name="fld-spectralbandwidth.axis"></a>`axis` | `int` |  |

### <a name="val-spectralrolloff"></a>`spectralRolloff`

```sml
val spectralRolloff : {freqs : Tensor.f64, rollPercent : real, axis : int} -> Tensor.f64 -> Tensor.f64
```

`spectralRolloff opts s` finds the lowest frequency in `freqs` accumulating at least `rollPercent` of total spectral energy along `axis`.

**Equivalents** `librosa.feature.spectral_rolloff`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectralrolloff.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-spectralrolloff.rollpercent"></a>`rollPercent` | `real` |  |
| <a name="fld-spectralrolloff.axis"></a>`axis` | `int` |  |

### <a name="val-spectralflatness"></a>`spectralFlatness`

```sml
val spectralFlatness : {amin : real, power : real, axis : int} -> Tensor.f64 -> Tensor.f64
```

`spectralFlatness opts s` computes the Wiener entropy (geometric-to-arithmetic mean ratio) of `s^power` floored at `amin` along `axis`.

**Equivalents** `librosa.feature.spectral_flatness`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectralflatness.amin"></a>`amin` | `real` |  |
| <a name="fld-spectralflatness.power"></a>`power` | `real` |  |
| <a name="fld-spectralflatness.axis"></a>`axis` | `int` |  |

### <a name="val-spectralentropy"></a>`spectralEntropy`

```sml
val spectralEntropy : {
  base : real option,
  normalize : bool,
  amin : real,
  axis : int
} -> Tensor.f64 -> Tensor.f64
```

`spectralEntropy opts s` computes the Shannon entropy of the normalized spectrum along `axis` in base `base` (default natural log), optionally normalized to `[0, 1]`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectralentropy.base"></a>`base` | `real option` |  |
| <a name="fld-spectralentropy.normalize"></a>`normalize` | `bool` |  |
| <a name="fld-spectralentropy.amin"></a>`amin` | `real` |  |
| <a name="fld-spectralentropy.axis"></a>`axis` | `int` |  |

---

<sub>Generated by runedoc from lib/fft/spectral\_sig.sml; do not edit.</sub>
