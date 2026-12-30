# Pillar 2 Roadmap: Dense Linear Algebra, Matrix Functions & Randomized NLA (`lib/tensor` & `lib/compat/nag/linalg`)

Sub-roadmap of [../nag.md](../nag.md) (`P2`). Brings Rune's pure-SML dense
linear algebra stack (**`lib/tensor`**: `Blas`, `Lapack`, and new
`RandLinAlg`) to full mathematical parity with NAG Mark 31.1 Chapters
**`F01`-`F08`**, **`F10`** (*Randomized Numerical Linear Algebra*), and
**`F16`** (*Further Linear Algebra Support*), paired with vertical-slice
compatibility libraries under **`lib/compat/nag/linalg`**.

Depends on: **Pillar 0** (`FloatConst`, `DotAcc`, `RandomEngine`,
`TensorOptimize` error unification).

---

## NAG Mark 31.1 Chapter Coverage Ledger (`10` Chapters)

| Ch | NAG Mark 31.1 Scope | Layer 1 Modules (`lib/tensor`) | `lib/compat/nag/linalg` | Primary Oracles |
|---|---|---|---|---|
| `F01` | Matrix functions (`expm`, `logm`, `sqrtm`, `sinm`, `cosm`, `sinhm`, `coshm`, real $A^p$, Schur-Parlett `funm`), Fr\'echet derivatives & condition estimators, CARE/DARE Riccati, storage format conversions, Kronecker/Sylvester | `Lapack` (`lapack_func.sml`), `Tensor` | `NagF01` | `SciPy.linalg`, `mpmath`, analytic identities |
| `F02` | High-level dense eigensystem & SVD drivers, left & right eigenvectors, **Quadratic/Polynomial Eigenvalue Problems (QEP/PEP)** | `Lapack` (`lapack_spectral.sml`) | `NagF02` | `SciPy.linalg`, residual $\|(\lambda^2 M + \lambda C + K)v\|$ |
| `F03` | Determinants of general, symmetric, SPD, and banded matrices | `Lapack` (`det`, `slogdet`, `bandedSlogdet`) | `NagF03` | `NumPy.linalg.slogdet` |
| `F04` | Driver/expert dense, banded, tridiagonal, **Toeplitz (Levinson-Durbin / Trench)**, and iterative-refinement linear system solvers | `Lapack` (`lapack_core.sml`) | `NagF04` | `SciPy.linalg.solve_toeplitz` / LAPACK |
| `F05` | Vector & matrix orthogonalization (modified Gram-Schmidt w/ reorthogonalization & Householder) | `Lapack` | `NagF05` | `SciPy.linalg.orth`, $\|Q^T Q - I\|$ |
| `F06` | Complete BLAS Levels 1, 2, 3 (general, symmetric/Hermitian, triangular, **banded**, **packed**), Givens `rotg`/`rot`/`rotmg`/`rotm` | `Blas` | `NagF06` | `SciPy.linalg.blas`, `NumPy` |
| `F07` | Full LAPACK linear equations: LU, Cholesky, Bunch-Kaufman, **banded Cholesky (`pbtrf`/`pbtrs`)**, **packed (`pptrf`/`sptrf`/`hptrf`)**, **RFP**, equilibration (`geequ`/`poequ`), iterative refinement (`gesvx`/`posvx`/`sysvx`), **Cholesky rank-1 update/downdate** | `Lapack` (`lapack_core.sml`) | `NagF07` | `SciPy.linalg.lapack`, backward stability |
| `F08` | Full LAPACK LS & Eigen: QR/LQ/RQ/QL, **GQR/GRQ**, **GSVD (`ggsvd3`)**, **constrained/generalized LS (`gglse`/`ggglm`)**, **banded/tridiagonal eigensolvers (`sbev`/`stevr` MRRR)**, **subset `syevr`/`syevx`**, **ordered Schur/QZ (`trsen`/`tgsen`)**, **eigenvalue condition numbers (`trsna`)**, **QR rank-1 updates** | `Lapack` (`lapack_spectral.sml`, `lapack_qz.sml`) | `NagF08` | `SciPy.linalg.lapack`, orthogonality & residual checks |
| `F10` | **Randomized Numerical Linear Algebra (Mark 31.1):** Randomized SVD with subspace power iterations (`f10ca`), fast DCT random projections (`f10da`), randomized QB & Nystr\"om low-rank approximations | `RandLinAlg` (new in `lib/tensor`) | `NagF10` | `SciPy`/`NumPy` exact SVD error bounds |
| `F16` | BLAS Technical Forum extensions: extended-precision dot/gemv (`DotAcc`), integer vector ops, matrix norms (`Fro`/`One`/`Inf`/`Max`) & scaling | `Blas` | `NagF16` | `NumPy`/`SciPy`, `DotAcc` exact |

---

## Acyclic `library.build` Blueprint

```text
lib/tensor/library.build:
  requires binary collections rational random pretty pretty/repl math/float end
  exports (... Blas, Einsum, Lapack, RandLinAlg, TensorOptimize, ...)
  (* Preserves existing pluggable Blas.backend / Lapack.backend hooks; ZERO C FFI *)

lib/compat/nag/linalg/library.build:
  requires collections random math/algebra math/float tensor end
  exports (signature NAG_F01, structure NagF01, ...,
           signature NAG_F08, structure NagF08,
           signature NAG_F10, structure NagF10,
           signature NAG_F16, structure NagF16)
```

---

## SML '97 Design Principles & Conventions

1. **Zero Duplication with `lib/tensor`:** Every dense routine extends `Blas`
   or `Lapack` (or adds `RandLinAlg`) directly over `Tensor.f64`, `Tensor.f32`,
   `Tensor.c128`, and `Tensor.c64`, keeping `TensorError.Error` and
   `TensorLimits.t` uniform (`Area: Numerical computing and statistics`).
2. **Row-Major SML Native Storage + Zero-Copy Packed/Banded Layouts:** Layer 1
   uses clean typed records for banded (`{kl, ku, data : Tensor.t}`) and packed
   triangular/symmetric (`{uplo, n, data : Tensor.t}`) matrices, while
   `lib/compat/nag/linalg` adapts column-major LAPACK/NAG layouts where
   requested.
3. **Deterministic Randomized NLA (`F10`):** Every randomized routine in
   `RandLinAlg` takes an explicit `Random.gen` (or `RandomEngine.state`) and
   returns the updated generator beside the decomposition.
4. **Backward Stability & Native Backend Compatibility:** All pure-SML kernels
   preserve `Lapack.backend` / `Blas.backend` dispatch hooks and use internal
   `RealArray.array` scratch inside pure calls.

---

## Algorithmic Specifications by Subsystem

### 1. Banded/Packed BLAS & Extended BLAS (`F06`, `F16`)
- Banded L2 (`gbmv`, `sbmv`, `hbmv`, `tbmv`, `tbsv`), packed L2 (`spmv`,
  `hpmv`, `tpmv`, `tpsv`, `spr`, `hpr`, `spr2`, `hpr2`), modified Givens
  rotations (`rotmg`, `rotm`), and `F16` extended-precision `dotEx`/`gemvEx`
  backed directly by `lib/math/float/DotAcc` (`dot2` / `dotExact`).

### 2. Expert Linear Systems, Toeplitz & Updates (`F03`, `F04`, `F05`, `F07`)
- **Banded & Packed Factorizations:** Banded Cholesky `pbtrf`/`pbtrs`,
  packed Cholesky `pptrf`/`pptrs`, packed symmetric/Hermitian Bunch-Kaufman
  `sptrf`/`hptrf`, and Rectangular Full Packed (RFP) conversions.
- **Equilibration & Iterative Refinement (`gesvx`/`posvx`/`sysvx`):**
  Row/column equilibration (`geequ`/`poequ`), Hager-Higham 1-norm condition
  estimation (`gecon`/`pocon`), mixed/extended-precision residual iterative
  refinement (`gerfs` using `DotAcc.dot2`) with Skeel forward/backward error
  bounds (`ferr`, `berr`).
- **Toeplitz Systems (`F04`):** Levinson-Durbin $O(n^2)$ solver for symmetric
  SPD and nonsymmetric Toeplitz systems + Bareiss/Trench inversion.
- **Rank-1 Factor Updates:** Gill-Golub-Murray-Saunders Cholesky rank-1 update
  & hyperbolic downdate (`cholUpdate`, `cholDowndate`) and Daniel-Gragg-
  Kaufman-Stewart QR rank-1 update (`qrUpdate`, `qrInsertCol`, `qrDeleteCol`).

### 3. Advanced LAPACK Least Squares, GSVD & Spectral Routines (`F02`, `F08`)
- **Generalized QR & Least Squares:** `gqr`/`grq`, equality-constrained least
  squares **`gglse`** (via GRQ), and general Gauss-Markov linear model
  **`ggglm`** (via GQR).
- **Generalized SVD (`ggsvd3`):** Paige-Saunders / Bai-Zha preprocessing +
  2x2 Kogbetliantz CSD yielding $A = U \Sigma_1 [0, R] Q^T$,
  $B = V \Sigma_2 [0, R] Q^T$.
- **Banded, Tridiagonal & Subset Symmetric Eigensolvers:** Banded Householder
  reduction to tridiagonal (`sbev`/`hbev`), **Dhillon-Parlett MRRR (`stevr`)**
  and bisection + inverse iteration (`syevx`/`syevr`) for index-range or
  value-interval eigenpairs.
- **Ordered Schur/QZ, Condition Numbers & Left Eigenvectors:**
  Bai-Demmel / K\aa gstr\"om-Poromaa direct block swapping for ordered real and
  complex Schur (`trsen`) and QZ (`tgsen`), reciprocal condition numbers for
  eigenvalues and invariant subspaces (`trsna`), and full left + right
  eigenvectors (`eigBoth`).
- **Quadratic & Polynomial Eigenvalue Problems (`F02`):** Companion
  linearization with Fan-Lin-Van Dooren optimal tropical scaling (`qep`, `pep`)
  solved via `qzReal`/`qzComplex` with backward-error polishing.

### 4. Advanced Matrix Functions, Fr\'echet Derivatives & Riccati (`F01`)
- **Trigonometric, Hyperbolic & Real Power:** Al-Mohy-Higham-Relton scaling
  and squaring for `sinm`, `cosm`, `sinhm`, `coshm`; Schur-Pad\'e real matrix
  power `matrixRealPower` ($A^p$ for $p \in \mathbb{R}$).
- **General Matrix Function (`funm`):** **Davies-Higham Schur-Parlett
  algorithm** with confluent-eigenvalue block clustering and Taylor/divided-
  difference diagonal blocks.
- **Fr\'echet Derivatives & Condition Numbers:** Al-Mohy-Higham Fr\'echet
  derivatives $L_{\exp}(A, E)$, $L_{\log}(A, E)$, $L_{\mathrm{sqrt}}(A, E)$,
  plus Higham-Tisseur 1-norm condition estimators (`expmCond`, `logmCond`,
  `sqrtmCond`).
- **Algebraic Riccati Equations:** Laub ordered-Schur + Newton-Kleinman
  polishing for continuous (**CARE**) and discrete (**DARE**) Riccati equations.

### 5. Randomized Numerical Linear Algebra (`RandLinAlg`, `F10`)
- **Randomized SVD (`f10ca`):** Halko-Martinsson-Tropp range finder with
  Gaussian or SRFT sketch, $q$ subspace power iterations with QR
  reorthogonalization (for spectral decay stability), and small exact SVD.
- **Fast DCT Random Projections (`f10da`):** Subsampled Randomized Discrete
  Cosine Transform (SRDCT) via lightweight internal radix-2 DCT (zero `lib/fft`
  cycle!) for $O(mn \log n)$ Johnson-Lindenstrauss sketching.
- **Adaptive Randomized QB & Symmetric Nystr\"om:** Fixed-precision tolerance
  rank-revealing QB (`randQb`) and SPSD Nystr\"om low-rank approximation.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`nagconf --only p2`):** `SciPy.linalg` + `SciPy.linalg.blas` +
  `SciPy.linalg.lapack` + `NumPy.linalg` + `mpmath` (for matrix functions and
  Fr\'echet derivatives via complex-step $L_f(A, E) \approx \operatorname{Im}
  f(A + ihE)/h$).
- **Self-Verifiers:** Backward stability $\|Ax-b\|/(\|A\|\|x\|) \le c n \varepsilon$,
  $\|Q^T Q - I\| \le c n \varepsilon$, GSVD reconstruction, QEP residual,
  Riccati residual $\|A^T X + X A - X B R^{-1} B^T X + Q\|$, and exact Eckart-
  Young tail bound comparison for `RandLinAlg.rsvd`.
- **16 MiB Fixed-Heap Bombs:** Oversized matrix dimensions exceeding
  `TensorLimits.strict`, singular / near-singular matrices in `gesvx`/`gglse`/
  CARE, and zero-rank matrices in `rsvd` -- all raise `TensorError.Error` cleanly.

---

## Milestone DAG (`P2.M0`-`P2.M7`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P2.M0** | Draft and verify verbatim `*_sig.sml` extensions to `Blas`, `Lapack`, new `RandLinAlg`, and `lib/compat/nag/linalg` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7` |
| **P2.M1** | Implement banded/packed BLAS L2, modified Givens, and `F16` extended-precision `DotAcc` BLAS extensions in `lib/tensor/blas.sml` | `P2.M0` |
| **P2.M2** | Implement `F03`/`F04`/`F05`/`F07` banded/packed/RFP factorizations, equilibration, `gesvx`/`posvx`/`sysvx` iterative refinement, Levinson-Durbin Toeplitz, and Cholesky/QR rank-1 updates | `P2.M1` |
| **P2.M3** | Implement `F02`/`F08` `gqr`/`grq`, `gglse`/`ggglm`, `ggsvd3`, `sbev`/`stevr` MRRR, `syevr`/`syevx`, ordered Schur/QZ (`trsen`/`tgsen`), `trsna`, left eigenvectors, and QEP/PEP | `P2.M2` |
| **P2.M4** | Implement `F01` `sinm`/`cosm`/`sinhm`/`coshm`, real `A^p`, Davies-Higham Schur-Parlett `funm`, Fr\'echet derivatives & condition numbers, and CARE/DARE Riccati | `P2.M3` |
| **P2.M5** | Implement `F10` `RandLinAlg` (`rsvd`, SRDCT `dctProjection`, adaptive `randQb`, Nystr\"om) | `P2.M2` |
| **P2.M6** | Implement `lib/compat/nag/linalg` (`NagF01`-`NagF08`, `NagF10`, `NagF16`) mapping both active and superseded F01-F05/F07/F08 routines cleanly | `P2.M1`-`P2.M5` |
| **P2.M7** | Pillar 2 sign-off: `nagconf --only p2 --oracle-check`, QuickCheck `props.sml`, 16 MiB bomb proofs, `make docs`, `make check-docs`, and `bin/rune-test --level milestone --changed` | `P2.M6` |
