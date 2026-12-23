# signature STFT

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **STFT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 52 of 52 entries documented |
| Tests | not listed |
| Source | [lib/fft/stft\_sig.sml](../../../../lib/fft/stft_sig.sml) |

## Synopsis

```sml
signature STFT
structure Stft :> STFT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Stft`](../str/Stft.md) | Short-Time Fourier Transform ([`stft`](#val-stft), [`istft`](#val-istft), [`spectrogram`](#val-spectrogram)), O(1)-memory streaming [`StftStream`](#str-stftstream) analyzer and synthesizer, Fast Griffin-Lim phase reconstruction ([`griffinLim`](#val-griffinlim)), Auger-Flandrin reassigned and synchrosqueezed STFT ([`reassignedStft`](#val-reassignedstft), [`synchrosqueezedStft`](#val-synchrosqueezedstft)), Constant-Q / Variable-Q Transforms ([`cqt`](#val-cqt), [`icqt`](#val-icqt), [`vqt`](#val-vqt)), and Mel filterbanks / MFCC / Savitzky-Golay delta features ([`hzToMel`](#val-hztomel), [`melToHz`](#val-meltohz), [`melFilterbank`](#val-melfilterbank), [`melSpectrogram`](#val-melspectrogram), [`mfcc`](#val-mfcc), [`delta`](#val-delta)). | [lib/fft/stft.sml](../../../../lib/fft/stft.sml) |

Short-Time Fourier Transform ([`stft`](#val-stft), [`istft`](#val-istft), [`spectrogram`](#val-spectrogram)), O(1)-memory
streaming [`StftStream`](#str-stftstream) analyzer and synthesizer, Fast Griffin-Lim phase
reconstruction ([`griffinLim`](#val-griffinlim)), Auger-Flandrin reassigned and synchrosqueezed
STFT ([`reassignedStft`](#val-reassignedstft), [`synchrosqueezedStft`](#val-synchrosqueezedstft)), Constant-Q / Variable-Q
Transforms ([`cqt`](#val-cqt), [`icqt`](#val-icqt), [`vqt`](#val-vqt)), and Mel filterbanks / MFCC / Savitzky-Golay
delta features ([`hzToMel`](#val-hztomel), [`melToHz`](#val-meltohz), [`melFilterbank`](#val-melfilterbank), [`melSpectrogram`](#val-melspectrogram),
[`mfcc`](#val-mfcc), [`delta`](#val-delta)).

**Equivalents** `scipy.signal.{stft,istft}`, `librosa.{stft,istft,griffinlim,reassigned_spectrogram,cqt,icqt,vqt}`,
`librosa.filters.mel`, and `librosa.feature.{melspectrogram,mfcc,delta}`.

## Contents

[Short-Time Fourier Transform, Inverse STFT &amp; Spectrogram](#short-time-fourier-transform-inverse-stft--spectrogram) &middot;
[O(1)-Memory Streaming STFT Analyzer &amp; Synthesizer](#o1-memory-streaming-stft-analyzer--synthesizer) &middot;
[Phase Reconstruction, Reassignment &amp; Synchrosqueezing](#phase-reconstruction-reassignment--synchrosqueezing) &middot;
[Constant-Q &amp; Variable-Q Transforms](#constant-q--variable-q-transforms) &middot;
[Mel Filterbanks, MFCC &amp; Savitzky-Golay Delta Features](#mel-filterbanks-mfcc--savitzky-golay-delta-features)

## Interface

<pre>
signature STFT =
sig
  datatype <a href="#type-pad_mode">pad_mode</a> =
      <a href="#con-reflect">Reflect</a>
    | <a href="#con-zero">Zero</a>
    | <a href="#con-constant">Constant</a> of real
    | <a href="#con-edge">Edge</a>
  datatype <a href="#type-spec_mode">spec_mode</a> =
      <a href="#con-power">Power</a>
    | <a href="#con-magnitude">Magnitude</a>
    | <a href="#con-db">Db</a> of {<a href="#fld-db.refval">refVal</a> : real, <a href="#fld-db.amin">amin</a> : real, <a href="#fld-db.topdb">topDb</a> : real option}
  datatype <a href="#type-mel_scale">mel_scale</a> =
      <a href="#con-slaney">Slaney</a>
    | <a href="#con-htk">Htk</a>
  datatype <a href="#type-mel_norm">mel_norm</a> =
      <a href="#con-melnormnone">MelNormNone</a>
    | <a href="#con-melnormslaney">MelNormSlaney</a>
  type <a href="#type-stft_opts">stft_opts</a> = {
    <a href="#fld-stft_opts.nfft">nFft</a> : int,
    <a href="#fld-stft_opts.hoplength">hopLength</a> : int,
    <a href="#fld-stft_opts.winlength">winLength</a> : int option,
    <a href="#fld-stft_opts.window">window</a> : SpectralWindow.window_kind,
    <a href="#fld-stft_opts.windowsym">windowSym</a> : SpectralWindow.symmetry,
    <a href="#fld-stft_opts.center">center</a> : bool,
    <a href="#fld-stft_opts.padmode">padMode</a> : pad_mode,
    <a href="#fld-stft_opts.onesided">onesided</a> : bool,
    <a href="#fld-stft_opts.limits">limits</a> : FftError.limits
  }
  type <a href="#type-istft_opts">istft_opts</a> = {
    <a href="#fld-istft_opts.nfft">nFft</a> : int,
    <a href="#fld-istft_opts.hoplength">hopLength</a> : int,
    <a href="#fld-istft_opts.winlength">winLength</a> : int option,
    <a href="#fld-istft_opts.window">window</a> : SpectralWindow.window_kind,
    <a href="#fld-istft_opts.windowsym">windowSym</a> : SpectralWindow.symmetry,
    <a href="#fld-istft_opts.center">center</a> : bool,
    <a href="#fld-istft_opts.onesided">onesided</a> : bool,
    <a href="#fld-istft_opts.length">length</a> : int option,
    <a href="#fld-istft_opts.nolatol">nolaTol</a> : real,
    <a href="#fld-istft_opts.limits">limits</a> : FftError.limits
  }
  type <a href="#type-spectrogram_opts">spectrogram_opts</a> = {
    <a href="#fld-spectrogram_opts.stft">stft</a> : stft_opts,
    <a href="#fld-spectrogram_opts.mode">mode</a> : spec_mode
  }
  type <a href="#type-griffin_lim_opts">griffin_lim_opts</a> = {
    <a href="#fld-griffin_lim_opts.stft">stft</a> : stft_opts,
    <a href="#fld-griffin_lim_opts.niter">nIter</a> : int,
    <a href="#fld-griffin_lim_opts.momentum">momentum</a> : real,
    <a href="#fld-griffin_lim_opts.seed">seed</a> : Word64.word option,
    <a href="#fld-griffin_lim_opts.length">length</a> : int option,
    <a href="#fld-griffin_lim_opts.nolatol">nolaTol</a> : real
  }
  type <a href="#type-reassigned_opts">reassigned_opts</a> = {
    <a href="#fld-reassigned_opts.stft">stft</a> : stft_opts,
    <a href="#fld-reassigned_opts.fs">fs</a> : real,
    <a href="#fld-reassigned_opts.magthresh">magThresh</a> : real
  }
  type <a href="#type-cqt_opts">cqt_opts</a> = {
    <a href="#fld-cqt_opts.fs">fs</a> : real,
    <a href="#fld-cqt_opts.hoplength">hopLength</a> : int,
    <a href="#fld-cqt_opts.fmin">fmin</a> : real,
    <a href="#fld-cqt_opts.nbins">nBins</a> : int,
    <a href="#fld-cqt_opts.binsperoctave">binsPerOctave</a> : int,
    <a href="#fld-cqt_opts.filterscale">filterScale</a> : real,
    <a href="#fld-cqt_opts.gamma">gamma</a> : real,
    <a href="#fld-cqt_opts.window">window</a> : SpectralWindow.window_kind,
    <a href="#fld-cqt_opts.norm">norm</a> : bool,
    <a href="#fld-cqt_opts.limits">limits</a> : FftError.limits
  }
  type <a href="#type-mel_filterbank_opts">mel_filterbank_opts</a> = {
    <a href="#fld-mel_filterbank_opts.fs">fs</a> : real,
    <a href="#fld-mel_filterbank_opts.nfft">nFft</a> : int,
    <a href="#fld-mel_filterbank_opts.nmels">nMels</a> : int,
    <a href="#fld-mel_filterbank_opts.fmin">fmin</a> : real,
    <a href="#fld-mel_filterbank_opts.fmax">fmax</a> : real option,
    <a href="#fld-mel_filterbank_opts.scale">scale</a> : mel_scale,
    <a href="#fld-mel_filterbank_opts.norm">norm</a> : mel_norm
  }
  type <a href="#type-mel_spectrogram_opts">mel_spectrogram_opts</a> = {
    <a href="#fld-mel_spectrogram_opts.stft">stft</a> : stft_opts,
    <a href="#fld-mel_spectrogram_opts.fs">fs</a> : real,
    <a href="#fld-mel_spectrogram_opts.nmels">nMels</a> : int,
    <a href="#fld-mel_spectrogram_opts.fmin">fmin</a> : real,
    <a href="#fld-mel_spectrogram_opts.fmax">fmax</a> : real option,
    <a href="#fld-mel_spectrogram_opts.scale">scale</a> : mel_scale,
    <a href="#fld-mel_spectrogram_opts.norm">norm</a> : mel_norm,
    <a href="#fld-mel_spectrogram_opts.power">power</a> : real
  }
  type <a href="#type-mfcc_opts">mfcc_opts</a> = {
    <a href="#fld-mfcc_opts.mel">mel</a> : mel_spectrogram_opts,
    <a href="#fld-mfcc_opts.nmfcc">nMfcc</a> : int,
    <a href="#fld-mfcc_opts.dctnorm">dctNorm</a> : Dct.norm,
    <a href="#fld-mfcc_opts.lifter">lifter</a> : real,
    <a href="#fld-mfcc_opts.topdb">topDb</a> : real option,
    <a href="#fld-mfcc_opts.amin">amin</a> : real
  }
  type <a href="#type-delta_opts">delta_opts</a> = {
    <a href="#fld-delta_opts.width">width</a> : int,
    <a href="#fld-delta_opts.order">order</a> : int,
    <a href="#fld-delta_opts.axis">axis</a> : int
  }
  val <a href="#val-defaultstftopts">defaultStftOpts</a> : stft_opts
  val <a href="#val-defaultistftopts">defaultIstftOpts</a> : istft_opts
  val <a href="#val-defaultspectrogramopts">defaultSpectrogramOpts</a> : spectrogram_opts
  val <a href="#val-defaultgriffinlimopts">defaultGriffinLimOpts</a> : griffin_lim_opts
  val <a href="#val-defaultreassignedopts">defaultReassignedOpts</a> : reassigned_opts
  val <a href="#val-defaultcqtopts">defaultCqtOpts</a> : cqt_opts
  val <a href="#val-defaultmelfilterbankopts">defaultMelFilterbankOpts</a> : mel_filterbank_opts
  val <a href="#val-defaultmelspectrogramopts">defaultMelSpectrogramOpts</a> : mel_spectrogram_opts
  val <a href="#val-defaultmfccopts">defaultMfccOpts</a> : mfcc_opts
  val <a href="#val-defaultdeltaopts">defaultDeltaOpts</a> : delta_opts
  val <a href="#val-stft">stft</a> : stft_opts -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-istft">istft</a> : istft_opts -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-spectrogram">spectrogram</a> : spectrogram_opts -&gt; Tensor.f64 -&gt; Tensor.f64
  structure <a href="#str-stftstream">StftStream</a> :
  sig
    type <a href="#type-stftstream.analyzer">analyzer</a>
    type <a href="#type-stftstream.synthesizer">synthesizer</a>
    val <a href="#val-stftstream.initanalyzer">initAnalyzer</a> : stft_opts -&gt; analyzer
    val <a href="#val-stftstream.pushanalyze">pushAnalyze</a> : analyzer -&gt; Tensor.f64 -&gt; Tensor.c128
    val <a href="#val-stftstream.flushanalyze">flushAnalyze</a> : analyzer -&gt; Tensor.c128
    val <a href="#val-stftstream.resetanalyzer">resetAnalyzer</a> : analyzer -&gt; unit
    val <a href="#val-stftstream.initsynthesizer">initSynthesizer</a> : istft_opts -&gt; synthesizer
    val <a href="#val-stftstream.pushsynthesize">pushSynthesize</a> : synthesizer -&gt; Tensor.c128 -&gt; Tensor.f64
    val <a href="#val-stftstream.flushsynthesize">flushSynthesize</a> : synthesizer -&gt; Tensor.f64
    val <a href="#val-stftstream.resetsynthesizer">resetSynthesizer</a> : synthesizer -&gt; unit
  end
  val <a href="#val-griffinlim">griffinLim</a> : griffin_lim_opts -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-reassignedstft">reassignedStft</a> : reassigned_opts -&gt; Tensor.f64 -&gt; {
    <a href="#fld-reassignedstft.stft">stft</a> : Tensor.c128,
    <a href="#fld-reassignedstft.instfreq">instFreq</a> : Tensor.f64,
    <a href="#fld-reassignedstft.groupdelay">groupDelay</a> : Tensor.f64,
    <a href="#fld-reassignedstft.reassigned">reassigned</a> : Tensor.f64,
    <a href="#fld-reassignedstft.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-reassignedstft.times">times</a> : Tensor.f64
  }
  val <a href="#val-synchrosqueezedstft">synchrosqueezedStft</a> : reassigned_opts -&gt; Tensor.f64 -&gt; {
    <a href="#fld-synchrosqueezedstft.squeezed">squeezed</a> : Tensor.c128,
    <a href="#fld-synchrosqueezedstft.instfreq">instFreq</a> : Tensor.f64,
    <a href="#fld-synchrosqueezedstft.freqs">freqs</a> : Tensor.f64,
    <a href="#fld-synchrosqueezedstft.times">times</a> : Tensor.f64
  }
  val <a href="#val-cqt">cqt</a> : cqt_opts -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-vqt">vqt</a> : cqt_opts -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-icqt">icqt</a> : cqt_opts -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-icqtwithlength">icqtWithLength</a> : cqt_opts * int option -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-cqtfrequencies">cqtFrequencies</a> : cqt_opts -&gt; Tensor.f64
  val <a href="#val-hztomel">hzToMel</a> : mel_scale -&gt; real -&gt; real
  val <a href="#val-meltohz">melToHz</a> : mel_scale -&gt; real -&gt; real
  val <a href="#val-melfilterbank">melFilterbank</a> : mel_filterbank_opts -&gt; Tensor.f64
  val <a href="#val-melspectrogram">melSpectrogram</a> : mel_spectrogram_opts -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-mfcc">mfcc</a> : mfcc_opts -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-delta">delta</a> : delta_opts -&gt; Tensor.f64 -&gt; Tensor.f64
end
</pre>

### <a name="type-pad_mode"></a>`pad_mode`

```sml
datatype pad_mode =
    Reflect
  | Zero
  | Constant of real
  | Edge
```

Boundary padding mode applied when `center = true` in [`stft`](#val-stft) and [`StftStream`](#str-stftstream).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-reflect"></a>`Reflect` |  | Mirror reflection around boundaries without repeating the edge sample. |
| <a name="con-zero"></a>`Zero` |  | Constant `0.0` zero-padding at signal boundaries. |
| <a name="con-constant"></a>`Constant` | `real` | Constant scalar `c` padding at signal boundaries. |
| <a name="con-edge"></a>`Edge` |  | Replicate edge boundary samples (`a a \| a b c \| c c`). |

### <a name="type-spec_mode"></a>`spec_mode`

```sml
datatype spec_mode =
    Power
  | Magnitude
  | Db of {refVal : real, amin : real, topDb : real option}
```

Output scaling mode for [`spectrogram`](#val-spectrogram).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-power"></a>`Power` |  | Squared magnitude `\|S\|^2`. |
| <a name="con-magnitude"></a>`Magnitude` |  | Magnitude `\|S\|`. |
| <a name="con-db"></a>`Db` | `{refVal : real, amin : real, topDb : real option}` | Decibels `10 * log10(max(amin, \|S\|^2 / refVal))`, optionally clamped to `maxDb - topDb`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-db.refval"></a>`refVal` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-db.amin"></a>`amin` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-db.topdb"></a>`topDb` | `real option` |  |

### <a name="type-mel_scale"></a>`mel_scale`

```sml
datatype mel_scale =
    Slaney
  | Htk
```

Mel frequency warping scale convention.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-slaney"></a>`Slaney` |  | Auditory Toolbox piecewise linear-log scale (`< 1000 Hz` linear, `>= 1000 Hz` logarithmic). |
| <a name="con-htk"></a>`Htk` |  | HTK logarithmic scale `2595 * log10(1 + f / 700)`. |

### <a name="type-mel_norm"></a>`mel_norm`

```sml
datatype mel_norm =
    MelNormNone
  | MelNormSlaney
```

Mel filterbank row normalization mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-melnormnone"></a>`MelNormNone` |  | Unnormalized triangular bandpass filters peaking at `1.0`. |
| <a name="con-melnormslaney"></a>`MelNormSlaney` |  | Area normalization `2.0 / (f_{m+2} - f_m)` preserving constant energy per Mel band. |

### <a name="type-stft_opts"></a>`stft_opts`

```sml
type stft_opts = {
  nFft : int,
  hopLength : int,
  winLength : int option,
  window : SpectralWindow.window_kind,
  windowSym : SpectralWindow.symmetry,
  center : bool,
  padMode : pad_mode,
  onesided : bool,
  limits : FftError.limits
}
```

Configuration for forward STFT and streaming analysis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stft_opts.nfft"></a>`nFft` | `int` |  |
| <a name="fld-stft_opts.hoplength"></a>`hopLength` | `int` |  |
| <a name="fld-stft_opts.winlength"></a>`winLength` | `int option` |  |
| <a name="fld-stft_opts.window"></a>`window` | `SpectralWindow.window_kind` |  |
| <a name="fld-stft_opts.windowsym"></a>`windowSym` | `SpectralWindow.symmetry` |  |
| <a name="fld-stft_opts.center"></a>`center` | `bool` |  |
| <a name="fld-stft_opts.padmode"></a>`padMode` | `pad_mode` |  |
| <a name="fld-stft_opts.onesided"></a>`onesided` | `bool` |  |
| <a name="fld-stft_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-istft_opts"></a>`istft_opts`

```sml
type istft_opts = {
  nFft : int,
  hopLength : int,
  winLength : int option,
  window : SpectralWindow.window_kind,
  windowSym : SpectralWindow.symmetry,
  center : bool,
  onesided : bool,
  length : int option,
  nolaTol : real,
  limits : FftError.limits
}
```

Configuration for inverse STFT and streaming synthesis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-istft_opts.nfft"></a>`nFft` | `int` |  |
| <a name="fld-istft_opts.hoplength"></a>`hopLength` | `int` |  |
| <a name="fld-istft_opts.winlength"></a>`winLength` | `int option` |  |
| <a name="fld-istft_opts.window"></a>`window` | `SpectralWindow.window_kind` |  |
| <a name="fld-istft_opts.windowsym"></a>`windowSym` | `SpectralWindow.symmetry` |  |
| <a name="fld-istft_opts.center"></a>`center` | `bool` |  |
| <a name="fld-istft_opts.onesided"></a>`onesided` | `bool` |  |
| <a name="fld-istft_opts.length"></a>`length` | `int option` |  |
| <a name="fld-istft_opts.nolatol"></a>`nolaTol` | `real` |  |
| <a name="fld-istft_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-spectrogram_opts"></a>`spectrogram_opts`

```sml
type spectrogram_opts = {
  stft : stft_opts,
  mode : spec_mode
}
```

Configuration for [`spectrogram`](#val-spectrogram).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectrogram_opts.stft"></a>`stft` | `stft_opts` |  |
| <a name="fld-spectrogram_opts.mode"></a>`mode` | `spec_mode` |  |

### <a name="type-griffin_lim_opts"></a>`griffin_lim_opts`

```sml
type griffin_lim_opts = {
  stft : stft_opts,
  nIter : int,
  momentum : real,
  seed : Word64.word option,
  length : int option,
  nolaTol : real
}
```

Configuration for Perraudin's Fast Griffin-Lim phase reconstruction ([`griffinLim`](#val-griffinlim)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-griffin_lim_opts.stft"></a>`stft` | `stft_opts` |  |
| <a name="fld-griffin_lim_opts.niter"></a>`nIter` | `int` |  |
| <a name="fld-griffin_lim_opts.momentum"></a>`momentum` | `real` |  |
| <a name="fld-griffin_lim_opts.seed"></a>`seed` | `Word64.word option` |  |
| <a name="fld-griffin_lim_opts.length"></a>`length` | `int option` |  |
| <a name="fld-griffin_lim_opts.nolatol"></a>`nolaTol` | `real` |  |

### <a name="type-reassigned_opts"></a>`reassigned_opts`

```sml
type reassigned_opts = {
  stft : stft_opts,
  fs : real,
  magThresh : real
}
```

Configuration for Auger-Flandrin [`reassignedStft`](#val-reassignedstft) and [`synchrosqueezedStft`](#val-synchrosqueezedstft).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reassigned_opts.stft"></a>`stft` | `stft_opts` |  |
| <a name="fld-reassigned_opts.fs"></a>`fs` | `real` |  |
| <a name="fld-reassigned_opts.magthresh"></a>`magThresh` | `real` |  |

### <a name="type-cqt_opts"></a>`cqt_opts`

```sml
type cqt_opts = {
  fs : real,
  hopLength : int,
  fmin : real,
  nBins : int,
  binsPerOctave : int,
  filterScale : real,
  gamma : real,
  window : SpectralWindow.window_kind,
  norm : bool,
  limits : FftError.limits
}
```

Configuration for Schorkhuber-Klapuri octave-recursive [`cqt`](#val-cqt), [`icqt`](#val-icqt), and [`vqt`](#val-vqt).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cqt_opts.fs"></a>`fs` | `real` |  |
| <a name="fld-cqt_opts.hoplength"></a>`hopLength` | `int` |  |
| <a name="fld-cqt_opts.fmin"></a>`fmin` | `real` |  |
| <a name="fld-cqt_opts.nbins"></a>`nBins` | `int` |  |
| <a name="fld-cqt_opts.binsperoctave"></a>`binsPerOctave` | `int` |  |
| <a name="fld-cqt_opts.filterscale"></a>`filterScale` | `real` |  |
| <a name="fld-cqt_opts.gamma"></a>`gamma` | `real` |  |
| <a name="fld-cqt_opts.window"></a>`window` | `SpectralWindow.window_kind` |  |
| <a name="fld-cqt_opts.norm"></a>`norm` | `bool` |  |
| <a name="fld-cqt_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-mel_filterbank_opts"></a>`mel_filterbank_opts`

```sml
type mel_filterbank_opts = {
  fs : real,
  nFft : int,
  nMels : int,
  fmin : real,
  fmax : real option,
  scale : mel_scale,
  norm : mel_norm
}
```

Configuration for [`melFilterbank`](#val-melfilterbank).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mel_filterbank_opts.fs"></a>`fs` | `real` |  |
| <a name="fld-mel_filterbank_opts.nfft"></a>`nFft` | `int` |  |
| <a name="fld-mel_filterbank_opts.nmels"></a>`nMels` | `int` |  |
| <a name="fld-mel_filterbank_opts.fmin"></a>`fmin` | `real` |  |
| <a name="fld-mel_filterbank_opts.fmax"></a>`fmax` | `real option` |  |
| <a name="fld-mel_filterbank_opts.scale"></a>`scale` | `mel_scale` |  |
| <a name="fld-mel_filterbank_opts.norm"></a>`norm` | `mel_norm` |  |

### <a name="type-mel_spectrogram_opts"></a>`mel_spectrogram_opts`

```sml
type mel_spectrogram_opts = {
  stft : stft_opts,
  fs : real,
  nMels : int,
  fmin : real,
  fmax : real option,
  scale : mel_scale,
  norm : mel_norm,
  power : real
}
```

Configuration for [`melSpectrogram`](#val-melspectrogram).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mel_spectrogram_opts.stft"></a>`stft` | `stft_opts` |  |
| <a name="fld-mel_spectrogram_opts.fs"></a>`fs` | `real` |  |
| <a name="fld-mel_spectrogram_opts.nmels"></a>`nMels` | `int` |  |
| <a name="fld-mel_spectrogram_opts.fmin"></a>`fmin` | `real` |  |
| <a name="fld-mel_spectrogram_opts.fmax"></a>`fmax` | `real option` |  |
| <a name="fld-mel_spectrogram_opts.scale"></a>`scale` | `mel_scale` |  |
| <a name="fld-mel_spectrogram_opts.norm"></a>`norm` | `mel_norm` |  |
| <a name="fld-mel_spectrogram_opts.power"></a>`power` | `real` |  |

### <a name="type-mfcc_opts"></a>`mfcc_opts`

```sml
type mfcc_opts = {
  mel : mel_spectrogram_opts,
  nMfcc : int,
  dctNorm : Dct.norm,
  lifter : real,
  topDb : real option,
  amin : real
}
```

Configuration for [`mfcc`](#val-mfcc).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mfcc_opts.mel"></a>`mel` | `mel_spectrogram_opts` |  |
| <a name="fld-mfcc_opts.nmfcc"></a>`nMfcc` | `int` |  |
| <a name="fld-mfcc_opts.dctnorm"></a>`dctNorm` | `Dct.norm` |  |
| <a name="fld-mfcc_opts.lifter"></a>`lifter` | `real` |  |
| <a name="fld-mfcc_opts.topdb"></a>`topDb` | `real option` |  |
| <a name="fld-mfcc_opts.amin"></a>`amin` | `real` |  |

### <a name="type-delta_opts"></a>`delta_opts`

```sml
type delta_opts = {
  width : int,
  order : int,
  axis : int
}
```

Configuration for Savitzky-Golay [`delta`](#val-delta).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-delta_opts.width"></a>`width` | `int` |  |
| <a name="fld-delta_opts.order"></a>`order` | `int` |  |
| <a name="fld-delta_opts.axis"></a>`axis` | `int` |  |

### <a name="val-defaultstftopts"></a>`defaultStftOpts`

```sml
val defaultStftOpts : stft_opts
```

Default STFT options (`nFft = 2048`, `hopLength = 512`, `Hann`, `Periodic`, `center = true`, [`Reflect`](#con-reflect), `onesided = true`).

**Example** `#nFft defaultStftOpts = 2048 andalso #hopLength defaultStftOpts = 512`

### <a name="val-defaultistftopts"></a>`defaultIstftOpts`

```sml
val defaultIstftOpts : istft_opts
```

Default inverse STFT options matching [`defaultStftOpts`](#val-defaultstftopts) with `nolaTol = 1.0e~12`.

**Example** `#nFft defaultIstftOpts = 2048 andalso #center defaultIstftOpts`

### <a name="val-defaultspectrogramopts"></a>`defaultSpectrogramOpts`

```sml
val defaultSpectrogramOpts : spectrogram_opts
```

Default spectrogram options (`stft = defaultStftOpts`, `mode = Power`).

**Example** `#nFft (#stft defaultSpectrogramOpts) = 2048`

### <a name="val-defaultgriffinlimopts"></a>`defaultGriffinLimOpts`

```sml
val defaultGriffinLimOpts : griffin_lim_opts
```

Default Fast Griffin-Lim options (`nIter = 32`, `momentum = 0.99`, `seed = NONE`).

**Example** `#nIter defaultGriffinLimOpts = 32`

### <a name="val-defaultreassignedopts"></a>`defaultReassignedOpts`

```sml
val defaultReassignedOpts : reassigned_opts
```

Default reassigned STFT options (`stft = defaultStftOpts`, `fs = 1.0`, `magThresh = 1.0e~12`).

**Example** `Real.== (#fs defaultReassignedOpts, 1.0)`

### <a name="val-defaultcqtopts"></a>`defaultCqtOpts`

```sml
val defaultCqtOpts : cqt_opts
```

Default Constant-Q options (`fs = 22050.0`, `hopLength = 512`, `fmin = 32.70319566257483`, `nBins = 84`, `binsPerOctave = 12`).

**Example** `#nBins defaultCqtOpts = 84 andalso #binsPerOctave defaultCqtOpts = 12`

### <a name="val-defaultmelfilterbankopts"></a>`defaultMelFilterbankOpts`

```sml
val defaultMelFilterbankOpts : mel_filterbank_opts
```

Default Mel filterbank options (`fs = 22050.0`, `nFft = 2048`, `nMels = 128`, [`Slaney`](#con-slaney), [`MelNormSlaney`](#con-melnormslaney)).

**Example** `#nMels defaultMelFilterbankOpts = 128`

### <a name="val-defaultmelspectrogramopts"></a>`defaultMelSpectrogramOpts`

```sml
val defaultMelSpectrogramOpts : mel_spectrogram_opts
```

Default Mel spectrogram options (`nMels = 128`, `power = 2.0`, [`Slaney`](#con-slaney), [`MelNormSlaney`](#con-melnormslaney)).

**Example** `Real.== (#power defaultMelSpectrogramOpts, 2.0)`

### <a name="val-defaultmfccopts"></a>`defaultMfccOpts`

```sml
val defaultMfccOpts : mfcc_opts
```

Default MFCC options (`nMfcc = 20`, `dctNorm = Dct.Ortho`, `lifter = 0.0`, `topDb = SOME 80.0`).

**Example** `#nMfcc defaultMfccOpts = 20`

### <a name="val-defaultdeltaopts"></a>`defaultDeltaOpts`

```sml
val defaultDeltaOpts : delta_opts
```

Default Savitzky-Golay delta options (`width = 9`, `order = 1`, `axis = ~1`).

**Example** `#width defaultDeltaOpts = 9 andalso #order defaultDeltaOpts = 1`

## Short-Time Fourier Transform, Inverse STFT &amp; Spectrogram

### <a name="val-stft"></a>`stft`

```sml
val stft : stft_opts -> Tensor.f64 -> Tensor.c128
```

`stft opts x` computes the Short-Time Fourier Transform of `x` (`[..., L] -> [..., nBins, numFrames]`).

**Equivalents** `scipy.signal.stft`, `librosa.stft`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (stft {nFft = 8, hopLength = 4, winLength = NONE, window = SpectralWindow.Hann, windowSym = SpectralWindow.Periodic, center = true, padMode = Zero, onesided = true, limits = FftError.defaultLimits} (Tensor.ones TensorDtype.f64 [16])) = [5, 5]`

### <a name="val-istft"></a>`istft`

```sml
val istft : istft_opts -> Tensor.c128 -> Tensor.f64
```

`istft opts z` reconstructs a real time-domain signal from STFT tensor `z` (`[..., nBins, numFrames] -> [..., L]`) using canonical NOLA dual-window overlap-add.

**Equivalents** `scipy.signal.istft`, `librosa.istft`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-spectrogram"></a>`spectrogram`

```sml
val spectrogram : spectrogram_opts -> Tensor.f64 -> Tensor.f64
```

`spectrogram opts x` computes the power, magnitude, or decibel spectrogram of `x`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

## O(1)-Memory Streaming STFT Analyzer &amp; Synthesizer

### <a name="str-stftstream"></a>`StftStream`

Stateful O(1)-memory streaming STFT analyzer and overlap-add synthesizer backed by fixed circular ring buffers and preallocated FFT plans.

#### <a name="type-stftstream.analyzer"></a>`analyzer`

```sml
type analyzer
```

Opaque mutable streaming STFT analyzer state.

#### <a name="type-stftstream.synthesizer"></a>`synthesizer`

```sml
type synthesizer
```

Opaque mutable streaming ISTFT overlap-add synthesizer state.

#### <a name="val-stftstream.initanalyzer"></a>`initAnalyzer`

```sml
val initAnalyzer : stft_opts -> analyzer
```

`initAnalyzer opts` preallocates a fixed circular ring buffer, window, [`FftPlan`](../str/FftPlan.md), and scratch workspace for streaming analysis.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

#### <a name="val-stftstream.pushanalyze"></a>`pushAnalyze`

```sml
val pushAnalyze : analyzer -> Tensor.f64 -> Tensor.c128
```

`pushAnalyze st chunk` ingests a 1-D sample chunk into `st` and returns newly completed STFT frames of shape `[nBins, k]`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape) or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

#### <a name="val-stftstream.flushanalyze"></a>`flushAnalyze`

```sml
val flushAnalyze : analyzer -> Tensor.c128
```

`flushAnalyze st` pads and flushes remaining buffered frames from `st` and resets `st` for reuse.

#### <a name="val-stftstream.resetanalyzer"></a>`resetAnalyzer`

```sml
val resetAnalyzer : analyzer -> unit
```

`resetAnalyzer st` clears internal ring-buffer state in `st` without reallocating buffers.

#### <a name="val-stftstream.initsynthesizer"></a>`initSynthesizer`

```sml
val initSynthesizer : istft_opts -> synthesizer
```

`initSynthesizer opts` preallocates a fixed circular overlap-add buffer, NOLA check, [`FftPlan`](../str/FftPlan.md), and scratch workspace.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

#### <a name="val-stftstream.pushsynthesize"></a>`pushSynthesize`

```sml
val pushSynthesize : synthesizer -> Tensor.c128 -> Tensor.f64
```

`pushSynthesize st frames` ingests STFT frames `[nBins, k]` into `st` and emits finalized time-domain samples `[m]`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

#### <a name="val-stftstream.flushsynthesize"></a>`flushSynthesize`

```sml
val flushSynthesize : synthesizer -> Tensor.f64
```

`flushSynthesize st` drains the remaining overlap-add tail from `st` and resets `st` for reuse.

#### <a name="val-stftstream.resetsynthesizer"></a>`resetSynthesizer`

```sml
val resetSynthesizer : synthesizer -> unit
```

`resetSynthesizer st` clears internal overlap-add state in `st` without reallocating buffers.

## Phase Reconstruction, Reassignment &amp; Synchrosqueezing

### <a name="val-griffinlim"></a>`griffinLim`

```sml
val griffinLim : griffin_lim_opts -> Tensor.f64 -> Tensor.f64
```

`griffinLim opts mag` reconstructs a time-domain signal from magnitude spectrogram `mag` using Perraudin's Fast Griffin-Lim algorithm with momentum.

**Equivalents** `librosa.griffinlim`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-reassignedstft"></a>`reassignedStft`

```sml
val reassignedStft : reassigned_opts -> Tensor.f64 -> {
  stft : Tensor.c128,
  instFreq : Tensor.f64,
  groupDelay : Tensor.f64,
  reassigned : Tensor.f64,
  freqs : Tensor.f64,
  times : Tensor.f64
}
```

`reassignedStft opts x` computes the Auger-Flandrin reassigned STFT using time-ramped `Th` and derivative `Dh` windows.

**Equivalents** `librosa.reassigned_spectrogram`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reassignedstft.stft"></a>`stft` | `Tensor.c128` |  |
| <a name="fld-reassignedstft.instfreq"></a>`instFreq` | `Tensor.f64` |  |
| <a name="fld-reassignedstft.groupdelay"></a>`groupDelay` | `Tensor.f64` |  |
| <a name="fld-reassignedstft.reassigned"></a>`reassigned` | `Tensor.f64` |  |
| <a name="fld-reassignedstft.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-reassignedstft.times"></a>`times` | `Tensor.f64` |  |

### <a name="val-synchrosqueezedstft"></a>`synchrosqueezedStft`

```sml
val synchrosqueezedStft : reassigned_opts -> Tensor.f64 -> {
  squeezed : Tensor.c128,
  instFreq : Tensor.f64,
  freqs : Tensor.f64,
  times : Tensor.f64
}
```

`synchrosqueezedStft opts x` computes the frequency-synchrosqueezed STFT (FSST) concentrating energy along instantaneous frequency curves.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-synchrosqueezedstft.squeezed"></a>`squeezed` | `Tensor.c128` |  |
| <a name="fld-synchrosqueezedstft.instfreq"></a>`instFreq` | `Tensor.f64` |  |
| <a name="fld-synchrosqueezedstft.freqs"></a>`freqs` | `Tensor.f64` |  |
| <a name="fld-synchrosqueezedstft.times"></a>`times` | `Tensor.f64` |  |

## Constant-Q &amp; Variable-Q Transforms

### <a name="val-cqt"></a>`cqt`

```sml
val cqt : cqt_opts -> Tensor.f64 -> Tensor.c128
```

`cqt opts x` computes the Constant-Q Transform (`gamma = 0`) using Schorkhuber-Klapuri octave-recursive sparse FFT kernels.

**Equivalents** `librosa.cqt`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-vqt"></a>`vqt`

```sml
val vqt : cqt_opts -> Tensor.f64 -> Tensor.c128
```

`vqt opts x` computes the Variable-Q Transform with bandwidth offset `gamma >= 0`.

**Equivalents** `librosa.vqt`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-icqt"></a>`icqt`

```sml
val icqt : cqt_opts -> Tensor.c128 -> Tensor.f64
```

`icqt opts c` synthesizes a real time-domain signal from Constant-Q / Variable-Q coefficients `c`.

**Equivalents** `librosa.icqt`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-icqtwithlength"></a>`icqtWithLength`

```sml
val icqtWithLength : cqt_opts * int option -> Tensor.c128 -> Tensor.f64
```

`icqtWithLength (opts, lengthOpt) c` synthesizes a real time-domain signal from CQT/VQT coefficients trimmed or padded to `lengthOpt`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-cqtfrequencies"></a>`cqtFrequencies`

```sml
val cqtFrequencies : cqt_opts -> Tensor.f64
```

`cqtFrequencies opts` returns the `nBins` geometrically spaced center frequencies in Hz.

**Equivalents** `librosa.cqt_frequencies`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument) or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Tensor.shape (cqtFrequencies defaultCqtOpts) = [84]`

## Mel Filterbanks, MFCC &amp; Savitzky-Golay Delta Features

### <a name="val-hztomel"></a>`hzToMel`

```sml
val hzToMel : mel_scale -> real -> real
```

`hzToMel scale hz` converts frequency `hz >= 0` in Hertz to the Mel scale ([`Slaney`](#con-slaney) or [`Htk`](#con-htk)).

**Equivalents** `librosa.hz_to_mel`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument) or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Real.abs (hzToMel Slaney 1000.0 - 15.0) < 1.0e~12`

### <a name="val-meltohz"></a>`melToHz`

```sml
val melToHz : mel_scale -> real -> real
```

`melToHz scale mel` converts Mel coordinate `mel >= 0` back to Hertz ([`Slaney`](#con-slaney) or [`Htk`](#con-htk)).

**Equivalents** `librosa.mel_to_hz`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument) or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Real.abs (melToHz Slaney 15.0 - 1000.0) < 1.0e~12`

### <a name="val-melfilterbank"></a>`melFilterbank`

```sml
val melFilterbank : mel_filterbank_opts -> Tensor.f64
```

`melFilterbank opts` builds the `[nMels, nFft div 2 + 1]` triangular Mel filterbank matrix.

**Equivalents** `librosa.filters.mel`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Tensor.shape (melFilterbank defaultMelFilterbankOpts) = [128, 1025]`

### <a name="val-melspectrogram"></a>`melSpectrogram`

```sml
val melSpectrogram : mel_spectrogram_opts -> Tensor.f64 -> Tensor.f64
```

`melSpectrogram opts x` computes the Mel-scaled spectrogram `[..., nMels, numFrames]` of `x`.

**Equivalents** `librosa.feature.melspectrogram`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-mfcc"></a>`mfcc`

```sml
val mfcc : mfcc_opts -> Tensor.f64 -> Tensor.f64
```

`mfcc opts x` computes Mel-Frequency Cepstral Coefficients `[..., nMfcc, numFrames]` via [`Dct.dct`](../sig/DCT.md#val-dct) Type-II and optional sinusoidal liftering.

**Equivalents** `librosa.feature.mfcc`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-delta"></a>`delta`

```sml
val delta : delta_opts -> Tensor.f64 -> Tensor.f64
```

`delta opts feat` computes Savitzky-Golay polynomial derivative features along `axis` of `feat`.

**Equivalents** `librosa.feature.delta`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

---

<sub>Generated by runedoc from lib/fft/stft\_sig.sml; do not edit.</sub>
