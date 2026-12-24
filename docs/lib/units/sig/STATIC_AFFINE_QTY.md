# signature STATIC_AFFINE_QTY

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **STATIC_AFFINE_QTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/units/static\_affine\_qty\_sig.sml](../../../../lib/units/static_affine_qty_sig.sml) |

## Synopsis

```sml
signature STATIC_AFFINE_QTY
functor StaticAffineFn (...) :> STATIC_AFFINE_QTY
```

| Implementation |  | Source |
| --- | --- | --- |
| `StaticAffineFn` | Generative functor minting an opaque compile-time affine point/delta pair that prevents meaningless point+point addition at compile time while allowing point+delta and point-point operations. | [lib/units/static\_affine\_fn.sml](../../../../lib/units/static_affine_fn.sml) |

Signature of a freshly minted opaque static affine point/delta pair created
by [`StaticAffineFn`](../fun/StaticAffineFn.md) (preventing point+point addition at compile time).

## Interface

<pre>
signature STATIC_AFFINE_QTY =
sig
  type <a href="#type-dim">dim</a>
  type <a href="#type-point">point</a>
  type <a href="#type-delta">delta</a>
  val <a href="#val-pointunit">pointUnit</a> : Unit.t
  val <a href="#val-deltaunit">deltaUnit</a> : Unit.t
  val <a href="#val-pointfromcanonical">pointFromCanonical</a> : real -&gt; point
  val <a href="#val-pointtocanonical">pointToCanonical</a> : point -&gt; real
  val <a href="#val-deltafromcanonical">deltaFromCanonical</a> : real -&gt; delta
  val <a href="#val-deltatocanonical">deltaToCanonical</a> : delta -&gt; real
  val <a href="#val-pointadd">pointAdd</a> : point * delta -&gt; point
  val <a href="#val-pointsub">pointSub</a> : point * point -&gt; delta
  val <a href="#val-deltaadd">deltaAdd</a> : delta * delta -&gt; delta
  val <a href="#val-deltasub">deltaSub</a> : delta * delta -&gt; delta
  val <a href="#val-deltascale">deltaScale</a> : real * delta -&gt; delta
  val <a href="#val-comparepoint">comparePoint</a> : point * point -&gt; order
  val <a href="#val-pointtodyn">pointToDyn</a> : point -&gt; Quantity.point
  val <a href="#val-pointfromdyn">pointFromDyn</a> : Quantity.point -&gt; point
  val <a href="#val-deltatodyn">deltaToDyn</a> : delta -&gt; Quantity.t
  val <a href="#val-deltafromdyn">deltaFromDyn</a> : Quantity.t -&gt; delta
end
</pre>

### <a name="type-dim"></a>`dim`

```sml
type dim
```

Fresh opaque phantom tag minted by functor application.

### <a name="type-point"></a>`point`

```sml
type point
```

Absolute affine coordinate point.

### <a name="type-delta"></a>`delta`

```sml
type delta
```

Relative linear displacement / delta.

### <a name="val-pointunit"></a>`pointUnit`

```sml
val pointUnit : Unit.t
```

Runtime canonical affine unit for [`point`](#type-point).

### <a name="val-deltaunit"></a>`deltaUnit`

```sml
val deltaUnit : Unit.t
```

Runtime canonical linear delta unit for [`delta`](#type-delta).

### <a name="val-pointfromcanonical"></a>`pointFromCanonical`

```sml
val pointFromCanonical : real -> point
```

`pointFromCanonical x` wraps canonical coordinate `x` as a [`point`](#type-point).

### <a name="val-pointtocanonical"></a>`pointToCanonical`

```sml
val pointToCanonical : point -> real
```

`pointToCanonical p` unwraps `p` to its canonical [`real`](../../basis/sig/REAL.md#val-fromint) coordinate.

### <a name="val-deltafromcanonical"></a>`deltaFromCanonical`

```sml
val deltaFromCanonical : real -> delta
```

`deltaFromCanonical x` wraps canonical displacement `x` as a [`delta`](#type-delta).

### <a name="val-deltatocanonical"></a>`deltaToCanonical`

```sml
val deltaToCanonical : delta -> real
```

`deltaToCanonical d` unwraps `d` to its canonical [`real`](../../basis/sig/REAL.md#val-fromint) displacement.

### <a name="val-pointadd"></a>`pointAdd`

```sml
val pointAdd : point * delta -> point
```

`pointAdd (p, d)` shifts `p` by relative `d`.

### <a name="val-pointsub"></a>`pointSub`

```sml
val pointSub : point * point -> delta
```

`pointSub (p1, p2)` computes relative displacement `p1 - p2`.

### <a name="val-deltaadd"></a>`deltaAdd`

```sml
val deltaAdd : delta * delta -> delta
```

`deltaAdd (a, b)` sums two relative displacements.

### <a name="val-deltasub"></a>`deltaSub`

```sml
val deltaSub : delta * delta -> delta
```

`deltaSub (a, b)` subtracts two relative displacements.

### <a name="val-deltascale"></a>`deltaScale`

```sml
val deltaScale : real * delta -> delta
```

`deltaScale (k, d)` scales relative displacement `d` by `k`.

### <a name="val-comparepoint"></a>`comparePoint`

```sml
val comparePoint : point * point -> order
```

`comparePoint (a, b)` orders two absolute points.

### <a name="val-pointtodyn"></a>`pointToDyn`

```sml
val pointToDyn : point -> Quantity.point
```

`pointToDyn p` converts `p` to a dynamic [`Quantity.point`](../sig/QUANTITY_POLY.md#val-point).

### <a name="val-pointfromdyn"></a>`pointFromDyn`

```sml
val pointFromDyn : Quantity.point -> point
```

`pointFromDyn p` checks and converts dynamic [`Quantity.point`](../sig/QUANTITY_POLY.md#val-point) to [`point`](#type-point).

### <a name="val-deltatodyn"></a>`deltaToDyn`

```sml
val deltaToDyn : delta -> Quantity.t
```

`deltaToDyn d` converts `d` to a dynamic [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t).

### <a name="val-deltafromdyn"></a>`deltaFromDyn`

```sml
val deltaFromDyn : Quantity.t -> delta
```

`deltaFromDyn q` checks and converts dynamic [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t) to [`delta`](#type-delta).

---

<sub>Generated by runedoc from lib/units/static\_affine\_qty\_sig.sml; do not edit.</sub>
