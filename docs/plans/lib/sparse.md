# Roadmap: Pure Standard ML '97 Sparse Matrices, N-D Sparse Tensors, SuiteSparse-Class Direct Solvers, Krylov/AMG Iterative Solvers, Spectral Solvers, Exact Sparse Algebra & Interop (`lib/sparse`, `lib/sparse/io`, `lib/sparse/plot`)

**Status:** Complete (`M0`–`M21`, 2026-12-23; all eleven architectural decisions `D1`–`D11` resolved with the owner via `/grill-me`, fulfilling `CAP-A050` of `docs/plans/lib/missing1.md` and Layer 1 mathematical unification under `docs/plans/math/math.md`).

Building directly on Rune's native unboxed N-dimensional tensor engine (`lib/tensor`: `RealVector`/`RealArray`-backed `Tensor.f64` and interleaved `Tensor.c128`, packed `Word8Vector` hardware dtypes, open boxed algebraic `TensorDtype`, cache-blocked pure-SML `Blas` Levels 1–3, full `Lapack` LU/Cholesky/QR/SVD/Schur/EVD, and `ExactLinAlg`), exact arbitrary-precision rationals (`lib/rational`), binary IEEE-754 codecs (`lib/binary`), deterministic splittable SplitMix64 PRNG (`lib/random`), Wadler–Lindig layout (`lib/pretty`), Unicode handling (`lib/unicode`), bounded streaming I/O (`lib/io`), archive/compression codecs (`lib/tensor/io`, `lib/compress`, `lib/zip`), and native vector/statistical plotting (`lib/plot`, `lib/viz`) — while keeping `runtime/`, `src/isa/`, all compiler-required libraries (`lib/basis`, `lib/collections`, `lib/binary`, `lib/unicode`, `lib/digest`, `lib/compiler`), host-built `*.plan` build plans (`rune.plan`, `runeopt.plan`, `runeisa.plan`, `runeffi.plan`) as well as `runedoc.plan`, `rune-repl.plan`, `rhc.plan`, and `rprolog.plan` **completely untouched** (only `rlisp.plan` and `rscheme.plan` in `RUNE_ONLY_PLANS` are regenerated solely to reflect `M17`'s removal of `SparseLinAlg` from `lib/math/float/library.build`), and [libhosts.sml](../../../tests/runner/libhosts.sml) **completely untouched** — this roadmap specifies **three strictly acyclic, `RuneOnly`, 100% pure-SML '97, zero-FFI (`no _prim`) libraries (`lib/sparse`, `lib/sparse/io`, `lib/sparse/plot`, `Area: Mathematics, time, and finance`)** together with a **zero-duplication consolidation refactoring** removing the legacy `SparseLinAlg` stopgap from `lib/math/float` and migrating its 4 downstream consumers (`lib/graph`, `lib/graphviz`, `lib/ml`, `lib/ml/io`) directly onto `lib/sparse`:

1. **Core Pure-SML Sparse Matrix, N-D Sparse Tensor & Solver Engine (`lib/sparse` — `23` sealed demand-loaded modules, zero `zip`, zero `json`, zero `plot`, zero `math/float`):**
   - **Witness-Typed Multi-Format Sparse Matrices & Builders (`SparseError`, `SparseBackend`, `SparseMat`, `SparseBuild`, `DynSparse`):** One polymorphic `'a SparseMat.t` reusing `TensorDtype.dtype` across all 17 built-in hardware & exact witnesses (`F64`/`C128` native unboxed `RealVector` fast paths, `F32`/`C64`/integers/`Bool` packed `Word8Vector`, `IntInf`/`Rational`/open `TensorDtype.ring` & `field` boxed vectors), with **CSR**, **CSC**, **COO**, **BSR**, **BSC**, and **DIA** immutable compressed/structured representations ($O(1)$ CSR↔CSC transpose/adjoint), explicit mutable incremental assembly builders (**`CooBuilder`**, **`Dok`**, **`Lil`**), dynamically-typed **`DynSparse.t`** for heterogeneous I/O, explicit structural-zero preservation (`eliminateZeros`/`prune`), Gustavson $O(\text{flops})$ `SpGEMM`, `SpADD`, `SpMV`/`SpMM` (with `Tensor.t` and `RealVector`), Hadamard operations, Kronecker `kron`/`kronsum`, `blockDiag`/`hstack`/`vstack`/`bmat`, slicing/fancy indexing, matrix norms, Hager–Higham `onenormest`/`condest`, structured `SparseError` diagnostics & DoS `SparseLimits` (including direct fill-in caps), and pluggable **`SPARSE_BACKEND`** accelerator hook records (`registerBackend`, `withBackend`).
   - **First-Class Matrix-Free Operators (`LinearOp`):** Algebraic `'a LinearOp.t` (`matvec`, `rmatvec`, `matmat`, `rmatmat`, `+`/`-`/`*`/`scale`/`transpose`/`adjoint`/`pow`/`shift`/`normalEq`, `fromSparse`, `fromDense`, `fromDiag`, `fromFn`) unifying explicit sparse matrices, PDE stencils, FFT/convolution operators, normal equations, shift-invert operators, and `lib/autograd` JVP/VJP/HVP operators across every iterative and spectral solver.
   - **N-D Sparse Tensors (`SparseTensor`):** Arbitrary-rank ($r \ge 0$) witness-typed sparse tensors in **COO** and **CSF** (Compressed Sparse Fiber) formats supporting canonical sorting & duplicate summation, mode-$n$ dense contraction (`ttm`), **MTTKRP** (Matricized Tensor Times Khatri–Rao Product for CP/PARAFAC & Tucker decompositions), `ttv`, sparse-sparse & sparse-dense contraction, slicing/permutation/unfolding/matricization, `toTensor`/`fromTensor`, and native **FROSTT `.tns`** streaming I/O (`SparseTns`).
   - **SuiteSparse-Grade Orderings & Symbolic Analysis (`SparseOrder`):** Pure-SML **AMD** (Amestoy–Davis–Duff quotient graph with supervariables and aggressive absorption), **COLAMD** (Davis–Gilbert–Larimore–Ng), **RCM** (Reverse Cuthill–McKee with George–Liu pseudo-peripheral starter), multilevel **Nested Dissection (`ndOrder`)** (heavy-edge coarsening + Fiduccia–Mattheyses vertex-separator bisection), **Dulmage–Mendelsohn BTF (`dmperm`)** (Hopcroft–Karp maximum bipartite matching + Tarjan SCC + structural rank), **MC64-style max-product bipartite matching & Ruiz equilibration**, and Davis symbolic elimination-tree analysis (`etree`, `ataEtree`, `postorder`, `colCounts`, `rowCounts`, `reach`, `symbolicCholesky`, `symbolicQr`).
   - **SuiteSparse-Class Pure-SML Direct Solvers (`SparseChol`, `SparseLdlt`, `SparseLu`, `SparseQr`, `SparseDirect`):** Real (`F64`/`F32`) and complex (`C128`/`C64`), symbolic/numeric factorization split for nonlinear/Newton pattern reuse, multi-RHS solves over `Tensor`, `slogdet`/inertia, and iterative refinement:
     - **Supernodal BLAS-3 & Simplicial Cholesky (`SparseChol`):** CHOLMOD-style supernode amalgamation invoking `lib/tensor`'s cache-blocked `Blas.gemm`/`trsm`/`syrk`/`herk` plus Davis–Hager **rank-1 update & downdate** (`cholUpdate`/`cholDowndate`).
     - **Symmetric / Hermitian Indefinite $LDL^T$ / $LDL^H$ (`SparseLdlt`):** Davis simplified $1 \times 1$ fast path plus **Sparse Bunch–Kaufman / Duff–Reid $1 \times 1$ and $2 \times 2$ pivoting** with exact Sylvester inertia `{pos, zero, neg}` for saddle-point, KKT, interior-point, and Helmholtz systems.
     - **Unsymmetric Sparse LU (`SparseLu`):** **Gilbert–Peierls left-looking sparse LU** with partial threshold pivoting plus **KLU-style BTF block-triangular LU** (factorizing Dulmage–Mendelsohn diagonal blocks independently) with optional MC64/Ruiz equilibration.
     - **Sparse Householder QR (`SparseQr`):** SPQR/CSparse-style left-looking Householder QR ($AP = QR$) with implicit $V$ storage, `applyQ`/`applyQH`, overdetermined least-squares (`solveLeastSquares`), and minimum-norm underdetermined solves (`solveMinNorm`).
   - **Full Iterative Krylov, Preconditioner & Algebraic Multigrid Suite (`SparsePrecond`, `SparseKrylov`):**
     - **Krylov Solvers:** **CG**, **MINRES**, **SYMMLQ**, **GMRES($m$)**, **FGMRES**, **LGMRES**, **BiCGSTAB**, **BiCGSTAB($\ell$)**, **TFQMR**, **QMR**, **IDR($s$)**, **CGS**, **LSQR**, and **LSMR** (with Tikhonov damping $\lambda$ and standard error estimates) over `'a LinearOp.t` (real `F64` and complex `C128`, left/right/split preconditioning, warm starts, residual traces, callbacks).
     - **Preconditioners:** Point & Block **Jacobi**, **SOR / SSOR**, **IC(0)** / **ICT** / **MIC** (diagonal-shift safeguard), **ILU(0)** / **ILU($k$)** / **ILUT** / **ILUTP** (Saad dual-threshold + column pivoting), **Chebyshev polynomial** (matrix-free), **SPAI** (Frobenius-norm sparse approximate inverse), and **Algebraic Multigrid (AMG)** — both Classical **Ruge–Stüben AMG** and **Smoothed Aggregation AMG** (`V`/`W`/`F` cycles, Jacobi/Gauss–Seidel/SSOR/Chebyshev smoothers, direct coarse solve via `SparseDirect`).
   - **ARPACK/PRIMME/PROPACK-Class Spectral Solvers & Matrix Function Actions (`SparseEigen`, `SparseFunc`):**
     - **Symmetric / Hermitian (`eigsh`):** **Thick-Restart Lanczos (TRLan)** + **preconditioned LOBPCG** (directly pairing with AMG/IC/ILU), supporting standard $Ax = \lambda x$, generalized $Ax = \lambda Bx$ (Cholesky, regular, **shift-invert** $(A - \sigma B)^{-1}$, buckling, Cayley modes via `SparseDirect`), targeting `LM`/`SM`/`LA`/`SA`/`BE`/nearest-$\sigma$.
     - **General Non-Symmetric (`eigs`):** Real & complex **Krylov–Schur** (Stewart 2001 over `Lapack.schur`), standard & generalized & shift-invert, targeting `LM`/`SM`/`LR`/`SR`/`LI`/`SI`.
     - **Sparse SVD (`svds`) & Basic Spectral Tools:** Thick-Restart **Golub–Kahan–Lanczos** bidiagonalization (computing both largest and smallest singular triplets) + **Randomized Sparse SVD** (Halko–Martinsson–Tropp) + `powerIteration` / `inverseIteration` / `subspaceIteration`.
     - **Sparse Matrix Functions (`SparseFunc`):** **Al-Mohy & Higham (2011) `expmv`** (`expmMultiply` for $e^{tA} v$, $e^{tA} B$, and equispaced time grids without dense $e^{tA}$) + Krylov Arnoldi/Lanczos **`action`** for $\varphi_k(tA)v$, $\sqrt{A}v$, $\cos(t\sqrt{A})v$, and arbitrary analytic $f(A)v$.
   - **Exact & Algebraic Sparse Linear Algebra (`SparseExact`):** Over `Rational.t`, $\mathbb{F}_p$, $\mathbb{F}_2$, and any `TensorDtype.field` (zero dependency on `lib/math/algebra`): **Markowitz-pivoted Sparse LU / RREF** (`solve`, `solveAll`, `rank`, `nullspace`, `det`), **Structured Gaussian Elimination + Wiedemann & Block Wiedemann** over finite fields & $\mathbb{F}_2$ (scalar & matrix Berlekamp–Massey), and **Dixon $p$-adic Lifting** (`dixonSolve`) for swell-free exact `Rational` sparse linear systems.
   - **Standard Scientific Text Codecs, ASCII Spy & REPL (`SparseMtx`, `SparseHb`, `SparseTns`, `SparsePretty`, `SparseRepl`):** Streaming bomb-bounded NIST **Matrix Market (`.mtx`)**, **Harwell–Boeing / Rutherford–Boeing (`.hb`/`.rb`)**, and **FROSTT (`.tns`)** readers & writers, ASCII sparsity spy / factor / convergence `Pretty.doc` tables, and automatic `Compiler.addPrettyPrinter` hooks in `rune-repl`.
2. **Compressed & SciPy Archive Interchange (`lib/sparse/io` — `2` sealed demand-loaded modules):**
   - **`SparseNpz`:** Byte-compatible `scipy.sparse.save_npz` / `load_npz` for CSR, CSC, COO, BSR, and DIA (plus N-D COO/CSF `.npz` serialization) built over `lib/tensor/io`'s `TensorNpz`.
   - **`SparseCompressIo`:** Streaming bomb-bounded `.mtx.gz`/`.mtx.zst`, `.hb.gz`/`.hb.zst`, and `.tns.gz`/`.tns.zst` codecs over `lib/compress`.
3. **Publication-Grade Sparse Diagnostics & Visualizations (`lib/sparse/plot` — `2` sealed demand-loaded modules):**
   - **`SparsePlotTheme` & `SparsePlot`:** High-resolution `Plot.figure` (`VizFigure.t`) builders over `lib/plot` and `lib/viz` exportable to SVG, PNG, and PDF — exact and density-binned `spyPlot`, side-by-side fill-in `orderingComparePlot`, `eliminationTreePlot`, semilogy `krylovConvergencePlot`, complex-plane `spectrumPlot` / singular-value scree, and `amgHierarchyPlot`.
4. **Zero-Duplication Consolidation Refactoring (`M17`):**
   - Remove legacy `SparseLinAlg` (`sparse_linalg_sig.sml`, `sparse_linalg.sml`) from `lib/math/float` (keeping `lib/math/float` and its 18 non-sparse dependents lean).
   - Migrate all 4 downstream consumers (`lib/graph`, `lib/graphviz`, `lib/ml`, `lib/ml/io`), their tests, and `examples/ml/svm_libsvm_sparse.sml` directly onto `lib/sparse`.
   - Add **`GraphSparse`** inside `lib/graph` providing zero-glue `GraphCsr` ↔ `SparseMat.f64` bridges (`adjacencyMatrix`, `laplacian`, `normalizedLaplacian`, `randomWalkLaplacian`, `incidenceMatrix`, `transitionMatrix`, `fromSparseAdjacency`).
5. **Explicit Non-Goals (Clean Boundaries & Future Handoffs):**
   - Native C/Fortran/GPU FFI adapters (`SuiteSparse` UMFPACK/CHOLMOD/SPQR/KLU, `SuperLU`, `ARPACK-NG`, `cuSPARSE`, `MKL PARDISO`) belong to a dedicated future FFI accelerator roadmap plugging cleanly into `SparseBackend.registerBackend` (`D1`) with zero public API churn.
   - VM/JIT SIMD instructions and parallel multi-threaded `SpMV`/multifrontal task schedulers belong to Rune's VM/JIT and concurrent-runtime roadmaps (`D1`).
   - Full PDE/FEM mesh assembly, boundary-condition DSLs, and physics engines belong to `lib/physics` (`CAP-A054`) and `lib/cad` (`CAP-A077`), built cleanly atop `lib/sparse`.
   - Interior-point / LP / MILP / QP / conic optimization belongs to `lib/simplex` (`Part B`) or a dedicated convex optimization library consuming `SparseLdlt`/`SparseDirect`.
   - Compilation on non-Rune SML '97 host compilers (`MLton`, `Poly/ML`, `SML/NJ`, `MLKit`) is outside scope (`lib/sparse`, `lib/sparse/io`, `lib/sparse/plot`, and `examples/sparse/*` are all `RuneOnly`).

---

## Critical Review of `missing1.md` (`CAP-A050`) & Ecosystem Alignment

Evaluating `CAP-A050` (`lib/sparse`) in `docs/plans/lib/missing1.md` against the current Rune codebase (where `lib/tensor`, `lib/tensor/io`, `lib/math/*`, `lib/graph`, `lib/graphviz`, `lib/ml`, `lib/autograd`, and `lib/nn` are already built) surfaced six concrete architectural tensions that this roadmap resolves cleanly:

1. **100% Pure SML '97 + Pluggable `SPARSE_BACKEND` Hooks vs. C FFI (`D1`):** `missing1.md` sketched a Hybrid model wrapping `SuiteSparse` and `ARPACK` via `lib/ffi/runtime`. However, `/usr/include/suitesparse` and `/usr/include/arpack` C headers are not installed on the target Linux/Windows hosts, C/Fortran FFI copies buffers across the native boundary, and every recent Rune scientific/ML library (`lib/tensor`, `lib/ml`, `lib/autograd`, `lib/nn`, `lib/gis`, `lib/bio`, `lib/astro`, `lib/chem`) proved the value of a 100% pure-SML reference engine with pluggable backend hooks. Implementing all sparse formats, orderings, direct factorizations (calling `lib/tensor`'s cache-blocked `Blas`/`Lapack` inside supernodal Cholesky and Krylov–Schur), Krylov/AMG solvers, eigensolvers, and exact sparse solvers natively in pure SML delivers zero-FFI portability and bit-exact SplitMix64 determinism today, while `SparseBackend.registerBackend` keeps native SuiteSparse/SuperLU/ARPACK/cuSPARSE acceleration drop-in ready.
2. **Eliminating `lib/math/float/SparseLinAlg` Duplication & Keeping `lib/math/float` Lean (`D2`):** `missing1.md` proposed `lib/sparse` requiring `collections`, `math`, `tensor`. Meanwhile, `lib/math/float` currently carries a 2,152-line `SparseLinAlg` module added earlier as a stopgap for `lib/graphviz` and `lib/ml`. Codebase inspection shows **zero** internal callers of `SparseLinAlg` inside `lib/math/*` and only **4 downstream libraries** (`lib/graph`, `lib/graphviz`, `lib/ml`, `lib/ml/io`), while `lib/tensor` already supplies every dense `Blas`/`Lapack` routine and `Complex.t = TensorDtype.complex128` that `lib/sparse` needs. Placing `lib/sparse` **beside** `lib/math/float` over `lib/tensor` (zero dependency on `lib/math/float`), removing `SparseLinAlg` from `lib/math/float`, and migrating those 4 consumers directly onto `lib/sparse` achieves strict single-ownership (per `docs/plans/math/math.md` and `missing1.md`) while keeping `lib/math/float`'s 18 non-sparse dependents (`audio`, `astro`, `bio`, `chem`, `cube`, `finance`, `gis`, `plot`, `autograd`, `nn`, `lisp`, `scheme`, `mathml/eval`, etc.) completely free of transitive sparse dependencies.
3. **Reusing `TensorDtype` Across 2-D Matrices, N-D Sparse Tensors & Exact Sparse Solvers (`D3`, `D4`, `D9`):** Rather than inventing a second scalar type system or restricting to `real`-only matrices, reusing `TensorDtype.dtype` natively gives `lib/sparse` zero-coercion interop with `lib/tensor`, unboxed `RealVector` speed for `F64` and interleaved `C128`, packed `Word8Vector` for `F32`/`C64`/integers/`Bool` (essential for Matrix Market `pattern` and graph topologies), N-D sparse tensors (`SparseTensor` COO/CSF with MTTKRP), and exact sparse linear algebra (`SparseExact` over `Rational.t`, $\mathbb{F}_p$, $\mathbb{F}_2$, and open boxed fields) without importing `lib/math/algebra`.
4. **Closing the Indefinite, Unsymmetric, Least-Squares, AMG & Matrix-Function Gaps (`D5`, `D6`, `D7`, `D8`):** `missing1.md` listed CSR/CSC/COO/BSR, ILU(0)/ILUT, CG/BiCGSTAB/MINRES/GMRES, UMFPACK/CHOLMOD, and Arnoldi/Lanczos. Real scientific computing, FEM (`lib/physics`), circuit/power simulation, control, and graph/ML workloads equally require **DIA** stencil storage, **matrix-free `LinearOp`**, **COLAMD** + **Nested Dissection** + **Dulmage–Mendelsohn BTF (`dmperm`)** + **MC64/Ruiz equilibration**, **Supernodal BLAS-3 Cholesky + rank-1 update/downdate**, **indefinite $2 \times 2$ Bunch–Kaufman $LDL^T$**, **KLU-style BTF-LU**, **Sparse Householder QR**, **LSQR/LSMR**, **FGMRES/IDR($s$)/BiCGSTAB($\ell$)**, **ILU($k$)/ILUTP/SPAI/AMG (Ruge–Stüben + Smoothed Aggregation)**, **preconditioned LOBPCG**, **generalized & shift-invert `eigsh`/`eigs`**, **Golub–Kahan–Lanczos `svds`**, and **Al-Mohy–Higham `expmv`**.
5. **Isolating Heavy I/O & Plotting Dependencies via a 3-Library Split (`D10`):** Pure-SML Matrix Market `.mtx`, Harwell–Boeing/Rutherford–Boeing `.hb`/`.rb`, and FROSTT `.tns` codecs need only `unicode` and `io`, so they live directly in lean `lib/sparse` alongside `SparsePretty` and `SparseRepl`. Heavy dependencies (`lib/zip`, `lib/compress`, `lib/tensor/io`, `lib/plot`, `lib/viz`, `lib/draw`, `lib/font`) stay isolated in companion **`lib/sparse/io`** and **`lib/sparse/plot`**, so `lib/graph`, `lib/graphviz`, and `lib/ml` pull zero plotting or compression overhead from `lib/sparse`.
6. **Live 3-Engine Multi-Oracle Verification Already Installed Locally (`D11`):** Inspection of the host environment verified three complementary external oracles already installed: (1) Python **`SciPy 1.11.4` (`scipy.sparse`, `scipy.sparse.linalg`, `scipy.io`) + `NumPy 1.26.4`** (SuperLU, ARPACK, Krylov, `expm_multiply`, `.mtx`/`.hb`/`.npz`), (2) **`R` with `Matrix 1.6.5`** (compiled SuiteSparse **CHOLMOD**, **CXSparse**, **AMD**, **COLAMD**, **SPQR**!), and (3) **`SymPy 1.12` + `PARI/GP`** (exact rational/integer/finite-field verification) — enabling exhaustive live differential testing in `bin/rune-external sparseconf --require-oracles` with zero missing system dependencies!

---

## Owner-Confirmed Architectural Decisions (`D1`–`D11`)

All eleven branches of the design tree were walked through one-by-one and confirmed with the owner on 2026-12-22:

| ID | Branch | Confirmed Decision |
|---|---|---|
| **D1** | **Implementation Model & Accelerator Hooks** | **100% Pure SML '97** (zero C FFI, zero `_prim`, zero `runtime/`/`src/isa/` changes), `RuneOnly` (`libhosts.sml` untouched). Provide pluggable **`SPARSE_BACKEND`** hook records (`registerBackend`, `withBackend`, `minNnz`/`minFlops` thresholds) for future SuiteSparse/SuperLU/ARPACK/cuSPARSE FFI roadmaps. |
| **D2** | **Package Topology & `SparseLinAlg` Consolidation** | Place `lib/sparse` **beside** `lib/math/float` over `lib/tensor` (zero dependency on `lib/math/float`), **remove `SparseLinAlg` from `lib/math/float`**, and directly migrate its 4 consumers (`lib/graph`, `lib/graphviz`, `lib/ml`, `lib/ml/io`), their tests, and `examples/ml/svm_libsvm_sparse.sml` onto `lib/sparse`. |
| **D3** | **Scalar Dtype & Mutability Model** | **Witness-typed polymorphic `'a SparseMat.t`** reusing `TensorDtype.dtype` (unboxed `RealVector` for `F64`/`C128`, packed `Word8Vector` for `F32`/`C64`/integers/`Bool`, boxed `'a vector` for `IntInf`/`Rational`/open `ring` & `field`) + `DynSparse.t` for I/O; immutable compressed formats paired with explicit mutable incremental builders (`CooBuilder`, `Dok`, `Lil`). |
| **D4** | **Storage Formats, `LinearOp` & N-D Sparse Tensors** | Full 2-D multi-format suite (**CSR**, **CSC**, **COO**, **BSR**, **BSC**, **DIA**, plus mutable `CooBuilder`/`Dok`/`Lil`) + first-class matrix-free **`LinearOp`** + full sparse algebra (Gustavson `SpGEMM`, `SpADD`, `SpMV`/`SpMM`, `kron`/`kronsum`, `bmat`/`hstack`/`vstack`/`blockDiag`, slicing, `onenormest`/`condest`) **PLUS N-D Sparse Tensors (`SparseTensor` in COO & CSF formats with mode-$n$ `ttm`, MTTKRP, `ttv`, and contraction)**. |
| **D5** | **Fill-Reducing Orderings & Symbolic Analysis** | Full SuiteSparse-grade **`SparseOrder`**: **AMD**, **COLAMD**, **RCM**, pure-SML multilevel **Nested Dissection** (METIS-style), **Dulmage–Mendelsohn BTF (`dmperm` / structural rank)**, **MC64-style max-product matching & Ruiz equilibration**, plus elimination tree / postorder / column-counts / reach symbolic analysis. |
| **D6** | **Direct Sparse Solvers (`SparseDirect`)** | Full SuiteSparse-class direct suite (real & complex, symbolic/numeric split, multi-RHS, iterative refinement): **Supernodal BLAS-3 Cholesky** + Davis–Hager **rank-1 update/downdate**; **Symmetric/Hermitian Indefinite $LDL^T$/$LDL^H$** with $1 \times 1$ & $2 \times 2$ Bunch–Kaufman pivoting & exact inertia; **Gilbert–Peierls LU** + **KLU-style BTF block-triangular LU**; and **Sparse Householder QR** (overdetermined least-squares & underdetermined minimum-norm). |
| **D7** | **Iterative Krylov Solvers & Preconditioners** | Full Krylov suite over `'a LinearOp.t` (real & complex): **CG**, **MINRES**, **SYMMLQ**, **GMRES/FGMRES/LGMRES**, **BiCGSTAB/BiCGSTAB($\ell$)**, **TFQMR/QMR**, **IDR($s$)**, **CGS**, **LSQR**, **LSMR**. Preconditioners: Point/Block **Jacobi**, **SOR/SSOR**, **IC(0)/ICT/MIC**, **ILU(0)/ILU($k$)/ILUT/ILUTP**, **Chebyshev polynomial**, **SPAI**, AND **Algebraic Multigrid (Classical Ruge–Stüben & Smoothed Aggregation AMG with `V`/`W`/`F` cycles)**. |
| **D8** | **Sparse Eigensolvers, SVD & Matrix Functions** | Full ARPACK/PRIMME/PROPACK + Matrix Functions suite: Symmetric/Hermitian **`eigsh`** (Thick-Restart Lanczos + preconditioned **LOBPCG**, standard & generalized & shift-invert/buckling/Cayley), Non-symmetric **`eigs`** (real & complex **Krylov–Schur**, standard & generalized & shift-invert), Sparse SVD **`svds`** (Thick-Restart **Golub–Kahan–Lanczos** for largest & smallest + Randomized SVD + `powerIteration`/`inverseIteration`/`subspaceIteration`), AND **`SparseFunc`** (**Al-Mohy & Higham `expmv`** + Krylov $f(A)v$ action). |
| **D9** | **Exact & Algebraic Sparse Solvers (`SparseExact`)** | Full **`SparseExact`** over `TensorDtype.field` (`Rational.t`, $\mathbb{F}_p$, $\mathbb{F}_2$, open boxed fields; zero dependency on `lib/math/algebra`): **Markowitz-pivoted Sparse LU / RREF** (`solve`, `solveAll`, `rank`, `nullspace`, `det`), **Structured Gaussian Elimination + Wiedemann & Block Wiedemann** over finite fields & $\mathbb{F}_2$, and **Dixon $p$-adic lifting** for swell-free exact `Rational` sparse solves. |
| **D10** | **File Formats, Companion Packages & Plotting** | **3-library split** (`Area: Mathematics, time, and finance`): lean **`lib/sparse`** core (Matrix Market `.mtx`, Harwell–Boeing/Rutherford–Boeing `.hb`/`.rb`, FROSTT `.tns`, `SparsePretty` ASCII spy, `SparseRepl`) + **`lib/sparse/io`** (SciPy-compatible `.npz` via `lib/tensor/io` + compressed `.mtx.gz`/`.zst`/`.hb.gz`/`.tns.gz` via `lib/compress`) + **`lib/sparse/plot`** (spy, fill-in comparison, elimination tree, Krylov convergence, spectra, AMG hierarchy over `lib/plot`/`lib/viz`). |
| **D11** | **Invariants, Graph Bridge, Bomb Proof & Oracles** | Preserve **explicit structural zeros** by default (`eliminateZeros`/`prune` explicit); structured `SparseError` + `SparseLimits` (incl. direct fill-in cap); fast-fail `NonFiniteInput` before solvers; **16 MiB `lib/sparse/@bomb-bound`** proof; **3-oracle `bin/rune-external sparseconf`** (SciPy 1.11.4 + R `Matrix 1.6.5` CHOLMOD/CXSparse/SPQR + SymPy 1.12 / PARI/GP + offline residual certificates); **`GraphSparse`** (`GraphCsr` ↔ `SparseMat` Laplacian/adjacency/incidence) in `lib/graph`; and **8 standalone `RuneOnly` examples** under `examples/sparse/`. |

---

## Dependency Graph (Strictly Acyclic)

```mermaid
flowchart TD
    basis["lib/basis (RealVector, Word8Vector, IntInf, Real32, Compiler)"]
    core["lib/collections, lib/binary, lib/unicode, lib/rational, lib/random, lib/pretty, lib/io"]
    tensor["lib/tensor (TensorDtype, Tensor, Blas, Lapack, ExactLinAlg)"]

    sparse["lib/sparse (23 modules, Pure SML, RuneOnly, Area: Mathematics, time, and finance)"]
    math_float["lib/math/float (SparseLinAlg removed; scalar/dense float math only)"]

    compress_zip["lib/compress, lib/zip, lib/tensor/io (TensorNpz)"]
    sparse_io["lib/sparse/io (2 modules: SparseNpz, SparseCompressIo)"]

    viz_plot["lib/color, lib/geom2d, lib/font, lib/image, lib/draw, lib/viz, lib/plot"]
    sparse_plot["lib/sparse/plot (2 modules: SparsePlotTheme, SparsePlot)"]

    graph["lib/graph (+GraphSparse; migrated off SparseLinAlg)"]
    graphviz["lib/graphviz (migrated off SparseLinAlg)"]
    ml["lib/ml & lib/ml/io (migrated off SparseLinAlg)"]

    future_ffi["Future: lib/sparse/suitesparse (SuiteSparse/ARPACK/cuSPARSE FFI via SPARSE_BACKEND)"]
    future_sci["Future: lib/physics (FEM), lib/stats, lib/symbolic, lib/cad"]

    basis --> core --> tensor
    core & tensor --> sparse
    core & tensor --> math_float

    sparse & compress_zip --> sparse_io
    sparse & tensor & viz_plot --> sparse_plot

    math_float & sparse --> graph --> graphviz
    math_float & tensor & sparse --> ml
    sparse -.-> future_ffi
    sparse -.-> future_sci
```

---

## Status & Milestone DAG (`M0`–`M21`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Owner-approved roadmap promoted to `docs/plans/lib/sparse.md` | Owner `/grill-me` approval | Complete |
| **M1** | **Foundations, Error Contract, Limits, Backend Hooks & Unboxed Storage (`SparseError`, `SparseBackend`, `sparse_storage`):** `lib/sparse/{library.build,README.md}`, structured `error_code` & DoS `limits` (dimensions, nnz, fill-in cap, format size, tensor rank), `SPARSE_BACKEND` registry & scoped `withBackend`, internal `SReal64`/`SBytes`/`SBoxed` value storage reusing `TensorDtype` | M0 | Complete |
| **M2** | **Core 2-D Multi-Format Sparse Matrices, Builders & `DynSparse` (`SparseMat` Core, `SparseBuild`, `DynSparse`):** immutable **CSR**, **CSC**, **COO**, **BSR**, **BSC**, **DIA** formats; $O(1)$ CSR↔CSC transpose/adjoint; duplicate summation; explicit zero preservation & `eliminateZeros`/`prune`; mutable `CooBuilder`, `Dok`, `Lil`; `toTensor`/`fromTensor`; slicing, `sliceRows`, `rowEntries`, `scaleRows`, `scaleCols`, `colNormsSq`; `DynSparse` NEP-50 casting | M1 | Complete |
| **M3** | **Sparse Algebra, Matrix Construction & Matrix-Free Operators (`SparseMat` Algebra, `LinearOp`):** Gustavson $O(\text{flops})$ `SpGEMM` ($AB$), `SpADD` ($\alpha A + \beta B$), `SpMV`/`SpMM` across CSR/CSC/BSR/DIA (dense `Tensor.t` & `RealVector` fast paths), Hadamard ops, `kron`/`kronsum`, `blockDiag`/`hstack`/`vstack`/`bmat`, `diags`/`eye`/`tril`/`triu`, norms (`fro`/`1`/`inf`/`max`), Hager–Higham `onenormest`/`condest`, and algebraic `'a LinearOp.t` combinators | M2 | Complete |
| **M4** | **N-D Sparse Tensors (`SparseTensor` & `SparseTns`):** arbitrary-rank ($r \ge 0$) COO and **CSF** (Compressed Sparse Fiber) sparse tensors, canonicalization/duplicate summation, mode-$n$ dense contraction (`ttm`), **MTTKRP**, `ttv`, sparse-sparse & sparse-dense contraction, slice/permute/unfold/matricize, `toTensor`/`fromTensor`, and streaming bomb-bounded **FROSTT `.tns`** reader/writer | M2 | Complete |
| **M5** | **Fill-Reducing Orderings & Symbolic Analysis (`SparseOrder`):** **AMD** (quotient graph + supervariables + aggressive absorption), **COLAMD**, **RCM** (George–Liu pseudo-peripheral), multilevel **Nested Dissection (`ndOrder`)**, **Dulmage–Mendelsohn BTF (`dmperm` / structural rank)**, **MC64-style max-product matching & Ruiz equilibration**, plus elimination trees (`etree`, `ataEtree`), `postorder`, `colCounts`/`rowCounts`, `reach`, `symbolicCholesky`, `symbolicQr`, bandwidth/profile | M3 | Complete |
| **M6** | **Supernodal BLAS-3 Sparse Cholesky & Rank-1 Update/Downdate (`SparseChol`):** real (`F64`/`F32`) & complex (`C128`/`C64`) HPD Cholesky ($PAP^H = LL^H$), simplicial + supernodal BLAS-3 (`Blas.gemm`/`trsm`/`syrk`/`herk`) numeric kernels, symbolic/numeric split (`analyze`/`factorize`/`refactor`), multi-RHS `solveVec`/`solveDense`, `logdet`, iterative refinement, and Davis–Hager **`cholUpdate`/`cholDowndate`** | M5 | Complete |
| **M7** | **Sparse Symmetric / Hermitian Indefinite $LDL^T$/$LDL^H$ (`SparseLdlt`):** Davis simplified $1 \times 1$ fast path + **Sparse Bunch–Kaufman / Duff–Reid $1 \times 1$ and $2 \times 2$ pivoting** (real symmetric & complex Hermitian), symbolic/numeric split, exact Sylvester **inertia `{pos, zero, neg}`**, `slogdet`, multi-RHS solves, and iterative refinement | M5 | Complete |
| **M8** | **Sparse Unsymmetric LU & KLU-Style BTF-LU (`SparseLu`):** **Gilbert–Peierls left-looking sparse LU** (`PAQ = LU`) with partial threshold pivoting + **KLU-style BTF block-triangular LU** (factorizing Dulmage–Mendelsohn diagonal blocks independently), optional MC64/Ruiz equilibration, symbolic/numeric split, `solve`/`solveT`/`solveH` (single & multi-RHS), `slogdet`, and iterative refinement (real & complex) | M5 | Complete |
| **M9** | **Sparse Householder QR & Unified Direct Facade (`SparseQr`, `SparseDirect`):** SPQR/CSparse-style left-looking sparse Householder QR (`AP = QR`), implicit $V$ storage, `applyQ`/`applyQH`, `rFactor`, overdetermined `solveLeastSquares`, underdetermined minimum-norm `solveMinNorm`, rank-revealing column threshold (real & complex), and unified `SparseDirect` dispatcher with `SPARSE_BACKEND` hooks | M6, M7, M8 | Complete |
| **M10** | **Classic Preconditioners, SPAI & Algebraic Multigrid (`SparsePrecond`):** Point & Block **Jacobi**, **SOR/SSOR**, **IC(0)**/**ICT**/**MIC** (shifted safeguard), **ILU(0)**/**ILU($k$)**/**ILUT**/**ILUTP** (column pivoting), **Chebyshev polynomial** (matrix-free), **SPAI** (Frobenius approximate inverse), and **Algebraic Multigrid (AMG)** — Classical **Ruge–Stüben** & **Smoothed Aggregation** (`V`/`W`/`F` cycles, Jacobi/GS/SSOR/Chebyshev smoothers, direct coarse solve via `SparseDirect`) | M3, M9 | Complete |
| **M11** | **Full Iterative Krylov Solver Suite (`SparseKrylov`):** matrix-free real & complex solvers over `'a LinearOp.t` with left/right/split preconditioning, `rtol`/`atol`, warm starts, residual traces, and callbacks: **CG**, **MINRES**, **SYMMLQ**, **GMRES($m$)**, **FGMRES**, **LGMRES**, **BiCGSTAB**, **BiCGSTAB($\ell$)**, **TFQMR**, **QMR**, **IDR($s$)**, **CGS**, **LSQR**, and **LSMR** (with Tikhonov damping $\lambda$) | M3, M10 | Complete |
| **M12** | **Sparse Eigensolvers & Sparse SVD (`SparseEigen`):** symmetric/Hermitian **`eigsh`** (Thick-Restart Lanczos + **preconditioned LOBPCG**, standard & generalized $Ax = \lambda Bx$ with Cholesky / shift-invert / buckling / Cayley modes), general non-symmetric **`eigs`** (real & complex **Krylov–Schur** via `Lapack.schur`, standard & generalized & shift-invert), sparse SVD **`svds`** (Thick-Restart **Golub–Kahan–Lanczos** for largest & smallest + Randomized Sparse SVD), and `powerIteration`/`inverseIteration`/`subspaceIteration` | M9, M10, M11 | Complete |
| **M13** | **Sparse Matrix Function Actions (`SparseFunc`):** **Al-Mohy & Higham (2011) `expmv`** (`expmMultiply` for $e^{tA}v$, $e^{tA}B$, and equispaced time grids without dense $e^{tA}$) plus Krylov Arnoldi/Lanczos **`action`** for $\varphi_k(tA)v$ exponential integrators, $\sqrt{A}v$, $\cos(t\sqrt{A})v$, and arbitrary scalar $f(A)v$ | M3, M12 | Complete |
| **M14** | **Exact & Algebraic Sparse Solvers (`SparseExact`):** over `Rational.t`, $\mathbb{F}_p$, $\mathbb{F}_2$, and open `TensorDtype.field` (zero dep on `lib/math/algebra`): **Markowitz-pivoted Sparse LU / RREF** (`solve`, `solveAll`, `rank`, `nullspace`, `det`), **Structured Gaussian Elimination + Wiedemann & Block Wiedemann** over finite fields & $\mathbb{F}_2$ (scalar & matrix Berlekamp–Massey), and **Dixon $p$-adic Lifting** (`dixonSolve`) for swell-free exact `Rational` sparse linear systems | M3, M5 | Complete |
| **M15** | **Scientific Formats, Pretty-Printing & REPL (`SparseMtx`, `SparseHb`, `SparsePretty`, `SparseRepl`):** streaming bomb-bounded NIST **Matrix Market (`.mtx`)** & **Harwell–Boeing / Rutherford–Boeing (`.hb`/`.rb`)** readers/writers, ASCII sparsity spy / factor / convergence `Pretty.doc` formatters, and automatic `Compiler.addPrettyPrinter` registration in `REPL_LIBS` + `tests/repl/library_sparse.{in,expected}` | M4, M9, M11, M12 | Complete |
| **M16** | **Companion Packages (`lib/sparse/io` & `lib/sparse/plot`):** `SparseNpz` (SciPy-compatible `.npz` CSR/CSC/COO/BSR/DIA + N-D `.npz`), `SparseCompressIo` (`.mtx.gz`/`.zst`, `.hb.gz`/`.zst`, `.tns.gz`/`.zst`), and `SparsePlotTheme`/`SparsePlot` (`spyPlot`, `orderingComparePlot`, `eliminationTreePlot`, `krylovConvergencePlot`, `spectrumPlot`, `amgHierarchyPlot`) | M15 | Complete |
| **M17** | **Zero-Duplication Consolidation Migration (`lib/math/float`, `lib/graph`, `lib/graphviz`, `lib/ml`, `lib/ml/io`):** remove `SparseLinAlg` from `lib/math/float`; migrate `lib/graph` (adding **`GraphSparse`** `GraphCsr` ↔ `SparseMat` Laplacian/adjacency/incidence), `lib/graphviz`, `lib/ml`, `lib/ml/io`, `examples/ml/svm_libsvm_sparse.sml`, and their tests directly onto `lib/sparse`; verify zero regressions across all 4 migrated suites | M12 | Complete |
| **M18** | **Comprehensive Unit, QuickCheck Algebraic Law, Residual & 16 MiB Bomb Proof Suites:** `tests/lib/sparse/*`, `tests/lib/sparse/io/*`, `tests/lib/sparse/plot/*`, factorization/Krylov/spectral/MTTKRP/exact backward-error & certificate tests, and `tests/runner/sparse-bomb-bound.sml` (`lib/sparse/@bomb-bound` under `runevm --heap 16M`) | M13, M14, M16, M17 | Complete |
| **M19** | **3-Oracle Multi-Engine Conformance Runner (`bin/rune-external sparseconf`):** `tests/runner/sparseconf.sml` wired into `external-main.sml` — offline KATs & backward-error certificates (`--no-oracle`) + live 3-oracle cross-checking (`--require-oracles`) against (1) **SciPy 1.11.4 + NumPy 1.26.4**, (2) **R `Matrix 1.6.5`** (SuiteSparse CHOLMOD/CXSparse/AMD/COLAMD/SPQR), and (3) **SymPy 1.12 + PARI/GP (`gp`)** | M18 | Complete |
| **M20** | **8 Standalone `RuneOnly` Examples (`examples/sparse/`) & Pure-SML Benchmarks:** 2D/3D Poisson FEM + AMG vs. Supernodal Cholesky, circuit/power BTF-LU (`SparseLu` KLU), saddle-point Stokes indefinite $LDL^T$ + MINRES, sparse QR tomography least-squares, quantum/graph Laplacian shift-invert `eigsh`/LOBPCG + `eigs`, `expmv` heat/Schrödinger time evolution, N-D CSF tensor MTTKRP CP-ALS + FROSTT `.tns`, and exact $\mathbb{F}_2$/$\mathbb{Q}$ Block Wiedemann & Dixon lifting + `SparsePlot` figures | M18 | Complete |
| **M21** | **Repository Wiring, `runedoc` Parity & Final Campaign Verification:** `Makefile` (`REPL_LIBS`, `DOCS_DEDICATED_LIBS`, `DOCS_SPARSE_IO`, `DOCS_SPARSE_PLOT`, `DOCS_OVERVIEW`, `EXTERNAL_SRCS`, updated `DOCS_GRAPH`/`DOCS_GRAPHVIZ`/`DOCS_ML*`), `AGENTS.md`, `tests/runner/{tools,components.tsv,exampleprojects,external-main}.sml`, `make docs && make check-docs`, full `bin/rune-test` (`sparse` + `--changed`), `lib/sparse/@bomb-bound`, `test-repl`, and `bin/rune-external sparseconf --require-oracles` | M19, M20 | Complete |

```mermaid
flowchart TD
  M0["M0: Roadmap & decisions D1-D11"]
  M1["M1: SparseError, SparseLimits, SparseBackend, Storage"]
  M2["M2: SparseMat (CSR/CSC/COO/BSR/BSC/DIA), SparseBuild, DynSparse"]
  M3["M3: SpGEMM/SpADD/SpMM, kron/bmat, onenormest, LinearOp"]
  M4["M4: N-D SparseTensor (COO/CSF, ttm, MTTKRP) & SparseTns"]
  M5["M5: SparseOrder (AMD, COLAMD, RCM, ND, dmperm/BTF, MC64/Ruiz, etree)"]
  M6["M6: SparseChol (Supernodal BLAS-3 Cholesky + rank-1 update/downdate)"]
  M7["M7: SparseLdlt (Davis 1x1 + Indefinite 2x2 Bunch-Kaufman + inertia)"]
  M8["M8: SparseLu (Gilbert-Peierls LU + KLU BTF-LU)"]
  M9["M9: SparseQr (Householder QR) & SparseDirect Facade"]
  M10["M10: SparsePrecond (Jacobi/SSOR/IC/ILU/ILUTP/SPAI/Ruge-Stuben & SA-AMG)"]
  M11["M11: SparseKrylov (CG/MINRES/GMRES/FGMRES/BiCGSTAB/IDR/LSQR/LSMR)"]
  M12["M12: SparseEigen (eigsh TRLan+LOBPCG, eigs Krylov-Schur, svds)"]
  M13["M13: SparseFunc (Al-Mohy-Higham expmv + Krylov f(A)v)"]
  M14["M14: SparseExact (Markowitz LU, Wiedemann/Block Wiedemann, Dixon p-adic)"]
  M15["M15: SparseMtx, SparseHb, SparsePretty, SparseRepl"]
  M16["M16: lib/sparse/io (SciPy .npz, .gz/.zst) & lib/sparse/plot"]
  M17["M17: Remove SparseLinAlg; migrate graph (+GraphSparse), graphviz, ml"]
  M18["M18: Unit, QuickCheck, Certificates & 16 MiB @bomb-bound"]
  M19["M19: 3-Oracle bin/rune-external sparseconf"]
  M20["M20: 8 RuneOnly Examples (examples/sparse/) & Benchmarks"]
  M21["M21: Repo Wiring, runedoc & Final Verification"]

  M0 --> M1 --> M2 --> M3 --> M5
  M2 --> M4 --> M15
  M5 --> M6 --> M9
  M5 --> M7 --> M9
  M5 --> M8 --> M9
  M3 & M9 --> M10 --> M11 --> M12 --> M13
  M3 & M5 --> M14
  M9 & M11 & M12 --> M15 --> M16
  M12 --> M17
  M13 & M14 & M16 & M17 --> M18
  M18 --> M19 --> M21
  M18 --> M20 --> M21
```

---

## Mathematical, Numerical & Algorithmic Specifications

### 1. Canonical Representation, Backing Storage & Structural Zero Invariants

Every `'a SparseMat.t` carries its `'a TensorDtype.dtype` witness, dimensions `(nrows, ncols)` with `nrows >= 0, ncols >= 0`, and one of six immutable internal storage layouts:

- **CSR (Compressed Sparse Row):** `indptr : int vector` of length `nrows + 1` (`indptr[0] = 0`, monotonically non-decreasing, `indptr[nrows] = nnz`), `indices : int vector` of length `nnz` (strictly increasing column indices within each row after canonicalization), and `data : 'a storage` of length `nnz`.
- **CSC (Compressed Sparse Column):** Dual column-major layout (`indptr` of length `ncols + 1`, sorted row `indices` per column). Converting CSR ↔ CSC transpose (`transpose`) is an **$O(1)$ zero-copy view swap** (and `adjoint` swaps CSR ↔ CSC while conjugating complex `data` in $O(\text{nnz})$).
- **COO (Coordinate Triplets):** `rows : int vector`, `cols : int vector`, `data : 'a storage` (optionally unsorted or containing duplicates before `sumDuplicates` / `toCsr` / `toCsc`).
- **BSR / BSC (Block Sparse Row / Column):** Block dimensions `(br, bc)` dividing `(nrows, ncols)` with `br >= 1, bc >= 1`, block pointer vector `bptr`, sorted block minor indices `bind`, and contiguous dense block values `data` of length `nblocks * br * bc` (stored in row-major order inside each $b_r \times b_c$ block so block `SpMV` and `SpMM` execute tight unrolled micro-loops over unboxed `RealVector`).
- **DIA (Diagonal):** `offsets : int vector` (distinct diagonal offsets $k \in [-(nrows - 1), ncols - 1]$) and dense rank-2 `diags : 'a Tensor.t` of shape `[numDiags, L]` matching SciPy's `dia_array` offset convention (`k > 0` superdiagonal, `k < 0` subdiagonal).

**Zero-Coercion Value Storage (Reusing `TensorDtype`):**
- `F64`: unboxed `RealVector.vector` (`length = nnz`).
- `C128`: interleaved unboxed `RealVector.vector` (`length = 2 * nnz`, `[re_0, im_0, ...]`, definitionally equal to `Complex.t`).
- `F32`, `F16`, `BF16`, `C64`, `I64`..`I8`, `U64`..`U8`, `Bool`: packed little-endian `Word8Vector.vector` (with `Bool` 1 byte/entry, supporting pattern-only matrices cleanly).
- `IntInf`, `Rational`, `Boxed` (`TensorDtype.ring`/`field`): boxed `'a vector`.

**Explicit Structural Zero Policy (`D11`):**
- Arithmetic and construction routines preserve explicit zeros (`0.0`) present in stored slots (essential for FEM assembly, symbolic/numeric factorization pattern reuse across Newton iterations, and Matrix Market fidelity).
- `eliminateZeros : 'a t -> 'a t` strips exact zeros (`= zeroOf dtype`), and `prune : {tol : real} -> 'a t -> 'a t` strips entries with $|v| \le \text{tol}$ (real/complex magnitude).
- Duplicate coordinates in `fromTriplets` / `fromCoo` / `CooBuilder.freeze` are **summed** (matching `scipy.sparse` and SuiteSparse `cs_dupl`), with an optional `duplicatePolicy : Sum | KeepLast | Reject` on `SparseBuild`.

### 2. Gustavson $O(\text{flops})$ `SpGEMM`, `SpADD`, `SpMV`/`SpMM` & `onenormest`

- **Gustavson Sparse Matrix Multiplication (`SpGEMM`, $C = A B$ in CSR):**
  - Uses a two-pass symbolic + numeric algorithm with a reusable `int array` marker workspace `marker[0..n-1]` (initialized to `~1`, zero $O(n)$ clear per row!) and dense accumulator `acc[0..n-1]`:
    1. **Symbolic pass:** For each row $i$ of $A$, traverse $k \in \text{row}_i(A)$ and $j \in \text{row}_k(B)$, marking `marker[j] = i` to compute the exact row length `nnz(C_i)` in $O(\text{flops}_i)$ and enforce `limits.maxNnz` *before* allocating `C`'s arrays!
    2. **Numeric pass:** Accumulate `acc[j] += A_{ik} * B_{kj}` into a compact list of touched column indices `cols[0..cnt-1]`, sort `cols` (insertion sort when `cnt <= 32`, heapsort/introsort otherwise) to preserve canonical CSR column ordering, and emit directly into unboxed `RealArray` / `Word8Array`.
- **Blocked `SpMM` ($Y = A X$ for dense $X \in \mathbb{K}^{n \times K}$):**
  - Processes $X$ in column panels of width $K_B = 8$ (unrolled inner loop accumulating 8 scalar `real` locals in Tier-2 JIT XMM homes per CSR nonzero `(c, v)`, amortizing index fetches across 8 dense columns!).
  - For BSR matrices, delegates each $b_r \times b_c$ block multiply to unrolled micro-kernels (or `Blas.gemm` when $b_r b_c K \ge 512$).
- **Hager–Higham 1-Norm Condition Estimator (`onenormest` / `condest`):**
  - Implements Higham & Tisseur (2000) block 1-norm estimator (`t = 2` default columns) over any `'a LinearOp.t` (`matmat` and `rmatmat`), estimating $\|A\|_1$ in typically 2–4 matrix-block products, and `condest` estimates $\kappa_1(A) = \|A\|_1 \|A^{-1}\|_1$ using a `SparseLu` or `SparseChol` factor!

### 3. N-D Sparse Tensors in COO & CSF (`SparseTensor`)

- **Compressed Sparse Fiber (CSF, Smith & Karypis 2015):** Generalizes CSR/CSC to arbitrary rank $r \ge 2$ as a forest of prefix-compressed index trees ordered by a configurable `modeOrder : int list` (default `[0, 1, ..., r - 1]`):
  - Level $0$ stores sorted unique indices of the root mode (`fids[0]`, `fptr[0]`).
  - Level $\ell \in \{1, \dots, r-1\}$ stores child fiber pointers `fptr[l]` and sorted child coordinates `fids[l]` sharing parent fiber prefixes, with unboxed `values` attached at leaf level $r - 1$.
  - Storage savings are substantial on real multi-way tensors (e.g., FROSTT Netflix/NELL/Uber tensors) while enabling sequential cache-friendly DFS fiber traversal!
- **Mode-$n$ Operations & MTTKRP:**
  - **`ttm` (Tensor-Times-Matrix along mode $n$):** $\mathcal{Y} = \mathcal{X} \times_n U$ for sparse $\mathcal{X}$ and dense $U \in \mathbb{K}^{J \times I_n}$, producing sparse or dense output depending on fill.
  - **`mttkrp` (Matricized Tensor Times Khatri–Rao Product):** Given rank-$R$ dense factor matrices $\{A^{(0)}, \dots, A^{(r-1)}\}$ (omitting mode $n$), computes $M \in \mathbb{K}^{I_n \times R}$:
    $$M_{i_n, s} = \sum_{(i_0, \dots, i_{r-1}) \in \operatorname{nnz}(\mathcal{X})} \mathcal{X}_{i_0,\dots,i_{r-1}} \prod_{k \ne n} A^{(k)}_{i_k, s}$$
    in $O(\text{nnz} \cdot R)$ via **CSF fiber-level product caching** (computing partial Hadamard products once per shared upper-level fiber rather than once per nonzero!), directly enabling fast CP-ALS tensor decomposition!
  - **`contract`:** General sparse-sparse and sparse-dense multi-mode contraction lowering to hashed/sorted index-join accumulation, validated against dense `Einsum.contract`.

### 4. Fill-Reducing Orderings & Symbolic Structural Analysis (`SparseOrder`)

- **AMD (Amestoy–Davis–Duff 1996/2004):**
  - Constructs the symmetrized sparsity pattern $A + A^T$ (excluding diagonal), detects dense rows/columns (degree $> \max(16, 10 \sqrt{n})$ placed last to preserve $O(nnz)$ runtime), maintains a compact **quotient graph** of elements and supervariables with exact/approximate external degree bounds $\bar{d}_i$, performs **mass elimination**, **element absorption**, and **hash-based supervariable detection**, and postorders the resulting assembly tree!
- **COLAMD (Davis–Gilbert–Larimore–Ng 2004):**
  - Computes a column permutation $q$ reducing fill in $A Q = LU$ and $A Q = QR$ directly on the bipartite row-column incidence hypergraph of $A$ (never forming dense $A^T A$!), with aggressive absorption of dead rows and dense-row/column isolation.
- **RCM (Reverse Cuthill–McKee):**
  - Connected-component BFS starting from a **George–Liu pseudo-peripheral vertex** (iterated deepest-level minimum-degree node), visiting unvisited neighbors in ascending degree order, and reversing each component to minimize matrix bandwidth and envelope profile.
- **Multilevel Nested Dissection (`ndOrder`):**
  - Pure-SML METIS-style recursive vertex-separator ordering for large 2D/3D PDE meshes:
    1. Coarsen the symmetric adjacency graph via **Heavy-Edge Matching (HEM)** until $|V_k| \le 64$.
    2. Compute a balanced edge bisection via multi-start BFS + greedy boundary growth, convert to a **minimum vertex separator** via Dulmage–Mendelsohn / bipartite max-flow on the boundary bipartite subgraph.
    3. Uncoarsen level-by-level refining the vertex separator via **Fiduccia–Mattheyses (FM)** bucket-queue pass maximizing separator reduction under balance constraint ($|A|, |B| \le 0.55(|A| + |B|)$).
    4. Recursively order parts $A$ and $B$ before the separator $S$ (switching to AMD on leaves $|V| \le 64$).
- **Dulmage–Mendelsohn Decomposition (`dmperm` / BTF):**
  - Maximum-cardinality bipartite matching via **Hopcroft–Karp** ($O(E \sqrt{V})$) + BFS alternating-path classification into coarse blocks (underdetermined $C_1$, square matched $C_2$, overdetermined $C_3$) + **Tarjan Strongly Connected Components (SCC)** on the directed matched graph of $C_2$ yielding fine **Block Triangular Form (BTF)** row/column permutations $(p, q)$, block boundaries `r`, `s`, and exact **structural rank** (`sprank`).
- **MC64-Style Maximum-Product Matching & Ruiz Equilibration (`equilibrate`):**
  - **Ruiz Iterative $\ell_\infty$/$\ell_2$ Scaling:** Alternating row/column diagonal scaling $D_r A D_c$ converging in $\le 15$ sweeps so every row and column has unit norm (preserving symmetry $D_r = D_c$ for symmetric matrices).
  - **Maximum-Product Weighted Bipartite Matching (Duff & Koster MC64):** Shortest augmenting paths (Dijkstra with dual potentials $u_i, v_j$ on transformed edge weights $c_{ij} = \max_k \ln |a_{ik}| - \ln |a_{ij}| \ge 0$) producing both a permutation $q$ putting large nonzeros on the diagonal and dual scaling factors $D_r, D_c$ satisfying $|(D_r A Q D_c)_{ij}| \le 1$ with $|(D_r A Q D_c)_{ii}| = 1$!
- **Symbolic Analysis (Davis *Direct Methods*):**
  - Elimination tree `etree` ($O(\text{nnz}\,\alpha(n))$ with path compression), `ataEtree` (etree of $A^T A$ without forming $A^T A$), DFS `postorder`, Gilbert–Ng–Peyton skeleton-graph `colCounts` / `rowCounts` ($O(\text{nnz}\,\alpha(n))$), topological `reach` for sparse triangular solves $Lx = b$, and `symbolicCholesky` / `symbolicQr`.

### 5. SuiteSparse-Class Pure-SML Direct Solvers (`SparseChol`, `SparseLdlt`, `SparseLu`, `SparseQr`)

All four direct solvers validate finiteness (`NonFiniteInput`), enforce `limits.maxFactorNnz` during symbolic/numeric stages (`FillLimitExceeded`), separate **symbolic analysis** from **numeric factorization** (enabling fast `refactor` on repeated solves with identical sparsity pattern), support both real (`F64`/`F32`) and complex (`C128`/`C64`), support single-vector and multi-RHS `Tensor` solves, and run optional iterative refinement (`refineSteps : int`, default `1`):

1. **Supernodal BLAS-3 & Simplicial Sparse Cholesky (`SparseChol`, CHOLMOD-style):**
   - **Symbolic stage:** Permute via AMD / Nested Dissection / RCM / user permutation, build `etree` + `postorder` + `colCounts`, then detect **fundamental supernodes** (chains of etree parent-child columns with identical lower-triangle sparsity patterns) and **relax/amalgamate** tiny adjacent supernodes (configurable `relaxMerge = 4` zero-fill tolerance) into dense supernode panels of width $s_J$.
   - **Numeric stage (Left-Looking Supernodal):** For each supernode $J$:
     1. Scatter original entries of $A[:, J]$ into dense panel buffer $L_J$ (`RealArray`).
     2. For each descendant supernode $K$ feeding $J$, extract the overlapping sub-block $L_{I, K}$, form dense update $U = L_{I, K} L_{J, K}^H$ using `lib/tensor`'s cache-blocked **`Blas.gemm`** / **`Blas.syrk`** / **`Blas.herk`**, and scatter-subtract into $L_J$ via relative row-index maps!
     3. Factor the dense diagonal block $L_{JJ}$ via **`Lapack.cholesky`** and scale the off-diagonal panel $L_{>J, J}$ via **`Blas.trsm`**!
     4. For tiny/very-sparse subproblems ($n \le 64$ or average supernode size $< 1.5$), automatically use the zero-overhead simplicial up-looking Cholesky kernel.
   - **Rank-1 Update & Downdate (`cholUpdate`, `cholDowndate`, Davis & Hager 1999/2005):** Updates an existing simplicial Cholesky factor $L L^H \pm w w^H$ directly in $O(\text{nnz}(L_{\text{path}}))$ time along the elimination-tree path of `w`'s nonzeros via Givens (update) and hyperbolic (downdate, checking positive-definiteness) rotations!
2. **Sparse Symmetric / Hermitian Indefinite $LDL^T$ / $LDL^H$ (`SparseLdlt`):**
   - **Mode `LdltSimple`:** Davis Algorithm 849 ($1 \times 1$ pivoting) for quasi-definite / diagonally-dominant / SPD systems.
   - **Mode `LdltIndefinite` (Sparse Bunch–Kaufman / Duff–Reid):** Computes $P A P^H = L D L^H$ where $D$ is block-diagonal with $1 \times 1$ and $2 \times 2$ blocks ($\alpha = (1 + \sqrt{17})/8$ threshold pivoting with delayed pivots propagated up the elimination tree / dynamic pivot selection within supernode fronts), guaranteeing backward stability on indefinite saddle-point (Stokes/Navier–Stokes), KKT, interior-point, and Helmholtz systems, and returning exact Sylvester **inertia `{pos, zero, neg}`** (computed directly from signs of $1 \times 1$ pivots and eigenvalues of $2 \times 2$ blocks)!
3. **Sparse Unsymmetric LU (`SparseLu`, Gilbert–Peierls & KLU-Style BTF):**
   - **Gilbert–Peierls Left-Looking Sparse LU (`PAQ = LU`):**
     - Ordering via COLAMD (or AMD on $A + A^T$, or user permutation) with optional MC64/Ruiz equilibration.
     - Column-by-column factorization: for each column $k$, compute the topological reach $\mathcal{R}(k)$ of column $k$ in the current graph of $L$ via DFS (`SparseOrder.reach`), perform sparse triangular solve $L_{1:k-1, 1:k-1} x = A_{:, k}$ touching **only** entries in $\mathcal{R}(k)$, select pivot row via partial threshold pivoting (`pivTol` in `[0, 1]`, default `0.1`, preferring diagonal when $|x_k| \ge \text{pivTol} \cdot \max_{i \ge k} |x_i|$ to preserve sparsity!), record $U_{:, k}$ and $L_{:, k}$, and verify `limits.maxFactorNnz`.
   - **KLU-Style BTF Block-Triangular LU (`btf = true`):**
     - Runs `SparseOrder.dmperm` first; if the matrix decomposes into multiple nontrivial diagonal blocks $B_1, \dots, B_m$, runs COLAMD + Gilbert–Peierls LU **independently** on each diagonal block $B_r$ (skipping singleton $1 \times 1$ blocks in $O(1)$!) and performs block back-substitution using the off-diagonal original CSR/CSC entries of $A$! On circuit/SPICE, chemical-kinetics, and DAG-structured matrices this reduces fill and runtime by 10–100×.
4. **Sparse Householder QR (`SparseQr`, SPQR/CSparse-style):**
   - Orders columns via `COLAMD` (`ataEtree` + `colCounts` + leftmost-row bucket ordering).
   - Left-looking sparse Householder QR storing Householder vectors $V$ in compressed CSC (preserving sparsity pattern bounded by `SymbolicQr`) and upper-triangular $R$ in CSC, with threshold pivot norm check for rank-deficiency detection.
   - `solveLeastSquares` solves $\min_x \|Ax - b\|_2$ for $m \ge n$ via $y = Q^H b$ (`applyQH`) followed by sparse triangular solve $R x = y_{0:n-1}$ without ever forming normal equations $A^T A$!
   - `solveMinNorm` solves underdetermined $Ax = b$ ($m < n$) by factoring $A^T P = Q R$, solving $R^H y = P^T b$, and returning $x = Q y$.

### 6. Preconditioners, Algebraic Multigrid (AMG) & Iterative Krylov Solvers (`SparsePrecond`, `SparseKrylov`)

- **Incomplete Factorizations (`SparsePrecond`):**
  - **Point & Block Jacobi**, **SOR / SSOR** (forward/backward sparse sweeps over CSR with $\omega \in (0, 2)$).
  - **`IC(0)` & `ICT` (Drop-Tolerance Incomplete Cholesky) + `MIC`:** Dual-threshold drop tolerance (`dropTol`, `fillFactor`) with automatic Lin–Moré / Ajiz–Jennings diagonal shift recovery ($A + \alpha D$, doubling $\alpha$ on breakdown so `IC` never crashes on stiff indefinite/nearly-singular SPD matrices!).
  - **`ILU(0)`, `ILU(k)` (Level-of-Fill), `ILUT` & `ILUTP` (Saad 1994):**
    - `ILU(k)` tracks integer fill level $\text{lev}(i, j) = \min(\text{lev}(i, j), \text{lev}(i, p) + \text{lev}(p, j) + 1)$ and drops entries with $\text{lev} > k$.
    - `ILUT` drops entries smaller than `dropTol * ||row_i||_2` and retains at most `p` largest entries in $L$ and $U$ per row.
    - `ILUTP` adds column pivoting with `pivTol` and `permTol` (matching SciPy `spilu` / SuperLU ILU behavior on indefinite/convection-dominated systems!).
  - **Matrix-Free Chebyshev Polynomial Preconditioner:** Degree-$d$ Chebyshev smoother over spectral interval $[\lambda_{\min}, \lambda_{\max}]$ (estimated via a few Lanczos steps if unspecified), requiring only `LinearOp.matvec`!
  - **SPAI (Sparse Approximate Inverse):** Columnwise Frobenius-norm minimization $\min_{m_k} \|A m_k - e_k\|_2$ over a sparsity pattern (initial pattern of $A^T$ or $A^2$, optionally expanded greedily by largest residual entries), solving tiny dense least-squares problems via `Lapack.lstsq`.
- **Algebraic Multigrid (`Amg`, Classical Ruge–Stüben & Smoothed Aggregation):**
  - **Classical Ruge–Stüben AMG (`AmgClassical`):**
    1. **Strength of Connection:** $i$ strongly depends on $j$ iff $-a_{ij} \ge \theta \max_{k \ne i} (-a_{ik})$ (default $\theta = 0.25$).
    2. **Two-Pass C/F Splitting:** Greedy maximal independent set (PMIS/Ruge–Stüben pass 1 + pass 2 guaranteeing every F-F strong connection has a common C neighbor).
    3. **Direct / Classical Interpolation ($P$):** Computes interpolation weights from strong C-neighbors distributing weak/F-F entries proportionally; restriction $R = P^T$ (Galerkin); coarse operator $A_c = R A P$ via two fast Gustavson `SpGEMM` calls!
  - **Smoothed Aggregation AMG (`AmgSmoothedAggregation`, Vaněk–Mandel–Brezina 1996):**
    1. Symmetric strength of connection $|a_{ij}| \ge \theta \sqrt{|a_{ii}||a_{jj}|}$.
    2. Greedy unsmoothed aggregation partitioning vertices into disjoint aggregates (preserving near-nullspace constant/rigid-body modes $B$ via QR per aggregate → tentative prolongator $P_0$).
    3. Jacobi prolongation smoothing $P = (I - \omega D^{-1} A) P_0$ with $\omega = \frac{4}{3 \rho(D^{-1} A)}$ (spectral radius estimated via 10 power/Lanczos steps) and Galerkin coarse grid $A_c = P^H A P$.
  - **Cycling:** Supports `VCycle`, `WCycle`, `FCycle`, configurable pre/post smoothers (`GaussSeidel`, `SymmetricGaussSeidel`, `DampedJacobi`, `Chebyshev`), and exact direct coarse-grid solve via `SparseDirect` once $n_{\text{coarse}} \le 64$! Exposes `setup` returning an inspectable hierarchy (`levels`, `gridComplexity`, `operatorComplexity`) and `asLinearOp` plugging seamlessly into `SparseKrylov.cg` / `gmres` / `SparseEigen.lobpcg`!
- **Krylov Linear & Least-Squares Solvers (`SparseKrylov`):**
  - **Symmetric / Hermitian:** `cg` (PCG with periodic true-residual check every 50 steps), `minres` (Paige–Saunders Lanczos + Givens QR on tridiagonal, handles symmetric/Hermitian indefinite systems), `symmlq`.
  - **General Non-Symmetric:** `gmres` (restarted Arnoldi with 2-pass MGS/DGKS reorthogonalization + Givens Hessenberg QR, supporting both left & right preconditioning), `fgmres` (Saad Flexible GMRES allowing variable/nonlinear right preconditioners like inner Krylov or AMG cycles!), `lgmres` (augmenting Krylov subspace with error approximations), `bicgstab` & `bicgstabL` (Sleijpen–Fokkema $\ell \in \{2, 4\}$ for matrices with complex/oscillatory spectra where BiCGSTAB(1) stagnates), `tfqmr` (Freund transpose-free QMR), `qmr` (two-sided Lanczos with look-ahead guard), `idrS` (Sonneveld–van Gijzen Induced Dimension Reduction $\text{IDR}(s)$), and `cgs`.
  - **Least Squares / Rectangular:** `lsqr` (Paige–Saunders Golub–Kahan bidiagonalization with Tikhonov damping $\lambda \ge 0$, `atol`/`btol`/`conlim` stopping criteria, optional column standard-error estimates) and `lsmr` (Fong–Saunders, monotonically decreasing $\|A^H r\|_2$).
  - Unified stopping criterion: $\|r_k\|_2 \le \max(\text{rtol} \cdot \|b\|_2, \text{atol})$, returning `{solution, residualNorm, relativeResidual, iterations, converged, reason, history}`.

### 7. Sparse Eigensolvers, Sparse SVD & Sparse Matrix Functions (`SparseEigen`, `SparseFunc`)

- **Symmetric / Hermitian Eigensolver (`eigsh`):**
  - **Thick-Restart Lanczos (Wu–Simon 2000):** Full 2-pass DGKS reorthogonalization against Ritz vectors, arrowhead dense projection solved via `Lapack.eigh`, invariant-subspace deflation + deterministic SplitMix64 random restart, true residual verification $\|A v_i - \lambda_i B v_i\|_2 \le \text{tol} \cdot \max(1, |\lambda_i|)$.
  - **Preconditioned LOBPCG (Knyazev 2001):** Block gradient iteration over `[X, W, P]` with $B$-orthogonal Rayleigh–Ritz projection via `Lapack.eighGen` + soft-locking of converged eigenpairs — ideal when a strong preconditioner $M^{-1}$ (AMG, IC, ILU) is available and factoring $A - \sigma B$ directly is too expensive!
  - **Generalized & Spectral Transformation Modes ($Ax = \lambda Bx$):**
    - `Standard` ($B = I$)
    - `GeneralizedRegular` ($B$ HPD, factored via `SparseChol` $B = LL^H$, solving $L^{-1} A L^{-H} y = \lambda y$)
    - `ShiftInvert sigma` (factoring $A - \sigma B$ via `SparseLdlt` / `SparseLu`, solving $(A - \sigma B)^{-1} B x = \mu x$ with $\lambda = \sigma + 1/\mu$ — converges rapidly to interior eigenvalues near $\sigma$!)
    - `Buckling sigma` ($K x = \lambda K_G x$ with $K$ SPD, operating on $(K - \sigma K_G)^{-1} K$)
    - `Cayley sigma` (Cayley transform $(A - \sigma B)^{-1}(A + \sigma B)$)
- **General Non-Symmetric Eigensolver (`eigs` — Stewart 2001 Krylov–Schur):**
  - Builds a Krylov decomposition $A V_m = V_m H_m + f_m e_m^H$ (with 2-pass DGKS reorthogonalization), computes the dense Schur form $H_m = Q T Q^H$ via `Lapack.schurReal` (for real matrices, keeping $2 \times 2$ conjugate blocks intact!) or `Lapack.schurComplex`, **reorders wanted eigenvalues (`LM`/`SM`/`LR`/`SR`/`LI`/`SI`) to the top-left of $T$** using orthogonal/unitary Sylvester block swaps (`trexc`-style Givens/Householder swaps!), truncates cleanly to dimension $p$ while preserving the exact Krylov–Schur relation $A V_p = V_p T_{11} + f_m b_p^H$ (mathematically equivalent to ARPACK's IRAM with superior numerical deflation and zero polynomial-shift breakdown!), and supports both standard and shift-invert generalized eigenproblems $Ax = \lambda Bx$.
- **Sparse SVD (`svds`):**
  - **Thick-Restart Golub–Kahan–Lanczos Bidiagonalization (Baglama–Reichel 2005 / PROPACK-style):** Operates directly on $A$ and $A^H$ without forming $A^H A$ (preserving precision down to $\sigma_{\min} \sim \varepsilon \|A\|$, instead of $\sqrt{\varepsilon}\|A\|$!), with full two-sided DGKS reorthogonalization and dense bidiagonal SVD via `Lapack.svd`, computing both **`Largest`** and **`Smallest`** singular triplets!
  - **Randomized Sparse SVD (`svdsRandomized`):** Halko–Martinsson–Tropp (2011) $Y = (A A^H)^q A \Omega$ with QR stabilization at each subspace power iteration (zero accuracy loss on slow singular-value decay!), oversampling $p = 10$, and exact thin SVD of $Q^H A$.
- **Sparse Matrix Exponential Action (`SparseFunc.expmv` — Al-Mohy & Higham 2011):**
  - Computes $e^{tA} B$ (for vector $B \in \mathbb{K}^n$ or tall matrix $B \in \mathbb{K}^{n \times k}$, and optional equispaced time grid $t_0 + j h$ reusing the trace-shift & scaling plan!):
    1. Shift $A \leftarrow A - \mu I$ where $\mu = \operatorname{tr}(A)/n$ to reduce $\|A\|_1$.
    2. Estimate $\alpha_p = \max(\|A^p\|_1^{1/p}, \|A^{p+1}\|_1^{1/(p+1)})$ via `SparseMat.onenormest` (without forming $A^p$!) and select optimal scaling integer $s \ge 1$ and Taylor truncation degree $m \le 55$ minimizing $s \cdot m$ subject to backward error $\le 2^{-53}$ (`F64`) or $2^{-24}$ (`F32`).
    3. Evaluate $s$ steps of the scaled Taylor series $B \leftarrow e^{\mu t / s} \sum_{j=0}^{m} \frac{1}{j!} \left(\frac{t}{s} A\right)^j B$ with early convergence check when $\|T_j\|_\infty \le \text{tol} \|B\|_\infty$.
  - Also provides Krylov **`SparseFunc.action`** (restarted Arnoldi / Lanczos projection $f(A) v \approx \|v\|_2 V_m f(H_m) e_1$ using `Lapack.expm`/`sqrtm`/`eigh`/`schur` on the tiny $m \times m$ projected matrix $H_m$) for $\varphi_k(tA)v$, $\sqrt{A}v$, $\cos(t\sqrt{A})v$, and user-supplied scalar functions!

### 8. Exact & Algebraic Sparse Linear Algebra (`SparseExact`)

Parameterized cleanly over any `TensorDtype.field` witness (built-in `TensorDtype.rational`, built-in prime-field constructor `SparseExact.primeField p`, `SparseExact.gf2`, or any user/algebraic field — zero dependency on `lib/math/algebra`):

- **Markowitz-Pivoted Sparse LU & RREF (`markowitzLu`, `solve`, `solveAll`, `rank`, `nullspace`, `det`):**
  - Dynamic sparse Gaussian elimination choosing pivot $(i, j)$ minimizing the **Markowitz product** $(r_i - 1)(c_j - 1)$ (breaking ties by minimum row count / smallest rational bit-length to curb coefficient swell!), maintaining exact row & column linked adjacency sets, yielding exact `L`, `U`, row/col permutations, exact determinant, exact rank, and exact nullspace basis vectors!
- **Structured Gaussian Elimination + Wiedemann & Block Wiedemann (`wiedemannSolve`, `wiedemannNullspace`, `blockWiedemannNullspace`):**
  - Preprocessing via **Structured Gaussian Elimination (SGE)** (eliminating weight-1/weight-2 rows & columns greedily while bounding row-weight growth) reduces large sparse systems (e.g., $\mathbb{F}_2$ / $\mathbb{F}_p$ relation matrices) before iterative projection!
  - **Scalar Wiedemann (1986):** Generates Krylov scalar sequence $s_k = u^T A^k v$ ($0 \le k < 2n$) via $2n$ sparse `SpMV` calls, runs **Berlekamp–Massey** ($O(n^2)$ or half-GCD) to recover the exact minimal polynomial $f(x)$ of the sequence, and evaluates $f(A) v$ in $O(n \cdot \text{nnz})$ to produce exact solutions $Ax = b$ or non-trivial kernel vectors $Aw = 0$!
  - **Block Wiedemann (Coppersmith 1994):** Projects $m \times n$ blocks $S_k = X^T A^k Y$ over $\mathbb{F}_p$ or bit-packed `Word64` $\mathbb{F}_2$ (64 simultaneous vectors in one bit-XOR pass!), computes the matrix minimal polynomial via **matrix Berlekamp–Massey / Beckermann–Labahn** approximant basis, and recovers up to $n_{\text{blk}}$ independent kernel vectors simultaneously!
- **Dixon $p$-adic Lifting (`dixonSolve`, Dixon 1982):**
  - Solves exact non-singular sparse rational/integer systems $Ax = b$ over $\mathbb{Q}$ in near-linear time without intermediate rational-number explosion:
    1. Clear denominators to integer sparse $A \in \mathbb{Z}^{n \times n}, b \in \mathbb{Z}^n$.
    2. Pick a word-sized prime $p$ (near $2^{30}$, avoiding $\det A \equiv 0 \pmod p$) and compute **one** modular Markowitz sparse LU factorization $A \equiv P^T L U Q^T \pmod p$.
    3. Compute $p$-adic digits $x = \sum_{k=0}^{L-1} d_k p^k$ via $d_k = A^{-1} r_k \bmod p$ and exact `IntInf` sparse residual update $r_{k+1} = (r_k - A d_k) / p$ up to the Hadamard bound $L$.
    4. Recover exact rational entries $x_i = u_i / v_i \in \mathbb{Q}$ via **Wang / extended-Euclidean rational reconstruction** and **certify** $A x = b$ exactly (restarting with a fresh prime if $p \mid \det A$ or verification fails)!

### 9. File Formats (`SparseMtx`, `SparseHb`, `SparseTns`, `SparseNpz`, `SparseCompressIo`)

- **NIST Matrix Market (`SparseMtx`, `.mtx`):** Full streaming `ByteSource` / `ByteSink` parser & emitter supporting `%%MatrixMarket matrix` with `coordinate` and `array` formats, `real`, `complex`, `integer`, and `pattern` value fields, and `general`, `symmetric`, `skew-symmetric`, and `hermitian` symmetry qualifiers (converting 1-based Matrix Market indices to 0-based Rune indices, expanding symmetric/Hermitian/skew-symmetric lower triangles accurately on request or returning the stored triangle + symmetry tag, enforcing `SparseLimits` pre-allocation on header line!).
- **Harwell–Boeing / Rutherford–Boeing (`SparseHb`, `.hb`/`.rb`):** Full 4-line/5-line header + Fortran `I`/`E`/`D`/`F` format-descriptor parser & emitter supporting `R`/`C`/`I`/`P` (real/complex/integer/pattern), `U`/`S`/`H`/`Z`/`R` (unsymmetric/symmetric/Hermitian/skew/rectangular), and `A` (assembled CSC) matrices + optional right-hand sides!
- **FROSTT Sparse Tensor Format (`SparseTns`, `.tns`):** Streaming 1-based coordinate-list parser & writer for arbitrary-rank N-D sparse tensors (`i_1 i_2 ... i_r val` per line), validating mode bounds and `SparseLimits` pre-allocation.
- **SciPy `.npz` Sparse Archives (`lib/sparse/io`, `SparseNpz`):** Exact byte-level compatibility with `scipy.sparse.save_npz` / `scipy.sparse.load_npz`: stores/reads `format.npy` (`"csr"`, `"csc"`, `"coo"`, `"bsr"`, `"dia"`), `shape.npy`, `data.npy`, and format-specific index arrays (`indices.npy`/`indptr.npy`, `row.npy`/`col.npy`, `offsets.npy`) inside a ZIP container via `lib/tensor/io`'s `TensorNpz`!
- **Compressed Streaming Codecs (`lib/sparse/io`, `SparseCompressIo`):** Streaming Gzip & Zstd wrappers for `.mtx.gz`/`.mtx.zst`, `.hb.gz`/`.hb.zst`, and `.tns.gz`/`.tns.zst` with bomb-bounded decompressed-byte caps via `lib/compress`.

---

## Detailed Library & Module Architecture

### Core Library: `lib/sparse/library.build` (`23` Sealed `RuneOnly` Demand-Loaded Modules)

```sml
(* Pure Standard ML '97 sparse matrices (CSR/CSC/COO/BSR/BSC/DIA), N-D sparse
   tensors (COO/CSF), matrix-free LinearOp, SuiteSparse-grade orderings and
   direct solvers (Supernodal Cholesky, Indefinite LDL^T, Gilbert-Peierls & BTF
   LU, Householder QR), Krylov & AMG solvers, ARPACK/LOBPCG/PROPACK spectral
   solvers, Al-Mohy-Higham expmv, exact Markowitz/Wiedemann/Dixon solvers,
   Matrix Market / Harwell-Boeing / FROSTT codecs, and REPL pretty-printing
   (docs/plans/lib/sparse.md). *)
requires binary collections unicode rational random pretty io tensor end
exports (signature SPARSE_ERROR, structure SparseError,
         signature SPARSE_BACKEND, structure SparseBackend,
         signature SPARSE_MAT, structure SparseMat,
         signature SPARSE_BUILD, structure SparseBuild,
         signature DYN_SPARSE, structure DynSparse,
         signature LINEAR_OP, structure LinearOp,
         signature SPARSE_TENSOR, structure SparseTensor,
         signature SPARSE_ORDER, structure SparseOrder,
         signature SPARSE_CHOL, structure SparseChol,
         signature SPARSE_LDLT, structure SparseLdlt,
         signature SPARSE_LU, structure SparseLu,
         signature SPARSE_QR, structure SparseQr,
         signature SPARSE_DIRECT, structure SparseDirect,
         signature SPARSE_PRECOND, structure SparsePrecond,
         signature SPARSE_KRYLOV, structure SparseKrylov,
         signature SPARSE_EIGEN, structure SparseEigen,
         signature SPARSE_FUNC, structure SparseFunc,
         signature SPARSE_EXACT, structure SparseExact,
         signature SPARSE_MTX, structure SparseMtx,
         signature SPARSE_HB, structure SparseHb,
         signature SPARSE_TNS, structure SparseTns,
         signature SPARSE_PRETTY, structure SparsePretty,
         signature SPARSE_REPL, structure SparseRepl)
annotate "demand" in
  sparse_error_sig.sml
  sparse_error.sml
  sparse_backend_sig.sml
  sparse_backend.sml
  sparse_storage.sml
  sparse_mat_sig.sml
  sparse_mat.sml
  sparse_build_sig.sml
  sparse_build.sml
  dyn_sparse_sig.sml
  dyn_sparse.sml
  linear_op_sig.sml
  linear_op.sml
  sparse_tensor_sig.sml
  sparse_tensor.sml
  sparse_order_sig.sml
  sparse_order.sml
  sparse_chol_sig.sml
  sparse_chol.sml
  sparse_ldlt_sig.sml
  sparse_ldlt.sml
  sparse_lu_sig.sml
  sparse_lu.sml
  sparse_qr_sig.sml
  sparse_qr.sml
  sparse_direct_sig.sml
  sparse_direct.sml
  sparse_precond_sig.sml
  sparse_precond.sml
  sparse_krylov_sig.sml
  sparse_krylov.sml
  sparse_eigen_sig.sml
  sparse_eigen.sml
  sparse_func_sig.sml
  sparse_func.sml
  sparse_exact_sig.sml
  sparse_exact.sml
  sparse_mtx_sig.sml
  sparse_mtx.sml
  sparse_hb_sig.sml
  sparse_hb.sml
  sparse_tns_sig.sml
  sparse_tns.sml
  sparse_pretty_sig.sml
  sparse_pretty.sml
  sparse_repl_sig.sml
  sparse_repl.sml
end
```

#### Key Public Signatures (Excerpts)

##### 1. `SPARSE_ERROR` (`lib/sparse/sparse_error_sig.sml`)

```sml
(* Structured diagnostics and pre-allocation resource limits for `lib/sparse`.

   Area: Mathematics, time, and finance *)
signature SPARSE_ERROR =
sig
  datatype error_code =
      DimensionMismatch
    | IndexOutOfBounds
    | InvalidFormat
    | InvalidDtype
    | InvalidOption
    | NonFiniteInput
    | SingularMatrix
    | NotPositiveDefinite
    | NotSymmetric
    | NotHermitian
    | NotSquare
    | Breakdown
    | ConvergenceFailure
    | PatternMismatch
    | LimitExceeded
    | FillLimitExceeded
    | UnsupportedOperation

  exception SparseError of {code : error_code, message : string}

  type limits = {
    maxDim : int,                (* Max rows or cols per axis, default `100_000_000`. *)
    maxNnz : int,                (* Max explicit stored entries, default `50_000_000`. *)
    maxFactorNnz : int,          (* Max nonzeros in direct L/U/Q/R factor, default `50_000_000`. *)
    maxDenseBytes : IntInf.int,  (* Max bytes when materializing dense tensors, default 256 MiB. *)
    maxFormatBytes : IntInf.int, (* Max input bytes for .mtx/.hb/.tns/.npz decode, default 256 MiB. *)
    maxTensorRank : int,         (* Max N-D SparseTensor rank, default `16`. *)
    maxBlockSize : int           (* Max BSR/BSC block dimension, default `256`. *)
  }

  val defaultLimits : limits
  val strictLimits : limits      (* Tight bounds suitable for untrusted inputs / 16 MiB heap. *)
  val codeName : error_code -> string
  val format : {code : error_code, message : string} -> string
  val fail : error_code -> string -> 'a
end
```

##### 2. `SPARSE_MAT` (`lib/sparse/sparse_mat_sig.sml`)

```sml
(* Witness-typed immutable multi-format sparse matrices (CSR, CSC, COO, BSR,
   BSC, DIA), canonical conversions, SpMV/SpMM/SpGEMM/SpADD, Kronecker and
   block constructors, slicing, norms, and Hager-Higham 1-norm estimation.

   Equivalents: SciPy `scipy.sparse` (`csr_array`, `csc_array`, `coo_array`,
   `bsr_array`, `dia_array`), Julia `SparseArrays.SparseMatrixCSC`,
   R `Matrix` (`dgCMatrix`, `dgRMatrix`, `dgTMatrix`), SuiteSparse `CXSparse`,
   Eigen `Eigen::SparseMatrix`, Rust `sprs`/`faer`.

   Area: Mathematics, time, and finance *)
signature SPARSE_MAT =
sig
  datatype format = Csr | Csc | Coo | Bsr of int * int | Bsc of int * int | Dia

  type 'a t
  type f64 = real t
  type f32 = Real32.real t
  type c128 = TensorDtype.complex128 t
  type c64 = TensorDtype.complex64 t
  type i64 = Int64.int t
  type bool_t = bool t
  type z_t = IntInf.int t
  type q_t = Rational.t t

  (* ---- Construction & Conversion ---- *)
  val empty : 'a TensorDtype.dtype -> int * int -> 'a t
  val eye : 'a TensorDtype.dtype -> int -> 'a t
  val diags : 'a TensorDtype.dtype -> {shape : int * int, offsets : int vector, diags : 'a Tensor.t list} -> 'a t
  val fromTriplets : 'a TensorDtype.dtype -> {rows : int, cols : int, entries : (int * int * 'a) list} -> 'a t
  val fromCoo : 'a TensorDtype.dtype -> {rows : int, cols : int, rowIdx : int vector, colIdx : int vector, values : 'a vector} -> 'a t
  val fromCsr : 'a TensorDtype.dtype -> {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : 'a vector} -> 'a t
  val fromCsrReal : {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : RealVector.vector} -> f64
  val fromCsc : 'a TensorDtype.dtype -> {rows : int, cols : int, colPtr : int vector, rowIdx : int vector, values : 'a vector} -> 'a t
  val fromCscReal : {rows : int, cols : int, colPtr : int vector, rowIdx : int vector, values : RealVector.vector} -> f64
  val fromBsr : 'a TensorDtype.dtype -> {rows : int, cols : int, blockShape : int * int, blockPtr : int vector, blockIdx : int vector, blocks : 'a Tensor.t} -> 'a t
  val fromTensor : {tol : real} -> 'a Tensor.t -> 'a t
  val toTensor : 'a t -> 'a Tensor.t

  val toCsr : 'a t -> 'a t
  val toCsc : 'a t -> 'a t
  val toCoo : 'a t -> 'a t
  val toBsr : int * int -> 'a t -> 'a t
  val toBsc : int * int -> 'a t -> 'a t
  val toDia : 'a t -> 'a t
  val convert : format -> 'a t -> 'a t
  val cast : 'b TensorDtype.dtype -> 'a t -> 'b t

  (* ---- Queries, Structural Inspection & Explicit Zeros ---- *)
  val dtype : 'a t -> 'a TensorDtype.dtype
  val format : 'a t -> format
  val rows : 'a t -> int
  val cols : 'a t -> int
  val shape : 'a t -> int * int
  val nnz : 'a t -> int
  val density : 'a t -> real
  val isCanonical : 'a t -> bool
  val isStructurallySymmetric : 'a t -> bool
  val isSymmetric : {tol : real} -> 'a t -> bool
  val isHermitian : {tol : real} -> 'a t -> bool

  val rowPtr : 'a t -> int vector
  val colIdx : 'a t -> int vector
  val colPtr : 'a t -> int vector
  val rowIdx : 'a t -> int vector
  val valuesReal : f64 -> RealVector.vector
  val values : 'a t -> 'a vector
  val sub : 'a t * int * int -> 'a
  val rowEntries : 'a t * int -> (int * 'a) list
  val colEntries : 'a t * int -> (int * 'a) list
  val diag : int -> 'a t -> 'a Tensor.t

  val canonicalize : 'a t -> 'a t
  val sumDuplicates : 'a t -> 'a t
  val eliminateZeros : 'a t -> 'a t
  val prune : {tol : real} -> 'a t -> 'a t

  (* ---- Structural & Indexing Operations ---- *)
  val transpose : 'a t -> 'a t
  val conj : 'a t -> 'a t
  val adjoint : 'a t -> 'a t
  val tril : int -> 'a t -> 'a t
  val triu : int -> 'a t -> 'a t
  val sliceRows : 'a t * int vector -> 'a t
  val sliceCols : 'a t * int vector -> 'a t
  val permute : {rowPerm : int vector option, colPerm : int vector option} -> 'a t -> 'a t
  val scaleRows : 'a t * 'a Tensor.t -> 'a t
  val scaleCols : 'a t * 'a Tensor.t -> 'a t
  val colNormsSq : f64 -> Tensor.f64
  val rowNormsSq : f64 -> Tensor.f64
  val hstack : 'a t list -> 'a t
  val vstack : 'a t list -> 'a t
  val blockDiag : 'a t list -> 'a t
  val bmat : 'a t option list list -> 'a t
  val kron : 'a t * 'a t -> 'a t
  val kronsum : 'a t * 'a t -> 'a t

  (* ---- Sparse Arithmetic, SpMV, SpMM, SpGEMM & Norms ---- *)
  val scale : 'a * 'a t -> 'a t
  val neg : 'a t -> 'a t
  val add : 'a t * 'a t -> 'a t
  val subMat : 'a t * 'a t -> 'a t
  val axpby : {alpha : 'a, a : 'a t, beta : 'a, b : 'a t} -> 'a t
  val hadamard : 'a t * 'a t -> 'a t
  val matMul : 'a t * 'a t -> 'a t                          (* Gustavson SpGEMM *)
  val matVec : 'a t * 'a Tensor.t -> 'a Tensor.t
  val matVecT : 'a t * 'a Tensor.t -> 'a Tensor.t
  val matVecH : 'a t * 'a Tensor.t -> 'a Tensor.t
  val matVecReal : f64 * RealVector.vector -> RealVector.vector
  val matVecTReal : f64 * RealVector.vector -> RealVector.vector
  val matMulDense : 'a t * 'a Tensor.t -> 'a Tensor.t       (* Blocked SpMM *)
  val matMulDenseT : 'a t * 'a Tensor.t -> 'a Tensor.t
  val matMulDenseH : 'a t * 'a Tensor.t -> 'a Tensor.t

  val normFro : 'a t -> real
  val norm1 : 'a t -> real
  val normInf : 'a t -> real
  val normMax : 'a t -> real
  val trace : 'a t -> 'a
end
```

##### 3. `SPARSE_TENSOR`, `LINEAR_OP`, `SPARSE_ORDER` & Solver Signatures (Structured Summary)

- **`SPARSE_BUILD` (`lib/sparse/sparse_build_sig.sml`):**
  - `datatype duplicate_policy = Sum | KeepLast | Reject`
  - `structure CooBuilder`: `create`, `reserve`, `push`, `pushMany`, `nnz`, `toCsr`, `toCsc`, `toCoo`, `toBsr`
  - `structure Dok`: `create`, `get`, `set`, `addTo`, `delete`, `contains`, `nnz`, `toCsr`, `toCsc`, `toCoo`
  - `structure Lil`: `create`, `get`, `set`, `rowEntries`, `setRow`, `nnz`, `toCsr`, `toCsc`
- **`LINEAR_OP` (`lib/sparse/linear_op_sig.sml`):**
  - `type 'a t`
  - `shape`, `dtype`, `matvec`, `rmatvec`, `matmat`, `rmatmat`
  - `fromFn`, `fromSparse`, `fromDense`, `fromDiag`, `identity`, `zero`
  - `add`, `sub`, `scale`, `neg`, `compose`, `transpose`, `adjoint`, `pow`, `shift`, `normalEq`, `onenormest`
- **`SPARSE_TENSOR` (`lib/sparse/sparse_tensor_sig.sml`):**
  - `datatype format = Coo | Csf of int list`
  - `type 'a t`
  - `empty`, `fromCoords`, `fromTensor`, `toTensor`, `toCoo`, `toCsf`, `rank`, `shape`, `nnz`, `dtype`, `format`, `canonicalize`, `eliminateZeros`
  - `slice`, `permute`, `unfold` (mode-$n$ matricization to `'a SparseMat.t`), `fold`, `add`, `scale`, `hadamard`, `ttv`, `ttm`, `mttkrp`, `contract`, `normFro`
- **`SPARSE_ORDER` (`lib/sparse/sparse_order_sig.sml`):**
  - `datatype ordering = Natural | Rcm | Amd | Colamd | NestedDissection | UserPerm of int vector`
  - `amdOrder`, `colamdOrder`, `rcmOrder`, `ndOrder`, `computeOrder`
  - `dmperm` → `{rowPerm, colPerm, rowBlocks, colBlocks, coarseRow, coarseCol, structuralRank}`
  - `equilibrateRuiz`, `equilibrateMc64` → `{rowScale, colScale, colPerm, matched}`
  - `etree`, `ataEtree`, `postorder`, `colCounts`, `rowCounts`, `reach`, `bandwidth`, `profile`, `invertPerm`, `isValidPerm`
- **`SPARSE_CHOL`, `SPARSE_LDLT`, `SPARSE_LU`, `SPARSE_QR`, `SPARSE_DIRECT`:**
  - Every direct solver module exposes `type 'a symbolic`, `type 'a factor`, `type options`, `defaultOptions`, `analyze`, `factorize`, `refactor`, `solveVec`, `solveDense`, `solve` (one-shot), `nnzFactor`, `slogdet` (`logdet` for Cholesky), plus solver-specific APIs (`cholUpdate`/`cholDowndate` in `SparseChol`; `inertia` in `SparseLdlt`; `solveT`/`solveH`/`btfBlocks` in `SparseLu`; `applyQ`/`applyQH`/`rFactor`/`solveLeastSquares`/`solveMinNorm`/`rank` in `SparseQr`; unified auto-dispatch `SparseDirect`).
- **`SPARSE_PRECOND` (`lib/sparse/sparse_precond_sig.sml`):**
  - `datatype precond_spec = PrecondNone | PrecondJacobi | PrecondBlockJacobi of int | PrecondSor of real | PrecondSsor of real | PrecondIc0 | PrecondIct of {dropTol : real, fillFactor : real, diagShift : real} | PrecondIlu0 | PrecondIluk of {level : int} | PrecondIlut of {dropTol : real, fillFactor : real} | PrecondIlutp of {dropTol : real, fillFactor : real, pivTol : real} | PrecondChebyshev of {degree : int, eigMin : real option, eigMax : real option} | PrecondSpai of {maxFill : int, eps : real} | PrecondAmg of amg_options`
  - `type amg_options = {method : AmgClassical | AmgSmoothedAggregation, cycle : VCycle | WCycle | FCycle, theta : real, omega : real, smoother : SmoothJacobi | SmoothGaussSeidel | SmoothSsor of real | SmoothChebyshev of int, preSmooth : int, postSmooth : int, maxLevels : int, coarseSize : int}`
  - `type 'a amg_hierarchy` with `setupAmg`, `amgLevels`, `gridComplexity`, `operatorComplexity`, `amgAsLinearOp`, `amgSolve`, and unified `build : precond_spec -> 'a SparseMat.t -> 'a LinearOp.t`
- **`SPARSE_KRYLOV` (`lib/sparse/sparse_krylov_sig.sml`):**
  - `datatype stop_reason = Converged | MaxIterReached | Breakdown of string | Stagnated | NonFinite`
  - `type 'a solve_result = {solution : 'a Tensor.t, residualNorm : real, relativeResidual : real, iterations : int, converged : bool, reason : stop_reason, history : real vector}`
  - `cg`, `minres`, `symmlq`, `gmres`, `fgmres`, `lgmres`, `bicgstab`, `bicgstabL`, `tfqmr`, `qmr`, `idrS`, `cgs`, `lsqr`, `lsmr`
- **`SPARSE_EIGEN` & `SPARSE_FUNC`:**
  - `datatype which_sym = LargestMag | SmallestMag | LargestAlg | SmallestAlg | BothEnds`
  - `datatype which_gen = LM | SM | LR | SR | LI | SI`
  - `datatype gen_mode = ModeRegular | ModeShiftInvert of real | ModeBuckling of real | ModeCayley of real`
  - `eigsh` (Thick-Restart Lanczos), `lobpcg` (preconditioned block eigensolver), `eigs` (real & complex Krylov–Schur), `svds` (Thick-Restart Golub–Kahan–Lanczos largest/smallest), `svdsRandomized`, `powerIteration`, `inverseIteration`, `subspaceIteration`
  - `SparseFunc`: `expmv`, `expmvMulti` (matrix RHS), `expmvGrid` (equispaced time grid), `action` (Krylov $f(A)v$: `Exp`, `Phi of int`, `Sqrt`, `CosSqrt`, `SincSqrt`, `Custom`)
- **`SPARSE_EXACT` (`lib/sparse/sparse_exact_sig.sml`):**
  - `primeField : IntInf.int -> IntInf.int TensorDtype.dtype`, `gf2 : bool TensorDtype.dtype`
  - `markowitzLu`, `solve`, `solveAll`, `rank`, `nullspace`, `det`
  - `structuredGe`, `wiedemannSolve`, `wiedemannNullspace`, `blockWiedemannNullspace`, `blockWiedemannGf2Nullspace`
  - `dixonSolve : SparseMat.q_t * Tensor.q_t -> Tensor.q_t` (and `dixonSolveInt`)
- **`SPARSE_MTX`, `SPARSE_HB`, `SPARSE_TNS`, `SPARSE_PRETTY`, `SPARSE_REPL`:**
  - Streaming `inspectSource` / `readSource` / `readFile` / `writeSink` / `writeFile` enforcing `SparseError.limits` pre-allocation; ASCII `spyDoc` / `summaryDoc` / `factorDoc` / `convergenceDoc` (`Pretty.doc`); automatic `Compiler.addPrettyPrinter` hooks in `SparseRepl`.

---

### Companion Library 1: `lib/sparse/io/library.build` (`2` Sealed `RuneOnly` Modules)

```sml
(* SciPy-compatible .npz sparse matrix archives and streaming Gzip/Zstd
   compressed Matrix Market, Harwell-Boeing, and FROSTT codecs
   (docs/plans/lib/sparse.md). *)
requires binary collections unicode io compress zip tensor tensor/io sparse end
exports (signature SPARSE_NPZ, structure SparseNpz,
         signature SPARSE_COMPRESS_IO, structure SparseCompressIo)
annotate "demand" in
  sparse_npz_sig.sml
  sparse_npz.sml
  sparse_compress_io_sig.sml
  sparse_compress_io.sml
end
```

- **`SPARSE_NPZ`:** `inspectHeader`, `decode`, `encode`, `readFile`, `writeFile` matching `scipy.sparse.save_npz` / `load_npz` across CSR, CSC, COO, BSR, and DIA (plus `encodeTensor`/`decodeTensor` for N-D `SparseTensor`).
- **`SPARSE_COMPRESS_IO`:** `readMtxGzip`, `writeMtxGzip`, `readMtxZstd`, `writeMtxZstd`, `readHbGzip`, `readTnsGzip`, `readTnsZstd`, and extension-dispatching `readAuto` enforcing `SparseError.limits` on decompressed stream length.

---

### Companion Library 2: `lib/sparse/plot/library.build` (`2` Sealed `RuneOnly` Modules)

```sml
(* Publication-grade sparsity spy plots, fill-in comparisons, elimination trees,
   Krylov convergence curves, eigenvalue spectra, and AMG hierarchy diagnostics
   over lib/plot and lib/viz (docs/plans/lib/sparse.md). *)
requires collections color geom2d font image draw viz plot tensor sparse end
exports (signature SPARSE_PLOT_THEME, structure SparsePlotTheme,
         signature SPARSE_PLOT, structure SparsePlot)
annotate "demand" in
  sparse_plot_theme_sig.sml
  sparse_plot_theme.sml
  sparse_plot_sig.sml
  sparse_plot.sml
end
```

- **`SPARSE_PLOT`:** Produces `Plot.figure` (`= VizFigure.t`) values directly renderable to `Draw.scene`, SVG (`SvgDraw`), PNG (`Png`), and PDF (`PdfDraw`):
  - `spyPlot` (direct marker rendering for small matrices; density-binned perceptual `ColorPalette` heatmap for $n > 2000$!)
  - `orderingComparePlot` (side-by-side matrix & Cholesky/LU fill-in spy before/after AMD, COLAMD, RCM, or Nested Dissection, annotated with `nnz` & fill ratio)
  - `eliminationTreePlot` (etree height & supernode width profile)
  - `krylovConvergencePlot` (semilogy relative-residual curves comparing multiple solvers/preconditioners)
  - `spectrumPlot` (complex-plane $\operatorname{Re}(\lambda)$ vs. $\operatorname{Im}(\lambda)$ scatter and singular-value scree plot)
  - `amgHierarchyPlot` (per-level unknowns, nonzeros, and operator/grid complexity chart)

---

### Consolidation Refactoring (`M17`: `lib/math/float`, `lib/graph`, `lib/graphviz`, `lib/ml`, `lib/ml/io`)

1. **`lib/math/float`:**
   - Remove `sparse_linalg_sig.sml` and `sparse_linalg.sml` from `lib/math/float/library.build`, remove `SparseLinAlg` from `lib/math/float/README.md`, and move/replace `tests/lib/math/float/sparse_linalg.sml` (coverage superseded by `tests/lib/sparse/*`) and the `SparseLinAlg` section of `tests/lib/math/float/m1_unification_test.sml`.
2. **`lib/graph`:**
   - Update `lib/graph/library.build` (`requires collections random math/float sparse simplex fd end`) and add **`GraphSparse`** (`graph_sparse_sig.sml`, `graph_sparse.sml`) exporting `adjacencyMatrix`, `laplacian`, `normalizedLaplacian`, `randomWalkLaplacian`, `incidenceMatrix`, `transitionMatrix`, and `fromSparseAdjacency` over `GraphCsr.view` ↔ `SparseMat.f64`.
   - Migrate `lib/graph/graph_centrality.sml` (`hits`, `eigenvectorCentrality`) and `lib/graph/graph_community.sml` (`spectralBipartition`, `spectralKWay`) to `SparseMat` / `SparseEigen` (`powerIteration`, `eigsh`) and `GraphSparse`.
3. **`lib/graphviz`:**
   - Update `lib/graphviz/library.build` to include `sparse`.
   - Migrate `graph_circular.sml` (`SparseOrder.rcmOrder`), `graph_force.sml` (`SparseMat`, `SparseKrylov.cg`, `SparseChol.solve`, `SparseEigen.eigsh`), `graph_ortho.sml`, `graph_overlap.sml`, `graph_relational.sml`, and `graphviz_3d.sml` from `SparseLinAlg` to `lib/sparse`.
4. **`lib/ml` & `lib/ml/io`:**
   - Update `lib/ml/library.build` and `lib/ml/io/library.build` to include `sparse`.
   - Update `MlMatrix.design`'s `Sparse` variant from `SparseLinAlg.csr_mat` to `SparseMat.f64`, and migrate `ml_matrix`, `ml_linear`, `ml_svm`, `ml_cluster`, `ml_dim_reduce`, `ml_neighbors`, `ml_preproc`, `ml_libsvm`, `examples/ml/svm_libsvm_sparse.sml`, and all `tests/lib/ml/*` sparse tests directly onto `SparseMat` / `SparseKrylov` / `SparseEigen`.

---

## External-Library Counterparts & Parity Matrix (`docs/plans/math/math.md`)

| Rune `lib/sparse*` API | Python `SciPy` / Ecosystem | SuiteSparse / C / C++ / Fortran | R `Matrix` / Ecosystem | Julia (`SparseArrays`/`Krylov`/`Arpack`) | Rust (`sprs`/`faer`) |
|---|---|---|---|---|---|
| `SparseMat` (CSR/CSC/COO/BSR/BSC/DIA), `SparseBuild` | `scipy.sparse.{csr,csc,coo,bsr,dia,dok,lil}_array` | `CXSparse`, `Eigen::SparseMatrix`, `PETSc Mat` | `dgCMatrix`, `dgRMatrix`, `dgTMatrix`, `dsCMatrix` | `SparseMatrixCSC`, `ExtendableSparse.jl` | `sprs::CsMat`, `faer::sparse` |
| `LinearOp`, `onenormest` | `scipy.sparse.linalg.{LinearOperator,onenormest}` | `PETSc MatShell` | — | `LinearMaps.jl`, `LinearOperators.jl` | — |
| `SparseTensor` (COO/CSF, `ttm`, `mttkrp`) | `pydata/sparse`, `tensorly` | `SPLATT`, `TACO` | `rTensor` | `Finch.jl`, `SparseArrayKit.jl` | — |
| `SparseOrder` (AMD, COLAMD, RCM, ND, `dmperm`, MC64/Ruiz) | `scipy.sparse.csgraph.reverse_cuthill_mckee`, `maximum_bipartite_matching` | SuiteSparse `AMD`, `COLAMD`, `CSparse cs_dmperm`, `METIS`, `HSL MC64` | `Matrix::amd`, `colamd`, `dmperm` | `AMD.jl`, `Metis.jl`, `SuiteSparse` | `faer::sparse::linalg::amd` |
| `SparseChol` (Supernodal + `cholUpdate`/`cholDowndate`) | `sksparse.cholmod` | SuiteSparse **`CHOLMOD`** | `Matrix::Cholesky`, `updown` | `SuiteSparse.CHOLMOD.cholesky`, `lowrankupdate!` | `faer::sparse::linalg::cholesky` |
| `SparseLdlt` ($1\times 1$ & $2\times 2$ + inertia) | `scipy.linalg.ldl` (dense) / `MA57`/`MUMPS` | SuiteSparse `LDL`, `HSL MA57`, `QDLDL`, `SPRAL` | `Matrix::BunchKaufman` | `LDLFactorizations.jl`, `HSL.jl` | `faer::sparse::linalg::lblt` |
| `SparseLu` (Gilbert–Peierls & KLU BTF-LU) | `scipy.sparse.linalg.splu` (`SuperLU`) | SuiteSparse **`UMFPACK`**, **`KLU`**, `SuperLU`, `CSparse` | `Matrix::lu` (`CXSparse`) | `SuiteSparse.UMFPACK.lu`, `KLU.jl` | `faer::sparse::linalg::lu` |
| `SparseQr` (Householder QR & least-squares) | `sparseqr` | SuiteSparse **`SPQR`**, `CSparse cs_qr` | `Matrix::qr` (`CXSparse`/`SPQR`) | `SuiteSparse.SPQR.qr` | `faer::sparse::linalg::qr` |
| `SparsePrecond` (Jacobi/SSOR/IC/ILU($k$)/ILUTP/SPAI/AMG) | `scipy.sparse.linalg.spilu`, `pyamg` (`ruge_stuben_solver`, `smoothed_aggregation_solver`) | `Hypre BoomerAMG`, `Trilinos MueLu/Ifpack2`, `PETSc PC` | `Matrix` | `AlgebraicMultigrid.jl`, `IncompleteLU.jl`, `Preconditioners.jl` | — |
| `SparseKrylov` (CG/MINRES/GMRES/FGMRES/BiCGSTAB/IDR/LSQR/LSMR) | `scipy.sparse.linalg.{cg,minres,gmres,lgmres,bicgstab,qmr,tfqmr,cgs,lsqr,lsmr}` | `PETSc KSP`, `Trilinos Belos`, `Eigen::IterativeSolvers` | `Rlinsolve` | `Krylov.jl`, `IterativeSolvers.jl` | `kryst` |
| `SparseEigen` (`eigsh`/LOBPCG, `eigs`, `svds`) | `scipy.sparse.linalg.{eigsh,eigs,lobpcg,svds}` | **`ARPACK-NG`**, `PRIMME`, `PROPACK`, `SLEPc` | `RSpectra`, `irlba` | `KrylovKit.jl`, `Arpack.jl`, `ArnoldiMethod.jl` | — |
| `SparseFunc` (`expmv` & Krylov $f(A)v$) | `scipy.sparse.linalg.expm_multiply` | `SLEPc MFN`, `Expokit` | `expm::expm` | `ExponentialUtilities.jl`, `KrylovKit.expintegrator` | — |
| `SparseExact` (Markowitz LU, Wiedemann, Dixon) | `sympy.SparseMatrix` | `LinBox`, `IML`, `FLINT`, `CADO-NFS` | — | `Nemo.jl`, `AbstractAlgebra.jl` | — |
| `SparseMtx`, `SparseHb`, `SparseTns`, `SparseNpz` | `scipy.io.{mmread,mmwrite,hb_read,hb_write}`, `scipy.sparse.{load_npz,save_npz}` | NIST Matrix Market, Harwell–Boeing, FROSTT | `Matrix::{readMM,writeMM}` | `MatrixMarket.jl`, `HarwellRutherfordBoeing.jl` | `sprs::io` |

---

## Security, Resource Hardening & 16 MiB Fixed-Heap Bomb Proof (`lib/sparse/@bomb-bound`)

`tests/runner/sparse-bomb-bound.sml` (wired as `lib-sparse-bomb-bound` / `lib/sparse/@bomb-bound` in `tests/runner/tools.sml`, executing under `runevm --heap 16M`) proves:

1. **Adversarial File-Format & Dimension Bombs Rejected in $O(1)$ Memory (`LimitExceeded` / `InvalidFormat`):**
   - Matrix Market `.mtx` claiming `1000000000 1000000000 999999999` or symmetric header with out-of-bounds/negative indices or non-finite values rejected pre-allocation on header inspection.
   - Harwell–Boeing `.hb` claiming negative/non-monotonic column pointers, invalid Fortran format widths (`(I999999)`), or mismatched `nnz` rejected pre-allocation.
   - FROSTT `.tns` claiming rank $> \text{maxTensorRank}$ or coordinate $> \text{maxDim}$ rejected while streaming.
   - SciPy `.npz` ZIP bomb (tiny deflate stream expanding to >100 MiB) or crafted `.npy` with corrupted `indptr` (`indptr[n] <> length(indices)`) rejected pre-allocation.
   - Compressed `.mtx.gz` / `.mtx.zst` decompression bombs bounded strictly by `limits.maxFormatBytes`.
2. **Direct Factorization Fill-In & Non-Finite Input Guards:**
   - Dense arrow/clique matrices whose direct Cholesky/LU fill-in exceeds `limits.maxFactorNnz` terminate cleanly with `FillLimitExceeded` before exhausting heap memory!
   - Passing `NaN` or `±Inf` into `SparseChol`, `SparseLdlt`, `SparseLu`, `SparseQr`, `SparseKrylov`, `SparseEigen`, or `SparseFunc` fails immediately with `NonFiniteInput` (never infinite Krylov/Lanczos/Schur/AMG loops).
3. **Bounded Streaming Header Inspection & Large Sparse Ingestion under 16 MiB Heap:**
   - `SparseMtx.inspectSource`, `SparseHb.inspectSource`, `SparseTns.inspectSource`, and `SparseNpz.inspectHeader` inspect multi-megabyte streams inside `runevm --heap 16M` without allocating entry arrays.

---

## Verification Strategy & 3-Oracle Conformance (`bin/rune-external sparseconf`)

### 1. Unit, QuickCheck Algebraic Law & Mathematical Residual Suites

- **Format & Algebra Laws (`tests/lib/sparse/`):**
  - Round-trip equivalence across all 6 formats (`CSR` = `CSC` = `COO` = `BSR` = `BSC` = `DIA` = `toTensor`) and mutable builders (`CooBuilder`, `Dok`, `Lil`), verifying explicit zero preservation vs. `eliminateZeros`/`prune`.
  - QuickCheck ring laws for Gustavson `SpGEMM` ($(AB)C = A(BC)$, $(AB)^H = B^H A^H$, parity with dense `Blas.matmul`), `SpADD`, `kron`/`kronsum`, blocked `SpMM` vs. `SpMV`, and `SparseTensor` CSF vs. COO vs. dense `Einsum` (`ttm`, `mttkrp`, `contract`).
- **Direct Solver Backward-Error Certificates (Real `F64`/`F32` & Complex `C128`/`C64`):**
  - Cholesky: $\|PAP^H - LL^H\|_F / (\|A\|_F \varepsilon) = O(1)$, $\|Ax - b\|_2 / ((\|A\|_F\|x\|_2 + \|b\|_2)\varepsilon) = O(1)$, rank-1 `cholUpdate`/`cholDowndate` matches fresh Cholesky of $A \pm ww^H$!
  - Indefinite $LDL^T$/$LDL^H$: $\|PAP^H - LDL^H\|_F / (\|A\|_F \varepsilon) = O(1)$ and exact inertia agreement with dense `Lapack.eigh` eigenvalue signs!
  - Unsymmetric LU & KLU BTF-LU: $\|PAQ - LU\|_F / (\|A\|_F \varepsilon) = O(1)$ and exact residual equivalence between `btf = true` and `btf = false`!
  - Sparse QR: $\|AP - QR\|_F / (\|A\|_F \varepsilon) = O(1)$, $\|Q^H Q - I\|_F / \varepsilon = O(1)$, normal-equation orthogonality $\|A^H (b - Ax)\|_2 / (\|A\|_F \|b\|_2 \varepsilon) = O(1)$, and minimum-norm optimality $x \in \operatorname{Range}(A^H)$!
- **Iterative, AMG, Spectral, Matrix-Function & Exact Certificates:**
  - Every Krylov solver verified to $\|Ax - b\|_2 \le \max(\text{rtol}\|b\|_2, \text{atol})$ on SPD, symmetric indefinite, non-symmetric convection-diffusion, complex Helmholtz, and rectangular least-squares systems; AMG verified for **mesh-independent iteration count** across 2D Poisson grids from $16^2$ to $128^2$!
  - Spectral residuals: $\|A v_i - \lambda_i B v_i\|_2 \le \text{tol} \cdot \max(1, |\lambda_i|)$, $B$-orthonormality $\|V^H B V - I\|_F$, and SVD residuals $\|A v_i - \sigma_i u_i\|_2$, $\|A^H u_i - \sigma_i v_i\|_2$ for both largest and smallest singular triplets!
  - `SparseFunc.expmv`: exact agreement with dense `Lapack.expm (t * A) @ v`, semigroup law $e^{t_1 A}(e^{t_2 A} v) = e^{(t_1 + t_2) A} v$, and unitarity $\|e^{i t H} v\|_2 = \|v\|_2$ for Hermitian $H$!
  - `SparseExact`: zero-rounding exact verification of $Ax = b$, $A v_i = 0$ (linearly independent nullspace basis), $\operatorname{rank}(A) + \dim \ker(A) = n$, exact $\det(A)$, and parity between Markowitz LU, Wiedemann, Block Wiedemann ($\mathbb{F}_p$ & $\mathbb{F}_2$), and Dixon $p$-adic lifting!

### 2. Live 3-Oracle Differential Conformance (`bin/rune-external sparseconf`)

Wired into `tests/runner/sparseconf.sml`, `tests/runner/external-main.sml`, and `Makefile`:

- **`--no-oracle` (Offline CI Tier):** Deterministic golden KATs across all 23 `lib/sparse` modules + `lib/sparse/io` + `lib/sparse/plot`, all backward-error & exact-algebra certificates, Matrix Market / Harwell–Boeing / FROSTT / `.npz` round-trips, and migrated `GraphSparse` checks.
- **`--require-oracles` (Live 3-Engine Tier, all 3 verified present on local workstation):**
  1. **Oracle 1 — Python `SciPy 1.11.4` (`scipy.sparse`, `scipy.sparse.linalg`, `scipy.io`) + `NumPy 1.26.4`:**
     - Differential cross-check of CSR/CSC/COO/BSR/DIA arithmetic (`SpGEMM`, `SpMM`, `kron`, `kronsum`, `onenormest`), `splu` (SuperLU), all Krylov solvers (`cg`, `minres`, `gmres`, `lgmres`, `bicgstab`, `qmr`, `tfqmr`, `cgs`, `lsqr`, `lsmr`), `spilu`, ARPACK `eigsh`/`eigs`/`svds` (including generalized & shift-invert!) and `lobpcg`, `expm_multiply`, plus **byte-level bidirectional round-trip** of Matrix Market `.mtx` (`mmread`/`mmwrite`), Harwell–Boeing `.hb` (`hb_read`/`hb_write`), and **SciPy `.npz`** (`save_npz`/`load_npz`)!
  2. **Oracle 2 — `R` with `Matrix 1.6.5` (Compiled SuiteSparse CHOLMOD / CXSparse / AMD / COLAMD / SPQR):**
     - Independent C/SuiteSparse cross-check of supernodal Cholesky (`Matrix::Cholesky`), rank-1 Cholesky update/downdate (`Matrix::updown`), indefinite Bunch–Kaufman, CXSparse LU (`Matrix::lu`), SPQR/CXSparse QR (`Matrix::qr`), fill-in quality of Rune's AMD/COLAMD vs. SuiteSparse `AMD`/`COLAMD`, and Matrix Market `readMM`/`writeMM`!
  3. **Oracle 3 — `SymPy 1.12` + `PARI/GP` (`gp`):**
     - Independent exact-arithmetic cross-check of `SparseExact` over $\mathbb{Q}$ and $\mathbb{F}_p$ — verifying exact rank, nullspace dimension, determinant, and rational solutions of sparse systems (including ill-conditioned Hilbert/tridiagonal/graph-Kirchhoff systems where floating-point solvers lose digits!).

---

## Standalone `RuneOnly` Examples (`examples/sparse/`, `M20`)

1. `examples/sparse/poisson_amg_vs_chol.build` — Assemble 2D/3D Poisson PDE stiffness matrices via `SparseMat.kronsum` & `SparseBuild.CooBuilder`, compare **Supernodal Cholesky (`SparseChol`)** (Natural vs. RCM vs. AMD vs. Nested Dissection fill-in!) against **PCG + Ruge–Stüben / Smoothed Aggregation AMG**, and render `SparsePlot.orderingComparePlot` + `krylovConvergencePlot` to SVG!
2. `examples/sparse/circuit_klu_btf_lu.build` — Modified Nodal Analysis (MNA) electrical circuit simulation showing **Dulmage–Mendelsohn BTF decomposition (`SparseOrder.dmperm`)**, MC64 equilibration, and **KLU-style BTF-LU (`SparseLu`)** with fast symbolic pattern reuse (`refactor`) across AC frequency sweeps (complex `C128`!).
3. `examples/sparse/stokes_saddle_ldlt_minres.build` — Indefinite incompressible Stokes saddle-point system $\begin{pmatrix} A & B^T \\ B & 0 \end{pmatrix}$ solved via both **Sparse Indefinite $2 \times 2$ Bunch–Kaufman $LDL^T$ (`SparseLdlt`)** (reporting exact inertia) and **preconditioned `MINRES` / `GMRES` + `ILUTP`**.
4. `examples/sparse/tomography_qr_lsqr.build` — Sparse CT/radon tomographic reconstruction comparing direct **Sparse Householder QR (`SparseQr.solveLeastSquares`)** against matrix-free damped **`LSQR` / `LSMR`** with Tikhonov regularization.
5. `examples/sparse/laplacian_shift_invert_eigen.build` — Construct graph Laplacians via `GraphSparse.normalizedLaplacian`, compute interior & Fiedler eigenpairs via **shift-invert `SparseEigen.eigsh`** and **AMG-preconditioned `lobpcg`**, plus non-symmetric Markov/advection spectra via **Krylov–Schur `eigs`**, rendering `SparsePlot.spectrumPlot`.
6. `examples/sparse/schrodinger_expmv.build` — Complex unitary time evolution $|\psi(t)\rangle = e^{-i t H} |\psi(0)\rangle$ on a 2D sparse Hamiltonian using **`SparseFunc.expmvGrid`** without ever forming dense $e^{-itH}$, verifying norm conservation and comparing against dense `Lapack.expm` on small grids.
7. `examples/sparse/tensor_csf_mttkrp_cp.build` — 3-way sparse tensor in **CSF (`SparseTensor`)** loaded/saved via **FROSTT `.tns` (`SparseTns`)**, running a CP-ALS alternating least-squares decomposition driven by **`SparseTensor.mttkrp`** and verifying reconstruction against dense `Einsum`.
8. `examples/sparse/exact_wiedemann_dixon.build` — Exact sparse linear algebra over $\mathbb{F}_2$, $\mathbb{F}_p$, and $\mathbb{Q}$ (`SparseExact`): **Block Wiedemann** kernel over $\mathbb{F}_2$ (factoring-sieve style), **Markowitz Sparse LU**, and swell-free **Dixon $p$-adic lifting** over $\mathbb{Q}$ with Matrix Market `.mtx` & SciPy `.npz` (`lib/sparse/io`) export.

---

## Repository Wiring & Final Verification Checklist (`M21`)

- **Build & Docs Wiring (`Makefile`):**
  - Append `sparse sparse/io sparse/plot` to `REPL_LIBS` (so `runedoc --lint`, `rune-repl`, and `DOC_LIBS` include them automatically).
  - Append `sparse/io sparse/plot` to `DOCS_DEDICATED_LIBS` and add `DOCS_SPARSE_IO` (`--out docs/lib/sparse-io`) and `DOCS_SPARSE_PLOT` (`--out docs/lib/sparse-plot`) targets (mirroring `DOCS_TENSOR_IO` and `DOCS_ML_PLOT`), plus `--library-docs sparse ../sparse` to `DOCS_GRAPH`, `DOCS_GRAPHVIZ`, `DOCS_ML`, `DOCS_ML_IO`, `DOCS_ML_RELATION`, `DOCS_ML_PLOT` (and `DOCS_OVERVIEW` `--library-page sparse`, `--library-page sparse/io sparse-io`, `--library-page sparse/plot sparse-plot` under `Area: Mathematics, time, and finance`).
  - Add `tests/runner/sparseconf.sml` to `EXTERNAL_SRCS` and `--library sparse --library sparse/io --library sparse/plot` to `bin/rune-external`.
- **Test Runner & Components (`tests/runner/`):**
  - Register `lib-sparse-bomb-bound` (`tests/runner/sparse-bomb-bound.sml`) in `tests/runner/tools.sml`.
  - Register `sparseconf` dispatch in `tests/runner/external-main.sml`.
  - Add component rules for `lib/sparse/io/*`, `lib/sparse/plot/*`, `lib/sparse/*`, `tests/lib/sparse/*`, `examples/sparse/*`, `tests/runner/sparse*`, and `tests/repl/library_sparse*` to `tests/runner/components.tsv`.
  - Register all 8 `examples/sparse/*.build` as `RuneOnly` in `tests/runner/exampleprojects.sml`.
  - Keep `tests/runner/libhosts.sml`, host-built plans (`rune.plan`, `runeopt.plan`, `runeisa.plan`, `runeffi.plan`), `runedoc.plan`, `rune-repl.plan`, `rhc.plan`, `rprolog.plan`, `runtime/`, and `src/isa/` **completely untouched** (regenerating only `rlisp.plan` and `rscheme.plan` in `RUNE_ONLY_PLANS` solely to reflect `M17`'s removal of `SparseLinAlg` from `lib/math/float/library.build`).
- **Final Verification Gates** (executed under WSL2 `systemd-run --user --scope -p MemoryHigh=18G -p MemoryMax=22G -p MemorySwapMax=4G` with capped concurrency):
  1. `make docs && make check-docs` (zero doc-comment warnings, zero sealing leaks, clean `docs/lib/README.md` under `Area: Mathematics, time, and finance`).
  2. `bin/rune-test run -j 6 --level milestone --component sparse --component sparse/io --component sparse/plot --component math/float --component graph --component graphviz --component ml --component ml/io --changed`.
  3. `bin/rune-test run -j 4 --test lib/sparse/@bomb-bound` (16 MiB fixed-heap bomb proof).
  4. `bin/rune-test run -j 4 --suite repl --filter library_sparse` (REPL pretty-printer integration).
  5. `bin/rune-external sparseconf --no-oracle` and `bin/rune-external sparseconf --require-oracles` (live 3-engine verification against SciPy 1.11.4, R `Matrix 1.6.5` SuiteSparse, and SymPy 1.12 / PARI/GP).

---

## References

- **Rune Codebase & Plans:** `docs/plans/lib/missing1.md` (`CAP-A050`), `docs/plans/math/math.md`, `docs/plans/lib/tensor.md`, `docs/plans/lib/ml.md`, `docs/plans/lib/nn.md`, `lib/tensor/tensor_dtype_sig.sml`, `lib/tensor/blas_sig.sml`, `lib/tensor/lapack_sig.sml`, `lib/graph/graph_csr_sig.sml`, `lib/ml/ml_matrix_sig.sml`.
- **Direct Sparse Solvers, Orderings & Graph Algorithms:**
  - Davis (2006), *Direct Methods for Sparse Linear Systems* (SIAM) — CSparse, elimination trees, column counts, reach, Dulmage–Mendelsohn `dmperm`, AMD, COLAMD, Gilbert–Peierls LU, Householder QR.
  - Amestoy, Davis & Duff (1996, 2004), *An Approximate Minimum Degree Ordering Algorithm* (SIAM J. Matrix Anal. Appl. / ACM TOMS Algorithm 837).
  - Davis, Gilbert, Larimore & Ng (2004), *A Column Approximate Minimum Degree Ordering Algorithm* (ACM TOMS Algorithm 836).
  - Chen, Davis, Hager & Rajamanickam (2008), *Algorithm 887: CHOLMOD, Supernodal Sparse Cholesky Factorization and Update/Downdate* (ACM TOMS); Davis & Hager (1999, 2005), *Modifying a Sparse Cholesky Factorization*.
  - Davis & Palamadai Natarajan (2010), *Algorithm 907: KLU, A Direct Sparse Solver for Circuit Simulation Problems* (ACM TOMS); Davis (2011), *Algorithm 915: SuiteSparseQR* (ACM TOMS).
  - Duff & Reid (1983), *The Multifrontal Solution of Indefinite Sparse Symmetric Linear Equations* (ACM TOMS); Bunch & Kaufman (1977), *Some Stable Methods for Calculating Inertia and Solving Symmetric Linear Systems*.
  - Duff & Koster (2001), *On Algorithms for Permuting Large Entries to the Diagonal of a Sparse Matrix* (SIAM J. Matrix Anal. Appl., HSL MC64); Ruiz (2001), *A Scaling Algorithm to Equilibrate Both Rows and Columns Norms in Matrices*.
  - Karypis & Kumar (1998), *A Fast and High Quality Multilevel Scheme for Partitioning Irregular Graphs* (SIAM J. Sci. Comput., METIS Nested Dissection).
- **Iterative Krylov Solvers, Preconditioners & Algebraic Multigrid:**
  - Saad (2003), *Iterative Methods for Sparse Linear Systems* (2nd ed., SIAM) — CG, MINRES, GMRES, FGMRES, BiCGSTAB, TFQMR, QMR, ILU($k$), ILUT, ILUTP, IC/ICT.
  - Paige & Saunders (1975, 1982), *Solution of Sparse Indefinite Systems of Linear Equations* (MINRES/SYMMLQ) & *LSQR*; Fong & Saunders (2011), *LSMR*.
  - Sleijpen & Fokkema (1993), *BiCGstab($\ell$) for Linear Equations Involving Unsymmetric Matrices with Complex Spectrum*; Sonneveld & van Gijzen (2008), *IDR($s$)*; Baker, Jessup & Manteuffel (2005), *LGMRES*.
  - Grote & Huckle (1997), *Parallel Preconditioning with Sparse Approximate Inverses (SPAI)*.
  - Ruge & Stüben (1987), *Algebraic Multigrid*; Vaněk, Mandel & Brezina (1996), *Algebraic Multigrid by Smoothed Aggregation*.
- **Sparse Eigensolvers, SVD, Matrix Functions & Sparse Tensors:**
  - Wu & Simon (2000), *Thick-Restart Lanczos Method for Large Symmetric Eigenvalue Problems* (SIAM J. Matrix Anal. Appl.); Knyazev (2001), *Toward the Optimal Preconditioned Eigensolver: Locally Optimal Block Preconditioned Conjugate Gradient Method (LOBPCG)*.
  - Stewart (2001), *A Krylov–Schur Algorithm for Large Eigenproblems* (SIAM J. Matrix Anal. Appl.); Lehoucq, Sorensen & Yang (1998), *ARPACK Users' Guide*.
  - Baglama & Reichel (2005), *Augmented Implicitly Restarted Lanczos Bidiagonalization Methods* (SIAM J. Sci. Comput.); Larsen (1998), *PROPACK*; Halko, Martinsson & Tropp (2011), *Finding Structure with Randomness*.
  - Al-Mohy & Higham (2011), *Computing the Action of the Matrix Exponential, with an Application to Exponential Integrators* (SIAM J. Sci. Comput.); Higham & Tisseur (2000), *A Block Algorithm for Matrix 1-Norm Estimation* (ACM TOMS).
  - Smith & Karypis (2015), *Tensor-Matrix Products with a Compressed Sparse Tensor* (CSF & MTTKRP, IA3 / SPLATT); Smith et al. (2017), *FROSTT: The Formidable Repository of Open Sparse Tensors and Tools*.
- **Exact Sparse Linear Algebra & File Formats:**
  - Markowitz (1957), *The Elimination Form of the Inverse and Its Application to Linear Programming*; Wiedemann (1986), *Solving Sparse Linear Equations over Finite Fields* (IEEE Trans. Inf. Theory); Coppersmith (1994), *Solving Homogeneous Linear Equations over GF(2) via Block Wiedemann Algorithm* (Math. Comp.); Dixon (1982), *Exact Solution of Linear Equations Using $p$-adic Expansions* (Numer. Math.).
  - Boisvert, Pozo & Remington (1996), *The Matrix Market Exchange Formats*; Duff, Grimes & Lewis (1992), *Users' Guide for the Harwell–Boeing Sparse Matrix Collection*; Duff, Grimes & Lewis (1997), *The Rutherford–Boeing Sparse Matrix Collection*.
