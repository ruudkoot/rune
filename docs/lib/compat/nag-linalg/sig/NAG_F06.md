# signature NAG_F06

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F06**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 60 of 60 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f06\_sig.sml](../../../../../lib/compat/nag/linalg/nag_f06_sig.sml) |

## Synopsis

```sml
signature NAG_F06
structure NagF06 :> NAG_F06
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF06`](../str/NagF06.md) | NAG Mark 31.1 Chapter F06 compatibility facade. | [lib/compat/nag/linalg/nag\_f06.sml](../../../../../lib/compat/nag/linalg/nag_f06.sml) |

NAG Mark 31.1 Chapter `F06` linear algebra support (BLAS Levels 1-3,
dense, banded, packed, and Givens rotations) compatibility facade.

**Equivalents** NAG Mark 31.1 `F06` ([`f06ea`](#val-f06ea)\-[`f06yg`](#val-f06yg), banded [`f06pb`](#val-f06pb)\-[`f06pk`](#val-f06pk),
packed [`f06pe`](#val-f06pe)\-[`f06ss`](#val-f06ss), modified Givens [`f06bc`](#val-f06bc)/[`f06eq`](#val-f06eq)); [`Blas`](../../../tensor/str/Blas.md).

## Contents

[BLAS Level 1 &amp; Givens](#blas-level-1--givens) &middot;
[BLAS Level 2 (Dense, Banded &amp; Packed)](#blas-level-2-dense-banded--packed) &middot;
[BLAS Level 3](#blas-level-3)

## Interface

<pre>
signature NAG_F06 =
sig
  type <a href="#type-trans">trans</a> = Blas.trans
  type <a href="#type-uplo">uplo</a> = Blas.uplo
  type <a href="#type-side">side</a> = Blas.side
  type <a href="#type-diag">diag</a> = Blas.diag
  type <a href="#type-rotm_params">rotm_params</a> = Blas.rotm_params
  type 'a <a href="#type-banded">banded</a> = 'a Blas.banded
  type 'a <a href="#type-sym_banded">sym_banded</a> = 'a Blas.sym_banded
  type 'a <a href="#type-packed">packed</a> = 'a Blas.packed
  val <a href="#val-f06ea">f06ea</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a
  val <a href="#val-nag_ddot">nag_ddot</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a
  val <a href="#val-f06ec">f06ec</a> : {<a href="#fld-f06ec.alpha">alpha</a> : 'a, <a href="#fld-f06ec.x">x</a> : 'a Tensor.t, <a href="#fld-f06ec.y">y</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-nag_daxpy">nag_daxpy</a> : {<a href="#fld-nag_daxpy.alpha">alpha</a> : 'a, <a href="#fld-nag_daxpy.x">x</a> : 'a Tensor.t, <a href="#fld-nag_daxpy.y">y</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-f06ed">f06ed</a> : 'a * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dscal">nag_dscal</a> : 'a * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f06ej">f06ej</a> : 'a Tensor.t -&gt; real
  val <a href="#val-nag_dnrm2">nag_dnrm2</a> : 'a Tensor.t -&gt; real
  val <a href="#val-f06ek">f06ek</a> : 'a Tensor.t -&gt; real
  val <a href="#val-nag_dasum">nag_dasum</a> : 'a Tensor.t -&gt; real
  val <a href="#val-f06jl">f06jl</a> : 'a Tensor.t -&gt; int
  val <a href="#val-nag_idamax">nag_idamax</a> : 'a Tensor.t -&gt; int
  val <a href="#val-f06ba">f06ba</a> : real * real -&gt; {<a href="#fld-f06ba.c">c</a> : real, <a href="#fld-f06ba.s">s</a> : real, <a href="#fld-f06ba.r">r</a> : real, <a href="#fld-f06ba.z">z</a> : real}
  val <a href="#val-nag_drotg">nag_drotg</a> : real * real -&gt; {<a href="#fld-nag_drotg.c">c</a> : real, <a href="#fld-nag_drotg.s">s</a> : real, <a href="#fld-nag_drotg.r">r</a> : real, <a href="#fld-nag_drotg.z">z</a> : real}
  val <a href="#val-f06ep">f06ep</a> : {<a href="#fld-f06ep.c">c</a> : real, <a href="#fld-f06ep.s">s</a> : real, <a href="#fld-f06ep.x">x</a> : Tensor.f64, <a href="#fld-f06ep.y">y</a> : Tensor.f64} -&gt; Tensor.f64 * Tensor.f64
  val <a href="#val-nag_drot">nag_drot</a> : {<a href="#fld-nag_drot.c">c</a> : real, <a href="#fld-nag_drot.s">s</a> : real, <a href="#fld-nag_drot.x">x</a> : Tensor.f64, <a href="#fld-nag_drot.y">y</a> : Tensor.f64} -&gt; Tensor.f64 * Tensor.f64
  val <a href="#val-f06bc">f06bc</a> : {<a href="#fld-f06bc.d1">d1</a> : real, <a href="#fld-f06bc.d2">d2</a> : real, <a href="#fld-f06bc.x1">x1</a> : real, <a href="#fld-f06bc.y1">y1</a> : real} -&gt; {d1 : real, d2 : real, x1 : real, params : rotm_params}
  val <a href="#val-nag_drotmg">nag_drotmg</a> : {<a href="#fld-nag_drotmg.d1">d1</a> : real, <a href="#fld-nag_drotmg.d2">d2</a> : real, <a href="#fld-nag_drotmg.x1">x1</a> : real, <a href="#fld-nag_drotmg.y1">y1</a> : real} -&gt; {d1 : real, d2 : real, x1 : real, params : rotm_params}
  val <a href="#val-f06eq">f06eq</a> : {<a href="#fld-f06eq.params">params</a> : rotm_params, <a href="#fld-f06eq.x">x</a> : Tensor.f64, <a href="#fld-f06eq.y">y</a> : Tensor.f64} -&gt; Tensor.f64 * Tensor.f64
  val <a href="#val-nag_drotm">nag_drotm</a> : {<a href="#fld-nag_drotm.params">params</a> : rotm_params, <a href="#fld-nag_drotm.x">x</a> : Tensor.f64, <a href="#fld-nag_drotm.y">y</a> : Tensor.f64} -&gt; Tensor.f64 * Tensor.f64
  val <a href="#val-f06pa">f06pa</a> : {<a href="#fld-f06pa.trans">trans</a> : trans, <a href="#fld-f06pa.alpha">alpha</a> : 'a, <a href="#fld-f06pa.a">a</a> : 'a Tensor.t, <a href="#fld-f06pa.x">x</a> : 'a Tensor.t, <a href="#fld-f06pa.beta">beta</a> : 'a, <a href="#fld-f06pa.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-nag_dgemv">nag_dgemv</a> : {<a href="#fld-nag_dgemv.trans">trans</a> : trans, <a href="#fld-nag_dgemv.alpha">alpha</a> : 'a, <a href="#fld-nag_dgemv.a">a</a> : 'a Tensor.t, <a href="#fld-nag_dgemv.x">x</a> : 'a Tensor.t, <a href="#fld-nag_dgemv.beta">beta</a> : 'a, <a href="#fld-nag_dgemv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-f06pb">f06pb</a> : {<a href="#fld-f06pb.trans">trans</a> : trans, <a href="#fld-f06pb.alpha">alpha</a> : 'a, <a href="#fld-f06pb.a">a</a> : 'a banded, <a href="#fld-f06pb.x">x</a> : 'a Tensor.t, <a href="#fld-f06pb.beta">beta</a> : 'a, <a href="#fld-f06pb.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-nag_dgbmv">nag_dgbmv</a> : {<a href="#fld-nag_dgbmv.trans">trans</a> : trans, <a href="#fld-nag_dgbmv.alpha">alpha</a> : 'a, <a href="#fld-nag_dgbmv.a">a</a> : 'a banded, <a href="#fld-nag_dgbmv.x">x</a> : 'a Tensor.t, <a href="#fld-nag_dgbmv.beta">beta</a> : 'a, <a href="#fld-nag_dgbmv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-f06pd">f06pd</a> : {<a href="#fld-f06pd.alpha">alpha</a> : 'a, <a href="#fld-f06pd.a">a</a> : 'a sym_banded, <a href="#fld-f06pd.x">x</a> : 'a Tensor.t, <a href="#fld-f06pd.beta">beta</a> : 'a, <a href="#fld-f06pd.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-nag_dsbmv">nag_dsbmv</a> : {<a href="#fld-nag_dsbmv.alpha">alpha</a> : 'a, <a href="#fld-nag_dsbmv.a">a</a> : 'a sym_banded, <a href="#fld-nag_dsbmv.x">x</a> : 'a Tensor.t, <a href="#fld-nag_dsbmv.beta">beta</a> : 'a, <a href="#fld-nag_dsbmv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-f06sd">f06sd</a> : {<a href="#fld-f06sd.alpha">alpha</a> : 'a, <a href="#fld-f06sd.a">a</a> : 'a sym_banded, <a href="#fld-f06sd.x">x</a> : 'a Tensor.t, <a href="#fld-f06sd.beta">beta</a> : 'a, <a href="#fld-f06sd.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-nag_zhbmv">nag_zhbmv</a> : {<a href="#fld-nag_zhbmv.alpha">alpha</a> : 'a, <a href="#fld-nag_zhbmv.a">a</a> : 'a sym_banded, <a href="#fld-nag_zhbmv.x">x</a> : 'a Tensor.t, <a href="#fld-nag_zhbmv.beta">beta</a> : 'a, <a href="#fld-nag_zhbmv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-f06pg">f06pg</a> : {<a href="#fld-f06pg.trans">trans</a> : trans, <a href="#fld-f06pg.diag">diag</a> : diag} -&gt; 'a sym_banded * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dtbmv">nag_dtbmv</a> : {<a href="#fld-nag_dtbmv.trans">trans</a> : trans, <a href="#fld-nag_dtbmv.diag">diag</a> : diag} -&gt; 'a sym_banded * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f06pk">f06pk</a> : {<a href="#fld-f06pk.trans">trans</a> : trans, <a href="#fld-f06pk.diag">diag</a> : diag} -&gt; 'a sym_banded * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dtbsv">nag_dtbsv</a> : {<a href="#fld-nag_dtbsv.trans">trans</a> : trans, <a href="#fld-nag_dtbsv.diag">diag</a> : diag} -&gt; 'a sym_banded * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f06pe">f06pe</a> : {<a href="#fld-f06pe.alpha">alpha</a> : 'a, <a href="#fld-f06pe.ap">ap</a> : 'a packed, <a href="#fld-f06pe.x">x</a> : 'a Tensor.t, <a href="#fld-f06pe.beta">beta</a> : 'a, <a href="#fld-f06pe.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-nag_dspmv">nag_dspmv</a> : {<a href="#fld-nag_dspmv.alpha">alpha</a> : 'a, <a href="#fld-nag_dspmv.ap">ap</a> : 'a packed, <a href="#fld-nag_dspmv.x">x</a> : 'a Tensor.t, <a href="#fld-nag_dspmv.beta">beta</a> : 'a, <a href="#fld-nag_dspmv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-f06se">f06se</a> : {<a href="#fld-f06se.alpha">alpha</a> : 'a, <a href="#fld-f06se.ap">ap</a> : 'a packed, <a href="#fld-f06se.x">x</a> : 'a Tensor.t, <a href="#fld-f06se.beta">beta</a> : 'a, <a href="#fld-f06se.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-nag_zhpmv">nag_zhpmv</a> : {<a href="#fld-nag_zhpmv.alpha">alpha</a> : 'a, <a href="#fld-nag_zhpmv.ap">ap</a> : 'a packed, <a href="#fld-nag_zhpmv.x">x</a> : 'a Tensor.t, <a href="#fld-nag_zhpmv.beta">beta</a> : 'a, <a href="#fld-nag_zhpmv.y">y</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-f06ph">f06ph</a> : {<a href="#fld-f06ph.trans">trans</a> : trans, <a href="#fld-f06ph.diag">diag</a> : diag} -&gt; 'a packed * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dtpmv">nag_dtpmv</a> : {<a href="#fld-nag_dtpmv.trans">trans</a> : trans, <a href="#fld-nag_dtpmv.diag">diag</a> : diag} -&gt; 'a packed * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f06pl">f06pl</a> : {<a href="#fld-f06pl.trans">trans</a> : trans, <a href="#fld-f06pl.diag">diag</a> : diag} -&gt; 'a packed * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dtpsv">nag_dtpsv</a> : {<a href="#fld-nag_dtpsv.trans">trans</a> : trans, <a href="#fld-nag_dtpsv.diag">diag</a> : diag} -&gt; 'a packed * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f06pq">f06pq</a> : {<a href="#fld-f06pq.alpha">alpha</a> : 'a, <a href="#fld-f06pq.x">x</a> : 'a Tensor.t, <a href="#fld-f06pq.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-nag_dspr">nag_dspr</a> : {<a href="#fld-nag_dspr.alpha">alpha</a> : 'a, <a href="#fld-nag_dspr.x">x</a> : 'a Tensor.t, <a href="#fld-nag_dspr.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-f06sq">f06sq</a> : {<a href="#fld-f06sq.alpha">alpha</a> : real, <a href="#fld-f06sq.x">x</a> : 'a Tensor.t, <a href="#fld-f06sq.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-nag_zhpr">nag_zhpr</a> : {<a href="#fld-nag_zhpr.alpha">alpha</a> : real, <a href="#fld-nag_zhpr.x">x</a> : 'a Tensor.t, <a href="#fld-nag_zhpr.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-f06ps">f06ps</a> : {<a href="#fld-f06ps.alpha">alpha</a> : 'a, <a href="#fld-f06ps.x">x</a> : 'a Tensor.t, <a href="#fld-f06ps.y">y</a> : 'a Tensor.t, <a href="#fld-f06ps.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-nag_dspr2">nag_dspr2</a> : {<a href="#fld-nag_dspr2.alpha">alpha</a> : 'a, <a href="#fld-nag_dspr2.x">x</a> : 'a Tensor.t, <a href="#fld-nag_dspr2.y">y</a> : 'a Tensor.t, <a href="#fld-nag_dspr2.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-f06ss">f06ss</a> : {<a href="#fld-f06ss.alpha">alpha</a> : 'a, <a href="#fld-f06ss.x">x</a> : 'a Tensor.t, <a href="#fld-f06ss.y">y</a> : 'a Tensor.t, <a href="#fld-f06ss.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-nag_zhpr2">nag_zhpr2</a> : {<a href="#fld-nag_zhpr2.alpha">alpha</a> : 'a, <a href="#fld-nag_zhpr2.x">x</a> : 'a Tensor.t, <a href="#fld-nag_zhpr2.y">y</a> : 'a Tensor.t, <a href="#fld-nag_zhpr2.ap">ap</a> : 'a packed} -&gt; 'a packed
  val <a href="#val-f06ya">f06ya</a> : {<a href="#fld-f06ya.transa">transA</a> : trans, <a href="#fld-f06ya.transb">transB</a> : trans, <a href="#fld-f06ya.alpha">alpha</a> : 'a, <a href="#fld-f06ya.a">a</a> : 'a Tensor.t, <a href="#fld-f06ya.b">b</a> : 'a Tensor.t, <a href="#fld-f06ya.beta">beta</a> : 'a, <a href="#fld-f06ya.c">c</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-nag_dgemm">nag_dgemm</a> : {<a href="#fld-nag_dgemm.transa">transA</a> : trans, <a href="#fld-nag_dgemm.transb">transB</a> : trans, <a href="#fld-nag_dgemm.alpha">alpha</a> : 'a, <a href="#fld-nag_dgemm.a">a</a> : 'a Tensor.t, <a href="#fld-nag_dgemm.b">b</a> : 'a Tensor.t, <a href="#fld-nag_dgemm.beta">beta</a> : 'a, <a href="#fld-nag_dgemm.c">c</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-f06yg">f06yg</a> : {<a href="#fld-f06yg.side">side</a> : side, <a href="#fld-f06yg.uplo">uplo</a> : uplo, <a href="#fld-f06yg.trans">trans</a> : trans, <a href="#fld-f06yg.diag">diag</a> : diag, <a href="#fld-f06yg.alpha">alpha</a> : 'a} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dtrsm">nag_dtrsm</a> : {<a href="#fld-nag_dtrsm.side">side</a> : side, <a href="#fld-nag_dtrsm.uplo">uplo</a> : uplo, <a href="#fld-nag_dtrsm.trans">trans</a> : trans, <a href="#fld-nag_dtrsm.diag">diag</a> : diag, <a href="#fld-nag_dtrsm.alpha">alpha</a> : 'a} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
end
</pre>

### <a name="type-trans"></a>`trans`

```sml
type trans = Blas.trans
```

Transpose selector ([`Blas.trans`](../../../tensor/sig/BLAS.md#type-trans)).

### <a name="type-uplo"></a>`uplo`

```sml
type uplo = Blas.uplo
```

Triangle selector ([`Blas.uplo`](../../../tensor/sig/BLAS.md#type-uplo)).

### <a name="type-side"></a>`side`

```sml
type side = Blas.side
```

Side selector ([`Blas.side`](../../../tensor/sig/BLAS.md#type-side)).

### <a name="type-diag"></a>`diag`

```sml
type diag = Blas.diag
```

Diagonal selector ([`Blas.diag`](../../../tensor/sig/BLAS.md#type-diag)).

### <a name="type-rotm_params"></a>`rotm_params`

```sml
type rotm_params = Blas.rotm_params
```

Modified Givens parameters ([`Blas.rotm_params`](../../../tensor/sig/BLAS.md#type-rotm_params)).

### <a name="type-banded"></a>`banded`

```sml
type 'a banded = 'a Blas.banded
```

General banded matrix ([`Blas.banded`](../../../tensor/sig/BLAS.md#type-banded)).

### <a name="type-sym_banded"></a>`sym_banded`

```sml
type 'a sym_banded = 'a Blas.sym_banded
```

Symmetric/Hermitian/triangular banded matrix ([`Blas.sym_banded`](../../../tensor/sig/BLAS.md#type-sym_banded)).

### <a name="type-packed"></a>`packed`

```sml
type 'a packed = 'a Blas.packed
```

Packed triangular/symmetric/Hermitian matrix ([`Blas.packed`](../../../tensor/sig/BLAS.md#type-packed)).

## BLAS Level 1 &amp; Givens

### <a name="val-f06ea"></a>`f06ea`

```sml
val f06ea : 'a Tensor.t * 'a Tensor.t -> 'a
```

`f06ea (x, y)` computes unconjugated inner product `sum x_i y_i`.

**Equivalents** NAG [`f06ea`](#val-f06ea) ([`nag_ddot`](#val-nag_ddot)); [`Blas.dot`](../../../tensor/sig/BLAS.md#val-dot).

### <a name="val-nag_ddot"></a>`nag_ddot`

```sml
val nag_ddot : 'a Tensor.t * 'a Tensor.t -> 'a
```

`nag_ddot (x, y)` computes unconjugated inner product ([`f06ea`](#val-f06ea)).

### <a name="val-f06ec"></a>`f06ec`

```sml
val f06ec : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t
```

`f06ec args` computes `alpha * x + y`.

**Equivalents** NAG [`f06ec`](#val-f06ec) ([`nag_daxpy`](#val-nag_daxpy)); [`Blas.axpy`](../../../tensor/sig/BLAS.md#val-axpy).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06ec.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06ec.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06ec.y"></a>`y` | `'a Tensor.t` |  |

### <a name="val-nag_daxpy"></a>`nag_daxpy`

```sml
val nag_daxpy : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t
```

`nag_daxpy args` computes `alpha * x + y` ([`f06ec`](#val-f06ec)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_daxpy.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_daxpy.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_daxpy.y"></a>`y` | `'a Tensor.t` |  |

### <a name="val-f06ed"></a>`f06ed`

```sml
val f06ed : 'a * 'a Tensor.t -> 'a Tensor.t
```

`f06ed (alpha, x)` scales vector `x` by `alpha`.

**Equivalents** NAG [`f06ed`](#val-f06ed) ([`nag_dscal`](#val-nag_dscal)); [`Blas.scal`](../../../tensor/sig/BLAS.md#val-scal).

### <a name="val-nag_dscal"></a>`nag_dscal`

```sml
val nag_dscal : 'a * 'a Tensor.t -> 'a Tensor.t
```

`nag_dscal (alpha, x)` scales vector `x` by `alpha` ([`f06ed`](#val-f06ed)).

### <a name="val-f06ej"></a>`f06ej`

```sml
val f06ej : 'a Tensor.t -> real
```

`f06ej x` computes Euclidean 2-norm `||x||_2`.

**Equivalents** NAG [`f06ej`](#val-f06ej) ([`nag_dnrm2`](#val-nag_dnrm2)); [`Blas.nrm2`](../../../tensor/sig/BLAS.md#val-nrm2).

### <a name="val-nag_dnrm2"></a>`nag_dnrm2`

```sml
val nag_dnrm2 : 'a Tensor.t -> real
```

`nag_dnrm2 x` computes Euclidean 2-norm ([`f06ej`](#val-f06ej)).

### <a name="val-f06ek"></a>`f06ek`

```sml
val f06ek : 'a Tensor.t -> real
```

`f06ek x` computes BLAS 1-norm `asum(x)`.

**Equivalents** NAG [`f06ek`](#val-f06ek) ([`nag_dasum`](#val-nag_dasum)); [`Blas.asum`](../../../tensor/sig/BLAS.md#val-asum).

### <a name="val-nag_dasum"></a>`nag_dasum`

```sml
val nag_dasum : 'a Tensor.t -> real
```

`nag_dasum x` computes BLAS 1-norm ([`f06ek`](#val-f06ek)).

### <a name="val-f06jl"></a>`f06jl`

```sml
val f06jl : 'a Tensor.t -> int
```

`f06jl x` returns 0-based index of maximum-magnitude element.

**Equivalents** NAG [`f06jl`](#val-f06jl) ([`nag_idamax`](#val-nag_idamax)); [`Blas.iamax`](../../../tensor/sig/BLAS.md#val-iamax).

### <a name="val-nag_idamax"></a>`nag_idamax`

```sml
val nag_idamax : 'a Tensor.t -> int
```

`nag_idamax x` returns 0-based index of maximum-magnitude element ([`f06jl`](#val-f06jl)).

### <a name="val-f06ba"></a>`f06ba`

```sml
val f06ba : real * real -> {c : real, s : real, r : real, z : real}
```

`f06ba (a, b)` constructs a Givens plane rotation.

**Equivalents** NAG [`f06ba`](#val-f06ba) ([`nag_drotg`](#val-nag_drotg)); [`Blas.rotg`](../../../tensor/sig/BLAS.md#val-rotg).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06ba.c"></a>`c` | `real` |  |
| <a name="fld-f06ba.s"></a>`s` | `real` |  |
| <a name="fld-f06ba.r"></a>`r` | `real` |  |
| <a name="fld-f06ba.z"></a>`z` | `real` |  |

### <a name="val-nag_drotg"></a>`nag_drotg`

```sml
val nag_drotg : real * real -> {c : real, s : real, r : real, z : real}
```

`nag_drotg (a, b)` constructs a Givens plane rotation ([`f06ba`](#val-f06ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_drotg.c"></a>`c` | `real` |  |
| <a name="fld-nag_drotg.s"></a>`s` | `real` |  |
| <a name="fld-nag_drotg.r"></a>`r` | `real` |  |
| <a name="fld-nag_drotg.z"></a>`z` | `real` |  |

### <a name="val-f06ep"></a>`f06ep`

```sml
val f06ep : {c : real, s : real, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64
```

`f06ep args` applies a Givens rotation to vectors `x` and `y`.

**Equivalents** NAG [`f06ep`](#val-f06ep) ([`nag_drot`](#val-nag_drot)); [`Blas.rot`](../../../tensor/sig/BLAS.md#val-rot).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06ep.c"></a>`c` | `real` |  |
| <a name="fld-f06ep.s"></a>`s` | `real` |  |
| <a name="fld-f06ep.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-f06ep.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-nag_drot"></a>`nag_drot`

```sml
val nag_drot : {c : real, s : real, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64
```

`nag_drot args` applies a Givens rotation ([`f06ep`](#val-f06ep)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_drot.c"></a>`c` | `real` |  |
| <a name="fld-nag_drot.s"></a>`s` | `real` |  |
| <a name="fld-nag_drot.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_drot.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-f06bc"></a>`f06bc`

```sml
val f06bc : {d1 : real, d2 : real, x1 : real, y1 : real} -> {d1 : real, d2 : real, x1 : real, params : rotm_params}
```

`f06bc args` constructs a Gentleman modified Givens rotation.

**Equivalents** NAG [`f06bc`](#val-f06bc) ([`nag_drotmg`](#val-nag_drotmg)); [`Blas.rotmg`](../../../tensor/sig/BLAS.md#val-rotmg).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06bc.d1"></a>`d1` | `real` |  |
| <a name="fld-f06bc.d2"></a>`d2` | `real` |  |
| <a name="fld-f06bc.x1"></a>`x1` | `real` |  |
| <a name="fld-f06bc.y1"></a>`y1` | `real` |  |

### <a name="val-nag_drotmg"></a>`nag_drotmg`

```sml
val nag_drotmg : {d1 : real, d2 : real, x1 : real, y1 : real} -> {d1 : real, d2 : real, x1 : real, params : rotm_params}
```

`nag_drotmg args` constructs a modified Givens rotation ([`f06bc`](#val-f06bc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_drotmg.d1"></a>`d1` | `real` |  |
| <a name="fld-nag_drotmg.d2"></a>`d2` | `real` |  |
| <a name="fld-nag_drotmg.x1"></a>`x1` | `real` |  |
| <a name="fld-nag_drotmg.y1"></a>`y1` | `real` |  |

### <a name="val-f06eq"></a>`f06eq`

```sml
val f06eq : {params : rotm_params, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64
```

`f06eq args` applies a modified Givens rotation to `x` and `y`.

**Equivalents** NAG [`f06eq`](#val-f06eq) ([`nag_drotm`](#val-nag_drotm)); [`Blas.rotm`](../../../tensor/sig/BLAS.md#val-rotm).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06eq.params"></a>`params` | `rotm_params` |  |
| <a name="fld-f06eq.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-f06eq.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-nag_drotm"></a>`nag_drotm`

```sml
val nag_drotm : {params : rotm_params, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64
```

`nag_drotm args` applies a modified Givens rotation ([`f06eq`](#val-f06eq)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_drotm.params"></a>`params` | `rotm_params` |  |
| <a name="fld-nag_drotm.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_drotm.y"></a>`y` | `Tensor.f64` |  |

## BLAS Level 2 (Dense, Banded &amp; Packed)

### <a name="val-f06pa"></a>`f06pa`

```sml
val f06pa : {trans : trans, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`f06pa args` computes dense general matrix-vector product `alpha op(A) x + beta y`.

**Equivalents** NAG [`f06pa`](#val-f06pa) ([`nag_dgemv`](#val-nag_dgemv)); [`Blas.gemv`](../../../tensor/sig/BLAS.md#val-gemv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06pa.trans"></a>`trans` | `trans` |  |
| <a name="fld-f06pa.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06pa.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-f06pa.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06pa.beta"></a>`beta` | `'a` |  |
| <a name="fld-f06pa.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-nag_dgemv"></a>`nag_dgemv`

```sml
val nag_dgemv : {trans : trans, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`nag_dgemv args` computes dense `gemv` ([`f06pa`](#val-f06pa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgemv.trans"></a>`trans` | `trans` |  |
| <a name="fld-nag_dgemv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_dgemv.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-nag_dgemv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_dgemv.beta"></a>`beta` | `'a` |  |
| <a name="fld-nag_dgemv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-f06pb"></a>`f06pb`

```sml
val f06pb : {trans : trans, alpha : 'a, a : 'a banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`f06pb args` computes banded matrix-vector product `alpha op(A) x + beta y`.

**Equivalents** NAG [`f06pb`](#val-f06pb) ([`nag_dgbmv`](#val-nag_dgbmv)); [`Blas.gbmv`](../../../tensor/sig/BLAS.md#val-gbmv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06pb.trans"></a>`trans` | `trans` |  |
| <a name="fld-f06pb.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06pb.a"></a>`a` | `'a banded` |  |
| <a name="fld-f06pb.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06pb.beta"></a>`beta` | `'a` |  |
| <a name="fld-f06pb.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-nag_dgbmv"></a>`nag_dgbmv`

```sml
val nag_dgbmv : {trans : trans, alpha : 'a, a : 'a banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`nag_dgbmv args` computes banded `gbmv` ([`f06pb`](#val-f06pb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgbmv.trans"></a>`trans` | `trans` |  |
| <a name="fld-nag_dgbmv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_dgbmv.a"></a>`a` | `'a banded` |  |
| <a name="fld-nag_dgbmv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_dgbmv.beta"></a>`beta` | `'a` |  |
| <a name="fld-nag_dgbmv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-f06pd"></a>`f06pd`

```sml
val f06pd : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`f06pd args` computes symmetric banded matrix-vector product.

**Equivalents** NAG [`f06pd`](#val-f06pd) ([`nag_dsbmv`](#val-nag_dsbmv)); [`Blas.sbmv`](../../../tensor/sig/BLAS.md#val-sbmv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06pd.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06pd.a"></a>`a` | `'a sym_banded` |  |
| <a name="fld-f06pd.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06pd.beta"></a>`beta` | `'a` |  |
| <a name="fld-f06pd.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-nag_dsbmv"></a>`nag_dsbmv`

```sml
val nag_dsbmv : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`nag_dsbmv args` computes symmetric banded `sbmv` ([`f06pd`](#val-f06pd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dsbmv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_dsbmv.a"></a>`a` | `'a sym_banded` |  |
| <a name="fld-nag_dsbmv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_dsbmv.beta"></a>`beta` | `'a` |  |
| <a name="fld-nag_dsbmv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-f06sd"></a>`f06sd`

```sml
val f06sd : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`f06sd args` computes Hermitian banded matrix-vector product.

**Equivalents** NAG [`f06sd`](#val-f06sd) ([`nag_zhbmv`](#val-nag_zhbmv)); [`Blas.hbmv`](../../../tensor/sig/BLAS.md#val-hbmv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06sd.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06sd.a"></a>`a` | `'a sym_banded` |  |
| <a name="fld-f06sd.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06sd.beta"></a>`beta` | `'a` |  |
| <a name="fld-f06sd.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-nag_zhbmv"></a>`nag_zhbmv`

```sml
val nag_zhbmv : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`nag_zhbmv args` computes Hermitian banded `hbmv` ([`f06sd`](#val-f06sd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zhbmv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_zhbmv.a"></a>`a` | `'a sym_banded` |  |
| <a name="fld-nag_zhbmv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_zhbmv.beta"></a>`beta` | `'a` |  |
| <a name="fld-nag_zhbmv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-f06pg"></a>`f06pg`

```sml
val f06pg : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t
```

`f06pg opts (a, x)` computes triangular banded matrix-vector product.

**Equivalents** NAG [`f06pg`](#val-f06pg) ([`nag_dtbmv`](#val-nag_dtbmv)); [`Blas.tbmv`](../../../tensor/sig/BLAS.md#val-tbmv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06pg.trans"></a>`trans` | `trans` |  |
| <a name="fld-f06pg.diag"></a>`diag` | `diag` |  |

### <a name="val-nag_dtbmv"></a>`nag_dtbmv`

```sml
val nag_dtbmv : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t
```

`nag_dtbmv opts (a, x)` computes triangular banded `tbmv` ([`f06pg`](#val-f06pg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dtbmv.trans"></a>`trans` | `trans` |  |
| <a name="fld-nag_dtbmv.diag"></a>`diag` | `diag` |  |

### <a name="val-f06pk"></a>`f06pk`

```sml
val f06pk : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t
```

`f06pk opts (a, x)` solves triangular banded system `op(A) y = x`.

**Equivalents** NAG [`f06pk`](#val-f06pk) ([`nag_dtbsv`](#val-nag_dtbsv)); [`Blas.tbsv`](../../../tensor/sig/BLAS.md#val-tbsv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06pk.trans"></a>`trans` | `trans` |  |
| <a name="fld-f06pk.diag"></a>`diag` | `diag` |  |

### <a name="val-nag_dtbsv"></a>`nag_dtbsv`

```sml
val nag_dtbsv : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t
```

`nag_dtbsv opts (a, x)` solves triangular banded `tbsv` ([`f06pk`](#val-f06pk)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dtbsv.trans"></a>`trans` | `trans` |  |
| <a name="fld-nag_dtbsv.diag"></a>`diag` | `diag` |  |

### <a name="val-f06pe"></a>`f06pe`

```sml
val f06pe : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`f06pe args` computes packed symmetric matrix-vector product.

**Equivalents** NAG [`f06pe`](#val-f06pe) ([`nag_dspmv`](#val-nag_dspmv)); [`Blas.spmv`](../../../tensor/sig/BLAS.md#val-spmv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06pe.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06pe.ap"></a>`ap` | `'a packed` |  |
| <a name="fld-f06pe.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06pe.beta"></a>`beta` | `'a` |  |
| <a name="fld-f06pe.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-nag_dspmv"></a>`nag_dspmv`

```sml
val nag_dspmv : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`nag_dspmv args` computes packed symmetric `spmv` ([`f06pe`](#val-f06pe)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dspmv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_dspmv.ap"></a>`ap` | `'a packed` |  |
| <a name="fld-nag_dspmv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_dspmv.beta"></a>`beta` | `'a` |  |
| <a name="fld-nag_dspmv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-f06se"></a>`f06se`

```sml
val f06se : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`f06se args` computes packed Hermitian matrix-vector product.

**Equivalents** NAG [`f06se`](#val-f06se) ([`nag_zhpmv`](#val-nag_zhpmv)); [`Blas.hpmv`](../../../tensor/sig/BLAS.md#val-hpmv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06se.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06se.ap"></a>`ap` | `'a packed` |  |
| <a name="fld-f06se.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06se.beta"></a>`beta` | `'a` |  |
| <a name="fld-f06se.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-nag_zhpmv"></a>`nag_zhpmv`

```sml
val nag_zhpmv : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t
```

`nag_zhpmv args` computes packed Hermitian `hpmv` ([`f06se`](#val-f06se)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zhpmv.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_zhpmv.ap"></a>`ap` | `'a packed` |  |
| <a name="fld-nag_zhpmv.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_zhpmv.beta"></a>`beta` | `'a` |  |
| <a name="fld-nag_zhpmv.y"></a>`y` | `'a Tensor.t option` |  |

### <a name="val-f06ph"></a>`f06ph`

```sml
val f06ph : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t
```

`f06ph opts (ap, x)` computes packed triangular matrix-vector product.

**Equivalents** NAG [`f06ph`](#val-f06ph) ([`nag_dtpmv`](#val-nag_dtpmv)); [`Blas.tpmv`](../../../tensor/sig/BLAS.md#val-tpmv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06ph.trans"></a>`trans` | `trans` |  |
| <a name="fld-f06ph.diag"></a>`diag` | `diag` |  |

### <a name="val-nag_dtpmv"></a>`nag_dtpmv`

```sml
val nag_dtpmv : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t
```

`nag_dtpmv opts (ap, x)` computes packed triangular `tpmv` ([`f06ph`](#val-f06ph)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dtpmv.trans"></a>`trans` | `trans` |  |
| <a name="fld-nag_dtpmv.diag"></a>`diag` | `diag` |  |

### <a name="val-f06pl"></a>`f06pl`

```sml
val f06pl : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t
```

`f06pl opts (ap, x)` solves packed triangular system `op(A) y = x`.

**Equivalents** NAG [`f06pl`](#val-f06pl) ([`nag_dtpsv`](#val-nag_dtpsv)); [`Blas.tpsv`](../../../tensor/sig/BLAS.md#val-tpsv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06pl.trans"></a>`trans` | `trans` |  |
| <a name="fld-f06pl.diag"></a>`diag` | `diag` |  |

### <a name="val-nag_dtpsv"></a>`nag_dtpsv`

```sml
val nag_dtpsv : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t
```

`nag_dtpsv opts (ap, x)` solves packed triangular `tpsv` ([`f06pl`](#val-f06pl)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dtpsv.trans"></a>`trans` | `trans` |  |
| <a name="fld-nag_dtpsv.diag"></a>`diag` | `diag` |  |

### <a name="val-f06pq"></a>`f06pq`

```sml
val f06pq : {alpha : 'a, x : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`f06pq args` computes packed symmetric rank-1 update `spr`.

**Equivalents** NAG [`f06pq`](#val-f06pq) ([`nag_dspr`](#val-nag_dspr)); [`Blas.spr`](../../../tensor/sig/BLAS.md#val-spr).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06pq.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06pq.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06pq.ap"></a>`ap` | `'a packed` |  |

### <a name="val-nag_dspr"></a>`nag_dspr`

```sml
val nag_dspr : {alpha : 'a, x : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`nag_dspr args` computes packed symmetric rank-1 update ([`f06pq`](#val-f06pq)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dspr.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_dspr.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_dspr.ap"></a>`ap` | `'a packed` |  |

### <a name="val-f06sq"></a>`f06sq`

```sml
val f06sq : {alpha : real, x : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`f06sq args` computes packed Hermitian rank-1 update `hpr`.

**Equivalents** NAG [`f06sq`](#val-f06sq) ([`nag_zhpr`](#val-nag_zhpr)); [`Blas.hpr`](../../../tensor/sig/BLAS.md#val-hpr).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06sq.alpha"></a>`alpha` | `real` |  |
| <a name="fld-f06sq.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06sq.ap"></a>`ap` | `'a packed` |  |

### <a name="val-nag_zhpr"></a>`nag_zhpr`

```sml
val nag_zhpr : {alpha : real, x : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`nag_zhpr args` computes packed Hermitian rank-1 update ([`f06sq`](#val-f06sq)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zhpr.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_zhpr.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_zhpr.ap"></a>`ap` | `'a packed` |  |

### <a name="val-f06ps"></a>`f06ps`

```sml
val f06ps : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`f06ps args` computes packed symmetric rank-2 update `spr2`.

**Equivalents** NAG [`f06ps`](#val-f06ps) ([`nag_dspr2`](#val-nag_dspr2)); [`Blas.spr2`](../../../tensor/sig/BLAS.md#val-spr2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06ps.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06ps.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06ps.y"></a>`y` | `'a Tensor.t` |  |
| <a name="fld-f06ps.ap"></a>`ap` | `'a packed` |  |

### <a name="val-nag_dspr2"></a>`nag_dspr2`

```sml
val nag_dspr2 : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`nag_dspr2 args` computes packed symmetric rank-2 update ([`f06ps`](#val-f06ps)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dspr2.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_dspr2.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_dspr2.y"></a>`y` | `'a Tensor.t` |  |
| <a name="fld-nag_dspr2.ap"></a>`ap` | `'a packed` |  |

### <a name="val-f06ss"></a>`f06ss`

```sml
val f06ss : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`f06ss args` computes packed Hermitian rank-2 update `hpr2`.

**Equivalents** NAG [`f06ss`](#val-f06ss) ([`nag_zhpr2`](#val-nag_zhpr2)); [`Blas.hpr2`](../../../tensor/sig/BLAS.md#val-hpr2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06ss.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06ss.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-f06ss.y"></a>`y` | `'a Tensor.t` |  |
| <a name="fld-f06ss.ap"></a>`ap` | `'a packed` |  |

### <a name="val-nag_zhpr2"></a>`nag_zhpr2`

```sml
val nag_zhpr2 : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed
```

`nag_zhpr2 args` computes packed Hermitian rank-2 update ([`f06ss`](#val-f06ss)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zhpr2.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_zhpr2.x"></a>`x` | `'a Tensor.t` |  |
| <a name="fld-nag_zhpr2.y"></a>`y` | `'a Tensor.t` |  |
| <a name="fld-nag_zhpr2.ap"></a>`ap` | `'a packed` |  |

## BLAS Level 3

### <a name="val-f06ya"></a>`f06ya`

```sml
val f06ya : {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
```

`f06ya args` computes general matrix-matrix product `alpha op(A) op(B) + beta C`.

**Equivalents** NAG [`f06ya`](#val-f06ya) ([`nag_dgemm`](#val-nag_dgemm)); [`Blas.gemm`](../../../tensor/sig/BLAS.md#val-gemm).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06ya.transa"></a>`transA` | `trans` |  |
| <a name="fld-f06ya.transb"></a>`transB` | `trans` |  |
| <a name="fld-f06ya.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f06ya.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-f06ya.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-f06ya.beta"></a>`beta` | `'a` |  |
| <a name="fld-f06ya.c"></a>`c` | `'a Tensor.t option` |  |

### <a name="val-nag_dgemm"></a>`nag_dgemm`

```sml
val nag_dgemm : {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t
```

`nag_dgemm args` computes `gemm` ([`f06ya`](#val-f06ya)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgemm.transa"></a>`transA` | `trans` |  |
| <a name="fld-nag_dgemm.transb"></a>`transB` | `trans` |  |
| <a name="fld-nag_dgemm.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_dgemm.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-nag_dgemm.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-nag_dgemm.beta"></a>`beta` | `'a` |  |
| <a name="fld-nag_dgemm.c"></a>`c` | `'a Tensor.t option` |  |

### <a name="val-f06yg"></a>`f06yg`

```sml
val f06yg : {side : side, uplo : uplo, trans : trans, diag : diag, alpha : 'a} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`f06yg opts (a, b)` solves triangular matrix system `op(A) X = alpha B` or `X op(A) = alpha B`.

**Equivalents** NAG [`f06yg`](#val-f06yg) ([`nag_dtrsm`](#val-nag_dtrsm)); [`Blas.trsm`](../../../tensor/sig/BLAS.md#val-trsm).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f06yg.side"></a>`side` | `side` |  |
| <a name="fld-f06yg.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-f06yg.trans"></a>`trans` | `trans` |  |
| <a name="fld-f06yg.diag"></a>`diag` | `diag` |  |
| <a name="fld-f06yg.alpha"></a>`alpha` | `'a` |  |

### <a name="val-nag_dtrsm"></a>`nag_dtrsm`

```sml
val nag_dtrsm : {side : side, uplo : uplo, trans : trans, diag : diag, alpha : 'a} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_dtrsm opts (a, b)` solves triangular matrix system ([`f06yg`](#val-f06yg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dtrsm.side"></a>`side` | `side` |  |
| <a name="fld-nag_dtrsm.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-nag_dtrsm.trans"></a>`trans` | `trans` |  |
| <a name="fld-nag_dtrsm.diag"></a>`diag` | `diag` |  |
| <a name="fld-nag_dtrsm.alpha"></a>`alpha` | `'a` |  |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f06\_sig.sml; do not edit.</sub>
