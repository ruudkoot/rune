# signature SPARSE_BACKEND

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_BACKEND**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_backend\_sig.sml](../../../../lib/sparse/sparse_backend_sig.sml) |

## Synopsis

```sml
signature SPARSE_BACKEND
structure SparseBackend :> SPARSE_BACKEND
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseBackend`](../str/SparseBackend.md) | Pluggable sparse accelerator backend hook registry with pure-SML fallback. | [lib/sparse/sparse\_backend.sml](../../../../lib/sparse/sparse_backend.sml) |

Pluggable sparse accelerator backend hook registry with pure-SML fallback.

## Interface

<pre>
signature SPARSE_BACKEND =
sig
  type <a href="#type-csr_f64_desc">csr_f64_desc</a> = {
    <a href="#fld-csr_f64_desc.nrows">nrows</a> : int,
    <a href="#fld-csr_f64_desc.ncols">ncols</a> : int,
    <a href="#fld-csr_f64_desc.rowptr">rowPtr</a> : int vector,
    <a href="#fld-csr_f64_desc.colidx">colIdx</a> : int vector,
    <a href="#fld-csr_f64_desc.values">values</a> : RealVector.vector
  }
  type <a href="#type-csr_c128_desc">csr_c128_desc</a> = {
    <a href="#fld-csr_c128_desc.nrows">nrows</a> : int,
    <a href="#fld-csr_c128_desc.ncols">ncols</a> : int,
    <a href="#fld-csr_c128_desc.rowptr">rowPtr</a> : int vector,
    <a href="#fld-csr_c128_desc.colidx">colIdx</a> : int vector,
    <a href="#fld-csr_c128_desc.values">values</a> : RealVector.vector
  }
  type <a href="#type-backend">backend</a> = {
    <a href="#fld-backend.name">name</a> : string,
    <a href="#fld-backend.minnnz">minNnz</a> : int,
    <a href="#fld-backend.minflops">minFlops</a> : IntInf.int,
    <a href="#fld-backend.spmvf64">spmvF64</a> : (csr_f64_desc * RealVector.vector -&gt; RealVector.vector option) option,
    <a href="#fld-backend.spmmf64">spmmF64</a> : (csr_f64_desc * Tensor.f64 -&gt; Tensor.f64 option) option,
    <a href="#fld-backend.spgemmf64">spgemmF64</a> : (csr_f64_desc * csr_f64_desc -&gt; csr_f64_desc option) option,
    <a href="#fld-backend.cholsolvef64">cholSolveF64</a> : (csr_f64_desc * RealVector.vector -&gt; RealVector.vector option) option,
    <a href="#fld-backend.lusolvef64">luSolveF64</a> : (csr_f64_desc * RealVector.vector -&gt; RealVector.vector option) option,
    <a href="#fld-backend.qrsolvef64">qrSolveF64</a> : (csr_f64_desc * RealVector.vector -&gt; RealVector.vector option) option,
    <a href="#fld-backend.eigshf64">eigshF64</a> : ({mat : csr_f64_desc, k : int, which : string, tol : real} -&gt; {values : RealVector.vector, vectors : Tensor.f64} option) option,
    <a href="#fld-backend.eigsf64">eigsF64</a> : ({mat : csr_f64_desc, k : int, which : string, tol : real} -&gt; {values : Tensor.c128, vectors : Tensor.c128} option) option
  }
  val <a href="#val-purebackend">pureBackend</a> : backend
  val <a href="#val-currentbackend">currentBackend</a> : unit -&gt; backend
  val <a href="#val-registerbackend">registerBackend</a> : backend -&gt; unit
  val <a href="#val-withbackend">withBackend</a> : backend -&gt; (unit -&gt; 'a) -&gt; 'a
end
</pre>

### <a name="type-csr_f64_desc"></a>`csr_f64_desc`

```sml
type csr_f64_desc = {
  nrows : int,
  ncols : int,
  rowPtr : int vector,
  colIdx : int vector,
  values : RealVector.vector
}
```

Contiguous CSR descriptor for `F64` matrices passed to native sparse backend hooks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csr_f64_desc.nrows"></a>`nrows` | `int` | Number of matrix rows. |
| <a name="fld-csr_f64_desc.ncols"></a>`ncols` | `int` | Number of matrix columns. |
| <a name="fld-csr_f64_desc.rowptr"></a>`rowPtr` | `int vector` | CSR row pointer array of length `nrows + 1`. |
| <a name="fld-csr_f64_desc.colidx"></a>`colIdx` | `int vector` | Sorted column indices of length `nnz`. |
| <a name="fld-csr_f64_desc.values"></a>`values` | `RealVector.vector` | Unboxed `float64` non-zero values of length `nnz`. |

### <a name="type-csr_c128_desc"></a>`csr_c128_desc`

```sml
type csr_c128_desc = {
  nrows : int,
  ncols : int,
  rowPtr : int vector,
  colIdx : int vector,
  values : RealVector.vector
}
```

Contiguous CSR descriptor for `C128` matrices passed to native sparse backend hooks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csr_c128_desc.nrows"></a>`nrows` | `int` | Number of matrix rows. |
| <a name="fld-csr_c128_desc.ncols"></a>`ncols` | `int` | Number of matrix columns. |
| <a name="fld-csr_c128_desc.rowptr"></a>`rowPtr` | `int vector` | CSR row pointer array of length `nrows + 1`. |
| <a name="fld-csr_c128_desc.colidx"></a>`colIdx` | `int vector` | Sorted column indices of length `nnz`. |
| <a name="fld-csr_c128_desc.values"></a>`values` | `RealVector.vector` | Interleaved `[re, im, ...]` `float64` values of length `2 * nnz`. |

### <a name="type-backend"></a>`backend`

```sml
type backend = {
  name : string,
  minNnz : int,
  minFlops : IntInf.int,
  spmvF64 : (csr_f64_desc * RealVector.vector -> RealVector.vector option) option,
  spmmF64 : (csr_f64_desc * Tensor.f64 -> Tensor.f64 option) option,
  spgemmF64 : (csr_f64_desc * csr_f64_desc -> csr_f64_desc option) option,
  cholSolveF64 : (csr_f64_desc * RealVector.vector -> RealVector.vector option) option,
  luSolveF64 : (csr_f64_desc * RealVector.vector -> RealVector.vector option) option,
  qrSolveF64 : (csr_f64_desc * RealVector.vector -> RealVector.vector option) option,
  eigshF64 : ({mat : csr_f64_desc, k : int, which : string, tol : real} -> {values : RealVector.vector, vectors : Tensor.f64} option) option,
  eigsF64 : ({mat : csr_f64_desc, k : int, which : string, tol : real} -> {values : Tensor.c128, vectors : Tensor.c128} option) option
}
```

Pluggable accelerator interface; returning `NONE` falls back cleanly to pure-SML kernels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-backend.name"></a>`name` | `string` | Human-readable backend name (e.g. `"pure-sml"`). |
| <a name="fld-backend.minnnz"></a>`minNnz` | `int` | Minimum `nnz` required before dispatching hooks. |
| <a name="fld-backend.minflops"></a>`minFlops` | `IntInf.int` | Minimum estimated flops required before dispatching SpMM/SpGEMM hooks. |
| <a name="fld-backend.spmvf64"></a>`spmvF64` | `(csr_f64_desc * RealVector.vector -> RealVector.vector option) option` | Optional `F64` SpMV hook `y = A * x`. |
| <a name="fld-backend.spmmf64"></a>`spmmF64` | `(csr_f64_desc * Tensor.f64 -> Tensor.f64 option) option` | Optional `F64` SpMM hook `Y = A * X`. |
| <a name="fld-backend.spgemmf64"></a>`spgemmF64` | `(csr_f64_desc * csr_f64_desc -> csr_f64_desc option) option` | Optional `F64` SpGEMM hook `C = A * B`. |
| <a name="fld-backend.cholsolvef64"></a>`cholSolveF64` | `(csr_f64_desc * RealVector.vector -> RealVector.vector option) option` | Optional `F64` sparse Cholesky solve hook. |
| <a name="fld-backend.lusolvef64"></a>`luSolveF64` | `(csr_f64_desc * RealVector.vector -> RealVector.vector option) option` | Optional `F64` sparse LU solve hook. |
| <a name="fld-backend.qrsolvef64"></a>`qrSolveF64` | `(csr_f64_desc * RealVector.vector -> RealVector.vector option) option` | Optional `F64` sparse QR solve hook. |
| <a name="fld-backend.eigshf64"></a>`eigshF64` | `({mat : csr_f64_desc, k : int, which : string, tol : real} -> {values : RealVector.vector, vectors : Tensor.f64} option) option` | Optional `F64` symmetric eigensolver hook. |
| <a name="fld-backend.eigsf64"></a>`eigsF64` | `({mat : csr_f64_desc, k : int, which : string, tol : real} -> {values : Tensor.c128, vectors : Tensor.c128} option) option` | Optional `F64` general eigensolver hook. |

### <a name="val-purebackend"></a>`pureBackend`

```sml
val pureBackend : backend
```

Built-in 100% pure-SML sparse backend with all hooks disabled (`NONE`).

### <a name="val-currentbackend"></a>`currentBackend`

```sml
val currentBackend : unit -> backend
```

`currentBackend ()` returns the currently active sparse backend.

### <a name="val-registerbackend"></a>`registerBackend`

```sml
val registerBackend : backend -> unit
```

`registerBackend b` sets the global active sparse backend to `b`.

### <a name="val-withbackend"></a>`withBackend`

```sml
val withBackend : backend -> (unit -> 'a) -> 'a
```

`withBackend b f` runs `f ()` with backend `b` and restores the previous backend on return or raise.

---

<sub>Generated by runedoc from lib/sparse/sparse\_backend\_sig.sml; do not edit.</sub>
