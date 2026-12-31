# Pillar 3 Roadmap: Large-Scale Sparse Systems, Sparse Eigenproblems, FFT & Wavelets (`lib/sparse`, `lib/fft` & `lib/compat/nag/sparsefft`)

Sub-roadmap of [../nag.md](../nag.md) (`P3`). Completes NAG Mark 31.1 parity
for **`F11`** (*Large Scale Linear Systems*), **`F12`** (*Large Scale
Eigenproblems*), **`C06`** (*FFT, DCT/DST, Circular Convolution & Fast Gauss
Transform*), and **`C09`** (*1D/2D/3D Wavelet Transforms*) by extending Rune's
already-extensive **`lib/sparse`** and **`lib/fft`** libraries in-place (zero
duplication) and shipping **`lib/compat/nag/sparsefft`**.

Depends on: **Pillar 0** (`FloatConst`, `DotAcc`) and **Pillar 2** (`Lapack`
QEP/ordered-Schur helpers for FEAST and sparse polynomial eigenproblems).

---

## NAG Mark 31.1 Chapter Coverage Ledger (`4` Chapters)

| Ch | NAG Mark 31.1 Scope | Existing Rune Baseline | Gaps Closed in Pillar 3 | Target Library | `lib/compat/nag/sparsefft` |
|---|---|---|---|---|---|
| `F11` | Sparse direct LU/Chol + norm/cond (`f11m*`); Krylov RGMRES/CGS/Bi-CGSTAB($\ell$)/TFQMR/CG/SYMMLQ (`f11b*`/`g*`); ILU/IC/SSOR/block-Jacobi/**Additive Schwarz** (`f11d*`/`j*`); CS/SCS matvec & sort (`f11x*`/`z*`); reverse-comm | `lib/sparse` (`SparseLu`, `SparseChol`, `SparseLdlt`, `SparseQr`, 15 preconds incl. ILUTP/SPAI/AMG, 14 Krylov solvers) | **Additive Schwarz / RAS domain-decomposition preconditioner** (`f11d*`), pure step-state reverse-comm Krylov drivers (`SparseKrylovRev`), symmetric-storage SCS helpers | `lib/sparse` | `NagF11` |
| `F12` | ARPACK implicitly restarted Arnoldi/Lanczos (`f12a*`-`f12f*`, reverse-comm, shift-invert, std/gen/SVD); **FEAST** contour-integration subspace eigensolver (`f12j*`, std/gen/polynomial) | `SparseEigen` (`eigsh`, `eigs`, `lobpcg`, `svds`, `svdsRandomized`) | **FEAST contour-integration eigensolver** (real/complex, Hermitian & non-Hermitian, std/gen/polynomial), **sparse QEP/PEP**, pure step-state reverse-comm ARPACK/FEAST drivers | `lib/sparse` (`SparseEigen`) | `NagF12` |
| `C06` (FFT) | 1D/2D/3D/multi-D real/complex/Hermitian FFTs (`c06p*`/`f*`), DCT/DST, circular conv/corr, **Fast Gauss Transform (`c06sa`)** | `lib/fft` (`Fft`, `Dct`, `FftConv`, `Harmonic`, `Nufft`, `Stft`, `Spectral` -- exceeds NAG FFT/DCT) | **Fast Gauss Transform (FGT / Improved FGT)** (`c06sa`) in `lib/fft` | `lib/fft` (`Harmonic` or `Fgt`) | `NagC06` |
| `C09` | 1D CWT, 1D/2D/**3D** single- & multi-level DWT (Haar/Db/Sym/Coif/Bior/Beylkin), 1D/2D MODWT | `lib/fft/Wavelet` (1D/2D DWT/SWT/CWT/packets, 15 Bior, Db 1..20, Sym 2..20, Coif 1..5) | **3D single- & multi-level DWT (`c09fa`-`c09fd`)**, **Beylkin wavelet** bank, **2D wavelet packets**, **integer lifting wavelets (CDF 5/3, 9/7)**, explicit MODWT parity | `lib/fft` (`Wavelet`) | `NagC09` |

---

## Acyclic `library.build` Blueprint

```text
lib/sparse/library.build:
  requires collections random binary rational pretty pretty/repl io tensor math/algebra sparse/exact end
  exports (... SparsePrecond, SparseKrylov, SparseKrylovRev, SparseEigen, ...)

lib/fft/library.build:
  requires collections pretty pretty/repl random math/float tensor stats/core end
  exports (... Fft, Dct, FftConv, Harmonic, Fgt, Nufft, Stft, Spectral, Wavelet, ...)

lib/compat/nag/sparsefft/library.build:
  requires collections random math/algebra math/float tensor sparse fft end
  exports (signature NAG_C06, structure NagC06,
           signature NAG_C09, structure NagC09,
           signature NAG_F11, structure NagF11,
           signature NAG_F12, structure NagF12)
```

---

## SML '97 Design Principles & Conventions

1. **Preserve Existing `SparseError`/`SparseLimits` & `FftError`/`FftLimits`:**
   All additions to `lib/sparse` and `lib/fft` follow their established error,
   limits, backend-hook, and `Tensor.t` / `SparseMat.t` / `LinearOp.t`
   conventions (`Area: Numerical computing and statistics`).
2. **Pure Step-State Reverse-Communication Adapters (`D7`):**
   Layer 1 closure/operator drivers (`SparseKrylov`, `SparseEigen`) remain the
   primary ergonomic API. For NAG `F11` (`f11bd`/`f11be`/`f11gd`/`f11ge`) and
   `F12` (`f12ac`/`f12ad`/`f12fc`/`f12jc`), `SparseKrylovRev` and
   `SparseEigen.feastStep` expose pure immutable step-state transitions
   `step : state -> response -> NeedMatVec of ... | NeedPrecond of ... | NeedShiftSolve of ... | Done of result`
   with zero hidden mutable globals.

---

## Algorithmic Specifications by Subsystem

### 1. Additive Schwarz Preconditioner & Sparse Krylov Reverse-Comm (`F11`)
- **Overlapping Additive Schwarz / Restricted Additive Schwarz (RAS, `f11d*`):**
  Graph partitioning into $p$ subdomains via `SparseOrder` multilevel
  partitioner, configurable algebraic overlap level $\delta \ge 0$, local
  subdomain solves via `SparseLu`/`SparseChol`/`Ilu0`, and optional coarse-grid
  correction.
- **Step-State Reverse Communication (`SparseKrylovRev`):** Pure resumable
  state machines for CG, SYMMLQ, MINRES, RGMRES, CGS, Bi-CGSTAB($\ell$), and
  TFQMR (real & complex), matching NAG `F11` monitoring & termination norms.

### 2. FEAST Contour Eigensolver & Sparse Polynomial EVP (`F12`)
- **FEAST Subspace Iteration (`f12j*`, Polizzi 2009 / Tang-Polizzi):**
  - Given real interval $[E_{\min}, E_{\max}]$ (Hermitian) or closed contour
    $\Gamma \subset \mathbb{C}$ (non-Hermitian ellipse/polygon), evaluate
    spectral projector $Q = \frac{1}{2\pi i}\oint_\Gamma (zB - A)^{-1} B Y\,dz$
    via Gauss-Legendre / Zolotarev / Trapezoidal contour quadrature nodes $z_k$.
  - Solve shifted sparse linear systems $(z_k B - A) X_k = B Y$ via
    `SparseLu`/`SparseLdlt` (direct) or `SparseKrylov` (iterative) with
    conjugate-pair halving for real matrices.
  - Perform Rayleigh-Ritz projection onto subspace $Q$, check residual norms,
    adapt subspace size $m_0$ if contour eigenvalue count exceeds initial guess,
    and iterate to tolerance.
- **Sparse Quadratic & Polynomial Eigenproblems (`sparseQep`, `sparsePep`):**
  Companion linearization over `LinearOp.t` / block `SparseMat.t` solved via
  shift-invert Krylov-Schur (`SparseEigen.eigsOp`) or FEAST contour integration.

### 3. Fast Gauss Transform (`Fgt`, `C06` `c06sa`)
- **Greengard-Strain FGT & Yang-Duraiswami-Gumerov Improved FGT (IFGT):**
  Evaluates $G(y_j) = \sum_{i=1}^N q_i \exp(-\|y_j - x_i\|^2 / h^2)$ in
  $O(N + M)$ time for $d = 1, 2, 3$ (box Hermite/Taylor tensor expansions) and
  higher dimensions via $k$-center clustering + multivariate Taylor truncation
  with rigorous truncation error bound $\varepsilon$.

### 4. 3D DWT, Beylkin Filter, 2D Wavelet Packets & Lifting (`Wavelet`, `C09`)
- **3D Separable Single- & Multi-Level DWT (`dwt3d`, `idwt3d`, `wavedec3`, `waverec3`):**
  Full 8-subband (`aaa`, `aad`, `ada`, `add`, `daa`, `dad`, `dda`, `ddd`)
  decomposition over rank-3 `Tensor.f64`/`Tensor.f32` with all 7 border modes
  and exact perfect reconstruction.
- **Additional Filters & Transforms:** Beylkin (18-tap) filter bank (`c09aa`),
  2D quadtree wavelet packets (`wpdec2`/`wpBestBasis2`), Sweldens integer-to-
  integer lifting wavelets (CDF 5/3 & 9/7), and 1D/2D MODWT (`c09da`/`c09ea`)
  exact circular shift alignment matching NAG `C09`.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`nagconf --only p3`):**
  - `F11`: `SciPy.sparse.linalg` + Matrix Market matrices (BCSSTK, Sherman,
    Poisson 2D/3D) verifying residual $\|Ax-b\|/\|b\|$ and RAS convergence speedup.
  - `F12`: `SciPy.sparse.linalg.{eigsh,eigs}` + dense `Lapack` ground truth on
    interior eigenvalue clusters for FEAST (verifying exact multiplicity count
    and every eigenvalue inside $[E_{\min}, E_{\max}]$ / ellipse $\Gamma$).
  - `C06` FGT: direct $O(NM)$ evaluation via `DotAcc` confirming relative error
    $\le \varepsilon$ across $d = 1, 2, 3, 6$.
  - `C09`: `PyWavelets` (`pywt.dwtn`/`idwtn` 3D, `pywt.wavedecn`) + Parseval
    energy conservation and perfect reconstruction $\|x - \text{idwt}(\text{dwt}(x))\|_\infty < 10^{-13}$.
- **16 MiB Fixed-Heap Bombs:** Oversized 3D tensor / FEAST subspace / Schwarz
  overlap bombs trapped cleanly by `SparseLimits.strict` and `FftLimits.strictLimits`.

---

## Milestone DAG (`P3.M0`-`P3.M6`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P3.M0** | Draft and verify verbatim `*_sig.sml` headers for `SparsePrecond` Schwarz, `SparseKrylovRev`, `SparseEigen` FEAST/QEP, `Fgt`, `Wavelet` 3D/Beylkin/lifting, and `lib/compat/nag/sparsefft` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7`, `P2.M3` |
| **P3.M1** | Implement Additive Schwarz / RAS preconditioner and `SparseKrylovRev` pure step-state reverse-comm drivers in `lib/sparse` | `P3.M0` |
| **P3.M2** | Implement FEAST contour eigensolver (Hermitian & non-Hermitian, std/gen/poly), sparse QEP/PEP, and reverse-comm ARPACK/FEAST step adapters in `lib/sparse` | `P3.M1` |
| **P3.M3** | Implement `Fgt` (1D-nD Fast Gauss Transform / IFGT) and `Wavelet` 3D DWT/multilevel, Beylkin bank, 2D packets, MODWT parity, and CDF 5/3 & 9/7 lifting in `lib/fft` | `P3.M0` |
| **P3.M4** | Implement `lib/compat/nag/sparsefft` (`NagC06`, `NagC09`, `NagF11`, `NagF12`) | `P3.M2`, `P3.M3` |
| **P3.M5** | Pillar 3 sign-off: `nagconf --only p3 --oracle-check`, QuickCheck `props.sml`, 16 MiB bomb proofs, `make docs`, `make check-docs`, and `bin/rune-test --level milestone --changed` | `P3.M4` |
