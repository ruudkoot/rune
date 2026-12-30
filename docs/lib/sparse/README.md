# Sparse Linear Algebra &amp; N-D Sparse Tensors

Pure Standard ML '97 multi-format sparse matrices, N-D sparse tensors,
SuiteSparse-class direct solvers, Krylov and AMG iterative solvers, spectral
solvers, matrix functions, and exact sparse linear algebra.

Provides [`SparseError`](str/SparseError.md), [`SparseLimits`](str/SparseLimits.md), and [`SparseBackend`](str/SparseBackend.md) for structured diagnostics,
pre-allocation limits, and native accelerator dispatch; [`SparseMat`](str/SparseMat.md),
[`SparseBuild`](str/SparseBuild.md), [`DynSparse`](str/DynSparse.md), and [`LinearOp`](str/LinearOp.md) for CSR/CSC/COO/BSR/BSC/DIA
matrices, incremental builders, sparse algebra, and matrix-free operators;
[`SparseTensor`](str/SparseTensor.md) and [`SparseTns`](str/SparseTns.md) for N-D COO/CSF tensors, `ttm`, and MTTKRP;
[`SparseOrder`](str/SparseOrder.md) for AMD, COLAMD, RCM, Nested Dissection, `dmperm`, and MC64/Ruiz
equilibration; [`SparseChol`](str/SparseChol.md), [`SparseLdlt`](str/SparseLdlt.md), [`SparseLu`](str/SparseLu.md), [`SparseQr`](str/SparseQr.md), and
[`SparseDirect`](str/SparseDirect.md) for direct factorizations; [`SparsePrecond`](str/SparsePrecond.md) and [`SparseKrylov`](str/SparseKrylov.md)
for incomplete factorizations, SPAI, Ruge-Stuben/Smoothed Aggregation AMG, and
Krylov solvers; [`SparseEigen`](str/SparseEigen.md) and [`SparseFunc`](str/SparseFunc.md) for `eigsh`/`eigs`/`svds` and
Al-Mohy-Higham `expmv`; [`SparseExact`](str/SparseExact.md) for Markowitz LU, Wiedemann, and Dixon
rational lifting; and [`SparseMtx`](str/SparseMtx.md), [`SparseHb`](str/SparseHb.md), [`SparsePretty`](str/SparsePretty.md), and [`SparseRepl`](str/SparseRepl.md)
for scientific text codecs and REPL formatting.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Numerical computing and statistics

| Signature |  |
| --- | --- |
| [`DYN_SPARSE`](sig/DYN_SPARSE.md) | Dynamically-typed existential 2-D sparse matrix wrapper with NEP-50 dtype promotion for heterogeneous scientific I/O and pipelines. |
| [`LINEAR_OP`](sig/LINEAR_OP.md) | Matrix-free algebraic linear operators (`'a LinearOp.t`) unifying sparse matrices, dense matrices, diagonal operators, function callbacks, and Higham-Tisseur block 1-norm estimation (`onenormest`). |
| [`SPARSE_BACKEND`](sig/SPARSE_BACKEND.md) | Pluggable sparse accelerator backend hook registry with pure-SML fallback. |
| [`SPARSE_BUILD`](sig/SPARSE_BUILD.md) | Incremental mutable sparse matrix builders (`CooBuilder`, `Dok`, `Lil`) producing immutable [`SparseMat.t`](sig/SPARSE_MAT.md#type-t) matrices. |
| [`SPARSE_CHOL`](sig/SPARSE_CHOL.md) | Supernodal BLAS-3 and simplicial sparse Cholesky factorization (`P A P^H = L L^H`) for symmetric/Hermitian positive-definite matrices, supporting real (`F64`, `F32`) and complex (`C128`, `C64`) dtypes, symbolic/numeric split, iterative refinement, and Davis-Hager rank-1 updates and downdates. |
| [`SPARSE_DIRECT`](sig/SPARSE_DIRECT.md) | Unified direct sparse solver dispatcher selecting among Supernodal Cholesky ([`SparseChol`](str/SparseChol.md)), indefinite Bunch-Kaufman LDL^H ([`SparseLdlt`](str/SparseLdlt.md)), Gilbert-Peierls and KLU BTF-LU ([`SparseLu`](str/SparseLu.md)), and sparse Householder QR ([`SparseQr`](str/SparseQr.md)), with optional [`SparseBackend`](str/SparseBackend.md) F64 solve hooks and 1-norm condition estimation. |
| [`SPARSE_EIGEN`](sig/SPARSE_EIGEN.md) | Sparse symmetric/Hermitian eigensolvers (`eigsh` Thick-Restart Lanczos and `lobpcg`), general non-symmetric Krylov-Schur eigensolver (`eigs`), FEAST contour-integration eigensolvers (`feastHermitian`, `feastGeneral`, `feastGenHermitian`, `feastGenGeneral`), sparse quadratic and polynomial eigensolvers (`sparseQep`, `sparsePep`), pure step-state reverse-communication ARPACK and FEAST drivers, and sparse SVD (`svds`, `svdsRandomized`). |
| [`SPARSE_ERROR`](sig/SPARSE_ERROR.md) | Structured diagnostic error codes and exception shared across `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`. |
| [`SPARSE_EXACT`](sig/SPARSE_EXACT.md) | Exact and algebraic sparse linear algebra over `Rational.t`, prime fields GF(p), GF(2), and open `TensorDtype.field` witnesses, including Markowitz-pivoted sparse LU/RREF, structured Gaussian elimination, scalar and block Wiedemann solvers, and Dixon p-adic lifting. |
| [`SPARSE_FUNC`](sig/SPARSE_FUNC.md) | Sparse matrix exponential action (`expmv` via Al-Mohy and Higham 2011) and Krylov matrix-function action `f(t A) v` (`Exp`, `Phi`, `Sqrt`, `CosSqrt`, `SincSqrt`, and `Custom`) across `F64`, `F32`, `C128`, and `C64`. |
| [`SPARSE_HB`](sig/SPARSE_HB.md) | Streaming Harwell-Boeing and Rutherford-Boeing (`.hb` / `.rb`) sparse matrix reader and writer with Fortran `I`/`E`/`D`/`F` format descriptors, pre-allocation resource limits, pointer/index validation, finite-input checks, and optional dense right-hand side support. |
| [`SPARSE_KRYLOV`](sig/SPARSE_KRYLOV.md) | Matrix-free Krylov iterative solvers for SPD, symmetric/Hermitian indefinite, general non-symmetric, and rectangular damped least-squares systems over `'a LinearOp.t` across `F64`, `F32`, `C128`, and `C64`. |
| [`SPARSE_KRYLOV_REV`](sig/SPARSE_KRYLOV_REV.md) | Pure immutable step-state reverse-communication Krylov linear solvers matching NAG Mark 31.1 Chapter `F11` (`f11bd`/`f11be`/`f11bf`, `f11gd`/`f11ge`/`f11gf`, `f11br`/`f11bs`, `f11gr`/`f11gs`). |
| [`SPARSE_LDLT`](sig/SPARSE_LDLT.md) | Sparse symmetric and Hermitian indefinite LDL^T / LDL^H factorization (`P A P^H = L D L^H`) with Davis 1x1 and Sparse Bunch-Kaufman / Duff-Reid 1x1 and 2x2 pivoting, exact Sylvester inertia, overflow-safe `slogdet`, symbolic/numeric split, and optional iterative refinement. |
| [`SPARSE_LIMITS`](sig/SPARSE_LIMITS.md) | Pre-allocation and factorization resource limits shared across `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`. |
| [`SPARSE_LU`](sig/SPARSE_LU.md) | Unsymmetric sparse LU factorization combining Gilbert-Peierls left-looking sparse LU with partial threshold pivoting and KLU-style BTF block-triangular decomposition, optional MC64/Ruiz equilibration, symbolic/numeric reuse, iterative refinement, and Hager-Higham 1-norm condition estimation. |
| [`SPARSE_MAT`](sig/SPARSE_MAT.md) | Witness-typed multi-format 2-D sparse matrices (`CSR`, `CSC`, `COO`, `BSR`, `BSC`, `DIA`) supporting all 17 built-in and open boxed `TensorDtype`s, explicit structural zero preservation, Gustavson SpGEMM, SpADD, SpMV/SpMM, Kronecker products, slicing, and matrix norms. |
| [`SPARSE_MTX`](sig/SPARSE_MTX.md) | Streaming NIST Matrix Market (`.mtx`) reader and writer with O(1) header inspection, pre-allocation resource limits (`maxFormatBytes`, `maxDim`, `maxNnz`, `maxDenseBytes`), symmetry validation, and explicit zero preservation. |
| [`SPARSE_ORDER`](sig/SPARSE_ORDER.md) | Fill-reducing matrix orderings (AMD, COLAMD, RCM, multilevel Nested Dissection), Dulmage-Mendelsohn BTF decomposition, MC64/Ruiz equilibration, and Davis symbolic elimination-tree analysis (`etree`, `postorder`, `colCounts`, `rowCounts`, `reach`, `symbolicCholesky`, `symbolicQr`). |
| [`SPARSE_PRECOND`](sig/SPARSE_PRECOND.md) | Sparse matrix preconditioners including Jacobi, Block Jacobi, SOR/SSOR, IC(0)/MIC/ICT, ILU(0)/ILU(k)/ILUT/ILUTP, matrix-free Chebyshev polynomials, SPAI approximate inverses, Ruge-Stuben and Smoothed Aggregation AMG, and overlapping Additive / Restricted Additive Schwarz domain decomposition. |
| [`SPARSE_PRETTY`](sig/SPARSE_PRETTY.md) | Pretty-printing and ASCII/Unicode visualization for sparse matrices, dynamically-typed sparse matrices, N-D sparse tensors, direct solver factorizations, and Krylov convergence traces via `lib/pretty`. |
| [`SPARSE_QR`](sig/SPARSE_QR.md) | Left-looking sparse Householder QR factorization (`A P = Q R`) with implicit `V` Householder storage in compressed CSC, `R` in CSC, column-ordering and `rankTol` rank detection, overdetermined least-squares, and underdetermined minimum-norm solves for real (`F64`, `F32`) and complex (`C128`, `C64`) sparse matrices. |
| [`SPARSE_REPL`](sig/SPARSE_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for `'a SparseMat.t`, [`DynSparse.t`](sig/DYN_SPARSE.md#type-t), and `'a SparseTensor.t`. |
| [`SPARSE_TENSOR`](sig/SPARSE_TENSOR.md) | Witness-typed arbitrary-rank N-D sparse tensors (`COO` and `CSF` formats) with canonical sorting, duplicate summation, explicit zero preservation, mode-n unfolding/folding, tensor-times-vector (`ttv`), tensor-times-matrix (`ttm`), `mttkrp` with CSF fiber-level product caching, and contractions. |
| [`SPARSE_TNS`](sig/SPARSE_TNS.md) | Streaming 1-based FROSTT `.tns` sparse tensor reader and writer with pre-allocation resource limits (`maxFormatBytes`, `maxTensorRank`, `maxDim`, `maxNnz`) and finite-input validation. |

---

<sub>Generated by runedoc; do not edit.</sub>
