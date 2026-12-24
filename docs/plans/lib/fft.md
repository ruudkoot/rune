# Roadmap: Pure Standard ML '97 Fast Fourier Transforms, Harmonic/Wavelet Analysis, Exact NTT, NUFFT, Differentiable Spectral Ops & Visualizations (`lib/fft`, `lib/fft/autograd`, `lib/fft/plot`)

**Status:** Complete (`M0`–`M20`, 2026-12-23; all nine architectural decisions `D1`–`D9` resolved with the owner via `/grill-me`, fulfilling `CAP-A049` of `docs/plans/lib/missing1.md` and Layer 1 mathematical unification under `docs/plans/math/math.md`, verified through `make docs && make check-docs`, `bin/rune-test` across `tensor`, `autograd`, `astro`, `fft`, `fft/autograd`, `fft/plot`, 16 MiB `lib/fft/@bomb-bound`, `repl/default`, `bin/rune-external fftconf --require-oracles`, and `bin/rune-external astroconf --no-oracle`).

Building on Rune's native unboxed N-dimensional tensor engine (`lib/tensor`: `RealVector`/`RealArray`-backed `Tensor.f64` and interleaved `Tensor.c128`, packed `Tensor.f32`/`Tensor.c64`, full `Lapack.eigh`), floating-point special functions (`lib/math/float`: `Special.besselI0`, `Special.sincPi`, `Complex.t`), dynamic reverse-mode automatic differentiation (`lib/autograd`), deterministic splittable PRNG (`lib/random`), Wadler–Lindig pretty-printer (`lib/pretty`), and native vector/statistical plotting (`lib/plot`, `lib/viz`) — while keeping `runtime/`, `src/isa/`, all compiler-required libraries (`lib/basis`, `lib/collections`, `lib/binary`, `lib/unicode`, `lib/digest`, `lib/compiler`), all `*.plan` build plans, and [libhosts.sml](../../../tests/runner/libhosts.sml) **completely untouched** — this roadmap specifies **three strictly acyclic, `RuneOnly`, 100% pure-SML '97, zero-FFI (`no _prim`) libraries in `Area: Mathematics, time, and finance` (`lib/fft`, `lib/fft/autograd`, `lib/fft/plot`)** together with targeted lower-layer unifications in **`lib/tensor` (`M1`)**, **`lib/autograd` (`M2`)**, and **`lib/astro` (`M14`)**:

1. **Lower-Layer Mathematical & Autograd Unification (`M1`–`M2`, `RuneOnly`, zero `rune.plan` / bootstrap churn):**
   - **`lib/tensor` (`M1`):** Add $O(1)$ zero-copy interleaved `RealVector.vector` bridges for `Tensor.c128` (`Tensor.fromComplex128RealVector`, `Tensor.toComplex128RealVector`, mirroring `fromRealVector`/`toRealVector`) plus `Tensor.angleC64`, eliminating per-element record boxing across all complex FFT kernels.
   - **`lib/autograd` (`M2`):** Extend `Autograd` natively to track `C128` (`Autograd.c128`) and `C64` (`Autograd.c64`) complex tensor variables using the **PyTorch conjugate-Wirtinger convention** ($g_z = 2\,\partial L/\partial\bar{z} = \partial L/\partial x + i\,\partial L/\partial y$), covering complex arithmetic, reductions, `matmul`/`einsum`, shape ops, `conj`/`realPart`/`imagPart`/`makeComplex`/`absC`/`absSqC`/`angleC`, `exp`/`log`/trig, both 1st-order and higher-order (`withCreateGraph true`) differentiation, and complex finite-difference verification in `GradCheck`.
2. **Pure-Numeric Harmonic, Spectral & Wavelet Core (`lib/fft` — `15` sealed demand-loaded modules, zero FFI, zero DB, zero audio, zero graphics):**
   - **Diagnostics, DoS Bounds & Pluggable Backend Hooks (`FftError`, `FftBackend`):** Structured `FftError` taxonomy and pre-allocation `FftLimits` caps (`maxElements`, `maxPlanBytes`, `maxRank`, `maxNufftGrid`, `maxSegments`, `maxWaveletLevel`), plus a pluggable `FFT_BACKEND` hook registry (`registerBackend`, `withBackend`, `minSize`, matching `Blas.backend`/`Lapack.backend`/`NnBackend.backend`) ready for a future `lib/fft/fftw` (`libfftw3`/`libfftw3f`/vDSP/cuFFT) adapter with zero API churn.
   - **Arbitrary-$N$ FFT Engine & Reusable Plans (`FftPlan`, `Fft`):** True $O(N \log N)$ transforms for **every** positive length $N$ via unrolled Stockham/DIT codelets for radices **2, 3, 4, 5, 7, 8**, **split-radix** for powers of 2, **Rader's algorithm** for medium prime factors, and **Bluestein's chirp-z transform** for general/large primes; true half-length $N/2$ packed real-to-complex / complex-to-real (`rfft`/`irfft`) and Hermitian (`hfft`/`ihfft`) transforms; 1-D, 2-D, and batched N-D `Tensor` transforms across `F64`/`C128` and `F32`/`C64` (arbitrary `axes`, NumPy/SciPy pad/truncate `s`, all 4 `norm` modes `Backward | Ortho | Forward | Unnormalized`, `fftfreq`/`rfftfreq`/`fftshift`/`ifftshift`/`nextFastLen`/`prevFastLen`); PLUS explicit reusable immutable **`FftPlan.t`** with zero-allocation in-place `RealArray.array` and `Tensor.Mut.t` execution.
   - **Trigonometric & Lapped Transforms (`Dct`):** All 8 real-to-real discrete cosine and sine transforms (**DCT-I, II, III, IV** and **DST-I, II, III, IV**) in 1-D, 2-D, and N-D (`F64`/`F32`, all 4 `norm` modes matching `scipy.fft` and FFTW `REDFT`/`RODFT`) via $O(N \log N)$ Makhoul/FFT reductions, plus **50%-overlap TDAC MDCT / IMDCT** (Sine, Kaiser-Bessel-Derived, and Vorbis windows).
   - **Generalized Harmonic Transforms (`Harmonic`):** **Chirp-Z Transform & Zoom FFT** (`czt`, `zoomFft`), **Discrete Hartley Transform** (`dht`, `dht2`, `dhtn` — FFTW `DHT` compatible), **Fast Walsh–Hadamard Transform** (`fwht`/`ifwht` in `Natural`, `Sequency`, and `Dyadic` orders over `F64`, `I64`, and `IntInf`), and **Hamilton FFTLog Fast Hankel Transform** (`fhtLog`, `ifhtLog`, `fhtOffset` matching `scipy.fft.fht`).
   - **Non-Uniform Fast Fourier Transforms (`Nufft`):** 1-D, 2-D, and 3-D **NUFFT Types 1, 2, and 3** (FINUFFT-style exponential-of-semicircle `ES` spreading kernel + oversampled FFT + analytical/quadrature deconvolution weights, configurable tolerance $\varepsilon \in [10^{-15}, 10^{-1}]$, reusable plans, batched transforms).
   - **Exact Modular Number-Theoretic Transform (`Ntt`):** Exact radix-2 / mixed-radix NTT over prime fields $\mathbb{Z}/p\mathbb{Z}$ with fast native 63-bit/Word64 Montgomery/Barrett arithmetic for standard NTT-friendly primes ($998244353$, $2281701377$, $2013265921$, $469762049$, 60-bit primes), arbitrary `IntInf` prime NTT, exact modular polynomial convolution (`convolveMod`), **3-prime CRT exact `IntInf` convolution (`convolveExact`)**, and arbitrary-modulus convolution (`convolveArbitraryMod`).
   - **Window Catalog & Slepian Tapers (`SpectralWindow`):** Complete `scipy.signal.windows` catalog (`Boxcar`, `Triangular`, `Bartlett`, `Hann`, `Hamming`, `Blackman`, `BlackmanHarris`, `Nuttall`, `FlatTop`, `BartlettHann`, `Bohman`, `Parzen`, `Cosine`, `Tukey`, `Kaiser`, `Gaussian`, `GeneralGaussian`, `GeneralHamming`, `GeneralCosine`, `DolphChebyshev`, `Lanczos`, `Exponential`, `Taylor`, `PlancksTaper`, `Sine`, `Kbd`, `Vorbis`), `Periodic`/`Symmetric` modes, **DPSS / Slepian tapers** via `Lapack.eigh`, and window figures of merit (`coherentGain`, `enbw`, `processingGain`, `scallopingLoss`, `checkCola`, `checkNola`).
   - **FFT Convolution, Correlation & Deconvolution (`FftConv`):** 1-D, 2-D, and N-D circular and linear (`Full`/`Same`/`Valid`) FFT convolution, cross-correlation & autocorrelation (`correlate`, `autocorr`, `xcorr`), Overlap-Add (`oaConvolve`), Overlap-Save (`osConvolve`), $O(1)$-memory stateful streaming **Uniformly Partitioned Convolution (`PartitionedConv`)**, and 1-D/2-D **Wiener & Tikhonov deconvolution**.
   - **Time-Frequency, CQT & Mel/MFCC (`Stft`):** 1-D `stft`/`istft` (COLA/NOLA dual synthesis window matching `scipy.signal`), $O(1)$-memory streaming **`StftStream`**, spectrograms, fast momentum **Griffin–Lim** phase reconstruction, **Reassigned & Synchrosqueezed STFT**, **Constant-Q & Variable-Q Transforms (`cqt`/`icqt`/`vqt`)**, and **Mel Filterbanks / MFCC / Delta features** (Slaney & HTK scales, zero `lib/audio` dependency).
   - **Spectral Estimation & Analytic Signals (`Spectral`):** Periodogram, **Welch PSD** (`Density`/`Spectrum`, detrending, mean/median averaging, $\chi^2$ confidence intervals), Cross-Spectral Density (`csd`), Magnitude-Squared Coherence (`coherence`), Transfer Function (`tfestimate`), **Thomson Multitaper PSD** (with adaptive weighting & harmonic F-test), direct & fast Press–Rybicki $O(N \log N)$ **Lomb–Scargle** periodogram for unevenly sampled data, **Hilbert transform** & analytic signal (envelope/instantaneous frequency), real & complex **cepstrum** + minimum-phase reconstruction, phase **`unwrap`**, **`groupDelay`**, bandlimited Fourier **`resample`**, and spectral descriptors (centroid, bandwidth, rolloff, flatness, entropy).
   - **1-D & 2-D Wavelet Transforms (`Wavelet`):** Exact filter banks (`Haar`, Daubechies `db1`–`db20`, Symlets `sym2`–`sym20`, Coiflets `coif1`–`coif5`, Biorthogonal `bior*` incl. CDF 9/7 `bior4.4`, Reverse-Biorthogonal `rbio*`, `dmey`, and custom filter banks), all 7 `PyWavelets` boundary extension modes (`Zero`, `Constant`, `Symmetric`, `Reflect`, `Periodic`, `Periodization`, `Smooth`), single/multi-level 1-D & 2-D DWT/IDWT (`dwt`/`idwt`/`wavedec`/`waverec`/`dwt2`/`wavedec2`), Stationary Wavelet Transform (`swt`/`iswt`/`swt2`), Wavelet Packets (`wpdec`/`wprec`), shrinkage denoising (`VisuShrink`/`BayesShrink`/`SureShrink`), and FFT-accelerated **Continuous Wavelet Transform (`cwt`)** (`Morlet`, `ComplexMorlet`, `Ricker`, `Paul`, `Dog`, `Shannon`) with Cone-of-Influence (`coi`).
   - **Formatting & REPL Integration (`FftPretty`, `FftRepl`):** Structured `Pretty.doc` summaries for plans, factorizations, window metrics, spectral peak tables, wavelets, NUFFT plans, and NTT moduli, plus automatic `Compiler.addPrettyPrinter` hooks in `REPL_LIBS`.
3. **Cross-Library Deduplication (`M14`):**
   - Replace `lib/astro`'s private 376-line `lib/astro/astro_fft.sml` with `lib/fft` (`FftPlan`) inside `Healpix` spherical harmonic transforms, removing duplicate FFT code and upgrading HEALPix ring transforms to mixed-radix + half-length RFFT.
4. **Differentiable Spectral & Wavelet Primitives (`lib/fft/autograd` — `1` sealed demand-loaded module):**
   - `GradFft` over native complex `lib/autograd`: exact first- and higher-order conjugate-Wirtinger differentiable `fft`/`ifft`/`fft2`/`fftn`/`rfft`/`irfft`/`rfft2`/`rfftn`/`hfft`/`ihfft`/`dct`/`idct`/`dst`/`idst`/`stft`/`istft`/`melSpectrogram`/`fftConvolve`/`dwt`/`wavedec` (`F64`/`C128` and `F32`/`C64`), enabling spectral losses, Fourier Neural Operators, and differentiable signal processing in `lib/nn` and scientific workflows.
5. **Publication-Grade Spectral Visualizations (`lib/fft/plot` — `2` sealed demand-loaded modules):**
   - `FftPlotTheme` and `FftPlot` over `lib/plot` and `lib/viz`: Welch/Multitaper/Lomb-Scargle PSD with CI bands and peak markers, dual-panel Bode magnitude/phase/group-delay plots, coherence plots, STFT/Reassigned/CQT/Mel spectrograms with dB colorbars, CWT scalograms with Cone-of-Influence overlays, DWT subband waterfalls, multi-window time/dB frequency-response comparisons, and 2-D shifted log-magnitude spectra (exportable to SVG, PNG, and PDF).
6. **Explicit Non-Goals (Clean Boundaries with Adjacent `missing1.md` Part A Libraries):**
   - **Native C/Fortran FFT FFI adapters** (`libfftw3`, `libfftw3f`, Apple vDSP, Intel MKL DFTI, PocketFFT, cuFFT) belong to a dedicated future `lib/fft/fftw` roadmap plugging cleanly into `FftBackend.registerBackend` (`D1`).
   - **Audio-domain DSP** (IIR/FIR biquad/Butterworth/Chebyshev/elliptic filter design, parametric EQ, dynamics compressors/limiters, phase-vocoder time-stretch/pitch-shift, ITU-R BS.1770 / EBU R128 LUFS loudness, and oscillators/ADSR) belongs exclusively to future `lib/audio/dsp` (`CAP-A063`), which will consume `lib/fft`.
   - **RF baseband modulation/demodulation & hardware SDR** belongs exclusively to `lib/sdr` (`CAP-A014`), which will consume `lib/fft`.
   - **Specialized integer/arbitrary-precision transforms already owned elsewhere** remain untouched in place: `lib/jpeg/jpeg_dct.sml` (13-bit fixed-point IJG LLM 8×8 DCT), `lib/audio/audio_resample.sml` (lightweight Kaiser-sinc polyphase resampler keeping `lib/audio` independent of `lib/fft`), and `lib/math/poly/poly.sml` (`PolyCtx.fft` arbitrary-precision `ComplexBall.t` FFT for PARI/GP compatibility).
   - **VM/ISA SIMD instructions** (`runtime/`, `src/isa/`) and **non-Rune SML '97 host compilers** (`MLton`, `Poly/ML`, `SML/NJ`, `MLKit`) are outside scope (`lib/fft*`, `lib/tensor`, `lib/autograd`, and `lib/astro` are all `RuneOnly`).

---

## Critical Review of `missing1.md` (`CAP-A049`) & Ecosystem Alignment

Examining `CAP-A049` in `docs/plans/lib/missing1.md` against the live Rune codebase (where `lib/tensor`, `lib/math/float`, `lib/autograd`, `lib/astro`, `lib/plot`, and `lib/audio` are now complete) surfaced five architectural tensions that this roadmap deliberately resolves:

1. **100% Pure SML '97 + Pluggable `FFT_BACKEND` Hooks vs. Mandatory `libfftw3` FFI (`D1`):** `missing1.md` sketched a hybrid model requiring `ffi/runtime` and `libfftw3`. Following the exact pattern proven in `lib/tensor` (`D5`), `lib/nn`, `lib/ml`, `lib/astro`, `lib/bio`, `lib/chem`, and `lib/gis`, keeping `lib/fft` 100% pure SML with zero `ffi/runtime` dependency makes it universally portable, GC-safe, zero-copy over Rune's unboxed `RealVector`/`RealArray`, and usable everywhere (including `lib/astro` and REPL) while defining clean `FftBackend.backend` hooks for any future `lib/fft/fftw` FFI plugin — and using the locally installed `libfftw3.so.3` (FFTW 3.3.10) directly as a live external conformance oracle in `bin/rune-external fftconf`!
2. **Closing the Missing Wavelet, NUFFT, NTT, CQT & MFCC Gaps Cleanly (`D4`, `D5`):** `missing1.md` had no standalone `lib/wavelet` entry, and downstream consumers (`lib/audio/dsp`, `lib/sdr`, `lib/cv`, `lib/astro`, `lib/ml`, `lib/nn`) need Wavelets (DWT/SWT/CWT), NUFFT, exact modular NTT, MDCT, CQT, and Mel/MFCC alongside FFT/DCT/Welch. Housing each in its own demand-loaded module under `lib/fft` gives complete harmonic & time-frequency coverage with zero extra load cost for callers who only use `Fft` or `Dct`.
3. **Eliminating Complex Boxing via `M1` `lib/tensor` Zero-Copy C128 Bridges (`D3`, `D7`):** `lib/tensor` already backs `Tensor.c128` internally with unboxed interleaved `RealVector`/`RealArray`, yet only exposed `fromRealVector`/`toRealVector` for `f64` (requiring boxed `complex128 vector` conversion via `toVector`/`fromVector` for `c128`). Adding `Tensor.fromComplex128RealVector` and `Tensor.toComplex128RealVector` in `M1` makes `lib/fft` 100% zero-copy on both `Tensor.f64` and `Tensor.c128`!
4. **Native Complex Wirtinger Differentiation in `lib/autograd` (`D2`, `D7`, `D8`):** Inspecting `lib/autograd/autograd.sml` showed that `Autograd` currently accepts only real float dtypes (`F64`/`F32`/`F16`/`BF16`). Upgrading `lib/autograd` in `M2` to natively support `C128`/`C64` under the PyTorch conjugate-Wirtinger convention lets `lib/fft/autograd` expose idiomatic, statically typed `c128 Autograd.var` / `c64 Autograd.var` spectral transforms (supporting both 1st-order and higher-order differentiation) while keeping `lib/fft` core completely independent of `lib/autograd`.
5. **Deduplicating `lib/astro/astro_fft.sml` Without Bloating `lib/audio` or `lib/jpeg` (`D7`):** `lib/astro/astro_fft.sml` currently carries a private 376-line radix-2 + Bluestein FFT used by `Healpix`. Migrating `Healpix` onto `lib/fft` (`FftPlan`) in `M14` honors `docs/plans/math/math.md`'s zero-duplication principle and accelerates HEALPix ring transforms with mixed-radix + half-length RFFT, while leaving `lib/audio` (lightweight resampler), `lib/jpeg` (fixed-point integer 8×8 DCT), and `lib/math/poly` (`ComplexBall.t` FFT) untouched.

---

## Owner-Confirmed Architectural Decisions (`D1`–`D9`)

| ID | Branch | Confirmed Decision |
|---|---|---|
| **D1** | **Implementation model & backend hooks** | **100% Pure SML '97** core with pluggable **`FFT_BACKEND`** hooks (`registerBackend`, `withBackend`, `minSize`, matching `Blas.backend`/`Lapack.backend`/`NnBackend`); zero `ffi/runtime`, zero `_prim`, zero `runtime/`/`src/isa/` changes; `RuneOnly`; defer any `lib/fft/fftw` FFI adapter to a future roadmap while using locally installed `libfftw3.so.3` (FFTW 3.3.10) as a live conformance oracle. |
| **D2** | **Package layering & canonical Area** | Three strictly acyclic `RuneOnly` libraries in **`Area: Mathematics, time, and finance`**: lean pure-numeric **`lib/fft`** core (`15` sealed demand-loaded modules), **`lib/fft/autograd`** (`1` sealed module `GradFft` over `lib/autograd`), and **`lib/fft/plot`** (`2` sealed modules `FftPlotTheme`, `FftPlot` over `lib/plot` & `lib/viz`). |
| **D3** | **Data types, precision tiers & Plan API** | **Dual-layer Tensor + Plan API** across **`F64`/`C128`** and **`F32`/`C64`**: high-level N-D `Tensor` transforms (matching `numpy.fft`/`scipy.fft` `axes` & shape-pad/truncate `s`; `F32`/`C64` executed in unboxed `F64` scratch and packed back with dedicated `F32`/`C64` backend hooks) PLUS reusable immutable **`FftPlan.t`** with zero-allocation 1-D `RealVector`/`RealArray` and `Tensor.Mut` in-place execution. |
| **D4** | **Transform families & algorithmic breadth** | **Full Fourier, Harmonic, Exact Modular & Wavelet Suite**: Core arbitrary-$N$ C2C (mixed-radix 2/3/4/5/7/8 + split-radix + Rader + Bluestein), half-length $N/2$ RFFT/IRFFT & HFFT/IHFFT, 1D/2D/ND; all 8 DCT I–IV & DST I–IV + 50%-overlap TDAC MDCT/IMDCT; Chirp-Z (`czt`/`zoomFft`), DHT, FWHT, Hamilton FFTLog Fast Hankel; 1D/2D/3D **NUFFT Types 1–3** (FINUFFT ES kernel); exact modular **NTT** (`Word64` Montgomery/Barrett + arbitrary `IntInf` + 3-prime CRT convolution); and 1D/2D **Wavelets** (Haar, `db1`–`db20`, `sym2`–`sym20`, `coif1`–`coif5`, `bior*`/`rbio*` incl. CDF 9/7, `dmey`, DWT/IDWT/SWT/Packets/Denoising + FFT-based CWT Morlet/ComplexMorlet/Ricker/Paul/DOG/Shannon). |
| **D5** | **Spectral analysis, convolution & time-frequency** | **Complete Domain-Agnostic Spectral Suite PLUS CQT & Mel/MFCC**: full `scipy.signal.windows` catalog + `Lapack.eigh` DPSS/Slepian tapers + window metrics; 1D/2D/ND `FftConv` + overlap-add/save + $O(1)$-memory streaming `PartitionedConv` + Wiener/Tikhonov deconvolution; STFT/ISTFT + streaming `StftStream` + Griffin–Lim + Reassigned/Synchrosqueezed STFT; Periodogram, Welch PSD (+ $\chi^2$ CIs), CSD, Coherence, Transfer Function, Thomson Multitaper PSD, direct & fast Press–Rybicki Lomb–Scargle, Hilbert analytic signal, real/complex cepstrum & minimum phase, phase `unwrap`, `groupDelay`, Fourier `resample`, spectral descriptors, **Constant-Q Transform (`Cqt`)**, and **Mel Filterbanks / MFCC** (zero `lib/audio` dependency; IIR/EQ/dynamics/LUFS remain in future `lib/audio/dsp`). |
| **D6** | **Conventions, normalization & edge cases** | NumPy/SciPy/FFTW-standard conventions: forward sign $e^{-2\pi i j k / N}$; `norm` modes `Backward` (default), `Ortho`, `Forward`, and `Unnormalized` across FFT, DCT, and DST; `irfft` defaults to even $2(m-1)$ with optional explicit `n`; raise `FftError(InvalidLength)` on length-0 transformed axes (allow length-0 batch axes returning zero-size tensors); propagate IEEE `NaN`/`Inf` in core transforms while failing fast with `NonFiniteInput` in iterative/spectral routines (DPSS, NUFFT, Griffin–Lim, Lomb–Scargle, Welch detrend); enforce `FftLimits` pre-allocation caps everywhere. |
| **D7** | **Cross-library refactors** | (1) **`lib/tensor` (`M1`)**: add zero-copy `C128` interleaved `RealVector` bridges (`fromComplex128RealVector`, `toComplex128RealVector`) + `angleC64`; (2) **`lib/autograd` (`M2`)**: extend natively to `C128`/`C64` variables with Wirtinger adjoints; (3) **`lib/astro` (`M14`)**: replace private 376-line `astro_fft.sml` with `lib/fft` (`FftPlan`) in `Healpix`. Leave `lib/jpeg`, `lib/audio`, and `lib/math/poly` untouched. |
| **D8** | **Complex Autograd Wirtinger convention** | **PyTorch conjugate-Wirtinger convention**: `gradOf t z` returns $2\,\partial L/\partial\bar{z} = \partial L/\partial x + i\,\partial L/\partial y$ (steepest ascent for real scalar loss $L$, so gradient descent is $z \leftarrow z - \eta g_z$); `backward` requires a real scalar loss (complex cotangents via `backwardWith`); support both 1st-order and higher-order (`withCreateGraph true`) complex differentiation across `C128`/`C64` plus `GradCheck` complex finite-difference verification. |
| **D9** | **Plotting, REPL, bomb proof, examples & oracles** | `FftRepl` in `REPL_LIBS`; full `lib/fft/plot` (PSD/CI, Bode mag/phase/group-delay, coherence, STFT/CQT/Mel spectrogram, CWT scalogram + COI, DWT subbands, window frequency response, 2-D spectrum); 16 MiB `lib/fft/@bomb-bound` (10+ DoS caps + >1M-sample streaming `PartitionedConv` & `StftStream`); 8 `RuneOnly` examples in `examples/fft/`; and 3-tier **`bin/rune-external fftconf`** (Tier 1 offline identities/KATs, Tier 2 live 4-engine **FFTW 3.3.10** + **NumPy 1.26 / SciPy 1.11** + **SymPy 1.12 / mpmath 1.2** + **R / PARI-GP**, optional Tier 3 `pywt`/`librosa`/`finufft`/`torch` when present). |

---

## Status & Milestone DAG (`M0`–`M20`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Owner-approved roadmap promoted to `docs/plans/lib/fft.md` | Owner `/grill-me` approval | Complete |
| **M1** | **Lower-Layer `lib/tensor` Zero-Copy Complex Views:** add `Tensor.fromComplex128RealVector`, `Tensor.toComplex128RealVector`, and `Tensor.angleC64` in `lib/tensor`; add unit tests and re-verify `tensor` + dependents | M0 | Complete |
| **M2** | **Native Complex `C128`/`C64` Wirtinger Autograd (`lib/autograd`):** extend `Autograd` to track `C128`/`C64` under PyTorch conjugate-Wirtinger calculus (`conj`, `realPart`, `imagPart`, `makeComplex`, `absC`, `absSqC`, `angleC`, complex arithmetic/reductions/matmul/einsum/shape/exp/log/trig, 1st-order + higher-order `withCreateGraph`, real-scalar `backward` guard + complex `backwardWith`), extend `GradCheck` with complex finite-difference verification, re-verify `autograd` + `nn` | M1 | Complete |
| **M3** | **`lib/fft` Foundations & Core 1-D FFT Kernels (`FftError`, `FftBackend`, `fft_kernels.sml`):** `lib/fft/{library.build,README.md}`, structured error codes & `FftLimits` pre-allocation guards, `FftBackend` hook registry, unrolled Stockham/DIT codelets for radices 2/3/4/5/7/8, split-radix powers-of-2, Rader's prime-length convolution, Bluestein chirp-z arbitrary-$N$, and true $N/2$ even-length RFFT packing | M1 | Complete |
| **M4** | **Reusable Plans & High-Level N-D FFT (`FftPlan`, `Fft`):** immutable `FftPlan` (`planC128`, `planRfft`, `planDct`, `planDst`, `factorize`, `planInfo`, zero-allocation `exec*Into` on `RealArray`/`Tensor.Mut`), high-level 1D/2D/ND `Fft` (`fft`/`ifft`/`rfft`/`irfft`/`hfft`/`ihfft` across `F64`/`C128`/`F32`/`C64`, arbitrary `axes`, shape `s` pad/truncate, all 4 norms, `fftfreq`/`rfftfreq`/`fftshift`/`ifftshift`/`nextFastLen`/`prevFastLen`, `FftBackend` dispatch) | M3 | Complete |
| **M5** | **Trigonometric & Lapped Transforms (`Dct`):** all 8 DCT-I..IV and DST-I..IV in 1D/2D/ND (`F64`/`F32`, all 4 norms matching SciPy/FFTW `REDFT`/`RODFT`) via $O(N \log N)$ FFT reductions + 50%-overlap TDAC `mdct`/`imdct` (`mdctFrames`/`imdctFrames`, Sine/KBD/Vorbis windows) | M4 | Complete |
| **M6** | **Generalized Harmonic Transforms (`Harmonic`):** Chirp-Z (`czt`, `cztPlan`, `cztPoints`, `zoomFft`), Discrete Hartley (`dht`, `idht`, `dht2`, `dhtn`), Fast Walsh–Hadamard (`fwht`, `ifwht` in `Natural`/`Sequency`/`Dyadic` over `F64`/`I64`/`IntInf`), and Hamilton FFTLog Fast Hankel (`fhtLog`, `ifhtLog`, `fhtOffset`) | M4 | Complete |
| **M7** | **Non-Uniform FFT (`Nufft`):** 1D, 2D, and 3D NUFFT Types 1, 2, and 3 (FINUFFT exponential-of-semicircle `ES` spreading kernel, oversampled FFT, Gauss–Legendre / analytical Fourier deconvolution weights, configurable tolerance $\varepsilon \in [10^{-15}, 10^{-1}]$, reusable plans, batched execution) | M4 | Complete |
| **M8** | **Exact Modular Number-Theoretic Transform (`Ntt`):** native 63-bit/Word64 Montgomery/Barrett NTT over standard NTT-friendly primes, arbitrary `IntInf` prime NTT with primitive-root verification, `ntt`/`intt`/`convolveMod`, 3-prime CRT exact `IntInf` `convolveExact`, and `convolveArbitraryMod` | M3 | Complete |
| **M9** | **Window Catalog & DPSS/Slepian Tapers (`SpectralWindow`):** complete `scipy.signal.windows` catalog (26+ windows, `Periodic`/`Symmetric`), DPSS/Slepian tapers via `Lapack.eigh` on symmetric tridiagonal matrix with exact concentration ratios $\lambda_k$, and window metrics (`coherentGain`, `enbw`, `processingGain`, `scallopingLoss`, `checkCola`, `checkNola`) | M4 | Complete |
| **M10** | **FFT Convolution, Correlation & Deconvolution (`FftConv`):** 1D/2D/ND circular & linear (`Full`/`Same`/`Valid`) FFT convolution, `correlate`/`correlate2d`/`autocorr`/`xcorr`, Overlap-Add (`oaConvolve`), Overlap-Save (`osConvolve`), $O(1)$-memory streaming `PartitionedConv`, and 1D/2D Wiener & Tikhonov deconvolution | M4 | Complete |
| **M11** | **Time-Frequency, CQT & Mel/MFCC (`Stft`):** 1D `stft`/`istft` (COLA/NOLA dual window), $O(1)$-memory streaming `StftStream`, spectrogram, fast momentum Griffin–Lim (`seed`), Reassigned & Synchrosqueezed STFT, Constant-Q / Variable-Q (`cqt`/`icqt`/`vqt`), and Mel filterbanks / `melSpectrogram` / `mfcc` / `delta` | M5, M9, M10 | Complete |
| **M12** | **Spectral Estimation & Analytic Signals (`Spectral`):** Periodogram, Welch PSD (`Density`/`Spectrum`, detrending, mean/median, $\chi^2$ CIs), CSD, Coherence, Transfer Function (`H1`/`H2`), Thomson Multitaper PSD (uniform & adaptive + harmonic F-test), direct & fast Press–Rybicki $O(N \log N)$ Lomb–Scargle, Hilbert analytic signal (envelope/inst. frequency), real/complex cepstrum & minimum phase, phase `unwrap`, `groupDelay`, Fourier `resample`, and spectral descriptors | M4, M9, M11 | Complete |
| **M13** | **1-D & 2-D Wavelet Transforms (`Wavelet`):** exact filter banks (`Haar`, `db1`–`db20`, `sym2`–`sym20`, `coif1`–`coif5`, `bior*`/`rbio*` incl. CDF 9/7, `dmey`, custom), all 7 boundary extension modes, 1D/2D `dwt`/`idwt`/`wavedec`/`waverec`/`swt`/`iswt`, `wpdec`/`wprec`, VisuShrink/BayesShrink/SureShrink denoising, and FFT-based CWT (`Morlet`/`ComplexMorlet`/`Ricker`/`Paul`/`Dog`/`Shannon`) + COI | M4, M10 | Complete |
| **M14** | **Cross-Library Deduplication (`lib/astro`) + Formatting & REPL (`FftPretty`, `FftRepl`):** replace private 376-line `lib/astro/astro_fft.sml` with `lib/fft` (`FftPlan`) in `Healpix` (re-verifying `astro` + `astroconf`); implement `FftPretty` and `FftRepl` wired into `REPL_LIBS` + `tests/repl/library_fft.{in,expected}` | M4, M6, M7, M8, M12, M13 | Complete |
| **M15** | **Differentiable Spectral & Wavelet Primitives (`lib/fft/autograd`):** `GradFft` over native complex `lib/autograd` covering `fft`/`ifft`/`fft2`/`fftn`/`rfft`/`irfft`/`rfft2`/`rfftn`/`hfft`/`ihfft`/`dct`/`idct`/`dst`/`idst`/`stft`/`istft`/`melSpectrogram`/`fftConvolve`/`dwt`/`wavedec` with exact 1st- and higher-order conjugate-Wirtinger adjoints verified via `GradCheck` | M2, M5, M10, M11, M13 | Complete |
| **M16** | **Spectral & Wavelet Visualizations (`lib/fft/plot`):** `FftPlotTheme` (`publication`, `dark`, `scientific`, `audio`) & `FftPlot` (`psdPlot`, `bodePlot`, `coherencePlot`, `spectrogramPlot`, `scalogramPlot`, `waveletSubbandsPlot`, `windowResponsePlot`, `spectrum2dPlot`) | M9, M11, M12, M13 | Complete |
| **M17** | **Unit, QuickCheck Law, Mathematical Identity & 16 MiB Bomb Proof Suites:** `tests/lib/fft/*`, `tests/lib/fft/autograd/*`, `tests/lib/fft/plot/*`, Parseval/shift/convolution/TDAC/COLA/PR/NUDFT/NTT/Wirtinger law suites, and `tests/runner/fft-bomb-bound.sml` (`lib/fft/@bomb-bound`: 10+ DoS caps + >1M-sample streaming `PartitionedConv` & `StftStream` in 16 MiB heap) | M14, M15, M16 | Complete |
| **M18** | **3-Tier Multi-Oracle Conformance Runner (`bin/rune-external fftconf`):** `tests/runner/fftconf.sml` wired into `external-main.sml` & `Makefile` — Tier 1 offline identities & KATs (`--no-oracle`), Tier 2 live 4-engine **FFTW 3.3.10** + **NumPy 1.26 / SciPy 1.11** + **SymPy 1.12 / mpmath 1.2** + **R / PARI-GP** (`--require-oracles`), optional Tier 3 `pywt`/`librosa`/`finufft`/`torch` (`--optional-oracles`) | M17 | Complete |
| **M19** | **8 Standalone `RuneOnly` Examples (`examples/fft/`) & Throughput Benchmarks:** audio STFT/CQT/MFCC, Welch/Multitaper/Lomb-Scargle PSD, 2-D image FFT filtering & Wiener deconvolution, NUFFT MRI/radio-interferometry, exact NTT big-polynomial multiplication, Wavelet denoising & CWT scalogram, differentiable Fourier neural filter via `GradFft`, and HEALPix SHT benchmark | M17 | Complete |
| **M20** | **Repository Wiring, `runedoc` Parity & Final Verification:** `Makefile`, `AGENTS.md`, `tests/runner/{tools,components.tsv,exampleprojects,external-main}.sml`, `docs/lib/{fft,fft-autograd,fft-plot,tensor,autograd,astro}`, `make docs && make check-docs`, full `bin/rune-test` across all touched components, `lib/fft/@bomb-bound`, `test-repl`, and `bin/rune-external fftconf --require-oracles` | M18, M19 | Complete |

```mermaid
flowchart TD
  M0["M0: Roadmap & decisions D1-D9"]
  M1["M1: lib/tensor zero-copy C128 RealVector views"]
  M2["M2: lib/autograd native C128/C64 Wirtinger AD"]
  M3["M3: FftError, FftLimits, FftBackend, 1-D FFT kernels"]
  M4["M4: FftPlan & N-D Fft (C2C/RFFT/HFFT, F64/C128/F32/C64)"]
  M5["M5: Dct (DCT I-IV, DST I-IV, MDCT/IMDCT)"]
  M6["M6: Harmonic (CZT, Zoom-FFT, DHT, FWHT, FFTLog)"]
  M7["M7: Nufft (1D/2D/3D Types 1-3 FINUFFT ES)"]
  M8["M8: Ntt (Word64/IntInf NTT + 3-prime CRT)"]
  M9["M9: SpectralWindow (26+ windows + Lapack DPSS)"]
  M10["M10: FftConv (1D/2D/ND, OA/OS, PartitionedConv, Wiener)"]
  M11["M11: Stft (STFT/ISTFT, StftStream, Griffin-Lim, Synchrosqueeze, CQT, Mel/MFCC)"]
  M12["M12: Spectral (Welch, CSD, Coherence, Multitaper, Lomb-Scargle, Hilbert, Cepstrum)"]
  M13["M13: Wavelet (1D/2D DWT/SWT/Packets/Denoise + CWT/COI)"]
  M14["M14: lib/astro Healpix refactor + FftPretty & FftRepl"]
  M15["M15: lib/fft/autograd (GradFft native Wirtinger AD)"]
  M16["M16: lib/fft/plot (FftPlotTheme & FftPlot)"]
  M17["M17: Unit, QuickCheck, Identities & 16 MiB @bomb-bound"]
  M18["M18: bin/rune-external fftconf (3-tier 4-engine oracles)"]
  M19["M19: 8 RuneOnly Examples & Benchmarks"]
  M20["M20: Repo Wiring, runedoc & Final Verification"]

  M0 --> M1
  M1 --> M2
  M1 --> M3 --> M4
  M4 --> M5 & M6 & M7 & M9 & M10
  M3 --> M8
  M5 & M9 & M10 --> M11
  M4 & M9 & M11 --> M12
  M4 & M10 --> M13
  M4 & M6 & M7 & M8 & M12 & M13 --> M14
  M2 & M5 & M10 & M11 & M13 --> M15
  M9 & M11 & M12 & M13 --> M16
  M14 & M15 & M16 --> M17 --> M18 --> M20
  M17 --> M19 --> M20
```

---

## Dependency Graph (Strictly Acyclic)

```mermaid
flowchart TD
    basis["lib/basis (RealVector, RealArray, Word8Vector, Word64, IntInf, Compiler)"]
    core["lib/collections, lib/binary, lib/rational, lib/random, lib/pretty, lib/io"]
    tensor["lib/tensor (M1: +fromComplex128RealVector, +toComplex128RealVector, +angleC64)"]
    math_float["lib/math/float (Complex, Special.besselI0, Special.sincPi)"]
    autograd["lib/autograd (M2: native C128/C64 Wirtinger AD)"]

    fft["lib/fft (15 modules, Pure SML, RuneOnly, Area: Mathematics, time, and finance)"]
    astro["lib/astro (M14: Healpix uses lib/fft instead of private astro_fft.sml)"]
    fft_autograd["lib/fft/autograd (1 module: GradFft)"]

    viz_plot["lib/color, lib/geom2d, lib/font, lib/image, lib/draw, lib/viz, lib/plot"]
    fft_plot["lib/fft/plot (2 modules: FftPlotTheme, FftPlot)"]

    future["Future: lib/fft/fftw (FFI), lib/audio/dsp, lib/sdr, lib/cv"]

    basis --> core --> tensor --> math_float
    tensor & math_float & core --> fft
    tensor & math_float & core --> autograd
    fft & math_float & core --> astro
    fft & autograd --> fft_autograd
    fft & viz_plot --> fft_plot
    fft -.-> future
```

---

## Mathematical, Numerical & Algorithmic Specifications

### 1. Conventions, Sign, Scaling & Precision Policy (`D3`, `D6`)

For a 1-D sequence $x_0, \dots, x_{N-1} \in \mathbb{C}$ ($N \ge 1$):

$$X_k = \alpha_{\text{fwd}} \sum_{j=0}^{N-1} x_j \, e^{-2\pi i j k / N}, \qquad x_j = \alpha_{\text{inv}} \sum_{k=0}^{N-1} X_k \, e^{+2\pi i j k / N}$$

where $(\alpha_{\text{fwd}}, \alpha_{\text{inv}})$ is determined by `Fft.norm`:

| `norm` | $\alpha_{\text{fwd}}$ | $\alpha_{\text{inv}}$ | Round-trip $\text{IFFT}(\text{FFT}(x))$ | Parseval relation |
|---|---|---|---|---|
| `Backward` *(default)* | $1$ | $1/N$ | $x$ | $\sum \lvert X_k \rvert^2 = N \sum \lvert x_j \rvert^2$ |
| `Ortho` | $1/\sqrt{N}$ | $1/\sqrt{N}$ | $x$ | $\sum \lvert X_k \rvert^2 = \sum \lvert x_j \rvert^2$ |
| `Forward` | $1/N$ | $1$ | $x$ | $\sum \lvert X_k \rvert^2 = \frac{1}{N} \sum \lvert x_j \rvert^2$ |
| `Unnormalized` | $1$ | $1$ | $N \cdot x$ | $\sum \lvert X_k \rvert^2 = N \sum \lvert x_j \rvert^2$ |

- **Real-to-Complex (`rfft` / `irfft`):** For real $x_0, \dots, x_{N-1}$, Hermitian symmetry $X_{N-k} = \overline{X_k}$ leaves $m = \lfloor N/2 \rfloor + 1$ non-redundant complex bins $X_0, \dots, X_{\lfloor N/2 \rfloor}$ (with $X_0 \in \mathbb{R}$, and $X_{N/2} \in \mathbb{R}$ when $N$ is even). `irfft` ignores the imaginary parts of DC (and Nyquist when $N$ is even) just like `numpy.fft.irfft` and `fftw_plan_dft_c2r_1d`, defaulting target length to $2(m - 1)$ when `n = NONE`.
- **Hermitian (`hfft` / `ihfft`):** `hfft` transforms a Hermitian-symmetric spectrum of length $m$ into a real signal of length $n$ (default $2(m - 1)$); `ihfft` is its exact inverse (`hfft(x) = N * irfft(conj(x))` under `Backward` norm, matching `numpy.fft.hfft`).
- **Precision Tiers (`F64`/`C128` & `F32`/`C64`):**
  - `F64`/`C128` kernels operate directly on unboxed `RealArray.array` / `RealVector.vector` (via `Tensor.toRealVector` / `Tensor.toComplex128RealVector`, zero boxing!).
  - `F32`/`C64` transforms first check `FftBackend` (`c64`/`r2cF32`/`c2rF32` hooks); on the pure-SML path they unpack little-endian binary32 slices into unboxed `RealArray.array` (`F64`), execute the unboxed double-precision kernel (delivering superior accuracy on long prime/composite lengths without float32 twiddle drift), and pack back to binary32 via `Tensor.fromBytes` (IEEE RNE).

### 2. Core Arbitrary-$N$ Pure-SML 1-D FFT Engine (`fft_kernels.sml`)

Every plan length $N \ge 1$ is factorized once into $N = r_1 r_2 \cdots r_m$ prioritizing small factors in `{8, 4, 2, 5, 3, 7}` before remaining odd primes $p > 7$:

1. **Power-of-2 Split-Radix & Radix-4/8 Stockham Engine:**
   - Dedicated unrolled butterfly codelets for radices **2, 3, 4, 5, 7, and 8** (using Winograd / Rader minimal-multiply formulas for radices 3, 5, and 7: 2/5/8 real multiplications respectively!).
   - **Auto-sorting Stockham ping-pong** between two unboxed `RealArray.array` buffers eliminates bit-reversal permutation passes and keeps strided reads/writes cache-friendly; for large power-of-2 lengths ($N \ge 64$), **DIF/DIT split-radix** reduces flop count from $5 N \log_2 N$ to $4 N \log_2 N - 6N + 8$.
   - Twiddle tables are computed once at plan time using exact `Math.cos` / `Math.sin` with argument reduction (`k mod n` in `[0, n)` avoiding $2\pi k$ phase drift for large $N$; $O(\log N)$ accuracy ~1–2 ULP!).
2. **True Half-Length $N/2$ Even-Length RFFT Packing:**
   - For even $N = 2M$, pack $z_j = x_{2j} + i x_{2j+1}$ ($j = 0, \dots, M-1$), compute one length-$M$ complex FFT $Z = \operatorname{FFT}_M(z)$, and unpack $X_k$ ($k = 0, \dots, M$) in a single $O(M)$ pass via:
     $$E_k = \tfrac{1}{2}(Z_k + \overline{Z_{M-k}}), \qquad O_k = -\tfrac{i}{2}(Z_k - \overline{Z_{M-k}}), \qquad X_k = E_k + e^{-2\pi i k / N} O_k$$
     cutting runtime and working memory nearly in **half** compared to complex-padding! Odd-$N$ `rfft` runs the specialized real-input mixed-radix path and slices the first $(N+1)/2$ bins.
3. **Rader's Algorithm (Medium Prime Factors $11 \le p \le 2048$ or Prime Powers):**
   - For prime $p$, find a primitive root $g \pmod p$ (deterministic factorization of $p-1$). Reindex non-DC inputs $a_q = x_{g^q \bmod p}$ and twiddles $b_q = e^{-2\pi i g^{-q \bmod (p-1)} / p}$; the prime DFT becomes a cyclic convolution of length $p - 1$ (which is always composite and smooth-padded to $L = \text{nextFastLen}(2(p-1)-1)$ if $p-1$ itself has a large prime factor, or computed directly when $p-1$ is 7-smooth!).
4. **Bluestein's Chirp-Z Algorithm (General Large Primes $p > 2048$ & General `czt`):**
   - Using $jk = \frac{1}{2}(j^2 + k^2 - (k - j)^2)$, rewrite the DFT as a length-$M$ power-of-2 (or 5-smooth `nextFastLen`) convolution with precomputed chirp $w_k = e^{-i \pi (k^2 \bmod 2N) / N}$ (modulo $2N$ computed in `IntInf` to eliminate $k^2$ precision loss for large $N$!).
5. **N-D Batched Contiguous Striding:**
   - Transform along any subset `axes` of an N-D tensor by iterating over outer/inner slices using unboxed `RealArray` line buffers, extracting contiguous innermost-axis slices directly with zero gather overhead and transposing/gathering strided outer axes into cache-resident 1-D line buffers so every 1-D plan executes at full unboxed speed.

### 3. All 8 Real-to-Real DCT / DST Transforms & MDCT (`Dct`)

Following FFTW `REDFT`/`RODFT` and `scipy.fft.{dct,dst}` exact mathematical definitions (unnormalized `Unnormalized` vs SciPy `Backward` factor-of-2 vs `Ortho` unitary matrix $T^T T = I$):

- **DCT-II (Makhoul 1980 $O(N \log N)$ via length-$N$ RFFT):** Permute $y_j = x_{2j}$ for $j < \lceil N/2 \rceil$ and $y_{N-1-j} = x_{2j+1}$, run length-$N$ real FFT $Y = \operatorname{RFFT}(y)$, and multiply by half-sample twiddle $2 \operatorname{Re}\!\left(e^{-i \pi k / (2N)} Y_k\right)$.
- **DCT-III:** Exact transpose/inverse of DCT-II (pre-multiply by $e^{+i \pi k / (2N)}$, length-$N$ `IRFFT`, inverse Makhoul permutation).
- **DCT-I ($N \ge 2$):** Even symmetric extension of length $2(N-1)$ evaluated via length-$2(N-1)$ `RFFT` (or $O(N)$ real-reduction preserving exact symmetry $X_k \in \mathbb{R}$).
- **DCT-IV:** Reduced to length-$N/2$ complex FFT (for even $N$) or length-$2N$ half-shift RFFT (for odd $N$), self-inverse under `Ortho`!
- **DST-I, II, III, IV:** Exact sign-alternation / reversal / odd-extension reductions to DCT-II/III/IV and RFFT (e.g., $\operatorname{DST-II}(x)_k = \operatorname{DCT-II}((-1)^j x_j)_{N-1-k}$, guaranteeing identical $O(N \log N)$ speed and matching `scipy.fft.dst` / FFTW `RODFT00/10/01/11` to $< 10^{-14}$!).
- **MDCT / IMDCT (50%-Overlap TDAC):** For window length $2M$ producing $M$ spectral coefficients:
  $$X_k = \sum_{n=0}^{2M-1} x_n \cos\!\left[\frac{\pi}{M}\!\left(n + \frac{1}{2} + \frac{M}{2}\right)\!\left(k + \frac{1}{2}\right)\right]$$
  computed in $O(M \log M)$ via a single length-$M$ DCT-IV after folding $2M$ samples into $M$ (Malvar's folding identity!), guaranteeing exact Time-Domain Aliasing Cancellation (TDAC) $\text{IMDCT}(\text{MDCT}(w \cdot x))$ for any Princen–Bradley window ($w_n^2 + w_{n+M}^2 = 1$: Sine, KBD, Vorbis).

### 4. Generalized Harmonic Transforms (`Harmonic`)

- **Chirp-Z Transform (`czt`, `zoomFft`):** Evaluates $X_k = \sum_{n=0}^{N-1} x_n A^{-n} W^{nk}$ for $k = 0, \dots, M-1$ via length-$L = \text{nextFastLen}(N + M - 1)$ Bluestein FFT convolution ($A, W \in \mathbb{C}$, `zoomFft` specializing to unit-circle arc $[f_1, f_2]$ matching `scipy.signal.CZT` / `zoom_fft`).
- **Discrete Hartley Transform (`dht`):** $H_k = \sum_{j=0}^{N-1} x_j \left(\cos\frac{2\pi j k}{N} + \sin\frac{2\pi j k}{N}\right) = \operatorname{Re}(X_k) - \operatorname{Im}(X_k)$ computed in one half-length `RFFT` pass (exact parity with FFTW `FFTW_DHT`).
- **Fast Walsh–Hadamard Transform (`fwht`):** In-place $O(N \log N)$ butterfly over $N = 2^m$ with zero multiplications (`Natural` Sylvester, `Dyadic` Paley bit-reversed, and `Sequency` Gray-code-sorted Walsh orderings, across `F64`, `I64`, and `IntInf`).
- **Hamilton FFTLog Fast Hankel Transform (`fhtLog`, `ifhtLog`, `fhtOffset`):** Computes the continuous Hankel transform $A(k) = \int_0^\infty a(r) J_\mu(kr) (kr)\,d\ln r$ on logarithmically spaced grids via biased power-law $r^{-q}$ and Mellin-transform complex Gamma ratio $U_\mu(q + i y) = 2^{q+iy} \frac{\Gamma((\mu + 1 + q + iy)/2)}{\Gamma((\mu + 1 - q - iy)/2)}$ (evaluated via accurate complex Lanczos $\ln\Gamma(z)$) + one RFFT/IRFFT, including exact low-ringing `fhtOffset` selection matching `scipy.fft.fht` / `fhtoffset`!

### 5. Non-Uniform FFT — FINUFFT-Style Types 1, 2, and 3 (`Nufft`)

For non-uniform locations $x_j \in [-\pi, \pi)^d$ ($d \in \{1, 2, 3\}$), strengths $c_j \in \mathbb{C}$, and uniform integer modes $k \in \prod_{r=1}^d [-\lfloor N_r/2 \rfloor, \lceil N_r/2 \rceil - 1]$:

- **Type 1 (NU → U):** $f_k = \sum_{j=0}^{M-1} c_j e^{\pm i k \cdot x_j}$.
- **Type 2 (U → NU):** $c_j = \sum_k f_k e^{\pm i k \cdot x_j}$.
- **Type 3 (NU → NU):** $f_m = \sum_{j=0}^{M-1} c_j e^{\pm i s_m \cdot x_j}$ (via Type 1 spreading into an oversampled auxiliary grid + Type 2 interpolation, Barnett–Magland–af Klinteberg 2019!).
- **Spreading Kernel:** Barnett's **Exponential-of-Semicircle (`ES`)** kernel on $[-1, 1]$:
  $$\psi_\beta(z) = \begin{cases} e^{\beta(\sqrt{1 - z^2} - 1)} & |z| \le 1 \\ 0 & |z| > 1 \end{cases}$$
  with upsampling factor $\sigma = 2.0$, kernel width $w = \lceil -\log_{10}(\varepsilon) \rceil + 1$ ($w \in [2, 16]$), and $\beta = 2.30 \, w$ (tuned per FINUFFT Table 1 to achieve requested relative accuracy $\varepsilon \in [10^{-15}, 10^{-1}]$!).
- **Deconvolution Weights:** 1-D Fourier transform $\hat{\psi}_\beta(\xi) = \int_{-1}^{1} \psi_\beta(z) e^{-i \xi z}\,dz$ computed once at plan time via high-order Gauss–Legendre quadrature ($32$-point GL nodes achieve $< 10^{-15}$ accuracy in microseconds!), applied separably across $d = 1, 2, 3$ dimensions.

### 6. Exact Modular Number-Theoretic Transform (`Ntt`)

- **Native 63-bit / `Word64` Fast NTT:** For prime $p < 2^{62}$ with $N \mid (p - 1)$, perform exact modular multiplication `(a * b) mod p` without 64-bit overflow via 128-bit split-Word64 Barrett/Montgomery reduction (using `Word64` 32×32 → 64 partial products — zero `IntInf` heap allocation in the inner butterfly loop!).
- **Standard Built-In NTT Primes:**
  - $p_1 = 998244353 = 119 \cdot 2^{23} + 1$ ($g = 3$),
  - $p_2 = 2281701377 = 17 \cdot 2^{27} + 1$ ($g = 3$),
  - $p_3 = 2013265921 = 15 \cdot 2^{27} + 1$ ($g = 31$),
  - $p_4 = 469762049 = 7 \cdot 2^{26} + 1$ ($g = 3$),
  - Plus 60-bit prime $p_{60} = 1152921504606830593 = 2^{60} - 2^{14} + 1$ ($g = 5$).
- **3-Prime CRT Exact `IntInf` Convolution (`convolveExact`):** For arbitrary non-negative or signed integer vectors with coefficient product bound $< p_1 p_2 p_3 \approx 4.58 \times 10^{27}$ (or automatic multi-prime extension / Kronecker chunking for arbitrarily large `IntInf` coefficients!), run three native Word64 NTT convolutions in parallel mod $p_1, p_2, p_3$ and reconstruct exact `IntInf` coefficients via Garner's mixed-radix CRT algorithm!
- **Arbitrary `IntInf` Prime NTT:** Supports any prime $p$ with $N \mid (p - 1)$ using `IntInf` modular exponentiation and automatic primitive root discovery/verification.

### 7. Window Catalog, DPSS/Slepian Tapers, STFT, CQT, Mel/MFCC & Spectral Estimation (`SpectralWindow`, `FftConv`, `Stft`, `Spectral`)

- **DPSS / Slepian Tapers (`SpectralWindow.dpss`):** Given length $N$, standardized half-bandwidth $NW$, and number of tapers $K \le \lfloor 2 NW \rfloor$, construct the symmetric tridiagonal Grünbaum commuting matrix $T \in \mathbb{R}^{N \times N}$:
  $$T_{n,n} = \left(\frac{N-1}{2} - n\right)^2 \cos\!\left(\frac{2\pi NW}{N}\right), \qquad T_{n,n+1} = T_{n+1,n} = \frac{(n+1)(N - 1 - n)}{2}$$
  solve its top $K$ eigenvectors via `Lapack.eigh` (applying sign convention $\sum_n v_n^{(k)} \ge 0$ for even $k$ and $\sum_n (N-1-2n) v_n^{(k)} \ge 0$ for odd $k$, matching `scipy.signal.windows.dpss`), and compute exact spectral concentration ratios $\lambda_k = \frac{\int_{-W}^W |V_k(f)|^2 df}{\int_{-1/2}^{1/2} |V_k(f)|^2 df}$ via FFT autocorrelation!
- **Uniformly Partitioned Streaming Convolution (`FftConv.PartitionedConv`):** Splits a long filter $h$ of length $L$ into $P = \lceil L / B \rceil$ frequency-domain blocks of FFT size $2B$ using a circular Frequency-Domain Delay Line (FDL), processing input streams block-by-block with $O(P B)$ memory and **$O(1)$ per-block heap allocation** regardless of stream duration!
- **STFT / ISTFT, Griffin–Lim, Reassigned/Synchrosqueezed STFT, CQT & MFCC (`Stft`):**
  - `stft`/`istft` verify NOLA ($\sum_m w^2[n - mH] > 0$) and apply canonical dual window normalization for machine-precision reconstruction ($< 10^{-14}$).
  - `StftStream` maintains a fixed circular overlap ring buffer for $O(1)$-memory streaming analysis and synthesis.
  - `griffinLim` implements Perraudin's Fast Griffin–Lim (FGLA, momentum $\alpha = 0.99$) with deterministic `seed : Word64.word` or zero-phase initialization.
  - `reassignedStft` & `synchrosqueezedStft` compute Auger–Flandrin instantaneous frequency $\hat{\omega}(t, \omega) = \omega - \operatorname{Im}\!\left(\frac{S_{Dh}(t, \omega)}{S_h(t, \omega)}\right)$ and group delay $\hat{t}(t, \omega) = t + \operatorname{Re}\!\left(\frac{S_{Th}(t, \omega)}{S_h(t, \omega)}\right)$ using time-ramped $Th(t) = t\,h(t)$ and derivative $Dh(t) = h'(t)$ windows.
  - `cqt` / `vqt` builds sparse frequency-domain Q-kernels via FFT (Schörkhuber–Klapuri octave recursion) and `melFilterbank` / `mfcc` constructs Slaney/HTK triangular Mel filters + log compression + `Dct.dct` (Type-II `Ortho`) + optional sinusoidal liftering + Savitzky-Golay `delta` derivatives.
- **Thomson Multitaper PSD & Fast Press–Rybicki Lomb–Scargle (`Spectral`):**
  - `multitaperPsd` averages eigenspectra $S_k(f) = |\operatorname{FFT}(v^{(k)} \cdot x)|^2$ with either uniform $\lambda_k$-weighting or **Thomson's iterative adaptive weighting** $d_k(f) = \frac{\sqrt{\lambda_k} S(f)}{\lambda_k S(f) + (1 - \lambda_k)\sigma^2}$, plus exact $F$-ratio line-component test.
  - `lombScargle` implements both exact $O(N M)$ Zechmeister–Kürster floating-mean Lomb–Scargle and **Press–Rybicki $O((N+M)\log(N+M))$ fast extirpolation FFT** (Lagrange spreading onto an oversampled grid + 2 real FFTs), plus Baluev false-alarm probability!

### 8. 1-D & 2-D Wavelets & CWT (`Wavelet`)

- **Exact Filter Banks:** Store exact double-precision low-pass decomposition/reconstruction filters (`decLo`, `decHi`, `recLo`, `recHi`) matching `PyWavelets` (`pywt`) coefficients to full 53-bit precision across:
  - Orthogonal: `Haar`, `Db 1..20`, `Sym 2..20`, `Coif 1..5`, `Dmey` (62-tap discrete Meyer),
  - Biorthogonal / Reverse-Biorthogonal: `Bior1_1`, `Bior1_3`, `Bior1_5`, `Bior2_2`, `Bior2_4`, `Bior2_6`, `Bior2_8`, `Bior3_1`, `Bior3_3`, `Bior3_5`, `Bior3_7`, `Bior3_9`, `Bior4_4` (CDF 9/7), `Bior5_5`, `Bior6_8`, and dual `Rbio*`.
- **Single/Multi-Level DWT, SWT & Wavelet Packets:** Exact `PyWavelets` subsampling and half-sample/whole-sample boundary extension modes (`Zero`, `Constant`, `Symmetric`, `Reflect`, `Periodic`, `Periodization`, `Smooth`), separable 2-D `dwt2`/`wavedec2` (`(cA, (cH, cV, cD))`), à-trous undecimated `swt`/`iswt`, and full binary wavelet packet tree `wpdec`/`wprec` with Shannon/log-energy/Sure best-basis selection.
- **Continuous Wavelet Transform (`cwt`):** Computed in $O(S \cdot N \log N)$ via FFT convolution of the signal with analytically evaluated frequency-domain (or integrated time-domain) scaled wavelets (`Morlet`, `ComplexMorlet`, `Ricker`, `Paul`, `Dog`, `Shannon`), returning complex/real scalogram `[nScales, nSamples]`, pseudo-frequencies, and Torrence–Compo Cone-of-Influence (`coi`).

### 9. Native Complex `lib/autograd` & Conjugate-Wirtinger Adjoints (`M2`, `M15`, `D8`)

Under the **PyTorch conjugate-Wirtinger convention** (`D8`), for any real-valued scalar loss $L : \mathbb{C}^n \to \mathbb{R}$, the stored gradient for complex variable $z = x + iy$ is:
$$g_z = 2 \frac{\partial L}{\partial \bar{z}} = \frac{\partial L}{\partial x} + i \frac{\partial L}{\partial y}$$
so directional derivatives satisfy $dL = \operatorname{Re}\langle g_z, dz \rangle = \operatorname{Re}(g_z^H \, dz)$. This yields exact, bug-free VJP formulas for every complex & spectral operator:

- **Complex Primitive Adjoints (`lib/autograd` `M2`):**
  - $w = a + b$: $g_a = g_w$, $g_b = g_w$.
  - $w = a \cdot b$: $g_a = g_w \cdot \bar{b}$, $g_b = g_w \cdot \bar{a}$.
  - $w = \bar{z}$ (`conj`): $g_z = \overline{g_w}$.
  - $w = \operatorname{Re}(z)$: $g_z = g_w + 0i$; $w = \operatorname{Im}(z)$: $g_z = 0 + i g_w$.
  - $w = |z|^2 = z\bar{z}$ (`absSqC`): $g_z = 2 g_w \cdot z$; $w = |z|$ (`absC`): $g_z = g_w \cdot (z / |z|)$ (zero at $z = 0$).
  - $w = \arg(z)$ (`angleC`): $g_z = i g_w \cdot (z / |z|^2)$.
  - $w = f(z)$ holomorphic (`exp`, `log`, `sin`, `cos`, `sinh`, `cosh`, `tanh`, `sqrt`): $g_z = g_w \cdot \overline{f'(z)}$.
  - $W = A B$ (`matmul`): $G_A = G_W B^H$, $G_B = A^H G_W$.
- **Spectral Linear Operator Adjoints (`lib/fft/autograd` `M15`):**
  - **Complex DFT (`y = fft(x, norm)`):** Since $(F x)_k = \alpha \sum_j x_j e^{-2\pi i j k / N}$, its Hermitian adjoint is $(F^H g_y)_j = \alpha \sum_k g_{y,k} e^{+2\pi i j k / N}$, so:
    - `norm = Backward` ($\alpha = 1$): $g_x = \operatorname{ifft}_{\text{Unnormalized}}(g_y) = N \cdot \operatorname{ifft}_{\text{Backward}}(g_y)$.
    - `norm = Ortho` ($\alpha = 1/\sqrt{N}$): $g_x = \operatorname{ifft}_{\text{Ortho}}(g_y)$ (unitary!).
    - `norm = Forward` ($\alpha = 1/N$): $g_x = \operatorname{ifft}_{\text{Backward}}(g_y)$.
    - `norm = Unnormalized` ($\alpha = 1$): $g_x = \operatorname{ifft}_{\text{Unnormalized}}(g_y)$.
  - **Complex IFFT (`y = ifft(x, norm)`):** Exact symmetric adjoint via `fft` with matched scaling!
  - **Real FFT (`y = rfft(x, norm)`):** For real input $x \in \mathbb{R}^N$ and complex cotangent $g_y \in \mathbb{C}^{\lfloor N/2 \rfloor + 1}$, double the non-DC / non-Nyquist frequency bins ($w_k = 1$ for $k = 0$ and $k = N/2$ if $N$ even; $w_k = 2$ otherwise) before applying `irfft` so the conjugate-mirrored negative frequencies contribute accurately:
    $$g_x = \operatorname{Re}\!\left(\alpha \sum_{k=0}^{\lfloor N/2 \rfloor} w_k g_{y,k} e^{+2\pi i j k / N}\right)$$
  - **Inverse Real FFT (`y = irfft(x, n, norm)`):** For complex spectrum $x \in \mathbb{C}^m$ and real cotangent $g_y \in \mathbb{R}^n$, compute $\hat{g} = \operatorname{rfft}(g_y)$ and apply inverse bin weights $1/w_k$ (matching exact dual of `rfft` and PyTorch `torch.fft.irfft`!), zeroing the unused imaginary part of DC (and Nyquist when $n$ even)!
  - **DCT / DST (`dct`/`idct`/`dst`/`idst`):** Because DCT-II$^T$ = DCT-III, DST-II$^T$ = DST-III, and DCT-I/IV & DST-I/IV are symmetric (modulo endpoint weights on Type I!), every adjoint reduces directly to an $O(N \log N)$ DCT/DST call!
  - **STFT / ISTFT, `fftConvolve`, `dwt` / `wavedec`:** Exact transpose operators (`stft` VJP is weighted overlap-add synthesis; `fftConvolve(x, h)` VJP is cross-correlation `FftConv.correlate`; `dwt` VJP is dual-bank `idwt`), all registered with `Autograd.customVjpHigherOrder` so 2nd-order gradients (Hessian-vector products / spectral PINN PDE losses) work seamlessly!

---

## Library Structure & SML '97 Signature Blueprints

### Core Library: `lib/fft/library.build` (`15` Sealed `RuneOnly` Demand-Loaded Modules)

```sml
(* Pure Standard ML '97 Fast Fourier Transforms (arbitrary-N mixed-radix,
   split-radix, Rader, Bluestein, half-length RFFT/HFFT, 1D/2D/ND), DCT/DST
   I-IV, MDCT/IMDCT, CZT/Zoom-FFT, DHT, FWHT, FFTLog Fast Hankel, 1D/2D/3D
   NUFFT Types 1-3, exact modular NTT + 3-prime CRT, window functions + DPSS
   Slepian tapers, FFT/partitioned convolution & Wiener deconvolution, STFT /
   Griffin-Lim / Synchrosqueezed STFT / CQT / Mel-MFCC, Welch / Multitaper /
   Lomb-Scargle / Hilbert / Cepstrum spectral estimation, 1D/2D DWT/SWT/CWT
   wavelets, and REPL pretty-printing (docs/plans/lib/fft.md). *)
requires collections pretty random math/float tensor end
exports (signature FFT_ERROR, structure FftError,
         signature FFT_BACKEND, structure FftBackend,
         signature FFT_PLAN, structure FftPlan,
         signature FFT, structure Fft,
         signature DCT, structure Dct,
         signature HARMONIC, structure Harmonic,
         signature NUFFT, structure Nufft,
         signature NTT, structure Ntt,
         signature SPECTRAL_WINDOW, structure SpectralWindow,
         signature FFT_CONV, structure FftConv,
         signature STFT, structure Stft,
         signature SPECTRAL, structure Spectral,
         signature WAVELET, structure Wavelet,
         signature FFT_PRETTY, structure FftPretty,
         signature FFT_REPL, structure FftRepl)
annotate "demand" in
  fft_error_sig.sml
  fft_error.sml
  fft_backend_sig.sml
  fft_backend.sml
  fft_kernels.sml
  fft_plan_sig.sml
  fft_plan.sml
  fft_sig.sml
  fft.sml
  dct_sig.sml
  dct.sml
  harmonic_sig.sml
  harmonic.sml
  nufft_sig.sml
  nufft.sml
  ntt_sig.sml
  ntt.sml
  spectral_window_sig.sml
  spectral_window.sml
  fft_conv_sig.sml
  fft_conv.sml
  stft_sig.sml
  stft.sml
  spectral_sig.sml
  spectral.sml
  wavelet_filters.sml
  wavelet_sig.sml
  wavelet.sml
  fft_pretty_sig.sml
  fft_pretty.sml
  fft_repl_sig.sml
  fft_repl.sml
end
```

### Key Signature Blueprints

```sml
(* `FFT_ERROR` (`lib/fft/fft_error_sig.sml`) *)
signature FFT_ERROR =
sig
  datatype error_code =
      InvalidLength
    | InvalidAxis
    | InvalidShape
    | InvalidDtype
    | InvalidArgument
    | ShapeMismatch
    | NonFiniteInput
    | LimitExceeded
    | SingularModulus
    | UnsupportedWavelet
    | BackendError

  exception FftError of {code : error_code, context : string, message : string}

  type limits = {
    maxElements : IntInf.int,
    maxPlanBytes : IntInf.int,
    maxRank : int,
    maxNufftGrid : IntInf.int,
    maxSegments : int,
    maxWaveletLevel : int
  }

  val defaultLimits : limits
  val strictLimits : limits
  val unlimited : limits
  val codeToString : error_code -> string
  val format : {code : error_code, context : string, message : string} -> string
  val fail : error_code * string * string -> 'a
end
```

```sml
(* `FFT_BACKEND` (`lib/fft/fft_backend_sig.sml`) -- Pluggable Accelerator Hook Registry *)
signature FFT_BACKEND =
sig
  datatype direction = Forward | Inverse

  (* Interleaved double-precision complex 1-D FFT descriptor (2*n reals). *)
  type c128_1d_args = {
    n : int, dir : direction,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  type r2c_f64_args = {
    n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  type c2r_f64_args = {
    n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  type c64_1d_args = {
    n : int, dir : direction,
    src : Word8Vector.vector, srcOff : int,
    dst : Word8Array.array, dstOff : int
  }

  type r2c_f32_args = {
    n : int,
    src : Word8Vector.vector, srcOff : int,
    dst : Word8Array.array, dstOff : int
  }

  type c2r_f32_args = {
    n : int,
    src : Word8Vector.vector, srcOff : int,
    dst : Word8Array.array, dstOff : int
  }

  type dct_f64_args = {
    dctType : int, n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  type dst_f64_args = {
    dstType : int, n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  type backend = {
    name : string,
    minSize : int,
    fftC128 : (c128_1d_args -> unit) option,
    rfftF64 : (r2c_f64_args -> unit) option,
    irfftF64 : (c2r_f64_args -> unit) option,
    fftC64 : (c64_1d_args -> unit) option,
    rfftF32 : (r2c_f32_args -> unit) option,
    irfftF32 : (c2r_f32_args -> unit) option,
    dctF64 : (dct_f64_args -> unit) option,
    dstF64 : (dst_f64_args -> unit) option
  }

  val pureBackend : backend
  val currentBackend : unit -> backend
  val registerBackend : backend -> unit
  val withBackend : backend -> (unit -> 'a) -> 'a
end
```

```sml
(* `FFT_PLAN` (`lib/fft/fft_plan_sig.sml`) -- Reusable Immutable Plans & Zero-Allocation Execution *)
signature FFT_PLAN =
sig
  datatype norm = Backward | Ortho | Forward | Unnormalized
  datatype algorithm = SplitRadix | MixedRadix | Rader | Bluestein

  type plan_info = {
    length : int,
    factors : int list,
    algorithm : algorithm,
    estimatedBytes : int
  }

  type c128_plan
  type rfft_plan

  val factorize : int -> int list
  val nextFastLen : int -> int         (* >= n, 5-smooth *)
  val nextFastLen7 : int -> int        (* >= n, 7-smooth *)
  val prevFastLen : int -> int         (* <= n, 5-smooth *)

  val planC128 : int -> c128_plan
  val planC128WithLimits : FftError.limits -> int -> c128_plan
  val planRfft : int -> rfft_plan
  val planRfftWithLimits : FftError.limits -> int -> rfft_plan

  val c128Info : c128_plan -> plan_info
  val rfftInfo : rfft_plan -> plan_info

  (* Zero-allocation reusable workspace & in-place execution *)
  type c128_scratch
  val allocScratch : c128_plan -> c128_scratch
  val allocRfftScratch : rfft_plan -> c128_scratch

  (* Interleaved RealArray [re0, im0, re1, im1, ...] in-place *)
  val execC128InPlace : c128_plan * c128_scratch -> {forward : bool, norm : norm} -> RealArray.array -> unit
  (* Split RealArray (re, im) in-place -- directly replaces AstroFft in Healpix! *)
  val execC128SplitInPlace : c128_plan * c128_scratch -> {forward : bool, norm : norm} -> RealArray.array * RealArray.array -> unit
  (* Out-of-place RFFT: real[n] -> interleaved complex[2*(n div 2 + 1)] *)
  val execRfftInto : rfft_plan * c128_scratch -> {norm : norm} -> {src : RealVector.vector, dst : RealArray.array} -> unit
  (* Out-of-place IRFFT: interleaved complex[2*(n div 2 + 1)] -> real[n] *)
  val execIrfftInto : rfft_plan * c128_scratch -> {norm : norm} -> {src : RealVector.vector, dst : RealArray.array} -> unit
  (* Mutable tensor in-place C128 transform along last axis *)
  val execMutC128 : c128_plan -> {forward : bool, norm : norm} -> TensorDtype.complex128 Tensor.Mut.t -> unit
end
```

```sml
(* `FFT` (`lib/fft/fft_sig.sml`) -- High-Level N-D Tensor Fourier Transforms *)
signature FFT =
sig
  datatype norm = datatype FftPlan.norm

  type opts1d = {n : int option, axis : int, norm : norm, limits : FftError.limits}
  type optsNd = {s : int list option, axes : int list option, norm : norm, limits : FftError.limits}

  val defaultOpts1d : opts1d
  val defaultOptsNd : optsNd

  (* Complex-to-Complex (F64/C128 primary + F32/C64) *)
  val fft : Tensor.c128 -> Tensor.c128
  val ifft : Tensor.c128 -> Tensor.c128
  val fftOpts : opts1d -> Tensor.c128 -> Tensor.c128
  val ifftOpts : opts1d -> Tensor.c128 -> Tensor.c128
  val fft2 : Tensor.c128 -> Tensor.c128
  val ifft2 : Tensor.c128 -> Tensor.c128
  val fftn : optsNd -> Tensor.c128 -> Tensor.c128
  val ifftn : optsNd -> Tensor.c128 -> Tensor.c128

  val fftC64 : Tensor.c64 -> Tensor.c64
  val ifftC64 : Tensor.c64 -> Tensor.c64
  val fftOptsC64 : opts1d -> Tensor.c64 -> Tensor.c64
  val ifftOptsC64 : opts1d -> Tensor.c64 -> Tensor.c64
  val fftnC64 : optsNd -> Tensor.c64 -> Tensor.c64
  val ifftnC64 : optsNd -> Tensor.c64 -> Tensor.c64

  (* Real-to-Complex & Complex-to-Real (F64 <-> C128 and F32 <-> C64) *)
  val rfft : Tensor.f64 -> Tensor.c128
  val irfft : int option -> Tensor.c128 -> Tensor.f64
  val rfftOpts : opts1d -> Tensor.f64 -> Tensor.c128
  val irfftOpts : opts1d -> Tensor.c128 -> Tensor.f64
  val rfft2 : Tensor.f64 -> Tensor.c128
  val irfft2 : (int * int) option -> Tensor.c128 -> Tensor.f64
  val rfftn : optsNd -> Tensor.f64 -> Tensor.c128
  val irfftn : optsNd -> Tensor.c128 -> Tensor.f64

  val rfftF32 : Tensor.f32 -> Tensor.c64
  val irfftF32 : int option -> Tensor.c64 -> Tensor.f32
  val rfftOptsF32 : opts1d -> Tensor.f32 -> Tensor.c64
  val irfftOptsF32 : opts1d -> Tensor.c64 -> Tensor.f32
  val rfftnF32 : optsNd -> Tensor.f32 -> Tensor.c64
  val irfftnF32 : optsNd -> Tensor.c64 -> Tensor.f32

  (* Hermitian-Symmetric Transforms *)
  val hfft : opts1d -> Tensor.c128 -> Tensor.f64
  val ihfft : opts1d -> Tensor.f64 -> Tensor.c128
  val hfftC64 : opts1d -> Tensor.c64 -> Tensor.f32
  val ihfftF32 : opts1d -> Tensor.f32 -> Tensor.c64

  (* Frequency Grids, Shifts & Fast Lengths *)
  val fftfreq : {n : int, d : real} -> Tensor.f64
  val rfftfreq : {n : int, d : real} -> Tensor.f64
  val fftshift : int list option -> 'a Tensor.t -> 'a Tensor.t
  val ifftshift : int list option -> 'a Tensor.t -> 'a Tensor.t
  val nextFastLen : int -> int
  val prevFastLen : int -> int
end
```

```sml
(* `DCT`, `HARMONIC`, `NUFFT`, `NTT` -- Summary of Public Surfaces *)
(* DCT:
   datatype kind = Type1 | Type2 | Type3 | Type4
   datatype mdct_window = MdctSine | MdctKbd of real | MdctVorbis | MdctCustom of Tensor.f64
   dct / idct / dct2 / idct2 / dctn / idctn / dst / idst / dst2 / idst2 / dstn / idstn (F64 & F32)
   mdct / imdct / mdctFrames / imdctFrames (50% overlap TDAC)

   HARMONIC:
   datatype fwht_order = Natural | Sequency | Dyadic
   czt / cztPlan / cztPoints / zoomFft / zoomFftPoints
   dht / idht / dht2 / dhtn
   fwht / ifwht / fwhtI64 / fwhtIntInf
   fhtLog / ifhtLog / fhtOffset  (Hamilton FFTLog matching scipy.fft.fht)

   NUFFT:
   datatype sign = NegI | PosI
   type config = {tol : real, sign : sign, upsampFac : real, limits : FftError.limits}
   nufft1d1 / nufft1d2 / nufft1d3
   nufft2d1 / nufft2d2 / nufft2d3
   nufft3d1 / nufft3d2 / nufft3d3
   plan1d / plan2d / plan3d + execPlan*

   NTT:
   type modulus   (* precomputed prime + primitive root + Montgomery/Barrett constants *)
   val prime998244353 : modulus
   val prime2281701377 : modulus
   val prime2013265921 : modulus
   val prime469762049 : modulus
   val prime60Bit : modulus
   val makeModulus : {p : IntInf.int, root : IntInf.int option} -> modulus
   val nttWord64 / inttWord64 / convolveModWord64
   val ntt / intt / convolveMod : modulus -> IntInf.int vector * IntInf.int vector -> IntInf.int vector
   val convolveExact : IntInf.int vector * IntInf.int vector -> IntInf.int vector        (* 3-prime CRT *)
   val convolveArbitraryMod : IntInf.int -> IntInf.int vector * IntInf.int vector -> IntInf.int vector *)
```

```sml
(* `SPECTRAL_WINDOW`, `FFT_CONV`, `STFT`, `SPECTRAL`, `WAVELET` -- Summary of Public Surfaces *)
(* SPECTRAL_WINDOW:
   datatype window_kind = Boxcar | Triangular | Bartlett | Hann | Hamming | Blackman
     | BlackmanHarris | Nuttall | FlatTop | BartlettHann | Bohman | Parzen | Cosine
     | Tukey of real | Kaiser of real | Gaussian of real | GeneralGaussian of {p : real, sigma : real}
     | GeneralHamming of real | GeneralCosine of real list | DolphChebyshev of real
     | Lanczos | Exponential of {center : real option, tau : real}
     | Taylor of {nbar : int, sll : real, norm : bool} | PlancksTaper of real
     | Sine | Kbd of real | Vorbis | Custom of Tensor.f64
   datatype symmetry = Periodic | Symmetric
   val window : window_kind * int * symmetry -> Tensor.f64
   val dpss : {n : int, nw : real, kmax : int, sym : symmetry} -> {tapers : Tensor.f64, ratios : Tensor.f64}
   val coherentGain / enbw / processingGain / scallopingLoss / checkCola / checkNola

   FFT_CONV:
   datatype conv_mode = Full | Same | Valid | Circular
   val convolve / convolve2d / convolveNd / correlate / correlate2d / autocorr / xcorr
   val oaConvolve / osConvolve
   structure PartitionedConv : sig type state; val init; val processBlock; val flush; val reset end
   val wienerDeconvolve / wienerDeconvolve2d / tikhonovDeconvolve

   STFT:
   val stft / istft / spectrogram / griffinLim / reassignedStft / synchrosqueezedStft
   structure StftStream : sig type analyzer; type synthesizer; ... (* O(1)-memory streaming *) end
   val cqt / icqt / vqt
   val hzToMel / melToHz / melFilterbank / melSpectrogram / mfcc / delta

   SPECTRAL:
   val periodogram / welch / csd / coherence / tfestimate / multitaperPsd
   val lombScargle / lombScargleFast / lombScargleFap
   val hilbert / envelope / instantaneousFreq / realCepstrum / complexCepstrum / minimumPhase
   val unwrap / groupDelay / resample
   val spectralCentroid / spectralBandwidth / spectralRolloff / spectralFlatness / spectralEntropy

   WAVELET:
   datatype family = Haar | Db of int | Sym of int | Coif of int
     | Bior of int * int | Rbio of int * int | Dmey
     | CustomBank of {name : string, decLo : real vector, decHi : real vector, recLo : real vector, recHi : real vector}
   datatype border_mode = Zero | Constant | Symmetric | Reflect | Periodic | Periodization | Smooth
   datatype cwt_wavelet = Morlet of real | ComplexMorlet of {bw : real, centerFreq : real}
     | Ricker | Paul of int | Dog of int | Shannon of {bw : real, centerFreq : real}
   val dwt / idwt / dwtMaxLevel / wavedec / waverec / upcoef / swt / iswt / wpdec / wprec
   val dwt2 / idwt2 / wavedec2 / waverec2 / swt2 / iswt2
   val threshold / denoise1d / denoise2d
   val cwt / scaleToFrequency / coi *)
```

---

### Companion Library 1: `lib/fft/autograd/library.build` (`1` Sealed `RuneOnly` Module)

```sml
(* Native complex & real differentiable FFT, RFFT, DCT/DST, STFT, Mel,
   FFT convolution, and DWT primitives over lib/autograd with exact first-
   and higher-order PyTorch conjugate-Wirtinger adjoints (docs/plans/lib/fft.md). *)
requires collections math/float tensor autograd fft end
exports (signature GRAD_FFT, structure GradFft)
annotate "demand" in
  grad_fft_sig.sml
  grad_fft.sml
end
```

- **`GRAD_FFT`:** `fft`, `ifft`, `fftOpts`, `ifftOpts`, `fft2`, `ifft2`, `fftn`, `ifftn` (`c128` & `c64`); `rfft`, `irfft`, `rfftOpts`, `irfftOpts`, `rfft2`, `irfft2`, `rfftn`, `irfftn` (`f64 <-> c128` & `f32 <-> c64`); `hfft`, `ihfft`; `dct`, `idct`, `dct2`, `idct2`, `dctn`, `idctn`, `dst`, `idst`, `dst2`, `idst2`, `dstn`, `idstn`; `stft`, `istft`, `melSpectrogram`, `logMelSpectrogram`; `fftConvolve`, `fftConvolve2d`; `dwt`, `idwt`, `wavedec`, `waverec`. Every primitive uses `Autograd.customVjpHigherOrder` for exact 1st- and higher-order differentiation!

---

### Companion Library 2: `lib/fft/plot/library.build` (`2` Sealed `RuneOnly` Modules)

```sml
(* Publication-grade spectral, spectrogram, Bode, coherence, window response,
   and wavelet scalogram visualizations over lib/plot and lib/viz
   (docs/plans/lib/fft.md). *)
requires collections color geom2d font image draw viz plot math/float tensor fft end
exports (signature FFT_PLOT_THEME, structure FftPlotTheme,
         signature FFT_PLOT, structure FftPlot)
annotate "demand" in
  fft_plot_theme_sig.sml
  fft_plot_theme.sml
  fft_plot_sig.sml
  fft_plot.sml
end
```

- **`FFT_PLOT`:** Returns `Plot.figure` (`= VizFigure.t`) figures directly exportable to SVG (`SvgDraw`), PNG (`Png`), and PDF (`PdfDraw`):
  - `psdPlot`, `bodePlot`, `coherencePlot`, `spectrogramPlot`, `scalogramPlot`, `waveletSubbandsPlot`, `windowResponsePlot`, and `spectrum2dPlot`.

---

## External-Library Counterparts & Parity Matrix (`docs/plans/math/math.md`)

Every signature and member in `lib/fft*` documents its external counterparts using `runedoc`'s `Equivalents:` paragraph:

| Rune `lib/fft*` API | C / C++ (`FFTW 3` / `FINUFFT`) | Python (`NumPy` / `SciPy` / Ecosystem) | Julia (`Pkg.jl`) | Rust (`crates.io`) | R / PARI-GP |
|---|---|---|---|---|---|
| `Fft.{fft,ifft,fft2,fftn,rfft,irfft,hfft,ihfft}`, `FftPlan` | `fftw_plan_dft*`, `fftw_plan_dft_r2c*`/`c2r*` | `numpy.fft`, `scipy.fft`, `pyfftw` | `FFTW.jl`, `AbstractFFTs.jl` | `rustfft`, `realfft`, `ndrustfft` | `stats::fft`, `stats::mvfft`, PARI/GP `fft`/`fftinv` |
| `Dct.{dct,idct,dst,idst,mdct,imdct}` | `fftw_plan_r2r*` (`REDFT00/10/01/11`, `RODFT00/10/01/11`) | `scipy.fft.{dct,idct,dst,idst}` | `FFTW.jl` `r2r` | `rustdct` | `fftw::DCT` |
| `Harmonic.{czt,zoomFft,dht,fwht,fhtLog}` | `fftw_plan_r2r` (`FFTW_DHT`) | `scipy.signal.{CZT,zoom_fft}`, `scipy.fft.fht`, `sympy.fwht` | `DSP.jl`, `FastHankelTransform.jl` | — | — |
| `Nufft.{nufft1d1..3,nufft2d1..3,nufft3d1..3}` | `FINUFFT` (`finufft1d1..3`, `2d`, `3d`), `NFFT3` | `finufft`, `pynufft` | `FINUFFT.jl`, `NFFT.jl` | `finufft` | — |
| `Ntt.{ntt,intt,convolveMod,convolveExact}` | `FLINT` `nmod_poly_mul_fft`, `GMP` FFT | `sympy.{ntt,intt}` | `Nemo.jl` | `concrete-ntt` | PARI/GP `Flx_mul` |
| `SpectralWindow.{window,dpss,enbw,checkCola}` | — | `scipy.signal.windows` (`dpss`, `kaiser`, `chebwin`, ...) | `DSP.jl` `Windows` | `apodize` | `signal`, `multitaper::dpss` |
| `FftConv.{convolve,oaConvolve,PartitionedConv,wienerDeconvolve}` | `zita-convolver` | `scipy.signal.{fftconvolve,oaconvolve,correlate}` | `DSP.jl` `conv`/`xcorr` | `fftconvolve` | `stats::convolve` |
| `Stft.{stft,istft,griffinLim,reassignedStft,cqt,mfcc}` | `librosa`-style / `essentia` | `scipy.signal.{stft,istft}`, `librosa.{stft,griffinlim,cqt,mel,mfcc}` | `DSP.jl` `stft` | `spectrum-analyzer` | `signal::specgram`, `tuneR::melfcc` |
| `Spectral.{welch,csd,coherence,multitaperPsd,lombScargle,hilbert,cepstrum,unwrap,resample}` | — | `scipy.signal.{periodogram,welch,csd,coherence,lombscargle,hilbert,resample}`, `nitime` | `DSP.jl` `welch_pgram`/`mt_pgram` | `welch-sde` | `stats::spec.pgram`, `multitaper::spec.mtm`, `lomb::lsp` |
| `Wavelet.{dwt,wavedec,swt,wpdec,dwt2,cwt,denoise1d}` | `wavelib`, `GSL wavelet` | `PyWavelets` (`pywt`) | `Wavelets.jl`, `ContinuousWavelets.jl` | `dwt` | `wavelets`, `waveslim`, `WaveletComp` |
| `GradFft` (`lib/fft/autograd`) | — | `torch.fft`, `jax.numpy.fft` (conjugate-Wirtinger AD) | `ChainRules.jl` (`FFTW` rules) | `burn` | — |

---

## Security, Resource Hardening & 16 MiB Fixed-Heap Bomb Proof (`lib/fft/@bomb-bound`)

`tests/runner/fft-bomb-bound.sml` (wired as `lib-fft-bomb-bound` / `lib/fft/@bomb-bound` in `tests/runner/tools.sml`, executing under `runevm --heap 16M`) proves:

1. **10+ Adversarial DoS & Overflow Inputs Rejected Pre-Allocation (`LimitExceeded` / `InvalidLength` / `NonFiniteInput`):**
   - `Fft.fftOpts {n = SOME 1_000_000_000, ...}` and N-D `fftn {s = SOME [65536, 65536], ...}` rejected in `IntInf` before any allocation.
   - `FftPlan.planC128` exceeding `maxPlanBytes` (including Bluestein's $2N$ padding check!) rejected cleanly.
   - `Nufft` with extreme `tol = 1.0e~20` or giant mode grid `[100000, 100000]` rejected before oversampled grid allocation.
   - `Stft.stft` / `Spectral.welch` with `hop = 0`, `noverlap >= nperseg`, or segment count exceeding `maxSegments` rejected pre-allocation.
   - `Wavelet.wavedec` with `level > maxWaveletLevel` or invalid negative/zero length rejected cleanly.
   - `Ntt.makeModulus` with non-prime $p$ or $N \nmid (p-1)$ rejected with `SingularModulus`.
   - Zero/negative transformed axis lengths (`n <= 0`), out-of-range axes, duplicate axes in `fftn`, and `NaN`/`Inf` inputs to iterative spectral routines (`dpss`, `nufft`, `griffinLim`, `lombScargle`, `welch` detrend) rejected cleanly without hangs or OOM.
2. **Bounded-Memory Streaming Execution Over >1,000,000 Samples Inside 16 MiB Heap:**
   - `FftConv.PartitionedConv` convolves a **>1,048,576-sample** stream against a 4,096-tap impulse response in 512-sample blocks inside `runevm --heap 16M` (verifying exact agreement with direct overlap-add on spot checkpoints!).
   - `Stft.StftStream` performs streaming STFT analysis + ISTFT overlap-add synthesis over **>1,048,576 samples** inside `runevm --heap 16M` with $< 10^{-13}$ reconstruction error!

---

## Verification Strategy & 3-Tier Multi-Oracle Conformance (`bin/rune-external fftconf`)

### 1. Unit, QuickCheck Algebraic Law & Mathematical Identity Suites (`M17`)

- **Exact Algebraic & Analytical Laws (Zero External Dependency):**
  - Exact $O(N^2)$ direct DFT reference agreement ($< 10^{-13}$) across **every length** $N \in [1, 128]$, powers of 2 ($2^1..2^{14}$), 5/7-smooth composites ($12, 30, 60, 105, 360, 1000$), medium Rader primes ($11, 13, 17, 19, 23, 29, 31, 97, 257, 1009$), and large Bluestein primes ($2053, 4099$).
  - Exact Parseval / Plancherel energy conservation, linearity, circular time/frequency shift theorem, conjugate symmetry, and convolution theorem across 1-D, 2-D, and 3-D tensors (`F64`/`C128` and `F32`/`C64`).
  - Exact round-trip $\text{IFFT}(\text{FFT}(x)) = x$, $\text{IRFFT}(\text{RFFT}(x)) = x$ (even & odd $N$), $\text{IDCT}_k(\text{DCT}_k(x)) = x$, $\text{IDST}_k(\text{DST}_k(x)) = x$, and exact orthogonal matrix checks $T^T T = I$ for all 8 DCT/DST types under `Ortho`.
  - Exact MDCT/IMDCT 50%-overlap TDAC perfect reconstruction for Sine, KBD, and Vorbis windows.
  - Exact $O(MN)$ direct NUDFT reference verification for 1-D/2-D/3-D NUFFT Types 1, 2, and 3 across tolerances $\varepsilon \in \{10^{-3}, 10^{-6}, 10^{-10}, 10^{-14}\}$.
  - Exact $O(N^2)$ schoolbook polynomial convolution agreement for `Ntt.convolveMod`, `Ntt.convolveExact` (negative + huge `IntInf` coefficients), and `Ntt.convolveArbitraryMod`.
  - Exact STFT/ISTFT COLA perfect reconstruction ($< 10^{-14}$), `PartitionedConv` $\equiv$ `oaConvolve` $\equiv$ `convolve` ($< 10^{-13}$), `dpss` orthonormality $V^T V = I_K$ and concentration ratios $\lambda_k \in (0, 1)$, Welch white-noise PSD unbiasedness, Hilbert $90^\circ$ phase shift & zero negative frequencies, and Wavelet DWT/IDWT/SWT/WPT perfect reconstruction ($< 10^{-12}$) + vanishing moments + embedded PyWavelets golden KATs.
  - Exact Wirtinger finite-difference `GradCheck` verification across all `lib/autograd` complex ops AND all `GradFft` primitives (both 1st-order and 2nd-order `createGraph`!).

### 2. 3-Tier Conformance Runner (`bin/rune-external fftconf`, `M18`)

Wired into `tests/runner/fftconf.sml`, `tests/runner/external-main.sml`, and `Makefile`:

- **Tier 1 (`--no-oracle`, CI-ready offline):** Complete deterministic golden KATs and mathematical self-verifiers across all 15 `lib/fft` modules, `lib/fft/autograd` Wirtinger checks, `lib/fft/plot` structural SVG/PNG goldens, and `Healpix` SHT round-trips.
- **Tier 2 (`--require-oracles`, live 4-engine verification — ALL 4 ALREADY INSTALLED locally):**
  1. **`libfftw3.so.3` (FFTW 3.3.10):** Direct `ctypes` / C harness cross-checking 1-D/2-D/3-D C2C (`fftw_plan_dft`), R2C/C2R (`fftw_plan_dft_r2c`/`c2r`), all 8 real-to-real DCT/DST transforms (`REDFT00/10/01/11`, `RODFT00/10/01/11`), and `FFTW_DHT` to $< 10^{-12}$ relative error across power-of-2, composite, and prime sizes!
  2. **`NumPy 1.26.4` + `SciPy 1.11.4`:** Live differential cross-checking of `numpy.fft.*`, `scipy.fft.{dct,idct,dst,idst,fht,ifht,fhtoffset,next_fast_len}`, `scipy.signal.windows` (all 26+ windows including `dpss`, `kaiser`, `chebwin`, `taylor`), `scipy.signal.{fftconvolve,oaconvolve,correlate,stft,istft,periodogram,welch,csd,coherence,lombscargle,hilbert,czt,zoom_fft,resample}`, and `numpy.unwrap`.
  3. **`SymPy 1.12` + `mpmath 1.2.1`:** Live exact cross-checking of `sympy.{ntt,intt,fwht,ifwht}` plus arbitrary-precision (100-digit) `mpmath` ground-truth DFT/DCT/NUDFT/CWT/FFTLog ULP audits!
  4. **`R` (`stats::fft`, `stats::mvfft`, `stats::spec.pgram`) + `PARI/GP` (`gp` `fft`/`fftinv`):** Independent secondary cross-checks on 1-D/2-D complex transforms and periodograms.
- **Tier 3 (`--optional-oracles`, opportunistic when installed):** Cross-checks `PyWavelets` (`pywt`), `librosa`, `finufft`, and `torch.fft` (Wirtinger complex autograd!) whenever installed in the environment, without failing `--require-oracles` on baseline workstations where they are absent.

---

## Standalone `RuneOnly` Examples (`examples/fft/`, `M19`)

1. `examples/fft/audio_stft_cqt_mfcc.build` — Synthesize a multi-tone chirp/chord via `lib/audio`, compute `Stft.stft`/`istft` (verifying $< 10^{-14}$ COLA reconstruction), Constant-Q `cqt`, and 13-band `mfcc` + deltas, rendering a 3-panel spectrogram via `FftPlot.spectrogramPlot` → SVG & PNG.
2. `examples/fft/welch_multitaper_lombscargle.build` — Detect buried sinusoids in colored noise on both uniform and unevenly gapped time series using `Spectral.welch` (with 95% $\chi^2$ CIs), `Spectral.multitaperPsd` (DPSS tapers + F-test), and fast Press–Rybicki `Spectral.lombScargleFast`, plotting comparative PSDs via `FftPlot.psdPlot`.
3. `examples/fft/image_fft_wiener_deconv.build` — Blur a `lib/image` test pattern with a 2-D Gaussian PSF via `FftConv.convolve2d`, add noise, recover it via `FftConv.wienerDeconvolve2d`, and render both the 2-D log-magnitude spectrum (`FftPlot.spectrum2dPlot`) and recovered PNG.
4. `examples/fft/nufft_mri_recon.build` — Simulate radial k-space MRI / radio-interferometry non-uniform sampling via `Nufft.nufft2d2` (Type 2) and adjoint density-compensated reconstruction via `Nufft.nufft2d1` (Type 1), verifying accuracy against direct NUDFT.
5. `examples/fft/ntt_exact_poly_mul.build` — Exact multiplication of degree-16,384 integer polynomials via `Ntt.convolveMod` (mod $998244353$) and arbitrary-precision `Ntt.convolveExact` (3-prime CRT) cross-checked against direct evaluations.
6. `examples/fft/wavelet_denoise_scalogram.build` — Multi-level `Wavelet.wavedec` (`db4` and CDF 9/7 `bior4.4`) BayesShrink denoising of a Doppler chirp + `Wavelet.cwt` (`ComplexMorlet`) scalogram with Cone-of-Influence rendered via `FftPlot.scalogramPlot` + `FftPlot.waveletSubbandsPlot`.
7. `examples/fft/autograd_fourier_filter.build` — Learn a complex spectral transfer filter $H(\omega) \in \mathbb{C}^{N/2+1}$ end-to-end by conjugate-Wirtinger gradient descent using `GradFft.rfft` / `GradFft.irfft` and `lib/autograd`, recovering a target impulse response from noisy input/output pairs!
8. `examples/fft/window_response_and_healpix.build` — Compare Hann, Kaiser ($\beta=8.6$), Dolph–Chebyshev (80 dB), FlatTop, and DPSS windows (`FftPlot.windowResponsePlot` + ENBW/scalloping table via `FftPretty`) alongside a `lib/astro` `Healpix` SHT round-trip powered by `lib/fft`.

---

## Repository Wiring & Verification Checklist (`M20`)

- **Build & Docs Wiring (`Makefile`):**
  - Append `fft fft/autograd fft/plot` to `REPL_LIBS` (so `runedoc --lint`, `rune-repl`, and `DOC_LIBS` include `lib/fft` automatically).
  - Append `fft/autograd fft/plot` to `DOCS_DEDICATED_LIBS` and add `DOCS_FFT_AUTOGRAD` (`--out docs/lib/fft-autograd`) and `DOCS_FFT_PLOT` (`--out docs/lib/fft-plot`) targets (mirroring `DOCS_TENSOR_IO` and `DOCS_ML_PLOT`), plus `--check` lines in `check-docs`.
  - Add `--library-page fft`, `--library-page fft/autograd fft-autograd`, and `--library-page fft/plot fft-plot` to `DOCS_OVERVIEW` (under `Area: Mathematics, time, and finance`).
  - Add `tests/runner/fftconf.sml` to `EXTERNAL_SRCS`.
- **Test Runner & Components (`tests/runner/`):**
  - Register `lib-fft-bomb-bound` (`tests/runner/fft-bomb-bound.sml`) in `tests/runner/tools.sml`.
  - Register `fftconf` dispatch in `tests/runner/external-main.sml`.
  - Add component rules for `lib/fft/*`, `lib/fft/autograd/*`, `lib/fft/plot/*`, `tests/lib/fft/*`, `examples/fft/*`, `tests/runner/fft*`, and `tests/repl/library_fft*` to `tests/runner/components.tsv`.
  - Register all 8 `examples/fft/*.build` as `RuneOnly` in `tests/runner/exampleprojects.sml`.
  - Update `AGENTS.md`'s `RuneOnly` library and example lists with `lib/fft`, `lib/fft/autograd`, `lib/fft/plot`, `examples/fft`, `bin/rune-external fftconf`, and `tests/runner/fftconf.sml`.
  - Keep `tests/runner/libhosts.sml`, `rune.plan`, `runeopt.plan`, `runeisa.plan`, `runeffi.plan`, `runedoc.plan`, `runtime/`, and `src/isa/` **completely untouched**.
- **Final Verification Gates (under WSL2 `systemd-run` memory caps):**
  1. `make docs && make check-docs` (zero doc-comment warnings, zero sealing leaks, all three `lib/fft*` libraries rendered in `docs/lib/README.md`).
  2. `bin/rune-test run -j 6 --level milestone --component tensor --component autograd --component astro --component fft --component fft/autograd --component fft/plot --changed`.
  3. `bin/rune-test run -j 4 --test lib/fft/@bomb-bound` (16 MiB fixed-heap bomb & >1M-sample streaming proof).
  4. `bin/rune-test run -j 4 --suite repl --filter library_fft` (REPL pretty-printer integration).
  5. `bin/rune-external fftconf --no-oracle` and `bin/rune-external fftconf --require-oracles` (all 4 live engines: FFTW 3.3.10, NumPy 1.26 / SciPy 1.11, SymPy 1.12 / mpmath 1.2, and R / PARI-GP), plus `bin/rune-external astroconf --no-oracle` to verify the `Healpix` deduplication.
