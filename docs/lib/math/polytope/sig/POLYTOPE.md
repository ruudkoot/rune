# signature POLYTOPE

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; **POLYTOPE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 73 of 73 entries documented |
| Tests | not listed |
| Source | [lib/math/polytope/polytope\_sig.sml](../../../../../lib/math/polytope/polytope_sig.sml) |

## Synopsis

```sml
signature POLYTOPE
structure Polytope :> POLYTOPE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Polytope`](../str/Polytope.md) | Polytope: exact rational and lattice convex polytopes. | [lib/math/polytope/polytope.sml](../../../../../lib/math/polytope/polytope.sml) |

Exact rational and lattice convex polytopes in `Q^d` via homogenization into
[`Cone`](../str/Cone.md), with dual vertex/halfspace conversion, face lattices, polar duals,
triangulations, volumes, lattice-point enumeration, Ehrhart polynomials,
`h*`\-vectors, and all 16 two-dimensional reflexive polygons.

**Equivalents** Magma V2.30 H156 [`Polytope`](../str/Polytope.md), `PolyhedronWithInequalities`,
`Vertices`, `Facets`, `Inequalities`, `Equations`, `Dimension`, [`fVector`](#val-fvector),
`Faces`, `IsSimplicial`, `IsSimple`, `IsSmooth`, `IsReflexive`,
`IsCanonical`, `IsTerminal`, `Polar`, `Dual`, `MinkowskiSum`, `meet`,
`Triangulation`, `Volume`, `Points`, `InteriorPoints`, `BoundaryPoints`,
`EhrhartPolynomial`, `EhrhartDeltaVector`, `EhrhartSeries`,
`ReflexivePolytopes`, `Simplex`, `CrossPolytope`, `Hypercube`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Standard constructors and reflexive tables](#standard-constructors-and-reflexive-tables) &middot;
[Representation and inspection](#representation-and-inspection) &middot;
[Structural and toric predicates](#structural-and-toric-predicates) &middot;
[Operations and membership](#operations-and-membership) &middot;
[Triangulation, volume, lattice points, and Ehrhart theory](#triangulation-volume-lattice-points-and-ehrhart-theory)

## Interface

<pre>
signature POLYTOPE =
sig
  eqtype <a href="#type-t">t</a>
  type <a href="#type-halfspace">halfspace</a> = {
    <a href="#fld-halfspace.normal">normal</a> : Rational.t vector,
    <a href="#fld-halfspace.bound">bound</a> : Rational.t
  }
  type <a href="#type-hyperplane">hyperplane</a> = {
    <a href="#fld-hyperplane.normal">normal</a> : Rational.t vector,
    <a href="#fld-hyperplane.rhs">rhs</a> : Rational.t
  }
  type <a href="#type-face">face</a> = {
    <a href="#fld-face.dimension">dimension</a> : int,
    <a href="#fld-face.vertexindices">vertexIndices</a> : int list,
    <a href="#fld-face.facetindices">facetIndices</a> : int list
  }
  type <a href="#type-face_lattice">face_lattice</a> = {
    <a href="#fld-face_lattice.levels">levels</a> : face list vector
  }
  type <a href="#type-ehrhart_series">ehrhart_series</a> = {
    <a href="#fld-ehrhart_series.numerator">numerator</a> : IntInf.int vector,
    <a href="#fld-ehrhart_series.denominatorpower">denominatorPower</a> : int
  }
  type <a href="#type-polytope_hook">polytope_hook</a> = int * int -&gt; IntInf.int vector vector option
  val <a href="#val-empty">empty</a> : int -&gt; t
  val <a href="#val-fromvertices">fromVertices</a> : int * Rational.t vector list -&gt; t
  val <a href="#val-fromverticeswithbudget">fromVerticesWithBudget</a> : PolytopeBudget.t -&gt; int * Rational.t vector list -&gt; t
  val <a href="#val-fromintvertices">fromIntVertices</a> : int * IntInf.int vector list -&gt; t
  val <a href="#val-fromintverticeswithbudget">fromIntVerticesWithBudget</a> : PolytopeBudget.t -&gt; int * IntInf.int vector list -&gt; t
  val <a href="#val-convexhull">convexHull</a> : int * Rational.t vector list -&gt; t
  val <a href="#val-fromhalfspaces">fromHalfspaces</a> : {<a href="#fld-fromhalfspaces.ambientdim">ambientDim</a> : int, <a href="#fld-fromhalfspaces.inequalities">inequalities</a> : halfspace list, <a href="#fld-fromhalfspaces.equations">equations</a> : hyperplane list} -&gt; t
  val <a href="#val-fromhalfspaceswithbudget">fromHalfspacesWithBudget</a> :
    PolytopeBudget.t -&gt; {<a href="#fld-fromhalfspaceswithbudget.ambientdim">ambientDim</a> : int, <a href="#fld-fromhalfspaceswithbudget.inequalities">inequalities</a> : halfspace list, <a href="#fld-fromhalfspaceswithbudget.equations">equations</a> : hyperplane list} -&gt; t
  val <a href="#val-fromhook">fromHook</a> : polytope_hook -&gt; int * int -&gt; t option
  val <a href="#val-simplex">simplex</a> : int -&gt; t
  val <a href="#val-crosspolytope">crossPolytope</a> : int -&gt; t
  val <a href="#val-hypercube">hypercube</a> : int -&gt; t
  val <a href="#val-centeredcube">centeredCube</a> : int -&gt; t
  val <a href="#val-permutohedron">permutohedron</a> : int -&gt; t
  val <a href="#val-cyclicpolytope">cyclicPolytope</a> : int * int -&gt; t
  val <a href="#val-reflexivepolygon">reflexivePolygon</a> : int -&gt; t
  val <a href="#val-reflexivepolytope3d">reflexivePolytope3D</a> : int -&gt; t
  val <a href="#val-ambientdim">ambientDim</a> : t -&gt; int
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-isfulldimensional">isFullDimensional</a> : t -&gt; bool
  val <a href="#val-vertices">vertices</a> : t -&gt; Rational.t vector list
  val <a href="#val-inequalities">inequalities</a> : t -&gt; halfspace list
  val <a href="#val-equations">equations</a> : t -&gt; hyperplane list
  val <a href="#val-facets">facets</a> : t -&gt; face list
  val <a href="#val-facelattice">faceLattice</a> : t -&gt; face_lattice
  val <a href="#val-facelatticewithbudget">faceLatticeWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; face_lattice
  val <a href="#val-faces">faces</a> : t * int -&gt; face list
  val <a href="#val-fvector">fVector</a> : t -&gt; int list
  val <a href="#val-issimplicial">isSimplicial</a> : t -&gt; bool
  val <a href="#val-issimple">isSimple</a> : t -&gt; bool
  val <a href="#val-islatticepolytope">isLatticePolytope</a> : t -&gt; bool
  val <a href="#val-issmooth">isSmooth</a> : t -&gt; bool
  val <a href="#val-isreflexive">isReflexive</a> : t -&gt; bool
  val <a href="#val-iscanonical">isCanonical</a> : t -&gt; bool
  val <a href="#val-isterminal">isTerminal</a> : t -&gt; bool
  val <a href="#val-contains">contains</a> : t * Rational.t vector -&gt; bool
  val <a href="#val-interiorcontains">interiorContains</a> : t * Rational.t vector -&gt; bool
  val <a href="#val-polar">polar</a> : t -&gt; t
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-translate">translate</a> : t * Rational.t vector -&gt; t
  val <a href="#val-dilate">dilate</a> : t * Rational.t -&gt; t
  val <a href="#val-minkowskisum">minkowskiSum</a> : t * t -&gt; t
  val <a href="#val-minkowskisumwithbudget">minkowskiSumWithBudget</a> : PolytopeBudget.t -&gt; t * t -&gt; t
  val <a href="#val-intersection">intersection</a> : t * t -&gt; t
  val <a href="#val-intersectionwithbudget">intersectionWithBudget</a> : PolytopeBudget.t -&gt; t * t -&gt; t
  val <a href="#val-normalfan">normalFan</a> : t -&gt; Cone.fan
  val <a href="#val-triangulation">triangulation</a> : t -&gt; int list list
  val <a href="#val-triangulationwithbudget">triangulationWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; int list list
  val <a href="#val-regulartriangulation">regularTriangulation</a> : t * Rational.t vector -&gt; int list list
  val <a href="#val-volume">volume</a> : t -&gt; Rational.t
  val <a href="#val-normalizedvolume">normalizedVolume</a> : t -&gt; Rational.t
  val <a href="#val-points">points</a> : t -&gt; IntInf.int vector list
  val <a href="#val-pointswithbudget">pointsWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; IntInf.int vector list
  val <a href="#val-interiorpoints">interiorPoints</a> : t -&gt; IntInf.int vector list
  val <a href="#val-interiorpointswithbudget">interiorPointsWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; IntInf.int vector list
  val <a href="#val-boundarypoints">boundaryPoints</a> : t -&gt; IntInf.int vector list
  val <a href="#val-boundarypointswithbudget">boundaryPointsWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; IntInf.int vector list
  val <a href="#val-countdilate">countDilate</a> : t * IntInf.int -&gt; IntInf.int
  val <a href="#val-ehrhartpolynomial">ehrhartPolynomial</a> : t -&gt; Rational.t vector
  val <a href="#val-ehrhartpolynomialwithbudget">ehrhartPolynomialWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; Rational.t vector
  val <a href="#val-evalehrhart">evalEhrhart</a> : Rational.t vector * IntInf.int -&gt; Rational.t
  val <a href="#val-hstarvector">hStarVector</a> : t -&gt; IntInf.int vector
  val <a href="#val-hstarvectorwithbudget">hStarVectorWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; IntInf.int vector
  val <a href="#val-ehrhartseries">ehrhartSeries</a> : t -&gt; ehrhart_series
  val <a href="#val-ehrhartserieswithbudget">ehrhartSeriesWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; ehrhart_series
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable convex polytope in `Q^d` (possibly empty) in canonical dual `V`/`H` form.

### <a name="type-halfspace"></a>`halfspace`

```sml
type halfspace = {
  normal : Rational.t vector,
  bound : Rational.t
}
```

Closed linear halfspace `{x in Q^d : normal . x >= bound}` (Magma H156 inward-normal convention).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halfspace.normal"></a>`normal` | `Rational.t vector` | Inward normal vector `a` in `Q^d`. |
| <a name="fld-halfspace.bound"></a>`bound` | `Rational.t` | Lower bound `b` in `a . x >= b`. |

### <a name="type-hyperplane"></a>`hyperplane`

```sml
type hyperplane = {
  normal : Rational.t vector,
  rhs : Rational.t
}
```

Affine hyperplane `{x in Q^d : normal . x = rhs}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hyperplane.normal"></a>`normal` | `Rational.t vector` | Normal vector `a` in `Q^d`. |
| <a name="fld-hyperplane.rhs"></a>`rhs` | `Rational.t` | Constant `b` in `a . x = b`. |

### <a name="type-face"></a>`face`

```sml
type face = {
  dimension : int,
  vertexIndices : int list,
  facetIndices : int list
}
```

Face of a polytope given by its dimension, vertex indices, and active facet indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-face.dimension"></a>`dimension` | `int` | Face dimension (`~1` for empty face up to `dim P`). |
| <a name="fld-face.vertexindices"></a>`vertexIndices` | `int list` | Sorted 0-based indices into `vertices p` belonging to this face. |
| <a name="fld-face.facetindices"></a>`facetIndices` | `int list` | Sorted 0-based indices into `inequalities p` tight on this face. |

### <a name="type-face_lattice"></a>`face_lattice`

```sml
type face_lattice = {
  levels : face list vector
}
```

Graded face lattice indexed from dimension `~1` (level `0`) to `dim P` (level `dim P + 1`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-face_lattice.levels"></a>`levels` | `face list vector` | Entry `k` holds all faces of dimension `k - 1`. |

### <a name="type-ehrhart_series"></a>`ehrhart_series`

```sml
type ehrhart_series = {
  numerator : IntInf.int vector,
  denominatorPower : int
}
```

Rational Ehrhart generating series `(sum h*_i z^i) / (1 - z)^denominatorPower`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ehrhart_series.numerator"></a>`numerator` | `IntInf.int vector` | Ascending `h*`\-vector coefficients `[h*_0, ..., h*_d]`. |
| <a name="fld-ehrhart_series.denominatorpower"></a>`denominatorPower` | `int` | Exponent `d + 1` of `(1 - z)` in the denominator. |

### <a name="type-polytope_hook"></a>`polytope_hook`

```sml
type polytope_hook = int * int -> IntInf.int vector vector option
```

Pure external polytope table hook mapping `(dim, id)` to integer vertex rows (matches `lib/math/data` hook type).

## Construction

### <a name="val-empty"></a>`empty`

```sml
val empty : int -> t
```

`empty d` returns the empty polytope in `Q^d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`.

### <a name="val-fromvertices"></a>`fromVertices`

```sml
val fromVertices : int * Rational.t vector list -> t
```

`fromVertices (d, pts)` constructs `conv(pts)` in `Q^d` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`, `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 [`Polytope`](../str/Polytope.md).

### <a name="val-fromverticeswithbudget"></a>`fromVerticesWithBudget`

```sml
val fromVerticesWithBudget : PolytopeBudget.t -> int * Rational.t vector list -> t
```

`fromVerticesWithBudget budget (d, pts)` constructs `conv(pts)` in `Q^d` under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

### <a name="val-fromintvertices"></a>`fromIntVertices`

```sml
val fromIntVertices : int * IntInf.int vector list -> t
```

`fromIntVertices (d, pts)` constructs the lattice polytope `conv(pts)` in `Q^d` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 [`Polytope`](../str/Polytope.md).

### <a name="val-fromintverticeswithbudget"></a>`fromIntVerticesWithBudget`

```sml
val fromIntVerticesWithBudget : PolytopeBudget.t -> int * IntInf.int vector list -> t
```

`fromIntVerticesWithBudget budget (d, pts)` constructs `conv(pts)` in `Q^d` under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

### <a name="val-convexhull"></a>`convexHull`

```sml
val convexHull : int * Rational.t vector list -> t
```

`convexHull (d, pts)` returns the convex hull of rational points `pts` in `Q^d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 [`Polytope`](../str/Polytope.md).

### <a name="val-fromhalfspaces"></a>`fromHalfspaces`

```sml
val fromHalfspaces : {ambientDim : int, inequalities : halfspace list, equations : hyperplane list} -> t
```

`fromHalfspaces {ambientDim, inequalities, equations}` builds the bounded polytope `{x : a . x >= b, e . x = rhs}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ambientDim < 0` or the defined polyhedron is unbounded, `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 `PolyhedronWithInequalities`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromhalfspaces.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-fromhalfspaces.inequalities"></a>`inequalities` | `halfspace list` |  |
| <a name="fld-fromhalfspaces.equations"></a>`equations` | `hyperplane list` |  |

### <a name="val-fromhalfspaceswithbudget"></a>`fromHalfspacesWithBudget`

```sml
val fromHalfspacesWithBudget :
  PolytopeBudget.t -> {ambientDim : int, inequalities : halfspace list, equations : hyperplane list} -> t
```

`fromHalfspacesWithBudget budget {ambientDim, inequalities, equations}` builds a bounded polytope under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromhalfspaceswithbudget.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-fromhalfspaceswithbudget.inequalities"></a>`inequalities` | `halfspace list` |  |
| <a name="fld-fromhalfspaceswithbudget.equations"></a>`equations` | `hyperplane list` |  |

### <a name="val-fromhook"></a>`fromHook`

```sml
val fromHook : polytope_hook -> int * int -> t option
```

`fromHook hook (dim, id)` queries pure external lookup `hook (dim, id)` and builds the corresponding lattice polytope if present.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 `PolytopeSmoothFanoDim3`, `ReflexivePolytopes`.

## Standard constructors and reflexive tables

### <a name="val-simplex"></a>`simplex`

```sml
val simplex : int -> t
```

`simplex d` returns the standard unit `d`\-simplex `conv(0, e_1, ..., e_d)` in `Q^d` (`d >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`.

**Equivalents** Magma V2.30 H156 `StandardSimplex`.

### <a name="val-crosspolytope"></a>`crossPolytope`

```sml
val crossPolytope : int -> t
```

`crossPolytope d` returns the `d`\-dimensional cross-polytope `conv(+/- e_1, ..., +/- e_d)` in `Q^d` (`d >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 1`, or `Budget` if oversized.

**Equivalents** Magma V2.30 H156 `CrossPolytope`.

### <a name="val-hypercube"></a>`hypercube`

```sml
val hypercube : int -> t
```

`hypercube d` returns the unit `d`\-cube `[0, 1]^d` in `Q^d` (`d >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`, or `Budget` if oversized.

**Equivalents** Magma V2.30 H156 [`Polytope`](../str/Polytope.md) hypercube.

### <a name="val-centeredcube"></a>`centeredCube`

```sml
val centeredCube : int -> t
```

`centeredCube d` returns the reflexive centered `d`\-cube `[-1, 1]^d` in `Q^d` (`d >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 1`, or `Budget` if oversized.

### <a name="val-permutohedron"></a>`permutohedron`

```sml
val permutohedron : int -> t
```

`permutohedron n` returns the `(n - 1)`\-dimensional permutohedron in `Q^n`, hull of all permutations of `(1, ..., n)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`, or `Budget` if oversized.

### <a name="val-cyclicpolytope"></a>`cyclicPolytope`

```sml
val cyclicPolytope : int * int -> t
```

`cyclicPolytope (n, d)` returns the cyclic `d`\-polytope on `n` moment-curve vertices `(t, t^2, ..., t^d)` for `t = 1..n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 1` or `n <= d`, or `Budget` if oversized.

### <a name="val-reflexivepolygon"></a>`reflexivePolygon`

```sml
val reflexivePolygon : int -> t
```

`reflexivePolygon k` returns the `k`\-th isomorphism class of 2D reflexive lattice polygons (`1 <= k <= 16`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 1` or `k > 16`.

**Equivalents** Magma V2.30 H156 `PolytopeReflexiveFanoDim2`.

### <a name="val-reflexivepolytope3d"></a>`reflexivePolytope3D`

```sml
val reflexivePolytope3D : int -> t
```

`reflexivePolytope3D k` returns the `k`\-th built-in canonical 3D reflexive lattice polytope (`1 <= k <= 6`).

Covers the 3-simplex `P^3`, its polar dual, the 3-octahedron, the centered 3-cube,
weighted `P(1, 1, 1, 3)`, and the prism `P^2 x P^1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 1` or `k > 6`.

## Representation and inspection

### <a name="val-ambientdim"></a>`ambientDim`

```sml
val ambientDim : t -> int
```

`ambientDim p` returns the ambient space dimension `d`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension p` returns the affine dimension of `p` (`~1` for the empty polytope).

**Equivalents** Magma V2.30 H156 `Dimension`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty p` returns `true` iff `p` contains no points.

**Equivalents** Magma V2.30 H156 `IsEmpty`.

### <a name="val-isfulldimensional"></a>`isFullDimensional`

```sml
val isFullDimensional : t -> bool
```

`isFullDimensional p` returns `true` iff `dimension p = ambientDim p`.

**Equivalents** Magma V2.30 H156 `IsMaximumDimensional`.

### <a name="val-vertices"></a>`vertices`

```sml
val vertices : t -> Rational.t vector list
```

`vertices p` returns the sorted canonical list of extreme vertices of `p`.

**Equivalents** Magma V2.30 H156 `Vertices`.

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

`equations p` returns a canonical basis of affine hull equations `normal . x = rhs` vanishing on `p`.

**Equivalents** Magma V2.30 H156 `Equations`.

### <a name="val-facets"></a>`facets`

```sml
val facets : t -> face list
```

`facets p` returns all `(dim p - 1)`\-dimensional faces of `p`.

**Equivalents** Magma V2.30 H156 `Facets`.

### <a name="val-facelattice"></a>`faceLattice`

```sml
val faceLattice : t -> face_lattice
```

`faceLattice p` computes the full graded face lattice of `p` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if face count exceeds budget.

**Equivalents** Magma V2.30 H156 `Faces`.

### <a name="val-facelatticewithbudget"></a>`faceLatticeWithBudget`

```sml
val faceLatticeWithBudget : PolytopeBudget.t -> t -> face_lattice
```

`faceLatticeWithBudget budget p` computes the graded face lattice of `p` under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget`.

### <a name="val-faces"></a>`faces`

```sml
val faces : t * int -> face list
```

`faces (p, k)` returns all `k`\-dimensional faces of `p`.

**Equivalents** Magma V2.30 H156 `Faces`.

### <a name="val-fvector"></a>`fVector`

```sml
val fVector : t -> int list
```

`fVector p` returns `[f_0, f_1, ..., f_{d-1}]`, the counts of faces of dimensions `0` through `dim p - 1`.

**Equivalents** Magma V2.30 H156 [`fVector`](#val-fvector).

## Structural and toric predicates

### <a name="val-issimplicial"></a>`isSimplicial`

```sml
val isSimplicial : t -> bool
```

`isSimplicial p` returns `true` iff every facet of `p` has exactly `dimension p` vertices.

**Equivalents** Magma V2.30 H156 `IsSimplicial`.

### <a name="val-issimple"></a>`isSimple`

```sml
val isSimple : t -> bool
```

`isSimple p` returns `true` iff every vertex of `p` lies on exactly `dimension p` facets.

**Equivalents** Magma V2.30 H156 `IsSimple`.

### <a name="val-islatticepolytope"></a>`isLatticePolytope`

```sml
val isLatticePolytope : t -> bool
```

`isLatticePolytope p` returns `true` iff every vertex of `p` has integer coordinates.

**Equivalents** Magma V2.30 H156 `IsIntegral`.

### <a name="val-issmooth"></a>`isSmooth`

```sml
val isSmooth : t -> bool
```

`isSmooth p` returns `true` iff `p` is a Delzant-smooth lattice polytope (simple with unimodular primitive edge bases at every vertex).

**Equivalents** Magma V2.30 H156 `IsSmooth`; Polymake `SMOOTH`.

### <a name="val-isreflexive"></a>`isReflexive`

```sml
val isReflexive : t -> bool
```

`isReflexive p` returns `true` iff `p` is a full-dimensional lattice polytope with origin strictly interior whose polar dual is a lattice polytope.

**Equivalents** Magma V2.30 H156 `IsReflexive`.

### <a name="val-iscanonical"></a>`isCanonical`

```sml
val isCanonical : t -> bool
```

`isCanonical p` returns `true` iff `p` is a full-dimensional lattice polytope whose only strictly interior lattice point is the origin.

**Equivalents** Magma V2.30 H156 `IsCanonical`.

### <a name="val-isterminal"></a>`isTerminal`

```sml
val isTerminal : t -> bool
```

`isTerminal p` returns `true` iff `p` is a full-dimensional lattice polytope whose lattice points are precisely the origin and its vertices.

**Equivalents** Magma V2.30 H156 `IsTerminal`.

## Operations and membership

### <a name="val-contains"></a>`contains`

```sml
val contains : t * Rational.t vector -> bool
```

`contains (p, x)` returns `true` iff rational point `x` lies in `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length x <> ambientDim p`.

**Equivalents** Magma V2.30 H156 `in`.

### <a name="val-interiorcontains"></a>`interiorContains`

```sml
val interiorContains : t * Rational.t vector -> bool
```

`interiorContains (p, x)` returns `true` iff `x` lies in the relative interior of `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length x <> ambientDim p`.

**Equivalents** Magma V2.30 H156 `IsInInterior`.

### <a name="val-polar"></a>`polar`

```sml
val polar : t -> t
```

`polar p` computes the polar dual polytope `P^o = {y in Q^d : y . x >= ~1 for all x in P}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not full-dimensional or does not contain the origin in its strict interior.

**Equivalents** Magma V2.30 H156 `Polar`, `Dual`.

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual p` is a synonym for `polar p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not full-dimensional with origin strictly interior.

**Equivalents** Magma V2.30 H156 `Dual`.

### <a name="val-translate"></a>`translate`

```sml
val translate : t * Rational.t vector -> t
```

`translate (p, shift)` returns `p + shift`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length shift <> ambientDim p`.

### <a name="val-dilate"></a>`dilate`

```sml
val dilate : t * Rational.t -> t
```

`dilate (p, s)` returns the scaled polytope `s * p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if representation exceeds budget.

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

### <a name="val-normalfan"></a>`normalFan`

```sml
val normalFan : t -> Cone.fan
```

`normalFan p` constructs the complete inner normal fan of full-dimensional polytope `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is empty or not full-dimensional, or `Budget`.

**Equivalents** Magma V2.30 H156 `NormalFan`.

## Triangulation, volume, lattice points, and Ehrhart theory

### <a name="val-triangulation"></a>`triangulation`

```sml
val triangulation : t -> int list list
```

`triangulation p` returns a pulling triangulation of `p` as a list of sorted vertex-index simplices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if face lattice exceeds [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Equivalents** Magma V2.30 H156 `Triangulation`.

### <a name="val-triangulationwithbudget"></a>`triangulationWithBudget`

```sml
val triangulationWithBudget : PolytopeBudget.t -> t -> int list list
```

`triangulationWithBudget budget p` returns a pulling triangulation of `p` under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget`.

### <a name="val-regulartriangulation"></a>`regularTriangulation`

```sml
val regularTriangulation : t * Rational.t vector -> int list list
```

`regularTriangulation (p, weights)` returns a regular triangulation induced by vertex lifting `weights`.

Non-simplicial lower cells from non-generic weights are refined by pulling triangulation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length weights <> length (vertices p)`, or `Budget`.

### <a name="val-volume"></a>`volume`

```sml
val volume : t -> Rational.t
```

`volume p` computes the exact rational volume of `p` (Euclidean volume when full-dimensional, relative lattice volume on its affine hull otherwise).

**Equivalents** Magma V2.30 H156 `Volume`; Polymake `VOLUME`.

### <a name="val-normalizedvolume"></a>`normalizedVolume`

```sml
val normalizedVolume : t -> Rational.t
```

`normalizedVolume p` computes the normalized lattice volume `(dim p)! * volume p` (an integer for lattice polytopes).

**Equivalents** Magma V2.30 H156 `Volume`; Polymake `LATTICE_VOLUME`.

### <a name="val-points"></a>`points`

```sml
val points : t -> IntInf.int vector list
```

`points p` enumerates all lattice points `p cap Z^d` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the count exceeds `#maxLatticePoints PolytopeBudget.default`.

**Equivalents** Magma V2.30 H156 `Points`.

### <a name="val-pointswithbudget"></a>`pointsWithBudget`

```sml
val pointsWithBudget : PolytopeBudget.t -> t -> IntInf.int vector list
```

`pointsWithBudget budget p` enumerates all lattice points `p cap Z^d` under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget`.

### <a name="val-interiorpoints"></a>`interiorPoints`

```sml
val interiorPoints : t -> IntInf.int vector list
```

`interiorPoints p` enumerates all strictly relative-interior lattice points of `p` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget`.

**Equivalents** Magma V2.30 H156 `InteriorPoints`.

### <a name="val-interiorpointswithbudget"></a>`interiorPointsWithBudget`

```sml
val interiorPointsWithBudget : PolytopeBudget.t -> t -> IntInf.int vector list
```

`interiorPointsWithBudget budget p` enumerates strictly relative-interior lattice points under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget`.

### <a name="val-boundarypoints"></a>`boundaryPoints`

```sml
val boundaryPoints : t -> IntInf.int vector list
```

`boundaryPoints p` enumerates all boundary lattice points of `p` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget`.

**Equivalents** Magma V2.30 H156 `BoundaryPoints`.

### <a name="val-boundarypointswithbudget"></a>`boundaryPointsWithBudget`

```sml
val boundaryPointsWithBudget : PolytopeBudget.t -> t -> IntInf.int vector list
```

`boundaryPointsWithBudget budget p` enumerates boundary lattice points of `p` under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget`.

### <a name="val-countdilate"></a>`countDilate`

```sml
val countDilate : t * IntInf.int -> IntInf.int
```

`countDilate (p, m)` counts lattice points in the `m`\-th dilate `m * p` for integer `m >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 0`, or `Budget`.

### <a name="val-ehrhartpolynomial"></a>`ehrhartPolynomial`

```sml
val ehrhartPolynomial : t -> Rational.t vector
```

`ehrhartPolynomial p` computes ascending rational coefficients `[c_0, ..., c_d]` of the Ehrhart polynomial `E_P(t)` of lattice polytope `p`.

Uses Ehrhart-Macdonald reciprocity and exact volume to halve required dilation order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not a lattice polytope, or `Budget`.

**Equivalents** Magma V2.30 H156 `EhrhartPolynomial`; Polymake `EHRHART_POLYNOMIAL_COEFF`.

### <a name="val-ehrhartpolynomialwithbudget"></a>`ehrhartPolynomialWithBudget`

```sml
val ehrhartPolynomialWithBudget : PolytopeBudget.t -> t -> Rational.t vector
```

`ehrhartPolynomialWithBudget budget p` computes the Ehrhart polynomial of lattice polytope `p` under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-evalehrhart"></a>`evalEhrhart`

```sml
val evalEhrhart : Rational.t vector * IntInf.int -> Rational.t
```

`evalEhrhart (coeffs, m)` evaluates ascending Ehrhart polynomial `coeffs` at integer `m`.

### <a name="val-hstarvector"></a>`hStarVector`

```sml
val hStarVector : t -> IntInf.int vector
```

`hStarVector p` computes the exact integer Ehrhart `h*`\-vector (delta-vector) `[h*_0, ..., h*_d]` of lattice polytope `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not a lattice polytope, or `Budget`.

**Equivalents** Magma V2.30 H156 `EhrhartDeltaVector`; Polymake `H_STAR_VECTOR`.

### <a name="val-hstarvectorwithbudget"></a>`hStarVectorWithBudget`

```sml
val hStarVectorWithBudget : PolytopeBudget.t -> t -> IntInf.int vector
```

`hStarVectorWithBudget budget p` computes the `h*`\-vector of lattice polytope `p` under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-ehrhartseries"></a>`ehrhartSeries`

```sml
val ehrhartSeries : t -> ehrhart_series
```

`ehrhartSeries p` computes the rational Ehrhart generating series of lattice polytope `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not a lattice polytope, or `Budget`.

**Equivalents** Magma V2.30 H156 `EhrhartSeries`.

### <a name="val-ehrhartserieswithbudget"></a>`ehrhartSeriesWithBudget`

```sml
val ehrhartSeriesWithBudget : PolytopeBudget.t -> t -> ehrhart_series
```

`ehrhartSeriesWithBudget budget p` computes the rational Ehrhart generating series under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

---

<sub>Generated by runedoc from lib/math/polytope/polytope\_sig.sml; do not edit.</sub>
