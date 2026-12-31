# Fast Fourier Transforms, Harmonic Analysis, NUFFT, and Wavelets

Pure Standard ML '97 arbitrary-length Fast Fourier Transforms, discrete
trigonometric transforms, generalized harmonic transforms, non-uniform FFTs,
window functions, convolution, time-frequency analysis, spectral estimation,
and 1-D/2-D wavelets. (Exact modular NTT lives in `lib/math/poly`.)

`lib/fft` is 100% pure Standard ML '97 with zero C FFI and zero compiler
primitives, and is `RuneOnly`. It provides structured error diagnostics and pre-allocation limits
([`FftError`](str/FftError.md)), pluggable backend hooks ([`FftBackend`](str/FftBackend.md)), and reusable zero-allocation
plans ([`FftPlan`](str/FftPlan.md)) backed by unboxed `RealVector`/`RealArray` Stockham,
split-radix, Rader, and Bluestein kernels.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Numerical computing and statistics

| Signature |  |
| --- | --- |
| [`DCT`](sig/DCT.md) | Discrete Cosine and Sine Transforms (DCT I-IV, DST I-IV) in 1-D, 2-D, and N-D over `F64` and `F32` tensors, plus 50%-overlap TDAC Modified Discrete Cosine Transform (`mdct`, `imdct`, `mdctFrames`, `imdctFrames`). |
| [`FFT`](sig/FFT.md) | High-level N-dimensional Fourier transforms (`fft`, `ifft`, `fft2`, `fftn`, `rfft`, `irfft`, `hfft`, `ihfft`), frequency grids, and spectrum shifts over `F64`/`C128` and `F32`/`C64` tensors. |
| [`FFT_BACKEND`](sig/FFT_BACKEND.md) | Pluggable FFT and trigonometric transform accelerator hook registry. |
| [`FFT_CONV`](sig/FFT_CONV.md) | 1-D, 2-D, and N-D FFT convolution, cross-correlation, autocorrelation, Overlap-Add (`oaConvolve`), Overlap-Save (`osConvolve`), O(1)-memory streaming uniformly partitioned convolution (`PartitionedConv`), and frequency-domain Wiener and Tikhonov deconvolution. |
| [`FFT_ERROR`](sig/FFT_ERROR.md) | Structured diagnostic error codes, exception, and pre-allocation resource limits shared across `lib/fft`, `lib/fft/autograd`, and `lib/fft/plot`. |
| [`FFT_LIMITS`](sig/FFT_LIMITS.md) | Pre-allocation resource bounds shared across `lib/fft`, `lib/fft/autograd`, and `lib/fft/plot` to guard against oversized plans, NUFFT grids, and wavelet/STFT segment bombs. |
| [`FFT_PLAN`](sig/FFT_PLAN.md) | Reusable immutable 1-D FFT plans, prime/smooth length helpers, and zero-allocation in-place / out-of-place execution over unboxed arrays and mutable tensors. |
| [`FFT_PRETTY`](sig/FFT_PRETTY.md) | Structured `lib/pretty` layout formatters and string summaries for FFT plans, resource limits, backend descriptors, window metrics, wavelet families and packet trees, streaming state, and spectral peak tables. |
| [`FFT_REPL`](sig/FFT_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for FFT plans, wavelet packet trees, streaming convolution/STFT state, NUFFT plans, and Chirp-Z plans. |
| [`FGT`](sig/FGT.md) | Fast Gauss Transform ([`FGT`](sig/FGT.md)) and Improved Fast Gauss Transform (`IFGT`) evaluating `G(y_j) = sum_i q_i * exp(-\|\|y_j - x_i\|\|_2^2 / h^2)` in `O(N + M)` time within a requested error tolerance `eps`. |
| [`HARMONIC`](sig/HARMONIC.md) | Generalized harmonic transforms: Chirp-Z Transform (`czt`, `cztPlan`, `zoomFft`), Discrete Hartley Transform (`dht`, `idht`, `dht2`, `dhtn`), Fast Walsh-Hadamard Transform (`fwht`, `ifwht`, `fwhtI64`, `fwhtIntInf`), and Hamilton's FFTLog Fast Hankel Transform (`fhtLog`, `ifhtLog`, `fhtOffset`). |
| [`NUFFT`](sig/NUFFT.md) | 1-D, 2-D, and 3-D Non-Uniform Fast Fourier Transforms (Types 1, 2, and 3) using the FINUFFT Exponential-of-Semicircle (`ES`) spreading kernel and Gauss-Legendre Fourier deconvolution over unboxed `C128` and `F64` tensors. |
| [`SPECTRAL`](sig/SPECTRAL.md) | Spectral estimation (`periodogram`, `welch`, `csd`, `coherence`, `tfestimate`, `multitaperPsd`), unevenly sampled periodograms (`lombScargle`, `lombScargleFast`, `lombScargleFap`), analytic signals (`hilbert`, `envelope`, `instantaneousFreq`), cepstral and phase tools (`realCepstrum`, `complexCepstrum`, `minimumPhase`, `unwrap`, `groupDelay`, `resample`), and spectral descriptors (`spectralCentroid`, `spectralBandwidth`, `spectralRolloff`, `spectralFlatness`, `spectralEntropy`). |
| [`SPECTRAL_WINDOW`](sig/SPECTRAL_WINDOW.md) | Window functions (scipy.signal.windows catalog plus Planck-taper, Sine, Kaiser-Bessel-Derived, Vorbis, and Custom), Slepian DPSS tapers via `Lapack.eigh`, window figures of merit, and COLA/NOLA overlap checks. |
| [`STFT`](sig/STFT.md) | Short-Time Fourier Transform (`stft`, `istft`, `spectrogram`), O(1)-memory streaming `StftStream` analyzer and synthesizer, Fast Griffin-Lim phase reconstruction (`griffinLim`), Auger-Flandrin reassigned and synchrosqueezed STFT (`reassignedStft`, `synchrosqueezedStft`), Constant-Q / Variable-Q Transforms (`cqt`, `icqt`, `vqt`), and Mel filterbanks / MFCC / Savitzky-Golay delta features (`hzToMel`, `melToHz`, `melFilterbank`, `melSpectrogram`, `mfcc`, `delta`). |
| [`WAVELET`](sig/WAVELET.md) | 1-D, 2-D, and 3-D discrete, stationary, MODWT, packet, Sweldens lifting, and FFT-accelerated continuous wavelet transforms, shrinkage denoising, and Torrence-Compo Cone-of-Influence. |

---

<sub>Generated by runedoc; do not edit.</sub>
