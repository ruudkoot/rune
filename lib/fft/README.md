# Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets

<!-- Area: Mathematics, time, and finance -->

Pure Standard ML '97 arbitrary-length Fast Fourier Transforms, discrete
trigonometric transforms, generalized harmonic transforms, non-uniform FFTs,
exact modular Number-Theoretic Transforms, window functions, convolution,
time-frequency analysis, spectral estimation, and 1-D/2-D wavelets.

`lib/fft` is 100% pure Standard ML '97 with zero C FFI and zero compiler
primitives, and is `RuneOnly`. It provides structured error diagnostics and pre-allocation limits
(`FftError`), pluggable backend hooks (`FftBackend`), and reusable zero-allocation
plans (`FftPlan`) backed by unboxed `RealVector`/`RealArray` Stockham,
split-radix, Rader, and Bluestein kernels.
