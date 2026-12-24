# signature QUANTITY_VEC

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **QUANTITY_VEC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/units/quantity\_vec\_sig.sml](../../../../lib/units/quantity_vec_sig.sml) |

## Synopsis

```sml
signature QUANTITY_VEC
structure QuantityVec :> QUANTITY_VEC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuantityVec`](../str/QuantityVec.md) | Lightweight unboxed `RealVector`\-backed bulk physical quantity arrays storing one shared [`Unit.t`](../sig/UNIT.md#type-t) per vector with O(1) dimensional checks, Neumaier-compensated reductions, and zero `lib/tensor` dependency. | [lib/units/quantity\_vec.sml](../../../../lib/units/quantity_vec.sml) |

Lightweight unboxed [`RealVector`](../../basis/str/RealVector.md)\-backed bulk physical quantity arrays
storing one shared [`Unit.t`](../sig/UNIT.md#type-t) per vector for O(1) dimensional checks and
zero `lib/tensor` dependency.

## Contents

[Construction &amp; Extraction](#construction--extraction) &middot;
[Conversions](#conversions) &middot;
[Elementwise Arithmetic &amp; Reductions](#elementwise-arithmetic--reductions)

## Interface

<pre>
signature QUANTITY_VEC =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-fromvector">fromVector</a> : RealVector.vector * Unit.t -&gt; t
  val <a href="#val-fromvectorwith">fromVectorWith</a> : UnitLimits.t -&gt; RealVector.vector * Unit.t -&gt; t
  val <a href="#val-fromlist">fromList</a> : real list * Unit.t -&gt; t
  val <a href="#val-fromquantities">fromQuantities</a> : Quantity.t list -&gt; t
  val <a href="#val-tabulate">tabulate</a> : int * (int -&gt; real) * Unit.t -&gt; t
  val <a href="#val-fill">fill</a> : int * real * Unit.t -&gt; t
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-unit">unit</a> : t -&gt; Unit.t
  val <a href="#val-dimension">dimension</a> : t -&gt; Dimension.t
  val <a href="#val-tovector">toVector</a> : t -&gt; RealVector.vector
  val <a href="#val-tolist">toList</a> : t -&gt; real list
  val <a href="#val-toquantities">toQuantities</a> : t -&gt; Quantity.t vector
  val <a href="#val-sub">sub</a> : t * int -&gt; Quantity.t
  val <a href="#val-slice">slice</a> : t * int * int -&gt; t
  val <a href="#val-convert">convert</a> : t * Unit.t -&gt; t
  val <a href="#val-convertwith">convertWith</a> : UnitConvert.policy -&gt; t * Unit.t -&gt; t
  val <a href="#val-tobase">toBase</a> : UnitRegistry.t * t -&gt; t
  val <a href="#val-tocompact">toCompact</a> : {<a href="#fld-tocompact.binary">binary</a> : bool} -&gt; t -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-subvec">subVec</a> : t * t -&gt; t
  val <a href="#val-mulelem">mulElem</a> : t * t -&gt; t
  val <a href="#val-divelem">divElem</a> : t * t -&gt; t
  val <a href="#val-scale">scale</a> : real * t -&gt; t
  val <a href="#val-scaleqty">scaleQty</a> : Quantity.t * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
  val <a href="#val-sqrt">sqrt</a> : t -&gt; t
  val <a href="#val-dot">dot</a> : t * t -&gt; Quantity.t
  val <a href="#val-sum">sum</a> : t -&gt; Quantity.t
  val <a href="#val-mean">mean</a> : t -&gt; Quantity.t
  val <a href="#val-norm2">norm2</a> : t -&gt; Quantity.t
  val <a href="#val-min">min</a> : t -&gt; Quantity.t
  val <a href="#val-max">max</a> : t -&gt; Quantity.t
  val <a href="#val-mapvalues">mapValues</a> : (real -&gt; real) -&gt; t -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable 1D array of IEEE-754 binary64 values sharing a single [`Unit.t`](../sig/UNIT.md#type-t).

## Construction &amp; Extraction

### <a name="val-fromvector"></a>`fromVector`

```sml
val fromVector : RealVector.vector * Unit.t -> t
```

`fromVector (v, u)` wraps `v` with linear unit `u`; enforces [`UnitLimits.default`](../sig/UNIT_LIMITS.md#val-default).

### <a name="val-fromvectorwith"></a>`fromVectorWith`

```sml
val fromVectorWith : UnitLimits.t -> RealVector.vector * Unit.t -> t
```

`fromVectorWith lim (v, u)` wraps `v` with linear unit `u` enforcing `lim`.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : real list * Unit.t -> t
```

`fromList (xs, u)` constructs a [`QuantityVec.t`](#type-t) from `xs` in linear unit `u`.

### <a name="val-fromquantities"></a>`fromQuantities`

```sml
val fromQuantities : Quantity.t list -> t
```

`fromQuantities qs` converts a non-empty list of compatible [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t) values into a [`QuantityVec.t`](#type-t) in the unit of the first element.

### <a name="val-tabulate"></a>`tabulate`

```sml
val tabulate : int * (int -> real) * Unit.t -> t
```

`tabulate (n, f, u)` builds a length-`n` vector in unit `u` with element `i` given by `f i`.

### <a name="val-fill"></a>`fill`

```sml
val fill : int * real * Unit.t -> t
```

`fill (n, x, u)` builds a length-`n` constant vector of `x u`.

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length v` returns the number of elements in `v`.

### <a name="val-unit"></a>`unit`

```sml
val unit : t -> Unit.t
```

`unit v` returns the shared [`Unit.t`](../sig/UNIT.md#type-t) of `v`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> Dimension.t
```

`dimension v` returns `Unit.dimension (unit v)`.

### <a name="val-tovector"></a>`toVector`

```sml
val toVector : t -> RealVector.vector
```

`toVector v` returns the underlying unboxed [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) in `unit v`.

### <a name="val-tolist"></a>`toList`

```sml
val toList : t -> real list
```

`toList v` returns the elements of `v` as a `real list` in `unit v`.

### <a name="val-toquantities"></a>`toQuantities`

```sml
val toQuantities : t -> Quantity.t vector
```

`toQuantities v` materializes each element of `v` as a [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t).

### <a name="val-sub"></a>`sub`

```sml
val sub : t * int -> Quantity.t
```

`sub (v, i)` returns the `i`\-th element of `v` as a [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t).

### <a name="val-slice"></a>`slice`

```sml
val slice : t * int * int -> t
```

`slice (v, start, len)` extracts a contiguous sub-vector sharing `unit v`.

## Conversions

### <a name="val-convert"></a>`convert`

```sml
val convert : t * Unit.t -> t
```

`convert (v, dst)` converts every element of `v` into `dst` with one O(1) conversion plan.

### <a name="val-convertwith"></a>`convertWith`

```sml
val convertWith : UnitConvert.policy -> t * Unit.t -> t
```

`convertWith policy (v, dst)` converts `v` into `dst` under `policy`.

### <a name="val-tobase"></a>`toBase`

```sml
val toBase : UnitRegistry.t * t -> t
```

`toBase (reg, v)` converts `v` into coherent base units of `reg`.

### <a name="val-tocompact"></a>`toCompact`

```sml
val toCompact : {binary : bool} -> t -> t
```

`toCompact {binary} v` picks a compact SI or IEC prefix based on the median/RMS magnitude of `v`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tocompact.binary"></a>`binary` | `bool` |  |

## Elementwise Arithmetic &amp; Reductions

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` converts `b` to `unit a` and performs elementwise addition.

### <a name="val-subvec"></a>`subVec`

```sml
val subVec : t * t -> t
```

`subVec (a, b)` converts `b` to `unit a` and performs elementwise subtraction.

### <a name="val-mulelem"></a>`mulElem`

```sml
val mulElem : t * t -> t
```

`mulElem (a, b)` computes elementwise product `a_i * b_i` in `Unit.mul (unit a, unit b)`.

### <a name="val-divelem"></a>`divElem`

```sml
val divElem : t * t -> t
```

`divElem (a, b)` computes elementwise quotient `a_i / b_i` in `Unit.divOp (unit a, unit b)`.

### <a name="val-scale"></a>`scale`

```sml
val scale : real * t -> t
```

`scale (k, v)` scales every element of `v` by dimensionless `k`.

### <a name="val-scaleqty"></a>`scaleQty`

```sml
val scaleQty : Quantity.t * t -> t
```

`scaleQty (q, v)` multiplies every element of `v` by scalar quantity `q`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg v` negates every element of `v`.

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> t
```

`abs v` takes the elementwise absolute value of `v`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : t -> t
```

`sqrt v` takes the elementwise square root of `v`, halving unit exponents.

### <a name="val-dot"></a>`dot`

```sml
val dot : t * t -> Quantity.t
```

`dot (a, b)` computes the Euclidean inner product `sum(a_i * b_i)` in `Unit.mul (unit a, unit b)`.

### <a name="val-sum"></a>`sum`

```sml
val sum : t -> Quantity.t
```

`sum v` returns the compensated sum of `v` in `unit v`.

### <a name="val-mean"></a>`mean`

```sml
val mean : t -> Quantity.t
```

`mean v` returns the arithmetic mean of non-empty `v` in `unit v`.

### <a name="val-norm2"></a>`norm2`

```sml
val norm2 : t -> Quantity.t
```

`norm2 v` returns the overflow-safe Euclidean 2-norm `||v||_2` in `unit v`.

### <a name="val-min"></a>`min`

```sml
val min : t -> Quantity.t
```

`min v` returns the minimum element of non-empty `v` in `unit v`.

### <a name="val-max"></a>`max`

```sml
val max : t -> Quantity.t
```

`max v` returns the maximum element of non-empty `v` in `unit v`.

### <a name="val-mapvalues"></a>`mapValues`

```sml
val mapValues : (real -> real) -> t -> t
```

`mapValues f v` maps `f` over raw numeric values preserving `unit v`.

---

<sub>Generated by runedoc from lib/units/quantity\_vec\_sig.sml; do not edit.</sub>
