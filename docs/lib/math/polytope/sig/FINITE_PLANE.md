# signature FINITE_PLANE

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; **FINITE_PLANE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/math/polytope/finite\_plane\_sig.sml](../../../../../lib/math/polytope/finite_plane_sig.sml) |

## Synopsis

```sml
signature FINITE_PLANE
structure FinitePlane :> FINITE_PLANE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FinitePlane`](../str/FinitePlane.md) | FinitePlane: finite projective and affine planes (Magma V2.30 H154). | [lib/math/polytope/finite\_plane.sml](../../../../../lib/math/polytope/finite_plane.sml) |

Finite projective and affine planes, non-Desarguesian planes from finite
nearfields, arcs, ovals, unitals, Baer subplanes, and collineation groups.

**Equivalents** Magma V2.30 H154 `FiniteProjectivePlane`, `FiniteAffinePlane`,
`ProjectivePlane`, `AffinePlane`, `HughesPlane`, `HallPlane`,
`IsDesarguesian`, `IsArc`, `IsOval`, `IsHyperoval`, `IsUnital`,
`BaerSubplane`, `CollineationGroup`, `CentralCollineations`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Inspection and incidence](#inspection-and-incidence) &middot;
[Subplanes, arcs, ovals, and unitals](#subplanes-arcs-ovals-and-unitals) &middot;
[Collineations and isomorphism](#collineations-and-isomorphism)

## Interface

<pre>
signature FINITE_PLANE =
sig
  eqtype <a href="#type-t">t</a>
  datatype <a href="#type-plane_kind">plane_kind</a> =
      <a href="#con-projective">Projective</a>
    | <a href="#con-affine">Affine</a>
  type <a href="#type-point">point</a> = int
  type <a href="#type-line">line</a> = int
  type <a href="#type-aut_group">aut_group</a> = {
    <a href="#fld-aut_group.generators">generators</a> : Perm.t list,
    <a href="#fld-aut_group.order">order</a> : IntInf.int,
    <a href="#fld-aut_group.orbits">orbits</a> : int list list
  }
  val <a href="#val-projectiveoverfield">projectiveOverField</a> : FiniteField.field -&gt; t
  val <a href="#val-affineoverfield">affineOverField</a> : FiniteField.field -&gt; t
  val <a href="#val-projective">projective</a> : int -&gt; t
  val <a href="#val-affine">affine</a> : int -&gt; t
  val <a href="#val-fromlines">fromLines</a> : plane_kind * int * point list list -&gt; t
  val <a href="#val-translationplane">translationPlane</a> : NearField.t -&gt; t
  val <a href="#val-hughesplane">hughesPlane</a> : int -&gt; t
  val <a href="#val-hallplane">hallPlane</a> : int -&gt; t
  val <a href="#val-projectiveclosure">projectiveClosure</a> : t -&gt; t
  val <a href="#val-affinerestriction">affineRestriction</a> : t * line -&gt; t
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-kind">kind</a> : t -&gt; plane_kind
  val <a href="#val-order">order</a> : t -&gt; int
  val <a href="#val-numpoints">numPoints</a> : t -&gt; int
  val <a href="#val-numlines">numLines</a> : t -&gt; int
  val <a href="#val-linepoints">linePoints</a> : t * line -&gt; point list
  val <a href="#val-pointlines">pointLines</a> : t * point -&gt; line list
  val <a href="#val-isincident">isIncident</a> : t * point * line -&gt; bool
  val <a href="#val-linethrough">lineThrough</a> : t * point * point -&gt; line
  val <a href="#val-intersectionpoint">intersectionPoint</a> : t * line * line -&gt; point option
  val <a href="#val-areparallel">areParallel</a> : t * line * line -&gt; bool
  val <a href="#val-parallelclass">parallelClass</a> : t * line -&gt; line list
  val <a href="#val-incidencematrix">incidenceMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-isdesarguesian">isDesarguesian</a> : t -&gt; bool
  val <a href="#val-issubplane">isSubplane</a> : t * point list -&gt; bool
  val <a href="#val-baersubplane">baerSubplane</a> : t -&gt; point list option
  val <a href="#val-isarc">isArc</a> : t * point list -&gt; bool
  val <a href="#val-isoval">isOval</a> : t * point list -&gt; bool
  val <a href="#val-ishyperoval">isHyperoval</a> : t * point list -&gt; bool
  val <a href="#val-isunital">isUnital</a> : t * point list -&gt; bool
  val <a href="#val-centralcollineations">centralCollineations</a> : t * point * line -&gt; Perm.t list
  val <a href="#val-collineationgroup">collineationGroup</a> : t -&gt; aut_group
  val <a href="#val-isisomorphic">isIsomorphic</a> : t * t -&gt; Perm.t option
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable finite projective or affine plane on 1-based points and lines.

### <a name="type-plane_kind"></a>`plane_kind`

```sml
datatype plane_kind =
    Projective
  | Affine
```

Kind of finite plane.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-projective"></a>`Projective` |  | Projective plane of order `q` (`q^2 + q + 1` points and lines). |
| <a name="con-affine"></a>`Affine` |  | Affine plane of order `q` (`q^2` points and `q^2 + q` lines). |

### <a name="type-point"></a>`point`

```sml
type point = int
```

1-based point index in `1..numPoints`.

### <a name="type-line"></a>`line`

```sml
type line = int
```

1-based line index in `1..numLines`.

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = {
  generators : Perm.t list,
  order : IntInf.int,
  orbits : int list list
}
```

Collineation group summary represented by right-action [`Perm.t`](../../algebra/sig/PERM.md#type-t) generators on points `1..v`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aut_group.generators"></a>`generators` | `Perm.t list` | Generating set of point collineations. |
| <a name="fld-aut_group.order"></a>`order` | `IntInf.int` | Exact collineation group order. |
| <a name="fld-aut_group.orbits"></a>`orbits` | `int list list` | Disjoint point orbits under the collineation group. |

## Construction

### <a name="val-projectiveoverfield"></a>`projectiveOverField`

```sml
val projectiveOverField : FiniteField.field -> t
```

`projectiveOverField f` constructs the Desarguesian projective plane `PG(2, f)` over finite field `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the plane size exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 H154 `FiniteProjectivePlane`.

### <a name="val-affineoverfield"></a>`affineOverField`

```sml
val affineOverField : FiniteField.field -> t
```

`affineOverField f` constructs the Desarguesian affine plane `AG(2, f)` over finite field `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the plane size exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 H154 `FiniteAffinePlane`.

### <a name="val-projective"></a>`projective`

```sml
val projective : int -> t
```

`projective q` constructs the Desarguesian projective plane `PG(2, q)` for prime power `q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not a prime power, or `Budget` if oversized.

**Equivalents** Magma V2.30 H154 `FiniteProjectivePlane`.

### <a name="val-affine"></a>`affine`

```sml
val affine : int -> t
```

`affine q` constructs the Desarguesian affine plane `AG(2, q)` for prime power `q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not a prime power, or `Budget` if oversized.

**Equivalents** Magma V2.30 H154 `FiniteAffinePlane`.

### <a name="val-fromlines"></a>`fromLines`

```sml
val fromLines : plane_kind * int * point list list -> t
```

`fromLines (k, numPts, lines)` builds and validates a finite plane of kind `k` from 1-based line point-lists.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if the incidence axioms for kind `k` fail.

**Equivalents** Magma V2.30 H154 `FiniteProjectivePlane`, `FiniteAffinePlane`.

### <a name="val-translationplane"></a>`translationPlane`

```sml
val translationPlane : NearField.t -> t
```

`translationPlane nf` constructs the affine translation plane coordinatized by finite right nearfield `nf`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the plane size exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 H154 `FiniteAffinePlane` over nearfields.

### <a name="val-hughesplane"></a>`hughesPlane`

```sml
val hughesPlane : int -> t
```

`hughesPlane q` constructs the non-Desarguesian Hughes projective plane of order `q^2` for odd prime power `q >= 3`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not an odd prime power `>= 3`, or `Budget` if oversized.

**Equivalents** Magma V2.30 H154 `HughesPlane`.

### <a name="val-hallplane"></a>`hallPlane`

```sml
val hallPlane : int -> t
```

`hallPlane q` constructs the non-Desarguesian Hall projective plane of order `q^2` for prime power `q >= 3`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not a prime power `>= 3`, or `Budget` if oversized.

**Equivalents** Magma V2.30 H154 `HallPlane`.

### <a name="val-projectiveclosure"></a>`projectiveClosure`

```sml
val projectiveClosure : t -> t
```

`projectiveClosure p` completes an affine plane `p` by adjoining its line at infinity.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is already projective.

**Equivalents** Magma V2.30 H154 `ProjectiveEmbedding`.

### <a name="val-affinerestriction"></a>`affineRestriction`

```sml
val affineRestriction : t * line -> t
```

`affineRestriction (p, l)` deletes line `l` and all its points from projective plane `p` to form an affine plane.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not projective or `l` is out of range.

**Equivalents** Magma V2.30 H154 `AffinePlane`.

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual p` returns the dual projective plane obtained by swapping points and lines.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not projective.

**Equivalents** Magma V2.30 H154 `Dual`.

## Inspection and incidence

### <a name="val-kind"></a>`kind`

```sml
val kind : t -> plane_kind
```

`kind p` returns whether `p` is [`Projective`](#con-projective) or [`Affine`](#con-affine).

### <a name="val-order"></a>`order`

```sml
val order : t -> int
```

`order p` returns the order `q` of plane `p`.

**Equivalents** Magma V2.30 H154 `Order`.

### <a name="val-numpoints"></a>`numPoints`

```sml
val numPoints : t -> int
```

`numPoints p` returns the total number of points of `p`.

**Equivalents** Magma V2.30 H154 `NumberOfPoints`.

### <a name="val-numlines"></a>`numLines`

```sml
val numLines : t -> int
```

`numLines p` returns the total number of lines of `p`.

**Equivalents** Magma V2.30 H154 `NumberOfLines`.

### <a name="val-linepoints"></a>`linePoints`

```sml
val linePoints : t * line -> point list
```

`linePoints (p, l)` returns the sorted list of points incident with line `l`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is outside `1..numLines p`.

**Equivalents** Magma V2.30 H154 `Support`.

### <a name="val-pointlines"></a>`pointLines`

```sml
val pointLines : t * point -> line list
```

`pointLines (p, pt)` returns the sorted list of lines passing through point `pt`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` is outside `1..numPoints p`.

**Equivalents** Magma V2.30 H154 `Pencil`.

### <a name="val-isincident"></a>`isIncident`

```sml
val isIncident : t * point * line -> bool
```

`isIncident (p, pt, l)` tests whether point `pt` lies on line `l`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` or `l` is out of range.

### <a name="val-linethrough"></a>`lineThrough`

```sml
val lineThrough : t * point * point -> line
```

`lineThrough (p, pt1, pt2)` returns the unique line joining distinct points `pt1` and `pt2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt1 = pt2` or either point is out of range.

**Equivalents** Magma V2.30 H154 `Line`.

### <a name="val-intersectionpoint"></a>`intersectionPoint`

```sml
val intersectionPoint : t * line * line -> point option
```

`intersectionPoint (p, l1, l2)` returns `SOME pt` if distinct lines `l1` and `l2` meet at `pt`, or `NONE` if parallel.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l1 = l2` or either line is out of range.

**Equivalents** Magma V2.30 H154 `meet`.

### <a name="val-areparallel"></a>`areParallel`

```sml
val areParallel : t * line * line -> bool
```

`areParallel (p, l1, l2)` tests whether lines `l1` and `l2` are equal or disjoint in affine plane `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l1` or `l2` is out of range.

**Equivalents** Magma V2.30 H154 `IsParallel`.

### <a name="val-parallelclass"></a>`parallelClass`

```sml
val parallelClass : t * line -> line list
```

`parallelClass (p, l)` returns all lines parallel to `l` (including `l`) in affine plane `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not affine or `l` is out of range.

**Equivalents** Magma V2.30 H154 `ParallelClass`.

### <a name="val-incidencematrix"></a>`incidenceMatrix`

```sml
val incidenceMatrix : t -> IntMat.t
```

`incidenceMatrix p` returns the [`numPoints`](#val-numpoints)\-by-[`numLines`](#val-numlines) 0-1 point-line incidence matrix of `p`.

**Equivalents** Magma V2.30 H154 `IncidenceMatrix`.

### <a name="val-isdesarguesian"></a>`isDesarguesian`

```sml
val isDesarguesian : t -> bool
```

`isDesarguesian p` tests whether Desargues' configuration theorem holds in `p`.

**Equivalents** Magma V2.30 H154 `IsDesarguesian`.

## Subplanes, arcs, ovals, and unitals

### <a name="val-issubplane"></a>`isSubplane`

```sml
val isSubplane : t * point list -> bool
```

`isSubplane (p, pts)` tests whether point subset `pts` induces a non-degenerate subplane of `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any point in `pts` is out of range.

**Equivalents** Magma V2.30 H154 `Subplane`.

### <a name="val-baersubplane"></a>`baerSubplane`

```sml
val baerSubplane : t -> point list option
```

`baerSubplane p` finds a Baer subplane of order `sqrt(q)` inside projective plane `p`, or `NONE` if none exists.

**Equivalents** Magma V2.30 H154 `BaerSubplane`.

### <a name="val-isarc"></a>`isArc`

```sml
val isArc : t * point list -> bool
```

`isArc (p, pts)` tests whether no three points of `pts` are collinear in `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any point in `pts` is out of range.

**Equivalents** Magma V2.30 H154 `IsArc`.

### <a name="val-isoval"></a>`isOval`

```sml
val isOval : t * point list -> bool
```

`isOval (p, pts)` tests whether `pts` is a `(q + 1)`\-arc (oval) in plane `p` of order `q`.

**Equivalents** Magma V2.30 H154 `IsOval`.

### <a name="val-ishyperoval"></a>`isHyperoval`

```sml
val isHyperoval : t * point list -> bool
```

`isHyperoval (p, pts)` tests whether `pts` is a `(q + 2)`\-arc (hyperoval) in even-order projective plane `p`.

**Equivalents** Magma V2.30 H154 `IsHyperoval`.

### <a name="val-isunital"></a>`isUnital`

```sml
val isUnital : t * point list -> bool
```

`isUnital (p, pts)` tests whether `pts` is a unital of size `q * sqrt(q) + 1` in projective plane `p` of square order `q`.

**Equivalents** Magma V2.30 H154 `IsUnital`.

## Collineations and isomorphism

### <a name="val-centralcollineations"></a>`centralCollineations`

```sml
val centralCollineations : t * point * line -> Perm.t list
```

`centralCollineations (p, center, axis)` lists all central collineations with center `center` and axis `axis`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not projective or `center`/`axis` is out of range.

**Equivalents** Magma V2.30 H154 `CentralCollineations`.

### <a name="val-collineationgroup"></a>`collineationGroup`

```sml
val collineationGroup : t -> aut_group
```

`collineationGroup p` computes the full point collineation group of `p`.

**Equivalents** Magma V2.30 H154 `CollineationGroup`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : t * t -> Perm.t option
```

`isIsomorphic (p1, p2)` returns `SOME perm` giving a point isomorphism from `p1` to `p2`, or `NONE`.

**Equivalents** Magma V2.30 H154 `IsIsomorphic`.

---

<sub>Generated by runedoc from lib/math/polytope/finite\_plane\_sig.sml; do not edit.</sub>
