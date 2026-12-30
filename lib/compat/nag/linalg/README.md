# NAG Compatibility: Dense Linear Algebra & Randomized NLA

<!-- Area: Mathematics -->

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/linalg`) covering
dense linear algebra, matrix functions, BLAS/LAPACK, and randomized NLA
chapters `F01`-`F08`, `F10`, and `F16` via shallow delegation over
`lib/tensor`.

## Isolation Boundary

`lib/compat/nag/linalg` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All dense BLAS, LAPACK, matrix
function, Riccati, and randomized NLA algorithms live in Layer 1
(`lib/tensor`: `Blas`, `Lapack`, `RandLinAlg`); every chapter module exposes
canonical NAG short names alongside descriptive long-name aliases.

## Signatures

- **Matrix Operations & Functions (`F01`):** `NAG_F01` (`NagF01`) delegating to
  `Lapack` matrix functions, Frechet derivatives, Riccati, and storage codecs.
- **Eigenvalues & Eigenvectors (`F02`):** `NAG_F02` (`NagF02`) delegating to
  `Lapack` dense/generalized EVD, SVD, and quadratic/polynomial eigenproblems.
- **Determinants (`F03`):** `NAG_F03` (`NagF03`) delegating to `Lapack` dense
  and banded determinant/slogdet drivers.
- **Simultaneous Linear Equations (`F04`):** `NAG_F04` (`NagF04`) delegating to
  `Lapack` dense, expert iterative-refinement, banded, tridiagonal, and
  Toeplitz solvers.
- **Orthogonalization (`F05`):** `NAG_F05` (`NagF05`) delegating to `Lapack.orth`.
- **BLAS Support (`F06`):** `NAG_F06` (`NagF06`) delegating to `Blas` Levels
  1-3 (dense, banded, packed, and Givens rotations).
- **LAPACK Linear Equations (`F07`):** `NAG_F07` (`NagF07`) delegating to
  `Lapack` LU, Cholesky, Bunch-Kaufman, banded/packed factorizations,
  equilibration, condition estimation, expert solvers, and Cholesky updates.
- **LAPACK Least Squares & Eigen (`F08`):** `NAG_F08` (`NagF08`) delegating to
  `Lapack` QR/LQ/RQ, GQR/GRQ, GGLSE/GGGLM, GSVD, banded/tridiagonal/subset
  symmetric EVD, ordered Schur/QZ, condition numbers, and QR updates.
- **Randomized NLA (`F10`):** `NAG_F10` (`NagF10`) delegating to `RandLinAlg`
  (`rsvd`, SRDCT `dctProjection`, adaptive `randQb`, and `nystrom`).
- **Further Linear Algebra Support (`F16`):** `NAG_F16` (`NagF16`) delegating
  to `Blas` extended-precision `DotAcc` kernels, matrix norms/scaling, and
  integer vector ops.
