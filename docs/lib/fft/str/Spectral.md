# structure Spectral

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Spectral**

|  |  |
| --- | --- |
| Signature | [`SPECTRAL`](../sig/SPECTRAL.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/fft/spectral.sml](../../../../lib/fft/spectral.sml) |

## Synopsis

```sml
structure Spectral :> SPECTRAL
```

Spectral estimation ([`periodogram`](../sig/SPECTRAL.md#val-periodogram), [`welch`](../sig/SPECTRAL.md#val-welch), [`csd`](../sig/SPECTRAL.md#val-csd), [`coherence`](../sig/SPECTRAL.md#val-coherence), [`tfestimate`](../sig/SPECTRAL.md#val-tfestimate),
[`multitaperPsd`](../sig/SPECTRAL.md#val-multitaperpsd)), unevenly sampled periodograms ([`lombScargle`](../sig/SPECTRAL.md#val-lombscargle),
[`lombScargleFast`](../sig/SPECTRAL.md#val-lombscarglefast), [`lombScargleFap`](../sig/SPECTRAL.md#val-lombscarglefap)), analytic signals ([`hilbert`](../sig/SPECTRAL.md#val-hilbert), [`envelope`](../sig/SPECTRAL.md#val-envelope),
[`instantaneousFreq`](../sig/SPECTRAL.md#val-instantaneousfreq)), cepstral and phase tools ([`realCepstrum`](../sig/SPECTRAL.md#val-realcepstrum),
[`complexCepstrum`](../sig/SPECTRAL.md#val-complexcepstrum), [`minimumPhase`](../sig/SPECTRAL.md#val-minimumphase), [`unwrap`](../sig/SPECTRAL.md#val-unwrap), [`groupDelay`](../sig/SPECTRAL.md#val-groupdelay), [`resample`](../sig/SPECTRAL.md#val-resample)), and
spectral descriptors ([`spectralCentroid`](../sig/SPECTRAL.md#val-spectralcentroid), [`spectralBandwidth`](../sig/SPECTRAL.md#val-spectralbandwidth),
[`spectralRolloff`](../sig/SPECTRAL.md#val-spectralrolloff), [`spectralFlatness`](../sig/SPECTRAL.md#val-spectralflatness), [`spectralEntropy`](../sig/SPECTRAL.md#val-spectralentropy)).

## Members

What each means is on [`SPECTRAL`](../sig/SPECTRAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`avg_mode`](../sig/SPECTRAL.md#type-avg_mode) | `AvgMean` &#124; `AvgMedian` |
| type | [`csd_opts`](../sig/SPECTRAL.md#type-csd_opts) | `{average : avg_mode, axis : int, detrend : detrend_mode, fs : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nfft : int option, noverlap : int option, nperseg : int option, onesided : bool, scaling : psd_scaling, window : SpectralWindow.window_kind, windowSym : SpectralWindow.symmetry}` |
| datatype | [`detrend_mode`](../sig/SPECTRAL.md#type-detrend_mode) | `DetrendNone` &#124; `DetrendConstant` &#124; `DetrendLinear` |
| type | [`lomb_scargle_fast_opts`](../sig/SPECTRAL.md#type-lomb_scargle_fast_opts) | `{fitMean : bool, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, macc : int, normalize : bool, oversampling : int, precenter : bool}` |
| type | [`lomb_scargle_opts`](../sig/SPECTRAL.md#type-lomb_scargle_opts) | `{fitMean : bool, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, normalize : bool, precenter : bool}` |
| datatype | [`min_phase_method`](../sig/SPECTRAL.md#type-min_phase_method) | `Homomorphic` &#124; `Hilbert` |
| datatype | [`mt_weighting`](../sig/SPECTRAL.md#type-mt_weighting) | `MtUniform` &#124; `MtAdaptive` |
| type | [`multitaper_opts`](../sig/SPECTRAL.md#type-multitaper_opts) | `{axis : int, computeFTest : bool, detrend : detrend_mode, fs : real, kmax : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nfft : int option, nw : real, onesided : bool, scaling : psd_scaling, weighting : mt_weighting}` |
| type | [`periodogram_opts`](../sig/SPECTRAL.md#type-periodogram_opts) | `{axis : int, detrend : detrend_mode, fs : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nfft : int option, onesided : bool, scaling : psd_scaling, window : SpectralWindow.window_kind, windowSym : SpectralWindow.symmetry}` |
| datatype | [`psd_scaling`](../sig/SPECTRAL.md#type-psd_scaling) | `Density` &#124; `Spectrum` |
| datatype | [`tf_estimator`](../sig/SPECTRAL.md#type-tf_estimator) | `H1` &#124; `H2` |
| type | [`welch_opts`](../sig/SPECTRAL.md#type-welch_opts) | `{average : avg_mode, axis : int, ciAlpha : real option, detrend : detrend_mode, fs : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nfft : int option, noverlap : int option, nperseg : int option, onesided : bool, scaling : psd_scaling, window : SpectralWindow.window_kind, windowSym : SpectralWindow.symmetry}` |
| val | [`coherence`](../sig/SPECTRAL.md#val-coherence) | `csd_opts -> real Tensor.t * real Tensor.t -> {coherence : real Tensor.t, freqs : real Tensor.t}` |
| val | [`complexCepstrum`](../sig/SPECTRAL.md#val-complexcepstrum) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option} -> real Tensor.t -> {cepstrum : real Tensor.t, delay : int}` |
| val | [`csd`](../sig/SPECTRAL.md#val-csd) | `csd_opts -> real Tensor.t * real Tensor.t -> {csd : {im : real, re : real} Tensor.t, freqs : real Tensor.t}` |
| val | [`defaultCsdOpts`](../sig/SPECTRAL.md#val-defaultcsdopts) | `csd_opts` |
| val | [`defaultLombScargleFastOpts`](../sig/SPECTRAL.md#val-defaultlombscarglefastopts) | `lomb_scargle_fast_opts` |
| val | [`defaultLombScargleOpts`](../sig/SPECTRAL.md#val-defaultlombscargleopts) | `lomb_scargle_opts` |
| val | [`defaultMultitaperOpts`](../sig/SPECTRAL.md#val-defaultmultitaperopts) | `multitaper_opts` |
| val | [`defaultPeriodogramOpts`](../sig/SPECTRAL.md#val-defaultperiodogramopts) | `periodogram_opts` |
| val | [`defaultWelchOpts`](../sig/SPECTRAL.md#val-defaultwelchopts) | `welch_opts` |
| val | [`envelope`](../sig/SPECTRAL.md#val-envelope) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option} -> real Tensor.t -> real Tensor.t` |
| val | [`groupDelay`](../sig/SPECTRAL.md#val-groupdelay) | `{a : real Tensor.t, b : real Tensor.t, freqs : real Tensor.t option, fs : real, nFreqs : int, whole : bool} -> {delay : real Tensor.t, freqs : real Tensor.t}` |
| val | [`hilbert`](../sig/SPECTRAL.md#val-hilbert) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option} -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`instantaneousFreq`](../sig/SPECTRAL.md#val-instantaneousfreq) | `{axis : int, fs : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option} -> real Tensor.t -> real Tensor.t` |
| val | [`lombScargle`](../sig/SPECTRAL.md#val-lombscargle) | `lomb_scargle_opts -> {freqs : real Tensor.t, times : real Tensor.t, values : real Tensor.t} -> real Tensor.t` |
| val | [`lombScargleFap`](../sig/SPECTRAL.md#val-lombscarglefap) | `{fitMean : bool, maxFreq : real, nSamples : int, power : real, timesVar : real} -> real` |
| val | [`lombScargleFast`](../sig/SPECTRAL.md#val-lombscarglefast) | `lomb_scargle_fast_opts -> {freqs : real Tensor.t, times : real Tensor.t, values : real Tensor.t} -> real Tensor.t` |
| val | [`minimumPhase`](../sig/SPECTRAL.md#val-minimumphase) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, method : min_phase_method, nfft : int option} -> real Tensor.t -> real Tensor.t` |
| val | [`multitaperPsd`](../sig/SPECTRAL.md#val-multitaperpsd) | `multitaper_opts -> real Tensor.t -> {fTest : real Tensor.t option, freqs : real Tensor.t, psd : real Tensor.t}` |
| val | [`periodogram`](../sig/SPECTRAL.md#val-periodogram) | `periodogram_opts -> real Tensor.t -> {freqs : real Tensor.t, psd : real Tensor.t}` |
| val | [`realCepstrum`](../sig/SPECTRAL.md#val-realcepstrum) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option} -> real Tensor.t -> real Tensor.t` |
| val | [`resample`](../sig/SPECTRAL.md#val-resample) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, num : int, window : SpectralWindow.window_kind option} -> real Tensor.t -> real Tensor.t` |
| val | [`resampleC128`](../sig/SPECTRAL.md#val-resamplec128) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, num : int, window : SpectralWindow.window_kind option} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`spectralBandwidth`](../sig/SPECTRAL.md#val-spectralbandwidth) | `{axis : int, centroid : real Tensor.t option, freqs : real Tensor.t, p : real} -> real Tensor.t -> real Tensor.t` |
| val | [`spectralCentroid`](../sig/SPECTRAL.md#val-spectralcentroid) | `{axis : int, freqs : real Tensor.t} -> real Tensor.t -> real Tensor.t` |
| val | [`spectralEntropy`](../sig/SPECTRAL.md#val-spectralentropy) | `{amin : real, axis : int, base : real option, normalize : bool} -> real Tensor.t -> real Tensor.t` |
| val | [`spectralFlatness`](../sig/SPECTRAL.md#val-spectralflatness) | `{amin : real, axis : int, power : real} -> real Tensor.t -> real Tensor.t` |
| val | [`spectralRolloff`](../sig/SPECTRAL.md#val-spectralrolloff) | `{axis : int, freqs : real Tensor.t, rollPercent : real} -> real Tensor.t -> real Tensor.t` |
| val | [`tfestimate`](../sig/SPECTRAL.md#val-tfestimate) | `tf_estimator -> csd_opts -> real Tensor.t * real Tensor.t -> {freqs : real Tensor.t, h : {im : real, re : real} Tensor.t}` |
| val | [`unwrap`](../sig/SPECTRAL.md#val-unwrap) | `{axis : int, discont : real option, period : real} -> real Tensor.t -> real Tensor.t` |
| val | [`welch`](../sig/SPECTRAL.md#val-welch) | `welch_opts -> real Tensor.t -> {ciHigh : real Tensor.t option, ciLow : real Tensor.t option, freqs : real Tensor.t, psd : real Tensor.t}` |

---

<sub>Generated by runedoc from lib/fft/spectral.sml; do not edit.</sub>
