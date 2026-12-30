# signature CONE

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; **CONE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 56 of 56 entries documented |
| Tests | not listed |
| Source | [lib/math/polytope/cone\_sig.sml](../../../../../lib/math/polytope/cone_sig.sml) |

## Synopsis

```sml
signature CONE
structure Cone :> CONE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Cone`](../str/Cone.md) | Cone: rational polyhedral cones and fans. | [lib/math/polytope/cone.sml](../../../../../lib/math/polytope/cone.sml) |

Exact rational polyhedral cones and fans in `Q^d` with dual ray and
halfspace representations via Fukuda-Prodon double description, face
lattices, smoothness, Gorenstein index, Hilbert bases, and star subdivision.

**Equivalents** Magma V2.30 H156 [`Cone`](../str/Cone.md), `ConeWithInequalities`, `Dual`,
`Rays`, `Inequalities`, `Equations`, `Lineality`, `Dimension`, `IsPointed`,
`IsSimplicial`, `IsSmooth`, `IsGorenstein`, `GorensteinIndex`, `Index`,
`HilbertBasis`, `ZGenerators`, `Faces`, `Fan`, `IsComplete`, `StarSubdivision`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Representation and dimension](#representation-and-dimension) &middot;
[Dual, set operations, and membership](#dual-set-operations-and-membership) &middot;
[Faces, simpliciality, smoothness, Gorenstein, and Hilbert basis](#faces-simpliciality-smoothness-gorenstein-and-hilbert-basis) &middot;
[Polyhedral fans](#polyhedral-fans)

## Interface

<pre>
signature CONE =
sig
  eqtype <a href="#type-t">t</a>
  type <a href="#type-face">face</a> = {
    <a href="#fld-face.dimension">dimension</a> : int,
    <a href="#fld-face.rayindices">rayIndices</a> : int list,
    <a href="#fld-face.facetindices">facetIndices</a> : int list
  }
  type <a href="#type-face_lattice">face_lattice</a> = {
    <a href="#fld-face_lattice.linealitydim">linealityDim</a> : int,
    <a href="#fld-face_lattice.levels">levels</a> : face list vector
  }
  eqtype <a href="#type-fan">fan</a>
  val <a href="#val-fromrays">fromRays</a> : int * Rational.t vector list -&gt; t
  val <a href="#val-fromrayswithbudget">fromRaysWithBudget</a> : PolytopeBudget.t -&gt; int * Rational.t vector list -&gt; t
  val <a href="#val-fromintrays">fromIntRays</a> : int * IntInf.int vector list -&gt; t
  val <a href="#val-fromgenerators">fromGenerators</a> : {<a href="#fld-fromgenerators.ambientdim">ambientDim</a> : int, <a href="#fld-fromgenerators.rays">rays</a> : Rational.t vector list, <a href="#fld-fromgenerators.lineality">lineality</a> : Rational.t vector list} -&gt; t
  val <a href="#val-fromgeneratorswithbudget">fromGeneratorsWithBudget</a> :
    PolytopeBudget.t -&gt; {<a href="#fld-fromgeneratorswithbudget.ambientdim">ambientDim</a> : int, <a href="#fld-fromgeneratorswithbudget.rays">rays</a> : Rational.t vector list, <a href="#fld-fromgeneratorswithbudget.lineality">lineality</a> : Rational.t vector list} -&gt; t
  val <a href="#val-frominequalities">fromInequalities</a> : int * Rational.t vector list -&gt; t
  val <a href="#val-frominequalitieswithbudget">fromInequalitiesWithBudget</a> : PolytopeBudget.t -&gt; int * Rational.t vector list -&gt; t
  val <a href="#val-fromhalfspaces">fromHalfspaces</a> : {<a href="#fld-fromhalfspaces.ambientdim">ambientDim</a> : int, <a href="#fld-fromhalfspaces.inequalities">inequalities</a> : Rational.t vector list, <a href="#fld-fromhalfspaces.equations">equations</a> : Rational.t vector list} -&gt; t
  val <a href="#val-fromhalfspaceswithbudget">fromHalfspacesWithBudget</a> :
    PolytopeBudget.t -&gt; {<a href="#fld-fromhalfspaceswithbudget.ambientdim">ambientDim</a> : int, <a href="#fld-fromhalfspaceswithbudget.inequalities">inequalities</a> : Rational.t vector list, <a href="#fld-fromhalfspaceswithbudget.equations">equations</a> : Rational.t vector list} -&gt; t
  val <a href="#val-zero">zero</a> : int -&gt; t
  val <a href="#val-positiveorthant">positiveOrthant</a> : int -&gt; t
  val <a href="#val-ambientdim">ambientDim</a> : t -&gt; int
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-isfulldimensional">isFullDimensional</a> : t -&gt; bool
  val <a href="#val-ispointed">isPointed</a> : t -&gt; bool
  val <a href="#val-lineality">lineality</a> : t -&gt; IntInf.int vector list
  val <a href="#val-linealitydim">linealityDim</a> : t -&gt; int
  val <a href="#val-minimalrays">minimalRays</a> : t -&gt; IntInf.int vector list
  val <a href="#val-minimalinequalities">minimalInequalities</a> : t -&gt; IntInf.int vector list
  val <a href="#val-equations">equations</a> : t -&gt; IntInf.int vector list
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-intersection">intersection</a> : t * t -&gt; t
  val <a href="#val-intersectionwithbudget">intersectionWithBudget</a> : PolytopeBudget.t -&gt; t * t -&gt; t
  val <a href="#val-sum">sum</a> : t * t -&gt; t
  val <a href="#val-sumwithbudget">sumWithBudget</a> : PolytopeBudget.t -&gt; t * t -&gt; t
  val <a href="#val-contains">contains</a> : t * Rational.t vector -&gt; bool
  val <a href="#val-interiorcontains">interiorContains</a> : t * Rational.t vector -&gt; bool
  val <a href="#val-issubcone">isSubcone</a> : t * t -&gt; bool
  val <a href="#val-isface">isFace</a> : t * t -&gt; bool
  val <a href="#val-facelattice">faceLattice</a> : t -&gt; face_lattice
  val <a href="#val-facelatticewithbudget">faceLatticeWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; face_lattice
  val <a href="#val-faces">faces</a> : t * int -&gt; face list
  val <a href="#val-fvector">fVector</a> : t -&gt; int list
  val <a href="#val-issimplicial">isSimplicial</a> : t -&gt; bool
  val <a href="#val-issmooth">isSmooth</a> : t -&gt; bool
  val <a href="#val-index">index</a> : t -&gt; IntInf.int option
  val <a href="#val-isgorenstein">isGorenstein</a> : t -&gt; bool
  val <a href="#val-hilbertbasis">hilbertBasis</a> : t -&gt; IntInf.int vector list
  val <a href="#val-hilbertbasiswithbudget">hilbertBasisWithBudget</a> : PolytopeBudget.t -&gt; t -&gt; IntInf.int vector list
  val <a href="#val-zgenerators">zGenerators</a> : t -&gt; IntInf.int vector list
  val <a href="#val-triangulation">triangulation</a> : t -&gt; t list
  val <a href="#val-fan">fan</a> : int * t list -&gt; fan
  val <a href="#val-fanwithbudget">fanWithBudget</a> : PolytopeBudget.t -&gt; int * t list -&gt; fan
  val <a href="#val-fanambientdim">fanAmbientDim</a> : fan -&gt; int
  val <a href="#val-fanmaximalcones">fanMaximalCones</a> : fan -&gt; t list
  val <a href="#val-fanrays">fanRays</a> : fan -&gt; IntInf.int vector list
  val <a href="#val-fanconesofdim">fanConesOfDim</a> : fan * int -&gt; t list
  val <a href="#val-iscompletefan">isCompleteFan</a> : fan -&gt; bool
  val <a href="#val-issimplicialfan">isSimplicialFan</a> : fan -&gt; bool
  val <a href="#val-issmoothfan">isSmoothFan</a> : fan -&gt; bool
  val <a href="#val-starsubdivision">starSubdivision</a> : fan * IntInf.int vector -&gt; fan
  val <a href="#val-starsubdivisionwithbudget">starSubdivisionWithBudget</a> : PolytopeBudget.t -&gt; fan * IntInf.int vector -&gt; fan
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable rational polyhedral cone `C = cone(R) + span(L) = {x : A*x >= 0, E*x = 0}` in canonical form.

### <a name="type-face"></a>`face`

```sml
type face = {
  dimension : int,
  rayIndices : int list,
  facetIndices : int list
}
```

Face of a cone represented by its dimension, active ray indices, and active facet indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-face.dimension"></a>`dimension` | `int` | Dimension of the face (`linealityDim <= dimension <= dim C`). |
| <a name="fld-face.rayindices"></a>`rayIndices` | `int list` | Sorted 0-based indices into `minimalRays c` generating this face modulo lineality. |
| <a name="fld-face.facetindices"></a>`facetIndices` | `int list` | Sorted 0-based indices into `minimalInequalities c` vanishing on this face. |

### <a name="type-face_lattice"></a>`face_lattice`

```sml
type face_lattice = {
  linealityDim : int,
  levels : face list vector
}
```

Graded face lattice of a cone indexed from [`linealityDim`](#val-linealitydim) up to [`dimension`](#val-dimension).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-face_lattice.linealitydim"></a>`linealityDim` | `int` | Dimension of the minimal face (the lineality space). |
| <a name="fld-face_lattice.levels"></a>`levels` | `face list vector` | Entry `k` holds all faces of dimension `linealityDim + k`. |

### <a name="type-fan"></a>`fan`

```sml
eqtype fan
```

Validated rational polyhedral fan of pointed cones intersecting along common faces.

## Construction

### <a name="val-fromrays"></a>`fromRays`

```sml
val fromRays : int * Rational.t vector list -> t
```

`fromRays (d, rays)` builds the cone generated by rational rays `rays` in `Q^d` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`, `DimensionMismatch` on wrong vector length, or `Budget`.

**Equivalents** Magma V2.30 H156 [`Cone`](../str/Cone.md).

### <a name="val-fromrayswithbudget"></a>`fromRaysWithBudget`

```sml
val fromRaysWithBudget : PolytopeBudget.t -> int * Rational.t vector list -> t
```

`fromRaysWithBudget budget (d, rays)` builds the cone generated by `rays` in `Q^d` under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

### <a name="val-fromintrays"></a>`fromIntRays`

```sml
val fromIntRays : int * IntInf.int vector list -> t
```

`fromIntRays (d, rays)` builds the cone generated by integer rays `rays` in `Q^d` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 [`Cone`](../str/Cone.md).

### <a name="val-fromgenerators"></a>`fromGenerators`

```sml
val fromGenerators : {ambientDim : int, rays : Rational.t vector list, lineality : Rational.t vector list} -> t
```

`fromGenerators {ambientDim, rays, lineality}` builds `cone(rays) + span(lineality)` in `Q^ambientDim`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgenerators.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-fromgenerators.rays"></a>`rays` | `Rational.t vector list` |  |
| <a name="fld-fromgenerators.lineality"></a>`lineality` | `Rational.t vector list` |  |

### <a name="val-fromgeneratorswithbudget"></a>`fromGeneratorsWithBudget`

```sml
val fromGeneratorsWithBudget :
  PolytopeBudget.t -> {ambientDim : int, rays : Rational.t vector list, lineality : Rational.t vector list} -> t
```

`fromGeneratorsWithBudget budget {ambientDim, rays, lineality}` builds `cone(rays) + span(lineality)` under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgeneratorswithbudget.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-fromgeneratorswithbudget.rays"></a>`rays` | `Rational.t vector list` |  |
| <a name="fld-fromgeneratorswithbudget.lineality"></a>`lineality` | `Rational.t vector list` |  |

### <a name="val-frominequalities"></a>`fromInequalities`

```sml
val fromInequalities : int * Rational.t vector list -> t
```

`fromInequalities (d, normals)` builds `{x in Q^d : a . x >= 0 for all a in normals}` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 `ConeWithInequalities`.

### <a name="val-frominequalitieswithbudget"></a>`fromInequalitiesWithBudget`

```sml
val fromInequalitiesWithBudget : PolytopeBudget.t -> int * Rational.t vector list -> t
```

`fromInequalitiesWithBudget budget (d, normals)` builds `{x in Q^d : a . x >= 0}` under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

### <a name="val-fromhalfspaces"></a>`fromHalfspaces`

```sml
val fromHalfspaces : {ambientDim : int, inequalities : Rational.t vector list, equations : Rational.t vector list} -> t
```

`fromHalfspaces {ambientDim, inequalities, equations}` builds `{x : a . x >= 0, e . x = 0}` in `Q^ambientDim`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromhalfspaces.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-fromhalfspaces.inequalities"></a>`inequalities` | `Rational.t vector list` |  |
| <a name="fld-fromhalfspaces.equations"></a>`equations` | `Rational.t vector list` |  |

### <a name="val-fromhalfspaceswithbudget"></a>`fromHalfspacesWithBudget`

```sml
val fromHalfspacesWithBudget :
  PolytopeBudget.t -> {ambientDim : int, inequalities : Rational.t vector list, equations : Rational.t vector list} -> t
```

`fromHalfspacesWithBudget budget {ambientDim, inequalities, equations}` builds a cone from halfspaces under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromhalfspaceswithbudget.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-fromhalfspaceswithbudget.inequalities"></a>`inequalities` | `Rational.t vector list` |  |
| <a name="fld-fromhalfspaceswithbudget.equations"></a>`equations` | `Rational.t vector list` |  |

### <a name="val-zero"></a>`zero`

```sml
val zero : int -> t
```

`zero d` returns the pointed zero cone `{0}` in `Q^d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`.

### <a name="val-positiveorthant"></a>`positiveOrthant`

```sml
val positiveOrthant : int -> t
```

`positiveOrthant d` returns the smooth positive orthant `Q>=0^d` in `Q^d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`.

## Representation and dimension

### <a name="val-ambientdim"></a>`ambientDim`

```sml
val ambientDim : t -> int
```

`ambientDim c` returns the ambient space dimension `d`.

**Equivalents** Magma V2.30 H156 `Dimension` of ambient lattice.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension c` returns the linear dimension `dim(span(c))`.

**Equivalents** Magma V2.30 H156 `Dimension`.

### <a name="val-isfulldimensional"></a>`isFullDimensional`

```sml
val isFullDimensional : t -> bool
```

`isFullDimensional c` returns `true` iff `dimension c = ambientDim c`.

**Equivalents** Magma V2.30 H156 `IsMaximumDimensional`.

### <a name="val-ispointed"></a>`isPointed`

```sml
val isPointed : t -> bool
```

`isPointed c` returns `true` iff `c` contains no nontrivial linear subspace (`lineality c = []`).

**Equivalents** Magma V2.30 H156 `IsStrictlyConvex`, `IsPointed`.

### <a name="val-lineality"></a>`lineality`

```sml
val lineality : t -> IntInf.int vector list
```

`lineality c` returns a canonical primitive basis of the maximal linear subspace `c cap (-c)`.

**Equivalents** Magma V2.30 H156 `LinearSpace`.

### <a name="val-linealitydim"></a>`linealityDim`

```sml
val linealityDim : t -> int
```

`linealityDim c` returns the dimension of the lineality space `c cap (-c)`.

### <a name="val-minimalrays"></a>`minimalRays`

```sml
val minimalRays : t -> IntInf.int vector list
```

`minimalRays c` returns the sorted canonical primitive extreme rays generating `c` modulo `lineality c`.

**Equivalents** Magma V2.30 H156 `MinimalRGenerators`, `Rays`.

### <a name="val-minimalinequalities"></a>`minimalInequalities`

```sml
val minimalInequalities : t -> IntInf.int vector list
```

`minimalInequalities c` returns the sorted canonical primitive inward facet normals `a` with `a . x >= 0`.

**Equivalents** Magma V2.30 H156 `Inequalities`.

### <a name="val-equations"></a>`equations`

```sml
val equations : t -> IntInf.int vector list
```

`equations c` returns a canonical primitive basis of linear hull equations `e` with `e . x = 0` on `c`.

**Equivalents** Magma V2.30 H156 `Equations`.

## Dual, set operations, and membership

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual c` returns the polar dual cone `C^* = {y in Q^d : y . x >= 0 for all x in C}`.

**Equivalents** Magma V2.30 H156 `Dual`.

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : t * t -> t
```

`intersection (c1, c2)` computes `c1 cap c2` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if ambient dimensions differ, or `Budget`.

**Equivalents** Magma V2.30 H156 `meet`.

### <a name="val-intersectionwithbudget"></a>`intersectionWithBudget`

```sml
val intersectionWithBudget : PolytopeBudget.t -> t * t -> t
```

`intersectionWithBudget budget (c1, c2)` computes `c1 cap c2` under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `Budget`.

### <a name="val-sum"></a>`sum`

```sml
val sum : t * t -> t
```

`sum (c1, c2)` computes the Minkowski sum `c1 + c2` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if ambient dimensions differ, or `Budget`.

**Equivalents** Magma V2.30 H156 `+`.

### <a name="val-sumwithbudget"></a>`sumWithBudget`

```sml
val sumWithBudget : PolytopeBudget.t -> t * t -> t
```

`sumWithBudget budget (c1, c2)` computes `c1 + c2` under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `Budget`.

### <a name="val-contains"></a>`contains`

```sml
val contains : t * Rational.t vector -> bool
```

`contains (c, v)` returns `true` iff rational vector `v` lies in `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length v <> ambientDim c`.

**Equivalents** Magma V2.30 H156 `in`.

### <a name="val-interiorcontains"></a>`interiorContains`

```sml
val interiorContains : t * Rational.t vector -> bool
```

`interiorContains (c, v)` returns `true` iff `v` lies in the relative interior of `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length v <> ambientDim c`.

**Equivalents** Magma V2.30 H156 `IsInInterior`.

### <a name="val-issubcone"></a>`isSubcone`

```sml
val isSubcone : t * t -> bool
```

`isSubcone (c1, c2)` returns `true` iff `c1` is contained in `c2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if ambient dimensions differ.

### <a name="val-isface"></a>`isFace`

```sml
val isFace : t * t -> bool
```

`isFace (f, c)` returns `true` iff `f` is a face of `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if ambient dimensions differ.

**Equivalents** Magma V2.30 H156 `IsFace`.

## Faces, simpliciality, smoothness, Gorenstein, and Hilbert basis

### <a name="val-facelattice"></a>`faceLattice`

```sml
val faceLattice : t -> face_lattice
```

`faceLattice c` computes the full graded face lattice of `c` under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if face count exceeds budget.

**Equivalents** Magma V2.30 H156 `Faces`.

### <a name="val-facelatticewithbudget"></a>`faceLatticeWithBudget`

```sml
val faceLatticeWithBudget : PolytopeBudget.t -> t -> face_lattice
```

`faceLatticeWithBudget budget c` computes the graded face lattice of `c` under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget`.

### <a name="val-faces"></a>`faces`

```sml
val faces : t * int -> face list
```

`faces (c, k)` returns all faces of `c` having dimension `k` (empty if `k` is out of range).

**Equivalents** Magma V2.30 H156 `Faces`.

### <a name="val-fvector"></a>`fVector`

```sml
val fVector : t -> int list
```

`fVector c` returns the counts of proper faces strictly between `linealityDim c` and `dimension c`.

### <a name="val-issimplicial"></a>`isSimplicial`

```sml
val isSimplicial : t -> bool
```

`isSimplicial c` returns `true` iff `c` is pointed and its minimal rays are linearly independent.

**Equivalents** Magma V2.30 H156 `IsSimplicial`.

### <a name="val-issmooth"></a>`isSmooth`

```sml
val isSmooth : t -> bool
```

`isSmooth c` returns `true` iff `c` is pointed, simplicial, and its primitive rays extend to a `Z`\-basis of `Z^d`.

**Equivalents** Magma V2.30 H156 `IsNonsingular`, `IsSmooth`.

### <a name="val-index"></a>`index`

```sml
val index : t -> IntInf.int option
```

`index c` returns `SOME r` for the Gorenstein index `r >= 1` if pointed cone `c` is `Q`\-Gorenstein, else `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not pointed.

**Equivalents** Magma V2.30 H156 `GorensteinIndex`, `Index`.

### <a name="val-isgorenstein"></a>`isGorenstein`

```sml
val isGorenstein : t -> bool
```

`isGorenstein c` returns `true` iff `c` is pointed and admits an integer linear functional equal to `1` on every minimal ray.

**Equivalents** Magma V2.30 H156 `IsGorenstein`.

### <a name="val-hilbertbasis"></a>`hilbertBasis`

```sml
val hilbertBasis : t -> IntInf.int vector list
```

`hilbertBasis c` computes the unique minimal Hilbert basis of the pointed affine monoid `c cap Z^d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not pointed, or `Budget` if generators exceed [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Equivalents** Magma V2.30 H156 `HilbertBasis`; Normaliz `HilbertBasis`.

### <a name="val-hilbertbasiswithbudget"></a>`hilbertBasisWithBudget`

```sml
val hilbertBasisWithBudget : PolytopeBudget.t -> t -> IntInf.int vector list
```

`hilbertBasisWithBudget budget c` computes the minimal Hilbert basis of pointed cone `c` under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not pointed, or `Budget`.

### <a name="val-zgenerators"></a>`zGenerators`

```sml
val zGenerators : t -> IntInf.int vector list
```

`zGenerators c` returns a finite generating set of the monoid `c cap Z^d` (minimal Hilbert basis when pointed).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if generators exceed [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Equivalents** Magma V2.30 H156 `ZGenerators`.

### <a name="val-triangulation"></a>`triangulation`

```sml
val triangulation : t -> t list
```

`triangulation c` subdivides pointed cone `c` into simplicial cones using only its original minimal rays.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not pointed, or `Budget`.

## Polyhedral fans

### <a name="val-fan"></a>`fan`

```sml
val fan : int * t list -> fan
```

`fan (d, cones)` constructs and validates the polyhedral fan in `Q^d` generated by pointed maximal cones `cones`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any cone is not pointed or two cones fail to intersect in a common face, `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 `Fan`.

### <a name="val-fanwithbudget"></a>`fanWithBudget`

```sml
val fanWithBudget : PolytopeBudget.t -> int * t list -> fan
```

`fanWithBudget budget (d, cones)` constructs and validates a polyhedral fan under explicit `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

### <a name="val-fanambientdim"></a>`fanAmbientDim`

```sml
val fanAmbientDim : fan -> int
```

`fanAmbientDim f` returns the ambient dimension of fan `f`.

### <a name="val-fanmaximalcones"></a>`fanMaximalCones`

```sml
val fanMaximalCones : fan -> t list
```

`fanMaximalCones f` returns the sorted list of maximal cones of fan `f`.

**Equivalents** Magma V2.30 H156 `Cones`.

### <a name="val-fanrays"></a>`fanRays`

```sml
val fanRays : fan -> IntInf.int vector list
```

`fanRays f` returns the sorted deduplicated list of primitive 1-dimensional rays of fan `f`.

**Equivalents** Magma V2.30 H156 `Rays`.

### <a name="val-fanconesofdim"></a>`fanConesOfDim`

```sml
val fanConesOfDim : fan * int -> t list
```

`fanConesOfDim (f, k)` returns all cones of dimension `k` in fan `f`.

**Equivalents** Magma V2.30 H156 `Cones`.

### <a name="val-iscompletefan"></a>`isCompleteFan`

```sml
val isCompleteFan : fan -> bool
```

`isCompleteFan f` returns `true` iff the support of `f` covers all of `Q^d`.

**Equivalents** Magma V2.30 H156 `IsComplete`.

### <a name="val-issimplicialfan"></a>`isSimplicialFan`

```sml
val isSimplicialFan : fan -> bool
```

`isSimplicialFan f` returns `true` iff every cone of `f` is simplicial.

**Equivalents** Magma V2.30 H156 `IsSimplicial`.

### <a name="val-issmoothfan"></a>`isSmoothFan`

```sml
val isSmoothFan : fan -> bool
```

`isSmoothFan f` returns `true` iff every cone of `f` is smooth (unimodular).

**Equivalents** Magma V2.30 H156 `IsNonsingular`, `IsSmooth`.

### <a name="val-starsubdivision"></a>`starSubdivision`

```sml
val starSubdivision : fan * IntInf.int vector -> fan
```

`starSubdivision (f, ray)` performs the toric star subdivision of fan `f` along nonzero lattice vector `ray`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ray` is zero or outside the support of `f`, `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H156 `Blowup`, `StarSubdivision`.

### <a name="val-starsubdivisionwithbudget"></a>`starSubdivisionWithBudget`

```sml
val starSubdivisionWithBudget : PolytopeBudget.t -> fan * IntInf.int vector -> fan
```

`starSubdivisionWithBudget budget (f, ray)` performs star subdivision of `f` along `ray` under `budget`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

---

<sub>Generated by runedoc from lib/math/polytope/cone\_sig.sml; do not edit.</sub>
