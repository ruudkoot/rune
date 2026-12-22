# Roadmap: N-Dimensional Tensors, Pure-SML BLAS/LAPACK, Einsum, Exact Integer/Field Linear Algebra & Interop (`lib/tensor` and `lib/tensor/io`)

**Status:** Complete (`M0`–`M16`, 2026-12-21; all eleven architectural decisions `D1`–`D11` resolved with the owner via `/grill-me`, fulfilling `CAP-A048` of `docs/plans/lib/missing1.md` and Layer 1 mathematical unification under `docs/plans/math/math.md`, verified through `make docs && make check-docs`, `bin/rune-test` across `tensor`, `tensor/io`, and `math` + all 13 `lib/math` dependents, 16 MiB `lib/tensor/@bomb-bound`, and live 4-oracle `bin/rune-external tensorconf --require-oracles`).

Building on Rune's native VM unboxed `RealVector`/`RealArray` (`RuneReals`) and `Word8Vector`/`Word8Array` (`RuneBytes`), GMP-backed `IntInf`, exact rationals (`lib/rational`), binary IEEE-754 codecs (`lib/binary`), deterministic splittable PRNG (`lib/random`), Wadler-Lindig pretty printer (`lib/pretty`), and bounded I/O (`lib/io`) — while keeping `runtime/`, `src/isa/`, `lib/basis`, `lib/ffi/*`, and [libhosts.sml](../../../tests/runner/libhosts.sml) completely untouched — this roadmap specifies **two strictly acyclic, `RuneOnly`, 100% pure-SML '97 libraries (`lib/tensor` and `lib/tensor/io`, `Area: Mathematics, time, and finance`)** together with a deduplicating refactor of `lib/math`'s `LinAlg` onto `lib/tensor`:

- **Core N-D Tensor Engine (`lib/tensor`):**
  - **Witness-Typed Unboxed + Open-Boxed Tensors (`TensorDtype`, `Tensor`, `DynTensor`):** One polymorphic `'a Tensor.t` carrying an `'a TensorDtype.dtype` witness (mirroring `RelCol`'s `'a col` pattern) over three zero-coercion storage tiers: native VM unboxed `RealVector`/`RealArray` for `F64` and interleaved `C128` (`= Complex.t`), packed little-endian unboxed `Word8Vector`/`Word8Array` for `F32`, `F16` (IEEE binary16), `BF16` (bfloat16), `C64` (`Complex32`), `I64`, `I32`, `I16`, `I8`, `U64`, `U32`, `U16`, `U8`, and `Bool`, plus open boxed `'a vector`/`'a array` storage for `IntInf.int`, `Rational.t`, and arbitrary user/algebraic ring & field types (`RealBall.t`, `ComplexBall.t`, finite fields, future `lib/symbolic` expressions). Paired with an explicit mutable `'a Tensor.Mut.t` (`thaw`, `freeze`, scoped `withMut`, in-place `*Into`) and dynamically-typed `DynTensor.t` (with NEP-50 promotion) for serialization and heterogeneous pipelines.
  - **NumPy Array API Core, Slicing, Broadcasting & Numerical/ML Helpers (`Tensor`):** Full 0-D scalar (`shape = []`) and zero-size dimension (`shape = [0, 3]`) support; $O(1)$ zero-copy strided views (including negative strides for `flip`/reverse slicing and zero strides for `broadcastTo`, C-major default + Fortran-major aware); basic & advanced indexing (`slice`, `take`, `gather`, `scatter`, `scatterAdd`, `booleanMask`, `where`, `nonzero`, `argwhere`, `pad`, `roll`, `tile`, `repeat`, `unfold`, `im2col`/`col2im`, bounds-checked `asStrided`); arithmetic/comparison/bitwise/logical/elementary ufuncs; pairwise/Kahan compensated axis reductions and `nan*` variants; `sort`/`argsort`/`topk`/`partition`/`searchsorted`/`unique`/`bincount`; `lib/random` statistical and Xavier/Kaiming initializers; and numerically stable `logsumexp`, `softmax`, and `logSoftmax`.
  - **Tensor Contraction & Path Optimization (`Einsum`):** Complete NumPy/`opt_einsum` subscript DSL (`"bij,bjk->bik"`, ellipsis `"..."`, implicit output, traces, diagonals, Hadamard/outer/batched contractions), typed SML contraction combinators (`Einsum.spec`, `tensordot`, `kron`, `outer`, `inner`, `vdot`), and `Naive` / `Greedy` / `Optimal` DP contraction path planners lowering binary contractions to cache-blocked `Blas.gemm`.
  - **Pure-SML BLAS Levels 1–3 & Pluggable Backend Hooks (`Blas`):** Complete pure-SML BLAS Levels 1, 2, and 3 over `F64`, `F32`, `C128`, and `C64` (plus generic ring `ringDot`/`ringGemv`/`ringGemm` for `IntInf`, `Rational`, and boxed rings), with register/cache-blocked pure-SML GEMM/TRSM/SYRK micro-kernels, batched 3D+ `matmul`/`bmm`, in-place `*Into` entry points, and clean pluggable `BLAS_BACKEND` hooks (`registerBackend`, `withBackend`, `minFlops` threshold) ready for a future `lib/tensor/blas` OpenBLAS/BLIS/Accelerate/GPU FFI roadmap with zero API churn.
  - **Pure-SML Full LAPACK & Matrix Functions (`Lapack`):** Complete pure-SML dense linear algebra over real (`F64`/`F32`) and complex (`C128`/`C64`) with batched 3D+ dispatch and pluggable `LAPACK_BACKEND` hooks: LU (`getrf`/`getrs`/`getri`/`gesv`/`solve`/`inv`/`det`/`slogdet`), Cholesky (`potrf`/`potrs`/`potri`/`posv`), symmetric/Hermitian indefinite Bunch-Kaufman $LDL^T$ (`sytrf`/`hetrf`/`sytrs`/`hetrs`), tridiagonal & banded solvers (`gtsv`/`ptsv`/`gbtrf`/`gbtrs`), Householder QR + column-pivoted QR (`geqrf`/`orgqr`/`geqp3`) + LQ/RQ, full & thin SVD (Golub-Kahan-Reinsch bidiagonal QR + high-relative-accuracy one-sided Jacobi fallback, `svd`/`svdvals`/`pinv`/`matrixRank`/`cond`), least-squares (`lstsq`/`gels`/`gelsd`), symmetric/Hermitian EVD (`eigh`/`eigvalsh`), general non-symmetric Schur (`gees`, Francis double-shift implicit QR) & EVD (`eig`/`eigvals`/`geev`), generalized symmetric/Hermitian EVD (`sygv`/`hegv`), generalized non-symmetric Schur/QZ (`gges`, Moler-Stewart QZ) & generalized EVD (`ggev`), and matrix functions (`expm` Higham scaling-and-squaring Padé, `logm` inverse scaling-and-squaring, `sqrtm` Björck-Hammarling Schur, `matrixPower`, polar decomposition, Sylvester/Lyapunov `trsyl`).
  - **Exact Field & Integer Matrix Algebra (`ExactLinAlg`):** Exact linear algebra over `Rational.t` and arbitrary boxed fields (`rref`, `lu`, `solve`, `solveAll`, `inv`, `det`, `rank`, `nullspace`, `colspace`, `charPoly`), fraction-free Bareiss elimination (`bareissDet`, `bareissSolve`), and exact `IntInf` **Hermite Normal Form (`hnf`, `hnfWithTransform`)** and **Smith Normal Form (`snf`, `snfWithTransforms`)** with unimodular transformation certificates ($UA = H$, $UAV = S$) plus integer kernels and lattice saturation (`intKernel`, `saturate`) — directly powering future `pari.md`, `lib/symbolic`, and `lib/logic` consumers.
  - **Native `.npy` Codec & REPL Pretty-Printing (`TensorNpy`, `TensorPretty`, `TensorRepl`):** Bomb-bounded pure-SML NumPy `.npy` v1.0/v2.0/v3.0 reader, header inspector, and writer (all 15 unboxed dtypes, big/little-endian byte-swapping, C/Fortran order preservation), NumPy-style `Pretty` tensor formatting (`setPrintOptions`), and automatic `Compiler.addPrettyPrinter` registration in `rune-repl`.
- **Companion Format & Cross-Library Bridge Package (`lib/tensor/io`):**
  - Isolates heavy format and domain dependencies (`lib/zip`, `lib/json`, `lib/image`, `lib/audio`, `lib/relation`, `lib/realinf`) out of `lib/tensor` so `lib/math` and its 13 existing dependents stay lightweight.
  - Provides bomb-bounded NumPy `.npz` archives (`TensorNpz`), HuggingFace `.safetensors` (`TensorSafetensors`), and lossless bridges (`TensorBridge`) to `Image.t`, `Audio.t`, `RelCol.col_data` (zero-copy `RealVector`), and `RealBall.t`/`ComplexBall.t` (`BallLinAlg`).
- **Coherent Refactoring of `lib/math` (`LinAlg`):**
  - Places pure-SML `lib/tensor` below `lib/math` (`lib/math` requires `collections tensor`).
  - Upgrades `LinAlg.mat` from boxed `real vector` to unboxed `real Tensor.t`, delegates LU, Cholesky, QR, least-squares, 2×2 SVD, symmetric EVD, PSD lower factor, and tridiagonal solves to `lib/tensor` (eliminating all duplicated dense solver code), and adds `LinAlg.toTensor`/`LinAlg.fromTensor`.
- **Explicit Non-Goals (with Clean Future Handoffs):**
  - Native C/Fortran FFI adapters (`OpenBLAS`, `BLIS`, `Netlib`, `Accelerate`, `MKL`, `cuBLAS`/`rocBLAS`/`Vulkan`) belong to a dedicated follow-up `lib/tensor/blas` roadmap plugging cleanly into `Blas.registerBackend` / `Lapack.registerBackend` (`D5`).
  - VM/JIT SIMD primitives (`src/isa/`, `runtime/`, unboxed `Real32Array`, GC-pinned zero-copy FFI arrays) belong to VM/JIT performance roadmaps (`D6`).
  - FFT/DCT/spectral windows (`lib/fft`), large-scale sparse solvers beyond `lib/math/SparseLinAlg` (`lib/sparse`), reverse-mode autodiff (`lib/autograd`), neural network layers/optimizers (`lib/nn`), and HDF5/NetCDF (`lib/hdf5`) are downstream Part A libraries built cleanly atop `lib/tensor`.
  - Compilation on non-Rune SML '97 host compilers (`MLton`, `Poly/ML`, `SML/NJ`, `MLKit`) is outside scope (`lib/tensor`, `lib/tensor/io`, and `lib/math` are all `RuneOnly`).

---

## Critical Review of `missing1.md` (`CAP-A048`) & Ecosystem Alignment

Examining `CAP-A048` in `docs/plans/lib/missing1.md` against the actual Rune codebase and `docs/plans/math/math.md` surfaced five architectural tensions that this roadmap deliberately resolves:

1. **Inverting the `lib/tensor` ↔ `lib/math` dependency direction (`D4`):** `missing1.md` sketched `lib/tensor` requiring `math`, `ffi/marshal`, and `ffi/runtime`. However, `lib/math/linalg.sml` currently implements LU, Cholesky, QR, 2×2 SVD, symmetric Jacobi EVD, PSD factor, and Thomas tridiagonal solves over boxed `real vector`, and **13 libraries** already depend on `lib/math` (`audio`, `cube`, `finance`, `formula`, `graph`, `graphviz`, `odf`, `ooxml`, `plot`, `language/lisp`, `language/scheme`, `mathml/eval`). Keeping `lib/tensor` above `lib/math` would permanently duplicate dense linear algebra in violation of `docs/plans/math/math.md`. Conversely, `lib/math`'s `Complex.t` is a transparent record `{re : real, im : real}` (definitionally identical to `TensorDtype.complex128` without importing `lib/math`), and `lib/math` is already `RuneOnly`. Placing pure-SML `lib/tensor` **below** `lib/math` lets `LinAlg` delegate cleanly to `lib/tensor` with zero duplication and zero FFI weight on `lib/math`'s 13 dependents.
2. **Separating pure-SML BLAS/LAPACK from FFI (`D5`) and pure `lib/` from VM SIMD (`D6`):** `missing1.md` proposed a hybrid FFI model with "SIMD reductions". In Rune's VM today, `RealVector`/`RealArray` (`RuneReals`) and `Word8Vector`/`Word8Array` (`RuneBytes`) are already native unboxed arrays, whereas SIMD ISA instructions do not yet exist and `lib/ffi/runtime` copies bytes across the native boundary. Delivering a 100% pure-SML BLAS/LAPACK engine with explicit `BLAS_BACKEND` / `LAPACK_BACKEND` hooks cleanly separates algorithmic correctness and API design from future FFI (`lib/tensor/blas`) and VM/JIT vectorization roadmaps.
3. **Complex dtype naming & full precision + exact algebraic coverage (`D2`):** `missing1.md` wrote `c64` alongside `f32`/`f64`/`i64`/`u8`. Following IEEE/NumPy/C99/BLAS conventions, `C64` is `2 × f32` (8 bytes, `c*` BLAS/LAPACK) and `C128` is `2 × f64` (16 bytes, `z*` BLAS/LAPACK, definitionally matching `Complex.t`). Expanding `TensorDtype` to cover all 15 unboxed hardware dtypes (including `F16`/`BF16` for `lib/nn`/Safetensors/ONNX) **plus** open boxed storage (`IntInf`, `Rational`, `Dtype.ring`/`Dtype.field`/`Dtype.boxed`) makes `lib/tensor` the unified Layer 1 array/matrix foundation for `lib/math`, `pari.md`, `lib/realinf`, `lib/nn`, and future `lib/symbolic`.
4. **Isolating heavy serialization and bridge dependencies into `lib/tensor/io` (`D9`):** Because `lib/math` and its 13 dependents require `lib/tensor`, pulling `lib/zip` (which depends on `lib/compress`, `lib/crypto`, `lib/archive`), `lib/json`, `lib/image`, `lib/audio`, or `lib/relation` into `lib/tensor` would bloat the dependency cone of `lib/math`. Keeping pure `.npy` v1–v3 inside `lib/tensor` (requiring only `binary`, `collections`, `rational`, `random`, `pretty`, `io`) and putting `.npz`, `.safetensors`, and `Image`/`Audio`/`RelCol`/`RealBall` bridges in companion `lib/tensor/io` keeps the base dependency cone minimal.
5. **External-counterpart documentation & multi-oracle testing (`D11`):** Following `docs/plans/math/math.md`, every signature member documents its external counterparts (`NumPy`, `SciPy`, `BLAS`, `LAPACK`, `Julia LinearAlgebra`, `PARI/GP`, `Eigen`), and `bin/rune-external tensorconf` verifies against **four independent external engines** already present on the workstation: `NumPy 1.26` / `SciPy 1.11`, direct C/Fortran `libblas.so.3` + `liblapack.so.3`, `PARI/GP` (`gp`) + `SymPy 1.12`, and `mpmath 1.2` / Rune `lib/realinf` (`BallLinAlg`).

---

## Status & Milestone DAG (`M0`–`M16`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote owner-approved roadmap to `docs/plans/lib/tensor.md` | Owner approval | Done |
| **M1** | **Errors, Scalar Types & Dtype System (`TensorError`, `TensorDtype`):** structured `error_code`, bomb `limits`, exact RNE `Float16`/`BFloat16`, `complex128`/`complex64`, all 17 built-in + open boxed/ring/field witnesses, NEP-50 promotion rules | M0 | Done |
| **M2** | **Core Strided Storage, Views & Mutable Handles (`Tensor` Core + `Tensor.Mut` + `DynTensor`):** `SReal64`/`SBytes`/`SBoxed` unboxed + boxed backing stores, 0-D & zero-size shapes, C/Fortran layout tracking, O(1) negative/zero-stride views, constructors, slicing, broadcasting, `Mut.t`, `DynTensor` | M1 | Done |
| **M3** | **Advanced Indexing, Ufuncs, Pairwise Reductions, Sorting, Random & ML Helpers (`Tensor` Full):** `gather`/`scatter`/`mask`/`where`/`pad`/`roll`/`tile`/`repeat`/`unfold`/`im2col`, arithmetic/comparison/bitwise/elementary ufuncs, pairwise/Kahan + `nan*` reductions, `sort`/`argsort`/`topk`/`searchsorted`/`unique`, `lib/random` + Xavier/Kaiming, `logsumexp`/`softmax`/`logSoftmax` | M2 | Done |
| **M4** | **Pure-SML BLAS Levels 1–3 & Backend Hooks (`Blas`):** full real (`F64`/`F32`), complex (`C128`/`C64`), and generic ring BLAS 1–3, cache-blocked GEMM/TRSM/SYRK micro-kernels, batched 3D+ `matmul`/`bmm`, `*Into` in-place variants, `BLAS_BACKEND` registry & scoped `withBackend` | M2 | Done |
| **M5** | **Contraction DSL & Path Optimizer (`Einsum`):** NumPy/`opt_einsum` string parser (`...`, implicit output, traces, diagonals, repeated indices), typed `Einsum.spec` combinators, `Naive`/`Greedy`/`Optimal` DP planner lowering binary contractions to `Blas.gemm`, `tensordot`/`kron`/`outer`/`inner`/`vdot` | M3, M4 | Done |
| **M6** | **LAPACK Part 1 — Direct Solvers, Factorizations & Least Squares (`Lapack` Core):** LU (`getrf`/`getrs`/`getri`/`gesv`/`det`/`slogdet`/`inv`), Cholesky (`potrf`/`potrs`/`potri`/`posv`), Bunch-Kaufman $LDL^T$ (`sytrf`/`hetrf`), banded & tridiagonal (`gtsv`/`ptsv`/`gbtrf`/`gbtrs`), Householder QR + column-pivoted QR (`geqrf`/`orgqr`/`geqp3`) + LQ/RQ, real & complex, batched 3D+, `LAPACK_BACKEND` hooks | M4 | Done |
| **M7** | **LAPACK Part 2 — SVD & Symmetric / Hermitian Eigensolvers (`Lapack` Spectral I):** Golub-Kahan-Reinsch bidiagonal QR SVD + one-sided Jacobi high-accuracy fallback (`svd`/`svdvals`/`pinv`/`matrixRank`/`cond`), least-squares (`lstsq`/`gels`/`gelsd`), symmetric/Hermitian Householder tridiagonalization + implicit QR/QL EVD (`eigh`/`eigvalsh`), generalized symmetric/Hermitian EVD (`sygv`/`hegv`), real & complex + batched | M6 | Done |
| **M8** | **LAPACK Part 3 — General Schur/EVD, Generalized QZ & Matrix Functions (`Lapack` Spectral II):** Hessenberg reduction + Francis double-shift implicit QR Schur (`gees`) & general EVD (`geev`), Moler-Stewart QZ generalized Schur (`gges`) & generalized EVD (`ggev`), matrix functions (`expm` Higham Padé, `logm`, `sqrtm` Björck-Hammarling, `matrixPower`, `polar`, Sylvester/Lyapunov `trsyl`), real & complex + batched | M7 | Done |
| **M9** | **Exact Field & Integer Matrix Algebra (`ExactLinAlg`):** exact `Rational`/boxed-field RREF, LU, `det`, `inv`, `solve`, `solveAll`, `rank`, `nullspace`, `colspace`, `charPoly`; fraction-free Bareiss; exact `IntInf` **Hermite Normal Form** (`hnf`/`hnfWithTransform`), **Smith Normal Form** (`snf`/`snfWithTransforms`), and `intKernel`/`saturate` | M3, M4 | Done |
| **M10** | **NumPy `.npy`, Pretty-Printing & REPL Integration (`TensorNpy`, `TensorPretty`, `TensorRepl`):** `.npy` v1.0–v3.0 bomb-bounded reader/inspector/writer (15 dtypes, endian swap, C/F order), NumPy-style `Pretty` formatting with `print_options`, and automatic `Compiler.addPrettyPrinter` registration in `rune-repl` | M2 | Done |
| **M11** | **Companion I/O & Bridges Library (`lib/tensor/io`):** `TensorNpz` (`.npz` via `lib/zip`), `TensorSafetensors` (`.safetensors` via `lib/json`), `TensorBridge` (`Image.t`, `Audio.t`, `RelCol.col_data`, `RealBall.t`/`ComplexBall.t` & `BallLinAlg`) | M10 | Done |
| **M12** | **Coherent `lib/math` (`LinAlg`) Refactoring:** update `lib/math/library.build` to require `tensor`, migrate `LinAlg.mat` to unboxed `real Tensor.t`, delegate LU/Cholesky/QR/2×2 SVD/symEigen/PSD/tridiagonal to `lib/tensor`, add `LinAlg.toTensor`/`fromTensor`, re-verify all 13 `lib/math` dependents (`math`, `finance`, `plot`, `graph`, `graphviz`, `audio`, `cube`, `formula`, `odf`, `ooxml`, `mathml/eval`, `lisp`, `scheme`) | M7 | Done |
| **M13** | **Unit, QuickCheck Law, Residual & 16 MiB Fixed-Heap Bomb Proof Suites:** `tests/lib/tensor/*`, `tests/lib/tensor/io/*`, algebraic/broadcasting/einsum/BLAS/LAPACK backward-error suites, HNF/SNF unimodular certificate tests, and `tests/runner/tensor-bomb-bound.sml` (`lib/tensor/@bomb-bound`: 10+ adversarial `.npy`/`.npz`/`.safetensors` bombs rejected + streaming inspection under 16 MiB heap) | M5, M8, M9, M11, M12 | Done |
| **M14** | **4-Oracle Multi-Engine Conformance Runner (`bin/rune-external tensorconf`):** offline KATs & backward-error checks (`--no-oracle`) + live cross-checking (`--require-oracles`) against (1) NumPy 1.26 / SciPy 1.11, (2) compiled C `libblas`+`liblapack`, (3) PARI/GP (`gp`) + SymPy 1.12, and (4) `mpmath 1.2` / `lib/realinf` | M13 | Done |
| **M15** | **Standalone Examples (`examples/tensor/`, `RuneOnly`) & Pure-SML Micro-Benchmarks:** 6 examples covering scientific SVD/PCA, Einsum tensor networks, generalized QZ/matrix-exponential control systems, exact HNF/SNF Diophantine lattices, `.npy`/`.npz`/`.safetensors` ML inference pipeline, and `Image`/`Audio`/`Plot` integration | M13 | Done |
| **M16** | **Repository Wiring, `runedoc` Parity & Final Verification:** `Makefile`, `AGENTS.md`, `tests/runner/{tools,components.tsv,exampleprojects,external-main}.sml`, `docs/lib/{tensor,tensor/io,math}`, `make docs && make check-docs`, `bin/rune-test run --level milestone --component tensor --changed`, and `bin/rune-external tensorconf --require-oracles` | M14, M15 | Done |

---

## Architectural Decisions (`D1`–`D11`)

All eleven design branches were walked through and confirmed by the owner on 2026-12-21:

- **D1 (Type-Level `dtype` Design):** Use a **witness-typed polymorphic `'a Tensor.t`** carrying an `'a TensorDtype.dtype` witness (matching `RelCol`'s `'a col` pattern), paired with statically-typed numeric/BLAS/LAPACK/ExactLinAlg interfaces (`real Tensor.t`, `Real32.real Tensor.t`, `complex128 Tensor.t`, `complex64 Tensor.t`, `IntInf.int Tensor.t`, `Rational.t Tensor.t`) and a tagged **`DynTensor.t`** existential wrapper for `.npy`/`.npz`/`.safetensors` serialization and heterogeneous pipelines. Static element types prevent accidental mixing (e.g., adding `Int64.int Tensor.t` to `real Tensor.t`) without duplicating structural/view/broadcast/einsum APIs across 17 monomorphic structures.
- **D2 (Dtype Catalog & Zero-Coercion Backing Storage):** Support **all 15 unboxed hardware dtypes** — `F64` (`real`), `F32` (`Real32.real`), `F16` (`Float16.t`), `BF16` (`BFloat16.t`), `C128` (`complex128 = {re : real, im : real}`), `C64` (`complex64 = {re : Real32.real, im : Real32.real}`), `I64` (`Int64.int`), `I32` (`Int32.int`), `I16` (`Int16.int`), `I8` (`Int8.int`), `U64` (`Word64.word`), `U32` (`Word32.word`), `U16` (`Word16.word`), `U8` (`Word8.word`), `Bool` (`bool`, 1 byte/element for $O(1)$ strided views) — **plus built-in exact arbitrary-precision dtypes** (`IntInf`, `Rational`) **and open boxed storage** (`Dtype.boxed`, `Dtype.ring`, `Dtype.field` with generative prism IDs for `RealBall.t`, `ComplexBall.t`, finite fields, and future `lib/symbolic` expressions). Storage uses native VM unboxed `RealVector`/`RealArray` (`SReal64`/`MReal64`) for `F64` and interleaved `C128`, packed little-endian unboxed `Word8Vector`/`Word8Array` (`SBytes`/`MBytes`) for all other hardware dtypes, and typed `'a vector`/`'a array` (`SBoxed`/`MBoxed`) for exact/open boxed dtypes.
- **D3 (Mutability & Memory Layout):** **`'a Tensor.t` is immutable by default** with $O(1)$ zero-copy strided views supporting arbitrary rank, C-order (row-major) default plus Fortran-order (column-major) awareness, **negative strides** (for $O(1)$ `flip`/reverse slices), and **zero strides** (for $O(1)$ `broadcastTo`). Pair it with an explicit mutable **`'a Tensor.Mut.t`** supporting `thaw`, `freeze`, `unsafeFreeze` (internal/verified copy-free finalization), scoped `withMut`, and in-place BLAS/elementwise `*Into` routines for workspaces, iterative solvers, and future `lib/nn` parameter buffers.
- **D4 (`lib/tensor` ↔ `lib/math` Topology & Deduplication):** Place pure-SML `lib/tensor` **below** `lib/math` (`lib/math` requires `collections tensor`). Refactor `lib/math/LinAlg` to back `LinAlg.mat` with unboxed `real Tensor.t`, delegate all dense factorizations and solvers to `lib/tensor` with zero algorithmic duplication, and expose `LinAlg.toTensor`/`LinAlg.fromTensor`. Because `Complex.t` in `lib/math` is transparently `{re : real, im : real}`, it unifies definitionally with `TensorDtype.complex128` with zero cycle and zero conversion cost.
- **D5 (Pure-SML BLAS/LAPACK + Pluggable Backend Hooks):** Implement complete, cache-blocked **pure-SML BLAS Levels 1–3 and LAPACK** in this roadmap, defining clean **`BLAS_BACKEND`** and **`LAPACK_BACKEND`** hook records (`registerBackend`, `withBackend`, `minFlops`/`minDim` thresholds) while deferring native `OpenBLAS`/`BLIS`/`Netlib`/`Accelerate` FFI adapters to a later `lib/tensor/blas` roadmap. `lib/tensor` has **zero** dependency on `RuneForeign` or `lib/ffi/*`.
- **D6 (Pure Library — Zero VM/ISA Changes):** Keep this roadmap strictly inside `lib/` with **zero changes to `runtime/` or `src/isa/`**. Maximize pure-SML performance through direct `SReal64` (`RealVector`/`RealArray`) unboxed specialization, contiguous fast-paths, cache/register-blocked GEMM/TRSM/SYRK micro-kernels, and pairwise/Kahan compensated float reductions. Future VM/JIT SIMD primitives or auto-vectorization accelerate these kernels transparently.
- **D7 (Full BLAS/LAPACK + Generalized QZ + Exact Field & `IntInf` HNF/SNF):** Include full BLAS Levels 1–3 and full LAPACK across `F64`, `F32`, `C128`, and `C64` — LU, Cholesky, Bunch-Kaufman $LDL^T$, banded/tridiagonal, QR + pivoted QR + LQ/RQ, SVD, least-squares, symmetric/Hermitian EVD, general non-symmetric Schur (`gees`) & EVD (`geev`), generalized symmetric/Hermitian EVD (`sygv`/`hegv`), **generalized non-symmetric Schur/QZ (`gges`) & generalized EVD (`ggev`)**, batched 3D+ dispatch, and matrix functions (`expm`, `logm`, `sqrtm`, `matrixPower`, `polar`, `sylvester`, `lyapunov`) — **plus** `ExactLinAlg` covering exact field linear algebra (`rref`, `lu`, `det`, `inv`, `solve`, `solveAll`, `rank`, `nullspace`, `colspace`, `charPoly`), Bareiss fraction-free elimination, and exact `IntInf` **Hermite Normal Form (`hnf`)** and **Smith Normal Form (`snf`)** with unimodular transformation certificates ($UA = H$, $UAV = S$).
- **D8 (NumPy Array API Core + Einsum Path Optimizer + Numerical/ML Helpers):** Implement full basic & advanced indexing, broadcasting, ufuncs, pairwise/Kahan + `nan*` reductions, sorting/set ops, `lib/random` + Xavier/Kaiming initializers, full `Einsum` DSL + typed combinators + `Greedy`/`Optimal` DP contraction path optimizer lowering to `Blas.gemm`, **plus** shared numerical/ML primitives (`logsumexp`, `softmax`, `logSoftmax`, `unfold`/`im2col`/`col2im`) directly in `lib/tensor` so `lib/stats`, `lib/ml`, and `lib/nn` share one tested core.
- **D9 (Lightweight `lib/tensor` + Companion `lib/tensor/io` + REPL Pretty-Printing):** Keep `lib/tensor` lightweight (`requires binary collections rational random pretty io end`) with pure-SML `.npy` v1.0–v3.0 (`TensorNpy`), NumPy-style `Pretty` formatting (`TensorPretty`), and automatic `rune-repl` `Compiler.addPrettyPrinter` hooks (`TensorRepl`). Place `.npz` (`lib/zip`), `.safetensors` (`lib/json`), and `Image`/`Audio`/`RelCol`/`RealBall` bridges in companion **`lib/tensor/io`**.
- **D10 (NumPy Edge-Case Semantics, NaN Policy & Error Contract):** Support 0-D scalar tensors (`shape = []`, `size = 1`) and zero-size dimensions (`shape = [0, 3]`, `size = 0`) following NumPy Array API rules. Require exact dtype match on static `'a Tensor.t` binary ops (explicit `cast`); provide NEP-50 promotion on `DynTensor`. Propagate IEEE-754 `NaN`/`Inf` in elementwise ops and `min`/`max`, ignore `NaN` in `nan*` reductions, and fail fast with `TensorError {code = NonFiniteInput, ...}` before iterative LAPACK routines. Use one structured `exception TensorError of {code : error_code, message : string}`.
- **D11 (`RuneOnly` Policy, 4-Oracle `tensorconf`, 16 MiB Bomb Proof & External Counterpart Docs):** Mark `lib/tensor`, `lib/tensor/io`, and `examples/tensor/*` as `RuneOnly` (`libhosts.sml` untouched). Document external library equivalents (`NumPy`, `SciPy`, `BLAS`, `LAPACK`, `Julia`, `PARI/GP`, `Eigen`) in every signature and in a parity matrix below. Mandate QuickCheck algebraic laws, LAPACK backward-error residual checks, a 16 MiB capped-heap bomb proof (`tests/runner/tensor-bomb-bound.sml`), and a 4-oracle `bin/rune-external tensorconf` runner against NumPy/SciPy, direct C `libblas`+`liblapack`, PARI/GP + SymPy, and `mpmath` / `lib/realinf`.

---

## Dependency Graph (Strictly Acyclic)

```mermaid
flowchart TD
    basis["lib/basis (RealVector, Word8Vector, IntInf, Real32, Compiler)"]
    binary["lib/binary"]
    collections["lib/collections"]
    rational["lib/rational"]
    random["lib/random"]
    pretty["lib/pretty"]
    io["lib/io"]

    tensor["lib/tensor (11 modules, Pure SML, RuneOnly)"]
    math["lib/math (LinAlg delegates to lib/tensor)"]
    realinf["lib/realinf"]
    image["lib/image"]
    audio["lib/audio"]
    relation["lib/relation"]
    zip["lib/zip"]
    json["lib/json"]

    tensor_io["lib/tensor/io (3 modules: Npz, Safetensors, Bridge)"]

    future_blas["Future: lib/tensor/blas (OpenBLAS/BLIS/LAPACK FFI)"]
    future_sci["Future: lib/fft, lib/sparse, lib/stats, lib/autograd, lib/ml, lib/nn, lib/cv, lib/hdf5, pari.md, lib/symbolic"]

    basis --> binary & collections & rational & random & pretty
    binary --> io
    binary & collections & rational & random & pretty & io --> tensor
    tensor --> math
    math --> audio
    tensor & zip & json & image & audio & relation & realinf --> tensor_io
    tensor -.-> future_blas
    tensor -.-> future_sci
```

---

## Mathematical, Numerical & Algorithmic Specifications

### 1. Strided Indexing, Offset Invariants & Overflow Safety

A tensor view of rank $r = \operatorname{length}(\text{shape}) \ge 0$ consists of:

- $\text{shape} = [d_0, d_1, \dots, d_{r-1}]$ with $d_i \ge 0$ for all $i$.
- $\text{strides} = [s_0, s_1, \dots, s_{r-1}]$ in **element units** (not bytes; byte offsets are computed only at the storage boundary by multiplying by `itemSize` for `SBytes` or by `2` for `C128` in `SReal64`).
- $\text{offset} \ge 0$ in element units into the underlying backing store of logical element capacity $N_{\text{cap}}$.
- Logical element count $N = \prod_{i=0}^{r-1} d_i$ (with the empty product $N = 1$ for 0-D scalars $\text{shape} = []$, and $N = 0$ if any $d_i = 0$).

**Bounds-Coverage Invariant (Negative & Zero Strides):**
Whenever $N > 0$, every valid multi-index $(i_0, \dots, i_{r-1})$ with $0 \le i_k < d_k$ maps to linear element index:
$$\text{idx}(i_0, \dots, i_{r-1}) = \text{offset} + \sum_{k=0}^{r-1} i_k \cdot s_k$$
The exact minimum and maximum touched indices are computed in $O(r)$ via `IntInf` (preventing 63-bit overflow):
$$\text{minIdx} = \text{offset} + \sum_{k : s_k < 0} (d_k - 1) \cdot s_k, \qquad \text{maxIdx} = \text{offset} + \sum_{k : s_k > 0} (d_k - 1) \cdot s_k$$
Every view constructor (`fromStrided`, `slice`, `flip`, `asStrided`, `unfold`) MUST validate $0 \le \text{minIdx}$ and $\text{maxIdx} < N_{\text{cap}}$ in `IntInf` before constructing the handle. When $N = 0$ (zero-size tensor), no elements are ever touched and $\text{offset} \ge 0$ suffices.

**Layout Classification:**
- **C-contiguous (row-major):** true if $N \le 1$, or for every axis $k$ with $d_k > 1$, $s_k = \prod_{j > k} d_j$ (axes with $d_k = 1$ are stride-irrelevant, matching NumPy 1.12+ / Array API semantics).
- **F-contiguous (column-major):** true if $N \le 1$, or for every axis $k$ with $d_k > 1$, $s_k = \prod_{j < k} d_j$.
- **Zero-copy `reshape`:** succeeds in $O(r)$ without copying whenever the merged non-singleton contiguous blocks of the source strides can represent the target shape (the standard NumPy `PyArray_AttemptNoCopyReshape` algorithm); otherwise materializes a C-contiguous copy first.

**Broadcasting Rules (NumPy Array API):**
Given shapes $A = [a_0, \dots, a_{m-1}]$ and $B = [b_0, \dots, b_{n-1}]$, left-pad the shorter shape with `1`s to length $r = \max(m, n)$. For each axis $k$:
- If $a_k = b_k$, output dim is $a_k$.
- Else if $a_k = 1$, output dim is $b_k$ and $A$'s broadcast stride along axis $k$ is set to `0`.
- Else if $b_k = 1$, output dim is $a_k$ and $B$'s broadcast stride along axis $k$ is set to `0`.
- Otherwise raise `TensorError {code = BroadcastError, ...}`.

**Iteration Strategy (Fast-Path Hierarchy):**
All elementwise, reduction, and copy loops follow a 3-tier dispatch:
1. **1-D Contiguous Flat Loop:** when operands are C-contiguous (or identical-stride contiguous) and share `SReal64`, iterate directly over `RealVector.sub`/`RealArray.update` with a single integer induction variable (zero coordinate-odometer overhead).
2. **Coalesced Inner-Loop Strided Iterator:** before iterating, drop size-1 axes, merge adjacent contiguous axes ($s_k = d_{k+1} s_{k+1}$), sort outer axes by ascending $|s_k|$ for cache locality (NumPy `NpyIter` axis coalescing), and run a tight inner loop along the innermost stride.
3. **Scalar / Zero-Size Fast-Path:** 0-D scalars run directly without loops; zero-size tensors validate shapes/dtypes and return immediately without touching backing storage.

### 2. IEEE-754 Half Precision (`Float16` and `BFloat16`)

Both 16-bit formats are implemented in pure SML bit arithmetic (zero external dependency) with exact IEEE-754 **round-to-nearest-ties-to-even (RNE)**:

- **`Float16` (IEEE 754-2008 binary16):** 1 sign bit, 5 exponent bits (bias 15), 10 explicit fraction bits.
  - Subnormals: $e = 0, m \ne 0 \implies (-1)^s \cdot 2^{-14} \cdot (m / 1024)$, min positive subnormal $2^{-24} \approx 5.960464477539063 \times 10^{-8}$.
  - Normals: $1 \le e \le 30 \implies (-1)^s \cdot 2^{e-15} \cdot (1 + m/1024)$, max finite $65504.0$.
  - Inf/NaN: $e = 31, m = 0 \implies \pm\infty$; $e = 31, m \ne 0 \implies \text{NaN}$ (quiet bit `0x0200` preserved on quiet NaN canonicalization).
  - Double-rounding-free conversion: `fromReal` converts IEEE binary64 directly to binary16 in a single RNE step (extracting sign/exp/52-bit mantissa via `BinaryFloat.encodeF64` and sticky-bit rounding) rather than `f64 -> f32 -> f16`.
- **`BFloat16` (Brain Floating Point 16):** 1 sign bit, 8 exponent bits (bias 127), 7 explicit fraction bits (exact upper 16 bits of IEEE binary32 with RNE rounding of the lower 16 bits, including single-step sticky-bit rounding from `real` binary64 to avoid double-rounding).
- Arithmetic on `F16`/`BF16` tensors promotes elementwise operations internally to `F32`/`F64` and rounds results back to `F16`/`BF16` via RNE (matching NumPy/PyTorch/CPU reference semantics).

### 3. Pairwise & Compensated Reductions and Numerically Stable ML Helpers

- **Pairwise Summation (Higham 1993):** Float reductions (`sum`, `mean`, `var`, `std`, `norm`, `dot`, `cumsum`) use block-size $B = 128$ recursive pairwise summation (error bound $O(\varepsilon \log_2 N)$ instead of naive $O(N\varepsilon)$, matching NumPy's `pairwise_sum`), with optional Neumaier/Kahan compensation for `cumsum` and `dot` on ill-conditioned inputs.
- **Two-Pass / Welford Variance:** `var` and `std` compute mean $\bar{x}$ via pairwise sum followed by pairwise sum of $(x_i - \bar{x})^2$ with configurable `ddof : int` (default `0` like NumPy; `1` for unbiased sample variance), avoiding catastrophic cancellation on shifted distributions.
- **Overflow-Safe Norms (`nrm2`, `norm`):** Scaled Blue/Hammarling sum-of-squares ($s = \max_i |x_i|$, computing $s \sqrt{\sum (x_i/s)^2}$) so vectors near $10^{200}$ or $10^{-200}$ never spuriously overflow or underflow.
- **Numerically Stable `logsumexp` / `softmax` / `logSoftmax`:** Shift along the reduction axis by $m = \max_i x_i$ (handling $-\infty$ slices cleanly so all-$-\infty$ yields $-\infty$ for `logsumexp` rather than `NaN`):
  $$\operatorname{logsumexp}(x) = m + \ln \sum_i e^{x_i - m}, \qquad \operatorname{logSoftmax}(x)_j = (x_j - m) - \operatorname{logsumexp}(x - m)$$
- **`im2col` / `col2im` / `unfold`:** Sliding-window `unfold` constructs an $O(1)$ zero-copy strided view over arbitrary axes (validated via `asStrided` bounds); `im2col` / `col2im` pack/unpack 1D/2D/ND convolution patches with stride, dilation, and padding into 2-D matrices directly consumable by `Blas.gemm`.

### 4. Pure-SML Cache-Blocked BLAS Levels 1–3 (`Blas`)

To deliver strong pure-SML throughput on Rune's register VM / Tier-2 JIT while keeping zero runtime/ISA changes (`D6`):

- **Unboxed Flat Fast-Paths:** For `F64` (`SReal64`) and `C128` (interleaved `SReal64` pairs), BLAS operates directly on raw `RealArray.array` / `RealVector.vector` slices without allocating per-element tuples or coordinate arrays.
- **Cache- & Register-Blocked GEMM (`dgemm`, `sgemm`, `zgemm`, `cgemm`):**
  - Follows the GotoBLAS / BLIS 3-level tiling structure adapted for SML/JIT:
    - Outer panel blocking ($M_C = 64$, $K_C = 64$, $N_C = 64$) copying active $A$ and $B$ micro-panels into contiguous scratch `RealArray.array` buffers (eliminating strided TLB misses and amortizing transpose cost for `Trans`/`ConjTrans`).
    - Inner $4 \times 4$ unrolled micro-kernel accumulating 16 scalar `real` locals in Tier-2 JIT XMM homes before writing back to $C$ once per $K_C$ panel!
    - Automatic threshold bypass: for tiny matrices ($M N K \le 512$), run a direct unblocked `ikj` loop with zero panel-copy allocation.
- **Level-3 Triangular & Symmetric Routines:** Blocked recursive / panel-based `trsm` (triangular solve), `trmm`, `syrk`/`herk`, `syr2k`/`her2k`, and `symm`/`hemm` all reduce bulk trailing updates to blocked `gemm`, inheriting both pure-SML micro-kernel speed and any future registered `BLAS_BACKEND` FFI accelerator automatically!
- **Pluggable Backend Dispatch (`BLAS_BACKEND`):**
  - Every Level-2/Level-3 entry point checks the active backend (thread/session cell overridden by `withBackend` or `registerBackend`). If `flops >= minFlops` and the backend provides the corresponding routine, dispatch copies/passes contiguous buffers to the backend; otherwise runs the pure-SML implementation.

### 5. Contraction Path Optimization (`Einsum`)

Given an Einstein summation specification with $K$ input operands $T_1, \dots, T_K$ (parsed from a NumPy subscript string or constructed via typed `Einsum.spec`):

1. **Parsing & Canonicalization:**
   - Supports explicit (`"bij,bjk->bik"`) and implicit (`"ij,jk"` → sorted unrepeated indices) forms, ellipsis `"..."` broadcasting across arbitrary leading/middle batch dimensions, Unicode/ASCII labels (`a-z`, `A-Z`), scalar outputs (`"ii->"`), traces (`"ii->"`), diagonals (`"ii->i"`), and repeated indices within a single operand.
   - Single-operand reductions/traces/diagonals/transposes are simplified first before pairwise contraction.
2. **Contraction Path Planners:**
   - **`Naive`:** Left-to-right pairwise contraction.
   - **`Greedy` (`opt_einsum` greedy heuristic):** Repeatedly contracts the pair $(A, B)$ minimizing $\text{cost}(A, B) = \text{size}(\text{out}) - \text{size}(A) - \text{size}(B)$ (tie-breaking by minimum FLOPs), preferring inner/Hadamard contractions over outer products. Handles $K \gg 15$ operands in $O(K^2)$ time.
   - **`Optimal` (Dynamic Programming over Bitmasks):** Exact FLOP-optimal (or peak-memory-bounded) binary contraction tree over subsets $S \subseteq \{0, \dots, K-1\}$ for $K \le 14$ (falling back automatically to `Greedy` for $K > 14$, or bounded branch-and-bound). Inspectable via `Einsum.plan` returning contraction order, estimated FLOPs, and peak intermediate size!
3. **Lowering Each Binary Contraction to `Blas.gemm`:**
   - Partition indices of $(A, B) \to C$ into four disjoint groups:
     - **Batch indices** $B_{\text{idx}}$ (present in $A$, $B$, and $C$)
     - **Contracted indices** $K_{\text{idx}}$ (present in $A$ and $B$, absent from $C$)
     - **Free-left indices** $M_{\text{idx}}$ (present in $A$ and $C$ only)
     - **Free-right indices** $N_{\text{idx}}$ (present in $B$ and $C$ only)
   - Permute + reshape $A$ to $[|B_{\text{idx}}|, |M_{\text{idx}}|, |K_{\text{idx}}|]$ and $B$ to $[|B_{\text{idx}}|, |K_{\text{idx}}|, |N_{\text{idx}}|]$, invoke batched `Blas.bmm` (or `Blas.gemm` when $|B_{\text{idx}}| = 1$), and reshape/permute to $C$'s output index order.

### 6. Pure-SML Full LAPACK & Matrix Functions (`Lapack`)

Every LAPACK routine validates finiteness up front (`NonFiniteInput` on any NaN/Inf, `D10`), handles empty/0-size matrices per LAPACK/NumPy conventions, works over `F64`, `F32`, `C128`, and `C64` (computing `F32`/`C64` either natively or with well-documented precision guarantees and rounding to target dtype), and supports batched 3D+ leading batch dimensions `[..., M, N]`:

- **Direct Factorizations & Solvers:**
  - **LU (`getrf`/`getrs`/`getri`/`gesv`):** Blocked right-looking partial-pivoted LU (block size $nb = 32$) updating trailing panels via `Blas.trsm` + `Blas.gemm`. `slogdet` accumulates $\sum \ln |U_{ii}|$ and permutation sign/phase without overflow.
  - **Cholesky (`potrf`/`potrs`/`potri`/`posv`):** Blocked upper/lower Cholesky ($A = LL^H$ or $U^H U$) via `Blas.trsm` + `Blas.syrk`/`herk`. Raises `NotPositiveDefinite` on non-positive pivot.
  - **Symmetric / Hermitian Indefinite (`sytrf`/`hetrf`):** Bunch-Kaufman partial pivoting $P A P^H = L D L^H$ with $1 \times 1$ and $2 \times 2$ diagonal blocks ($\alpha = (1 + \sqrt{17})/8$).
  - **Tridiagonal & Banded (`gtsv`, `ptsv`, `gbtrf`, `gbtrs`):** Partial-pivoted $O(n)$ tridiagonal solver (subsuming `LinAlg.solveTridiagonal`), SPD tridiagonal $LDL^T$ (`ptsv`), and general $kl$-subdiagonal / $ku$-superdiagonal banded LU (`gbtrf`/`gbtrs`).
  - **Orthogonal Factorizations (`geqrf`, `orgqr`/`ungqr`, `geqp3`, `gelqf`, `gerqf`):** Blocked WY-representation Householder QR ($Q = I - V T V^H$, applying trailing block reflectors via `Blas.gemm`), column-pivoted QR (`geqp3`, Businger-Golub with downdated column norms + exact recomputation guard against cancellation), plus LQ and RQ factorizations.
- **SVD & Least Squares:**
  - **SVD (`gesvd` / `svd` / `svdvals`):**
    1. Tall/wide preprocessing: if $m \ge 1.6 n$ (or $n \ge 1.6 m$), first compute thin QR (or LQ) so bidiagonalization runs on the small $n \times n$ factor (Chan's R-SVD).
    2. Householder bidiagonalization $A = U_B B V_B^H$ (real bidiagonal $B$ even for complex $A$, by absorbing complex phases into $U_B, V_B$).
    3. Implicit zero-shift Golub-Kahan-Demmel-Kahan QR iteration with Wilkinson shifts and aggressive deflation ($|e_i| \le \varepsilon (|d_i| + |d_{i+1}|)$), ensuring high relative accuracy on tiny singular values.
    4. Optional **one-sided Jacobi SVD** mode (Demmel-Veselić) for maximally accurate small singular values on small-to-medium matrices, and automatic singular-value descending sort with sign canonicalization.
  - **Least Squares (`lstsq` / `gels` / `gelsd`):** Full-rank QR fast-path (`gels`) and rank-deficient minimum-norm SVD solver (`gelsd`) with configurable `rcond` (default $\max(m, n) \cdot \varepsilon$), returning `{solution, residuals, rank, singularValues}`.
- **Symmetric / Hermitian & Generalized Symmetric Eigensolvers:**
  - **Standard (`eigh`/`eigvalsh`/`syev`/`heev`):** Householder tridiagonalization $A = Q T Q^H$ (real symmetric tridiagonal $T$ for both real symmetric and complex Hermitian $A$) followed by implicit QL/QR iteration with Wilkinson shift (ascending eigenvalues, orthonormal eigenvectors, backward residual $\|AQ - Q\Lambda\|_F / (\|A\|_F \varepsilon) = O(1)$).
  - **Generalized Symmetric/Hermitian (`eighGen`/`sygv`/`hegv`):** Supports all three LAPACK `itype` problems ($Ax = \lambda Bx$, $ABx = \lambda x$, $BAx = \lambda x$) for SPD $B$ via Cholesky reduction $B = L L^H$ to standard symmetric problem $L^{-1} A L^{-H} y = \lambda y$ and triangular back-transform.
- **General Non-Symmetric Schur & EVD (`gees`, `geev`):**
  - Balance matrix $A$ via Osborne/Parlett-Reinsch diagonal similarity scaling (`gebal`) to reduce condition numbers.
  - Householder upper Hessenberg reduction $A = Q H Q^H$.
  - **Real Schur (`dgees`/`sgees`):** Francis double-shift implicit QR algorithm with exceptional Wilkinson/ad-hoc shifts after stagnation every 10 iterations, yielding quasi-upper-triangular $T$ ($1 \times 1$ real blocks and standardized $2 \times 2$ complex-conjugate blocks via `dlanv2`) and orthogonal $Q$ ($A = Q T Q^T$).
  - **Complex Schur (`zgees`/`cgees`):** Single-shift implicit QR yielding upper-triangular $T$ and unitary $Q$ ($A = Q T Q^H$).
  - **Eigenvectors (`geev`):** Back-substitution on Schur form (`trevc`) + inverse balancing (`gebak`) + unit-2-norm normalization with largest-magnitude component real and positive. Returns complex eigenvalues/eigenvectors for real non-symmetric inputs!
- **Generalized Non-Symmetric Schur/QZ & Generalized EVD (`gges`, `ggev`):**
  - **Moler-Stewart QZ Algorithm (`gges`):**
    1. Orthogonal reduction of pencil $(A, B)$ to **Hessenberg-Triangular** form ($Q^H A Z = H$, $Q^H B Z = T$): QR-factor $B$, apply $Q^H$ to $A$, then chase subdiagonal entries of $A$ with Givens rotations while restoring upper-triangularity of $B$ from the right.
    2. Implicit double-shift QZ iteration (real) / single-shift QZ iteration (complex) with deflation checks for infinite eigenvalues ($\beta_i = 0$ when $T_{ii} = 0$) and zero eigenvalues ($\alpha_i = 0$), yielding generalized Schur form $(S, T, Q, Z)$ with $A = Q S Z^H$ and $B = Q T Z^H$.
  - **Generalized EVD (`ggev`):** Returns generalized eigenvalue pairs $(\alpha, \beta)$ (representing $\lambda_i = \alpha_i / \beta_i$, safely preserving infinite and $0/0$ singular-pencil eigenvalues without division overflow) plus right (and optional left) eigenvectors via generalized triangular back-substitution (`tgevc`).
- **Matrix Functions & Equations:**
  - **`expm`:** Higham (2005 / 2009) scaling-and-squaring with diagonal Padé approximants of degrees $m \in \{3, 5, 7, 9, 13\}$ selected by $\|A\|_1$ thresholds $\theta_m$.
  - **`sqrtm`:** Deadman-Higham-Ralha / Björck-Hammarling blocked Schur method ($A = Q T Q^H$, solving $U^2 = T$ column-by-column on the triangular/quasi-triangular Schur factor, returning principal square root; upgrades real matrices with negative real eigenvalues cleanly to complex or via `sqrtmComplex`).
  - **`logm`:** Inverse scaling-and-squaring with Schur decomposition (`sqrtm` repeated until $\|T - I\|_1 \le \theta$, then diagonal Padé / Gauss-Legendre approximant for $\ln(I + X)$).
  - **`matrixPower`:** Binary exponentiation for $k \ge 0$, LU inverse + binary exponentiation for $k < 0$.
  - **`polar`:** Higham scaled Newton-Schulz / SVD polar decomposition $A = U P$ ($U$ unitary/orthogonal, $P$ Hermitian PSD).
  - **`sylvester` (`trsyl`) & `lyapunov`:** Bartels-Stewart algorithm reducing $AX + XB = C$ (and continuous $AX + XA^H = Q$ / discrete $AXA^H - X + Q = 0$ Lyapunov) via Schur decomposition to a triangular Sylvester system solved by back-substitution.

### 7. Exact Field & Integer Matrix Algebra (`ExactLinAlg`)

Designed as Layer 1 exact linear algebra serving `pari.md`, `lib/symbolic`, `lib/logic`, and Diophantine/lattice algorithms:

- **Exact Field Operations (over `Rational.t` and any `Dtype.field`):**
  - **Gauss-Jordan `rref`:** Returns `{rref, pivots, rank, transform}` (pivot column indices + optional invertible transformation matrix $E$ with $EA = R$).
  - **Exact `lu`, `det`, `inv`, `solve`, `solveAll`:** Complete solution set $\{x_p + \sum c_i v_i\}$ (particular solution + basis of nullspace) for consistent underdetermined systems.
  - **`nullspace` & `colspace`:** Exact rational/field basis vectors of $\ker(A)$ and $\operatorname{im}(A)$.
  - **`charPoly`:** Exact characteristic polynomial $\det(\lambda I - A) = \sum_{k=0}^n c_k \lambda^k$ computed via Berkowitz's division-free algorithm (works over **any commutative ring**, including `IntInf` and `Rational`!) or Hessenberg similarity over fields.
  - **Fraction-Free Bareiss (`bareissDet`, `bareissSolve`):** Exact integer determinant and $Ax = b$ solver over `IntInf` with $O(n^3)$ operations and controlled intermediate coefficient growth.
- **Exact Integer Normal Forms over `IntInf`:**
  - **Hermite Normal Form (`hnf`, `hnfWithTransform`):**
    - Supports both **Row HNF** ($U A = H$, $U \in GL_m(\mathbb{Z})$) and **Column HNF** ($A U = H$, $U \in GL_n(\mathbb{Z})$, matching PARI/GP's `mathnf` convention!).
    - Canonical uniqueness definition (documented verbatim and verified against PARI/GP `mathnf` and SymPy): for Row HNF of $m \times n$ $A$ of rank $r$, the first $r$ rows are nonzero with strictly increasing pivot columns $j_1 < j_2 < \dots < j_r$, each pivot $H_{i, j_i} > 0$, and every entry strictly above a pivot satisfies $0 \le H_{k, j_i} < H_{i, j_i}$ for $k < i$ (and symmetrically for Column HNF: upper-triangular with positive pivots and $0 \le H_{i, k} < H_{i, j}$ to the left of each pivot).
    - **Coefficient-Explosion Mitigation:** Uses **Kannan-Bachem / Iliopoulos / Havas-Majewski-Matthews** pivoting with LLL-style or minimum-Euclidean-norm row combination and optional **modular determinant-bound reduction** (Domich-Kannan-Trotter when full-rank $\det$ is known) so unimodular transforms $U$ stay compact instead of blowing up exponentially!
  - **Smith Normal Form (`snf`, `snfWithTransforms`):**
    - Computes diagonal $S = \operatorname{diag}(d_1, d_2, \dots, d_r, 0, \dots, 0)$ with $d_i > 0$ and $d_1 \mid d_2 \mid \dots \mid d_r$, together with unimodular $U \in GL_m(\mathbb{Z})$ and $V \in GL_n(\mathbb{Z})$ satisfying $U A V = S$ and $|\det U| = |\det V| = 1$.
    - Uses Kannan-Bachem / Havas-Majewski minimum-entry pivot selection and alternating row/column GCD elimination with periodic HNF intermediate reduction to bound intermediate `IntInf` bit-lengths.
    - Verified via both **algebraic certificates** ($UAV = S$, $U \cdot U^{-1} = I$, $V \cdot V^{-1} = I$, $d_i > 0$, $d_i \mid d_{i+1}$) AND differential comparison against **PARI/GP `matsnf`** and **SymPy `smith_normal_form`**!
  - **Integer Kernel & Saturation (`intKernel`, `saturate`):** Computes an integral $\mathbb{Z}$-basis of $\{x \in \mathbb{Z}^n : Ax = 0\}$ directly from the unimodular Column HNF transform, and saturates a lattice basis $B$ to $(\mathbb{Q} B) \cap \mathbb{Z}^n$ via dual HNF.

### 8. Serialization Formats (`.npy`, `.npz`, `.safetensors`) & Bomb Hardening

- **NumPy `.npy` v1.0 / v2.0 / v3.0 (`TensorNpy` in `lib/tensor`):**
  - Magic `\x93NUMPY`, version `(1, 0)` (2-byte LE header len, ASCII), `(2, 0)` (4-byte LE header len, ASCII), `(3, 0)` (4-byte LE header len, UTF-8).
  - Strict recursive-descent Python-literal header dictionary parser accepting `{'descr': ..., 'fortran_order': ..., 'shape': (...)}` (rejecting arbitrary code or malformed tuples; zero `eval`).
  - Supports all 15 unboxed dtypes (`<f8`, `>f8`, `<f4`, `>f4`, `<f2`, `>f2`, `<c16`, `>c16`, `<c8`, `>c8`, `<i8`..`<i1`, `<u8`..`<u1`, `|b1`) plus `ml_dtypes` / standard `'V2'`/`'<b2'` convention option for `BF16` where explicit, automatic byte-swapping on big-endian `>` descriptors, and C-order vs. Fortran-order preservation.
  - $O(1)$ `inspectHeader` reads only the header without allocating the data payload.
- **NumPy `.npz` (`TensorNpz` in `lib/tensor/io`):**
  - Standard ZIP archive (via `lib/zip`) of `<name>.npy` entries (Store or Deflate), enforcing cumulative element/byte/entry `limits` before decompressing each member.
- **HuggingFace `.safetensors` (`TensorSafetensors` in `lib/tensor/io`):**
  - 8-byte LE unsigned `header_size`, UTF-8 JSON header (via `lib/json`) mapping tensor names to `{"dtype", "shape", "data_offsets": [start, end]}` plus optional `"__metadata__"`.
  - Enforces full Safetensors specification safety invariants: `header_size <= maxHeaderBytes`, every `data_offsets` satisfies $0 \le \text{start} \le \text{end} \le \text{payloadLen}$, exact match $\text{end} - \text{start} = \prod(\text{shape}) \times \text{itemSize}$ (checked in `IntInf`), **no overlapping tensor byte spans**, **no unindexed holes** (strict mode), and supports `F64`, `F32`, `F16`, `BF16`, `I64`, `I32`, `I16`, `I8`, `U64`, `U32`, `U16`, `U8`, `BOOL` (including native `BF16` and `F16` round-trips!).
- **16 MiB Fixed-Heap Bomb Proof (`tests/runner/tensor-bomb-bound.sml`):**
  - All parsers validate `limits` (`maxRank`, `maxElements`, `maxBytes`, `maxHeaderBytes`, `maxEntries`) using `IntInf` **before** any buffer allocation, rejecting shape-overflow bombs (`(1000000000, 1000000000)`), negative dimensions, absurd `.npy` header lengths, ZIP-bomb `.npz` entries, overlapping/OOB `.safetensors` offsets, and truncated payloads inside a strict 16 MiB capped heap (`runevm --heap 16M`).

---

## Library Layout & SML '97 Public Signature Blueprints

All signatures below follow `docs/doc-comments.md` ("Documented in full", `Area: Mathematics, time, and finance`) and `docs/plans/math/math.md` (documenting external library counterparts). Every structure is sealed opaquely (`:>`) or transparently (`:`) as noted so internal storage invariants and unboxed fast-paths remain protected.

### `lib/tensor/library.build` (`11` Sealed `RuneOnly` Demand-Loaded Modules)

```sml
(* N-dimensional strided unboxed and exact/boxed tensors, NumPy Array API core,
   Einsum contraction optimizer, pure-SML BLAS Levels 1-3 and full LAPACK with
   pluggable backend hooks, exact field and IntInf HNF/SNF linear algebra,
   NumPy .npy v1-v3 codec, and REPL pretty-printing (docs/plans/lib/tensor.md). *)
requires binary collections rational random pretty io end
exports (signature TENSOR_ERROR, structure TensorError,
         signature TENSOR_DTYPE, structure TensorDtype,
         signature TENSOR, structure Tensor,
         signature DYN_TENSOR, structure DynTensor,
         signature BLAS, structure Blas,
         signature LAPACK, structure Lapack,
         signature EXACT_LIN_ALG, structure ExactLinAlg,
         signature EINSUM, structure Einsum,
         signature TENSOR_NPY, structure TensorNpy,
         signature TENSOR_PRETTY, structure TensorPretty,
         signature TENSOR_REPL, structure TensorRepl)
annotate "demand" in
  tensor_error_sig.sml
  tensor_error.sml
  tensor_float16.sml
  tensor_dtype_sig.sml
  tensor_dtype.sml
  tensor_storage.sml
  tensor_sig.sml
  tensor.sml
  dyn_tensor_sig.sml
  dyn_tensor.sml
  blas_sig.sml
  blas.sml
  einsum_sig.sml
  einsum.sml
  lapack_core.sml
  lapack_spectral.sml
  lapack_qz.sml
  lapack_func.sml
  lapack_sig.sml
  lapack.sml
  exact_linalg_sig.sml
  exact_linalg.sml
  tensor_npy_sig.sml
  tensor_npy.sml
  tensor_pretty_sig.sml
  tensor_pretty.sml
  tensor_repl_sig.sml
  tensor_repl.sml
end
```

*(Internal helper modules `tensor_float16.sml`, `tensor_storage.sml`, `lapack_core.sml`, `lapack_spectral.sml`, `lapack_qz.sml`, `lapack_func.sml` are unexported so `make docs` sees only the 11 public signature/structure pairs.)*

#### 1. `TENSOR_ERROR` (`lib/tensor/tensor_error_sig.sml`)

```sml
(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/tensor` and `lib/tensor/io`.

   Area: Mathematics, time, and finance *)
signature TENSOR_ERROR =
sig
  datatype error_code =
      InvalidShape
    | InvalidStride
    | InvalidAxis
    | ShapeMismatch
    | BroadcastError
    | DtypeMismatch
    | UnsupportedDtype
    | OutOfBounds
    | NonContiguous
    | NonFiniteInput
    | SingularMatrix
    | NotPositiveDefinite
    | NotSymmetric
    | ConvergenceFailure
    | InvalidEinsum
    | InvalidFormat
    | LimitExceeded
    | BackendFailure

  type info = {code : error_code, message : string}

  exception TensorError of info

  (* Pre-allocation resource bounds for untrusted `.npy`/`.npz`/`.safetensors`
     and `asStrided` / `einsum` operations. *)
  type limits = {
    maxRank : int,
    maxElements : IntInf.int,
    maxBytes : IntInf.int,
    maxHeaderBytes : int,
    maxEntries : int,
    maxEinsumOperands : int,
    maxLapackIter : int
  }

  val defaultLimits : limits
  val codeToString : error_code -> string
  val format : info -> string
  val fail : error_code * string -> 'a
end
```

#### 2. `TENSOR_DTYPE` (`lib/tensor/tensor_dtype_sig.sml`)

```sml
(* Static dtype witnesses, IEEE binary16 (`Float16`) and bfloat16 (`BFloat16`)
   scalars, complex scalar aliases (`complex128` definitionally equal to
   `Complex.t`), open boxed algebraic traits, and NEP-50 promotion rules.

   External equivalents: NumPy `numpy.dtype`, PyTorch `torch.dtype`,
   Julia element types (`Float64`, `Float32`, `Float16`, `ComplexF64`, `BigInt`, `Rational`).

   Area: Mathematics, time, and finance *)
signature TENSOR_DTYPE =
sig
  (* Exact IEEE 754-2008 binary16 (1 sign, 5 exp, 10 frac) with RNE rounding. *)
  structure Float16 :
  sig
    eqtype t
    val zero : t
    val one : t
    val fromBits : Word16.word -> t
    val toBits : t -> Word16.word
    val fromReal : real -> t
    val toReal : t -> real
    val fromReal32 : Real32.real -> t
    val toReal32 : t -> Real32.real
    val isNan : t -> bool
    val isFinite : t -> bool
    val toString : t -> string
  end

  (* Brain floating point 16 (1 sign, 8 exp, 7 frac) with single-step RNE rounding. *)
  structure BFloat16 :
  sig
    eqtype t
    val zero : t
    val one : t
    val fromBits : Word16.word -> t
    val toBits : t -> Word16.word
    val fromReal : real -> t
    val toReal : t -> real
    val fromReal32 : Real32.real -> t
    val toReal32 : t -> Real32.real
    val isNan : t -> bool
    val isFinite : t -> bool
    val toString : t -> string
  end

  (* Definitionally identical to `Complex.t` in `lib/math`. *)
  type complex128 = {re : real, im : real}

  (* Single-precision complex scalar (`2 x Real32.real`, matching BLAS `c*`). *)
  type complex64 = {re : Real32.real, im : Real32.real}

  (* Algebraic dictionaries for open boxed dtypes (`RealBall`, finite fields, symbolic). *)
  type 'a ring_ops = {
    zero : 'a,
    one : 'a,
    add : 'a * 'a -> 'a,
    sub : 'a * 'a -> 'a,
    mul : 'a * 'a -> 'a,
    neg : 'a -> 'a,
    eq : 'a * 'a -> bool,
    toString : 'a -> string
  }

  type 'a field_ops = {
    ring : 'a ring_ops,
    div : 'a * 'a -> 'a,
    inv : 'a -> 'a,
    isZero : 'a -> bool,
    abs : ('a -> real) option
  }

  type 'a ord_ops = {
    compare : 'a * 'a -> order,
    eq : 'a * 'a -> bool,
    toString : 'a -> string
  }

  type 'a custom_ops = {
    name : string,
    zero : 'a,
    ring : 'a ring_ops option,
    field : 'a field_ops option,
    ord : 'a ord_ops option,
    toString : 'a -> string
  }

  (* Canonical runtime dtype identifier (equality type; custom boxed dtypes
     carry generative integer prism IDs). *)
  datatype dtype_id =
      F64 | F32 | F16 | BF16
    | C128 | C64
    | I64 | I32 | I16 | I8
    | U64 | U32 | U16 | U8
    | Bool
    | IntInf
    | Rational
    | Boxed of {id : int, name : string}

  (* Typed element witness linking static SML type `'a` to unboxed or boxed storage. *)
  type 'a dtype

  (* ---- Built-In Hardware & Exact Witnesses ---- *)
  val f64 : real dtype
  val f32 : Real32.real dtype
  val f16 : Float16.t dtype
  val bf16 : BFloat16.t dtype
  val c128 : complex128 dtype
  val c64 : complex64 dtype
  val i64 : Int64.int dtype
  val i32 : Int32.int dtype
  val i16 : Int16.int dtype
  val i8 : Int8.int dtype
  val u64 : Word64.word dtype
  val u32 : Word32.word dtype
  val u16 : Word16.word dtype
  val u8 : Word8.word dtype
  val bool : bool dtype
  val intInf : IntInf.int dtype
  val rational : Rational.t dtype

  (* ---- Open Boxed / Algebraic Witnesses (Generative Prism IDs) ---- *)
  val boxed : 'a custom_ops -> 'a dtype
  val ring : string * 'a ring_ops -> 'a dtype
  val field : string * 'a field_ops -> 'a dtype

  (* ---- Metadata, Queries & NEP-50 Promotion ---- *)
  val id : 'a dtype -> dtype_id
  val name : 'a dtype -> string
  val idName : dtype_id -> string
  val itemSize : dtype_id -> int option   (* `SOME bytes` for unboxed, `NONE` for boxed *)
  val isFloat : dtype_id -> bool
  val isComplex : dtype_id -> bool
  val isSignedInt : dtype_id -> bool
  val isUnsignedInt : dtype_id -> bool
  val isInt : dtype_id -> bool
  val isBool : dtype_id -> bool
  val isExact : dtype_id -> bool          (* `IntInf`, `Rational`, or exact boxed *)
  val isUnboxed : dtype_id -> bool
  val ringOps : 'a dtype -> 'a ring_ops option
  val fieldOps : 'a dtype -> 'a field_ops option
  val ordOps : 'a dtype -> 'a ord_ops option
  val zeroOf : 'a dtype -> 'a
  val formatElem : 'a dtype -> 'a -> string
  val promoteId : dtype_id * dtype_id -> dtype_id option
  val canSafeCast : dtype_id * dtype_id -> bool
end
```

#### 3. `TENSOR` (`lib/tensor/tensor_sig.sml`)

```sml
(* Immutable N-dimensional strided unboxed/boxed tensors (`'a t`), explicit
   mutable tensor buffers (`'a Mut.t`), NumPy Array API indexing/broadcasting,
   elementwise ufuncs, pairwise-compensated reductions, sorting, random
   initializers, and shared numerical/ML helpers.

   External equivalents: NumPy `ndarray`, PyTorch `torch.Tensor`,
   Julia `AbstractArray`/`Array`, Rust `ndarray::ArrayBase`.

   Area: Mathematics, time, and finance *)
signature TENSOR =
sig
  (* Immutable strided N-D tensor of element type `'a`. *)
  type 'a t
  type 'a tensor = 'a t

  (* Convenience aliases for common numerical tensor types. *)
  type f64 = real t
  type f32 = Real32.real t
  type f16 = TensorDtype.Float16.t t
  type bf16 = TensorDtype.BFloat16.t t
  type c128 = TensorDtype.complex128 t
  type c64 = TensorDtype.complex64 t
  type i64 = Int64.int t
  type i32 = Int32.int t
  type u8 = Word8.word t
  type mask = bool t
  type z_t = IntInf.int t
  type q_t = Rational.t t

  datatype order = COrder | FOrder

  (* Basic strided slice descriptor along one axis (O(1) zero-copy). *)
  datatype slice_item =
      All
    | Idx of int
    | Range of {start : int option, stop : int option, step : int option}
    | NewAxis
    | Ellipsis

  datatype search_side = SearchLeft | SearchRight

  datatype norm_kind =
      NormL1 | NormL2 | NormInf | NormNegInf | NormFrobenius | NormLp of real

  (* ---- Explicit Mutable Tensor Handles (D3) ---- *)
  structure Mut :
  sig
    type 'a t

    val zeros : 'a TensorDtype.dtype -> int list -> 'a t
    val full : 'a TensorDtype.dtype -> int list * 'a -> 'a t
    val empty : 'a TensorDtype.dtype -> int list -> 'a t
    val thaw : 'a tensor -> 'a t                 (* Copies into owned contiguous mutable buffer *)
    val freeze : 'a t -> 'a tensor               (* Safe snapshot copy to immutable `'a Tensor.t` *)
    val withMut : 'a TensorDtype.dtype -> int list -> ('a t -> unit) -> 'a tensor
    val shape : 'a t -> int list
    val strides : 'a t -> int list
    val rank : 'a t -> int
    val size : 'a t -> int
    val dtype : 'a t -> 'a TensorDtype.dtype
    val get : 'a t * int list -> 'a
    val set : 'a t * int list * 'a -> unit
    val fill : 'a t * 'a -> unit
    val sliceView : 'a t * slice_item list -> 'a t      (* Shared mutable view *)
    val transposeView : 'a t * int list -> 'a t
    val copyInto : {src : 'a tensor, dst : 'a t} -> unit
    val addInto : {a : 'a tensor, b : 'a tensor, dst : 'a t} -> unit
    val mulInto : {a : 'a tensor, b : 'a tensor, dst : 'a t} -> unit
    val scaleInto : {alpha : 'a, x : 'a tensor, dst : 'a t} -> unit
  end

  (* ---- Metadata & Memory Layout Queries ---- *)
  val dtype : 'a t -> 'a TensorDtype.dtype
  val dtypeId : 'a t -> TensorDtype.dtype_id
  val shape : 'a t -> int list
  val shapeVec : 'a t -> int vector
  val strides : 'a t -> int list
  val rank : 'a t -> int
  val dim : 'a t * int -> int
  val size : 'a t -> int
  val offset : 'a t -> int
  val isScalar : 'a t -> bool
  val isEmpty : 'a t -> bool
  val isCContiguous : 'a t -> bool
  val isFContiguous : 'a t -> bool
  val isContiguous : 'a t -> bool
  val contiguous : 'a t -> 'a t                  (* O(1) if already C-contiguous *)
  val asOrder : order -> 'a t -> 'a t
  val copy : 'a t -> 'a t

  (* ---- Constructors & Zero-Copy Storage Bridges ---- *)
  val scalar : 'a TensorDtype.dtype -> 'a -> 'a t
  val zeros : 'a TensorDtype.dtype -> int list -> 'a t
  val zerosLike : 'a t -> 'a t
  val ones : 'a TensorDtype.dtype -> int list -> 'a t
  val onesLike : 'a t -> 'a t
  val full : 'a TensorDtype.dtype -> int list * 'a -> 'a t
  val fullLike : 'a t * 'a -> 'a t
  val fromList : 'a TensorDtype.dtype -> int list * 'a list -> 'a t
  val fromVector : 'a TensorDtype.dtype -> int list * 'a vector -> 'a t
  val fromRealVector : int list * RealVector.vector -> f64      (* O(1) zero-copy *)
  val toRealVector : f64 -> RealVector.vector                   (* O(1) if C-contiguous & offset 0 *)
  val fromBytes : 'a TensorDtype.dtype -> {shape : int list, order : order, bytes : Word8Vector.vector} -> 'a t
  val toCompactBytes : 'a t -> Word8Vector.vector               (* Packed LE bytes; error on boxed *)
  val tabulate : 'a TensorDtype.dtype -> int list * (int list -> 'a) -> 'a t
  val arange : {start : real, stop : real, step : real} -> f64
  val arangeInt : {start : int, stop : int, step : int} -> i64
  val linspace : {start : real, stop : real, num : int, endpoint : bool} -> f64
  val logspace : {start : real, stop : real, num : int, base : real, endpoint : bool} -> f64
  val eye : 'a TensorDtype.dtype -> {rows : int, cols : int, k : int} -> 'a t
  val identity : 'a TensorDtype.dtype -> int -> 'a t
  val diag : 'a t * int -> 'a t                  (* 1-D -> 2-D diag matrix, 2-D -> 1-D diagonal *)
  val meshgrid : {indexing : order} -> 'a t list -> 'a t list   (* COrder = "ij", FOrder = "xy" *)

  (* ---- Random & Neural-Network Initializers (via `lib/random`) ---- *)
  val randUniform : {low : real, high : real} -> int list -> Random.gen -> f64 * Random.gen
  val randNormal : {mean : real, std : real} -> int list -> Random.gen -> f64 * Random.gen
  val randInt : {low : int, high : int} -> int list -> Random.gen -> i64 * Random.gen
  val randPerm : int -> Random.gen -> i64 * Random.gen
  val xavierUniform : {fanIn : int, fanOut : int, gain : real} -> int list -> Random.gen -> f64 * Random.gen
  val xavierNormal : {fanIn : int, fanOut : int, gain : real} -> int list -> Random.gen -> f64 * Random.gen
  val kaimingUniform : {fanIn : int, negativeSlope : real} -> int list -> Random.gen -> f64 * Random.gen
  val kaimingNormal : {fanIn : int, negativeSlope : real} -> int list -> Random.gen -> f64 * Random.gen

  (* ---- Element Access & Extraction ---- *)
  val item : 'a t -> 'a                          (* Exact 0-D or size-1 scalar extraction *)
  val get : 'a t * int list -> 'a
  val toList : 'a t -> 'a list                   (* Flat C-order list *)
  val toVector : 'a t -> 'a vector               (* Flat C-order vector *)

  (* ---- O(1) Zero-Copy Views, Reshaping & Broadcasting ---- *)
  val reshape : 'a t * int list -> 'a t          (* Supports single `-1` inferred dimension *)
  val flatten : 'a t -> 'a t
  val ravel : 'a t -> 'a t
  val transpose : 'a t -> 'a t                   (* Reverses all axes *)
  val transpose2d : 'a t -> 'a t                 (* Swaps last two axes (`...ij -> ...ji`) *)
  val permute : 'a t * int list -> 'a t
  val swapAxes : 'a t * int * int -> 'a t
  val moveAxis : 'a t * int * int -> 'a t
  val squeeze : 'a t * int list option -> 'a t
  val unsqueeze : 'a t * int -> 'a t
  val broadcastShapes : int list * int list -> int list
  val broadcastTo : 'a t * int list -> 'a t
  val broadcastArrays : 'a t list -> 'a t list
  val slice : 'a t * slice_item list -> 'a t
  val flip : 'a t * int list -> 'a t             (* O(1) negative-stride view *)
  val diagonal : {offset : int, axis1 : int, axis2 : int} -> 'a t -> 'a t
  val asStrided : {shape : int list, strides : int list, offset : int} -> 'a t -> 'a t
  val unfold : {axis : int, size : int, step : int} -> 'a t -> 'a t

  (* ---- Structural Composition, Advanced Indexing & Convolution Patching ---- *)
  val concat : {axis : int} -> 'a t list -> 'a t
  val stack : {axis : int} -> 'a t list -> 'a t
  val vstack : 'a t list -> 'a t
  val hstack : 'a t list -> 'a t
  val split : {axis : int, sizes : int list} -> 'a t -> 'a t list
  val chunk : {axis : int, chunks : int} -> 'a t -> 'a t list
  val tile : 'a t * int list -> 'a t
  val repeat : {axis : int option, repeats : int} -> 'a t -> 'a t
  val roll : {shifts : int list, axes : int list} -> 'a t -> 'a t
  val padConstant : {widths : (int * int) list, value : 'a} -> 'a t -> 'a t
  val padReflect : {widths : (int * int) list} -> 'a t -> 'a t
  val padSymmetric : {widths : (int * int) list} -> 'a t -> 'a t
  val padEdge : {widths : (int * int) list} -> 'a t -> 'a t
  val padWrap : {widths : (int * int) list} -> 'a t -> 'a t
  val triu : 'a t * int -> 'a t
  val tril : 'a t * int -> 'a t
  val take : {axis : int option} -> 'a t * i64 -> 'a t
  val takeAlongAxis : {axis : int} -> 'a t * i64 -> 'a t
  val gather : {axis : int} -> 'a t * i64 -> 'a t
  val scatter : {axis : int} -> {dst : 'a t, index : i64, src : 'a t} -> 'a t
  val scatterAdd : {axis : int} -> {dst : 'a t, index : i64, src : 'a t} -> 'a t
  val indexSelect : {axis : int} -> 'a t * int vector -> 'a t
  val booleanMask : 'a t * mask -> 'a t
  val where : mask * 'a t * 'a t -> 'a t
  val nonzero : 'a t -> i64 list
  val argwhere : 'a t -> i64
  val im2col : {kernel : int * int, stride : int * int, padding : int * int, dilation : int * int} -> 'a t -> 'a t
  val col2im : {outputSize : int * int, kernel : int * int, stride : int * int, padding : int * int, dilation : int * int} -> 'a t -> 'a t

  (* ---- Casting & Higher-Order Maps ---- *)
  val cast : 'b TensorDtype.dtype -> 'a t -> 'b t
  val map : 'b TensorDtype.dtype -> ('a -> 'b) -> 'a t -> 'b t
  val map2 : 'c TensorDtype.dtype -> ('a * 'b -> 'c) -> 'a t * 'b t -> 'c t

  (* ---- Elementwise Arithmetic, Comparisons & Bitwise/Logical Ufuncs ---- *)
  val add : 'a t * 'a t -> 'a t
  val sub : 'a t * 'a t -> 'a t
  val mul : 'a t * 'a t -> 'a t
  val div : 'a t * 'a t -> 'a t
  val floorDiv : 'a t * 'a t -> 'a t
  val rem : 'a t * 'a t -> 'a t
  val pow : 'a t * 'a t -> 'a t
  val neg : 'a t -> 'a t
  val abs : 'a t -> 'a t
  val sign : 'a t -> 'a t
  val clip : {min : 'a option, max : 'a option} -> 'a t -> 'a t
  val fma : 'a t * 'a t * 'a t -> 'a t
  val maximum : 'a t * 'a t -> 'a t
  val minimum : 'a t * 'a t -> 'a t
  val eq : 'a t * 'a t -> mask
  val ne : 'a t * 'a t -> mask
  val lt : 'a t * 'a t -> mask
  val le : 'a t * 'a t -> mask
  val gt : 'a t * 'a t -> mask
  val ge : 'a t * 'a t -> mask
  val isClose : {rtol : real, atol : real, equalNan : bool} -> 'a t * 'a t -> mask
  val allClose : {rtol : real, atol : real, equalNan : bool} -> 'a t * 'a t -> bool
  val isNan : 'a t -> mask
  val isInf : 'a t -> mask
  val isFinite : 'a t -> mask
  val logicalAnd : mask * mask -> mask
  val logicalOr : mask * mask -> mask
  val logicalXor : mask * mask -> mask
  val logicalNot : mask -> mask
  val bitAnd : 'a t * 'a t -> 'a t
  val bitOr : 'a t * 'a t -> 'a t
  val bitXor : 'a t * 'a t -> 'a t
  val bitNot : 'a t -> 'a t
  val shiftL : 'a t * 'a t -> 'a t
  val shiftR : 'a t * 'a t -> 'a t

  (* ---- Elementary Float/Complex Math & Shared ML Helpers (D8) ---- *)
  val exp : 'a t -> 'a t
  val exp2 : 'a t -> 'a t
  val expm1 : 'a t -> 'a t
  val ln : 'a t -> 'a t
  val log2 : 'a t -> 'a t
  val log10 : 'a t -> 'a t
  val log1p : 'a t -> 'a t
  val sqrt : 'a t -> 'a t
  val cbrt : 'a t -> 'a t
  val sin : 'a t -> 'a t
  val cos : 'a t -> 'a t
  val tan : 'a t -> 'a t
  val asin : 'a t -> 'a t
  val acos : 'a t -> 'a t
  val atan : 'a t -> 'a t
  val atan2 : f64 * f64 -> f64
  val sinh : 'a t -> 'a t
  val cosh : 'a t -> 'a t
  val tanh : 'a t -> 'a t
  val asinh : 'a t -> 'a t
  val acosh : 'a t -> 'a t
  val atanh : 'a t -> 'a t
  val floor : 'a t -> 'a t
  val ceil : 'a t -> 'a t
  val round : 'a t -> 'a t
  val trunc : 'a t -> 'a t
  val conj : 'a t -> 'a t
  val realPartC128 : c128 -> f64
  val imagPartC128 : c128 -> f64
  val realPartC64 : c64 -> f32
  val imagPartC64 : c64 -> f32
  val makeComplex128 : f64 * f64 -> c128
  val makeComplex64 : f32 * f32 -> c64
  val angleC128 : c128 -> f64
  val absC128 : c128 -> f64
  val absC64 : c64 -> f32
  val logsumexp : {axes : int list option, keepdims : bool} -> 'a t -> 'a t
  val softmax : {axis : int} -> 'a t -> 'a t
  val logSoftmax : {axis : int} -> 'a t -> 'a t

  (* ---- Pairwise/Kahan Compensated Reductions, Scans & NaN-Aware Reductions ---- *)
  type reduce_opts = {axes : int list option, keepdims : bool}
  val sum : reduce_opts -> 'a t -> 'a t
  val prod : reduce_opts -> 'a t -> 'a t
  val mean : reduce_opts -> 'a t -> 'a t
  val variance : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t
  val std : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t
  val min : reduce_opts -> 'a t -> 'a t
  val max : reduce_opts -> 'a t -> 'a t
  val argmin : {axis : int option, keepdims : bool} -> 'a t -> i64
  val argmax : {axis : int option, keepdims : bool} -> 'a t -> i64
  val all : reduce_opts -> mask -> mask
  val any : reduce_opts -> mask -> mask
  val nanSum : reduce_opts -> 'a t -> 'a t
  val nanMean : reduce_opts -> 'a t -> 'a t
  val nanMin : reduce_opts -> 'a t -> 'a t
  val nanMax : reduce_opts -> 'a t -> 'a t
  val nanVar : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t
  val nanStd : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t
  val cumsum : {axis : int} -> 'a t -> 'a t
  val cumprod : {axis : int} -> 'a t -> 'a t
  val diff : {axis : int, n : int} -> 'a t -> 'a t
  val norm : {kind : norm_kind, axes : int list option, keepdims : bool} -> 'a t -> f64
  val quantile : {q : real, axis : int option, keepdims : bool} -> 'a t -> f64
  val trace : {offset : int, axis1 : int, axis2 : int} -> 'a t -> 'a t

  (* ---- Sorting, Selection & Set Operations ---- *)
  val sort : {axis : int, descending : bool} -> 'a t -> 'a t
  val argsort : {axis : int, descending : bool} -> 'a t -> i64
  val topk : {axis : int, k : int, largest : bool, sorted : bool} -> 'a t -> {values : 'a t, indices : i64}
  val partition : {axis : int, kth : int} -> 'a t -> 'a t
  val searchsorted : {side : search_side} -> 'a t * 'a t -> i64
  val unique : 'a t -> {values : 'a t, inverse : i64, counts : i64}
  val bincount : {minlength : int} -> i64 -> i64
end
```

#### 4. `DYN_TENSOR` (`lib/tensor/dyn_tensor_sig.sml`)

```sml
(* Dynamically-typed existential tensor wrapper with NEP-50 dtype promotion,
   for `.npy`/`.npz`/`.safetensors` codecs and heterogeneous pipelines.

   Area: Mathematics, time, and finance *)
signature DYN_TENSOR =
sig
  type boxed_dyn

  datatype t =
      F64 of Tensor.f64
    | F32 of Tensor.f32
    | F16 of Tensor.f16
    | BF16 of Tensor.bf16
    | C128 of Tensor.c128
    | C64 of Tensor.c64
    | I64 of Tensor.i64
    | I32 of Tensor.i32
    | I16 of Int16.int Tensor.t
    | I8 of Int8.int Tensor.t
    | U64 of Word64.word Tensor.t
    | U32 of Word32.word Tensor.t
    | U16 of Word16.word Tensor.t
    | U8 of Tensor.u8
    | Bool of Tensor.mask
    | IntInf of Tensor.z_t
    | Rational of Tensor.q_t
    | Boxed of boxed_dyn

  val pack : 'a Tensor.t -> t
  val unpack : 'a TensorDtype.dtype -> t -> 'a Tensor.t option
  val unpackExn : 'a TensorDtype.dtype -> t -> 'a Tensor.t
  val dtypeId : t -> TensorDtype.dtype_id
  val shape : t -> int list
  val rank : t -> int
  val size : t -> int
  val cast : TensorDtype.dtype_id -> t -> t
  val promotePair : t * t -> t * t
  val add : t * t -> t
  val sub : t * t -> t
  val mul : t * t -> t
  val div : t * t -> t
  val matmul : t * t -> t
  val reshape : t * int list -> t
  val transpose : t -> t
  val slice : t * Tensor.slice_item list -> t
  val contiguous : t -> t
end
```

#### 5. `BLAS` (`lib/tensor/blas_sig.sml`)

```sml
(* Pure-SML BLAS Levels 1-3 across `F64`, `F32`, `C128`, `C64` (plus generic
   ring BLAS for `IntInf`/`Rational`/boxed rings), batched 3D+ `matmul`/`bmm`,
   in-place `*Into` entry points, and pluggable `BLAS_BACKEND` hooks for future
   native FFI accelerators (OpenBLAS/BLIS/Accelerate/MKL).

   External equivalents: Netlib/OpenBLAS/BLIS CBLAS (`dgemm`, `sgemm`, `zgemm`,
   `cgemm`, `dtrsm`, `dsyrk`, ...), NumPy `matmul`/`dot`, Julia `LinearAlgebra.BLAS`.

   Area: Mathematics, time, and finance *)
signature BLAS =
sig
  datatype trans = NoTrans | Trans | ConjTrans
  datatype uplo = Upper | Lower
  datatype side = Left | Right
  datatype diag = NonUnit | UnitDiag

  (* Flat contiguous buffer descriptors passed to pluggable native backends (D5). *)
  type f64_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : real, a : RealVector.vector, aOff : int, lda : int,
    b : RealVector.vector, bOff : int, ldb : int,
    beta : real, c : RealArray.array, cOff : int, ldc : int
  }

  type c128_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : TensorDtype.complex128, a : RealVector.vector, aOff : int, lda : int,
    b : RealVector.vector, bOff : int, ldb : int,
    beta : TensorDtype.complex128, c : RealArray.array, cOff : int, ldc : int
  }

  type f32_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : Real32.real, a : Word8Vector.vector, aOff : int, lda : int,
    b : Word8Vector.vector, bOff : int, ldb : int,
    beta : Real32.real, c : Word8Array.array, cOff : int, ldc : int
  }

  type c64_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : TensorDtype.complex64, a : Word8Vector.vector, aOff : int, lda : int,
    b : Word8Vector.vector, bOff : int, ldb : int,
    beta : TensorDtype.complex64, c : Word8Array.array, cOff : int, ldc : int
  }

  (* Pluggable accelerator interface: `NONE` fields fall back to pure-SML kernels. *)
  type backend = {
    name : string,
    minFlops : IntInf.int,
    dgemm : (f64_gemm_args -> unit) option,
    sgemm : (f32_gemm_args -> unit) option,
    zgemm : (c128_gemm_args -> unit) option,
    cgemm : (c64_gemm_args -> unit) option
  }

  val pureBackend : backend
  val currentBackend : unit -> backend
  val registerBackend : backend -> unit
  val withBackend : backend -> (unit -> 'a) -> 'a

  (* ---- High-Level Polymorphic / Batched Matrix Multiplication ---- *)
  val matmul : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t   (* NumPy `@` with batch broadcast *)
  val bmm : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t      (* Strict 3-D `[B,M,K] x [B,K,N]` *)
  val mv : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t       (* `[...,M,K] x [...,K]` *)
  val dot : 'a Tensor.t * 'a Tensor.t -> 'a               (* Unconjugated inner product *)
  val vdot : 'a Tensor.t * 'a Tensor.t -> 'a              (* Conjugated complex inner product *)

  (* ---- BLAS Level 1 (F64 / F32 / C128 / C64) ---- *)
  val axpy : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t
  val axpyInto : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.Mut.t} -> unit
  val scal : 'a * 'a Tensor.t -> 'a Tensor.t
  val nrm2 : 'a Tensor.t -> real
  val asum : 'a Tensor.t -> real
  val iamax : 'a Tensor.t -> int
  val rotg : real * real -> {c : real, s : real, r : real, z : real}
  val rot : {c : real, s : real, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64

  (* ---- BLAS Level 2 ---- *)
  val gemv : {trans : trans, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
  val symv : {uplo : uplo, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
  val hemv : {uplo : uplo, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
  val trmv : {uplo : uplo, trans : trans, diag : diag} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val trsv : {uplo : uplo, trans : trans, diag : diag} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val ger : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t option} -> 'a Tensor.t
  val gerc : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t option} -> 'a Tensor.t
  val syr : {uplo : uplo, alpha : 'a, x : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t
  val her : {uplo : uplo, alpha : real, x : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t
  val syr2 : {uplo : uplo, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t
  val her2 : {uplo : uplo, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t

  (* ---- BLAS Level 3 ---- *)
  val gemm : {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
  val gemmInto : {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.Mut.t} -> unit
  val symm : {side : side, uplo : uplo, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
  val hemm : {side : side, uplo : uplo, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
  val syrk : {uplo : uplo, trans : trans, alpha : 'a, a : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
  val herk : {uplo : uplo, trans : trans, alpha : real, a : 'a Tensor.t, beta : real, c : 'a Tensor.t option} -> 'a Tensor.t
  val syr2k : {uplo : uplo, trans : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
  val her2k : {uplo : uplo, trans : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : real, c : 'a Tensor.t option} -> 'a Tensor.t
  val trmm : {side : side, uplo : uplo, trans : trans, diag : diag, alpha : 'a} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val trsm : {side : side, uplo : uplo, trans : trans, diag : diag, alpha : 'a} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
end
```

#### 6. `LAPACK` (`lib/tensor/lapack_sig.sml`)

```sml
(* Complete pure-SML dense linear algebra across `F64`, `F32`, `C128`, `C64`
   with batched 3D+ leading-dimension dispatch, matrix functions, and pluggable
   `LAPACK_BACKEND` hooks.

   External equivalents: LAPACK (`dgetrf`/`dpotrf`/`dsytrf`/`dgeqrf`/`dgeqp3`/
   `dgesvd`/`dsyevd`/`dgees`/`dgeev`/`dsygvd`/`dgges`/`dggev`/`dtrsyl` + `s`/`z`/`c`),
   NumPy `numpy.linalg`, SciPy `scipy.linalg`, Julia `LinearAlgebra`.

   Area: Mathematics, time, and finance *)
signature LAPACK =
sig
  datatype uplo = Upper | Lower
  datatype qr_mode = QrReduced | QrComplete | QrROnly
  datatype svd_mode = SvdReduced | SvdFull
  datatype svd_algo = SvdBidiagQr | SvdJacobi
  datatype gen_eig_type = AxEqLambdaBx | ABxEqLambdaX | BAxEqLambdaX
  datatype matrix_norm = NormFro | NormOne | NormInf | NormTwo | NormNuclear

  (* Pluggable LAPACK backend hooks for future native FFI (`lib/tensor/blas`).
     Each optional callback operates on a single 2-D matrix; `NONE` falls back
     to the pure-SML implementation. *)
  type backend = {
    name : string,
    minDim : int,
    dgetrf : (Tensor.f64 -> {p : Tensor.i64, l : Tensor.f64, u : Tensor.f64}) option,
    dpotrf : (uplo * Tensor.f64 -> Tensor.f64) option,
    dgeqrf : (qr_mode * Tensor.f64 -> {q : Tensor.f64, r : Tensor.f64}) option,
    dgesvd : (svd_mode * Tensor.f64 -> {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}) option,
    dsyevd : (uplo * Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}) option,
    dgees : (Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}) option,
    dgeev : (Tensor.f64 -> {values : Tensor.c128, vectors : Tensor.c128}) option,
    dgges : (Tensor.f64 * Tensor.f64 -> {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64, alpha : Tensor.c128, beta : Tensor.f64}) option,
    dggev : (Tensor.f64 * Tensor.f64 -> {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}) option,
    zgesvd : (svd_mode * Tensor.c128 -> {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}) option,
    zheevd : (uplo * Tensor.c128 -> {values : Tensor.f64, vectors : Tensor.c128}) option,
    zgeev : (Tensor.c128 -> {values : Tensor.c128, vectors : Tensor.c128}) option
  }

  val pureBackend : backend
  val currentBackend : unit -> backend
  val registerBackend : backend -> unit
  val withBackend : backend -> (unit -> 'a) -> 'a

  (* ---- LU, Cholesky, Bunch-Kaufman LDL^T, Banded & Tridiagonal ---- *)
  val lu : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}
  val solve : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t             (* `gesv` *)
  val inv : 'a Tensor.t -> 'a Tensor.t                             (* `getrf` + `getri` *)
  val det : 'a Tensor.t -> 'a Tensor.t                             (* Batched scalar/tensor *)
  val slogdet : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}
  val cholesky : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t       (* `potrf` *)
  val choleskySolve : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val choleskyInv : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t    (* `potri` *)
  val ldlt : {uplo : uplo} -> 'a Tensor.t -> {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64}
  val solveTriangular : {uplo : uplo, trans : Blas.trans, unitDiag : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val solveTridiagonal : {lower : 'a Tensor.t, diag : 'a Tensor.t, upper : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
  val solveSpdTridiagonal : {diag : 'a Tensor.t, offDiag : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
  val solveBanded : {kl : int, ku : int, ab : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* ---- Orthogonal Factorizations (QR, Pivoted QR, LQ, RQ) ---- *)
  val qr : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}
  val qrPivoted : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64}
  val lq : {mode : qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}
  val rq : {mode : qr_mode} -> 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t}

  (* ---- SVD, Pseudoinverse, Rank, Condition Number & Least Squares ---- *)
  val svd : {mode : svd_mode, algo : svd_algo} -> 'a Tensor.t -> {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t}
  val svdvals : 'a Tensor.t -> Tensor.f64
  val pinv : {rcond : real option} -> 'a Tensor.t -> 'a Tensor.t
  val matrixRank : {tol : real option} -> 'a Tensor.t -> Tensor.i64
  val cond : {norm : matrix_norm} -> 'a Tensor.t -> Tensor.f64
  val matrixNorm : matrix_norm -> 'a Tensor.t -> Tensor.f64
  val lstsq : {rcond : real option} -> 'a Tensor.t * 'a Tensor.t -> {
    solution : 'a Tensor.t,
    residuals : Tensor.f64,
    rank : Tensor.i64,
    singularValues : Tensor.f64
  }

  (* ---- Symmetric / Hermitian & Generalized Symmetric EVD ---- *)
  val eigh : {uplo : uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}
  val eigvalsh : {uplo : uplo} -> 'a Tensor.t -> Tensor.f64
  val eighGen : {uplo : uplo, itype : gen_eig_type} -> 'a Tensor.t * 'a Tensor.t -> {
    values : Tensor.f64,
    vectors : 'a Tensor.t
  }

  (* ---- General Non-Symmetric Schur (`gees`) & EVD (`geev`) ---- *)
  val schurReal : Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}
  val schurComplex : Tensor.c128 -> {t : Tensor.c128, z : Tensor.c128, values : Tensor.c128}
  val schurF32 : Tensor.f32 -> {t : Tensor.f32, z : Tensor.f32, values : Tensor.c64}
  val schurC64 : Tensor.c64 -> {t : Tensor.c64, z : Tensor.c64, values : Tensor.c64}
  val eig : Tensor.f64 -> {values : Tensor.c128, vectors : Tensor.c128}
  val eigvals : Tensor.f64 -> Tensor.c128
  val eigComplex : Tensor.c128 -> {values : Tensor.c128, vectors : Tensor.c128}
  val eigvalsComplex : Tensor.c128 -> Tensor.c128
  val eigF32 : Tensor.f32 -> {values : Tensor.c64, vectors : Tensor.c64}
  val eigC64 : Tensor.c64 -> {values : Tensor.c64, vectors : Tensor.c64}

  (* ---- Generalized Non-Symmetric Schur/QZ (`gges`) & EVD (`ggev`) ---- *)
  val qzReal : Tensor.f64 * Tensor.f64 -> {
    aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
    alpha : Tensor.c128, beta : Tensor.f64
  }
  val qzComplex : Tensor.c128 * Tensor.c128 -> {
    aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
    alpha : Tensor.c128, beta : Tensor.c128
  }
  val eigGen : Tensor.f64 * Tensor.f64 -> {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, leftVectors : Tensor.c128 option
  }
  val eigGenComplex : Tensor.c128 * Tensor.c128 -> {
    alpha : Tensor.c128, beta : Tensor.c128,
    rightVectors : Tensor.c128, leftVectors : Tensor.c128 option
  }

  (* ---- Matrix Functions & Matrix Equations ---- *)
  val expm : 'a Tensor.t -> 'a Tensor.t
  val logm : Tensor.c128 -> Tensor.c128
  val logmReal : Tensor.f64 -> Tensor.c128
  val sqrtm : Tensor.c128 -> Tensor.c128
  val sqrtmReal : Tensor.f64 -> Tensor.c128
  val matrixPower : 'a Tensor.t * int -> 'a Tensor.t
  val polar : {side : Blas.side} -> 'a Tensor.t -> {u : 'a Tensor.t, p : 'a Tensor.t}
  val sylvester : 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val lyapunovContinuous : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val lyapunovDiscrete : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
end
```

#### 7. `EXACT_LIN_ALG` (`lib/tensor/exact_linalg_sig.sml`)

```sml
(* Exact linear algebra over `Rational.t`, arbitrary boxed fields (`Dtype.field`),
   and exact `IntInf.int` matrices including fraction-free Bareiss elimination,
   Hermite Normal Form (HNF), Smith Normal Form (SNF) with unimodular certificates,
   and integer lattice kernels.

   External equivalents: PARI/GP (`mathnf`, `matsnf`, `matdet`, `matker`,
   `matsolve`, `charpoly`), SymPy (`Matrix.rref`, `nullspace`, `hermite_normal_form`,
   `smith_normal_form`), SageMath (`hermite_form`, `smith_form`).

   Area: Mathematics, time, and finance *)
signature EXACT_LIN_ALG =
sig
  (* Orientation of Hermite Normal Form:
     - `RowHnf`: `U * A = H` with `U in GL_m(Z)` (standard row-echelon HNF).
     - `ColHnf`: `A * U = H` with `U in GL_n(Z)` (PARI/GP `mathnf` convention). *)
  datatype hnf_mode = RowHnf | ColHnf

  (* ---- Exact Field Linear Algebra (`Rational.t` or any `Dtype.field`) ---- *)
  val rref : 'a Tensor.t -> {rref : 'a Tensor.t, pivots : int list, rank : int}
  val rrefWithTransform : 'a Tensor.t -> {rref : 'a Tensor.t, transform : 'a Tensor.t, pivots : int list, rank : int}
  val lu : 'a Tensor.t -> {perm : int vector, l : 'a Tensor.t, u : 'a Tensor.t, sign : int}
  val det : 'a Tensor.t -> 'a
  val inv : 'a Tensor.t -> 'a Tensor.t
  val solve : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val solveAll : 'a Tensor.t * 'a Tensor.t -> {particular : 'a Tensor.t, nullBasis : 'a Tensor.t list} option
  val rank : 'a Tensor.t -> int
  val nullspace : 'a Tensor.t -> 'a Tensor.t list
  val colspace : 'a Tensor.t -> 'a Tensor.t list

  (* Characteristic polynomial `det(x I - A) = sum_{k=0}^n c_k x^k` (ascending degree
     `[c_0, c_1, ..., c_n = 1]`), division-free over any commutative ring (`IntInf`,
     `Rational`, or `Dtype.ring`/`Dtype.field`). *)
  val charPoly : 'a Tensor.t -> 'a vector

  (* ---- Exact Integer Matrices (`IntInf.int`) ---- *)
  val bareissDet : Tensor.z_t -> IntInf.int
  val bareissSolve : Tensor.z_t * Tensor.z_t -> {numer : Tensor.z_t, denom : IntInf.int}
  val hnf : hnf_mode -> Tensor.z_t -> Tensor.z_t
  val hnfWithTransform : hnf_mode -> Tensor.z_t -> {h : Tensor.z_t, u : Tensor.z_t, rank : int}
  val snf : Tensor.z_t -> {s : Tensor.z_t, invariantFactors : IntInf.int list}
  val snfWithTransforms : Tensor.z_t -> {
    s : Tensor.z_t,
    u : Tensor.z_t,
    v : Tensor.z_t,
    invariantFactors : IntInf.int list
  }
  val intKernel : Tensor.z_t -> Tensor.z_t list         (* Z-basis of `{x in Z^n : A x = 0}` *)
  val saturate : Tensor.z_t -> Tensor.z_t               (* Saturation `(Q B) intersect Z^n` *)
end
```

#### 8. `EINSUM` (`lib/tensor/einsum_sig.sml`)

```sml
(* Einstein summation notation parser, typed contraction combinators,
   `Naive`/`Greedy`/`Optimal` contraction path planner lowering binary
   contractions to `Blas.gemm`, plus `tensordot`/`kron`/`outer`/`inner`.

   External equivalents: NumPy `einsum`/`einsum_path`/`tensordot`/`kron`,
   `opt_einsum`, PyTorch `torch.einsum`, Julia `OMEinsum.jl`/`Tullio.jl`.

   Area: Mathematics, time, and finance *)
signature EINSUM =
sig
  datatype strategy = Naive | Greedy | Optimal

  type spec

  type step = {
    left : int,
    right : int,
    resultShape : int list,
    flops : IntInf.int
  }

  type plan = {
    steps : step list,
    totalFlops : IntInf.int,
    peakElements : IntInf.int
  }

  val parse : string -> spec
  val makeSpec : {inputs : int list list, output : int list} -> spec
  val plan : {strategy : strategy} -> spec * int list list -> plan
  val contract : {strategy : strategy} -> spec * 'a Tensor.t list -> 'a Tensor.t
  val einsum : string * 'a Tensor.t list -> 'a Tensor.t
  val einsumWith : {strategy : strategy} -> string * 'a Tensor.t list -> 'a Tensor.t
  val tensordot : {axesA : int list, axesB : int list} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val kron : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val outer : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
  val inner : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
end
```

#### 9–11. `TENSOR_NPY`, `TENSOR_PRETTY`, `TENSOR_REPL`

- **`TENSOR_NPY` (`lib/tensor/tensor_npy_sig.sml`):**
  - `type header = {version : int * int, dtype : TensorDtype.dtype_id, fortranOrder : bool, byteOrder : Binary.order, shape : int list, dataOffset : IntInf.int, dataBytes : IntInf.int}`
  - `val inspectHeader : TensorError.limits -> Word8Vector.vector -> header`
  - `val inspectSource : TensorError.limits -> ByteSource.t -> header`
  - `val decode : TensorError.limits -> Word8Vector.vector -> DynTensor.t`
  - `val decodeAs : TensorError.limits -> 'a TensorDtype.dtype -> Word8Vector.vector -> 'a Tensor.t`
  - `val encode : DynTensor.t -> Word8Vector.vector`
  - `val encodeTyped : 'a Tensor.t -> Word8Vector.vector`
  - `val readFile : TensorError.limits -> string -> DynTensor.t`
  - `val writeFile : string * DynTensor.t -> unit`
  - `val readSource : TensorError.limits -> ByteSource.t -> DynTensor.t`
  - `val writeSink : ByteSink.t * DynTensor.t -> unit`
- **`TENSOR_PRETTY` (`lib/tensor/tensor_pretty_sig.sml`):**
  - `type print_options = {precision : int, threshold : int, edgeItems : int, lineWidth : int, suppressSmall : bool, showShape : bool, showDtype : bool, unicode : bool}`
  - `val defaultOptions : print_options`
  - `val doc : print_options -> 'a Tensor.t -> Pretty.doc`
  - `val docDyn : print_options -> DynTensor.t -> Pretty.doc`
  - `val toString : 'a Tensor.t -> string`
  - `val toStringWith : print_options -> 'a Tensor.t -> string`
  - `val dynToString : DynTensor.t -> string`
- **`TENSOR_REPL` (`lib/tensor/tensor_repl_sig.sml`):**
  - Exact counterpart to `REAL_INF_REPL`: global `replOptions : TensorPretty.print_options ref`, `setPrintOptions`, `getPrintOptions`, `prettyTensor`, `prettyMut`, `prettyDyn`, `prettyFloat16`, `prettyBFloat16`, `installPrinters : unit -> unit` (auto-run on load in `rune-repl --library tensor` / `:load tensor`, zero-cost no-op in batch `rune`).

---

### `lib/tensor/io/library.build` (`3` Sealed `RuneOnly` Demand-Loaded Modules)

```sml
(* Multi-array NumPy .npz archives, HuggingFace .safetensors serialization, and
   lossless cross-library tensor bridges to Image, Audio, RelCol, and RealInf
   (docs/plans/lib/tensor.md). *)
requires binary collections unicode io zip json image audio relation realinf tensor end
exports (signature TENSOR_NPZ, structure TensorNpz,
         signature TENSOR_SAFETENSORS, structure TensorSafetensors,
         signature TENSOR_BRIDGE, structure TensorBridge)
annotate "demand" in
  tensor_npz_sig.sml
  tensor_npz.sml
  tensor_safetensors_sig.sml
  tensor_safetensors.sml
  tensor_bridge_sig.sml
  tensor_bridge.sml
end
```

- **`TENSOR_NPZ` (`lib/tensor/io/tensor_npz_sig.sml`):**
  - `val listNames : TensorError.limits -> Word8Vector.vector -> string list`
  - `val decode : TensorError.limits -> Word8Vector.vector -> (string * DynTensor.t) list`
  - `val encode : {compress : bool} -> (string * DynTensor.t) list -> Word8Vector.vector`
  - `val readFile : TensorError.limits -> string -> (string * DynTensor.t) list`
  - `val writeFile : {compress : bool} -> string * (string * DynTensor.t) list -> unit`
- **`TENSOR_SAFETENSORS` (`lib/tensor/io/tensor_safetensors_sig.sml`):**
  - `type entry_info = {name : string, dtype : TensorDtype.dtype_id, shape : int list, startOffset : IntInf.int, endOffset : IntInf.int}`
  - `type file_header = {metadata : (string * string) list, entries : entry_info list}`
  - `val inspectHeader : TensorError.limits -> Word8Vector.vector -> file_header`
  - `val inspectSource : TensorError.limits -> ByteSource.t -> file_header`
  - `val decode : TensorError.limits -> Word8Vector.vector -> {metadata : (string * string) list, tensors : (string * DynTensor.t) list}`
  - `val encode : {metadata : (string * string) list, tensors : (string * DynTensor.t) list} -> Word8Vector.vector`
  - `val readFile : TensorError.limits -> string -> {metadata : (string * string) list, tensors : (string * DynTensor.t) list}`
  - `val writeFile : string * {metadata : (string * string) list, tensors : (string * DynTensor.t) list} -> unit`
- **`TENSOR_BRIDGE` (`lib/tensor/io/tensor_bridge_sig.sml`):**
  - `datatype image_axis_order = Hwc | Chw`
  - `val fromImageU8 : image_axis_order -> Image.t -> Tensor.u8` / `toImageU8 : {order : image_axis_order, colorSpace : Image.color_space, alpha : Image.alpha_mode} -> Tensor.u8 -> Image.t`
  - `val fromImageF32 : image_axis_order -> Image.t -> Tensor.f32` / `fromImageF64 : image_axis_order -> Image.t -> Tensor.f64`
  - `val fromAudioF64 : Audio.t -> Tensor.f64` (`[frames, ch]` for `Interleaved`, `[ch, frames]` for `Planar`) / `fromAudioF32 : Audio.t -> Tensor.f32` / `toAudioF64 : {sampleRate : int, layout : Audio.channel_layout, packing : Audio.packing} -> Tensor.f64 -> Audio.t`
  - `val fromRelColF64 : RelCol.col_data -> Tensor.f64` (zero-copy `RealVector`!) / `toRelColF64 : real RelCol.col * Tensor.f64 -> RelCol.col_data`
  - `val realBallDtype : int -> RealBall.t TensorDtype.dtype` (precision-bound witness for `BallLinAlg` interop)
  - `val complexBallDtype : int -> ComplexBall.t TensorDtype.dtype`
  - `val toBallMat : RealBall.t Tensor.t -> BallLinAlg.rmat` / `fromBallMat : int -> BallLinAlg.rmat -> RealBall.t Tensor.t`
  - `val toComplexBallMat : ComplexBall.t Tensor.t -> BallLinAlg.cmat` / `fromComplexBallMat : int -> BallLinAlg.cmat -> ComplexBall.t Tensor.t`

---

### Coherent Refactoring of `lib/math` (`LinAlg`, `M12`)

- **`lib/math/library.build`:** Change `requires collections end` → `requires collections tensor end`.
- **`lib/math/linalg.sml`:**
  - Replace `type mat = {nrows : int, ncols : int, data : real vector}` (boxed) with `type mat = Tensor.f64` (validated rank-2 unboxed `RealVector`-backed tensor!).
  - Delegate every dense operation cleanly to `lib/tensor`:
    - `transpose` → `Tensor.transpose2d`
    - `matVec` → `Blas.mv`
    - `matMul` → `Blas.matmul`
    - `solveLu` → `Lapack.solve` (translating `TensorError {code = SingularMatrix, ...}` → `LinAlg.SingularMatrix`, `ShapeMismatch` → `LinAlg.DimensionMismatch` to preserve exact `LIN_ALG` contract!)
    - `solveCholesky` / `choleskyFactor` → `Lapack.cholesky` / `Lapack.choleskySolve`
    - `qrFactor` / `leastSquaresQr` → `Lapack.qr {mode = QrReduced}` / `Lapack.lstsq`
    - `svd2x2` → closed-form 2×2 SVD (shared with `Lapack` 2×2 base case, single implementation!)
    - `psdLowerFactor` → `Lapack.cholesky` with `Lapack.eigh` + `Lapack.qr` fallback
    - `solveTridiagonal` → `Lapack.solveTridiagonal`
    - `symEigen` → `Lapack.eigh {uplo = Lapack.Upper}`
  - Add two bridge functions to `LIN_ALG`:
    - `val toTensor : mat -> Tensor.f64` (O(1) identity!)
    - `val fromTensor : Tensor.f64 -> mat` (O(1) rank-2 validation!)
- **Verification of all 13 `lib/math` dependents:** `math`, `audio`, `cube`, `finance`, `formula`, `graph`, `graphviz`, `odf`, `ooxml`, `plot`, `language/lisp`, `language/scheme`, `mathml/eval` must build and pass 100% of their existing test suites with zero regressions.

---

## External-Library Counterparts & Parity Matrix (`docs/plans/math/math.md`)

| Rune `lib/tensor` API | NumPy / SciPy | BLAS / LAPACK | Julia `LinearAlgebra` | PARI/GP / SymPy | Eigen (C++) |
|---|---|---|---|---|---|
| `Tensor.t` (`'a t`), `slice`, `broadcastTo` | `numpy.ndarray`, slicing, `broadcast_to` | — | `Array`/`SubArray`, broadcasting | — | `Eigen::Tensor` / `Map` |
| `Tensor.unfold`, `im2col` | `sliding_window_view` | — | `ShiftedArrays` | — | `Tensor::extract_image_patches` |
| `Tensor.logsumexp`, `softmax` | `scipy.special.logsumexp`, `softmax` | — | `LogExpFunctions.logsumexp` | — | — |
| `Einsum.einsum`, `Einsum.plan` | `numpy.einsum`, `einsum_path`, `opt_einsum` | — | `OMEinsum.jl`, `Tullio.jl` | — | `Tensor::contract` |
| `Blas.gemm`, `trsm`, `syrk`, `herk`, `bmm` | `numpy.matmul`, `scipy.linalg.blas.*` | `dgemm`/`sgemm`/`zgemm`/`cgemm`, `trsm`, `syrk`, `herk` | `BLAS.gemm!`, `mul!` | — | `Matrix::operator*`, `triangularView().solve()` |
| `Lapack.lu`, `solve`, `inv`, `det`, `slogdet` | `scipy.linalg.lu`, `numpy.linalg.{solve,inv,det,slogdet}` | `getrf`, `getrs`, `getri`, `gesv` | `lu`, `\`, `inv`, `det`, `logabsdet` | `matlu`, `matsolve`, `matdet` | `PartialPivLU` |
| `Lapack.cholesky`, `ldlt` | `numpy.linalg.cholesky`, `scipy.linalg.ldl` | `potrf`, `potrs`, `sytrf`/`hetrf` | `cholesky`, `bunchkaufman` | `qfgaussred` | `LLT`, `LDLT` |
| `Lapack.solveTridiagonal`, `solveBanded` | `scipy.linalg.solve_banded` | `gtsv`, `ptsv`, `gbtrf`/`gbtrs` | `Tridiagonal`, `BandedMatrices` | — | `BandMatrix` |
| `Lapack.qr`, `qrPivoted`, `lq`, `rq` | `numpy.linalg.qr`, `scipy.linalg.qr(pivoting=True)`, `rq` | `geqrf`, `orgqr`, `geqp3`, `gelqf`, `gerqf` | `qr`, `lq`, `rq` | — | `HouseholderQR`, `ColPivHouseholderQR` |
| `Lapack.svd`, `pinv`, `lstsq`, `cond` | `numpy.linalg.{svd,pinv,lstsq,cond}` | `gesvd`/`gesdd`, `gels`/`gelsd` | `svd`, `pinv`, `cond` | — | `BDCSVD`, `JacobiSVD` |
| `Lapack.eigh`, `eighGen` | `numpy.linalg.eigh`, `scipy.linalg.eigh(a, b)` | `syev`/`heev`, `sygv`/`hegv` | `eigen(Hermitian(A))`, `eigen(A, B)` | `qfjacobi` | `SelfAdjointEigenSolver`, `GeneralizedSelfAdjointEigenSolver` |
| `Lapack.schur*`, `eig*` | `scipy.linalg.schur`, `numpy.linalg.eig` | `gees`, `geev` | `schur`, `eigen` | — | `RealSchur`, `ComplexSchur`, `EigenSolver` |
| `Lapack.qz*`, `eigGen*` | `scipy.linalg.qz`, `scipy.linalg.eig(a, b)` | `gges`, `ggev` | `schur(A, B)`, `eigen(A, B)` | — | `RealQZ`, `GeneralizedEigenSolver` |
| `Lapack.expm`, `logm`, `sqrtm`, `polar`, `sylvester` | `scipy.linalg.{expm,logm,sqrtm,polar,solve_sylvester}` | `trsyl` | `exp`, `log`, `sqrt`, `sylvester` | — | `unsupported/MatrixFunctions` |
| `ExactLinAlg.rref`, `nullspace`, `charPoly` | — | — | `AbstractAlgebra.rref`/`kernel`/`charpoly` | PARI `matker`, `charpoly`; SymPy `rref`, `nullspace`, `charpoly` | — |
| `ExactLinAlg.hnf`, `hnfWithTransform` | — | — | `Nemo.hnf_with_transform` | PARI `mathnf(M, 1)`; SymPy `hermite_normal_form` | — |
| `ExactLinAlg.snf`, `snfWithTransforms` | — | — | `Nemo.snf_with_transform` | PARI `matsnf(M, 1)`; SymPy `smith_normal_form` | — |
| `TensorNpy`, `TensorNpz`, `TensorSafetensors` | `numpy.{load,save,savez}`, `safetensors` | — | `NPZ.jl`, `SafeTensors.jl` | — | — |

---

## Security, Resource Hardening & 16 MiB Capped-Heap Invariants

`tests/runner/tensor-bomb-bound.sml` (wired as `lib-tensor-bomb-bound` / `lib/tensor/@bomb-bound` in `tests/runner/tools.sml`, executing under `runevm --heap 16M`) proves:

1. **Shape-Overflow & Allocation Bombs Rejected in $O(1)$ Memory:**
   - `.npy` claiming `shape = (1000000000, 1000000000)` (`<f8`) rejected before allocation (`LimitExceeded`).
   - `.npy` claiming rank 100 (`maxRank` exceeded) or negative dimension rejected (`InvalidFormat`/`LimitExceeded`).
   - `.npy` v2.0 claiming `header_len = 0x7FFFFFFF` rejected before reading header bytes.
   - `.npz` ZIP bomb (tiny compressed deflate stream expanding to >100 MiB) rejected via `lib/zip` + `TensorError.limits`.
   - `.safetensors` claiming `header_size = 1 GiB`, overlapping `data_offsets`, out-of-order/out-of-bounds spans, or shape-vs-byte-length mismatch rejected pre-allocation.
   - `Tensor.asStrided` negative/overflow stride attempts rejected via `IntInf` min/max-index bounds check.
   - `Einsum` pathological 40-operand input exceeding `maxEinsumOperands` or intermediate size > `maxElements` rejected cleanly.
2. **Non-Finite LAPACK Input Safety:**
   - Passing `NaN` or `±Inf` into `svd`, `eigh`, `eig`, `schur`, `qz`, `eigGen`, `expm`, `logm`, `sqrtm` terminates immediately in $O(n^2)$ with `TensorError {code = NonFiniteInput, ...}` (never infinite QR/QZ loops).
3. **Bounded Streaming Header Inspection:**
   - `TensorNpy.inspectSource` and `TensorSafetensors.inspectSource` inspect metadata on multi-megabyte tensor streams inside a 16 MiB heap without loading payload bytes.

---

## Verification Strategy & 4-Oracle Conformance (`bin/rune-external tensorconf`)

### 1. Unit, Algebraic Law & Residual Suites (`tests/lib/tensor/` & `tests/lib/tensor/io/`)

- **Dtype & Float16/BFloat16 Exhaustive Tests:** Exhaustive check of all $65{,}536$ `Word16` bit patterns of `Float16` and `BFloat16` round-trip (`fromBits`/`toBits`/`toReal`/`fromReal`), subnormals, $\pm 0$, $\pm\infty$, NaN, tie-to-even boundaries, and no double-rounding from binary64.
- **QuickCheck Algebraic Law Suites (`lib/test/property`):**
  - Broadcasting commutativity/associativity, view-vs-copy equivalence (`slice`/`flip`/`transpose`/`permute`/`reshape`/`unfold` match coordinate evaluation), `Mut.thaw`/`freeze` isolation.
  - `Einsum` path equivalence (`Naive` = `Greedy` = `Optimal` within ULP tolerance on random tensor networks).
  - BLAS identities ($A(BC) \approx (AB)C$, $(AB)^H = B^H A^H$, `trsm` inverts `trmm`, `gemmInto` matches `gemm`, `withBackend` dispatch & unwind-safety on exception).
  - **LAPACK Backward-Error Residual Invariants** (scaled by $\|A\|_F \cdot \max(m,n) \cdot \varepsilon$):
    - LU: $\|PA - LU\|_F / (\|A\|_F \varepsilon) < c$, $\|Ax - b\|_2 / ((\|A\|_F\|x\|_2 + \|b\|_2)\varepsilon) < c$.
    - Cholesky / $LDL^T$: $\|A - LL^H\|_F / (\|A\|_F \varepsilon) < c$, $\|PAP^H - LDL^H\|_F / (\|A\|_F \varepsilon) < c$.
    - QR / Pivoted QR: $\|A - QR\|_F / (\|A\|_F \varepsilon) < c$, $\|Q^H Q - I\|_F / \varepsilon < c$, $|R_{ii}| \ge |R_{i+1,i+1}|$.
    - SVD: $\|A - U \Sigma V^H\|_F / (\|A\|_F \varepsilon) < c$, $\|U^H U - I\|_F$, $\|V^H V - I\|_F$, non-increasing $\sigma_i \ge 0$.
    - Symmetric/Hermitian EVD & Generalized EVD: $\|AQ - Q\Lambda\|_F$, $\|Q^H Q - I\|_F$, $\|AQ - B Q \Lambda\|_F$, $\|Q^H B Q - I\|_F$.
    - General Schur & EVD: $\|A - Z T Z^H\|_F$, $\|Z^H Z - I\|_F$, $\|A v_i - \lambda_i v_i\|_2$.
    - Generalized QZ & EVD: $\|A - Q S Z^H\|_F$, $\|B - Q T Z^H\|_F$, $\|\beta_i A v_i - \alpha_i B v_i\|_2$ (including singular/infinite-eigenvalue pencils where $\beta_i = 0$!).
    - Matrix functions: $\|\exp(A)\exp(-A) - I\|_F$, $\|\exp(\log(A)) - A\|_F$, $\|(\operatorname{sqrtm}(A))^2 - A\|_F$, $\|A - U P\|_F$, $\|AX + XB - C\|_F$.
  - **Exact Linear Algebra Certificates (`ExactLinAlg`):**
    - Exact equality (zero rounding!) for `rref` ($EA = R$, pivot structure), `inv` ($A A^{-1} = I$), `solveAll` ($A x_p = b$, $A v_i = 0$), `charPoly` (Cayley-Hamilton $p(A) = 0$!).
    - Exact HNF certificates: $U A = H$ (or $A U = H$), $|\det U| = 1$, canonical positive pivots and $0 \le H_{k, j_i} < H_{i, j_i}$.
    - Exact SNF certificates: $U A V = S$, $|\det U| = |\det V| = 1$, $d_i > 0$, $d_1 \mid d_2 \mid \dots \mid d_r$.

### 2. Live 4-Oracle Differential Conformance (`bin/rune-external tensorconf`)

Wired into `tests/runner/tensorconf.sml` and `tests/runner/external-main.sml` following the `wavconf`/`realinfconf` pattern:

- **`--no-oracle` (Offline Tier):** Deterministic KATs, LAPACK backward-error suites, exact HNF/SNF certificate suites, and `.npy`/`.npz`/`.safetensors` golden fixtures (runs in CI without external binaries).
- **`--require-oracles` (Live 4-Engine Tier, verified on local workstation):**
  1. **Oracle 1 — Python `NumPy 1.26` + `SciPy 1.11`:** Differential testing of strided views, broadcasting, advanced indexing, `einsum`/`einsum_path`, `logsumexp`/`softmax`, full LAPACK (`lu`, `cholesky`, `ldl`, `qr` pivoted, `svd`, `eigh`, `eigh(a,b)`, `schur`, `eig`, `qz`, `eig(a,b)`, `expm`, `logm`, `sqrtm`, `polar`, `solve_sylvester`), and byte-level `.npy`/`.npz` round-trips (Rune writes `.npy`/`.npz` → NumPy loads & checks; NumPy writes C/F/big-endian `.npy`/`.npz` → Rune loads & checks!).
  2. **Oracle 2 — Direct C/Fortran `libblas.so.3` + `liblapack.so.3`:** Tiny on-demand compiled C driver (`tests/runner/tensor-blas-oracle.c` via `cc -lblas -llapack`) cross-checking raw BLAS Levels 1–3 (`dgemm_`, `sgemm_`, `zgemm_`, `cgemm_`, `dtrsm_`, `dsyrk_`, `zherk_`, `dgemv_`) and LAPACK (`dgetrf_`, `dpotrf_`, `dgesvd_`, `dsyevd_`, `dgeev_`, `dgges_`, `dggev_`) independently of NumPy/SciPy wrappers.
  3. **Oracle 3 — `PARI/GP` (`gp`) + `SymPy 1.12`:** Independent dual-oracle cross-checking of `ExactLinAlg` over `Rational` and `IntInf` — verifying exact `mathnf` (Column HNF), `matsnf` (SNF invariant factors), `matdet`, `matker`, `charpoly`, and `rref` on dense, rank-deficient, rectangular, and large-entry integer matrices!
  4. **Oracle 4 — `mpmath 1.2` + Rune `lib/realinf` (`BallLinAlg`):** High-precision (100-digit / 333-bit certified ball) ground truth for ill-conditioned Hilbert/Wilkinson/Kahan/Frank matrices, `expm`/`logm`/`sqrtm`, and catastrophic-cancellation pairwise sums/norms!

---

## Detailed Milestone Specifications (`M0`–`M16`)

### `M0` — Roadmap Approval & Promotion
- **Deliverable:** `docs/plans/lib/tensor.md` committed after owner `/grill-me` sign-off (`D1`–`D11`).

### `M1` — `TensorError`, `Float16`/`BFloat16` & `TensorDtype`
- **Files:** `lib/tensor/library.build`, `lib/tensor/README.md`, `tensor_error{_sig,}.sml`, `tensor_float16.sml`, `tensor_dtype{_sig,}.sml`.
- **Gate:** Exhaustive $65{,}536$-pattern `Float16` & `BFloat16` bit/RNE tests, NEP-50 promotion table tests, generative prism ID uniqueness for custom `boxed`/`ring`/`field` dtypes.

### `M2` — Core Strided Storage, Views, `Tensor.Mut` & `DynTensor`
- **Files:** `tensor_storage.sml`, `tensor_sig.sml`, `tensor.sml` (core), `dyn_tensor{_sig,}.sml`.
- **Gate:** Unit + QuickCheck tests for all 17 built-in + custom boxed dtypes, 0-D scalar and zero-size dimensions, negative/zero strides, C/F contiguity, `PyArray_AttemptNoCopyReshape` zero-copy check, `Mut` isolation & view aliasing, `DynTensor` NEP-50 promotion.

### `M3` — Advanced Indexing, Ufuncs, Pairwise Reductions, Sorting, Random & ML Helpers
- **Files:** Expand `tensor.sml` (indexing, ufuncs, pairwise/Kahan + `nan*` reductions, `sort`/`argsort`/`topk`/`searchsorted`/`unique`, `lib/random` + Xavier/Kaiming, `logsumexp`/`softmax`/`logSoftmax`, `im2col`/`col2im`).
- **Gate:** QuickCheck laws vs. naive reference loops across non-contiguous/negative-stride/broadcast inputs; cancellation accuracy tests for pairwise sum & Welford variance; `im2col`/`col2im` exact adjoint identity.

### `M4` — Pure-SML BLAS Levels 1–3 & `BLAS_BACKEND` Hooks
- **Files:** `blas_sig.sml`, `blas.sml`.
- **Gate:** All Level 1–3 ops across `F64`, `F32`, `C128`, `C64` + generic ring (`IntInf`/`Rational`/boxed), blocked GEMM parity vs. naive reference across arbitrary shapes (including edge sizes $1, 2, 3, 4, 5, 63, 64, 65, 128$, rectangular, transposed, conjugated, zero-size), batched 3D+ `matmul`/`bmm`, `withBackend` interception + exception safety.

### `M5` — `Einsum` DSL & Contraction Path Optimizer
- **Files:** `einsum_sig.sml`, `einsum.sml`.
- **Gate:** Parser coverage (explicit, implicit, ellipsis, traces, diagonals, repeated indices, errors), `Naive`/`Greedy`/`Optimal` equivalence on 2–10 operand tensor networks, verified FLOP reduction of `Optimal`/`Greedy` vs. `Naive` on matrix-chain and attention-like contractions, `tensordot`/`kron`/`outer`/`inner`.

### `M6` — LAPACK Part 1 (Direct Solvers, Factorizations & Orthogonal Decompositions)
- **Files:** `lapack_core.sml`, `lapack_sig.sml`, `lapack.sml`.
- **Gate:** LU (`lu`/`solve`/`inv`/`det`/`slogdet`), Cholesky (`cholesky`/`choleskySolve`/`choleskyInv`), Bunch-Kaufman `ldlt`, `solveTriangular`, `solveTridiagonal`, `solveSpdTridiagonal`, `solveBanded`, `qr`, `qrPivoted`, `lq`, `rq` across `F64`/`F32`/`C128`/`C64` + batched 3D+ with backward-error residual checks and `NonFiniteInput`/`SingularMatrix`/`NotPositiveDefinite` edge cases.

### `M7` — LAPACK Part 2 (SVD, Least Squares & Symmetric/Hermitian + Generalized Symmetric EVD)
- **Files:** `lapack_spectral.sml`.
- **Gate:** Bidiagonal QR SVD + Jacobi SVD (`svd`/`svdvals`/`pinv`/`matrixRank`/`cond`), rank-deficient & over/under-determined `lstsq`, symmetric/Hermitian `eigh`/`eigvalsh` and generalized `eighGen` (all 3 `itype` modes) across real & complex + batched, including repeated eigenvalues, zero matrices, tall/wide matrices, and Wilkinson/Hilbert test matrices.

### `M8` — LAPACK Part 3 (General Schur/EVD, Generalized QZ & Matrix Functions)
- **Files:** `lapack_qz.sml`, `lapack_func.sml`.
- **Gate:** `schurReal`/`schurComplex`/`schurF32`/`schurC64`, `eig*`/`eigvals*`, `qzReal`/`qzComplex`, `eigGen`/`eigGenComplex` (including defective Jordan blocks, complex-conjugate pairs, singular/infinite-eigenvalue pencils $\beta_i = 0$), and `expm`/`logm`/`sqrtm`/`matrixPower`/`polar`/`sylvester`/`lyapunovContinuous`/`lyapunovDiscrete` with reconstruction residuals.

### `M9` — `ExactLinAlg` (Exact Field Linear Algebra + `IntInf` HNF & SNF)
- **Files:** `exact_linalg_sig.sml`, `exact_linalg.sml`.
- **Gate:** Exact `Rational` and custom finite-field `GF(p)` tests (`rref`, `lu`, `det`, `inv`, `solve`, `solveAll`, `nullspace`, `colspace`, Cayley-Hamilton `charPoly`), fraction-free Bareiss, Row & Column `hnf`/`hnfWithTransform` ($UA = H$, $|\det U| = 1$, canonical pivot bounds), `snf`/`snfWithTransforms` ($UAV = S$, $d_i \mid d_{i+1}$, unimodular $U, V$), `intKernel`, `saturate` — including adversarial matrices that cause naive HNF/SNF coefficient explosion!

### `M10` — `TensorNpy`, `TensorPretty` & `TensorRepl`
- **Files:** `tensor_npy{_sig,}.sml`, `tensor_pretty{_sig,}.sml`, `tensor_repl{_sig,}.sml`.
- **Gate:** Round-trip `.npy` v1.0/v2.0/v3.0 across all 15 unboxed dtypes, big/little-endian, C/F order, 0-D and zero-size arrays; `TensorPretty` alignment/truncation/ellipsis goldens; `rune-repl --library tensor` automatic pretty-printing verification.

### `M11` — Companion Library `lib/tensor/io`
- **Files:** `lib/tensor/io/library.build`, `lib/tensor/io/README.md`, `tensor_npz{_sig,}.sml`, `tensor_safetensors{_sig,}.sml`, `tensor_bridge{_sig,}.sml`.
- **Gate:** `.npz` compressed & uncompressed round-trip; `.safetensors` strict spec validation (including `F16`/`BF16`, metadata, overlap rejection); lossless round-trips for `Image.t`, `Audio.t`, zero-copy `RelCol.col_data`, and `RealBall`/`ComplexBall` + `BallLinAlg`.

### `M12` — `lib/math` (`LinAlg`) Coherent Refactoring
- **Files:** `lib/math/library.build`, `lib/math/linalg_sig.sml`, `lib/math/linalg.sml`, `lib/math/README.md`.
- **Gate:** Zero duplicated dense solver code in `lib/math/linalg.sml`; `LinAlg.toTensor`/`fromTensor` tested; all `tests/lib/math/` suites and all 13 `lib/math`-dependent library suites pass cleanly (`bin/rune-test run --level milestone --component math --changed`).

### `M13` — Comprehensive Unit, QuickCheck, Residual & 16 MiB Bomb Proof Suites
- **Files:** `tests/lib/tensor/*.sml`, `tests/lib/tensor/io/*.sml`, `tests/runner/tensor-bomb-bound.sml`.
- **Gate:** All unit, property, residual, and HNF/SNF certificate suites green; `lib/tensor/@bomb-bound` passes under `runevm --heap 16M` rejecting 10+ `.npy`/`.npz`/`.safetensors`/stride/einsum bombs.

### `M14` — 4-Oracle Conformance Runner (`bin/rune-external tensorconf`)
- **Files:** `tests/runner/tensorconf.sml`, `tests/runner/tensor-blas-oracle.c`, `tests/runner/external-main.sml`.
- **Gate:** `bin/rune-external tensorconf --no-oracle` passes offline; `bin/rune-external tensorconf --require-oracles` passes 100% live against NumPy 1.26 / SciPy 1.11, compiled C `libblas`+`liblapack`, PARI/GP + SymPy 1.12, and `mpmath 1.2` / `lib/realinf`.

### `M15` — Standalone Examples (`examples/tensor/`, `RuneOnly`) & Pure-SML Benchmarks
- **Examples (`6` standalone builds in `examples/tensor/`):**
  1. `examples/tensor/svd_pca_compression.build` — Load/generate image via `TensorBridge`, compress via thin `Lapack.svd` low-rank approximation, compute Frobenius/PSNR error, and export PNG/SVG comparison.
  2. `examples/tensor/einsum_tensor_network.build` — Compare `Naive` vs. `Greedy` vs. `Optimal` `Einsum.plan` FLOPs on multi-head attention and 4-node matrix-product-state contractions, verifying identical outputs.
  3. `examples/tensor/control_qz_expm.build` — Continuous-time LTI state-space analysis using `Lapack.expm`, `Lapack.qzReal`/`eigGen` generalized poles, and `Lapack.lyapunovContinuous` controllability Gramian.
  4. `examples/tensor/exact_hnf_snf_lattice.build` — Solve linear Diophantine systems $Ax = b$ over $\mathbb{Z}$ and compute abelian group invariants $\mathbb{Z}^n / A\mathbb{Z}^m$ via `ExactLinAlg.hnfWithTransform` and `snfWithTransforms`, checking unimodular certificates.
  5. `examples/tensor/safetensors_mlp_inference.build` — Load quantized `F16`/`BF16`/`F32` weights from `.safetensors` (`TensorSafetensors`) and `.npz` (`TensorNpz`), run a batched MLP + `softmax` forward pass using `Blas.gemm` and `Tensor.softmax`, and round-trip predictions to `.npy`.
  6. `examples/tensor/audio_image_plot_pipeline.build` — End-to-end integration with `lib/tensor/io`, `lib/image`, `lib/audio`, `lib/math`, and `lib/plot`: bridge `Audio.t` → `Tensor.f64`, compute sliding-window frames via `Tensor.unfold` + `Einsum`, verify against `LinAlg.toTensor`, and plot spectrum/PCA projection.
- **Benchmarks (`tests/lib/tensor/bench.sml`):** Deterministic pure-SML timing & allocation baselines for contiguous elementwise ops, blocked `dgemm` ($64^3, 128^3, 256^3$), `lu`/`qr`/`svd`/`eigh`, `einsum`, and `hnf`/`snf`.

### `M16` — Repository Wiring, `runedoc` Parity & Final Verification
- **Wiring Checklist:**
  - `Makefile`: add `tensor` and `tensor/io` to `REPL_LIBS`, add `--library-docs` & `--library-page` entries for `tensor` and `tensor/io` (and add `--library-docs tensor ../tensor` to `math`), add `tests/runner/tensorconf.sml` to `EXTERNAL_SRCS` and `--library tensor --library tensor/io` to `bin/rune-external`.
  - `tests/runner/tools.sml`: add `"tensor"` and `"tensor/io"` to library dependency map and `replLibs`, update `"math"` deps to `["collections", "tensor"]`, wire `lib-tensor-bomb-bound` (`tests/runner/tensor-bomb-bound.sml`), and register all `tests/lib/tensor/*` and `tests/lib/tensor/io/*` suites.
  - `tests/runner/components.tsv`: map `lib/tensor/io/*`, `tests/lib/tensor/io/*`, `lib/tensor/*`, `tests/lib/tensor/*`, `examples/tensor/*`, `tests/runner/tensor*`.
  - `tests/runner/exampleprojects.sml`: register all 6 `examples/tensor/*.build` entries as `RuneOnly`.
  - `docs/lib/tensor/`, `docs/lib/tensor/io/`, `docs/lib/math/`, `docs/lib/README.md`: regenerate via `make docs && make check-docs`.
  - `AGENTS.md`: note `lib/tensor`, `lib/tensor/io`, and `tensorconf` where library conventions are listed (keeping `libhosts.sml` untouched).
- **Final Verification Gates** (executed under WSL2 `systemd-run --user --scope -p MemoryHigh=18G -p MemoryMax=22G -p MemorySwapMax=4G` with `-j 6`):
  - `make docs && make check-docs`
  - `bin/rune-test run --level milestone --component tensor --changed`
  - `bin/rune-test run --level milestone --component math --changed`
  - `bin/rune-external tensorconf --no-oracle`
  - `bin/rune-external tensorconf --require-oracles`

---

## References

- **Rune Codebase & Plans:** `docs/plans/lib/missing1.md` (`CAP-A048`), `docs/plans/math/math.md`, `docs/plans/math/pari.md`, `docs/plans/lib/realinf.md`, `docs/plans/lib/audio.md`, `docs/plans/lib/image.md`, `docs/plans/lib/plot.md`, `lib/basis/mono_real.sml`, `lib/basis/runereals.sml`, `lib/math/linalg_sig.sml`, `lib/relation/rel_col_sig.sml`, `lib/realinf/real_inf_repl_sig.sml`.
- **Numerical Linear Algebra & Matrix Computations:**
  - Golub & Van Loan (2013), *Matrix Computations* (4th ed., Johns Hopkins University Press) — LU, Cholesky, Bunch-Kaufman, Householder/WY QR, Golub-Kahan-Reinsch SVD, Francis double-shift QR, Moler-Stewart QZ, Sylvester/Bartels-Stewart.
  - Anderson et al. (1999), *LAPACK Users' Guide* (3rd ed., SIAM) & Netlib LAPACK 3.12 reference specifications.
  - Higham (2002), *Accuracy and Stability of Numerical Algorithms* (2nd ed., SIAM); Higham (2005/2009), *The Scaling and Squaring Method for the Matrix Exponential Revisited*; Deadman, Higham & Ralha (2013), *Blocked Schur Algorithms for Computing the Matrix Square Root*.
  - Demmel & Kahan (1990), *Accurate Singular Values of Bidiagonal Matrices*; Demmel & Veselić (1992), *Jacobi's Method is More Accurate than QR*.
  - Goto & van de Geijn (2008), *Anatomy of High-Performance Matrix Multiplication* (ACM TOMS); Van Zee & van de Geijn (2015), *BLIS: A Framework for Rapidly Instantiating BLAS Functionality*.
- **Exact Integer & Field Linear Algebra:**
  - Cohen (1993), *A Course in Computational Algebraic Number Theory* (Springer GTM 138) — Column HNF (`mathnf`), SNF (`matsnf`), integer kernels & lattice saturation.
  - Kannan & Bachem (1979), *Polynomial Algorithms for Computing the Smith and Hermite Normal Forms of an Integer Matrix* (SIAM J. Comput.); Havas, Majewski & Matthews (1998), *Extended GCD and Hermite Normal Form Algorithms via Lattice Basis Reduction*; Berkowitz (1984), *On Computing the Determinant in Small Parallel Time Using a Small Number of Processors*.
- **Array APIs, Einsum & Binary Formats:**
  - Consortium for Python Data API Standards (2024), *Python Array API Standard* & NumPy NEP 50 (*Promotion rules for Python scalars*).
  - Smith & Gray (2018), *`opt_einsum` — A Python package for optimizing contraction order for einsum-like expressions* (JOSS).
  - NumPy `.npy` Format Specification v1.0 / v2.0 / v3.0 (NEP 1); HuggingFace Safetensors Binary Format Specification; IEEE 754-2008 binary16 & Google Brain bfloat16 specifications.
