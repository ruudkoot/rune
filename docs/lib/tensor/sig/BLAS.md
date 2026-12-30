# signature BLAS

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **BLAS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 84 of 84 entries documented |
| Tests | not listed |
| Source | [lib/tensor/blas\_sig.sml](../../../../lib/tensor/blas_sig.sml) |

## Synopsis

```sml
signature BLAS
structure Blas :> BLAS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Blas`](../str/Blas.md) | Pure-SML BLAS Levels 1-3 across `F64`, `F32`, `F16`, `BF16`, `C128`, `C64` (plus generic ring BLAS for `IntInf`/`Rational`/boxed rings), cache-blocked GEMM/TRSM micro-kernels, batched 3D+ [`matmul`](#val-matmul)/[`bmm`](#val-bmm), and pluggable `BLAS_BACKEND` hooks. | [lib/tensor/blas.sml](../../../../lib/tensor/blas.sml) |

Pure-SML BLAS Levels 1-3 across `F64`, `F32`, `F16`, `BF16`, `C128`, `C64`, and generic rings.

Provides batched 3D+ [`matmul`](#val-matmul)/[`bmm`](#val-bmm), in-place `*Into` entry points, `F16`/`BF16` mixed-precision `F64` accumulation with single-step RNE rounding, and pluggable `BLAS_BACKEND` hooks for future native FFI accelerators (OpenBLAS/BLIS/Accelerate/MKL).

**Equivalents** Netlib/OpenBLAS/BLIS CBLAS (`dgemm`, `sgemm`, `zgemm`,
`cgemm`, `dtrsm`, `dsyrk`, ...), NumPy [`matmul`](#val-matmul)/[`dot`](#val-dot), Julia LinearAlgebra.BLAS.

## Contents

[High-Level Polymorphic / Batched Matrix Multiplication](#high-level-polymorphic--batched-matrix-multiplication) &middot;
[BLAS Level 1](#blas-level-1) &middot;
[BLAS Level 2](#blas-level-2) &middot;
[BLAS Level 3](#blas-level-3) &middot;
[Modified Givens Rotations (\`F06\`)](#modified-givens-rotations-f06) &middot;
[Banded &amp; Packed Storage Types &amp; BLAS Level 2 (\`F06\`)](#banded--packed-storage-types--blas-level-2-f06) &middot;
[Extended-Precision BLAS &amp; Support Operations (\`F16\`)](#extended-precision-blas--support-operations-f16)

## Interface

<pre>
signature BLAS =
sig
  datatype <a href="#type-trans">trans</a> =
      <a href="#con-notrans">NoTrans</a>
    | <a href="#con-trans">Trans</a>
    | <a href="#con-conjtrans">ConjTrans</a>
  datatype <a href="#type-uplo">uplo</a> =
      <a href="#con-upper">Upper</a>
    | <a href="#con-lower">Lower</a>
  datatype <a href="#type-side">side</a> =
      <a href="#con-left">Left</a>
    | <a href="#con-right">Right</a>
  datatype <a href="#type-diag">diag</a> =
      <a href="#con-nonunit">NonUnit</a>
    | <a href="#con-unitdiag">UnitDiag</a>
  type <a href="#type-f64_gemm_args">f64_gemm_args</a> = {
    <a href="#fld-f64_gemm_args.transa">transA</a> : trans, <a href="#fld-f64_gemm_args.transb">transB</a> : trans,
    <a href="#fld-f64_gemm_args.m">m</a> : int, <a href="#fld-f64_gemm_args.n">n</a> : int, <a href="#fld-f64_gemm_args.k">k</a> : int,
    <a href="#fld-f64_gemm_args.alpha">alpha</a> : real, <a href="#fld-f64_gemm_args.a">a</a> : RealVector.vector, <a href="#fld-f64_gemm_args.aoff">aOff</a> : int, <a href="#fld-f64_gemm_args.lda">lda</a> : int,
    <a href="#fld-f64_gemm_args.b">b</a> : RealVector.vector, <a href="#fld-f64_gemm_args.boff">bOff</a> : int, <a href="#fld-f64_gemm_args.ldb">ldb</a> : int,
    <a href="#fld-f64_gemm_args.beta">beta</a> : real, <a href="#fld-f64_gemm_args.c">c</a> : RealArray.array, <a href="#fld-f64_gemm_args.coff">cOff</a> : int, <a href="#fld-f64_gemm_args.ldc">ldc</a> : int
  }
  type <a href="#type-c128_gemm_args">c128_gemm_args</a> = {
    <a href="#fld-c128_gemm_args.transa">transA</a> : trans, <a href="#fld-c128_gemm_args.transb">transB</a> : trans,
    <a href="#fld-c128_gemm_args.m">m</a> : int, <a href="#fld-c128_gemm_args.n">n</a> : int, <a href="#fld-c128_gemm_args.k">k</a> : int,
    <a href="#fld-c128_gemm_args.alpha">alpha</a> : TensorDtype.complex128, <a href="#fld-c128_gemm_args.a">a</a> : RealVector.vector, <a href="#fld-c128_gemm_args.aoff">aOff</a> : int, <a href="#fld-c128_gemm_args.lda">lda</a> : int,
    <a href="#fld-c128_gemm_args.b">b</a> : RealVector.vector, <a href="#fld-c128_gemm_args.boff">bOff</a> : int, <a href="#fld-c128_gemm_args.ldb">ldb</a> : int,
    <a href="#fld-c128_gemm_args.beta">beta</a> : TensorDtype.complex128, <a href="#fld-c128_gemm_args.c">c</a> : RealArray.array, <a href="#fld-c128_gemm_args.coff">cOff</a> : int, <a href="#fld-c128_gemm_args.ldc">ldc</a> : int
  }
  type <a href="#type-f32_gemm_args">f32_gemm_args</a> = {
    <a href="#fld-f32_gemm_args.transa">transA</a> : trans, <a href="#fld-f32_gemm_args.transb">transB</a> : trans,
    <a href="#fld-f32_gemm_args.m">m</a> : int, <a href="#fld-f32_gemm_args.n">n</a> : int, <a href="#fld-f32_gemm_args.k">k</a> : int,
    <a href="#fld-f32_gemm_args.alpha">alpha</a> : Real32.real, <a href="#fld-f32_gemm_args.a">a</a> : Word8Vector.vector, <a href="#fld-f32_gemm_args.aoff">aOff</a> : int, <a href="#fld-f32_gemm_args.lda">lda</a> : int,
    <a href="#fld-f32_gemm_args.b">b</a> : Word8Vector.vector, <a href="#fld-f32_gemm_args.boff">bOff</a> : int, <a href="#fld-f32_gemm_args.ldb">ldb</a> : int,
    <a href="#fld-f32_gemm_args.beta">beta</a> : Real32.real, <a href="#fld-f32_gemm_args.c">c</a> : Word8Array.array, <a href="#fld-f32_gemm_args.coff">cOff</a> : int, <a href="#fld-f32_gemm_args.ldc">ldc</a> : int
  }
  type <a href="#type-c64_gemm_args">c64_gemm_args</a> = {
    <a href="#fld-c64_gemm_args.transa">transA</a> : trans, <a href="#fld-c64_gemm_args.transb">transB</a> : trans,
    <a href="#fld-c64_gemm_args.m">m</a> : int, <a href="#fld-c64_gemm_args.n">n</a> : int, <a href="#fld-c64_gemm_args.k">k</a> : int,
    <a href="#fld-c64_gemm_args.alpha">alpha</a> : TensorDtype.complex64, <a href="#fld-c64_gemm_args.a">a</a> : Word8Vector.vector, <a href="#fld-c64_gemm_args.aoff">aOff</a> : int, <a href="#fld-c64_gemm_args.lda">lda</a> : int,
    <a href="#fld-c64_gemm_args.b">b</a> : Word8Vector.vector, <a href="#fld-c64_gemm_args.boff">bOff</a> : int, <a href="#fld-c64_gemm_args.ldb">ldb</a> : int,
    <a href="#fld-c64_gemm_args.beta">beta</a> : TensorDtype.complex64, <a href="#fld-c64_gemm_args.c">c</a> : Word8Array.array, <a href="#fld-c64_gemm_args.coff">cOff</a> : int, <a href="#fld-c64_gemm_args.ldc">ldc</a> : int
  }
  type <a href="#type-backend">backend</a> = {
    <a href="#fld-backend.name">name</a> : string,
    <a href="#fld-backend.minflops">minFlops</a> : IntInf.int,
    <a href="#fld-backend.dgemm">dgemm</a> : (f64_gemm_args -&gt; unit) option,
    <a href="#fld-backend.sgemm">sgemm</a> : (f32_gemm_args -&gt; unit) option,
    <a href="#fld-backend.zgemm">zgemm</a> : (c128_gemm_args -&gt; unit) option,
    <a href="#fld-backend.cgemm">cgemm</a> : (c64_gemm_args -&gt; unit) option
  }
  val <a href="#val-purebackend">pureBackend</a> : backend
  val <a href="#val-currentbackend">currentBackend</a> : unit -&gt; backend
  val <a href="#val-registerbackend">registerBackend</a> : backend -&gt; unit
  val <a href="#val-withbackend">withBackend</a> : backend -&gt; (unit -&gt; 'a) -&gt; 'a
  val <a href="#val-matmul">matmul</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-bmm">bmm</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-mv">mv</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-dot">dot</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a
  val <a href="#val-vdot">vdot</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a
  val <a href="#val-axpy">axpy</a> : {<a href="#fld-axpy.alpha">alpha</a> : 'a, <a href="#fld-axpy.x">x</a> : 'a Tensor.t, <a href="#fld-axpy.y">y</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-axpyinto">axpyInto</a> : {<a href="#fld-axpyinto.alpha">alpha</a> : 'a, <a href="#fld-axpyinto.x">x</a> : 'a Tensor.t, <a href="#fld-axpyinto.y">y</a> : 'a Tensor.Mut.t} -&gt; unit
  val <a href="#val-scal">scal</a> : 'a * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nrm2">nrm2</a> : 'a Tensor.t -&gt; real
  val <a href="#val-asum">asum</a> : 'a Tensor.t -&gt; real
  val <a href="#val-iamax">iamax</a> : 'a Tensor.t -&gt; int
  val <a href="#val-rotg">rotg</a> : real * real -&gt; {<a href="#fld-rotg.c">c</a> : real, <a href="#fld-rotg.s">s</a> : real, <a href="#fld-rotg.r">r</a> : real, <a href="#fld-rotg.z">z</a> : real}
  val <a href="#val-rot">rot</a> : {<a href="#fld-rot.c">c</a> : real, <a href="#fld-rot.s">s</a> : real, <a href="#fld-rot.x">x</a> : Tensor.f64, <a href="#fld-rot.y">y</a> : Tensor.f64} -&gt; Tensor.f64 * Tensor.f64
  val <a href="#val-gemv">gemv</a> : {<a href="#fld-gemv.trans">trans</a> : trans, <a href="#fld-gemv.alpha">alpha</a> : 'a, <a href="#fld-gemv.a">a</a> : 'a Tensor.t, <a href="#fld-gemv.x">x</a> : 'a Tensor.t, <a href="#fld-gemv.beta">beta</a> : 'a, <a href="#fld-gemv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-symv">symv</a> : {<a href="#fld-symv.uplo">uplo</a> : uplo, <a href="#fld-symv.alpha">alpha</a> : 'a, <a href="#fld-symv.a">a</a> : 'a Tensor.t, <a href="#fld-symv.x">x</a> : 'a Tensor.t, <a href="#fld-symv.beta">beta</a> : 'a, <a href="#fld-symv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-hemv">hemv</a> : {<a href="#fld-hemv.uplo">uplo</a> : uplo, <a href="#fld-hemv.alpha">alpha</a> : 'a, <a href="#fld-hemv.a">a</a> : 'a Tensor.t, <a href="#fld-hemv.x">x</a> : 'a Tensor.t, <a href="#fld-hemv.beta">beta</a> : 'a, <a href="#fld-hemv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-trmv">trmv</a> : {<a href="#fld-trmv.uplo">uplo</a> : uplo, <a href="#fld-trmv.trans">trans</a> : trans, <a href="#fld-trmv.diag">diag</a> : diag} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-trsv">trsv</a> : {<a href="#fld-trsv.uplo">uplo</a> : uplo, <a href="#fld-trsv.trans">trans</a> : trans, <a href="#fld-trsv.diag">diag</a> : diag} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-ger">ger</a> : {<a href="#fld-ger.alpha">alpha</a> : 'a, <a href="#fld-ger.x">x</a> : 'a Tensor.t, <a href="#fld-ger.y">y</a> : 'a Tensor.t, <a href="#fld-ger.a">a</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-gerc">gerc</a> : {<a href="#fld-gerc.alpha">alpha</a> : 'a, <a href="#fld-gerc.x">x</a> : 'a Tensor.t, <a href="#fld-gerc.y">y</a> : 'a Tensor.t, <a href="#fld-gerc.a">a</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-syr">syr</a> : {<a href="#fld-syr.uplo">uplo</a> : uplo, <a href="#fld-syr.alpha">alpha</a> : 'a, <a href="#fld-syr.x">x</a> : 'a Tensor.t, <a href="#fld-syr.a">a</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-her">her</a> : {<a href="#fld-her.uplo">uplo</a> : uplo, <a href="#fld-her.alpha">alpha</a> : real, <a href="#fld-her.x">x</a> : 'a Tensor.t, <a href="#fld-her.a">a</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-syr2">syr2</a> : {<a href="#fld-syr2.uplo">uplo</a> : uplo, <a href="#fld-syr2.alpha">alpha</a> : 'a, <a href="#fld-syr2.x">x</a> : 'a Tensor.t, <a href="#fld-syr2.y">y</a> : 'a Tensor.t, <a href="#fld-syr2.a">a</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-her2">her2</a> : {<a href="#fld-her2.uplo">uplo</a> : uplo, <a href="#fld-her2.alpha">alpha</a> : 'a, <a href="#fld-her2.x">x</a> : 'a Tensor.t, <a href="#fld-her2.y">y</a> : 'a Tensor.t, <a href="#fld-her2.a">a</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-gemm">gemm</a> : {<a href="#fld-gemm.transa">transA</a> : trans, <a href="#fld-gemm.transb">transB</a> : trans, <a href="#fld-gemm.alpha">alpha</a> : 'a, <a href="#fld-gemm.a">a</a> : 'a Tensor.t, <a href="#fld-gemm.b">b</a> : 'a Tensor.t, <a href="#fld-gemm.beta">beta</a> : 'a, <a href="#fld-gemm.c">c</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-gemminto">gemmInto</a> : {<a href="#fld-gemminto.transa">transA</a> : trans, <a href="#fld-gemminto.transb">transB</a> : trans, <a href="#fld-gemminto.alpha">alpha</a> : 'a, <a href="#fld-gemminto.a">a</a> : 'a Tensor.t, <a href="#fld-gemminto.b">b</a> : 'a Tensor.t, <a href="#fld-gemminto.beta">beta</a> : 'a, <a href="#fld-gemminto.c">c</a> : 'a Tensor.Mut.t} -&gt; unit
  val <a href="#val-symm">symm</a> : {<a href="#fld-symm.side">side</a> : side, <a href="#fld-symm.uplo">uplo</a> : uplo, <a href="#fld-symm.alpha">alpha</a> : 'a, <a href="#fld-symm.a">a</a> : 'a Tensor.t, <a href="#fld-symm.b">b</a> : 'a Tensor.t, <a href="#fld-symm.beta">beta</a> : 'a, <a href="#fld-symm.c">c</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-hemm">hemm</a> : {<a href="#fld-hemm.side">side</a> : side, <a href="#fld-hemm.uplo">uplo</a> : uplo, <a href="#fld-hemm.alpha">alpha</a> : 'a, <a href="#fld-hemm.a">a</a> : 'a Tensor.t, <a href="#fld-hemm.b">b</a> : 'a Tensor.t, <a href="#fld-hemm.beta">beta</a> : 'a, <a href="#fld-hemm.c">c</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-syrk">syrk</a> : {<a href="#fld-syrk.uplo">uplo</a> : uplo, <a href="#fld-syrk.trans">trans</a> : trans, <a href="#fld-syrk.alpha">alpha</a> : 'a, <a href="#fld-syrk.a">a</a> : 'a Tensor.t, <a href="#fld-syrk.beta">beta</a> : 'a, <a href="#fld-syrk.c">c</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-herk">herk</a> : {<a href="#fld-herk.uplo">uplo</a> : uplo, <a href="#fld-herk.trans">trans</a> : trans, <a href="#fld-herk.alpha">alpha</a> : real, <a href="#fld-herk.a">a</a> : 'a Tensor.t, <a href="#fld-herk.beta">beta</a> : real, <a href="#fld-herk.c">c</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-syr2k">syr2k</a> : {<a href="#fld-syr2k.uplo">uplo</a> : uplo, <a href="#fld-syr2k.trans">trans</a> : trans, <a href="#fld-syr2k.alpha">alpha</a> : 'a, <a href="#fld-syr2k.a">a</a> : 'a Tensor.t, <a href="#fld-syr2k.b">b</a> : 'a Tensor.t, <a href="#fld-syr2k.beta">beta</a> : 'a, <a href="#fld-syr2k.c">c</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-her2k">her2k</a> : {<a href="#fld-her2k.uplo">uplo</a> : uplo, <a href="#fld-her2k.trans">trans</a> : trans, <a href="#fld-her2k.alpha">alpha</a> : 'a, <a href="#fld-her2k.a">a</a> : 'a Tensor.t, <a href="#fld-her2k.b">b</a> : 'a Tensor.t, <a href="#fld-her2k.beta">beta</a> : real, <a href="#fld-her2k.c">c</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-trmm">trmm</a> : {<a href="#fld-trmm.side">side</a> : side, <a href="#fld-trmm.uplo">uplo</a> : uplo, <a href="#fld-trmm.trans">trans</a> : trans, <a href="#fld-trmm.diag">diag</a> : diag, <a href="#fld-trmm.alpha">alpha</a> : 'a} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-trsm">trsm</a> : {<a href="#fld-trsm.side">side</a> : side, <a href="#fld-trsm.uplo">uplo</a> : uplo, <a href="#fld-trsm.trans">trans</a> : trans, <a href="#fld-trsm.diag">diag</a> : diag, <a href="#fld-trsm.alpha">alpha</a> : 'a} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  datatype <a href="#type-rotm_flag">rotm_flag</a> =
      <a href="#con-rotmfull">RotmFull</a>
    | <a href="#con-rotmoffdiag">RotmOffDiag</a>
    | <a href="#con-rotmdiag">RotmDiag</a>
    | <a href="#con-rotmidentity">RotmIdentity</a>
  type <a href="#type-rotm_params">rotm_params</a> = {
    <a href="#fld-rotm_params.flag">flag</a> : rotm_flag,
    <a href="#fld-rotm_params.h11">h11</a> : real,
    <a href="#fld-rotm_params.h12">h12</a> : real,
    <a href="#fld-rotm_params.h21">h21</a> : real,
    <a href="#fld-rotm_params.h22">h22</a> : real
  }
  val <a href="#val-rotmg">rotmg</a> : {<a href="#fld-rotmg.d1">d1</a> : real, <a href="#fld-rotmg.d2">d2</a> : real, <a href="#fld-rotmg.x1">x1</a> : real, <a href="#fld-rotmg.y1">y1</a> : real} -&gt; {
    d1 : real,
    d2 : real,
    x1 : real,
    params : rotm_params
  }
  val <a href="#val-rotm">rotm</a> : {<a href="#fld-rotm.params">params</a> : rotm_params, <a href="#fld-rotm.x">x</a> : Tensor.f64, <a href="#fld-rotm.y">y</a> : Tensor.f64} -&gt; Tensor.f64 * Tensor.f64
  type 'a <a href="#type-banded">banded</a> = {
    <a href="#fld-banded.m">m</a> : int,
    <a href="#fld-banded.n">n</a> : int,
    <a href="#fld-banded.kl">kl</a> : int,
    <a href="#fld-banded.ku">ku</a> : int,
    <a href="#fld-banded.data">data</a> : 'a Tensor.t
  }
  type 'a <a href="#type-sym_banded">sym_banded</a> = {
    <a href="#fld-sym_banded.uplo">uplo</a> : uplo,
    <a href="#fld-sym_banded.n">n</a> : int,
    <a href="#fld-sym_banded.k">k</a> : int,
    <a href="#fld-sym_banded.data">data</a> : 'a Tensor.t
  }
  type 'a <a href="#type-packed">packed</a> = {
    <a href="#fld-packed.uplo">uplo</a> : uplo,
    <a href="#fld-packed.n">n</a> : int,
    <a href="#fld-packed.data">data</a> : 'a Tensor.t
  }
  val <a href="#val-gbmv">gbmv</a> : {<a href="#fld-gbmv.trans">trans</a> : trans, <a href="#fld-gbmv.alpha">alpha</a> : 'a, <a href="#fld-gbmv.a">a</a> : 'a banded, <a href="#fld-gbmv.x">x</a> : 'a Tensor.t, <a href="#fld-gbmv.beta">beta</a> : 'a, <a href="#fld-gbmv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-sbmv">sbmv</a> : {<a href="#fld-sbmv.alpha">alpha</a> : 'a, <a href="#fld-sbmv.a">a</a> : 'a sym_banded, <a href="#fld-sbmv.x">x</a> : 'a Tensor.t, <a href="#fld-sbmv.beta">beta</a> : 'a, <a href="#fld-sbmv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-hbmv">hbmv</a> : {<a href="#fld-hbmv.alpha">alpha</a> : 'a, <a href="#fld-hbmv.a">a</a> : 'a sym_banded, <a href="#fld-hbmv.x">x</a> : 'a Tensor.t, <a href="#fld-hbmv.beta">beta</a> : 'a, <a href="#fld-hbmv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-tbmv">tbmv</a> : {<a href="#fld-tbmv.trans">trans</a> : trans, <a href="#fld-tbmv.diag">diag</a> : diag} -&gt; 'a sym_banded * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-tbsv">tbsv</a> : {<a href="#fld-tbsv.trans">trans</a> : trans, <a href="#fld-tbsv.diag">diag</a> : diag} -&gt; 'a sym_banded * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-spmv">spmv</a> : {<a href="#fld-spmv.alpha">alpha</a> : 'a, <a href="#fld-spmv.ap">ap</a> : 'a packed, <a href="#fld-spmv.x">x</a> : 'a Tensor.t, <a href="#fld-spmv.beta">beta</a> : 'a, <a href="#fld-spmv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-hpmv">hpmv</a> : {<a href="#fld-hpmv.alpha">alpha</a> : 'a, <a href="#fld-hpmv.ap">ap</a> : 'a packed, <a href="#fld-hpmv.x">x</a> : 'a Tensor.t, <a href="#fld-hpmv.beta">beta</a> : 'a, <a href="#fld-hpmv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-tpmv">tpmv</a> : {<a href="#fld-tpmv.trans">trans</a> : trans, <a href="#fld-tpmv.diag">diag</a> : diag} -&gt; 'a packed * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-tpsv">tpsv</a> : {<a href="#fld-tpsv.trans">trans</a> : trans, <a href="#fld-tpsv.diag">diag</a> : diag} -&gt; 'a packed * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-spr">spr</a> : {<a href="#fld-spr.alpha">alpha</a> : 'a, <a href="#fld-spr.x">x</a> : 'a Tensor.t, <a href="#fld-spr.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-hpr">hpr</a> : {<a href="#fld-hpr.alpha">alpha</a> : real, <a href="#fld-hpr.x">x</a> : 'a Tensor.t, <a href="#fld-hpr.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-spr2">spr2</a> : {<a href="#fld-spr2.alpha">alpha</a> : 'a, <a href="#fld-spr2.x">x</a> : 'a Tensor.t, <a href="#fld-spr2.y">y</a> : 'a Tensor.t, <a href="#fld-spr2.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-hpr2">hpr2</a> : {<a href="#fld-hpr2.alpha">alpha</a> : 'a, <a href="#fld-hpr2.x">x</a> : 'a Tensor.t, <a href="#fld-hpr2.y">y</a> : 'a Tensor.t, <a href="#fld-hpr2.ap">ap</a> : 'a packed} -&gt; 'a packed
  datatype <a href="#type-acc_prec">acc_prec</a> =
      <a href="#con-precdouble">PrecDouble</a>
    | <a href="#con-precexact">PrecExact</a>
  datatype <a href="#type-mat_norm_kind">mat_norm_kind</a> =
      <a href="#con-matnormfro">MatNormFro</a>
    | <a href="#con-matnormone">MatNormOne</a>
    | <a href="#con-matnorminf">MatNormInf</a>
    | <a href="#con-matnormmax">MatNormMax</a>
  val <a href="#val-dotex">dotEx</a> : {<a href="#fld-dotex.prec">prec</a> : acc_prec} -&gt; Tensor.f64 * Tensor.f64 -&gt; real
  val <a href="#val-dotcomplexex">dotComplexEx</a> : {<a href="#fld-dotcomplexex.conj">conj</a> : bool, <a href="#fld-dotcomplexex.prec">prec</a> : acc_prec} -&gt; Tensor.c128 * Tensor.c128 -&gt; TensorDtype.complex128
  val <a href="#val-gemvex">gemvEx</a> : {<a href="#fld-gemvex.trans">trans</a> : trans, <a href="#fld-gemvex.alpha">alpha</a> : real, <a href="#fld-gemvex.a">a</a> : Tensor.f64, <a href="#fld-gemvex.x">x</a> : Tensor.f64, <a href="#fld-gemvex.beta">beta</a> : real, <a href="#fld-gemvex.y">y</a> : Tensor.f64 option, <a href="#fld-gemvex.prec">prec</a> : acc_prec} -&gt; Tensor.f64
  val <a href="#val-gemvcomplexex">gemvComplexEx</a> : {<a href="#fld-gemvcomplexex.trans">trans</a> : trans, <a href="#fld-gemvcomplexex.alpha">alpha</a> : TensorDtype.complex128, <a href="#fld-gemvcomplexex.a">a</a> : Tensor.c128, <a href="#fld-gemvcomplexex.x">x</a> : Tensor.c128, <a href="#fld-gemvcomplexex.beta">beta</a> : TensorDtype.complex128, <a href="#fld-gemvcomplexex.y">y</a> : Tensor.c128 option, <a href="#fld-gemvcomplexex.prec">prec</a> : acc_prec} -&gt; Tensor.c128
  val <a href="#val-genorm">geNorm</a> : mat_norm_kind -&gt; 'a Tensor.t -&gt; real
  val <a href="#val-gescale">geScale</a> : {<a href="#fld-gescale.alpha">alpha</a> : 'a, <a href="#fld-gescale.beta">beta</a> : 'a, <a href="#fld-gescale.a">a</a> : 'a Tensor.t, <a href="#fld-gescale.b">b</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-gescalediag">geScaleDiag</a> : {<a href="#fld-gescalediag.side">side</a> : side, <a href="#fld-gescalediag.d">d</a> : 'a Tensor.t, <a href="#fld-gescalediag.a">a</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-intsum">intSum</a> : Tensor.i64 -&gt; Int64.int
  val <a href="#val-intasum">intAsum</a> : Tensor.i64 -&gt; Int64.int
  val <a href="#val-intmaxval">intMaxVal</a> : Tensor.i64 -&gt; {<a href="#fld-intmaxval.index">index</a> : int, <a href="#fld-intmaxval.value">value</a> : Int64.int}
  val <a href="#val-intminval">intMinVal</a> : Tensor.i64 -&gt; {<a href="#fld-intminval.index">index</a> : int, <a href="#fld-intminval.value">value</a> : Int64.int}
  val <a href="#val-intiamax">intIamax</a> : Tensor.i64 -&gt; int
  val <a href="#val-intdot">intDot</a> : Tensor.i64 * Tensor.i64 -&gt; Int64.int
  val <a href="#val-intaxpy">intAxpy</a> : {<a href="#fld-intaxpy.alpha">alpha</a> : Int64.int, <a href="#fld-intaxpy.x">x</a> : Tensor.i64, <a href="#fld-intaxpy.y">y</a> : Tensor.i64} -&gt; Tensor.i64
  val <a href="#val-intscal">intScal</a> : Int64.int * Tensor.i64 -&gt; Tensor.i64
end
</pre>

### <a name="type-trans"></a>`trans`

```sml
datatype trans =
    NoTrans
  | Trans
  | ConjTrans
```

Matrix transpose or conjugate-transpose selector for BLAS Level 2 and 3.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notrans"></a>`NoTrans` |  | Use matrix without transposition (`A`). |
| <a name="con-trans"></a>`Trans` |  | Transpose matrix (`A^T`). |
| <a name="con-conjtrans"></a>`ConjTrans` |  | Conjugate-transpose matrix (`A^H`; equals `A^T` on real matrices). |

### <a name="type-uplo"></a>`uplo`

```sml
datatype uplo =
    Upper
  | Lower
```

Triangle selector for symmetric, Hermitian, and triangular matrices.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-upper"></a>`Upper` |  | Use the upper triangular part of the matrix. |
| <a name="con-lower"></a>`Lower` |  | Use the lower triangular part of the matrix. |

### <a name="type-side"></a>`side`

```sml
datatype side =
    Left
  | Right
```

Side selector for [`symm`](#val-symm), [`hemm`](#val-hemm), [`trmm`](#val-trmm), and [`trsm`](#val-trsm).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-left"></a>`Left` |  | Triangular/symmetric matrix multiplies from the left (`A * B`). |
| <a name="con-right"></a>`Right` |  | Triangular/symmetric matrix multiplies from the right (`B * A`). |

### <a name="type-diag"></a>`diag`

```sml
datatype diag =
    NonUnit
  | UnitDiag
```

Diagonal unit assumption for triangular matrices.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nonunit"></a>`NonUnit` |  | Use the explicit diagonal entries of the matrix. |
| <a name="con-unitdiag"></a>`UnitDiag` |  | Assume all diagonal entries equal `1` without reading them. |

### <a name="type-f64_gemm_args"></a>`f64_gemm_args`

```sml
type f64_gemm_args = {
  transA : trans, transB : trans,
  m : int, n : int, k : int,
  alpha : real, a : RealVector.vector, aOff : int, lda : int,
  b : RealVector.vector, bOff : int, ldb : int,
  beta : real, c : RealArray.array, cOff : int, ldc : int
}
```

Row-major contiguous `F64` GEMM descriptor passed to pluggable native backends.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f64_gemm_args.transa"></a>`transA` | `trans` |  |
| <a name="fld-f64_gemm_args.transb"></a>`transB` | `trans` |  |
| <a name="fld-f64_gemm_args.m"></a>`m` | `int` |  |
| <a name="fld-f64_gemm_args.n"></a>`n` | `int` |  |
| <a name="fld-f64_gemm_args.k"></a>`k` | `int` |  |
| <a name="fld-f64_gemm_args.alpha"></a>`alpha` | `real` |  |
| <a name="fld-f64_gemm_args.a"></a>`a` | `RealVector.vector` |  |
| <a name="fld-f64_gemm_args.aoff"></a>`aOff` | `int` |  |
| <a name="fld-f64_gemm_args.lda"></a>`lda` | `int` |  |
| <a name="fld-f64_gemm_args.b"></a>`b` | `RealVector.vector` |  |
| <a name="fld-f64_gemm_args.boff"></a>`bOff` | `int` |  |
| <a name="fld-f64_gemm_args.ldb"></a>`ldb` | `int` |  |
| <a name="fld-f64_gemm_args.beta"></a>`beta` | `real` |  |
| <a name="fld-f64_gemm_args.c"></a>`c` | `RealArray.array` |  |
| <a name="fld-f64_gemm_args.coff"></a>`cOff` | `int` |  |
| <a name="fld-f64_gemm_args.ldc"></a>`ldc` | `int` |  |

### <a name="type-c128_gemm_args"></a>`c128_gemm_args`

```sml
type c128_gemm_args = {
  transA : trans, transB : trans,
  m : int, n : int, k : int,
  alpha : TensorDtype.complex128, a : RealVector.vector, aOff : int, lda : int,
  b : RealVector.vector, bOff : int, ldb : int,
  beta : TensorDtype.complex128, c : RealArray.array, cOff : int, ldc : int
}
```

Row-major contiguous `C128` GEMM descriptor (offsets/strides in complex elements).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c128_gemm_args.transa"></a>`transA` | `trans` |  |
| <a name="fld-c128_gemm_args.transb"></a>`transB` | `trans` |  |
| <a name="fld-c128_gemm_args.m"></a>`m` | `int` |  |
| <a name="fld-c128_gemm_args.n"></a>`n` | `int` |  |
| <a name="fld-c128_gemm_args.k"></a>`k` | `int` |  |
| <a name="fld-c128_gemm_args.alpha"></a>`alpha` | `TensorDtype.complex128` |  |
| <a name="fld-c128_gemm_args.a"></a>`a` | `RealVector.vector` |  |
| <a name="fld-c128_gemm_args.aoff"></a>`aOff` | `int` |  |
| <a name="fld-c128_gemm_args.lda"></a>`lda` | `int` |  |
| <a name="fld-c128_gemm_args.b"></a>`b` | `RealVector.vector` |  |
| <a name="fld-c128_gemm_args.boff"></a>`bOff` | `int` |  |
| <a name="fld-c128_gemm_args.ldb"></a>`ldb` | `int` |  |
| <a name="fld-c128_gemm_args.beta"></a>`beta` | `TensorDtype.complex128` |  |
| <a name="fld-c128_gemm_args.c"></a>`c` | `RealArray.array` |  |
| <a name="fld-c128_gemm_args.coff"></a>`cOff` | `int` |  |
| <a name="fld-c128_gemm_args.ldc"></a>`ldc` | `int` |  |

### <a name="type-f32_gemm_args"></a>`f32_gemm_args`

```sml
type f32_gemm_args = {
  transA : trans, transB : trans,
  m : int, n : int, k : int,
  alpha : Real32.real, a : Word8Vector.vector, aOff : int, lda : int,
  b : Word8Vector.vector, bOff : int, ldb : int,
  beta : Real32.real, c : Word8Array.array, cOff : int, ldc : int
}
```

Row-major contiguous `F32` GEMM descriptor (offsets/strides in `float32` elements).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f32_gemm_args.transa"></a>`transA` | `trans` |  |
| <a name="fld-f32_gemm_args.transb"></a>`transB` | `trans` |  |
| <a name="fld-f32_gemm_args.m"></a>`m` | `int` |  |
| <a name="fld-f32_gemm_args.n"></a>`n` | `int` |  |
| <a name="fld-f32_gemm_args.k"></a>`k` | `int` |  |
| <a name="fld-f32_gemm_args.alpha"></a>`alpha` | `Real32.real` |  |
| <a name="fld-f32_gemm_args.a"></a>`a` | `Word8Vector.vector` |  |
| <a name="fld-f32_gemm_args.aoff"></a>`aOff` | `int` |  |
| <a name="fld-f32_gemm_args.lda"></a>`lda` | `int` |  |
| <a name="fld-f32_gemm_args.b"></a>`b` | `Word8Vector.vector` |  |
| <a name="fld-f32_gemm_args.boff"></a>`bOff` | `int` |  |
| <a name="fld-f32_gemm_args.ldb"></a>`ldb` | `int` |  |
| <a name="fld-f32_gemm_args.beta"></a>`beta` | `Real32.real` |  |
| <a name="fld-f32_gemm_args.c"></a>`c` | `Word8Array.array` |  |
| <a name="fld-f32_gemm_args.coff"></a>`cOff` | `int` |  |
| <a name="fld-f32_gemm_args.ldc"></a>`ldc` | `int` |  |

### <a name="type-c64_gemm_args"></a>`c64_gemm_args`

```sml
type c64_gemm_args = {
  transA : trans, transB : trans,
  m : int, n : int, k : int,
  alpha : TensorDtype.complex64, a : Word8Vector.vector, aOff : int, lda : int,
  b : Word8Vector.vector, bOff : int, ldb : int,
  beta : TensorDtype.complex64, c : Word8Array.array, cOff : int, ldc : int
}
```

Row-major contiguous `C64` GEMM descriptor (offsets/strides in `complex64` elements).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c64_gemm_args.transa"></a>`transA` | `trans` |  |
| <a name="fld-c64_gemm_args.transb"></a>`transB` | `trans` |  |
| <a name="fld-c64_gemm_args.m"></a>`m` | `int` |  |
| <a name="fld-c64_gemm_args.n"></a>`n` | `int` |  |
| <a name="fld-c64_gemm_args.k"></a>`k` | `int` |  |
| <a name="fld-c64_gemm_args.alpha"></a>`alpha` | `TensorDtype.complex64` |  |
| <a name="fld-c64_gemm_args.a"></a>`a` | `Word8Vector.vector` |  |
| <a name="fld-c64_gemm_args.aoff"></a>`aOff` | `int` |  |
| <a name="fld-c64_gemm_args.lda"></a>`lda` | `int` |  |
| <a name="fld-c64_gemm_args.b"></a>`b` | `Word8Vector.vector` |  |
| <a name="fld-c64_gemm_args.boff"></a>`bOff` | `int` |  |
| <a name="fld-c64_gemm_args.ldb"></a>`ldb` | `int` |  |
| <a name="fld-c64_gemm_args.beta"></a>`beta` | `TensorDtype.complex64` |  |
| <a name="fld-c64_gemm_args.c"></a>`c` | `Word8Array.array` |  |
| <a name="fld-c64_gemm_args.coff"></a>`cOff` | `int` |  |
| <a name="fld-c64_gemm_args.ldc"></a>`ldc` | `int` |  |

### <a name="type-backend"></a>`backend`

```sml
type backend = {
  name : string,
  minFlops : IntInf.int,
  dgemm : (f64_gemm_args -> unit) option,
  sgemm : (f32_gemm_args -> unit) option,
  zgemm : (c128_gemm_args -> unit) option,
  cgemm : (c64_gemm_args -> unit) option
}
```

Pluggable accelerator interface: `NONE` fields fall back to pure-SML kernels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-backend.name"></a>`name` | `string` |  |
| <a name="fld-backend.minflops"></a>`minFlops` | `IntInf.int` |  |
| <a name="fld-backend.dgemm"></a>`dgemm` | `(f64_gemm_args -> unit) option` |  |
| <a name="fld-backend.sgemm"></a>`sgemm` | `(f32_gemm_args -> unit) option` |  |
| <a name="fld-backend.zgemm"></a>`zgemm` | `(c128_gemm_args -> unit) option` |  |
| <a name="fld-backend.cgemm"></a>`cgemm` | `(c64_gemm_args -> unit) option` |  |

### <a name="val-purebackend"></a>`pureBackend`

```sml
val pureBackend : backend
```

Built-in pure-SML cache-blocked BLAS backend.

### <a name="val-currentbackend"></a>`currentBackend`

```sml
val currentBackend : unit -> backend
```

`currentBackend ()` returns the currently active BLAS backend.

### <a name="val-registerbackend"></a>`registerBackend`

```sml
val registerBackend : backend -> unit
```

`registerBackend b` sets the global active BLAS backend to `b`.

### <a name="val-withbackend"></a>`withBackend`

```sml
val withBackend : backend -> (unit -> 'a) -> 'a
```

`withBackend b f` runs `f ()` with backend `b` and restores the prior backend on return or raise.

## High-Level Polymorphic / Batched Matrix Multiplication

### <a name="val-matmul"></a>`matmul`

```sml
val matmul : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`matmul (a, b)` computes NumPy-style [`@`](../../basis/sig/LIST.md#val-op-at) matrix multiplication with batch broadcasting (`F16`/`BF16` accumulated in `F64`).

### <a name="val-bmm"></a>`bmm`

```sml
val bmm : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`bmm (a, b)` multiplies strict 3-D batches `[B, M, K]` and `[B, K, N]` into `[B, M, N]` (`F16`/`BF16` accumulated in `F64`).

### <a name="val-mv"></a>`mv`

```sml
val mv : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`mv (a, x)` multiplies batch/2-D matrices `[..., M, K]` by vectors `[..., K]`.

### <a name="val-dot"></a>`dot`

```sml
val dot : 'a Tensor.t * 'a Tensor.t -> 'a
```

`dot (x, y)` computes the unconjugated 1-D inner product `sum_i x_i * y_i` (`F16`/`BF16` accumulated in `F64`).

### <a name="val-vdot"></a>`vdot`

```sml
val vdot : 'a Tensor.t * 'a Tensor.t -> 'a
```

`vdot (x, y)` computes the conjugated inner product `sum_i conj(x_i) * y_i`.

## BLAS Level 1

### <a name="val-axpy"></a>`axpy`

```sml
val axpy : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t
```

`axpy {alpha, x, y}` returns `alpha * x + y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axpy.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-axpy.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-axpy.y"></a>`y` | `'a Tensor.t` |  |

### <a name="val-axpyinto"></a>`axpyInto`

```sml
val axpyInto : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.Mut.t} -> unit
```

`axpyInto {alpha, x, y}` updates mutable `y` in place with `alpha * x + y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axpyinto.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-axpyinto.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-axpyinto.y"></a>`y` | `'a Tensor.Mut.t` |  |

### <a name="val-scal"></a>`scal`

```sml
val scal : 'a * 'a Tensor.t -> 'a Tensor.t
```

`scal (alpha, x)` returns `alpha * x`.

### <a name="val-nrm2"></a>`nrm2`

```sml
val nrm2 : 'a Tensor.t -> real
```

`nrm2 x` computes the overflow-safe Euclidean 2-norm `||x||_2`.

### <a name="val-asum"></a>`asum`

```sml
val asum : 'a Tensor.t -> real
```

`asum x` computes the BLAS 1-norm (`sum |x_i|`, or `sum (|re| + |im|)` for complex).

### <a name="val-iamax"></a>`iamax`

```sml
val iamax : 'a Tensor.t -> int
```

`iamax x` returns the 0-based index of the element with maximum `|re| + |im|` magnitude.

### <a name="val-rotg"></a>`rotg`

```sml
val rotg : real * real -> {c : real, s : real, r : real, z : real}
```

`rotg (a, b)` constructs a Givens plane rotation `{c, s, r, z}` eliminating `b`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rotg.c"></a>`c` | `real` |  |
| <a name="fld-rotg.s"></a>`s` | `real` |  |
| <a name="fld-rotg.r"></a>`r` | `real` |  |
| <a name="fld-rotg.z"></a>`z` | `real` |  |

### <a name="val-rot"></a>`rot`

```sml
val rot : {c : real, s : real, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64
```

`rot {c, s, x, y}` applies Givens rotation `(c, s)` returning `(c*x + s*y, c*y - s*x)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rot.c"></a>`c` | `real` |  |
| <a name="fld-rot.s"></a>`s` | `real` |  |
| <a name="fld-rot.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-rot.y"></a>`y` | `Tensor.f64` |  |

## BLAS Level 2

### <a name="val-gemv"></a>`gemv`

```sml
val gemv : {trans : trans, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`gemv {trans, alpha, a, x, beta, y}` computes `alpha * op(A) * x + beta * y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gemv.trans"></a>`trans` | `trans` |  |
| <a name="fld-gemv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-gemv.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-gemv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-gemv.beta"></a>`beta` | `'a` |  |
| <a name="fld-gemv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-symv"></a>`symv`

```sml
val symv : {uplo : uplo, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`symv {uplo, alpha, a, x, beta, y}` computes `alpha * A * x + beta * y` for symmetric `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symv.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-symv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-symv.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-symv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-symv.beta"></a>`beta` | `'a` |  |
| <a name="fld-symv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-hemv"></a>`hemv`

```sml
val hemv : {uplo : uplo, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`hemv {uplo, alpha, a, x, beta, y}` computes `alpha * A * x + beta * y` for Hermitian `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hemv.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-hemv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-hemv.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-hemv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-hemv.beta"></a>`beta` | `'a` |  |
| <a name="fld-hemv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-trmv"></a>`trmv`

```sml
val trmv : {uplo : uplo, trans : trans, diag : diag} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`trmv {uplo, trans, diag} (a, x)` computes `op(A) * x` for triangular `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trmv.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-trmv.trans"></a>`trans` | `trans` |  |
| <a name="fld-trmv.diag"></a>`diag` | `diag` |  |

### <a name="val-trsv"></a>`trsv`

```sml
val trsv : {uplo : uplo, trans : trans, diag : diag} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`trsv {uplo, trans, diag} (a, x)` solves `op(A) * y = x` for triangular `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trsv.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-trsv.trans"></a>`trans` | `trans` |  |
| <a name="fld-trsv.diag"></a>`diag` | `diag` |  |

### <a name="val-ger"></a>`ger`

```sml
val ger : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t option} -> 'a Tensor.t
```

`ger {alpha, x, y, a}` computes unconjugated rank-1 update `alpha * x * y^T + A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ger.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-ger.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-ger.y"></a>`y` | `'a Tensor.t` |  |
| <a name="fld-ger.a"></a>`a` | `'a Tensor.t option` |  |

### <a name="val-gerc"></a>`gerc`

```sml
val gerc : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t option} -> 'a Tensor.t
```

`gerc {alpha, x, y, a}` computes conjugated rank-1 update `alpha * x * y^H + A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gerc.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-gerc.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-gerc.y"></a>`y` | `'a Tensor.t` |  |
| <a name="fld-gerc.a"></a>`a` | `'a Tensor.t option` |  |

### <a name="val-syr"></a>`syr`

```sml
val syr : {uplo : uplo, alpha : 'a, x : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t
```

`syr {uplo, alpha, x, a}` updates triangle `uplo` of `a` with `alpha * x * x^T + A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syr.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-syr.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-syr.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-syr.a"></a>`a` | `'a Tensor.t` |  |

### <a name="val-her"></a>`her`

```sml
val her : {uplo : uplo, alpha : real, x : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t
```

`her {uplo, alpha, x, a}` updates triangle `uplo` of Hermitian `a` with `alpha * x * x^H + A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-her.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-her.alpha"></a>`alpha` | `real` |  |
| <a name="fld-her.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-her.a"></a>`a` | `'a Tensor.t` |  |

### <a name="val-syr2"></a>`syr2`

```sml
val syr2 : {uplo : uplo, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t
```

`syr2 {uplo, alpha, x, y, a}` updates triangle `uplo` with `alpha * (x * y^T + y * x^T) + A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syr2.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-syr2.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-syr2.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-syr2.y"></a>`y` | `'a Tensor.t` |  |
| <a name="fld-syr2.a"></a>`a` | `'a Tensor.t` |  |

### <a name="val-her2"></a>`her2`

```sml
val her2 : {uplo : uplo, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t
```

`her2 {uplo, alpha, x, y, a}` updates triangle `uplo` with `alpha * x * y^H + conj(alpha) * y * x^H + A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-her2.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-her2.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-her2.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-her2.y"></a>`y` | `'a Tensor.t` |  |
| <a name="fld-her2.a"></a>`a` | `'a Tensor.t` |  |

## BLAS Level 3

### <a name="val-gemm"></a>`gemm`

```sml
val gemm : {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
```

`gemm {transA, transB, alpha, a, b, beta, c}` computes `alpha * op(A) * op(B) + beta * C` (`F16`/`BF16` accumulated in `F64`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gemm.transa"></a>`transA` | `trans` |  |
| <a name="fld-gemm.transb"></a>`transB` | `trans` |  |
| <a name="fld-gemm.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-gemm.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-gemm.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-gemm.beta"></a>`beta` | `'a` |  |
| <a name="fld-gemm.c"></a>`c` | `'a Tensor.t option` |  |

### <a name="val-gemminto"></a>`gemmInto`

```sml
val gemmInto : {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.Mut.t} -> unit
```

`gemmInto {transA, transB, alpha, a, b, beta, c}` writes `alpha * op(A) * op(B) + beta * C` into `c` (`F16`/`BF16` via `F64`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gemminto.transa"></a>`transA` | `trans` |  |
| <a name="fld-gemminto.transb"></a>`transB` | `trans` |  |
| <a name="fld-gemminto.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-gemminto.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-gemminto.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-gemminto.beta"></a>`beta` | `'a` |  |
| <a name="fld-gemminto.c"></a>`c` | `'a Tensor.Mut.t` |  |

### <a name="val-symm"></a>`symm`

```sml
val symm : {side : side, uplo : uplo, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
```

`symm {side, uplo, alpha, a, b, beta, c}` multiplies symmetric `A` and general `B`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symm.side"></a>`side` | `side` |  |
| <a name="fld-symm.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-symm.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-symm.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-symm.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-symm.beta"></a>`beta` | `'a` |  |
| <a name="fld-symm.c"></a>`c` | `'a Tensor.t option` |  |

### <a name="val-hemm"></a>`hemm`

```sml
val hemm : {side : side, uplo : uplo, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
```

`hemm {side, uplo, alpha, a, b, beta, c}` multiplies Hermitian `A` and general `B`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hemm.side"></a>`side` | `side` |  |
| <a name="fld-hemm.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-hemm.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-hemm.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-hemm.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-hemm.beta"></a>`beta` | `'a` |  |
| <a name="fld-hemm.c"></a>`c` | `'a Tensor.t option` |  |

### <a name="val-syrk"></a>`syrk`

```sml
val syrk : {uplo : uplo, trans : trans, alpha : 'a, a : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
```

`syrk {uplo, trans, alpha, a, beta, c}` computes symmetric rank-k update on `uplo` triangle.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syrk.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-syrk.trans"></a>`trans` | `trans` |  |
| <a name="fld-syrk.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-syrk.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-syrk.beta"></a>`beta` | `'a` |  |
| <a name="fld-syrk.c"></a>`c` | `'a Tensor.t option` |  |

### <a name="val-herk"></a>`herk`

```sml
val herk : {uplo : uplo, trans : trans, alpha : real, a : 'a Tensor.t, beta : real, c : 'a Tensor.t option} -> 'a Tensor.t
```

`herk {uplo, trans, alpha, a, beta, c}` computes Hermitian rank-k update on `uplo` triangle.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-herk.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-herk.trans"></a>`trans` | `trans` |  |
| <a name="fld-herk.alpha"></a>`alpha` | `real` |  |
| <a name="fld-herk.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-herk.beta"></a>`beta` | `real` |  |
| <a name="fld-herk.c"></a>`c` | `'a Tensor.t option` |  |

### <a name="val-syr2k"></a>`syr2k`

```sml
val syr2k : {uplo : uplo, trans : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
```

`syr2k {uplo, trans, alpha, a, b, beta, c}` computes symmetric rank-2k update on `uplo` triangle.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syr2k.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-syr2k.trans"></a>`trans` | `trans` |  |
| <a name="fld-syr2k.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-syr2k.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-syr2k.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-syr2k.beta"></a>`beta` | `'a` |  |
| <a name="fld-syr2k.c"></a>`c` | `'a Tensor.t option` |  |

### <a name="val-her2k"></a>`her2k`

```sml
val her2k : {uplo : uplo, trans : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : real, c : 'a Tensor.t option} -> 'a Tensor.t
```

`her2k {uplo, trans, alpha, a, b, beta, c}` computes Hermitian rank-2k update on `uplo` triangle.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-her2k.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-her2k.trans"></a>`trans` | `trans` |  |
| <a name="fld-her2k.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-her2k.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-her2k.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-her2k.beta"></a>`beta` | `real` |  |
| <a name="fld-her2k.c"></a>`c` | `'a Tensor.t option` |  |

### <a name="val-trmm"></a>`trmm`

```sml
val trmm : {side : side, uplo : uplo, trans : trans, diag : diag, alpha : 'a} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`trmm {side, uplo, trans, diag, alpha} (a, b)` multiplies `B` by triangular `op(A)` scaled by `alpha`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trmm.side"></a>`side` | `side` |  |
| <a name="fld-trmm.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-trmm.trans"></a>`trans` | `trans` |  |
| <a name="fld-trmm.diag"></a>`diag` | `diag` |  |
| <a name="fld-trmm.alpha"></a>`alpha` | `'a` |  |

### <a name="val-trsm"></a>`trsm`

```sml
val trsm : {side : side, uplo : uplo, trans : trans, diag : diag, alpha : 'a} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`trsm {side, uplo, trans, diag, alpha} (a, b)` solves `op(A) * X = alpha * B` or `X * op(A) = alpha * B`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trsm.side"></a>`side` | `side` |  |
| <a name="fld-trsm.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-trsm.trans"></a>`trans` | `trans` |  |
| <a name="fld-trsm.diag"></a>`diag` | `diag` |  |
| <a name="fld-trsm.alpha"></a>`alpha` | `'a` |  |

## Modified Givens Rotations (\`F06\`)

### <a name="type-rotm_flag"></a>`rotm_flag`

```sml
datatype rotm_flag =
    RotmFull
  | RotmOffDiag
  | RotmDiag
  | RotmIdentity
```

Representation flag of a Gentleman modified Givens matrix `H`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rotmfull"></a>`RotmFull` |  | Full 2x2 matrix `[[h11, h12], [h21, h22]]`. |
| <a name="con-rotmoffdiag"></a>`RotmOffDiag` |  | Unit diagonal matrix `[[1, h12], [h21, 1]]`. |
| <a name="con-rotmdiag"></a>`RotmDiag` |  | Skew off-diagonal matrix `[[h11, 1], [~1, h22]]`. |
| <a name="con-rotmidentity"></a>`RotmIdentity` |  | Identity transformation `I`. |

### <a name="type-rotm_params"></a>`rotm_params`

```sml
type rotm_params = {
  flag : rotm_flag,
  h11 : real,
  h12 : real,
  h21 : real,
  h22 : real
}
```

Parameters of a modified Givens plane rotation returned by [`rotmg`](#val-rotmg).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rotm_params.flag"></a>`flag` | `rotm_flag` |  |
| <a name="fld-rotm_params.h11"></a>`h11` | `real` |  |
| <a name="fld-rotm_params.h12"></a>`h12` | `real` |  |
| <a name="fld-rotm_params.h21"></a>`h21` | `real` |  |
| <a name="fld-rotm_params.h22"></a>`h22` | `real` |  |

### <a name="val-rotmg"></a>`rotmg`

```sml
val rotmg : {d1 : real, d2 : real, x1 : real, y1 : real} -> {
  d1 : real,
  d2 : real,
  x1 : real,
  params : rotm_params
}
```

`rotmg {d1, d2, x1, y1}` constructs a modified Givens rotation eliminating `y1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rotmg.d1"></a>`d1` | `real` |  |
| <a name="fld-rotmg.d2"></a>`d2` | `real` |  |
| <a name="fld-rotmg.x1"></a>`x1` | `real` |  |
| <a name="fld-rotmg.y1"></a>`y1` | `real` |  |

### <a name="val-rotm"></a>`rotm`

```sml
val rotm : {params : rotm_params, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64
```

`rotm {params, x, y}` applies modified Givens rotation `params` to 1-D vectors `x` and `y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rotm.params"></a>`params` | `rotm_params` |  |
| <a name="fld-rotm.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-rotm.y"></a>`y` | `Tensor.f64` |  |

## Banded &amp; Packed Storage Types &amp; BLAS Level 2 (\`F06\`)

### <a name="type-banded"></a>`banded`

```sml
type 'a banded = {
  m : int,
  n : int,
  kl : int,
  ku : int,
  data : 'a Tensor.t
}
```

General `m x n` banded matrix with `kl` subdiagonals and `ku` superdiagonals (`data` shape `[kl + ku + 1, n]`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-banded.m"></a>`m` | `int` |  |
| <a name="fld-banded.n"></a>`n` | `int` |  |
| <a name="fld-banded.kl"></a>`kl` | `int` |  |
| <a name="fld-banded.ku"></a>`ku` | `int` |  |
| <a name="fld-banded.data"></a>`data` | `'a Tensor.t` |  |

### <a name="type-sym_banded"></a>`sym_banded`

```sml
type 'a sym_banded = {
  uplo : uplo,
  n : int,
  k : int,
  data : 'a Tensor.t
}
```

Symmetric, Hermitian, or triangular `n x n` banded matrix with bandwidth `k` (`data` shape `[k + 1, n]`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sym_banded.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-sym_banded.n"></a>`n` | `int` |  |
| <a name="fld-sym_banded.k"></a>`k` | `int` |  |
| <a name="fld-sym_banded.data"></a>`data` | `'a Tensor.t` |  |

### <a name="type-packed"></a>`packed`

```sml
type 'a packed = {
  uplo : uplo,
  n : int,
  data : 'a Tensor.t
}
```

Packed triangular, symmetric, or Hermitian `n x n` matrix (`data` shape `[n * (n + 1) div 2]`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packed.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-packed.n"></a>`n` | `int` |  |
| <a name="fld-packed.data"></a>`data` | `'a Tensor.t` |  |

### <a name="val-gbmv"></a>`gbmv`

```sml
val gbmv : {trans : trans, alpha : 'a, a : 'a banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`gbmv {trans, alpha, a, x, beta, y}` computes `alpha * op(A) * x + beta * y` for banded `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gbmv.trans"></a>`trans` | `trans` |  |
| <a name="fld-gbmv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-gbmv.a"></a>`a` | `'a banded` |  |
| <a name="fld-gbmv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-gbmv.beta"></a>`beta` | `'a` |  |
| <a name="fld-gbmv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-sbmv"></a>`sbmv`

```sml
val sbmv : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`sbmv {alpha, a, x, beta, y}` computes `alpha * A * x + beta * y` for symmetric banded `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sbmv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-sbmv.a"></a>`a` | `'a sym_banded` |  |
| <a name="fld-sbmv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-sbmv.beta"></a>`beta` | `'a` |  |
| <a name="fld-sbmv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-hbmv"></a>`hbmv`

```sml
val hbmv : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`hbmv {alpha, a, x, beta, y}` computes `alpha * A * x + beta * y` for Hermitian banded `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hbmv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-hbmv.a"></a>`a` | `'a sym_banded` |  |
| <a name="fld-hbmv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-hbmv.beta"></a>`beta` | `'a` |  |
| <a name="fld-hbmv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-tbmv"></a>`tbmv`

```sml
val tbmv : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t
```

`tbmv {trans, diag} (a, x)` computes `op(A) * x` for triangular banded `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tbmv.trans"></a>`trans` | `trans` |  |
| <a name="fld-tbmv.diag"></a>`diag` | `diag` |  |

### <a name="val-tbsv"></a>`tbsv`

```sml
val tbsv : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t
```

`tbsv {trans, diag} (a, x)` solves `op(A) * y = x` for triangular banded `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tbsv.trans"></a>`trans` | `trans` |  |
| <a name="fld-tbsv.diag"></a>`diag` | `diag` |  |

### <a name="val-spmv"></a>`spmv`

```sml
val spmv : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`spmv {alpha, ap, x, beta, y}` computes `alpha * A * x + beta * y` for packed symmetric `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spmv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-spmv.ap"></a>`ap` | `'a packed` |  |
| <a name="fld-spmv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-spmv.beta"></a>`beta` | `'a` |  |
| <a name="fld-spmv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-hpmv"></a>`hpmv`

```sml
val hpmv : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`hpmv {alpha, ap, x, beta, y}` computes `alpha * A * x + beta * y` for packed Hermitian `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hpmv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-hpmv.ap"></a>`ap` | `'a packed` |  |
| <a name="fld-hpmv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-hpmv.beta"></a>`beta` | `'a` |  |
| <a name="fld-hpmv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-tpmv"></a>`tpmv`

```sml
val tpmv : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t
```

`tpmv {trans, diag} (ap, x)` computes `op(A) * x` for packed triangular `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tpmv.trans"></a>`trans` | `trans` |  |
| <a name="fld-tpmv.diag"></a>`diag` | `diag` |  |

### <a name="val-tpsv"></a>`tpsv`

```sml
val tpsv : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t
```

`tpsv {trans, diag} (ap, x)` solves `op(A) * y = x` for packed triangular `A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tpsv.trans"></a>`trans` | `trans` |  |
| <a name="fld-tpsv.diag"></a>`diag` | `diag` |  |

### <a name="val-spr"></a>`spr`

```sml
val spr : {alpha : 'a, x : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`spr {alpha, x, ap}` computes packed symmetric rank-1 update `alpha * x * x^T + A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spr.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-spr.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-spr.ap"></a>`ap` | `'a packed` |  |

### <a name="val-hpr"></a>`hpr`

```sml
val hpr : {alpha : real, x : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`hpr {alpha, x, ap}` computes packed Hermitian rank-1 update `alpha * x * x^H + A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hpr.alpha"></a>`alpha` | `real` |  |
| <a name="fld-hpr.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-hpr.ap"></a>`ap` | `'a packed` |  |

### <a name="val-spr2"></a>`spr2`

```sml
val spr2 : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`spr2 {alpha, x, y, ap}` computes packed symmetric rank-2 update `alpha * (x * y^T + y * x^T) + A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spr2.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-spr2.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-spr2.y"></a>`y` | `'a Tensor.t` |  |
| <a name="fld-spr2.ap"></a>`ap` | `'a packed` |  |

### <a name="val-hpr2"></a>`hpr2`

```sml
val hpr2 : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`hpr2 {alpha, x, y, ap}` computes packed Hermitian rank-2 update `alpha * x * y^H + conj(alpha) * y * x^H + A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hpr2.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-hpr2.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-hpr2.y"></a>`y` | `'a Tensor.t` |  |
| <a name="fld-hpr2.ap"></a>`ap` | `'a packed` |  |

## Extended-Precision BLAS &amp; Support Operations (\`F16\`)

### <a name="type-acc_prec"></a>`acc_prec`

```sml
datatype acc_prec =
    PrecDouble
  | PrecExact
```

Accumulation precision mode for extended-precision BLAS kernels backed by [`DotAcc`](../../math/float/str/DotAcc.md).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-precdouble"></a>`PrecDouble` |  | Double-double (2-fold) error-compensated accumulation (`DotAcc.dot2`). |
| <a name="con-precexact"></a>`PrecExact` |  | Correctly rounded exact expansion accumulation (`DotAcc.dotExact`). |

### <a name="type-mat_norm_kind"></a>`mat_norm_kind`

```sml
datatype mat_norm_kind =
    MatNormFro
  | MatNormOne
  | MatNormInf
  | MatNormMax
```

Matrix norm kind for [`geNorm`](#val-genorm) (`F16`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-matnormfro"></a>`MatNormFro` |  | Overflow-safe Frobenius norm `\|\|A\|\|_F`. |
| <a name="con-matnormone"></a>`MatNormOne` |  | Maximum absolute column sum `\|\|A\|\|_1`. |
| <a name="con-matnorminf"></a>`MatNormInf` |  | Maximum absolute row sum `\|\|A\|\|_inf`. |
| <a name="con-matnormmax"></a>`MatNormMax` |  | Maximum absolute element `max \|A_ij\|`. |

### <a name="val-dotex"></a>`dotEx`

```sml
val dotEx : {prec : acc_prec} -> Tensor.f64 * Tensor.f64 -> real
```

`dotEx {prec} (x, y)` computes the extended-precision real inner product of 1-D `F64` tensors via [`DotAcc`](../../math/float/str/DotAcc.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dotex.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-dotcomplexex"></a>`dotComplexEx`

```sml
val dotComplexEx : {conj : bool, prec : acc_prec} -> Tensor.c128 * Tensor.c128 -> TensorDtype.complex128
```

`dotComplexEx {conj, prec} (x, y)` computes the extended-precision complex inner product of 1-D `C128` tensors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dotcomplexex.conj"></a>`conj` | `bool` |  |
| <a name="fld-dotcomplexex.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-gemvex"></a>`gemvEx`

```sml
val gemvEx : {trans : trans, alpha : real, a : Tensor.f64, x : Tensor.f64, beta : real, y : Tensor.f64 option, prec : acc_prec} -> Tensor.f64
```

`gemvEx {trans, alpha, a, x, beta, y, prec}` computes extended-precision `alpha * op(A) * x + beta * y` via [`DotAcc`](../../math/float/str/DotAcc.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gemvex.trans"></a>`trans` | `trans` |  |
| <a name="fld-gemvex.alpha"></a>`alpha` | `real` |  |
| <a name="fld-gemvex.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-gemvex.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-gemvex.beta"></a>`beta` | `real` |  |
| <a name="fld-gemvex.y"></a>`y` | `Tensor.f64 option` |  |
| <a name="fld-gemvex.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-gemvcomplexex"></a>`gemvComplexEx`

```sml
val gemvComplexEx : {trans : trans, alpha : TensorDtype.complex128, a : Tensor.c128, x : Tensor.c128, beta : TensorDtype.complex128, y : Tensor.c128 option, prec : acc_prec} -> Tensor.c128
```

`gemvComplexEx {trans, alpha, a, x, beta, y, prec}` computes extended-precision complex `alpha * op(A) * x + beta * y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gemvcomplexex.trans"></a>`trans` | `trans` |  |
| <a name="fld-gemvcomplexex.alpha"></a>`alpha` | `TensorDtype.complex128` |  |
| <a name="fld-gemvcomplexex.a"></a>`a` | `Tensor.c128` |  |
| <a name="fld-gemvcomplexex.x"></a>`x` | `Tensor.c128` |  |
| <a name="fld-gemvcomplexex.beta"></a>`beta` | `TensorDtype.complex128` |  |
| <a name="fld-gemvcomplexex.y"></a>`y` | `Tensor.c128 option` |  |
| <a name="fld-gemvcomplexex.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-genorm"></a>`geNorm`

```sml
val geNorm : mat_norm_kind -> 'a Tensor.t -> real
```

`geNorm kind a` computes matrix norm `kind` (`Fro`, `One`, `Inf`, or `Max`) of 2-D matrix `a`.

### <a name="val-gescale"></a>`geScale`

```sml
val geScale : {alpha : 'a, beta : 'a, a : 'a Tensor.t, b : 'a Tensor.t option} -> 'a Tensor.t
```

`geScale {alpha, beta, a, b}` computes `alpha * A + beta * B` (or `alpha * A` when `b` is `NONE`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gescale.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-gescale.beta"></a>`beta` | `'a` |  |
| <a name="fld-gescale.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-gescale.b"></a>`b` | `'a Tensor.t option` |  |

### <a name="val-gescalediag"></a>`geScaleDiag`

```sml
val geScaleDiag : {side : side, d : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t
```

`geScaleDiag {side, d, a}` scales rows ([`Left`](#con-left)) or columns ([`Right`](#con-right)) of 2-D `a` by 1-D vector `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gescalediag.side"></a>`side` | `side` |  |
| <a name="fld-gescalediag.d"></a>`d` | `'a Tensor.t` |  |
| <a name="fld-gescalediag.a"></a>`a` | `'a Tensor.t` |  |

### <a name="val-intsum"></a>`intSum`

```sml
val intSum : Tensor.i64 -> Int64.int
```

`intSum x` computes the exact [`Int64.int`](../../basis/sig/INTEGER.md#type-int) sum of elements of 1-D `i64` tensor `x`.

### <a name="val-intasum"></a>`intAsum`

```sml
val intAsum : Tensor.i64 -> Int64.int
```

`intAsum x` computes the sum of absolute values of 1-D `i64` tensor `x`.

### <a name="val-intmaxval"></a>`intMaxVal`

```sml
val intMaxVal : Tensor.i64 -> {index : int, value : Int64.int}
```

`intMaxVal x` returns the 0-based index and value of the maximum element in non-empty 1-D `i64` tensor `x`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-intmaxval.index"></a>`index` | `int` |  |
| <a name="fld-intmaxval.value"></a>`value` | `Int64.int` |  |

### <a name="val-intminval"></a>`intMinVal`

```sml
val intMinVal : Tensor.i64 -> {index : int, value : Int64.int}
```

`intMinVal x` returns the 0-based index and value of the minimum element in non-empty 1-D `i64` tensor `x`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-intminval.index"></a>`index` | `int` |  |
| <a name="fld-intminval.value"></a>`value` | `Int64.int` |  |

### <a name="val-intiamax"></a>`intIamax`

```sml
val intIamax : Tensor.i64 -> int
```

`intIamax x` returns the 0-based index of the element with maximum absolute value in 1-D `i64` tensor `x`.

### <a name="val-intdot"></a>`intDot`

```sml
val intDot : Tensor.i64 * Tensor.i64 -> Int64.int
```

`intDot (x, y)` computes the [`Int64.int`](../../basis/sig/INTEGER.md#type-int) inner product of 1-D `i64` tensors `x` and `y`.

### <a name="val-intaxpy"></a>`intAxpy`

```sml
val intAxpy : {alpha : Int64.int, x : Tensor.i64, y : Tensor.i64} -> Tensor.i64
```

`intAxpy {alpha, x, y}` computes `alpha * x + y` on 1-D `i64` tensors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-intaxpy.alpha"></a>`alpha` | `Int64.int` |  |
| <a name="fld-intaxpy.x"></a>`x` | `Tensor.i64` |  |
| <a name="fld-intaxpy.y"></a>`y` | `Tensor.i64` |  |

### <a name="val-intscal"></a>`intScal`

```sml
val intScal : Int64.int * Tensor.i64 -> Tensor.i64
```

`intScal (alpha, x)` computes `alpha * x` on a 1-D `i64` tensor.

---

<sub>Generated by runedoc from lib/tensor/blas\_sig.sml; do not edit.</sub>
