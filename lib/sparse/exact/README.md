# Exact Sparse Linear Algebra Core

<!-- Area: Mathematics -->

Pure, lightweight exact sparse linear algebra over `RingCtx` with zero I/O,
pretty-printing, or tensor dependencies (`SparseExactCore`).

Provides immutable 0-based Compressed Sparse Row (`csr`) matrices, Gustavson
SpGEMM, Markowitz-pivoted exact sparse LU and reduced row echelon form
(`echelonForm`), fill-bounded structured Gaussian elimination (`structuredGe`),
Las Vegas scalar and block Wiedemann solvers (including 64-bit `Word64`
bit-packed GF(2) Block Wiedemann), exact Dixon p-adic lifting with rational
reconstruction and certification, and exact sparse integer row Hermite Normal
Form, ascending Smith Normal Form elementary divisors, and modular linear
solvers following Rune's global row-vector convention (`x * A = b`).

This library is Rune-only and depends only on `collections`, `random`,
`rational`, and `math/algebra`.
