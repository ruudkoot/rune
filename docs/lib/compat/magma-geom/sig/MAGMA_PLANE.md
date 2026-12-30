# signature MAGMA_PLANE

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_PLANE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_plane\_sig.sml](../../../../../lib/compat/magma/geom/magma_plane_sig.sml) |

## Synopsis

```sml
signature MAGMA_PLANE
structure MagmaPlane :> MAGMA_PLANE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaPlane`](../str/MagmaPlane.md) | Typed Magma V2.30 finite projective and affine plane facade (`H154`: `PlaneProj`, `PlaneAff`), dispatching directly to `FinitePlane`. | [lib/compat/magma/geom/magma\_plane.sml](../../../../../lib/compat/magma/geom/magma_plane.sml) |

Typed Magma V2.30 finite projective and affine plane facade (`H154`:
`PlaneProj`, `PlaneAff`), wrapping [`FinitePlane`](../../../math/polytope/str/FinitePlane.md).

**Equivalents** Magma V2.30 Handbook Chapter H154 (`Finite Planes`).

## Contents

[Construction](#construction) &middot;
[Incidence, configurations, and collineations](#incidence-configurations-and-collineations)

## Interface

<pre>
signature MAGMA_PLANE =
sig
  val <a href="#val-finiteprojectiveplane">FiniteProjectivePlane</a> : int -&gt; FinitePlane.t
  val <a href="#val-finiteaffineplane">FiniteAffinePlane</a> : int -&gt; FinitePlane.t
  val <a href="#val-projectiveplaneoverfield">ProjectivePlaneOverField</a> : FiniteField.field -&gt; FinitePlane.t
  val <a href="#val-affineplaneoverfield">AffinePlaneOverField</a> : FiniteField.field -&gt; FinitePlane.t
  val <a href="#val-translationplane">TranslationPlane</a> : NearField.t -&gt; FinitePlane.t
  val <a href="#val-hughesplane">HughesPlane</a> : int -&gt; FinitePlane.t
  val <a href="#val-hallplane">HallPlane</a> : int -&gt; FinitePlane.t
  val <a href="#val-projectiveembedding">ProjectiveEmbedding</a> : FinitePlane.t -&gt; FinitePlane.t
  val <a href="#val-affinerestriction">AffineRestriction</a> : FinitePlane.t * FinitePlane.line -&gt; FinitePlane.t
  val <a href="#val-dual">Dual</a> : FinitePlane.t -&gt; FinitePlane.t
  val <a href="#val-order">Order</a> : FinitePlane.t -&gt; int
  val <a href="#val-numberofpoints">NumberOfPoints</a> : FinitePlane.t -&gt; int
  val <a href="#val-numberoflines">NumberOfLines</a> : FinitePlane.t -&gt; int
  val <a href="#val-support">Support</a> : FinitePlane.t * FinitePlane.line -&gt; FinitePlane.point list
  val <a href="#val-pencil">Pencil</a> : FinitePlane.t * FinitePlane.point -&gt; FinitePlane.line list
  val <a href="#val-line">Line</a> : FinitePlane.t * FinitePlane.point * FinitePlane.point -&gt; FinitePlane.line
  val <a href="#val-meet">Meet</a> : FinitePlane.t * FinitePlane.line * FinitePlane.line -&gt; FinitePlane.point option
  val <a href="#val-isparallel">IsParallel</a> : FinitePlane.t * FinitePlane.line * FinitePlane.line -&gt; bool
  val <a href="#val-incidencematrix">IncidenceMatrix</a> : FinitePlane.t -&gt; IntMat.t
  val <a href="#val-isdesarguesian">IsDesarguesian</a> : FinitePlane.t -&gt; bool
  val <a href="#val-baersubplane">BaerSubplane</a> : FinitePlane.t -&gt; FinitePlane.point list option
  val <a href="#val-isarc">IsArc</a> : FinitePlane.t * FinitePlane.point list -&gt; bool
  val <a href="#val-isoval">IsOval</a> : FinitePlane.t * FinitePlane.point list -&gt; bool
  val <a href="#val-ishyperoval">IsHyperoval</a> : FinitePlane.t * FinitePlane.point list -&gt; bool
  val <a href="#val-isunital">IsUnital</a> : FinitePlane.t * FinitePlane.point list -&gt; bool
  val <a href="#val-centralcollineations">CentralCollineations</a> : FinitePlane.t * FinitePlane.point * FinitePlane.line -&gt; Perm.t list
  val <a href="#val-collineationgroup">CollineationGroup</a> : FinitePlane.t -&gt; FinitePlane.aut_group
  val <a href="#val-isisomorphic">IsIsomorphic</a> : FinitePlane.t * FinitePlane.t -&gt; bool * Perm.t option
end
</pre>

## Construction

### <a name="val-finiteprojectiveplane"></a>`FiniteProjectivePlane`

```sml
val FiniteProjectivePlane : int -> FinitePlane.t
```

`FiniteProjectivePlane q` constructs `PG(2, q)` for prime power `q`.

**Equivalents** Magma V2.30 H154 [`FiniteProjectivePlane`](#val-finiteprojectiveplane).

### <a name="val-finiteaffineplane"></a>`FiniteAffinePlane`

```sml
val FiniteAffinePlane : int -> FinitePlane.t
```

`FiniteAffinePlane q` constructs `AG(2, q)` for prime power `q`.

**Equivalents** Magma V2.30 H154 [`FiniteAffinePlane`](#val-finiteaffineplane).

### <a name="val-projectiveplaneoverfield"></a>`ProjectivePlaneOverField`

```sml
val ProjectivePlaneOverField : FiniteField.field -> FinitePlane.t
```

`ProjectivePlaneOverField f` constructs `PG(2, f)` over [`FiniteField.field`](../../../math/algebra/sig/FINITE_FIELD_MOD.md#type-field).

**Equivalents** Magma V2.30 H154 [`FiniteProjectivePlane`](#val-finiteprojectiveplane).

### <a name="val-affineplaneoverfield"></a>`AffinePlaneOverField`

```sml
val AffinePlaneOverField : FiniteField.field -> FinitePlane.t
```

`AffinePlaneOverField f` constructs `AG(2, f)` over [`FiniteField.field`](../../../math/algebra/sig/FINITE_FIELD_MOD.md#type-field).

**Equivalents** Magma V2.30 H154 [`FiniteAffinePlane`](#val-finiteaffineplane).

### <a name="val-translationplane"></a>`TranslationPlane`

```sml
val TranslationPlane : NearField.t -> FinitePlane.t
```

`TranslationPlane nf` constructs the affine translation plane of right nearfield `nf`.

**Equivalents** Magma V2.30 H154 [`FiniteAffinePlane`](#val-finiteaffineplane) over nearfields.

### <a name="val-hughesplane"></a>`HughesPlane`

```sml
val HughesPlane : int -> FinitePlane.t
```

`HughesPlane q` constructs the non-Desarguesian Hughes plane of order `q^2`.

**Equivalents** Magma V2.30 H154 [`HughesPlane`](#val-hughesplane).

### <a name="val-hallplane"></a>`HallPlane`

```sml
val HallPlane : int -> FinitePlane.t
```

`HallPlane q` constructs the non-Desarguesian Hall plane of order `q^2`.

**Equivalents** Magma V2.30 H154 [`HallPlane`](#val-hallplane).

### <a name="val-projectiveembedding"></a>`ProjectiveEmbedding`

```sml
val ProjectiveEmbedding : FinitePlane.t -> FinitePlane.t
```

`ProjectiveEmbedding p` completes affine plane `p` with its line at infinity.

**Equivalents** Magma V2.30 H154 [`ProjectiveEmbedding`](#val-projectiveembedding).

### <a name="val-affinerestriction"></a>`AffineRestriction`

```sml
val AffineRestriction : FinitePlane.t * FinitePlane.line -> FinitePlane.t
```

`AffineRestriction (p, l)` deletes line `l` from projective plane `p`.

**Equivalents** Magma V2.30 H154 `AffinePlane`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : FinitePlane.t -> FinitePlane.t
```

`Dual p` returns the dual projective plane of `p`.

**Equivalents** Magma V2.30 H154 [`Dual`](#val-dual).

## Incidence, configurations, and collineations

### <a name="val-order"></a>`Order`

```sml
val Order : FinitePlane.t -> int
```

`Order p` returns the order `q` of plane `p`.

**Equivalents** Magma V2.30 H154 [`Order`](#val-order).

### <a name="val-numberofpoints"></a>`NumberOfPoints`

```sml
val NumberOfPoints : FinitePlane.t -> int
```

`NumberOfPoints p` returns the total point count of `p`.

**Equivalents** Magma V2.30 H154 [`NumberOfPoints`](#val-numberofpoints).

### <a name="val-numberoflines"></a>`NumberOfLines`

```sml
val NumberOfLines : FinitePlane.t -> int
```

`NumberOfLines p` returns the total line count of `p`.

**Equivalents** Magma V2.30 H154 [`NumberOfLines`](#val-numberoflines).

### <a name="val-support"></a>`Support`

```sml
val Support : FinitePlane.t * FinitePlane.line -> FinitePlane.point list
```

`Support (p, l)` returns the sorted list of points incident with line `l`.

**Equivalents** Magma V2.30 H154 [`Support`](#val-support).

### <a name="val-pencil"></a>`Pencil`

```sml
val Pencil : FinitePlane.t * FinitePlane.point -> FinitePlane.line list
```

`Pencil (p, pt)` returns all lines incident with point `pt`.

**Equivalents** Magma V2.30 H154 [`Pencil`](#val-pencil).

### <a name="val-line"></a>`Line`

```sml
val Line : FinitePlane.t * FinitePlane.point * FinitePlane.point -> FinitePlane.line
```

`Line (p, pt1, pt2)` returns the unique line joining `pt1` and `pt2`.

**Equivalents** Magma V2.30 H154 [`Line`](#val-line).

### <a name="val-meet"></a>`Meet`

```sml
val Meet : FinitePlane.t * FinitePlane.line * FinitePlane.line -> FinitePlane.point option
```

`Meet (p, l1, l2)` returns the intersection point of distinct lines `l1` and `l2`, or `NONE` if parallel.

**Equivalents** Magma V2.30 H154 `meet`.

### <a name="val-isparallel"></a>`IsParallel`

```sml
val IsParallel : FinitePlane.t * FinitePlane.line * FinitePlane.line -> bool
```

`IsParallel (p, l1, l2)` tests parallelism of lines `l1` and `l2` in affine plane `p`.

**Equivalents** Magma V2.30 H154 [`IsParallel`](#val-isparallel).

### <a name="val-incidencematrix"></a>`IncidenceMatrix`

```sml
val IncidenceMatrix : FinitePlane.t -> IntMat.t
```

`IncidenceMatrix p` returns the 0-1 point-line incidence matrix of `p`.

**Equivalents** Magma V2.30 H154 [`IncidenceMatrix`](#val-incidencematrix).

### <a name="val-isdesarguesian"></a>`IsDesarguesian`

```sml
val IsDesarguesian : FinitePlane.t -> bool
```

`IsDesarguesian p` tests Desargues' theorem in plane `p`.

**Equivalents** Magma V2.30 H154 [`IsDesarguesian`](#val-isdesarguesian).

### <a name="val-baersubplane"></a>`BaerSubplane`

```sml
val BaerSubplane : FinitePlane.t -> FinitePlane.point list option
```

`BaerSubplane p` finds a Baer subplane of order `sqrt(q)` in `p`, or `NONE`.

**Equivalents** Magma V2.30 H154 [`BaerSubplane`](#val-baersubplane).

### <a name="val-isarc"></a>`IsArc`

```sml
val IsArc : FinitePlane.t * FinitePlane.point list -> bool
```

`IsArc (p, pts)` tests whether `pts` is an arc in `p`.

**Equivalents** Magma V2.30 H154 [`IsArc`](#val-isarc).

### <a name="val-isoval"></a>`IsOval`

```sml
val IsOval : FinitePlane.t * FinitePlane.point list -> bool
```

`IsOval (p, pts)` tests whether `pts` is an oval in `p`.

**Equivalents** Magma V2.30 H154 [`IsOval`](#val-isoval).

### <a name="val-ishyperoval"></a>`IsHyperoval`

```sml
val IsHyperoval : FinitePlane.t * FinitePlane.point list -> bool
```

`IsHyperoval (p, pts)` tests whether `pts` is a hyperoval in even-order `p`.

**Equivalents** Magma V2.30 H154 [`IsHyperoval`](#val-ishyperoval).

### <a name="val-isunital"></a>`IsUnital`

```sml
val IsUnital : FinitePlane.t * FinitePlane.point list -> bool
```

`IsUnital (p, pts)` tests whether `pts` is a unital in square-order `p`.

**Equivalents** Magma V2.30 H154 [`IsUnital`](#val-isunital).

### <a name="val-centralcollineations"></a>`CentralCollineations`

```sml
val CentralCollineations : FinitePlane.t * FinitePlane.point * FinitePlane.line -> Perm.t list
```

`CentralCollineations (p, center, axis)` lists all central collineations with `center` and `axis`.

**Equivalents** Magma V2.30 H154 [`CentralCollineations`](#val-centralcollineations).

### <a name="val-collineationgroup"></a>`CollineationGroup`

```sml
val CollineationGroup : FinitePlane.t -> FinitePlane.aut_group
```

`CollineationGroup p` computes the full point collineation group of `p`.

**Equivalents** Magma V2.30 H154 [`CollineationGroup`](#val-collineationgroup).

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : FinitePlane.t * FinitePlane.t -> bool * Perm.t option
```

`IsIsomorphic (p1, p2)` returns `(true, SOME perm)` if `p1` and `p2` are isomorphic, else `(false, NONE)`.

**Equivalents** Magma V2.30 H154 [`IsIsomorphic`](#val-isisomorphic).

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_plane\_sig.sml; do not edit.</sub>
