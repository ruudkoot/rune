# signature NAG_F16

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F16**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f16\_sig.sml](../../../../../lib/compat/nag/linalg/nag_f16_sig.sml) |

## Synopsis

```sml
signature NAG_F16
structure NagF16 :> NAG_F16
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF16`](../str/NagF16.md) | NAG Mark 31.1 Chapter F16 compatibility facade. | [lib/compat/nag/linalg/nag\_f16.sml](../../../../../lib/compat/nag/linalg/nag_f16.sml) |

NAG Mark 31.1 Chapter `F16` Further Linear Algebra Support (BLAS Technical
Forum extensions: extended-precision [`DotAcc`](../../../math/float/str/DotAcc.md) inner products &amp; GEMV, matrix
norms/scaling, and integer vector operations) compatibility facade.

**Equivalents** NAG Mark 31.1 `F16` ([`f16ea`](#val-f16ea), [`f16ga`](#val-f16ga), [`f16pa`](#val-f16pa), [`f16sa`](#val-f16sa),
[`f16ra`](#val-f16ra), [`f16qa`](#val-f16qa), [`f16da`](#val-f16da)\-[`f16dt`](#val-f16dt)); [`Blas`](../../../tensor/str/Blas.md).

## Interface

<pre>
signature NAG_F16 =
sig
  type <a href="#type-trans">trans</a> = Blas.trans
  type <a href="#type-side">side</a> = Blas.side
  type <a href="#type-acc_prec">acc_prec</a> = Blas.acc_prec
  type <a href="#type-mat_norm_kind">mat_norm_kind</a> = Blas.mat_norm_kind
  val <a href="#val-f16ea">f16ea</a> : {<a href="#fld-f16ea.prec">prec</a> : acc_prec} -&gt; Tensor.f64 * Tensor.f64 -&gt; real
  val <a href="#val-nag_ddot_ex">nag_ddot_ex</a> : {<a href="#fld-nag_ddot_ex.prec">prec</a> : acc_prec} -&gt; Tensor.f64 * Tensor.f64 -&gt; real
  val <a href="#val-f16ga">f16ga</a> : {<a href="#fld-f16ga.conj">conj</a> : bool, <a href="#fld-f16ga.prec">prec</a> : acc_prec} -&gt; Tensor.c128 * Tensor.c128 -&gt; TensorDtype.complex128
  val <a href="#val-nag_zdot_ex">nag_zdot_ex</a> : {<a href="#fld-nag_zdot_ex.conj">conj</a> : bool, <a href="#fld-nag_zdot_ex.prec">prec</a> : acc_prec} -&gt; Tensor.c128 * Tensor.c128 -&gt; TensorDtype.complex128
  val <a href="#val-f16pa">f16pa</a> : {<a href="#fld-f16pa.trans">trans</a> : trans, <a href="#fld-f16pa.alpha">alpha</a> : real, <a href="#fld-f16pa.a">a</a> : Tensor.f64, <a href="#fld-f16pa.x">x</a> : Tensor.f64, <a href="#fld-f16pa.beta">beta</a> : real, <a href="#fld-f16pa.y">y</a> : Tensor.f64 option, <a href="#fld-f16pa.prec">prec</a> : acc_prec} -&gt; Tensor.f64
  val <a href="#val-nag_dgemv_ex">nag_dgemv_ex</a> : {<a href="#fld-nag_dgemv_ex.trans">trans</a> : trans, <a href="#fld-nag_dgemv_ex.alpha">alpha</a> : real, <a href="#fld-nag_dgemv_ex.a">a</a> : Tensor.f64, <a href="#fld-nag_dgemv_ex.x">x</a> : Tensor.f64, <a href="#fld-nag_dgemv_ex.beta">beta</a> : real, <a href="#fld-nag_dgemv_ex.y">y</a> : Tensor.f64 option, <a href="#fld-nag_dgemv_ex.prec">prec</a> : acc_prec} -&gt; Tensor.f64
  val <a href="#val-f16sa">f16sa</a> : {<a href="#fld-f16sa.trans">trans</a> : trans, <a href="#fld-f16sa.alpha">alpha</a> : TensorDtype.complex128, <a href="#fld-f16sa.a">a</a> : Tensor.c128, <a href="#fld-f16sa.x">x</a> : Tensor.c128, <a href="#fld-f16sa.beta">beta</a> : TensorDtype.complex128, <a href="#fld-f16sa.y">y</a> : Tensor.c128 option, <a href="#fld-f16sa.prec">prec</a> : acc_prec} -&gt; Tensor.c128
  val <a href="#val-nag_zgemv_ex">nag_zgemv_ex</a> : {<a href="#fld-nag_zgemv_ex.trans">trans</a> : trans, <a href="#fld-nag_zgemv_ex.alpha">alpha</a> : TensorDtype.complex128, <a href="#fld-nag_zgemv_ex.a">a</a> : Tensor.c128, <a href="#fld-nag_zgemv_ex.x">x</a> : Tensor.c128, <a href="#fld-nag_zgemv_ex.beta">beta</a> : TensorDtype.complex128, <a href="#fld-nag_zgemv_ex.y">y</a> : Tensor.c128 option, <a href="#fld-nag_zgemv_ex.prec">prec</a> : acc_prec} -&gt; Tensor.c128
  val <a href="#val-f16ra">f16ra</a> : mat_norm_kind -&gt; 'a Tensor.t -&gt; real
  val <a href="#val-nag_ge_norm">nag_ge_norm</a> : mat_norm_kind -&gt; 'a Tensor.t -&gt; real
  val <a href="#val-f16qa">f16qa</a> : {<a href="#fld-f16qa.alpha">alpha</a> : 'a, <a href="#fld-f16qa.beta">beta</a> : 'a, <a href="#fld-f16qa.a">a</a> : 'a Tensor.t, <a href="#fld-f16qa.b">b</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-nag_ge_scale">nag_ge_scale</a> : {<a href="#fld-nag_ge_scale.alpha">alpha</a> : 'a, <a href="#fld-nag_ge_scale.beta">beta</a> : 'a, <a href="#fld-nag_ge_scale.a">a</a> : 'a Tensor.t, <a href="#fld-nag_ge_scale.b">b</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-f16da">f16da</a> : {<a href="#fld-f16da.side">side</a> : side, <a href="#fld-f16da.d">d</a> : 'a Tensor.t, <a href="#fld-f16da.a">a</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-nag_ge_scale_diag">nag_ge_scale_diag</a> : {<a href="#fld-nag_ge_scale_diag.side">side</a> : side, <a href="#fld-nag_ge_scale_diag.d">d</a> : 'a Tensor.t, <a href="#fld-nag_ge_scale_diag.a">a</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-f16db">f16db</a> : Tensor.i64 -&gt; Int64.int
  val <a href="#val-nag_int_sum">nag_int_sum</a> : Tensor.i64 -&gt; Int64.int
  val <a href="#val-f16dc">f16dc</a> : Tensor.i64 -&gt; Int64.int
  val <a href="#val-nag_int_asum">nag_int_asum</a> : Tensor.i64 -&gt; Int64.int
  val <a href="#val-f16dn">f16dn</a> : Tensor.i64 -&gt; {<a href="#fld-f16dn.index">index</a> : int, <a href="#fld-f16dn.value">value</a> : Int64.int}
  val <a href="#val-nag_int_max_val">nag_int_max_val</a> : Tensor.i64 -&gt; {<a href="#fld-nag_int_max_val.index">index</a> : int, <a href="#fld-nag_int_max_val.value">value</a> : Int64.int}
  val <a href="#val-f16dp">f16dp</a> : Tensor.i64 -&gt; {<a href="#fld-f16dp.index">index</a> : int, <a href="#fld-f16dp.value">value</a> : Int64.int}
  val <a href="#val-nag_int_min_val">nag_int_min_val</a> : Tensor.i64 -&gt; {<a href="#fld-nag_int_min_val.index">index</a> : int, <a href="#fld-nag_int_min_val.value">value</a> : Int64.int}
  val <a href="#val-f16dq">f16dq</a> : Tensor.i64 -&gt; int
  val <a href="#val-nag_int_iamax">nag_int_iamax</a> : Tensor.i64 -&gt; int
  val <a href="#val-f16dr">f16dr</a> : Tensor.i64 * Tensor.i64 -&gt; Int64.int
  val <a href="#val-nag_int_dot">nag_int_dot</a> : Tensor.i64 * Tensor.i64 -&gt; Int64.int
  val <a href="#val-f16ds">f16ds</a> : {<a href="#fld-f16ds.alpha">alpha</a> : Int64.int, <a href="#fld-f16ds.x">x</a> : Tensor.i64, <a href="#fld-f16ds.y">y</a> : Tensor.i64} -&gt; Tensor.i64
  val <a href="#val-nag_int_axpy">nag_int_axpy</a> : {<a href="#fld-nag_int_axpy.alpha">alpha</a> : Int64.int, <a href="#fld-nag_int_axpy.x">x</a> : Tensor.i64, <a href="#fld-nag_int_axpy.y">y</a> : Tensor.i64} -&gt; Tensor.i64
  val <a href="#val-f16dt">f16dt</a> : Int64.int * Tensor.i64 -&gt; Tensor.i64
  val <a href="#val-nag_int_scal">nag_int_scal</a> : Int64.int * Tensor.i64 -&gt; Tensor.i64
end
</pre>

### <a name="type-trans"></a>`trans`

```sml
type trans = Blas.trans
```

Matrix transpose selector ([`Blas.trans`](../../../tensor/sig/BLAS.md#type-trans)).

### <a name="type-side"></a>`side`

```sml
type side = Blas.side
```

Side selector ([`Blas.side`](../../../tensor/sig/BLAS.md#type-side)).

### <a name="type-acc_prec"></a>`acc_prec`

```sml
type acc_prec = Blas.acc_prec
```

Extended accumulation precision mode ([`Blas.acc_prec`](../../../tensor/sig/BLAS.md#type-acc_prec)).

### <a name="type-mat_norm_kind"></a>`mat_norm_kind`

```sml
type mat_norm_kind = Blas.mat_norm_kind
```

Matrix norm kind ([`Blas.mat_norm_kind`](../../../tensor/sig/BLAS.md#type-mat_norm_kind)).

### <a name="val-f16ea"></a>`f16ea`

```sml
val f16ea : {prec : acc_prec} -> Tensor.f64 * Tensor.f64 -> real
```

`f16ea {prec} (x, y)` computes extended-precision real inner product via [`DotAcc`](../../../math/float/str/DotAcc.md).

**Equivalents** NAG [`f16ea`](#val-f16ea) ([`nag_ddot_ex`](#val-nag_ddot_ex)); [`Blas.dotEx`](../../../tensor/sig/BLAS.md#val-dotex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f16ea.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-nag_ddot_ex"></a>`nag_ddot_ex`

```sml
val nag_ddot_ex : {prec : acc_prec} -> Tensor.f64 * Tensor.f64 -> real
```

`nag_ddot_ex {prec} (x, y)` computes extended-precision real dot ([`f16ea`](#val-f16ea)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ddot_ex.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-f16ga"></a>`f16ga`

```sml
val f16ga : {conj : bool, prec : acc_prec} -> Tensor.c128 * Tensor.c128 -> TensorDtype.complex128
```

`f16ga {conj, prec} (x, y)` computes extended-precision complex inner product via [`DotAcc`](../../../math/float/str/DotAcc.md).

**Equivalents** NAG [`f16ga`](#val-f16ga) ([`nag_zdot_ex`](#val-nag_zdot_ex)); [`Blas.dotComplexEx`](../../../tensor/sig/BLAS.md#val-dotcomplexex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f16ga.conj"></a>`conj` | `bool` |  |
| <a name="fld-f16ga.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-nag_zdot_ex"></a>`nag_zdot_ex`

```sml
val nag_zdot_ex : {conj : bool, prec : acc_prec} -> Tensor.c128 * Tensor.c128 -> TensorDtype.complex128
```

`nag_zdot_ex {conj, prec} (x, y)` computes extended-precision complex dot ([`f16ga`](#val-f16ga)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zdot_ex.conj"></a>`conj` | `bool` |  |
| <a name="fld-nag_zdot_ex.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-f16pa"></a>`f16pa`

```sml
val f16pa : {trans : trans, alpha : real, a : Tensor.f64, x : Tensor.f64, beta : real, y : Tensor.f64 option, prec : acc_prec} -> Tensor.f64
```

`f16pa args` computes extended-precision real `alpha op(A) x + beta y` via [`DotAcc`](../../../math/float/str/DotAcc.md).

**Equivalents** NAG [`f16pa`](#val-f16pa) ([`nag_dgemv_ex`](#val-nag_dgemv_ex)); [`Blas.gemvEx`](../../../tensor/sig/BLAS.md#val-gemvex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f16pa.trans"></a>`trans` | `trans` |  |
| <a name="fld-f16pa.alpha"></a>`alpha` | `real` |  |
| <a name="fld-f16pa.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-f16pa.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-f16pa.beta"></a>`beta` | `real` |  |
| <a name="fld-f16pa.y"></a>`y` | `Tensor.f64 option` |  |
| <a name="fld-f16pa.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-nag_dgemv_ex"></a>`nag_dgemv_ex`

```sml
val nag_dgemv_ex : {trans : trans, alpha : real, a : Tensor.f64, x : Tensor.f64, beta : real, y : Tensor.f64 option, prec : acc_prec} -> Tensor.f64
```

`nag_dgemv_ex args` computes extended-precision real `gemv` ([`f16pa`](#val-f16pa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgemv_ex.trans"></a>`trans` | `trans` |  |
| <a name="fld-nag_dgemv_ex.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_dgemv_ex.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-nag_dgemv_ex.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_dgemv_ex.beta"></a>`beta` | `real` |  |
| <a name="fld-nag_dgemv_ex.y"></a>`y` | `Tensor.f64 option` |  |
| <a name="fld-nag_dgemv_ex.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-f16sa"></a>`f16sa`

```sml
val f16sa : {trans : trans, alpha : TensorDtype.complex128, a : Tensor.c128, x : Tensor.c128, beta : TensorDtype.complex128, y : Tensor.c128 option, prec : acc_prec} -> Tensor.c128
```

`f16sa args` computes extended-precision complex `alpha op(A) x + beta y` via [`DotAcc`](../../../math/float/str/DotAcc.md).

**Equivalents** NAG [`f16sa`](#val-f16sa) ([`nag_zgemv_ex`](#val-nag_zgemv_ex)); [`Blas.gemvComplexEx`](../../../tensor/sig/BLAS.md#val-gemvcomplexex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f16sa.trans"></a>`trans` | `trans` |  |
| <a name="fld-f16sa.alpha"></a>`alpha` | `TensorDtype.complex128` |  |
| <a name="fld-f16sa.a"></a>`a` | `Tensor.c128` |  |
| <a name="fld-f16sa.x"></a>`x` | `Tensor.c128` |  |
| <a name="fld-f16sa.beta"></a>`beta` | `TensorDtype.complex128` |  |
| <a name="fld-f16sa.y"></a>`y` | `Tensor.c128 option` |  |
| <a name="fld-f16sa.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-nag_zgemv_ex"></a>`nag_zgemv_ex`

```sml
val nag_zgemv_ex : {trans : trans, alpha : TensorDtype.complex128, a : Tensor.c128, x : Tensor.c128, beta : TensorDtype.complex128, y : Tensor.c128 option, prec : acc_prec} -> Tensor.c128
```

`nag_zgemv_ex args` computes extended-precision complex `gemv` ([`f16sa`](#val-f16sa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zgemv_ex.trans"></a>`trans` | `trans` |  |
| <a name="fld-nag_zgemv_ex.alpha"></a>`alpha` | `TensorDtype.complex128` |  |
| <a name="fld-nag_zgemv_ex.a"></a>`a` | `Tensor.c128` |  |
| <a name="fld-nag_zgemv_ex.x"></a>`x` | `Tensor.c128` |  |
| <a name="fld-nag_zgemv_ex.beta"></a>`beta` | `TensorDtype.complex128` |  |
| <a name="fld-nag_zgemv_ex.y"></a>`y` | `Tensor.c128 option` |  |
| <a name="fld-nag_zgemv_ex.prec"></a>`prec` | `acc_prec` |  |

### <a name="val-f16ra"></a>`f16ra`

```sml
val f16ra : mat_norm_kind -> 'a Tensor.t -> real
```

`f16ra kind a` computes matrix norm `kind` (`Fro`/`One`/`Inf`/`Max`).

**Equivalents** NAG [`f16ra`](#val-f16ra) ([`nag_ge_norm`](#val-nag_ge_norm)); [`Blas.geNorm`](../../../tensor/sig/BLAS.md#val-genorm).

### <a name="val-nag_ge_norm"></a>`nag_ge_norm`

```sml
val nag_ge_norm : mat_norm_kind -> 'a Tensor.t -> real
```

`nag_ge_norm kind a` computes matrix norm `kind` ([`f16ra`](#val-f16ra)).

### <a name="val-f16qa"></a>`f16qa`

```sml
val f16qa : {alpha : 'a, beta : 'a, a : 'a Tensor.t, b : 'a Tensor.t option} -> 'a Tensor.t
```

`f16qa args` computes scaled matrix linear combination `alpha A + beta B`.

**Equivalents** NAG [`f16qa`](#val-f16qa) ([`nag_ge_scale`](#val-nag_ge_scale)); [`Blas.geScale`](../../../tensor/sig/BLAS.md#val-gescale).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f16qa.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-f16qa.beta"></a>`beta` | `'a` |  |
| <a name="fld-f16qa.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-f16qa.b"></a>`b` | `'a Tensor.t option` |  |

### <a name="val-nag_ge_scale"></a>`nag_ge_scale`

```sml
val nag_ge_scale : {alpha : 'a, beta : 'a, a : 'a Tensor.t, b : 'a Tensor.t option} -> 'a Tensor.t
```

`nag_ge_scale args` computes scaled matrix combination ([`f16qa`](#val-f16qa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ge_scale.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-nag_ge_scale.beta"></a>`beta` | `'a` |  |
| <a name="fld-nag_ge_scale.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-nag_ge_scale.b"></a>`b` | `'a Tensor.t option` |  |

### <a name="val-f16da"></a>`f16da`

```sml
val f16da : {side : side, d : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t
```

`f16da args` scales rows (`Left`) or columns (`Right`) of `a` by vector `d`.

**Equivalents** NAG [`f16da`](#val-f16da) ([`nag_ge_scale_diag`](#val-nag_ge_scale_diag)); [`Blas.geScaleDiag`](../../../tensor/sig/BLAS.md#val-gescalediag).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f16da.side"></a>`side` | `side` |  |
| <a name="fld-f16da.d"></a>`d` | `'a Tensor.t` |  |
| <a name="fld-f16da.a"></a>`a` | `'a Tensor.t` |  |

### <a name="val-nag_ge_scale_diag"></a>`nag_ge_scale_diag`

```sml
val nag_ge_scale_diag : {side : side, d : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t
```

`nag_ge_scale_diag args` applies diagonal row/column scaling ([`f16da`](#val-f16da)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ge_scale_diag.side"></a>`side` | `side` |  |
| <a name="fld-nag_ge_scale_diag.d"></a>`d` | `'a Tensor.t` |  |
| <a name="fld-nag_ge_scale_diag.a"></a>`a` | `'a Tensor.t` |  |

### <a name="val-f16db"></a>`f16db`

```sml
val f16db : Tensor.i64 -> Int64.int
```

`f16db x` computes exact sum of 1-D `i64` tensor `x`.

**Equivalents** NAG [`f16db`](#val-f16db) ([`nag_int_sum`](#val-nag_int_sum)); [`Blas.intSum`](../../../tensor/sig/BLAS.md#val-intsum).

### <a name="val-nag_int_sum"></a>`nag_int_sum`

```sml
val nag_int_sum : Tensor.i64 -> Int64.int
```

`nag_int_sum x` sums 1-D `i64` tensor ([`f16db`](#val-f16db)).

### <a name="val-f16dc"></a>`f16dc`

```sml
val f16dc : Tensor.i64 -> Int64.int
```

`f16dc x` computes sum of absolute values of 1-D `i64` tensor `x`.

**Equivalents** NAG [`f16dc`](#val-f16dc) ([`nag_int_asum`](#val-nag_int_asum)); [`Blas.intAsum`](../../../tensor/sig/BLAS.md#val-intasum).

### <a name="val-nag_int_asum"></a>`nag_int_asum`

```sml
val nag_int_asum : Tensor.i64 -> Int64.int
```

`nag_int_asum x` computes integer L1 norm ([`f16dc`](#val-f16dc)).

### <a name="val-f16dn"></a>`f16dn`

```sml
val f16dn : Tensor.i64 -> {index : int, value : Int64.int}
```

`f16dn x` returns index and value of maximum element of 1-D `i64` tensor `x`.

**Equivalents** NAG [`f16dn`](#val-f16dn) ([`nag_int_max_val`](#val-nag_int_max_val)); [`Blas.intMaxVal`](../../../tensor/sig/BLAS.md#val-intmaxval).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f16dn.index"></a>`index` | `int` |  |
| <a name="fld-f16dn.value"></a>`value` | `Int64.int` |  |

### <a name="val-nag_int_max_val"></a>`nag_int_max_val`

```sml
val nag_int_max_val : Tensor.i64 -> {index : int, value : Int64.int}
```

`nag_int_max_val x` returns maximum index and value ([`f16dn`](#val-f16dn)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_int_max_val.index"></a>`index` | `int` |  |
| <a name="fld-nag_int_max_val.value"></a>`value` | `Int64.int` |  |

### <a name="val-f16dp"></a>`f16dp`

```sml
val f16dp : Tensor.i64 -> {index : int, value : Int64.int}
```

`f16dp x` returns index and value of minimum element of 1-D `i64` tensor `x`.

**Equivalents** NAG [`f16dp`](#val-f16dp) ([`nag_int_min_val`](#val-nag_int_min_val)); [`Blas.intMinVal`](../../../tensor/sig/BLAS.md#val-intminval).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f16dp.index"></a>`index` | `int` |  |
| <a name="fld-f16dp.value"></a>`value` | `Int64.int` |  |

### <a name="val-nag_int_min_val"></a>`nag_int_min_val`

```sml
val nag_int_min_val : Tensor.i64 -> {index : int, value : Int64.int}
```

`nag_int_min_val x` returns minimum index and value ([`f16dp`](#val-f16dp)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_int_min_val.index"></a>`index` | `int` |  |
| <a name="fld-nag_int_min_val.value"></a>`value` | `Int64.int` |  |

### <a name="val-f16dq"></a>`f16dq`

```sml
val f16dq : Tensor.i64 -> int
```

`f16dq x` returns 0-based index of maximum absolute element of 1-D `i64` tensor `x`.

**Equivalents** NAG [`f16dq`](#val-f16dq) ([`nag_int_iamax`](#val-nag_int_iamax)); [`Blas.intIamax`](../../../tensor/sig/BLAS.md#val-intiamax).

### <a name="val-nag_int_iamax"></a>`nag_int_iamax`

```sml
val nag_int_iamax : Tensor.i64 -> int
```

`nag_int_iamax x` returns index of maximum absolute element ([`f16dq`](#val-f16dq)).

### <a name="val-f16dr"></a>`f16dr`

```sml
val f16dr : Tensor.i64 * Tensor.i64 -> Int64.int
```

`f16dr (x, y)` computes [`Int64.int`](../../../basis/sig/INTEGER.md#type-int) inner product of 1-D `i64` tensors.

**Equivalents** NAG [`f16dr`](#val-f16dr) ([`nag_int_dot`](#val-nag_int_dot)); [`Blas.intDot`](../../../tensor/sig/BLAS.md#val-intdot).

### <a name="val-nag_int_dot"></a>`nag_int_dot`

```sml
val nag_int_dot : Tensor.i64 * Tensor.i64 -> Int64.int
```

`nag_int_dot (x, y)` computes integer inner product ([`f16dr`](#val-f16dr)).

### <a name="val-f16ds"></a>`f16ds`

```sml
val f16ds : {alpha : Int64.int, x : Tensor.i64, y : Tensor.i64} -> Tensor.i64
```

`f16ds args` computes `alpha * x + y` on 1-D `i64` tensors.

**Equivalents** NAG [`f16ds`](#val-f16ds) ([`nag_int_axpy`](#val-nag_int_axpy)); [`Blas.intAxpy`](../../../tensor/sig/BLAS.md#val-intaxpy).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f16ds.alpha"></a>`alpha` | `Int64.int` |  |
| <a name="fld-f16ds.x"></a>`x` | `Tensor.i64` |  |
| <a name="fld-f16ds.y"></a>`y` | `Tensor.i64` |  |

### <a name="val-nag_int_axpy"></a>`nag_int_axpy`

```sml
val nag_int_axpy : {alpha : Int64.int, x : Tensor.i64, y : Tensor.i64} -> Tensor.i64
```

`nag_int_axpy args` computes integer `axpy` ([`f16ds`](#val-f16ds)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_int_axpy.alpha"></a>`alpha` | `Int64.int` |  |
| <a name="fld-nag_int_axpy.x"></a>`x` | `Tensor.i64` |  |
| <a name="fld-nag_int_axpy.y"></a>`y` | `Tensor.i64` |  |

### <a name="val-f16dt"></a>`f16dt`

```sml
val f16dt : Int64.int * Tensor.i64 -> Tensor.i64
```

`f16dt (alpha, x)` computes `alpha * x` on 1-D `i64` tensor `x`.

**Equivalents** NAG [`f16dt`](#val-f16dt) ([`nag_int_scal`](#val-nag_int_scal)); [`Blas.intScal`](../../../tensor/sig/BLAS.md#val-intscal).

### <a name="val-nag_int_scal"></a>`nag_int_scal`

```sml
val nag_int_scal : Int64.int * Tensor.i64 -> Tensor.i64
```

`nag_int_scal (alpha, x)` scales integer vector ([`f16dt`](#val-f16dt)).

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f16\_sig.sml; do not edit.</sub>
