# signature UNIT_TENSOR

[Physical-Unit Tensors and Automatic Differentiation](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT_TENSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/units/tensor/unit\_tensor\_sig.sml](../../../../lib/units/tensor/unit_tensor_sig.sml) |

## Synopsis

```sml
signature UNIT_TENSOR
structure UnitTensor :> UNIT_TENSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UnitTensor`](../str/UnitTensor.md) | Unit-checked N-dimensional tensors pairing a single `Unit.t` with any `lib/tensor` unboxed or exact `'a Tensor.t`, enforcing dimensional safety across broadcasting, contractions ([`matmul`](#val-matmul), [`dot`](#val-dot), [`einsum`](#val-einsum)), reductions, and BLAS/LAPACK solvers. | [lib/units/tensor/unit\_tensor.sml](../../../../lib/units/tensor/unit_tensor.sml) |

Unit-checked N-dimensional tensors pairing a single [`Unit.t`](../../units/sig/UNIT.md#type-t) with any
`lib/tensor` unboxed or exact `'a Tensor.t`, enforcing dimensional safety
across broadcasting, contractions ([`matmul`](#val-matmul), [`dot`](#val-dot), [`einsum`](#val-einsum)), reductions,
and BLAS/LAPACK solvers.

## Contents

[Construction &amp; Inspection](#construction--inspection) &middot;
[Conversions &amp; Shape Views](#conversions--shape-views) &middot;
[Broadcasted Elementwise Arithmetic &amp; Elementary Functions](#broadcasted-elementwise-arithmetic--elementary-functions) &middot;
[Linear Algebra, Contractions &amp; Reductions](#linear-algebra-contractions--reductions)

## Interface

<pre>
signature UNIT_TENSOR =
sig
  type 'a <a href="#type-t">t</a>
  type <a href="#type-f64">f64</a> = real t
  type <a href="#type-f32">f32</a> = Real32.real t
  type <a href="#type-c128">c128</a> = TensorDtype.complex128 t
  type <a href="#type-q_t">q_t</a> = Rational.t t
  val <a href="#val-make">make</a> : 'a Tensor.t * Unit.t -&gt; 'a t
  val <a href="#val-fromscalar">fromScalar</a> : Quantity.t -&gt; f64
  val <a href="#val-fromquantityvec">fromQuantityVec</a> : QuantityVec.t -&gt; f64
  val <a href="#val-toquantityvec">toQuantityVec</a> : f64 -&gt; QuantityVec.t
  val <a href="#val-values">values</a> : 'a t -&gt; 'a Tensor.t
  val <a href="#val-unit">unit</a> : 'a t -&gt; Unit.t
  val <a href="#val-dimension">dimension</a> : 'a t -&gt; Dimension.t
  val <a href="#val-shape">shape</a> : 'a t -&gt; int list
  val <a href="#val-rank">rank</a> : 'a t -&gt; int
  val <a href="#val-size">size</a> : 'a t -&gt; int
  val <a href="#val-convert">convert</a> : f64 * Unit.t -&gt; f64
  val <a href="#val-convertwith">convertWith</a> : UnitConvert.policy -&gt; f64 * Unit.t -&gt; f64
  val <a href="#val-convertf32">convertF32</a> : f32 * Unit.t -&gt; f32
  val <a href="#val-convertexact">convertExact</a> : q_t * Unit.t -&gt; q_t
  val <a href="#val-tobase">toBase</a> : UnitRegistry.t * f64 -&gt; f64
  val <a href="#val-reshape">reshape</a> : int list * 'a t -&gt; 'a t
  val <a href="#val-transpose">transpose</a> : 'a t -&gt; 'a t
  val <a href="#val-slice">slice</a> : Tensor.slice_item list * 'a t -&gt; 'a t
  val <a href="#val-add">add</a> : f64 * f64 -&gt; f64
  val <a href="#val-sub">sub</a> : f64 * f64 -&gt; f64
  val <a href="#val-mul">mul</a> : f64 * f64 -&gt; f64
  val <a href="#val-divop">divOp</a> : f64 * f64 -&gt; f64
  val <a href="#val-scale">scale</a> : real * f64 -&gt; f64
  val <a href="#val-neg">neg</a> : f64 -&gt; f64
  val <a href="#val-abs">abs</a> : f64 -&gt; f64
  val <a href="#val-pow">pow</a> : f64 * int -&gt; f64
  val <a href="#val-powrat">powRat</a> : f64 * Rational.t -&gt; f64
  val <a href="#val-sqrt">sqrt</a> : f64 -&gt; f64
  val <a href="#val-sin">sin</a> : f64 -&gt; f64
  val <a href="#val-cos">cos</a> : f64 -&gt; f64
  val <a href="#val-exp">exp</a> : f64 -&gt; f64
  val <a href="#val-ln">ln</a> : f64 -&gt; f64
  val <a href="#val-matmul">matmul</a> : f64 * f64 -&gt; f64
  val <a href="#val-dot">dot</a> : f64 * f64 -&gt; Quantity.t
  val <a href="#val-einsum">einsum</a> : string * f64 list -&gt; f64
  val <a href="#val-sum">sum</a> : f64 -&gt; Quantity.t
  val <a href="#val-mean">mean</a> : f64 -&gt; Quantity.t
  val <a href="#val-norm">norm</a> : Tensor.norm_kind * f64 -&gt; Quantity.t
  val <a href="#val-solve">solve</a> : f64 * f64 -&gt; f64
  val <a href="#val-det">det</a> : f64 -&gt; Quantity.t
  val <a href="#val-symeigen">symEigen</a> : f64 -&gt; {<a href="#fld-symeigen.values">values</a> : f64, <a href="#fld-symeigen.vectors">vectors</a> : Tensor.f64}
end
</pre>

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Immutable N-dimensional tensor paired with a physical [`Unit.t`](../../units/sig/UNIT.md#type-t).

### <a name="type-f64"></a>`f64`

```sml
type f64 = real t
```

64-bit IEEE binary64 unit tensor.

### <a name="type-f32"></a>`f32`

```sml
type f32 = Real32.real t
```

32-bit IEEE binary32 unit tensor.

### <a name="type-c128"></a>`c128`

```sml
type c128 = TensorDtype.complex128 t
```

128-bit complex unit tensor.

### <a name="type-q_t"></a>`q_t`

```sml
type q_t = Rational.t t
```

Exact rational unit tensor.

## Construction &amp; Inspection

### <a name="val-make"></a>`make`

```sml
val make : 'a Tensor.t * Unit.t -> 'a t
```

`make (tensor, u)` tags `tensor` with linear unit `u`; raises [`UnitError.Error`](../../units/sig/UNIT_ERROR.md#exn-error) (`AffineScaleError`) on affine units.

### <a name="val-fromscalar"></a>`fromScalar`

```sml
val fromScalar : Quantity.t -> f64
```

`fromScalar q` wraps scalar [`Quantity.t`](../../units/sig/QUANTITY_POLY.md#type-t) as a rank-0 [`f64`](#type-f64) unit tensor.

### <a name="val-fromquantityvec"></a>`fromQuantityVec`

```sml
val fromQuantityVec : QuantityVec.t -> f64
```

`fromQuantityVec v` converts a 1D [`QuantityVec.t`](../../units/sig/QUANTITY_VEC.md#type-t) into a rank-1 [`f64`](#type-f64) unit tensor.

### <a name="val-toquantityvec"></a>`toQuantityVec`

```sml
val toQuantityVec : f64 -> QuantityVec.t
```

`toQuantityVec t` converts a rank-1 [`f64`](#type-f64) unit tensor into a [`QuantityVec.t`](../../units/sig/QUANTITY_VEC.md#type-t).

### <a name="val-values"></a>`values`

```sml
val values : 'a t -> 'a Tensor.t
```

`values t` extracts the underlying raw `'a Tensor.t` in `unit t`.

### <a name="val-unit"></a>`unit`

```sml
val unit : 'a t -> Unit.t
```

`unit t` returns the [`Unit.t`](../../units/sig/UNIT.md#type-t) of `t`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : 'a t -> Dimension.t
```

`dimension t` returns `Unit.dimension (unit t)`.

### <a name="val-shape"></a>`shape`

```sml
val shape : 'a t -> int list
```

`shape t` returns the shape of `t`.

### <a name="val-rank"></a>`rank`

```sml
val rank : 'a t -> int
```

`rank t` returns the rank (number of axes) of `t`.

### <a name="val-size"></a>`size`

```sml
val size : 'a t -> int
```

`size t` returns the total element count of `t`.

## Conversions &amp; Shape Views

### <a name="val-convert"></a>`convert`

```sml
val convert : f64 * Unit.t -> f64
```

`convert (t, dst)` converts [`f64`](#type-f64) unit tensor `t` into unit `dst` in one O(1) unit check.

### <a name="val-convertwith"></a>`convertWith`

```sml
val convertWith : UnitConvert.policy -> f64 * Unit.t -> f64
```

`convertWith policy (t, dst)` converts `t` into `dst` under `policy`.

### <a name="val-convertf32"></a>`convertF32`

```sml
val convertF32 : f32 * Unit.t -> f32
```

`convertF32 (t, dst)` converts [`f32`](#type-f32) unit tensor `t` into `dst`.

### <a name="val-convertexact"></a>`convertExact`

```sml
val convertExact : q_t * Unit.t -> q_t
```

`convertExact (t, dst)` converts exact rational [`q_t`](#type-q_t) tensor `t` into `dst`; raises `NonExactConversion` if irrational/empirical.

### <a name="val-tobase"></a>`toBase`

```sml
val toBase : UnitRegistry.t * f64 -> f64
```

`toBase (reg, t)` converts `t` into coherent base units of `reg`.

### <a name="val-reshape"></a>`reshape`

```sml
val reshape : int list * 'a t -> 'a t
```

`reshape (shape, t)` returns a reshaped view preserving `unit t`.

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : 'a t -> 'a t
```

`transpose t` transposes the axes of `t` preserving `unit t`.

### <a name="val-slice"></a>`slice`

```sml
val slice : Tensor.slice_item list * 'a t -> 'a t
```

`slice (items, t)` extracts a strided sub-tensor view preserving `unit t`.

## Broadcasted Elementwise Arithmetic &amp; Elementary Functions

### <a name="val-add"></a>`add`

```sml
val add : f64 * f64 -> f64
```

`add (a, b)` converts `b` to `unit a` and performs broadcasted elementwise addition.

### <a name="val-sub"></a>`sub`

```sml
val sub : f64 * f64 -> f64
```

`sub (a, b)` converts `b` to `unit a` and performs broadcasted elementwise subtraction.

### <a name="val-mul"></a>`mul`

```sml
val mul : f64 * f64 -> f64
```

`mul (a, b)` performs broadcasted elementwise multiplication with unit `Unit.mul (unit a, unit b)`.

### <a name="val-divop"></a>`divOp`

```sml
val divOp : f64 * f64 -> f64
```

`divOp (a, b)` performs broadcasted elementwise division with unit `Unit.divOp (unit a, unit b)`.

### <a name="val-scale"></a>`scale`

```sml
val scale : real * f64 -> f64
```

`scale (k, t)` multiplies every element of `t` by dimensionless scalar `k`.

### <a name="val-neg"></a>`neg`

```sml
val neg : f64 -> f64
```

`neg t` negates `t`.

### <a name="val-abs"></a>`abs`

```sml
val abs : f64 -> f64
```

`abs t` takes elementwise absolute value preserving `unit t`.

### <a name="val-pow"></a>`pow`

```sml
val pow : f64 * int -> f64
```

`pow (t, n)` raises `t` elementwise to integer power `n`.

### <a name="val-powrat"></a>`powRat`

```sml
val powRat : f64 * Rational.t -> f64
```

`powRat (t, q)` raises `t` elementwise to rational power `q`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : f64 -> f64
```

`sqrt t` computes elementwise square root halving unit exponents.

### <a name="val-sin"></a>`sin`

```sml
val sin : f64 -> f64
```

`sin t` computes elementwise [`sin`](#val-sin) verifying `unit t` is `KindAngle` or `KindPlain` dimensionless.

### <a name="val-cos"></a>`cos`

```sml
val cos : f64 -> f64
```

`cos t` computes elementwise [`cos`](#val-cos) on an angular or plain dimensionless unit tensor.

### <a name="val-exp"></a>`exp`

```sml
val exp : f64 -> f64
```

`exp t` computes elementwise [`exp`](#val-exp) on a plain dimensionless unit tensor.

### <a name="val-ln"></a>`ln`

```sml
val ln : f64 -> f64
```

`ln t` computes elementwise [`ln`](#val-ln) on a plain dimensionless unit tensor.

## Linear Algebra, Contractions &amp; Reductions

### <a name="val-matmul"></a>`matmul`

```sml
val matmul : f64 * f64 -> f64
```

`matmul (a, b)` computes matrix product `A * B` with unit `Unit.mul (unit a, unit b)`.

### <a name="val-dot"></a>`dot`

```sml
val dot : f64 * f64 -> Quantity.t
```

`dot (a, b)` computes inner product with unit `Unit.mul (unit a, unit b)`.

### <a name="val-einsum"></a>`einsum`

```sml
val einsum : string * f64 list -> f64
```

`einsum (spec, inputs)` evaluates Einstein summation multiplying the units of all `inputs`.

### <a name="val-sum"></a>`sum`

```sml
val sum : f64 -> Quantity.t
```

`sum t` sums all elements of `t` returning a scalar [`Quantity.t`](../../units/sig/QUANTITY_POLY.md#type-t) in `unit t`.

### <a name="val-mean"></a>`mean`

```sml
val mean : f64 -> Quantity.t
```

`mean t` averages all elements of `t` returning a scalar [`Quantity.t`](../../units/sig/QUANTITY_POLY.md#type-t) in `unit t`.

### <a name="val-norm"></a>`norm`

```sml
val norm : Tensor.norm_kind * f64 -> Quantity.t
```

`norm (kind, t)` computes tensor norm `kind` returning a scalar [`Quantity.t`](../../units/sig/QUANTITY_POLY.md#type-t) in `unit t`.

### <a name="val-solve"></a>`solve`

```sml
val solve : f64 * f64 -> f64
```

`solve (a, b)` solves linear system `A * X = B` returning `X` in unit `Unit.divOp (unit b, unit a)`.

### <a name="val-det"></a>`det`

```sml
val det : f64 -> Quantity.t
```

`det a` computes determinant of square `n x n` matrix `a` with unit `Unit.pow (unit a, n)`.

### <a name="val-symeigen"></a>`symEigen`

```sml
val symEigen : f64 -> {values : f64, vectors : Tensor.f64}
```

`symEigen a` computes symmetric eigendecomposition returning eigenvalues in `unit a` and dimensionless eigenvectors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symeigen.values"></a>`values` | `f64` |  |
| <a name="fld-symeigen.vectors"></a>`vectors` | `Tensor.f64` |  |

---

<sub>Generated by runedoc from lib/units/tensor/unit\_tensor\_sig.sml; do not edit.</sub>
