# structure Blas

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Blas**

|  |  |
| --- | --- |
| Signature | [`BLAS`](../sig/BLAS.md) |
| Status | required |
| Members | 47 |
| Tests | not listed |
| Source | [lib/tensor/blas.sml](../../../../lib/tensor/blas.sml) |

## Synopsis

```sml
structure Blas :> BLAS
```

Pure-SML BLAS Levels 1-3 across `F64`, `F32`, `F16`, `BF16`, `C128`, `C64`
(plus generic ring BLAS for [`IntInf`](../../basis/str/IntInf.md)/[`Rational`](../../rational/str/Rational.md)/boxed rings), cache-blocked
GEMM/TRSM micro-kernels, batched 3D+ [`matmul`](../sig/BLAS.md#val-matmul)/[`bmm`](../sig/BLAS.md#val-bmm), and pluggable
`BLAS_BACKEND` hooks.

## Members

What each means is on [`BLAS`](../sig/BLAS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`backend`](../sig/BLAS.md#type-backend) | `{cgemm : (c64_gemm_args -> unit) option, dgemm : (f64_gemm_args -> unit) option, minFlops : IntInf.int, name : string, sgemm : (f32_gemm_args -> unit) option, zgemm : (c128_gemm_args -> unit) option}` |
| type | [`c128_gemm_args`](../sig/BLAS.md#type-c128_gemm_args) | `{a : RealVector.vector, aOff : int, alpha : {im : real, re : real}, b : RealVector.vector, bOff : int, beta : {im : real, re : real}, c : RealArray.array, cOff : int, k : int, lda : int, ldb : int, ldc : int, m : int, n : int, transA : trans, transB : trans}` |
| type | [`c64_gemm_args`](../sig/BLAS.md#type-c64_gemm_args) | `{a : Word8Vector.vector, aOff : int, alpha : {im : Real32.real, re : Real32.real}, b : Word8Vector.vector, bOff : int, beta : {im : Real32.real, re : Real32.real}, c : Word8Array.array, cOff : int, k : int, lda : int, ldb : int, ldc : int, m : int, n : int, transA : trans, transB : trans}` |
| datatype | [`diag`](../sig/BLAS.md#type-diag) | `NonUnit` &#124; `UnitDiag` |
| type | [`f32_gemm_args`](../sig/BLAS.md#type-f32_gemm_args) | `{a : Word8Vector.vector, aOff : int, alpha : Real32.real, b : Word8Vector.vector, bOff : int, beta : Real32.real, c : Word8Array.array, cOff : int, k : int, lda : int, ldb : int, ldc : int, m : int, n : int, transA : trans, transB : trans}` |
| type | [`f64_gemm_args`](../sig/BLAS.md#type-f64_gemm_args) | `{a : RealVector.vector, aOff : int, alpha : real, b : RealVector.vector, bOff : int, beta : real, c : RealArray.array, cOff : int, k : int, lda : int, ldb : int, ldc : int, m : int, n : int, transA : trans, transB : trans}` |
| datatype | [`side`](../sig/BLAS.md#type-side) | `Left` &#124; `Right` |
| datatype | [`trans`](../sig/BLAS.md#type-trans) | `NoTrans` &#124; `Trans` &#124; `ConjTrans` |
| datatype | [`uplo`](../sig/BLAS.md#type-uplo) | `Upper` &#124; `Lower` |
| val | [`asum`](../sig/BLAS.md#val-asum) | `'a Tensor.t -> real` |
| val | [`axpy`](../sig/BLAS.md#val-axpy) | `{alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`axpyInto`](../sig/BLAS.md#val-axpyinto) | `{alpha : 'a, x : 'a Tensor.t, y : 'a mut} -> unit` |
| val | [`bmm`](../sig/BLAS.md#val-bmm) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`currentBackend`](../sig/BLAS.md#val-currentbackend) | `unit -> backend` |
| val | [`dot`](../sig/BLAS.md#val-dot) | `'a Tensor.t * 'a Tensor.t -> 'a` |
| val | [`gemm`](../sig/BLAS.md#val-gemm) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, transA : trans, transB : trans} -> 'a Tensor.t` |
| val | [`gemmInto`](../sig/BLAS.md#val-gemminto) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a mut, transA : trans, transB : trans} -> unit` |
| val | [`gemv`](../sig/BLAS.md#val-gemv) | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, trans : trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`ger`](../sig/BLAS.md#val-ger) | `{a : 'a Tensor.t option, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`gerc`](../sig/BLAS.md#val-gerc) | `{a : 'a Tensor.t option, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`hemm`](../sig/BLAS.md#val-hemm) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, side : side, uplo : uplo} -> 'a Tensor.t` |
| val | [`hemv`](../sig/BLAS.md#val-hemv) | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, uplo : uplo, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`her`](../sig/BLAS.md#val-her) | `{a : 'a Tensor.t, alpha : real, uplo : uplo, x : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`her2`](../sig/BLAS.md#val-her2) | `{a : 'a Tensor.t, alpha : 'a, uplo : uplo, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`her2k`](../sig/BLAS.md#val-her2k) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : real, c : 'a Tensor.t option, trans : trans, uplo : uplo} -> 'a Tensor.t` |
| val | [`herk`](../sig/BLAS.md#val-herk) | `{a : 'a Tensor.t, alpha : real, beta : real, c : 'a Tensor.t option, trans : trans, uplo : uplo} -> 'a Tensor.t` |
| val | [`iamax`](../sig/BLAS.md#val-iamax) | `'a Tensor.t -> int` |
| val | [`matmul`](../sig/BLAS.md#val-matmul) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`mv`](../sig/BLAS.md#val-mv) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nrm2`](../sig/BLAS.md#val-nrm2) | `'a Tensor.t -> real` |
| val | [`pureBackend`](../sig/BLAS.md#val-purebackend) | `backend` |
| val | [`registerBackend`](../sig/BLAS.md#val-registerbackend) | `backend -> unit` |
| val | [`rot`](../sig/BLAS.md#val-rot) | `{c : real, s : real, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | [`rotg`](../sig/BLAS.md#val-rotg) | `real * real -> {c : real, r : real, s : real, z : real}` |
| val | [`scal`](../sig/BLAS.md#val-scal) | `'a * 'a Tensor.t -> 'a Tensor.t` |
| val | [`symm`](../sig/BLAS.md#val-symm) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, side : side, uplo : uplo} -> 'a Tensor.t` |
| val | [`symv`](../sig/BLAS.md#val-symv) | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, uplo : uplo, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`syr`](../sig/BLAS.md#val-syr) | `{a : 'a Tensor.t, alpha : 'a, uplo : uplo, x : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`syr2`](../sig/BLAS.md#val-syr2) | `{a : 'a Tensor.t, alpha : 'a, uplo : uplo, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`syr2k`](../sig/BLAS.md#val-syr2k) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, trans : trans, uplo : uplo} -> 'a Tensor.t` |
| val | [`syrk`](../sig/BLAS.md#val-syrk) | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, c : 'a Tensor.t option, trans : trans, uplo : uplo} -> 'a Tensor.t` |
| val | [`trmm`](../sig/BLAS.md#val-trmm) | `{alpha : 'a, diag : diag, side : side, trans : trans, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`trmv`](../sig/BLAS.md#val-trmv) | `{diag : diag, trans : trans, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`trsm`](../sig/BLAS.md#val-trsm) | `{alpha : 'a, diag : diag, side : side, trans : trans, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`trsv`](../sig/BLAS.md#val-trsv) | `{diag : diag, trans : trans, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`vdot`](../sig/BLAS.md#val-vdot) | `'a Tensor.t * 'a Tensor.t -> 'a` |
| val | [`withBackend`](../sig/BLAS.md#val-withbackend) | `backend -> (unit -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/tensor/blas.sml; do not edit.</sub>
