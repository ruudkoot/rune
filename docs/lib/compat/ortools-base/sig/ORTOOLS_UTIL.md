# signature ORTOOLS_UTIL

[Google OR-Tools Base Compatibility](../README.md) &rsaquo; Mathematics &rsaquo; **ORTOOLS_UTIL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/base/ortools\_util\_sig.sml](../../../../../lib/compat/ortools/base/ortools_util_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_UTIL
structure OrToolsUtil :> ORTOOLS_UTIL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsUtil`](../str/OrToolsUtil.md) | Shallow vendor-isolated Google OR-Tools v10.0 utility compatibility facade delegating strictly to `FdDomain`, `PiecewiseLinear`, and `AffineRelation`. | [lib/compat/ortools/base/ortools\_util.sml](../../../../../lib/compat/ortools/base/ortools_util.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 utility compatibility facade.

Wraps [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `PiecewiseLinearFunction`, and [`AffineRelation`](../../../fd/str/AffineRelation.md) as pure
immutable adapters delegating strictly to `lib/fd`, `lib/math/opt`, and
`lib/collections`.

**Equivalents** Google OR-Tools v10.0 `ortools/util/sorted_interval_list.h`,
`ortools/util/piecewise_linear_function.h`, `ortools/util/affine_relation.h`,
`ortools/util/range_minimum_query.h`.

## Interface

<pre>
signature ORTOOLS_UTIL =
sig
  type <a href="#type-domain">domain</a> = FdDomain.t
  type <a href="#type-pwl">pwl</a> = PiecewiseLinear.t
  type <a href="#type-affine_relation">affine_relation</a> = AffineRelation.t
  val <a href="#val-domainfromvalues">domainFromValues</a> : IntInf.int list -&gt; domain
  val <a href="#val-domainfromflatintervals">domainFromFlatIntervals</a> : IntInf.int list -&gt; domain
  val <a href="#val-domainflattenedintervals">domainFlattenedIntervals</a> : domain -&gt; IntInf.int list option
  val <a href="#val-domainunion">domainUnion</a> : domain * domain -&gt; domain
  val <a href="#val-domainintersection">domainIntersection</a> : domain * domain -&gt; domain
  val <a href="#val-domaincomplement">domainComplement</a> : domain -&gt; domain
  val <a href="#val-domaininversemul">domainInverseMul</a> : domain * IntInf.int -&gt; domain
  val <a href="#val-pwlfrompoints">pwlFromPoints</a> : (IntInf.int * IntInf.int) list -&gt; pwl
  val <a href="#val-pwlvalue">pwlValue</a> : pwl * IntInf.int -&gt; IntInf.int option
  val <a href="#val-pwladd">pwlAdd</a> : pwl * pwl -&gt; pwl
  val <a href="#val-affineempty">affineEmpty</a> : affine_relation
  val <a href="#val-affinetryadd">affineTryAdd</a> : int * int * IntInf.int * IntInf.int -&gt; affine_relation -&gt; AffineRelation.try_result
  val <a href="#val-affineget">affineGet</a> : int * affine_relation -&gt; AffineRelation.relation
end
</pre>

### <a name="type-domain"></a>`domain`

```sml
type domain = FdDomain.t
```

Alias for [`FdDomain.t`](../../../fd/sig/FD_DOMAIN.md#type-t) matching OR-Tools [`Domain`](../../../basis/sig/GENERAL.md#exn-domain).

### <a name="type-pwl"></a>`pwl`

```sml
type pwl = PiecewiseLinear.t
```

Alias for [`PiecewiseLinear.t`](../../../math/opt/sig/PIECEWISE_LINEAR.md#type-t) matching OR-Tools `PiecewiseLinearFunction`.

### <a name="type-affine_relation"></a>`affine_relation`

```sml
type affine_relation = AffineRelation.t
```

Alias for [`AffineRelation.t`](../../../fd/sig/AFFINE_RELATION.md#type-t) matching OR-Tools [`AffineRelation`](../../../fd/str/AffineRelation.md).

### <a name="val-domainfromvalues"></a>`domainFromValues`

```sml
val domainFromValues : IntInf.int list -> domain
```

`domainFromValues xs` builds a [`domain`](#type-domain) from an arbitrary list of integer values.

### <a name="val-domainfromflatintervals"></a>`domainFromFlatIntervals`

```sml
val domainFromFlatIntervals : IntInf.int list -> domain
```

`domainFromFlatIntervals xs` builds a [`domain`](#type-domain) from flattened `[lo0, hi0, ...]` pairs.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `length xs` is odd.

### <a name="val-domainflattenedintervals"></a>`domainFlattenedIntervals`

```sml
val domainFlattenedIntervals : domain -> IntInf.int list option
```

`domainFlattenedIntervals d` returns flattened `[lo0, hi0, ...]` pairs for bounded `d`.

### <a name="val-domainunion"></a>`domainUnion`

```sml
val domainUnion : domain * domain -> domain
```

`domainUnion (a, b)` computes `FdDomain.union (a, b)`.

### <a name="val-domainintersection"></a>`domainIntersection`

```sml
val domainIntersection : domain * domain -> domain
```

`domainIntersection (a, b)` computes `FdDomain.inter (a, b)`.

### <a name="val-domaincomplement"></a>`domainComplement`

```sml
val domainComplement : domain -> domain
```

`domainComplement d` computes `FdDomain.complement d`.

### <a name="val-domaininversemul"></a>`domainInverseMul`

```sml
val domainInverseMul : domain * IntInf.int -> domain
```

`domainInverseMul (d, c)` computes `FdDomain.inverseMul (d, c)`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c = 0`.

### <a name="val-pwlfrompoints"></a>`pwlFromPoints`

```sml
val pwlFromPoints : (IntInf.int * IntInf.int) list -> pwl
```

`pwlFromPoints pts` constructs a `PiecewiseLinearFunction` from `(x, y)` knots.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) if `x` values are not strictly increasing or any slope is non-integral.

### <a name="val-pwlvalue"></a>`pwlValue`

```sml
val pwlValue : pwl * IntInf.int -> IntInf.int option
```

`pwlValue (f, x)` evaluates `PiecewiseLinear.eval (f, x)`.

### <a name="val-pwladd"></a>`pwlAdd`

```sml
val pwlAdd : pwl * pwl -> pwl
```

`pwlAdd (f, g)` sums two piecewise-linear functions over their shared domain.

### <a name="val-affineempty"></a>`affineEmpty`

```sml
val affineEmpty : affine_relation
```

[`affineEmpty`](#val-affineempty) is [`AffineRelation.empty`](../../../fd/sig/AFFINE_RELATION.md#val-empty).

### <a name="val-affinetryadd"></a>`affineTryAdd`

```sml
val affineTryAdd : int * int * IntInf.int * IntInf.int -> affine_relation -> AffineRelation.try_result
```

`affineTryAdd (x, y, coeff, offset) r` delegates to [`AffineRelation.tryAdd`](../../../fd/sig/AFFINE_RELATION.md#val-tryadd).

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x < 0`, `y < 0`, or `coeff = 0`.

### <a name="val-affineget"></a>`affineGet`

```sml
val affineGet : int * affine_relation -> AffineRelation.relation
```

`affineGet (x, r)` delegates to [`AffineRelation.get`](../../../fd/sig/AFFINE_RELATION.md#val-get).

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x < 0`.

## See also

`FD_DOMAIN`, `AFFINE_RELATION`, `PIECEWISE_LINEAR`, `SPARSE_TABLE`

---

<sub>Generated by runedoc from lib/compat/ortools/base/ortools\_util\_sig.sml; do not edit.</sub>
