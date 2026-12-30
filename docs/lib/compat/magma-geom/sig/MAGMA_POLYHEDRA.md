# signature MAGMA_POLYHEDRA

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_POLYHEDRA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_polyhedra\_sig.sml](../../../../../lib/compat/magma/geom/magma_polyhedra_sig.sml) |

## Synopsis

```sml
signature MAGMA_POLYHEDRA
structure MagmaPolyhedra :> MAGMA_POLYHEDRA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaPolyhedra`](../str/MagmaPolyhedra.md) | Typed Magma V2.30 convex polytopes, cones, fans, and polyhedra facade (`H156`: `TorCon`, `TorFan`, `TorPol`), dispatching directly to [`Cone`](#val-cone), [`Polytope`](#val-polytope), [`Polyhedron`](#val-polyhedron), and `MathTables.polytopeHook`. | [lib/compat/magma/geom/magma\_polyhedra.sml](../../../../../lib/compat/magma/geom/magma_polyhedra.sml) |

Typed Magma V2.30 convex polytopes, cones, fans, and polyhedra facade
(`H156`: `TorCon`, `TorFan`, `TorPol`), wrapping [`Cone`](#val-cone), [`Polytope`](#val-polytope), and [`Polyhedron`](#val-polyhedron).

**Equivalents** Magma V2.30 Handbook Chapter H156 (`Convex Polytopes and Polyhedra`).

## Contents

[Cones and fans](#cones-and-fans) &middot;
[Convex polytopes and Ehrhart theory](#convex-polytopes-and-ehrhart-theory) &middot;
[General unbounded polyhedra](#general-unbounded-polyhedra)

## Interface

<pre>
signature MAGMA_POLYHEDRA =
sig
  val <a href="#val-cone">Cone</a> : int * Rational.t vector list -&gt; Cone.t
  val <a href="#val-conewithinequalities">ConeWithInequalities</a> : int * Rational.t vector list -&gt; Cone.t
  val <a href="#val-dualcone">DualCone</a> : Cone.t -&gt; Cone.t
  val <a href="#val-conerays">ConeRays</a> : Cone.t -&gt; IntInf.int vector list
  val <a href="#val-coneinequalities">ConeInequalities</a> : Cone.t -&gt; IntInf.int vector list
  val <a href="#val-ispointed">IsPointed</a> : Cone.t -&gt; bool
  val <a href="#val-issimplicialcone">IsSimplicialCone</a> : Cone.t -&gt; bool
  val <a href="#val-issmoothcone">IsSmoothCone</a> : Cone.t -&gt; bool
  val <a href="#val-isgorensteincone">IsGorensteinCone</a> : Cone.t -&gt; bool
  val <a href="#val-hilbertbasis">HilbertBasis</a> : Cone.t -&gt; IntInf.int vector list
  val <a href="#val-fan">Fan</a> : int * Cone.t list -&gt; Cone.fan
  val <a href="#val-iscompletefan">IsCompleteFan</a> : Cone.fan -&gt; bool
  val <a href="#val-starsubdivision">StarSubdivision</a> : Cone.fan * IntInf.int vector -&gt; Cone.fan
  val <a href="#val-polytope">Polytope</a> : int * Rational.t vector list -&gt; Polytope.t
  val <a href="#val-polytopewithinequalities">PolytopeWithInequalities</a> :
      {<a href="#fld-polytopewithinequalities.ambientdim">ambientDim</a> : int, <a href="#fld-polytopewithinequalities.inequalities">inequalities</a> : Polytope.halfspace list, <a href="#fld-polytopewithinequalities.equations">equations</a> : Polytope.hyperplane list}
      -&gt; Polytope.t
  val <a href="#val-vertices">Vertices</a> : Polytope.t -&gt; Rational.t vector list
  val <a href="#val-facets">Facets</a> : Polytope.t -&gt; Polytope.face list
  val <a href="#val-inequalities">Inequalities</a> : Polytope.t -&gt; Polytope.halfspace list
  val <a href="#val-equations">Equations</a> : Polytope.t -&gt; Polytope.hyperplane list
  val <a href="#val-dimension">Dimension</a> : Polytope.t -&gt; int
  val <a href="#val-fvector">fVector</a> : Polytope.t -&gt; int list
  val <a href="#val-issimplicial">IsSimplicial</a> : Polytope.t -&gt; bool
  val <a href="#val-issimple">IsSimple</a> : Polytope.t -&gt; bool
  val <a href="#val-issmooth">IsSmooth</a> : Polytope.t -&gt; bool
  val <a href="#val-isreflexive">IsReflexive</a> : Polytope.t -&gt; bool
  val <a href="#val-iscanonical">IsCanonical</a> : Polytope.t -&gt; bool
  val <a href="#val-isterminal">IsTerminal</a> : Polytope.t -&gt; bool
  val <a href="#val-polar">Polar</a> : Polytope.t -&gt; Polytope.t
  val <a href="#val-minkowskisum">MinkowskiSum</a> : Polytope.t * Polytope.t -&gt; Polytope.t
  val <a href="#val-meet">Meet</a> : Polytope.t * Polytope.t -&gt; Polytope.t
  val <a href="#val-normalfan">NormalFan</a> : Polytope.t -&gt; Cone.fan
  val <a href="#val-triangulation">Triangulation</a> : Polytope.t -&gt; int list list
  val <a href="#val-volume">Volume</a> : Polytope.t -&gt; Rational.t
  val <a href="#val-points">Points</a> : Polytope.t -&gt; IntInf.int vector list
  val <a href="#val-interiorpoints">InteriorPoints</a> : Polytope.t -&gt; IntInf.int vector list
  val <a href="#val-boundarypoints">BoundaryPoints</a> : Polytope.t -&gt; IntInf.int vector list
  val <a href="#val-ehrhartpolynomial">EhrhartPolynomial</a> : Polytope.t -&gt; Rational.t vector
  val <a href="#val-ehrhartdeltavector">EhrhartDeltaVector</a> : Polytope.t -&gt; IntInf.int vector
  val <a href="#val-ehrhartseries">EhrhartSeries</a> : Polytope.t -&gt; Polytope.ehrhart_series
  val <a href="#val-standardsimplex">StandardSimplex</a> : int -&gt; Polytope.t
  val <a href="#val-crosspolytope">CrossPolytope</a> : int -&gt; Polytope.t
  val <a href="#val-hypercube">Hypercube</a> : int -&gt; Polytope.t
  val <a href="#val-reflexivepolygon">ReflexivePolygon</a> : int -&gt; Polytope.t
  val <a href="#val-reflexivepolytopefromdatabase">ReflexivePolytopeFromDatabase</a> : MathData.config * int * int -&gt; Polytope.t option
  val <a href="#val-polyhedron">Polyhedron</a> :
      {<a href="#fld-polyhedron.ambientdim">ambientDim</a> : int, <a href="#fld-polyhedron.vertices">vertices</a> : Rational.t vector list,
       <a href="#fld-polyhedron.rays">rays</a> : Rational.t vector list, <a href="#fld-polyhedron.lineality">lineality</a> : Rational.t vector list}
      -&gt; Polyhedron.t
  val <a href="#val-polyhedronwithinequalities">PolyhedronWithInequalities</a> :
      {<a href="#fld-polyhedronwithinequalities.ambientdim">ambientDim</a> : int, <a href="#fld-polyhedronwithinequalities.inequalities">inequalities</a> : Polytope.halfspace list, <a href="#fld-polyhedronwithinequalities.equations">equations</a> : Polytope.hyperplane list}
      -&gt; Polyhedron.t
  val <a href="#val-projection">Projection</a> : Polyhedron.t * int list -&gt; Polyhedron.t
end
</pre>

## Cones and fans

### <a name="val-cone"></a>`Cone`

```sml
val Cone : int * Rational.t vector list -> Cone.t
```

`Cone (d, rays)` constructs the cone generated by `rays` in `Q^d`.

**Equivalents** Magma V2.30 H156 [`Cone`](#val-cone).

### <a name="val-conewithinequalities"></a>`ConeWithInequalities`

```sml
val ConeWithInequalities : int * Rational.t vector list -> Cone.t
```

`ConeWithInequalities (d, normals)` constructs `{x in Q^d : a . x >= 0}`.

**Equivalents** Magma V2.30 H156 [`ConeWithInequalities`](#val-conewithinequalities).

### <a name="val-dualcone"></a>`DualCone`

```sml
val DualCone : Cone.t -> Cone.t
```

`DualCone c` computes the polar dual cone `C^*`.

**Equivalents** Magma V2.30 H156 `Dual`.

### <a name="val-conerays"></a>`ConeRays`

```sml
val ConeRays : Cone.t -> IntInf.int vector list
```

`ConeRays c` returns the minimal primitive extreme rays of `c`.

**Equivalents** Magma V2.30 H156 `Rays`, `MinimalRGenerators`.

### <a name="val-coneinequalities"></a>`ConeInequalities`

```sml
val ConeInequalities : Cone.t -> IntInf.int vector list
```

`ConeInequalities c` returns the minimal inward facet normals of `c`.

**Equivalents** Magma V2.30 H156 [`Inequalities`](#val-inequalities).

### <a name="val-ispointed"></a>`IsPointed`

```sml
val IsPointed : Cone.t -> bool
```

`IsPointed c` returns `true` iff `c` is strictly convex.

**Equivalents** Magma V2.30 H156 `IsStrictlyConvex`, [`IsPointed`](#val-ispointed).

### <a name="val-issimplicialcone"></a>`IsSimplicialCone`

```sml
val IsSimplicialCone : Cone.t -> bool
```

`IsSimplicialCone c` returns `true` iff cone `c` is simplicial.

**Equivalents** Magma V2.30 H156 [`IsSimplicial`](#val-issimplicial).

### <a name="val-issmoothcone"></a>`IsSmoothCone`

```sml
val IsSmoothCone : Cone.t -> bool
```

`IsSmoothCone c` returns `true` iff cone `c` is smooth (unimodular).

**Equivalents** Magma V2.30 H156 `IsNonsingular`, [`IsSmooth`](#val-issmooth).

### <a name="val-isgorensteincone"></a>`IsGorensteinCone`

```sml
val IsGorensteinCone : Cone.t -> bool
```

`IsGorensteinCone c` returns `true` iff cone `c` is Gorenstein.

**Equivalents** Magma V2.30 H156 `IsGorenstein`.

### <a name="val-hilbertbasis"></a>`HilbertBasis`

```sml
val HilbertBasis : Cone.t -> IntInf.int vector list
```

`HilbertBasis c` computes the unique minimal Hilbert basis of pointed cone `c`.

**Equivalents** Magma V2.30 H156 [`HilbertBasis`](#val-hilbertbasis).

### <a name="val-fan"></a>`Fan`

```sml
val Fan : int * Cone.t list -> Cone.fan
```

`Fan (d, cones)` constructs and validates a polyhedral fan in `Q^d`.

**Equivalents** Magma V2.30 H156 [`Fan`](#val-fan).

### <a name="val-iscompletefan"></a>`IsCompleteFan`

```sml
val IsCompleteFan : Cone.fan -> bool
```

`IsCompleteFan f` returns `true` iff fan `f` is complete.

**Equivalents** Magma V2.30 H156 `IsComplete`.

### <a name="val-starsubdivision"></a>`StarSubdivision`

```sml
val StarSubdivision : Cone.fan * IntInf.int vector -> Cone.fan
```

`StarSubdivision (f, ray)` subdivides fan `f` along lattice vector `ray`.

**Equivalents** Magma V2.30 H156 `Blowup`, [`StarSubdivision`](#val-starsubdivision).

## Convex polytopes and Ehrhart theory

### <a name="val-polytope"></a>`Polytope`

```sml
val Polytope : int * Rational.t vector list -> Polytope.t
```

`Polytope (d, pts)` builds `conv(pts)` in `Q^d`.

**Equivalents** Magma V2.30 H156 [`Polytope`](#val-polytope).

### <a name="val-polytopewithinequalities"></a>`PolytopeWithInequalities`

```sml
val PolytopeWithInequalities :
    {ambientDim : int, inequalities : Polytope.halfspace list, equations : Polytope.hyperplane list}
    -> Polytope.t
```

`PolytopeWithInequalities args` builds a bounded polytope from halfspaces and equations.

**Equivalents** Magma V2.30 H156 [`PolyhedronWithInequalities`](#val-polyhedronwithinequalities).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polytopewithinequalities.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-polytopewithinequalities.inequalities"></a>`inequalities` | `Polytope.halfspace list` |  |
| <a name="fld-polytopewithinequalities.equations"></a>`equations` | `Polytope.hyperplane list` |  |

### <a name="val-vertices"></a>`Vertices`

```sml
val Vertices : Polytope.t -> Rational.t vector list
```

`Vertices p` returns the sorted extreme vertices of polytope `p`.

**Equivalents** Magma V2.30 H156 [`Vertices`](#val-vertices).

### <a name="val-facets"></a>`Facets`

```sml
val Facets : Polytope.t -> Polytope.face list
```

`Facets p` returns the facet faces of polytope `p`.

**Equivalents** Magma V2.30 H156 [`Facets`](#val-facets).

### <a name="val-inequalities"></a>`Inequalities`

```sml
val Inequalities : Polytope.t -> Polytope.halfspace list
```

`Inequalities p` returns the minimal inward facet halfspaces of `p`.

**Equivalents** Magma V2.30 H156 [`Inequalities`](#val-inequalities).

### <a name="val-equations"></a>`Equations`

```sml
val Equations : Polytope.t -> Polytope.hyperplane list
```

`Equations p` returns the affine hull equations of `p`.

**Equivalents** Magma V2.30 H156 [`Equations`](#val-equations).

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : Polytope.t -> int
```

`Dimension p` returns the affine dimension of `p`.

**Equivalents** Magma V2.30 H156 [`Dimension`](#val-dimension).

### <a name="val-fvector"></a>`fVector`

```sml
val fVector : Polytope.t -> int list
```

`fVector p` returns `[f_0, ..., f_{d-1}]` for `p`.

**Equivalents** Magma V2.30 H156 [`fVector`](#val-fvector).

### <a name="val-issimplicial"></a>`IsSimplicial`

```sml
val IsSimplicial : Polytope.t -> bool
```

`IsSimplicial p` tests simpliciality of `p`.

**Equivalents** Magma V2.30 H156 [`IsSimplicial`](#val-issimplicial).

### <a name="val-issimple"></a>`IsSimple`

```sml
val IsSimple : Polytope.t -> bool
```

`IsSimple p` tests simplicity of `p`.

**Equivalents** Magma V2.30 H156 [`IsSimple`](#val-issimple).

### <a name="val-issmooth"></a>`IsSmooth`

```sml
val IsSmooth : Polytope.t -> bool
```

`IsSmooth p` tests Delzant smoothness of lattice polytope `p`.

**Equivalents** Magma V2.30 H156 [`IsSmooth`](#val-issmooth).

### <a name="val-isreflexive"></a>`IsReflexive`

```sml
val IsReflexive : Polytope.t -> bool
```

`IsReflexive p` tests reflexivity of lattice polytope `p`.

**Equivalents** Magma V2.30 H156 [`IsReflexive`](#val-isreflexive).

### <a name="val-iscanonical"></a>`IsCanonical`

```sml
val IsCanonical : Polytope.t -> bool
```

`IsCanonical p` tests whether `p` is a canonical Fano polytope.

**Equivalents** Magma V2.30 H156 [`IsCanonical`](#val-iscanonical).

### <a name="val-isterminal"></a>`IsTerminal`

```sml
val IsTerminal : Polytope.t -> bool
```

`IsTerminal p` tests whether `p` is a terminal Fano polytope.

**Equivalents** Magma V2.30 H156 [`IsTerminal`](#val-isterminal).

### <a name="val-polar"></a>`Polar`

```sml
val Polar : Polytope.t -> Polytope.t
```

`Polar p` computes the polar dual polytope `P^o`.

**Equivalents** Magma V2.30 H156 [`Polar`](#val-polar), `Dual`.

### <a name="val-minkowskisum"></a>`MinkowskiSum`

```sml
val MinkowskiSum : Polytope.t * Polytope.t -> Polytope.t
```

`MinkowskiSum (p1, p2)` computes `p1 + p2`.

**Equivalents** Magma V2.30 H156 [`MinkowskiSum`](#val-minkowskisum).

### <a name="val-meet"></a>`Meet`

```sml
val Meet : Polytope.t * Polytope.t -> Polytope.t
```

`Meet (p1, p2)` computes `p1 cap p2`.

**Equivalents** Magma V2.30 H156 `meet`.

### <a name="val-normalfan"></a>`NormalFan`

```sml
val NormalFan : Polytope.t -> Cone.fan
```

`NormalFan p` returns the inner normal fan of full-dimensional polytope `p`.

**Equivalents** Magma V2.30 H156 [`NormalFan`](#val-normalfan).

### <a name="val-triangulation"></a>`Triangulation`

```sml
val Triangulation : Polytope.t -> int list list
```

`Triangulation p` returns a pulling triangulation of `p`.

**Equivalents** Magma V2.30 H156 [`Triangulation`](#val-triangulation).

### <a name="val-volume"></a>`Volume`

```sml
val Volume : Polytope.t -> Rational.t
```

`Volume p` computes the exact rational volume of `p`.

**Equivalents** Magma V2.30 H156 [`Volume`](#val-volume).

### <a name="val-points"></a>`Points`

```sml
val Points : Polytope.t -> IntInf.int vector list
```

`Points p` enumerates all lattice points `p cap Z^d`.

**Equivalents** Magma V2.30 H156 [`Points`](#val-points).

### <a name="val-interiorpoints"></a>`InteriorPoints`

```sml
val InteriorPoints : Polytope.t -> IntInf.int vector list
```

`InteriorPoints p` enumerates all strictly relative-interior lattice points of `p`.

**Equivalents** Magma V2.30 H156 [`InteriorPoints`](#val-interiorpoints).

### <a name="val-boundarypoints"></a>`BoundaryPoints`

```sml
val BoundaryPoints : Polytope.t -> IntInf.int vector list
```

`BoundaryPoints p` enumerates all boundary lattice points of `p`.

**Equivalents** Magma V2.30 H156 [`BoundaryPoints`](#val-boundarypoints).

### <a name="val-ehrhartpolynomial"></a>`EhrhartPolynomial`

```sml
val EhrhartPolynomial : Polytope.t -> Rational.t vector
```

`EhrhartPolynomial p` computes ascending rational coefficients of the Ehrhart polynomial of `p`.

**Equivalents** Magma V2.30 H156 [`EhrhartPolynomial`](#val-ehrhartpolynomial).

### <a name="val-ehrhartdeltavector"></a>`EhrhartDeltaVector`

```sml
val EhrhartDeltaVector : Polytope.t -> IntInf.int vector
```

`EhrhartDeltaVector p` computes the integer Ehrhart `h*`\-vector of `p`.

**Equivalents** Magma V2.30 H156 [`EhrhartDeltaVector`](#val-ehrhartdeltavector).

### <a name="val-ehrhartseries"></a>`EhrhartSeries`

```sml
val EhrhartSeries : Polytope.t -> Polytope.ehrhart_series
```

`EhrhartSeries p` computes the rational Ehrhart generating series of `p`.

**Equivalents** Magma V2.30 H156 [`EhrhartSeries`](#val-ehrhartseries).

### <a name="val-standardsimplex"></a>`StandardSimplex`

```sml
val StandardSimplex : int -> Polytope.t
```

`StandardSimplex d` returns the unit `d`\-simplex.

**Equivalents** Magma V2.30 H156 [`StandardSimplex`](#val-standardsimplex).

### <a name="val-crosspolytope"></a>`CrossPolytope`

```sml
val CrossPolytope : int -> Polytope.t
```

`CrossPolytope d` returns the `d`\-dimensional cross-polytope.

**Equivalents** Magma V2.30 H156 [`CrossPolytope`](#val-crosspolytope).

### <a name="val-hypercube"></a>`Hypercube`

```sml
val Hypercube : int -> Polytope.t
```

`Hypercube d` returns the unit `d`\-cube `[0, 1]^d`.

### <a name="val-reflexivepolygon"></a>`ReflexivePolygon`

```sml
val ReflexivePolygon : int -> Polytope.t
```

`ReflexivePolygon k` returns the `k`\-th 2D reflexive lattice polygon (`1 <= k <= 16`).

**Equivalents** Magma V2.30 H156 `PolytopeReflexiveFanoDim2`.

### <a name="val-reflexivepolytopefromdatabase"></a>`ReflexivePolytopeFromDatabase`

```sml
val ReflexivePolytopeFromDatabase : MathData.config * int * int -> Polytope.t option
```

`ReflexivePolytopeFromDatabase (cfg, dim, id)` looks up a PALP/Kreuzer-Skarke polytope via [`MathTables.polytopeHook`](../../../math/data/sig/MATH_TABLES.md#val-polytopehook).

**Equivalents** Magma V2.30 H156 `ReflexivePolytopes`.

## General unbounded polyhedra

### <a name="val-polyhedron"></a>`Polyhedron`

```sml
val Polyhedron :
    {ambientDim : int, vertices : Rational.t vector list,
     rays : Rational.t vector list, lineality : Rational.t vector list}
    -> Polyhedron.t
```

`Polyhedron args` constructs general convex polyhedron `conv(V) + cone(R) + span(L)`.

**Equivalents** Magma V2.30 H156 [`Polyhedron`](#val-polyhedron).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polyhedron.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-polyhedron.vertices"></a>`vertices` | `Rational.t vector list` |  |
| <a name="fld-polyhedron.rays"></a>`rays` | `Rational.t vector list` |  |
| <a name="fld-polyhedron.lineality"></a>`lineality` | `Rational.t vector list` |  |

### <a name="val-polyhedronwithinequalities"></a>`PolyhedronWithInequalities`

```sml
val PolyhedronWithInequalities :
    {ambientDim : int, inequalities : Polytope.halfspace list, equations : Polytope.hyperplane list}
    -> Polyhedron.t
```

`PolyhedronWithInequalities args` constructs `{x : A*x >= b, E*x = rhs}` (possibly unbounded).

**Equivalents** Magma V2.30 H156 [`PolyhedronWithInequalities`](#val-polyhedronwithinequalities).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polyhedronwithinequalities.ambientdim"></a>`ambientDim` | `int` |  |
| <a name="fld-polyhedronwithinequalities.inequalities"></a>`inequalities` | `Polytope.halfspace list` |  |
| <a name="fld-polyhedronwithinequalities.equations"></a>`equations` | `Polytope.hyperplane list` |  |

### <a name="val-projection"></a>`Projection`

```sml
val Projection : Polyhedron.t * int list -> Polyhedron.t
```

`Projection (p, keepCoords)` projects polyhedron `p` onto 0-based coordinates `keepCoords`.

**Equivalents** Magma V2.30 H156 [`Projection`](#val-projection).

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_polyhedra\_sig.sml; do not edit.</sub>
