# signature PIECEWISE_LINEAR

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **PIECEWISE_LINEAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/piecewise\_linear\_sig.sml](../../../../../lib/math/opt/piecewise_linear_sig.sml) |

## Synopsis

```sml
signature PIECEWISE_LINEAR
structure PiecewiseLinear :> PIECEWISE_LINEAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PiecewiseLinear`](../str/PiecewiseLinear.md) | Immutable exact arbitrary-precision (`IntInf.int`) piecewise-linear functions. | [lib/math/opt/piecewise\_linear.sml](../../../../../lib/math/opt/piecewise_linear.sml) |

Immutable exact arbitrary-precision ([`IntInf.int`](../../../basis/sig/INTEGER.md#type-int)) piecewise-linear functions.

Represents disjoint closed affine integer segments with point/range
evaluation, affine shifts/scaling, pointwise addition/subtraction, convexity
checks, and automatic collinear segment merging.

**Equivalents** Google OR-Tools v10.0 `ortools/util/piecewise_linear_function.h`
(`PiecewiseLinearFunction`, `PiecewiseSegment`).

## Interface

<pre>
signature PIECEWISE_LINEAR =
sig
  type <a href="#type-segment">segment</a> = {
    <a href="#fld-segment.startx">startX</a> : IntInf.int,
    <a href="#fld-segment.endx">endX</a> : IntInf.int,
    <a href="#fld-segment.starty">startY</a> : IntInf.int,
    <a href="#fld-segment.slope">slope</a> : IntInf.int
  }
  type <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-fromsegments">fromSegments</a> : segment list -&gt; t
  val <a href="#val-frompoints">fromPoints</a> : (IntInf.int * IntInf.int) list -&gt; t
  val <a href="#val-segments">segments</a> : t -&gt; segment list
  val <a href="#val-indomain">inDomain</a> : t * IntInf.int -&gt; bool
  val <a href="#val-eval">eval</a> : t * IntInf.int -&gt; IntInf.int option
  val <a href="#val-rangebounds">rangeBounds</a> : t * IntInf.int * IntInf.int -&gt; {<a href="#fld-rangebounds.miny">minY</a> : IntInf.int, <a href="#fld-rangebounds.maxy">maxY</a> : IntInf.int} option
  val <a href="#val-isconvex">isConvex</a> : t -&gt; bool
  val <a href="#val-isnondecreasing">isNonDecreasing</a> : t -&gt; bool
  val <a href="#val-addconstantx">addConstantX</a> : IntInf.int * t -&gt; t
  val <a href="#val-addconstanty">addConstantY</a> : IntInf.int * t -&gt; t
  val <a href="#val-scaley">scaleY</a> : IntInf.int * t -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-sub">sub</a> : t * t -&gt; t
end
</pre>

### <a name="type-segment"></a>`segment`

```sml
type segment = {
  startX : IntInf.int,
  endX : IntInf.int,
  startY : IntInf.int,
  slope : IntInf.int
}
```

Single closed affine segment on `[startX, endX]` with value `startY + slope * (x - startX)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-segment.startx"></a>`startX` | `IntInf.int` | Inclusive left x-endpoint (`startX <= endX`). |
| <a name="fld-segment.endx"></a>`endX` | `IntInf.int` | Inclusive right x-endpoint. |
| <a name="fld-segment.starty"></a>`startY` | `IntInf.int` | Exact function value at `startX`. |
| <a name="fld-segment.slope"></a>`slope` | `IntInf.int` | Exact integer slope over `[startX, endX]`. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable canonical piecewise-linear function with sorted merged segments.

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

Empty piecewise-linear function defined nowhere.

### <a name="val-fromsegments"></a>`fromSegments`

```sml
val fromSegments : segment list -> t
```

`fromSegments segs` validates, sorts, and merges contiguous collinear segments into [`t`](#type-t).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`) if any segment has `startX > endX` or overlapping segments disagree.

### <a name="val-frompoints"></a>`fromPoints`

```sml
val fromPoints : (IntInf.int * IntInf.int) list -> t
```

`fromPoints pts` builds a continuous piecewise-linear function from sorted `(x, y)` knots.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`) if `x` values are not strictly increasing or any slope is non-integral.

### <a name="val-segments"></a>`segments`

```sml
val segments : t -> segment list
```

`segments f` returns the canonical sorted merged list of segments of `f`.

### <a name="val-indomain"></a>`inDomain`

```sml
val inDomain : t * IntInf.int -> bool
```

`inDomain (f, x)` returns `true` iff `x` belongs to the domain of `f`.

### <a name="val-eval"></a>`eval`

```sml
val eval : t * IntInf.int -> IntInf.int option
```

`eval (f, x)` evaluates `f(x)`, returning `SOME y` if `x` is in domain and `NONE` otherwise.

### <a name="val-rangebounds"></a>`rangeBounds`

```sml
val rangeBounds : t * IntInf.int * IntInf.int -> {minY : IntInf.int, maxY : IntInf.int} option
```

`rangeBounds (f, lo, hi)` returns `SOME {minY, maxY}` over `dom(f) intersect [lo, hi]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rangebounds.miny"></a>`minY` | `IntInf.int` |  |
| <a name="fld-rangebounds.maxy"></a>`maxY` | `IntInf.int` |  |

### <a name="val-isconvex"></a>`isConvex`

```sml
val isConvex : t -> bool
```

`isConvex f` returns `true` iff `f` is contiguous with non-decreasing slopes.

### <a name="val-isnondecreasing"></a>`isNonDecreasing`

```sml
val isNonDecreasing : t -> bool
```

`isNonDecreasing f` returns `true` iff `f(x1) <= f(x2)` for all `x1 <= x2` in domain.

### <a name="val-addconstantx"></a>`addConstantX`

```sml
val addConstantX : IntInf.int * t -> t
```

`addConstantX (dx, f)` shifts the domain horizontally: `g(x) = f(x - dx)`.

### <a name="val-addconstanty"></a>`addConstantY`

```sml
val addConstantY : IntInf.int * t -> t
```

`addConstantY (dy, f)` shifts the range vertically: `g(x) = f(x) + dy`.

### <a name="val-scaley"></a>`scaleY`

```sml
val scaleY : IntInf.int * t -> t
```

`scaleY (c, f)` scales all segment values and slopes by exact integer `c`.

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (f, g)` returns the pointwise sum `f + g` over the intersection of their domains.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * t -> t
```

`sub (f, g)` returns the pointwise difference `f - g` over the intersection of their domains.

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_MODEL`](../sig/OPT_MODEL.md), `FD_DOMAIN`

---

<sub>Generated by runedoc from lib/math/opt/piecewise\_linear\_sig.sml; do not edit.</sub>
