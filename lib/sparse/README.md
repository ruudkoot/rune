# Sparse Linear Algebra & N-D Sparse Tensors

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 multi-format sparse matrices, N-D sparse tensors,
SuiteSparse-class direct solvers, Krylov and AMG iterative solvers, spectral
solvers, matrix functions, and exact sparse linear algebra.

Provides `SparseError`, `SparseLimits`, and `SparseBackend` for structured diagnostics,
pre-allocation limits, and native accelerator dispatch; `SparseMat`,
`SparseBuild`, `DynSparse`, and `LinearOp` for CSR/CSC/COO/BSR/BSC/DIA
matrices, incremental builders, sparse algebra, and matrix-free operators;
`SparseTensor` and `SparseTns` for N-D COO/CSF tensors, `ttm`, and MTTKRP;
`SparseOrder` for AMD, COLAMD, RCM, Nested Dissection, `dmperm`, and MC64/Ruiz
equilibration; `SparseChol`, `SparseLdlt`, `SparseLu`, `SparseQr`, and
`SparseDirect` for direct factorizations; `SparsePrecond` and `SparseKrylov`
for incomplete factorizations, SPAI, Ruge-Stuben/Smoothed Aggregation AMG, and
Krylov solvers; `SparseEigen` and `SparseFunc` for `eigsh`/`eigs`/`svds` and
Al-Mohy-Higham `expmv`; `SparseExact` for Markowitz LU, Wiedemann, and Dixon
rational lifting; and `SparseMtx`, `SparseHb`, `SparsePretty`, and `SparseRepl`
for scientific text codecs and REPL formatting.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
