# signature MAGMA_SMP_CPX

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_SMP_CPX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_smp\_cpx\_sig.sml](../../../../../lib/compat/magma/geom/magma_smp_cpx_sig.sml) |

## Synopsis

```sml
signature MAGMA_SMP_CPX
structure MagmaSmpCpx :> MAGMA_SMP_CPX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaSmpCpx`](../str/MagmaSmpCpx.md) | Typed Magma V2.30 simplicial complex and homology facade (`H153`: `SmpCpx`), dispatching directly to `SimplicialCpx`. | [lib/compat/magma/geom/magma\_smp\_cpx.sml](../../../../../lib/compat/magma/geom/magma_smp_cpx.sml) |

Typed Magma V2.30 simplicial complex and homology facade (`H153`: `SmpCpx`),
wrapping [`SimplicialCpx`](../../../math/topology/str/SimplicialCpx.md).

**Equivalents** Magma V2.30 Handbook Chapter H153 (`SmpCpx`).

## Contents

[Construction and combinatorial invariants](#construction-and-combinatorial-invariants) &middot;
[Topological operations and standard complexes](#topological-operations-and-standard-complexes) &middot;
[Boundary matrices, homology, cohomology, and simplicial maps](#boundary-matrices-homology-cohomology-and-simplicial-maps)

## Interface

<pre>
signature MAGMA_SMP_CPX =
sig
  val <a href="#val-simplicialcomplex">SimplicialComplex</a> : SimplicialCpx.simplex list -&gt; SimplicialCpx.t
  val <a href="#val-facets">Facets</a> : SimplicialCpx.t -&gt; SimplicialCpx.simplex list
  val <a href="#val-vertices">Vertices</a> : SimplicialCpx.t -&gt; int list
  val <a href="#val-dimension">Dimension</a> : SimplicialCpx.t -&gt; int
  val <a href="#val-faces">Faces</a> : SimplicialCpx.t * int -&gt; SimplicialCpx.simplex list
  val <a href="#val-fvector">fVector</a> : SimplicialCpx.t -&gt; int list
  val <a href="#val-hvector">hVector</a> : SimplicialCpx.t -&gt; int list
  val <a href="#val-eulercharacteristic">EulerCharacteristic</a> : SimplicialCpx.t -&gt; int
  val <a href="#val-ispure">IsPure</a> : SimplicialCpx.t -&gt; bool
  val <a href="#val-isflagcomplex">IsFlagComplex</a> : SimplicialCpx.t -&gt; bool
  val <a href="#val-iscohenmacaulay">IsCohenMacaulay</a> : SimplicialCpx.t -&gt; bool
  val <a href="#val-link">Link</a> : SimplicialCpx.t * SimplicialCpx.simplex -&gt; SimplicialCpx.t
  val <a href="#val-star">Star</a> : SimplicialCpx.t * SimplicialCpx.simplex -&gt; SimplicialCpx.t
  val <a href="#val-prune">Prune</a> : SimplicialCpx.t * SimplicialCpx.simplex -&gt; SimplicialCpx.t
  val <a href="#val-cone">Cone</a> : SimplicialCpx.t -&gt; SimplicialCpx.t
  val <a href="#val-suspension">Suspension</a> : SimplicialCpx.t -&gt; SimplicialCpx.t
  val <a href="#val-join">Join</a> : SimplicialCpx.t * SimplicialCpx.t -&gt; SimplicialCpx.t
  val <a href="#val-product">Product</a> : SimplicialCpx.t * SimplicialCpx.t -&gt; SimplicialCpx.t
  val <a href="#val-barycentricsubdivision">BarycentricSubdivision</a> : SimplicialCpx.t -&gt; SimplicialCpx.t
  val <a href="#val-alexanderdual">AlexanderDual</a> : SimplicialCpx.t * int list -&gt; SimplicialCpx.t
  val <a href="#val-simplex">Simplex</a> : int -&gt; SimplicialCpx.t
  val <a href="#val-sphere">Sphere</a> : int -&gt; SimplicialCpx.t
  val <a href="#val-torus">Torus</a> : SimplicialCpx.t
  val <a href="#val-realprojectiveplane">RealProjectivePlane</a> : SimplicialCpx.t
  val <a href="#val-kleinbottle">KleinBottle</a> : SimplicialCpx.t
  val <a href="#val-lensspace">LensSpace</a> : int -&gt; SimplicialCpx.t
  val <a href="#val-ordercomplex">OrderComplex</a> : {<a href="#fld-ordercomplex.elements">elements</a> : int list, <a href="#fld-ordercomplex.relations">relations</a> : (int * int) list} -&gt; SimplicialCpx.t
  val <a href="#val-flagcomplex">FlagComplex</a> : (int * int list) list -&gt; SimplicialCpx.t
  val <a href="#val-boundarymatrix">BoundaryMatrix</a> : SimplicialCpx.t * int -&gt; IntMat.t
  val <a href="#val-sparseboundarymatrix">SparseBoundaryMatrix</a> : SimplicialCpx.t * int -&gt; IntInf.int SparseExactCore.csr
  val <a href="#val-homology">Homology</a> : SimplicialCpx.t * int -&gt; AbelianGroup.t
  val <a href="#val-reducedhomology">ReducedHomology</a> : SimplicialCpx.t * int -&gt; AbelianGroup.t
  val <a href="#val-cohomology">Cohomology</a> : SimplicialCpx.t * int -&gt; AbelianGroup.t
  val <a href="#val-homologyfield">HomologyField</a> : 'a RingCtx.field_ctx * SimplicialCpx.t * int -&gt; 'a VecSpace.t
  val <a href="#val-bettinumbers">BettiNumbers</a> : SimplicialCpx.t -&gt; int list
  val <a href="#val-simplicialmap">SimplicialMap</a> :
      {<a href="#fld-simplicialmap.src">src</a> : SimplicialCpx.t, <a href="#fld-simplicialmap.dst">dst</a> : SimplicialCpx.t, <a href="#fld-simplicialmap.vertexmap">vertexMap</a> : (int * int) list}
      -&gt; SimplicialCpx.simplicial_map
  val <a href="#val-inducedhomology">InducedHomology</a> :
      SimplicialCpx.simplicial_map * int -&gt; (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
end
</pre>

## Construction and combinatorial invariants

### <a name="val-simplicialcomplex"></a>`SimplicialComplex`

```sml
val SimplicialComplex : SimplicialCpx.simplex list -> SimplicialCpx.t
```

`SimplicialComplex facets` constructs a canonical simplicial complex from facet lists `facets`.

**Equivalents** Magma V2.30 H153 [`SimplicialComplex`](#val-simplicialcomplex).

### <a name="val-facets"></a>`Facets`

```sml
val Facets : SimplicialCpx.t -> SimplicialCpx.simplex list
```

`Facets c` returns the sorted inclusion-maximal facets of `c`.

**Equivalents** Magma V2.30 H153 [`Facets`](#val-facets).

### <a name="val-vertices"></a>`Vertices`

```sml
val Vertices : SimplicialCpx.t -> int list
```

`Vertices c` returns all distinct vertex labels of `c` in ascending order.

**Equivalents** Magma V2.30 H153 [`Vertices`](#val-vertices).

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : SimplicialCpx.t -> int
```

`Dimension c` returns the dimension of `c` (`~2` for void, `~1` for empty).

**Equivalents** Magma V2.30 H153 [`Dimension`](#val-dimension).

### <a name="val-faces"></a>`Faces`

```sml
val Faces : SimplicialCpx.t * int -> SimplicialCpx.simplex list
```

`Faces (c, k)` returns all `k`\-dimensional faces of `c`.

**Equivalents** Magma V2.30 H153 [`Faces`](#val-faces).

### <a name="val-fvector"></a>`fVector`

```sml
val fVector : SimplicialCpx.t -> int list
```

`fVector c` returns `[f_0, ..., f_d]` counting non-empty faces by dimension.

### <a name="val-hvector"></a>`hVector`

```sml
val hVector : SimplicialCpx.t -> int list
```

`hVector c` returns the combinatorial `h`\-vector of `c`.

### <a name="val-eulercharacteristic"></a>`EulerCharacteristic`

```sml
val EulerCharacteristic : SimplicialCpx.t -> int
```

`EulerCharacteristic c` returns the Euler characteristic of `c`.

**Equivalents** Magma V2.30 H153 [`EulerCharacteristic`](#val-eulercharacteristic).

### <a name="val-ispure"></a>`IsPure`

```sml
val IsPure : SimplicialCpx.t -> bool
```

`IsPure c` returns `true` iff all facets of `c` have the same dimension.

**Equivalents** Magma V2.30 H153 [`IsPure`](#val-ispure).

### <a name="val-isflagcomplex"></a>`IsFlagComplex`

```sml
val IsFlagComplex : SimplicialCpx.t -> bool
```

`IsFlagComplex c` returns `true` iff `c` is the clique complex of its 1-skeleton.

### <a name="val-iscohenmacaulay"></a>`IsCohenMacaulay`

```sml
val IsCohenMacaulay : SimplicialCpx.t -> bool
```

`IsCohenMacaulay c` tests whether `c` is Cohen-Macaulay over `Q`.

## Topological operations and standard complexes

### <a name="val-link"></a>`Link`

```sml
val Link : SimplicialCpx.t * SimplicialCpx.simplex -> SimplicialCpx.t
```

`Link (c, sigma)` returns the link of simplex `sigma` in `c`.

**Equivalents** Magma V2.30 H153 [`Link`](#val-link).

### <a name="val-star"></a>`Star`

```sml
val Star : SimplicialCpx.t * SimplicialCpx.simplex -> SimplicialCpx.t
```

`Star (c, sigma)` returns the closed star of simplex `sigma` in `c`.

**Equivalents** Magma V2.30 H153 [`Star`](#val-star).

### <a name="val-prune"></a>`Prune`

```sml
val Prune : SimplicialCpx.t * SimplicialCpx.simplex -> SimplicialCpx.t
```

`Prune (c, sigma)` deletes simplex `sigma` and its cofaces from `c`.

**Equivalents** Magma V2.30 H153 [`Prune`](#val-prune).

### <a name="val-cone"></a>`Cone`

```sml
val Cone : SimplicialCpx.t -> SimplicialCpx.t
```

`Cone c` forms the simplicial cone over `c`.

**Equivalents** Magma V2.30 H153 [`Cone`](#val-cone).

### <a name="val-suspension"></a>`Suspension`

```sml
val Suspension : SimplicialCpx.t -> SimplicialCpx.t
```

`Suspension c` forms the unreduced suspension of `c`.

**Equivalents** Magma V2.30 H153 [`Suspension`](#val-suspension).

### <a name="val-join"></a>`Join`

```sml
val Join : SimplicialCpx.t * SimplicialCpx.t -> SimplicialCpx.t
```

`Join (c1, c2)` forms the simplicial join `c1 * c2`.

**Equivalents** Magma V2.30 H153 [`Join`](#val-join).

### <a name="val-product"></a>`Product`

```sml
val Product : SimplicialCpx.t * SimplicialCpx.t -> SimplicialCpx.t
```

`Product (c1, c2)` forms the Cartesian simplicial product `c1 x c2`.

**Equivalents** Magma V2.30 H153 [`Product`](#val-product).

### <a name="val-barycentricsubdivision"></a>`BarycentricSubdivision`

```sml
val BarycentricSubdivision : SimplicialCpx.t -> SimplicialCpx.t
```

`BarycentricSubdivision c` returns the first barycentric subdivision of `c`.

**Equivalents** Magma V2.30 H153 [`BarycentricSubdivision`](#val-barycentricsubdivision).

### <a name="val-alexanderdual"></a>`AlexanderDual`

```sml
val AlexanderDual : SimplicialCpx.t * int list -> SimplicialCpx.t
```

`AlexanderDual (c, groundSet)` returns the combinatorial Alexander dual of `c`.

**Equivalents** Magma V2.30 H153 [`AlexanderDual`](#val-alexanderdual).

### <a name="val-simplex"></a>`Simplex`

```sml
val Simplex : int -> SimplicialCpx.t
```

`Simplex n` returns the standard `n`\-simplex.

**Equivalents** Magma V2.30 H153 [`Simplex`](#val-simplex).

### <a name="val-sphere"></a>`Sphere`

```sml
val Sphere : int -> SimplicialCpx.t
```

`Sphere n` returns the standard triangulation of `S^n`.

### <a name="val-torus"></a>`Torus`

```sml
val Torus : SimplicialCpx.t
```

Minimal 7-vertex triangulation of the 2-torus `T^2`.

**Equivalents** Magma V2.30 H153 [`Torus`](#val-torus).

### <a name="val-realprojectiveplane"></a>`RealProjectivePlane`

```sml
val RealProjectivePlane : SimplicialCpx.t
```

Minimal 6-vertex triangulation of `RP^2`.

**Equivalents** Magma V2.30 H153 [`RealProjectivePlane`](#val-realprojectiveplane).

### <a name="val-kleinbottle"></a>`KleinBottle`

```sml
val KleinBottle : SimplicialCpx.t
```

Minimal 8-vertex triangulation of the Klein bottle.

**Equivalents** Magma V2.30 H153 [`KleinBottle`](#val-kleinbottle).

### <a name="val-lensspace"></a>`LensSpace`

```sml
val LensSpace : int -> SimplicialCpx.t
```

`LensSpace p` returns a closed orientable 3-manifold triangulation of `L(p, 1)`.

**Equivalents** Magma V2.30 H153 [`LensSpace`](#val-lensspace).

### <a name="val-ordercomplex"></a>`OrderComplex`

```sml
val OrderComplex : {elements : int list, relations : (int * int) list} -> SimplicialCpx.t
```

`OrderComplex {elements, relations}` builds the order complex of a finite poset.

**Equivalents** Magma V2.30 H153 [`OrderComplex`](#val-ordercomplex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ordercomplex.elements"></a>`elements` | `int list` |  |
| <a name="fld-ordercomplex.relations"></a>`relations` | `(int * int) list` |  |

### <a name="val-flagcomplex"></a>`FlagComplex`

```sml
val FlagComplex : (int * int list) list -> SimplicialCpx.t
```

`FlagComplex adj` returns the flag (clique) complex of an undirected graph.

**Equivalents** Magma V2.30 H153 [`FlagComplex`](#val-flagcomplex).

## Boundary matrices, homology, cohomology, and simplicial maps

### <a name="val-boundarymatrix"></a>`BoundaryMatrix`

```sml
val BoundaryMatrix : SimplicialCpx.t * int -> IntMat.t
```

`BoundaryMatrix (c, k)` returns the dense integer `k`\-th boundary matrix of `c`.

**Equivalents** Magma V2.30 H153 [`BoundaryMatrix`](#val-boundarymatrix).

### <a name="val-sparseboundarymatrix"></a>`SparseBoundaryMatrix`

```sml
val SparseBoundaryMatrix : SimplicialCpx.t * int -> IntInf.int SparseExactCore.csr
```

`SparseBoundaryMatrix (c, k)` returns the sparse CSR integer `k`\-th boundary matrix of `c`.

### <a name="val-homology"></a>`Homology`

```sml
val Homology : SimplicialCpx.t * int -> AbelianGroup.t
```

`Homology (c, k)` computes integral homology `H_k(c; Z)` as an [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 H153 [`Homology`](#val-homology).

### <a name="val-reducedhomology"></a>`ReducedHomology`

```sml
val ReducedHomology : SimplicialCpx.t * int -> AbelianGroup.t
```

`ReducedHomology (c, k)` computes reduced integral homology `H~_k(c; Z)`.

**Equivalents** Magma V2.30 H153 [`Homology`](#val-homology).

### <a name="val-cohomology"></a>`Cohomology`

```sml
val Cohomology : SimplicialCpx.t * int -> AbelianGroup.t
```

`Cohomology (c, k)` computes integral cohomology `H^k(c; Z)` as an [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 H153 [`Cohomology`](#val-cohomology).

### <a name="val-homologyfield"></a>`HomologyField`

```sml
val HomologyField : 'a RingCtx.field_ctx * SimplicialCpx.t * int -> 'a VecSpace.t
```

`HomologyField (fctx, c, k)` computes field homology `H_k(c; K)` as a [`VecSpace.t`](../../../math/linalg/sig/VEC_SPACE.md#type-t).

**Equivalents** Magma V2.30 H153 [`Homology`](#val-homology).

### <a name="val-bettinumbers"></a>`BettiNumbers`

```sml
val BettiNumbers : SimplicialCpx.t -> int list
```

`BettiNumbers c` returns integral Betti numbers `[beta_0, ..., beta_d]` of `c`.

### <a name="val-simplicialmap"></a>`SimplicialMap`

```sml
val SimplicialMap :
    {src : SimplicialCpx.t, dst : SimplicialCpx.t, vertexMap : (int * int) list}
    -> SimplicialCpx.simplicial_map
```

`SimplicialMap {src, dst, vertexMap}` builds a validated simplicial map `src -> dst`.

**Equivalents** Magma V2.30 H153 [`SimplicialMap`](#val-simplicialmap).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simplicialmap.src"></a>`src` | `SimplicialCpx.t` |  |
| <a name="fld-simplicialmap.dst"></a>`dst` | `SimplicialCpx.t` |  |
| <a name="fld-simplicialmap.vertexmap"></a>`vertexMap` | `(int * int) list` |  |

### <a name="val-inducedhomology"></a>`InducedHomology`

```sml
val InducedHomology :
    SimplicialCpx.simplicial_map * int -> (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
```

`InducedHomology (f, k)` computes `H_k(f) : H_k(src; Z) -> H_k(dst; Z)`.

**Equivalents** Magma V2.30 H153 [`InducedHomology`](#val-inducedhomology).

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_smp\_cpx\_sig.sml; do not edit.</sub>
