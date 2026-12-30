# structure Blas

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Blas**

|  |  |
| --- | --- |
| Signature | [`BLAS`](../sig/BLAS.md) |
| Status | required |
| Members | 84 |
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
| datatype | [`acc_prec`](../sig/BLAS.md#type-acc_prec) | `PrecDouble` &#124; `PrecExact` |
| type | [`backend`](../sig/BLAS.md#type-backend) | `{cgemm : (c64_gemm_args -> unit) option, dgemm : (f64_gemm_args -> unit) option, minFlops : IntInf.int, name : string, sgemm : (f32_gemm_args -> unit) option, zgemm : (c128_gemm_args -> unit) option}` |
| type | [`banded`](../sig/BLAS.md#type-banded) | `{data : 'a Tensor.t, kl : int, ku : int, m : int, n : int}` |
| type | [`c128_gemm_args`](../sig/BLAS.md#type-c128_gemm_args) | `{a : RealVector.vector, aOff : int, alpha : {im : real, re : real}, b : RealVector.vector, bOff : int, beta : {im : real, re : real}, c : RealArray.array, cOff : int, k : int, lda : int, ldb : int, ldc : int, m : int, n : int, transA : trans, transB : trans}` |
| type | [`c64_gemm_args`](../sig/BLAS.md#type-c64_gemm_args) | `{a : Word8Vector.vector, aOff : int, alpha : {im : Real32.real, re : Real32.real}, b : Word8Vector.vector, bOff : int, beta : {im : Real32.real, re : Real32.real}, c : Word8Array.array, cOff : int, k : int, lda : int, ldb : int, ldc : int, m : int, n : int, transA : trans, transB : trans}` |
| datatype | [`diag`](../sig/BLAS.md#type-diag) | `NonUnit` &#124; `UnitDiag` |
| type | [`f32_gemm_args`](../sig/BLAS.md#type-f32_gemm_args) | `{a : Word8Vector.vector, aOff : int, alpha : Real32.real, b : Word8Vector.vector, bOff : int, beta : Real32.real, c : Word8Array.array, cOff : int, k : int, lda : int, ldb : int, ldc : int, m : int, n : int, transA : trans, transB : trans}` |
| type | [`f64_gemm_args`](../sig/BLAS.md#type-f64_gemm_args) | `{a : RealVector.vector, aOff : int, alpha : real, b : RealVector.vector, bOff : int, beta : real, c : RealArray.array, cOff : int, k : int, lda : int, ldb : int, ldc : int, m : int, n : int, transA : trans, transB : trans}` |
| datatype | [`mat_norm_kind`](../sig/BLAS.md#type-mat_norm_kind) | `MatNormFro` &#124; `MatNormOne` &#124; `MatNormInf` &#124; `MatNormMax` |
| type | [`packed`](../sig/BLAS.md#type-packed) | `{data : 'a Tensor.t, n : int, uplo : uplo}` |
| datatype | [`rotm_flag`](../sig/BLAS.md#type-rotm_flag) | `RotmFull` &#124; `RotmOffDiag` &#124; `RotmDiag` &#124; `RotmIdentity` |
| type | [`rotm_params`](../sig/BLAS.md#type-rotm_params) | `{flag : rotm_flag, h11 : real, h12 : real, h21 : real, h22 : real}` |
| datatype | [`side`](../sig/BLAS.md#type-side) | `Left` &#124; `Right` |
| type | [`sym_banded`](../sig/BLAS.md#type-sym_banded) | `{data : 'a Tensor.t, k : int, n : int, uplo : uplo}` |
| datatype | [`trans`](../sig/BLAS.md#type-trans) | `NoTrans` &#124; `Trans` &#124; `ConjTrans` |
| datatype | [`uplo`](../sig/BLAS.md#type-uplo) | `Upper` &#124; `Lower` |
| val | [`asum`](../sig/BLAS.md#val-asum) | `'a Tensor.t -> real` |
| val | [`axpy`](../sig/BLAS.md#val-axpy) | `{alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`axpyInto`](../sig/BLAS.md#val-axpyinto) | `{alpha : 'a, x : 'a Tensor.t, y : 'a mut} -> unit` |
| val | [`bmm`](../sig/BLAS.md#val-bmm) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`currentBackend`](../sig/BLAS.md#val-currentbackend) | `unit -> backend` |
| val | [`dot`](../sig/BLAS.md#val-dot) | `'a Tensor.t * 'a Tensor.t -> 'a` |
| val | [`dotComplexEx`](../sig/BLAS.md#val-dotcomplexex) | `{conj : bool, prec : acc_prec} -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real}` |
| val | [`dotEx`](../sig/BLAS.md#val-dotex) | `{prec : acc_prec} -> real Tensor.t * real Tensor.t -> real` |
| val | [`gbmv`](../sig/BLAS.md#val-gbmv) | `{a : 'a banded, alpha : 'a, beta : 'a, trans : trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`geNorm`](../sig/BLAS.md#val-genorm) | `mat_norm_kind -> 'a Tensor.t -> real` |
| val | [`geScale`](../sig/BLAS.md#val-gescale) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t option, beta : 'a} -> 'a Tensor.t` |
| val | [`geScaleDiag`](../sig/BLAS.md#val-gescalediag) | `{a : 'a Tensor.t, d : 'a Tensor.t, side : side} -> 'a Tensor.t` |
| val | [`gemm`](../sig/BLAS.md#val-gemm) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, transA : trans, transB : trans} -> 'a Tensor.t` |
| val | [`gemmInto`](../sig/BLAS.md#val-gemminto) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a mut, transA : trans, transB : trans} -> unit` |
| val | [`gemv`](../sig/BLAS.md#val-gemv) | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, trans : trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`gemvComplexEx`](../sig/BLAS.md#val-gemvcomplexex) | `{a : {im : real, re : real} Tensor.t, alpha : {im : real, re : real}, beta : {im : real, re : real}, prec : acc_prec, trans : trans, x : {im : real, re : real} Tensor.t, y : {im : real, re : real} Tensor.t option} -> {im : real, re : real} Tensor.t` |
| val | [`gemvEx`](../sig/BLAS.md#val-gemvex) | `{a : real Tensor.t, alpha : real, beta : real, prec : acc_prec, trans : trans, x : real Tensor.t, y : real Tensor.t option} -> real Tensor.t` |
| val | [`ger`](../sig/BLAS.md#val-ger) | `{a : 'a Tensor.t option, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`gerc`](../sig/BLAS.md#val-gerc) | `{a : 'a Tensor.t option, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`hbmv`](../sig/BLAS.md#val-hbmv) | `{a : 'a sym_banded, alpha : 'a, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`hemm`](../sig/BLAS.md#val-hemm) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, side : side, uplo : uplo} -> 'a Tensor.t` |
| val | [`hemv`](../sig/BLAS.md#val-hemv) | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, uplo : uplo, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`her`](../sig/BLAS.md#val-her) | `{a : 'a Tensor.t, alpha : real, uplo : uplo, x : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`her2`](../sig/BLAS.md#val-her2) | `{a : 'a Tensor.t, alpha : 'a, uplo : uplo, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`her2k`](../sig/BLAS.md#val-her2k) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : real, c : 'a Tensor.t option, trans : trans, uplo : uplo} -> 'a Tensor.t` |
| val | [`herk`](../sig/BLAS.md#val-herk) | `{a : 'a Tensor.t, alpha : real, beta : real, c : 'a Tensor.t option, trans : trans, uplo : uplo} -> 'a Tensor.t` |
| val | [`hpmv`](../sig/BLAS.md#val-hpmv) | `{alpha : 'a, ap : 'a packed, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`hpr`](../sig/BLAS.md#val-hpr) | `{alpha : real, ap : 'a packed, x : 'a Tensor.t} -> 'a packed` |
| val | [`hpr2`](../sig/BLAS.md#val-hpr2) | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a packed` |
| val | [`iamax`](../sig/BLAS.md#val-iamax) | `'a Tensor.t -> int` |
| val | [`intAsum`](../sig/BLAS.md#val-intasum) | `Int64.int Tensor.t -> Int64.int` |
| val | [`intAxpy`](../sig/BLAS.md#val-intaxpy) | `{alpha : Int64.int, x : Int64.int Tensor.t, y : Int64.int Tensor.t} -> Int64.int Tensor.t` |
| val | [`intDot`](../sig/BLAS.md#val-intdot) | `Int64.int Tensor.t * Int64.int Tensor.t -> Int64.int` |
| val | [`intIamax`](../sig/BLAS.md#val-intiamax) | `Int64.int Tensor.t -> int` |
| val | [`intMaxVal`](../sig/BLAS.md#val-intmaxval) | `Int64.int Tensor.t -> {index : int, value : Int64.int}` |
| val | [`intMinVal`](../sig/BLAS.md#val-intminval) | `Int64.int Tensor.t -> {index : int, value : Int64.int}` |
| val | [`intScal`](../sig/BLAS.md#val-intscal) | `Int64.int * Int64.int Tensor.t -> Int64.int Tensor.t` |
| val | [`intSum`](../sig/BLAS.md#val-intsum) | `Int64.int Tensor.t -> Int64.int` |
| val | [`matmul`](../sig/BLAS.md#val-matmul) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`mv`](../sig/BLAS.md#val-mv) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nrm2`](../sig/BLAS.md#val-nrm2) | `'a Tensor.t -> real` |
| val | [`pureBackend`](../sig/BLAS.md#val-purebackend) | `backend` |
| val | [`registerBackend`](../sig/BLAS.md#val-registerbackend) | `backend -> unit` |
| val | [`rot`](../sig/BLAS.md#val-rot) | `{c : real, s : real, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | [`rotg`](../sig/BLAS.md#val-rotg) | `real * real -> {c : real, r : real, s : real, z : real}` |
| val | [`rotm`](../sig/BLAS.md#val-rotm) | `{params : rotm_params, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | [`rotmg`](../sig/BLAS.md#val-rotmg) | `{d1 : real, d2 : real, x1 : real, y1 : real} -> {d1 : real, d2 : real, params : rotm_params, x1 : real}` |
| val | [`sbmv`](../sig/BLAS.md#val-sbmv) | `{a : 'a sym_banded, alpha : 'a, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`scal`](../sig/BLAS.md#val-scal) | `'a * 'a Tensor.t -> 'a Tensor.t` |
| val | [`spmv`](../sig/BLAS.md#val-spmv) | `{alpha : 'a, ap : 'a packed, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`spr`](../sig/BLAS.md#val-spr) | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t} -> 'a packed` |
| val | [`spr2`](../sig/BLAS.md#val-spr2) | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a packed` |
| val | [`symm`](../sig/BLAS.md#val-symm) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, side : side, uplo : uplo} -> 'a Tensor.t` |
| val | [`symv`](../sig/BLAS.md#val-symv) | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, uplo : uplo, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`syr`](../sig/BLAS.md#val-syr) | `{a : 'a Tensor.t, alpha : 'a, uplo : uplo, x : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`syr2`](../sig/BLAS.md#val-syr2) | `{a : 'a Tensor.t, alpha : 'a, uplo : uplo, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`syr2k`](../sig/BLAS.md#val-syr2k) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, trans : trans, uplo : uplo} -> 'a Tensor.t` |
| val | [`syrk`](../sig/BLAS.md#val-syrk) | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, c : 'a Tensor.t option, trans : trans, uplo : uplo} -> 'a Tensor.t` |
| val | [`tbmv`](../sig/BLAS.md#val-tbmv) | `{diag : diag, trans : trans} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | [`tbsv`](../sig/BLAS.md#val-tbsv) | `{diag : diag, trans : trans} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | [`tpmv`](../sig/BLAS.md#val-tpmv) | `{diag : diag, trans : trans} -> 'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | [`tpsv`](../sig/BLAS.md#val-tpsv) | `{diag : diag, trans : trans} -> 'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | [`trmm`](../sig/BLAS.md#val-trmm) | `{alpha : 'a, diag : diag, side : side, trans : trans, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`trmv`](../sig/BLAS.md#val-trmv) | `{diag : diag, trans : trans, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`trsm`](../sig/BLAS.md#val-trsm) | `{alpha : 'a, diag : diag, side : side, trans : trans, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`trsv`](../sig/BLAS.md#val-trsv) | `{diag : diag, trans : trans, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`vdot`](../sig/BLAS.md#val-vdot) | `'a Tensor.t * 'a Tensor.t -> 'a` |
| val | [`withBackend`](../sig/BLAS.md#val-withbackend) | `backend -> (unit -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/tensor/blas.sml; do not edit.</sub>
