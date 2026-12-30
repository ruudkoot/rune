# signature POLYHEDRON

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; **POLYHEDRON**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/math/polytope/polyhedron\_sig.sml](../../../../../lib/math/polytope/polyhedron_sig.sml) |

## Synopsis

```sml
signature POLYHEDRON
structure Polyhedron :> POLYHEDRON
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Polyhedron`](../str/Polyhedron.md) | Polyhedron: general unbounded convex polyhedra in `Q^d`. | [lib/math/polytope/polyhedron.sml](../../../../../lib/math/polytope/polyhedron.sml) |

General (possibly unbounded or empty) rational convex polyhedra
`P = conv(V) + cone(R) + span(L) = {x in Q^d : A*x >= b, E*x = e}`
backed by homogenized [`Cone`](../str/Cone.md) double description and [`RationalSimplex`](../../../simplex/str/RationalSimplex.md)
Fourier-Motzkin projection.

**Equivalents** Magma V2.30 H156 [`Polyhedron`](../str/Polyhedron.md), `PolyhedronWithInequalities`,
`HalfspaceToPolyhedron`, `Vertices`, `Rays`, `InfinitePart`, `IsBounded`,
`IsEmpty`, `MinkowskiSum`, `meet`, `Projection`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Inspection](#inspection) &middot;
[Membership, operations, projection, and integer points](#membership-operations-projection-and-integer-points)

## Interface

<pre>
signature POLYHEDRON =
sig
  eqtype <a href="#type-t">t</a>
  type <a href="#type-halfspace">halfspace</a> = Polytope.halfspace
  type <a href="#type-hyperplane">hyperplane</a> = Polytope.hyperplane
  type <a href="#type-affine_hull">affine_hull</a> = {
    <a href="#fld-affine_hull.point">point</a> : Rational.t vector,
    <a href="#fld-affine_hull.basis">basis</a> : IntInf.int vector list,
    <a href="#fld-affine_hull.equations">equations</a> : hyperplane list
  }
  val <a href="#val-empty">empty</a> : int -&gt; t
  val <a href="#val-universe">universe</a> : int -&gt; t
  val <a href="#val-halfspace">halfspace</a> : halfspace -&gt; t
  val <a href="#val-fromvrep">fromVRep</a> : {<a href="#fld-fromvrep.ambientdim">ambientDim</a> : int, <a href="#fld-fromvrep.vertices">vertices</a> : Rational.t vector list,
                  <a href="#fld-fromvrep.rays">rays</a> : Rational.t vector list, <a href="#fld-fromvrep.lineality">lineality</a> : Rational.t vector list} -&gt; t
  val <a href="#val-fromvrepwithbudget">fromVRepWithBudget</a> :
    PolytopeBudget.t -&gt;
    {<a href="#fld-fromvrepwithbudget.ambientdim">ambientDim</a> : int, <a href="#fld-fromvrepwithbudget.vertices">vertices</a> : Rational.t vector list,
     <a href="#fld-fromvrepwithbudget.rays">rays</a> : Rational.t vector list, <a href="#fld-fromvrepwithbudget.lineality">lineality</a> : Rational.t vector list} -&gt; t
  val <a href="#val-fromhrep">fromHRep</a> : {<a href="#fld-fromhrep.ambientdim">ambientDim</a> : int, <a href="#fld-fromhrep.inequalities">inequalities</a> : halfspace list, <a href="#fld-fromhrep.equations">equations</a> : hyperplane list} -&gt; t
  val <a href="#val-fromhrepwithbudget">fromHRepWithBudget</a> :
    PolytopeBudget.t -&gt; {<a href="#fld-fromhrepwithbudget.ambientdim">ambientDim</a> : int, <a href="#fld-fromhrepwithbudget.inequalities">inequalities</a> : halfspace list, <a href="#fld-fromhrepwithbudget.equations">equations</a> : hyperplane list} -&gt; t
  val <a href="#val-frompolytope">fromPolytope</a> : Polytope.t -&gt; t
  val <a href="#val-fromcone">fromCone</a> : Cone.t -&gt; t
  val <a href="#val-ambientdim">ambientDim</a> : t -&gt; int
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-isbounded">isBounded</a> : t -&gt; bool
  val <a href="#val-isfulldimensional">isFullDimensional</a> : t -&gt; bool
  val <a href="#val-vertices">vertices</a> : t -&gt; Rational.t vector list
  val <a href="#val-rays">rays</a> : t -&gt; IntInf.int vector list
  val <a href="#val-lineality">lineality</a> : t -&gt; IntInf.int vector list
  val <a href="#val-recessioncone">recessionCone</a> : t -&gt; Cone.t
  val <a href="#val-inequalities">inequalities</a> : t -&gt; halfspace list
  val <a href="#val-equations">equations</a> : t -&gt; hyperplane list
  val <a href="#val-affinehull">affineHull</a> : t -&gt; affine_hull option
  val <a href="#val-topolytopeopt">toPolytopeOpt</a> : t -&gt; Polytope.t option
  val <a href="#val-contains">contains</a> : t * Rational.t vector -&gt; bool
  val <a href="#val-intersection">intersection</a> : t * t -&gt; t
  val <a href="#val-intersectionwithbudget">intersectionWithBudget</a> : PolytopeBudget.t -&gt; t * t -&gt; t
  val <a href="#val-minkowskisum">minkowskiSum</a> : t * t -&gt; t
  val <a href="#val-minkowskisumwithbudget">minkowskiSumWithBudget</a> : PolytopeBudget.t -&gt; t * t -&gt; t
  val <a href="#val-projection">projection</a> : t * int list -&gt; t
  val <a href="#val-projectfouriermotzkin">projectFourierMotzkin</a> : t * int list -&gt; t
  val <a href="#val-integerpointsbounded">integerPointsBounded</a> : t -&gt; IntInf.int vector list
  val <a href="#val-integerpointsboundedwithbudget">integerPointsBoundedWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; IntInf.int vector list
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable rational convex polyhedron in `Q^d` (possibly empty or unbounded).

### <a name="type-halfspace"></a>`halfspace`

```sml
type halfspace = Polytope.halfspace
```

Closed halfspace `{x in Q^d : normal . x >= bound}`.

### <a name="type-hyperplane"></a>`hyperplane`

```sml
type hyperplane = Polytope.hyperplane
```

Affine hyperplane `{x in Q^d : normal . x = rhs}`.

### <a name="type-affine_hull"></a>`affine_hull`

```sml
type affine_hull = {
  point : Rational.t vector,
  basis : IntInf.int vector list,
  equations : hyperplane list
}
```

Explicit affine hull `point + span(basis) = {x : equations hold}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-affine_hull.point"></a>`point` | `Rational.t vector` | One point lying in the affine hull. |
| <a name="fld-affine_hull.basis"></a>`basis` | `IntInf.int vector list` | Primitive basis of the parallel direction subspace. |
| <a name="fld-affine_hull.equations"></a>`equations` | `hyperplane list` | Canonical defining equations of the affine hull. |

## Construction

### <a name="val-empty"></a>`empty`

```sml
val empty : int -> t
```

`empty d` returns the empty polyhedron in `Q^d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`.

### <a name="val-universe"></a>`universe`

```sml
val universe : int -> t
```

`universe d` returns the entire ambient space `Q^d` as a polyhedron.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`.

### <a name="val-halfspace"></a>`halfspace`

```sml
val halfspace : halfspace -> t
```

`halfspace h` builds the single closed halfspace `{x : #normal h . x >= #bound h}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `#normal h` is empty with inconsistent bound.

**Equivalents** Magma V2.30 H156 `HalfspaceToPolyhedron`.

### <a name="val-fromvrep"></a>`fromVRep`

```sml
val fromVRep : {ambientDim : int, vertices : Rational.t vector list,
                rays : Rational.t vector list, lineality : Rational.t vector list} -> t
```

`fromVRep {ambientDim, vertices, rays, lineality}` constructs `conv(vertices) + cone(rays) + span(lineality)` in `Q^ambientDim`.

Returns the empty polyhedron when `vertices = []`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 [`Polyhedron`](../str/Polyhedron.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromvrep.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-fromvrep.vertices"></a>`vertices` | `Rational.t vector list` |  |
| <a name="fld-fromvrep.rays"></a>`rays` | `Rational.t vector list` |  |
| <a name="fld-fromvrep.lineality"></a>`lineality` | `Rational.t vector list` |  |

### <a name="val-fromvrepwithbudget"></a>`fromVRepWithBudget`

```sml
val fromVRepWithBudget :
  PolytopeBudget.t ->
  {ambientDim : int, vertices : Rational.t vector list,
   rays : Rational.t vector list, lineality : Rational.t vector list} -> t
```

`fromVRepWithBudget budget args` constructs `conv(V) + cone(R) + span(L)` under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromvrepwithbudget.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-fromvrepwithbudget.vertices"></a>`vertices` | `Rational.t vector list` |  |
| <a name="fld-fromvrepwithbudget.rays"></a>`rays` | `Rational.t vector list` |  |
| <a name="fld-fromvrepwithbudget.lineality"></a>`lineality` | `Rational.t vector list` |  |

### <a name="val-fromhrep"></a>`fromHRep`

```sml
val fromHRep : {ambientDim : int, inequalities : halfspace list, equations : hyperplane list} -> t
```

`fromHRep {ambientDim, inequalities, equations}` constructs `{x in Q^ambientDim : a . x >= b, e . x = rhs}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 `PolyhedronWithInequalities`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromhrep.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-fromhrep.inequalities"></a>`inequalities` | `halfspace list` |  |
| <a name="fld-fromhrep.equations"></a>`equations` | `hyperplane list` |  |

### <a name="val-fromhrepwithbudget"></a>`fromHRepWithBudget`

```sml
val fromHRepWithBudget :
  PolytopeBudget.t -> {ambientDim : int, inequalities : halfspace list, equations : hyperplane list} -> t
```

`fromHRepWithBudget budget args` constructs a polyhedron from halfspaces and equations under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromhrepwithbudget.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-fromhrepwithbudget.inequalities"></a>`inequalities` | `halfspace list` |  |
| <a name="fld-fromhrepwithbudget.equations"></a>`equations` | `hyperplane list` |  |

### <a name="val-frompolytope"></a>`fromPolytope`

```sml
val fromPolytope : Polytope.t -> t
```

`fromPolytope p` embeds bounded polytope `p` as a polyhedron.

### <a name="val-fromcone"></a>`fromCone`

```sml
val fromCone : Cone.t -> t
```

`fromCone c` embeds polyhedral cone `c` (with vertex at origin) as a polyhedron.

## Inspection

### <a name="val-ambientdim"></a>`ambientDim`

```sml
val ambientDim : t -> int
```

`ambientDim p` returns the ambient space dimension `d`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension p` returns the affine dimension of `p` (`~1` when empty).

**Equivalents** Magma V2.30 H156 `Dimension`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty p` returns `true` iff `p` has no points.

**Equivalents** Magma V2.30 H156 `IsEmpty`.

### <a name="val-isbounded"></a>`isBounded`

```sml
val isBounded : t -> bool
```

`isBounded p` returns `true` iff `p` is empty or has trivial recession cone (`rays = []` and `lineality = []`).

**Equivalents** Magma V2.30 H156 `IsBounded`, `IsPolytope`.

### <a name="val-isfulldimensional"></a>`isFullDimensional`

```sml
val isFullDimensional : t -> bool
```

`isFullDimensional p` returns `true` iff `dimension p = ambientDim p`.

### <a name="val-vertices"></a>`vertices`

```sml
val vertices : t -> Rational.t vector list
```

`vertices p` returns minimal extreme vertices of `p` (canonicalized modulo `lineality p`).

**Equivalents** Magma V2.30 H156 `Vertices`.

### <a name="val-rays"></a>`rays`

```sml
val rays : t -> IntInf.int vector list
```

`rays p` returns minimal primitive extreme recession rays of `p` (modulo `lineality p`).

**Equivalents** Magma V2.30 H156 `Rays`.

### <a name="val-lineality"></a>`lineality`

```sml
val lineality : t -> IntInf.int vector list
```

`lineality p` returns a canonical primitive basis of the lineality space of `p`.

**Equivalents** Magma V2.30 H156 `LinearSpace`.

### <a name="val-recessioncone"></a>`recessionCone`

```sml
val recessionCone : t -> Cone.t
```

`recessionCone p` returns the recession (tail) cone `cone(rays p) + span(lineality p)`.

**Equivalents** Magma V2.30 H156 `InfinitePart`.

### <a name="val-inequalities"></a>`inequalities`

```sml
val inequalities : t -> halfspace list
```

`inequalities p` returns the minimal canonical facet inequalities `normal . x >= bound` of `p`.

**Equivalents** Magma V2.30 H156 `Inequalities`.

### <a name="val-equations"></a>`equations`

```sml
val equations : t -> hyperplane list
```

`equations p` returns a canonical basis of affine hull equations `normal . x = rhs` of `p`.

**Equivalents** Magma V2.30 H156 `Equations`.

### <a name="val-affinehull"></a>`affineHull`

```sml
val affineHull : t -> affine_hull option
```

`affineHull p` returns `SOME hull` describing the minimal affine subspace containing `p`, or `NONE` if empty.

### <a name="val-topolytopeopt"></a>`toPolytopeOpt`

```sml
val toPolytopeOpt : t -> Polytope.t option
```

`toPolytopeOpt p` returns `SOME poly` when `p` is bounded, or `NONE` when unbounded.

## Membership, operations, projection, and integer points

### <a name="val-contains"></a>`contains`

```sml
val contains : t * Rational.t vector -> bool
```

`contains (p, x)` returns `true` iff rational point `x` lies in `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length x <> ambientDim p`.

**Equivalents** Magma V2.30 H156 `in`.

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : t * t -> t
```

`intersection (p1, p2)` computes `p1 cap p2` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if ambient dimensions differ, or `Budget`.

**Equivalents** Magma V2.30 H156 `meet`.

### <a name="val-intersectionwithbudget"></a>`intersectionWithBudget`

```sml
val intersectionWithBudget : PolytopeBudget.t -> t * t -> t
```

`intersectionWithBudget budget (p1, p2)` computes `p1 cap p2` under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `Budget`.

### <a name="val-minkowskisum"></a>`minkowskiSum`

```sml
val minkowskiSum : t * t -> t
```

`minkowskiSum (p1, p2)` computes the Minkowski sum `p1 + p2` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if ambient dimensions differ, or `Budget`.

**Equivalents** Magma V2.30 H156 `+`, `MinkowskiSum`.

### <a name="val-minkowskisumwithbudget"></a>`minkowskiSumWithBudget`

```sml
val minkowskiSumWithBudget : PolytopeBudget.t -> t * t -> t
```

`minkowskiSumWithBudget budget (p1, p2)` computes `p1 + p2` under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `Budget`.

### <a name="val-projection"></a>`projection`

```sml
val projection : t * int list -> t
```

`projection (p, keepCoords)` computes the orthogonal coordinate projection of `p` onto 0-based coordinates `keepCoords`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any coordinate is out of range or duplicated, or `Budget`.

**Equivalents** Magma V2.30 H156 `Projection`.

### <a name="val-projectfouriermotzkin"></a>`projectFourierMotzkin`

```sml
val projectFourierMotzkin : t * int list -> t
```

`projectFourierMotzkin (p, keepCoords)` projects `p` onto `keepCoords` via [`RationalSimplex.project`](../../../simplex/sig/SIMPLEX.md#val-project) Fourier-Motzkin elimination.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any coordinate is out of range or duplicated, or `Budget`.

### <a name="val-integerpointsbounded"></a>`integerPointsBounded`

```sml
val integerPointsBounded : t -> IntInf.int vector list
```

`integerPointsBounded p` enumerates all integer points `p cap Z^d` of bounded polyhedron `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is unbounded, or `Budget` if count exceeds [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

### <a name="val-integerpointsboundedwithbudget"></a>`integerPointsBoundedWithBudget`

```sml
val integerPointsBoundedWithBudget : PolytopeBudget.t -> t -> IntInf.int vector list
```

`integerPointsBoundedWithBudget budget p` enumerates integer points of bounded polyhedron `p` under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is unbounded, or `Budget`.

---

<sub>Generated by runedoc from lib/math/polytope/polyhedron\_sig.sml; do not edit.</sub>
