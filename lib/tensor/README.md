# N-dimensional tensors, BLAS/LAPACK, einsum, and exact linear algebra

<!-- Area: Mathematics, time, and finance -->

Pure Standard ML N-dimensional strided unboxed and exact/boxed tensors,
NumPy-compatible broadcasting and views, Einstein summation contraction with
path optimization, pure-SML BLAS Levels 1-3 and LAPACK with pluggable backend
hooks, exact field and `IntInf` Hermite/Smith normal forms, NumPy `.npy`
codecs, and REPL pretty-printing.

Provides `TensorError` for structured diagnostics and pre-allocation resource
limits; `TensorDtype` for IEEE-754 binary16 `Float16`, `BFloat16`, complex
scalars, all 17 built-in hardware and exact witnesses, open boxed algebraic
dtypes, and NEP-50 promotion rules; `Tensor` and `Tensor.Mut` for immutable
strided views and explicit mutable buffers; and `DynTensor` for
dynamically-typed tensor dispatch.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
