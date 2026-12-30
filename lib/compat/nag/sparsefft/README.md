# NAG Compatibility: Sparse Linear Algebra, FFT & Wavelets

<!-- Area: Mathematics -->

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/sparsefft`) covering
FFT, DCT/DST, circular convolution, Fast Gauss Transform (`C06`), 1-D/2-D/3-D
wavelet transforms, MODWT, packets, and lifting (`C09`), large-scale sparse
linear systems (`F11`), and large-scale sparse eigenproblems including ARPACK
and FEAST (`F12`) via shallow delegation over `lib/sparse` and `lib/fft`.

## Isolation Boundary

`lib/compat/nag/sparsefft` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All sparse solver, preconditioner,
FEAST, QEP/PEP, FGT, FFT, and wavelet algorithms live in Layer 1 (`lib/sparse`
and `lib/fft`); every chapter module exposes canonical NAG short names alongside
descriptive long-name aliases.

## Signatures

- **Fourier & Fast Gauss Transforms (`C06`):** `NAG_C06` (`NagC06`) delegating
  to `Fft`, `Dct`, `FftConv`, and `Fgt` (`c06pa`-`c06pv`, `c06fk`-`c06fl`,
  `c06ha`-`c06hd`, `c06sa`-`c06sb`).
- **Wavelet Transforms (`C09`):** `NAG_C09` (`NagC09`) delegating to `Wavelet`
  for filter banks (including Beylkin), CWT, 1-D/2-D/3-D DWT, 1-D/2-D MODWT,
  2-D quadtree packets, and Sweldens integer lifting (`c09aa`-`c09hd`).
- **Large-Scale Linear Systems (`F11`):** `NAG_F11` (`NagF11`) delegating to
  `SparseMat`, `SparseDirect`, `SparseLu`, `SparseChol`, `SparsePrecond`
  (including Additive Schwarz / RAS), `SparseKrylov`, and `SparseKrylovRev`.
- **Large-Scale Eigenproblems (`F12`):** `NAG_F12` (`NagF12`) delegating to
  `SparseEigen` for Thick-Restart Lanczos, Krylov-Schur, reverse-communication
  ARPACK, FEAST contour integration (Hermitian, general, generalized, and
  reverse-communication), sparse QEP/PEP, and sparse SVD.
