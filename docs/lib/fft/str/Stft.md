# structure Stft

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Stft**

|  |  |
| --- | --- |
| Signature | [`STFT`](../sig/STFT.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/fft/stft.sml](../../../../lib/fft/stft.sml) |

## Synopsis

```sml
structure Stft :> STFT
```

Short-Time Fourier Transform ([`stft`](../sig/STFT.md#val-stft), [`istft`](../sig/STFT.md#val-istft), [`spectrogram`](../sig/STFT.md#val-spectrogram)), O(1)-memory
streaming [`StftStream`](../sig/STFT.md#str-stftstream) analyzer and synthesizer, Fast Griffin-Lim phase
reconstruction ([`griffinLim`](../sig/STFT.md#val-griffinlim)), Auger-Flandrin reassigned and synchrosqueezed
STFT ([`reassignedStft`](../sig/STFT.md#val-reassignedstft), [`synchrosqueezedStft`](../sig/STFT.md#val-synchrosqueezedstft)), Constant-Q / Variable-Q
Transforms ([`cqt`](../sig/STFT.md#val-cqt), [`icqt`](../sig/STFT.md#val-icqt), [`vqt`](../sig/STFT.md#val-vqt)), and Mel filterbanks / MFCC / Savitzky-Golay
delta features ([`hzToMel`](../sig/STFT.md#val-hztomel), [`melToHz`](../sig/STFT.md#val-meltohz), [`melFilterbank`](../sig/STFT.md#val-melfilterbank), [`melSpectrogram`](../sig/STFT.md#val-melspectrogram),
[`mfcc`](../sig/STFT.md#val-mfcc), [`delta`](../sig/STFT.md#val-delta)).

## Members

What each means is on [`STFT`](../sig/STFT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cqt_opts`](../sig/STFT.md#type-cqt_opts) | `{binsPerOctave : int, filterScale : real, fmin : real, fs : real, gamma : real, hopLength : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nBins : int, norm : bool, window : SpectralWindow.window_kind}` |
| type | [`delta_opts`](../sig/STFT.md#type-delta_opts) | `{axis : int, order : int, width : int}` |
| type | [`griffin_lim_opts`](../sig/STFT.md#type-griffin_lim_opts) | `{length : int option, momentum : real, nIter : int, nolaTol : real, seed : Word64.word option, stft : stft_opts}` |
| type | [`istft_opts`](../sig/STFT.md#type-istft_opts) | `{center : bool, hopLength : int, length : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nFft : int, nolaTol : real, onesided : bool, winLength : int option, window : SpectralWindow.window_kind, windowSym : SpectralWindow.symmetry}` |
| type | [`mel_filterbank_opts`](../sig/STFT.md#type-mel_filterbank_opts) | `{fmax : real option, fmin : real, fs : real, nFft : int, nMels : int, norm : mel_norm, scale : mel_scale}` |
| datatype | [`mel_norm`](../sig/STFT.md#type-mel_norm) | `MelNormNone` &#124; `MelNormSlaney` |
| datatype | [`mel_scale`](../sig/STFT.md#type-mel_scale) | `Slaney` &#124; `Htk` |
| type | [`mel_spectrogram_opts`](../sig/STFT.md#type-mel_spectrogram_opts) | `{fmax : real option, fmin : real, fs : real, nMels : int, norm : mel_norm, power : real, scale : mel_scale, stft : stft_opts}` |
| type | [`mfcc_opts`](../sig/STFT.md#type-mfcc_opts) | `{amin : real, dctNorm : Dct.norm, lifter : real, mel : mel_spectrogram_opts, nMfcc : int, topDb : real option}` |
| datatype | [`pad_mode`](../sig/STFT.md#type-pad_mode) | `Reflect` &#124; `Zero` &#124; `Constant` &#124; `Edge` |
| type | [`reassigned_opts`](../sig/STFT.md#type-reassigned_opts) | `{fs : real, magThresh : real, stft : stft_opts}` |
| datatype | [`spec_mode`](../sig/STFT.md#type-spec_mode) | `Power` &#124; `Magnitude` &#124; `Db` |
| type | [`spectrogram_opts`](../sig/STFT.md#type-spectrogram_opts) | `{mode : spec_mode, stft : stft_opts}` |
| type | [`stft_opts`](../sig/STFT.md#type-stft_opts) | `{center : bool, hopLength : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nFft : int, onesided : bool, padMode : pad_mode, winLength : int option, window : SpectralWindow.window_kind, windowSym : SpectralWindow.symmetry}` |
| val | [`cqt`](../sig/STFT.md#val-cqt) | `cqt_opts -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`cqtFrequencies`](../sig/STFT.md#val-cqtfrequencies) | `cqt_opts -> real Tensor.t` |
| val | [`defaultCqtOpts`](../sig/STFT.md#val-defaultcqtopts) | `cqt_opts` |
| val | [`defaultDeltaOpts`](../sig/STFT.md#val-defaultdeltaopts) | `delta_opts` |
| val | [`defaultGriffinLimOpts`](../sig/STFT.md#val-defaultgriffinlimopts) | `griffin_lim_opts` |
| val | [`defaultIstftOpts`](../sig/STFT.md#val-defaultistftopts) | `istft_opts` |
| val | [`defaultMelFilterbankOpts`](../sig/STFT.md#val-defaultmelfilterbankopts) | `mel_filterbank_opts` |
| val | [`defaultMelSpectrogramOpts`](../sig/STFT.md#val-defaultmelspectrogramopts) | `mel_spectrogram_opts` |
| val | [`defaultMfccOpts`](../sig/STFT.md#val-defaultmfccopts) | `mfcc_opts` |
| val | [`defaultReassignedOpts`](../sig/STFT.md#val-defaultreassignedopts) | `reassigned_opts` |
| val | [`defaultSpectrogramOpts`](../sig/STFT.md#val-defaultspectrogramopts) | `spectrogram_opts` |
| val | [`defaultStftOpts`](../sig/STFT.md#val-defaultstftopts) | `stft_opts` |
| val | [`delta`](../sig/STFT.md#val-delta) | `delta_opts -> real Tensor.t -> real Tensor.t` |
| val | [`griffinLim`](../sig/STFT.md#val-griffinlim) | `griffin_lim_opts -> real Tensor.t -> real Tensor.t` |
| val | [`hzToMel`](../sig/STFT.md#val-hztomel) | `mel_scale -> real -> real` |
| val | [`icqt`](../sig/STFT.md#val-icqt) | `cqt_opts -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`icqtWithLength`](../sig/STFT.md#val-icqtwithlength) | `cqt_opts * int option -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`istft`](../sig/STFT.md#val-istft) | `istft_opts -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`melFilterbank`](../sig/STFT.md#val-melfilterbank) | `mel_filterbank_opts -> real Tensor.t` |
| val | [`melSpectrogram`](../sig/STFT.md#val-melspectrogram) | `mel_spectrogram_opts -> real Tensor.t -> real Tensor.t` |
| val | [`melToHz`](../sig/STFT.md#val-meltohz) | `mel_scale -> real -> real` |
| val | [`mfcc`](../sig/STFT.md#val-mfcc) | `mfcc_opts -> real Tensor.t -> real Tensor.t` |
| val | [`reassignedStft`](../sig/STFT.md#val-reassignedstft) | `reassigned_opts -> real Tensor.t -> {freqs : real Tensor.t, groupDelay : real Tensor.t, instFreq : real Tensor.t, reassigned : real Tensor.t, stft : {im : real, re : real} Tensor.t, times : real Tensor.t}` |
| val | [`spectrogram`](../sig/STFT.md#val-spectrogram) | `spectrogram_opts -> real Tensor.t -> real Tensor.t` |
| val | [`stft`](../sig/STFT.md#val-stft) | `stft_opts -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`synchrosqueezedStft`](../sig/STFT.md#val-synchrosqueezedstft) | `reassigned_opts -> real Tensor.t -> {freqs : real Tensor.t, instFreq : real Tensor.t, squeezed : {im : real, re : real} Tensor.t, times : real Tensor.t}` |
| val | [`vqt`](../sig/STFT.md#val-vqt) | `cqt_opts -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| structure | [`StftStream`](../str/Stft.StftStream.md) |  |

---

<sub>Generated by runedoc from lib/fft/stft.sml; do not edit.</sub>
