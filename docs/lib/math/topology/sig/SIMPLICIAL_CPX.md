# signature SIMPLICIAL_CPX

[Algebraic Topology](../README.md) &rsaquo; Mathematics &rsaquo; **SIMPLICIAL_CPX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 87 of 87 entries documented |
| Tests | not listed |
| Source | [lib/math/topology/simplicial\_cpx\_sig.sml](../../../../../lib/math/topology/simplicial_cpx_sig.sml) |

## Synopsis

```sml
signature SIMPLICIAL_CPX
structure SimplicialCpx :> SIMPLICIAL_CPX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SimplicialCpx`](../str/SimplicialCpx.md) | Finite abstract simplicial complexes, combinatorial invariants, topological constructions, standard manifolds, exact sparse boundary matrices, integral and field homology/cohomology, and simplicial maps (Magma V2.30 Chapter H153). | [lib/math/topology/simplicial\_cpx.sml](../../../../../lib/math/topology/simplicial_cpx.sml) |

Finite abstract simplicial complexes, combinatorial invariants, topological
operations, standard manifolds, exact sparse boundary matrices, integral and
field homology/cohomology, and simplicial maps (Magma V2.30 Chapter `H153`).

Simplices are canonical strictly increasing lists of `int` vertex labels.
Complexes are stored immutably by sorted, deduplicated, inclusion-maximal
facets, distinguishing the void complex (`facets = []`, dimension `~2`) from
the empty complex `{[]}` (`facets = [[]]`, dimension `~1`). Boundary
matrices follow Rune's global row-vector action convention so `d_{k+1} * d_k = 0`.

**Equivalents** Magma V2.30 `H153` (`SimplicialComplex`, `Facets`, `Faces`,
`Dimension`, `EulerCharacteristic`, `Link`, `Star`, `Deletion`, `Cone`,
`Suspension`, `Join`, `Product`, `BarycentricSubdivision`, `AlexanderDual`,
`Homology`, `Cohomology`, `BoundaryMatrix`, `SimplicialMap`,
`InducedHomology`); Polymake `topaz::SimplicialComplex`.

## Contents

[Types](#types) &middot;
[Construction and canonicalization](#construction-and-canonicalization) &middot;
[Queries and combinatorial invariants](#queries-and-combinatorial-invariants) &middot;
[Topological operations and constructions](#topological-operations-and-constructions) &middot;
[Standard complexes, manifolds, posets, graphs, and metric filtrations](#standard-complexes-manifolds-posets-graphs-and-metric-filtrations) &middot;
[Boundary matrices and chain complexes](#boundary-matrices-and-chain-complexes) &middot;
[Exact integral and field homology and cohomology](#exact-integral-and-field-homology-and-cohomology) &middot;
[Simplicial maps and induced homology homomorphisms](#simplicial-maps-and-induced-homology-homomorphisms)

## Interface

<pre>
signature SIMPLICIAL_CPX =
sig
  type <a href="#type-simplex">simplex</a> = int list
  eqtype <a href="#type-t">t</a>
  type <a href="#type-simplicial_map">simplicial_map</a>
  val <a href="#val-void">void</a> : t
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-fromfacets">fromFacets</a> : simplex list -&gt; t
  val <a href="#val-normalize">normalize</a> : t -&gt; t
  val <a href="#val-shift">shift</a> : int * t -&gt; t
  val <a href="#val-relabel">relabel</a> : (int -&gt; int) * t -&gt; t
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-isvoid">isVoid</a> : t -&gt; bool
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-facets">facets</a> : t -&gt; simplex list
  val <a href="#val-vertices">vertices</a> : t -&gt; int list
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-hasface">hasFace</a> : t * simplex -&gt; bool
  val <a href="#val-faces">faces</a> : t -&gt; simplex list
  val <a href="#val-facesofdim">facesOfDim</a> : t * int -&gt; simplex list
  val <a href="#val-skeleton">skeleton</a> : t * int -&gt; t
  val <a href="#val-fvector">fVector</a> : t -&gt; int list
  val <a href="#val-hvector">hVector</a> : t -&gt; int list
  val <a href="#val-eulercharacteristic">eulerCharacteristic</a> : t -&gt; int
  val <a href="#val-reducedeulercharacteristic">reducedEulerCharacteristic</a> : t -&gt; int
  val <a href="#val-ispure">isPure</a> : t -&gt; bool
  val <a href="#val-isflagcomplex">isFlagComplex</a> : t -&gt; bool
  val <a href="#val-iscohenmacaulay">isCohenMacaulay</a> : t -&gt; bool
  val <a href="#val-iscohenmacaulayfield">isCohenMacaulayField</a> : 'a RingCtx.field_ctx -&gt; t -&gt; bool
  val <a href="#val-iscohenmacaulayz">isCohenMacaulayZ</a> : t -&gt; bool
  val <a href="#val-connectedcomponents">connectedComponents</a> : t -&gt; t list
  val <a href="#val-minimalnonfaces">minimalNonFaces</a> : t * int list -&gt; simplex list
  val <a href="#val-link">link</a> : t * simplex -&gt; t
  val <a href="#val-star">star</a> : t * simplex -&gt; t
  val <a href="#val-deletion">deletion</a> : t * simplex -&gt; t
  val <a href="#val-cone">cone</a> : t -&gt; t
  val <a href="#val-coneat">coneAt</a> : t * int -&gt; t
  val <a href="#val-suspension">suspension</a> : t -&gt; t
  val <a href="#val-join">join</a> : t * t -&gt; t
  val <a href="#val-product">product</a> : t * t -&gt; t
  val <a href="#val-union">union</a> : t * t -&gt; t
  val <a href="#val-intersection">intersection</a> : t * t -&gt; t
  val <a href="#val-barycentricsubdivision">barycentricSubdivision</a> : t -&gt; t
  val <a href="#val-alexanderdual">alexanderDual</a> : t * int list -&gt; t
  val <a href="#val-simplex">simplex</a> : int -&gt; t
  val <a href="#val-sphere">sphere</a> : int -&gt; t
  val <a href="#val-ball">ball</a> : int -&gt; t
  val <a href="#val-torus">torus</a> : t
  val <a href="#val-realprojectiveplane">realProjectivePlane</a> : t
  val <a href="#val-kleinbottle">kleinBottle</a> : t
  val <a href="#val-lensspace">lensSpace</a> : int -&gt; t
  val <a href="#val-lensspacepq">lensSpacePQ</a> : int * int -&gt; t
  val <a href="#val-ordercomplex">orderComplex</a> : {<a href="#fld-ordercomplex.elements">elements</a> : int list, <a href="#fld-ordercomplex.relations">relations</a> : (int * int) list} -&gt; t
  val <a href="#val-cliquecomplex">cliqueComplex</a> : (int * int list) list -&gt; t
  val <a href="#val-flagcomplex">flagComplex</a> : (int * int list) list -&gt; t
  val <a href="#val-vietorisrips">vietorisRips</a> : {<a href="#fld-vietorisrips.dist">dist</a> : Rational.t vector vector, <a href="#fld-vietorisrips.threshold">threshold</a> : Rational.t} -&gt; t
  val <a href="#val-boundarysparsez">boundarySparseZ</a> : t * int -&gt; IntInf.int SparseExactCore.csr
  val <a href="#val-augmentedboundarysparsez">augmentedBoundarySparseZ</a> : t * int -&gt; IntInf.int SparseExactCore.csr
  val <a href="#val-boundarydensez">boundaryDenseZ</a> : t * int -&gt; IntMat.t
  val <a href="#val-boundarysparsefield">boundarySparseField</a> : 'a RingCtx.field_ctx -&gt; t * int -&gt; 'a SparseExactCore.csr
  val <a href="#val-boundarydensefield">boundaryDenseField</a> : 'a RingCtx.field_ctx -&gt; t * int -&gt; 'a MatCtx.mat
  val <a href="#val-coboundarysparsez">coboundarySparseZ</a> : t * int -&gt; IntInf.int SparseExactCore.csr
  val <a href="#val-chaincomplexz">chainComplexZ</a> : t -&gt; ChainComplex.z_complex
  val <a href="#val-augmentedchaincomplexz">augmentedChainComplexZ</a> : t -&gt; ChainComplex.z_complex
  val <a href="#val-chaincomplexfield">chainComplexField</a> : 'a RingCtx.field_ctx -&gt; t -&gt; 'a ChainComplex.field_complex
  val <a href="#val-homologyz">homologyZ</a> : t * int -&gt; AbelianGroup.t
  val <a href="#val-reducedhomologyz">reducedHomologyZ</a> : t * int -&gt; AbelianGroup.t
  val <a href="#val-cohomologyz">cohomologyZ</a> : t * int -&gt; AbelianGroup.t
  val <a href="#val-reducedcohomologyz">reducedCohomologyZ</a> : t * int -&gt; AbelianGroup.t
  val <a href="#val-bettinumberz">bettiNumberZ</a> : t * int -&gt; int
  val <a href="#val-bettinumbersz">bettiNumbersZ</a> : t -&gt; int list
  val <a href="#val-bettinumberfield">bettiNumberField</a> : 'a RingCtx.field_ctx -&gt; t * int -&gt; int
  val <a href="#val-bettinumbersfield">bettiNumbersField</a> : 'a RingCtx.field_ctx -&gt; t -&gt; int list
  val <a href="#val-homologyfield">homologyField</a> : 'a RingCtx.field_ctx -&gt; t * int -&gt; 'a VecSpace.t
  val <a href="#val-reducedhomologyfield">reducedHomologyField</a> : 'a RingCtx.field_ctx -&gt; t * int -&gt; 'a VecSpace.t
  val <a href="#val-cohomologyfield">cohomologyField</a> : 'a RingCtx.field_ctx -&gt; t * int -&gt; 'a VecSpace.t
  val <a href="#val-reducedcohomologyfield">reducedCohomologyField</a> : 'a RingCtx.field_ctx -&gt; t * int -&gt; 'a VecSpace.t
  val <a href="#val-verifymap">verifyMap</a> : {<a href="#fld-verifymap.src">src</a> : t, <a href="#fld-verifymap.dst">dst</a> : t, <a href="#fld-verifymap.vertexmap">vertexMap</a> : (int * int) list} -&gt; bool
  val <a href="#val-simplicialmap">simplicialMap</a> : {<a href="#fld-simplicialmap.src">src</a> : t, <a href="#fld-simplicialmap.dst">dst</a> : t, <a href="#fld-simplicialmap.vertexmap">vertexMap</a> : (int * int) list} -&gt; simplicial_map
  val <a href="#val-mapsource">mapSource</a> : simplicial_map -&gt; t
  val <a href="#val-maptarget">mapTarget</a> : simplicial_map -&gt; t
  val <a href="#val-applyvertex">applyVertex</a> : simplicial_map * int -&gt; int
  val <a href="#val-applysimplex">applySimplex</a> : simplicial_map * simplex -&gt; simplex
  val <a href="#val-identitymap">identityMap</a> : t -&gt; simplicial_map
  val <a href="#val-composemap">composeMap</a> : simplicial_map * simplicial_map -&gt; simplicial_map
  val <a href="#val-chainmapz">chainMapZ</a> : simplicial_map -&gt; ChainComplex.z_chain_map
  val <a href="#val-chainmapfield">chainMapField</a> : 'a RingCtx.field_ctx -&gt; simplicial_map -&gt; 'a ChainComplex.field_chain_map
  val <a href="#val-inducedhomologyz">inducedHomologyZ</a> : simplicial_map * int -&gt; (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
  val <a href="#val-inducedhomologyfield">inducedHomologyField</a> :
      'a RingCtx.field_ctx -&gt; simplicial_map * int
      -&gt; {<a href="#fld-inducedhomologyfield.matrix">matrix</a> : 'a MatCtx.mat, <a href="#fld-inducedhomologyfield.hom">hom</a> : ('a vector, 'a vector) MathMap.hom}
end
</pre>

## Types

### <a name="type-simplex"></a>`simplex`

```sml
type simplex = int list
```

Canonical simplex represented as a strictly increasing list of vertex labels.

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable abstract simplicial complex stored by sorted inclusion-maximal facets.

### <a name="type-simplicial_map"></a>`simplicial_map`

```sml
type simplicial_map
```

Validated simplicial map `f : src -> dst` preserving simplices on vertices.

## Construction and canonicalization

### <a name="val-void"></a>`void`

```sml
val void : t
```

The void complex containing no simplices at all (`facets = []`, dimension `~2`).

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

The empty complex containing only the `(~1)`\-simplex `[]` (`facets = [[]]`, dimension `~1`).

### <a name="val-fromfacets"></a>`fromFacets`

```sml
val fromFacets : simplex list -> t
```

`fromFacets fs` builds a canonical simplicial complex from facet vertex lists `fs`.

Each input list is sorted and deduplicated, and redundant sub-faces are
removed so only inclusion-maximal facets remain. Passing `[]` returns [`void`](#val-void);
passing `[[]]` returns [`empty`](#val-empty).

**Equivalents** Magma V2.30 `SimplicialComplex`.

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : t -> t
```

`normalize c` canonically relabels the vertices of `c` in ascending order to `0 .. n - 1`.

### <a name="val-shift"></a>`shift`

```sml
val shift : int * t -> t
```

`shift (delta, c)` adds `delta` to every vertex label of `c`.

**Equivalents** Magma V2.30 `Shift`.

### <a name="val-relabel"></a>`relabel`

```sml
val relabel : (int -> int) * t -> t
```

`relabel (f, c)` applies an injective vertex relabeling `f` to `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `f` maps two distinct vertices of `c` to the same label.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (c1, c2)` returns `true` iff `c1` and `c2` have identical canonical facet sets.

## Queries and combinatorial invariants

### <a name="val-isvoid"></a>`isVoid`

```sml
val isVoid : t -> bool
```

`isVoid c` returns `true` iff `c` has no simplices at all (`facets c = []`).

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty c` returns `true` iff `c` is the empty complex `{[]}` (`facets c = [[]]`).

### <a name="val-facets"></a>`facets`

```sml
val facets : t -> simplex list
```

`facets c` returns the sorted canonical inclusion-maximal facets of `c`.

**Equivalents** Magma V2.30 `Facets`.

### <a name="val-vertices"></a>`vertices`

```sml
val vertices : t -> int list
```

`vertices c` returns all distinct vertex labels of `c` in strictly ascending order.

**Equivalents** Magma V2.30 `Vertices`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension c` returns the dimension of `c` (`~2` for [`void`](#val-void), `~1` for [`empty`](#val-empty), else max facet size minus 1).

**Equivalents** Magma V2.30 `Dimension`.

### <a name="val-hasface"></a>`hasFace`

```sml
val hasFace : t * simplex -> bool
```

`hasFace (c, sigma)` returns `true` iff the canonicalized simplex `sigma` is a face of `c`.

### <a name="val-faces"></a>`faces`

```sml
val faces : t -> simplex list
```

`faces c` returns all non-empty faces of `c` ordered by ascending dimension then lexicographically.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if total face count exceeds internal limits.

**Equivalents** Magma V2.30 `Faces`.

### <a name="val-facesofdim"></a>`facesOfDim`

```sml
val facesOfDim : t * int -> simplex list
```

`facesOfDim (c, k)` returns all `k`\-dimensional faces of `c` in canonical lexicographic order.

Returns `[[]]` for `k = ~1` on non-void `c`, and `[]` for `k < ~1` or `k > dimension c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the face count exceeds internal limits.

**Equivalents** Magma V2.30 `Faces`.

### <a name="val-skeleton"></a>`skeleton`

```sml
val skeleton : t * int -> t
```

`skeleton (c, k)` returns the `k`\-skeleton of `c` containing all faces of dimension `<= k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if intermediate face counts exceed internal limits.

**Equivalents** Magma V2.30 `Skeleton`.

### <a name="val-fvector"></a>`fVector`

```sml
val fVector : t -> int list
```

`fVector c` returns `[f_0, f_1, ..., f_d]` counting non-empty faces by dimension (`[]` if `dimension c < 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if total face count exceeds internal limits.

**Equivalents** Polymake `F_VECTOR`.

### <a name="val-hvector"></a>`hVector`

```sml
val hVector : t -> int list
```

`hVector c` returns `[h_0, ..., h_{d+1}]` defined with `f_{-1} = 1` (`[1]` for [`empty`](#val-empty), `[]` for [`void`](#val-void)).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if total face count exceeds internal limits.

**Equivalents** Polymake `H_VECTOR`.

### <a name="val-eulercharacteristic"></a>`eulerCharacteristic`

```sml
val eulerCharacteristic : t -> int
```

`eulerCharacteristic c` returns `sum_{k >= 0} (-1)^k * f_k` (`0` for [`void`](#val-void) and [`empty`](#val-empty)).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if total face count exceeds internal limits.

**Equivalents** Magma V2.30 `EulerCharacteristic`.

### <a name="val-reducedeulercharacteristic"></a>`reducedEulerCharacteristic`

```sml
val reducedEulerCharacteristic : t -> int
```

`reducedEulerCharacteristic c` returns `sum_{k >= ~1} (-1)^k * f_k` (`~1` for [`empty`](#val-empty), `0` for [`void`](#val-void)).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if total face count exceeds internal limits.

### <a name="val-ispure"></a>`isPure`

```sml
val isPure : t -> bool
```

`isPure c` returns `true` iff all facets of `c` have equal dimension.

**Equivalents** Magma V2.30 `IsPure`.

### <a name="val-isflagcomplex"></a>`isFlagComplex`

```sml
val isFlagComplex : t -> bool
```

`isFlagComplex c` returns `true` iff `c` equals the clique complex of its 1-skeleton.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if maximal clique enumeration exceeds internal limits.

**Equivalents** Polymake `FLAG`.

### <a name="val-iscohenmacaulay"></a>`isCohenMacaulay`

```sml
val isCohenMacaulay : t -> bool
```

`isCohenMacaulay c` tests whether `c` is Cohen-Macaulay over `Q` via Reisner's criterion on all face links.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if face or sparse rank budgets are exceeded.

**Equivalents** Polymake `COHEN_MACAULAY`.

### <a name="val-iscohenmacaulayfield"></a>`isCohenMacaulayField`

```sml
val isCohenMacaulayField : 'a RingCtx.field_ctx -> t -> bool
```

`isCohenMacaulayField ctx c` tests whether `c` is Cohen-Macaulay over field `ctx` via Reisner's criterion.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if face or sparse rank budgets are exceeded.

### <a name="val-iscohenmacaulayz"></a>`isCohenMacaulayZ`

```sml
val isCohenMacaulayZ : t -> bool
```

`isCohenMacaulayZ c` tests whether `c` is Cohen-Macaulay over `Z` via Reisner's criterion on integral homology.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if face or sparse SNF budgets are exceeded.

### <a name="val-connectedcomponents"></a>`connectedComponents`

```sml
val connectedComponents : t -> t list
```

`connectedComponents c` partitions `c` into its connected component subcomplexes in ascending vertex order.

**Equivalents** Magma V2.30 `ConnectedComponents`.

### <a name="val-minimalnonfaces"></a>`minimalNonFaces`

```sml
val minimalNonFaces : t * int list -> simplex list
```

`minimalNonFaces (c, groundSet)` returns the inclusion-minimal subsets of `groundSet` not in `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` contains a vertex outside `groundSet`, or `Budget` if oversized.

## Topological operations and constructions

### <a name="val-link"></a>`link`

```sml
val link : t * simplex -> t
```

`link (c, sigma)` returns the link `{tau in c : tau cap sigma = {} and tau cup sigma in c}`.

Returns [`void`](#val-void) when `sigma` is not a face of `c`, `c` when `sigma = []`, and [`empty`](#val-empty) when `sigma` is a facet.

**Equivalents** Magma V2.30 `Link`.

### <a name="val-star"></a>`star`

```sml
val star : t * simplex -> t
```

`star (c, sigma)` returns the closed star generated by all facets of `c` containing `sigma`.

Returns [`void`](#val-void) when `sigma` is not a face of `c`, and `c` when `sigma = []`.

**Equivalents** Magma V2.30 `Star`.

### <a name="val-deletion"></a>`deletion`

```sml
val deletion : t * simplex -> t
```

`deletion (c, sigma)` returns the deletion `{tau in c : not (sigma subset tau)}` of `sigma` from `c`.

**Equivalents** Magma V2.30 `Prune`, `Deletion`.

### <a name="val-cone"></a>`cone`

```sml
val cone : t -> t
```

`cone c` forms the cone over `c` with a fresh apex vertex `maxVertex c + 1` (or `0` if vertexless).

**Equivalents** Magma V2.30 `Cone`.

### <a name="val-coneat"></a>`coneAt`

```sml
val coneAt : t * int -> t
```

`coneAt (c, apex)` forms the cone over `c` with explicit apex vertex `apex`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `apex` is already a vertex of `c`.

### <a name="val-suspension"></a>`suspension`

```sml
val suspension : t -> t
```

`suspension c` forms the unreduced suspension `S^0 * c` with two fresh apex vertices.

**Equivalents** Magma V2.30 `Suspension`.

### <a name="val-join"></a>`join`

```sml
val join : t * t -> t
```

`join (c1, c2)` forms the simplicial join `c1 * c2`, shifting `c2` if vertex sets overlap.

Preserves vertex labels of both operands when their vertex sets are already
disjoint; otherwise shifts `c2` strictly above `maxVertex c1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the product facet count exceeds internal limits.

**Equivalents** Magma V2.30 `Join`.

### <a name="val-product"></a>`product`

```sml
val product : t * t -> t
```

`product (c1, c2)` forms the ordered Cartesian simplicial product `c1 x c2` with canonical vertex labels.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the triangulated facet count exceeds internal limits.

**Equivalents** Magma V2.30 `Product`.

### <a name="val-union"></a>`union`

```sml
val union : t * t -> t
```

`union (c1, c2)` returns the union of face lattices `c1 cup c2`.

**Equivalents** Magma V2.30 `+` on complexes.

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : t * t -> t
```

`intersection (c1, c2)` returns the intersection of face lattices `c1 cap c2`.

**Equivalents** Magma V2.30 `meet` on complexes.

### <a name="val-barycentricsubdivision"></a>`barycentricSubdivision`

```sml
val barycentricSubdivision : t -> t
```

`barycentricSubdivision c` returns the first barycentric subdivision (order complex of non-empty faces of `c`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the subdivided facet count exceeds internal limits.

**Equivalents** Magma V2.30 `BarycentricSubdivision`.

### <a name="val-alexanderdual"></a>`alexanderDual`

```sml
val alexanderDual : t * int list -> t
```

`alexanderDual (c, groundSet)` returns the combinatorial Alexander dual `{sigma subset V : (V \ sigma) not in c}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` contains a vertex outside `groundSet`, or `Budget` if oversized.

**Equivalents** Magma V2.30 `AlexanderDual`.

## Standard complexes, manifolds, posets, graphs, and metric filtrations

### <a name="val-simplex"></a>`simplex`

```sml
val simplex : int -> t
```

`simplex n` returns the standard `n`\-simplex on vertices `0 .. n` ([`empty`](#val-empty) for `n = ~1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < ~1` or `Budget` if `n` exceeds internal limits.

**Equivalents** Magma V2.30 `Simplex`.

### <a name="val-sphere"></a>`sphere`

```sml
val sphere : int -> t
```

`sphere n` returns the boundary of the `(n + 1)`\-simplex triangulating `S^n` ([`empty`](#val-empty) for `n = ~1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < ~1` or `Budget` if `n` exceeds internal limits.

**Equivalents** Magma V2.30 `Boundary` of `Simplex`.

### <a name="val-ball"></a>`ball`

```sml
val ball : int -> t
```

`ball n` returns the standard `n`\-ball (`simplex n`) for `n >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `Budget` if `n` exceeds internal limits.

### <a name="val-torus"></a>`torus`

```sml
val torus : t
```

Minimal 7-vertex, 21-edge, 14-triangle triangulation of the 2-torus `T^2`.

**Equivalents** Magma V2.30 `Torus`; Polymake [`torus`](#val-torus).

### <a name="val-realprojectiveplane"></a>`realProjectivePlane`

```sml
val realProjectivePlane : t
```

Minimal 6-vertex, 15-edge, 10-triangle triangulation of the real projective plane `RP^2`.

**Equivalents** Magma V2.30 `RealProjectivePlane`; Polymake `real_projective_plane`.

### <a name="val-kleinbottle"></a>`kleinBottle`

```sml
val kleinBottle : t
```

Minimal 8-vertex, 24-edge, 16-triangle manifold triangulation of the Klein bottle.

**Equivalents** Magma V2.30 `KleinBottle`; Polymake `klein_bottle`.

### <a name="val-lensspace"></a>`lensSpace`

```sml
val lensSpace : int -> t
```

`lensSpace p` returns a closed orientable 3-manifold triangulation of the lens space `L(p, 1)` for `p >= 2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p < 2` or `Budget` if `p` exceeds internal limits.

**Equivalents** Magma V2.30 `LensSpace`.

### <a name="val-lensspacepq"></a>`lensSpacePQ`

```sml
val lensSpacePQ : int * int -> t
```

`lensSpacePQ (p, q)` returns a closed orientable 3-manifold triangulation of `L(p, q)` for `p >= 2`, `gcd(p, q) = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p < 2` or `gcd(p, q) <> 1`, or `Budget` if `p` is oversized.

### <a name="val-ordercomplex"></a>`orderComplex`

```sml
val orderComplex : {elements : int list, relations : (int * int) list} -> t
```

`orderComplex {elements, relations}` builds the order complex of chains in a finite poset.

Each pair `(a, b)` in `relations` asserts `a <= b`; reflexive pairs are ignored.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if an edge names an unknown element or induces a cycle, or `Budget`.

**Equivalents** Magma V2.30 `OrderComplex`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ordercomplex.elements"></a>`elements` | `int list` |  |
| <a name="fld-ordercomplex.relations"></a>`relations` | `(int * int) list` |  |

### <a name="val-cliquecomplex"></a>`cliqueComplex`

```sml
val cliqueComplex : (int * int list) list -> t
```

`cliqueComplex adj` returns the clique (flag) complex of the undirected simple graph given by adjacency list `adj`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if maximal clique count exceeds internal limits.

**Equivalents** Magma V2.30 `FlagComplex`; Polymake `clique_complex`.

### <a name="val-flagcomplex"></a>`flagComplex`

```sml
val flagComplex : (int * int list) list -> t
```

`flagComplex adj` returns the flag (clique) complex of the undirected simple graph given by adjacency list `adj`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if maximal clique count exceeds internal limits.

**Equivalents** Magma V2.30 `FlagComplex`.

### <a name="val-vietorisrips"></a>`vietorisRips`

```sml
val vietorisRips : {dist : Rational.t vector vector, threshold : Rational.t} -> t
```

`vietorisRips {dist, threshold}` builds the Vietoris-Rips complex of symmetric rational distances `<= threshold`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Budget` on invalid inputs or oversized output.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vietorisrips.dist"></a>`dist` | `Rational.t vector vector` |  |
| <a name="fld-vietorisrips.threshold"></a>`threshold` | `Rational.t` |  |

## Boundary matrices and chain complexes

### <a name="val-boundarysparsez"></a>`boundarySparseZ`

```sml
val boundarySparseZ : t * int -> IntInf.int SparseExactCore.csr
```

`boundarySparseZ (c, k)` returns the sparse `f_k`\-by-`f_{k-1}` integer boundary matrix `d_k` in row-action form.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if face counts exceed internal limits.

**Equivalents** Magma V2.30 `BoundaryMatrix`.

### <a name="val-augmentedboundarysparsez"></a>`augmentedBoundarySparseZ`

```sml
val augmentedBoundarySparseZ : t * int -> IntInf.int SparseExactCore.csr
```

`augmentedBoundarySparseZ (c, k)` returns the sparse integer boundary matrix of the augmented chain complex.

At `k = 0` on non-void `c`, returns the `f_0`\-by-`1` augmentation column of ones mapping every vertex to `[]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if face counts exceed internal limits.

### <a name="val-boundarydensez"></a>`boundaryDenseZ`

```sml
val boundaryDenseZ : t * int -> IntMat.t
```

`boundaryDenseZ (c, k)` returns the dense [`IntMat.t`](../../linalg/sig/INT_MAT.md#type-t) boundary matrix `d_k : C_k -> C_{k-1}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if matrix dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `BoundaryMatrix`.

### <a name="val-boundarysparsefield"></a>`boundarySparseField`

```sml
val boundarySparseField : 'a RingCtx.field_ctx -> t * int -> 'a SparseExactCore.csr
```

`boundarySparseField ctx (c, k)` returns the sparse boundary matrix `d_k` over field `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if face counts exceed internal limits.

### <a name="val-boundarydensefield"></a>`boundaryDenseField`

```sml
val boundaryDenseField : 'a RingCtx.field_ctx -> t * int -> 'a MatCtx.mat
```

`boundaryDenseField ctx (c, k)` returns the dense [`MatCtx.mat`](../../linalg/sig/MAT_CTX.md#type-mat) boundary matrix `d_k` over field `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if matrix dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

### <a name="val-coboundarysparsez"></a>`coboundarySparseZ`

```sml
val coboundarySparseZ : t * int -> IntInf.int SparseExactCore.csr
```

`coboundarySparseZ (c, k)` returns the sparse `f_k`\-by-`f_{k+1}` integer coboundary matrix `delta^k = (d_{k+1})^T`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if face counts exceed internal limits.

### <a name="val-chaincomplexz"></a>`chainComplexZ`

```sml
val chainComplexZ : t -> ChainComplex.z_complex
```

`chainComplexZ c` constructs the unreduced integral [`ChainComplex.z_complex`](../../linalg/sig/CHAIN_COMPLEX.md#type-z_complex) of `c` in degrees `0 .. dimension c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if dense dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `BoundaryMap`.

### <a name="val-augmentedchaincomplexz"></a>`augmentedChainComplexZ`

```sml
val augmentedChainComplexZ : t -> ChainComplex.z_complex
```

`augmentedChainComplexZ c` constructs the augmented integral [`ChainComplex.z_complex`](../../linalg/sig/CHAIN_COMPLEX.md#type-z_complex) in degrees `~1 .. dimension c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if dense dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

### <a name="val-chaincomplexfield"></a>`chainComplexField`

```sml
val chainComplexField : 'a RingCtx.field_ctx -> t -> 'a ChainComplex.field_complex
```

`chainComplexField ctx c` constructs the unreduced field [`ChainComplex.field_complex`](../../linalg/sig/CHAIN_COMPLEX.md#type-field_complex) of `c` over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if dense dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

## Exact integral and field homology and cohomology

### <a name="val-homologyz"></a>`homologyZ`

```sml
val homologyZ : t * int -> AbelianGroup.t
```

`homologyZ (c, k)` computes exact integral homology `H_k(c; Z)` as a canonical [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

Uses exact sparse Smith Normal Form ([`SparseExactCore.sparseSnfInt`](../../../sparse-exact/sig/SPARSE_EXACT_CORE.md#val-sparsesnfint)) and
sparse rational rank so torsion invariants are returned in ascending
divisibility order `d_1 | ... | d_m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse solver limits are exceeded.

**Equivalents** Magma V2.30 `Homology`.

### <a name="val-reducedhomologyz"></a>`reducedHomologyZ`

```sml
val reducedHomologyZ : t * int -> AbelianGroup.t
```

`reducedHomologyZ (c, k)` computes reduced integral homology `H~_k(c; Z)` (including `k = ~1`) as [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse solver limits are exceeded.

**Equivalents** Magma V2.30 `Homology`; Polymake `HOMOLOGY`.

### <a name="val-cohomologyz"></a>`cohomologyZ`

```sml
val cohomologyZ : t * int -> AbelianGroup.t
```

`cohomologyZ (c, k)` computes exact integral cohomology `H^k(c; Z)` via dual coboundaries as [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse solver limits are exceeded.

**Equivalents** Magma V2.30 `Cohomology`.

### <a name="val-reducedcohomologyz"></a>`reducedCohomologyZ`

```sml
val reducedCohomologyZ : t * int -> AbelianGroup.t
```

`reducedCohomologyZ (c, k)` computes reduced integral cohomology `H~^k(c; Z)` (including `k = ~1`) as [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse solver limits are exceeded.

### <a name="val-bettinumberz"></a>`bettiNumberZ`

```sml
val bettiNumberZ : t * int -> int
```

`bettiNumberZ (c, k)` returns the `k`\-th integral Betti number (free rank of `H_k(c; Z)`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse rank limits are exceeded.

### <a name="val-bettinumbersz"></a>`bettiNumbersZ`

```sml
val bettiNumbersZ : t -> int list
```

`bettiNumbersZ c` returns `[beta_0, ..., beta_d]` over `Z` (`[]` when `dimension c < 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse rank limits are exceeded.

### <a name="val-bettinumberfield"></a>`bettiNumberField`

```sml
val bettiNumberField : 'a RingCtx.field_ctx -> t * int -> int
```

`bettiNumberField ctx (c, k)` returns `dim_K H_k(c; K)` over field `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse rank limits are exceeded.

### <a name="val-bettinumbersfield"></a>`bettiNumbersField`

```sml
val bettiNumbersField : 'a RingCtx.field_ctx -> t -> int list
```

`bettiNumbersField ctx c` returns `[beta_0, ..., beta_d]` over field `ctx` (`[]` when `dimension c < 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse rank limits are exceeded.

### <a name="val-homologyfield"></a>`homologyField`

```sml
val homologyField : 'a RingCtx.field_ctx -> t * int -> 'a VecSpace.t
```

`homologyField ctx (c, k)` computes exact field homology `H_k(c; K)` as an abstract [`VecSpace.t`](../../linalg/sig/VEC_SPACE.md#type-t) over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse rank limits are exceeded.

**Equivalents** Magma V2.30 `Homology`.

### <a name="val-reducedhomologyfield"></a>`reducedHomologyField`

```sml
val reducedHomologyField : 'a RingCtx.field_ctx -> t * int -> 'a VecSpace.t
```

`reducedHomologyField ctx (c, k)` computes reduced field homology `H~_k(c; K)` as a [`VecSpace.t`](../../linalg/sig/VEC_SPACE.md#type-t) over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse rank limits are exceeded.

### <a name="val-cohomologyfield"></a>`cohomologyField`

```sml
val cohomologyField : 'a RingCtx.field_ctx -> t * int -> 'a VecSpace.t
```

`cohomologyField ctx (c, k)` computes exact field cohomology `H^k(c; K)` via transposed coboundaries as [`VecSpace.t`](../../linalg/sig/VEC_SPACE.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse rank limits are exceeded.

**Equivalents** Magma V2.30 `Cohomology`.

### <a name="val-reducedcohomologyfield"></a>`reducedCohomologyField`

```sml
val reducedCohomologyField : 'a RingCtx.field_ctx -> t * int -> 'a VecSpace.t
```

`reducedCohomologyField ctx (c, k)` computes reduced field cohomology `H~^k(c; K)` as a [`VecSpace.t`](../../linalg/sig/VEC_SPACE.md#type-t) over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if sparse rank limits are exceeded.

## Simplicial maps and induced homology homomorphisms

### <a name="val-verifymap"></a>`verifyMap`

```sml
val verifyMap : {src : t, dst : t, vertexMap : (int * int) list} -> bool
```

`verifyMap {src, dst, vertexMap}` checks whether `vertexMap` defines a valid simplicial map `src -> dst`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifymap.src"></a>`src` | `t` |  |
| <a name="fld-verifymap.dst"></a>`dst` | `t` |  |
| <a name="fld-verifymap.vertexmap"></a>`vertexMap` | `(int * int) list` |  |

### <a name="val-simplicialmap"></a>`simplicialMap`

```sml
val simplicialMap : {src : t, dst : t, vertexMap : (int * int) list} -> simplicial_map
```

`simplicialMap {src, dst, vertexMap}` constructs a validated simplicial map `src -> dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `vertexMap` fails consistency or does not preserve all facets.

**Equivalents** Magma V2.30 `SimplicialMap`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simplicialmap.src"></a>`src` | `t` |  |
| <a name="fld-simplicialmap.dst"></a>`dst` | `t` |  |
| <a name="fld-simplicialmap.vertexmap"></a>`vertexMap` | `(int * int) list` |  |

### <a name="val-mapsource"></a>`mapSource`

```sml
val mapSource : simplicial_map -> t
```

`mapSource f` returns the source simplicial complex of `f`.

### <a name="val-maptarget"></a>`mapTarget`

```sml
val mapTarget : simplicial_map -> t
```

`mapTarget f` returns the target simplicial complex of `f`.

### <a name="val-applyvertex"></a>`applyVertex`

```sml
val applyVertex : simplicial_map * int -> int
```

`applyVertex (f, v)` returns the image vertex `f(v)` in `mapTarget f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v` is not a vertex of `mapSource f`.

### <a name="val-applysimplex"></a>`applySimplex`

```sml
val applySimplex : simplicial_map * simplex -> simplex
```

`applySimplex (f, sigma)` returns the canonical sorted image simplex `f(sigma)` in `mapTarget f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sigma` is not a face of `mapSource f`.

### <a name="val-identitymap"></a>`identityMap`

```sml
val identityMap : t -> simplicial_map
```

`identityMap c` returns the identity simplicial map `id : c -> c`.

### <a name="val-composemap"></a>`composeMap`

```sml
val composeMap : simplicial_map * simplicial_map -> simplicial_map
```

`composeMap (f, g)` composes `f : A -> B` followed by `g : B -> C` (`v |-> g(f(v))`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mapTarget f` differs from `mapSource g`.

### <a name="val-chainmapz"></a>`chainMapZ`

```sml
val chainMapZ : simplicial_map -> ChainComplex.z_chain_map
```

`chainMapZ f` constructs the oriented integral chain map `f_# : C_*(src; Z) -> C_*(dst; Z)`.

Degenerate simplices map to zero; non-degenerate images carry the sorting
permutation sign so `d^src_k * f_{k-1} = f_k * d^dst_k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if dense dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

### <a name="val-chainmapfield"></a>`chainMapField`

```sml
val chainMapField : 'a RingCtx.field_ctx -> simplicial_map -> 'a ChainComplex.field_chain_map
```

`chainMapField ctx f` constructs the oriented field chain map `f_# : C_*(src; K) -> C_*(dst; K)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if dense dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

### <a name="val-inducedhomologyz"></a>`inducedHomologyZ`

```sml
val inducedHomologyZ : simplicial_map * int -> (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
```

`inducedHomologyZ (f, k)` computes the induced homomorphism `H_k(f) : H_k(src; Z) -> H_k(dst; Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if dense dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `InducedHomology`.

### <a name="val-inducedhomologyfield"></a>`inducedHomologyField`

```sml
val inducedHomologyField :
    'a RingCtx.field_ctx -> simplicial_map * int
    -> {matrix : 'a MatCtx.mat, hom : ('a vector, 'a vector) MathMap.hom}
```

`inducedHomologyField ctx (f, k)` computes the induced linear map `H_k(f) : H_k(src; K) -> H_k(dst; K)` and its matrix.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if dense dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `InducedHomology`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inducedhomologyfield.matrix"></a>`matrix` | `'a MatCtx.mat` |  |
| <a name="fld-inducedhomologyfield.hom"></a>`hom` | `('a vector, 'a vector) MathMap.hom` |  |

---

<sub>Generated by runedoc from lib/math/topology/simplicial\_cpx\_sig.sml; do not edit.</sub>
