# Differentiable Spectral and Wavelet Transforms

<!-- Area: Numerical computing and statistics -->

Differentiable Fourier, trigonometric, time-frequency, convolution, and discrete
wavelet primitives over native complex and real `lib/autograd` variables.

`lib/fft/autograd` provides `GradFft`, wrapping `lib/fft` transforms with exact
first-order and higher-order (`withCreateGraph true`, `hvp`, `hessian`)
conjugate-Wirtinger vector-Jacobian products via `Autograd.customVjpHigherOrder`.
It supports 1-D, 2-D, and N-D complex and real FFTs (`C128`/`F64` and
`C64`/`F32`), Hermitian transforms, all four DCT/DST types (`F64` and `F32`),
STFT/ISTFT and Mel/log-Mel spectrograms, linear and circular FFT convolution,
and single- and multi-level DWT/IDWT.
