# Structures and what they implement

[Sparse Linear Algebra &amp; N-D Sparse Tensors](README.md)

Every public structure of the library, with the signature it says it implements. Each has a page of
its own, which shows its members with the types it gives them; the signature's page says what they
mean. A signature of *none* means that no signature of the library names the structure: its own page
is then the only place it is described. *in* before a signature means that the signature of the
structure around it specifies this one.

`:>` before a signature means that the source seals the structure with it, so that its types are its
own; `:` that it matches it, which the test suite checks. Either way a program sees the members that
the signature names and no others.

| Structure |  | Signature | Realisations |  | Source |
| --- | --- | --- | --- | --- | --- |
| [`DynSparse`](str/DynSparse.md) | :> | [`DYN_SPARSE`](sig/DYN_SPARSE.md) |  |  | [lib/sparse/dyn\_sparse.sml](../../../lib/sparse/dyn_sparse.sml) |
| [`LinearOp`](str/LinearOp.md) | :> | [`LINEAR_OP`](sig/LINEAR_OP.md) |  |  | [lib/sparse/linear\_op.sml](../../../lib/sparse/linear_op.sml) |
| [`SparseBackend`](str/SparseBackend.md) | :> | [`SPARSE_BACKEND`](sig/SPARSE_BACKEND.md) |  |  | [lib/sparse/sparse\_backend.sml](../../../lib/sparse/sparse_backend.sml) |
| [`SparseBuild`](str/SparseBuild.md) | :> | [`SPARSE_BUILD`](sig/SPARSE_BUILD.md) |  |  | [lib/sparse/sparse\_build.sml](../../../lib/sparse/sparse_build.sml) |
| [`SparseBuild.CooBuilder`](str/SparseBuild.CooBuilder.md) | *in* | [`SPARSE_BUILD`](sig/SPARSE_BUILD.md) |  |  | [lib/sparse/sparse\_build.sml](../../../lib/sparse/sparse_build.sml) |
| [`SparseBuild.Dok`](str/SparseBuild.Dok.md) | *in* | [`SPARSE_BUILD`](sig/SPARSE_BUILD.md) |  |  | [lib/sparse/sparse\_build.sml](../../../lib/sparse/sparse_build.sml) |
| [`SparseBuild.Lil`](str/SparseBuild.Lil.md) | *in* | [`SPARSE_BUILD`](sig/SPARSE_BUILD.md) |  |  | [lib/sparse/sparse\_build.sml](../../../lib/sparse/sparse_build.sml) |
| [`SparseChol`](str/SparseChol.md) | :> | [`SPARSE_CHOL`](sig/SPARSE_CHOL.md) |  |  | [lib/sparse/sparse\_chol.sml](../../../lib/sparse/sparse_chol.sml) |
| [`SparseDirect`](str/SparseDirect.md) | :> | [`SPARSE_DIRECT`](sig/SPARSE_DIRECT.md) |  |  | [lib/sparse/sparse\_direct.sml](../../../lib/sparse/sparse_direct.sml) |
| [`SparseEigen`](str/SparseEigen.md) | :> | [`SPARSE_EIGEN`](sig/SPARSE_EIGEN.md) |  |  | [lib/sparse/sparse\_eigen.sml](../../../lib/sparse/sparse_eigen.sml) |
| [`SparseError`](str/SparseError.md) | :> | [`SPARSE_ERROR`](sig/SPARSE_ERROR.md) |  |  | [lib/sparse/sparse\_error.sml](../../../lib/sparse/sparse_error.sml) |
| [`SparseExact`](str/SparseExact.md) | :> | [`SPARSE_EXACT`](sig/SPARSE_EXACT.md) |  |  | [lib/sparse/sparse\_exact.sml](../../../lib/sparse/sparse_exact.sml) |
| [`SparseFunc`](str/SparseFunc.md) | :> | [`SPARSE_FUNC`](sig/SPARSE_FUNC.md) |  |  | [lib/sparse/sparse\_func.sml](../../../lib/sparse/sparse_func.sml) |
| [`SparseHb`](str/SparseHb.md) | :> | [`SPARSE_HB`](sig/SPARSE_HB.md) |  |  | [lib/sparse/sparse\_hb.sml](../../../lib/sparse/sparse_hb.sml) |
| [`SparseKrylov`](str/SparseKrylov.md) | :> | [`SPARSE_KRYLOV`](sig/SPARSE_KRYLOV.md) |  |  | [lib/sparse/sparse\_krylov.sml](../../../lib/sparse/sparse_krylov.sml) |
| [`SparseKrylovRev`](str/SparseKrylovRev.md) | :> | [`SPARSE_KRYLOV_REV`](sig/SPARSE_KRYLOV_REV.md) |  |  | [lib/sparse/sparse\_krylov\_rev.sml](../../../lib/sparse/sparse_krylov_rev.sml) |
| [`SparseLdlt`](str/SparseLdlt.md) | :> | [`SPARSE_LDLT`](sig/SPARSE_LDLT.md) |  |  | [lib/sparse/sparse\_ldlt.sml](../../../lib/sparse/sparse_ldlt.sml) |
| [`SparseLimits`](str/SparseLimits.md) | :> | [`SPARSE_LIMITS`](sig/SPARSE_LIMITS.md) |  |  | [lib/sparse/sparse\_limits.sml](../../../lib/sparse/sparse_limits.sml) |
| [`SparseLu`](str/SparseLu.md) | :> | [`SPARSE_LU`](sig/SPARSE_LU.md) |  |  | [lib/sparse/sparse\_lu.sml](../../../lib/sparse/sparse_lu.sml) |
| [`SparseMat`](str/SparseMat.md) | :> | [`SPARSE_MAT`](sig/SPARSE_MAT.md) |  |  | [lib/sparse/sparse\_mat.sml](../../../lib/sparse/sparse_mat.sml) |
| [`SparseMtx`](str/SparseMtx.md) | :> | [`SPARSE_MTX`](sig/SPARSE_MTX.md) |  |  | [lib/sparse/sparse\_mtx.sml](../../../lib/sparse/sparse_mtx.sml) |
| [`SparseOrder`](str/SparseOrder.md) | :> | [`SPARSE_ORDER`](sig/SPARSE_ORDER.md) |  |  | [lib/sparse/sparse\_order.sml](../../../lib/sparse/sparse_order.sml) |
| [`SparsePrecond`](str/SparsePrecond.md) | :> | [`SPARSE_PRECOND`](sig/SPARSE_PRECOND.md) |  |  | [lib/sparse/sparse\_precond.sml](../../../lib/sparse/sparse_precond.sml) |
| [`SparsePretty`](str/SparsePretty.md) | :> | [`SPARSE_PRETTY`](sig/SPARSE_PRETTY.md) |  |  | [lib/sparse/sparse\_pretty.sml](../../../lib/sparse/sparse_pretty.sml) |
| [`SparseQr`](str/SparseQr.md) | :> | [`SPARSE_QR`](sig/SPARSE_QR.md) |  |  | [lib/sparse/sparse\_qr.sml](../../../lib/sparse/sparse_qr.sml) |
| [`SparseRepl`](str/SparseRepl.md) | :> | [`SPARSE_REPL`](sig/SPARSE_REPL.md) |  |  | [lib/sparse/sparse\_repl.sml](../../../lib/sparse/sparse_repl.sml) |
| [`SparseTensor`](str/SparseTensor.md) | :> | [`SPARSE_TENSOR`](sig/SPARSE_TENSOR.md) |  |  | [lib/sparse/sparse\_tensor.sml](../../../lib/sparse/sparse_tensor.sml) |
| [`SparseTns`](str/SparseTns.md) | :> | [`SPARSE_TNS`](sig/SPARSE_TNS.md) |  |  | [lib/sparse/sparse\_tns.sml](../../../lib/sparse/sparse_tns.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
