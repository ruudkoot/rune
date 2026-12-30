# signature DESIGN

[Algebraic Combinatorics](../README.md) &rsaquo; Mathematics &rsaquo; **DESIGN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/math/comb/design\_sig.sml](../../../../../lib/math/comb/design_sig.sml) |

## Synopsis

```sml
signature DESIGN
structure Design :> DESIGN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Design`](../str/Design.md) | Finite incidence structures, t-(v, k, lambda) block designs, Steiner and Witt designs, difference sets, derived/residual/dual constructions, resolutions, incidence/block graphs, and nauty automorphism groups. | [lib/math/comb/design.sml](../../../../../lib/math/comb/design.sml) |

Finite incidence structures, t-(v, k, lambda) block designs, Steiner and
Witt designs, difference sets, derived/residual/dual constructions,
resolutions, incidence/block graphs, and nauty automorphism groups.

**Equivalents** Magma V2.30 `IncidenceStructure`, [`Design`](../str/Design.md), `IsDesign`,
`Parameters`, `IncidenceMatrix`, `Dual`, `Complement`, `Contraction`,
`Residual`, `DifferenceSet`, `WittDesign`, `BlockGraph`, `IncidenceGraph`,
`Resolutions`, `AutomorphismGroup`, `IsIsomorphic`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Inspection and t-design tests](#inspection-and-t-design-tests) &middot;
[Derived structures and associated graphs](#derived-structures-and-associated-graphs) &middot;
[Resolutions, canonical form, and automorphisms](#resolutions-canonical-form-and-automorphisms)

## Interface

<pre>
signature DESIGN =
sig
  eqtype <a href="#type-t">t</a>
  type <a href="#type-design_params">design_params</a> = {
    <a href="#fld-design_params.t">t</a> : int,
    <a href="#fld-design_params.v">v</a> : int,
    <a href="#fld-design_params.k">k</a> : int,
    <a href="#fld-design_params.lambda">lambda</a> : int
  }
  type <a href="#type-aut_group">aut_group</a> = {
    <a href="#fld-aut_group.generators">generators</a> : Perm.t list,
    <a href="#fld-aut_group.order">order</a> : IntInf.int,
    <a href="#fld-aut_group.orbits">orbits</a> : int list list
  }
  val <a href="#val-fromblocks">fromBlocks</a> : int * int list list -&gt; t
  val <a href="#val-fromincidencematrix">fromIncidenceMatrix</a> : IntMat.t -&gt; t
  val <a href="#val-differenceset">differenceSet</a> : {<a href="#fld-differenceset.modulus">modulus</a> : int, <a href="#fld-differenceset.blocks">blocks</a> : int list list} -&gt; t
  val <a href="#val-steinertriple">steinerTriple</a> : int -&gt; t
  val <a href="#val-wittdesign">wittDesign</a> : int -&gt; t
  val <a href="#val-projectiveplane">projectivePlane</a> : int -&gt; t
  val <a href="#val-affineplane">affinePlane</a> : int -&gt; t
  val <a href="#val-numpoints">numPoints</a> : t -&gt; int
  val <a href="#val-numblocks">numBlocks</a> : t -&gt; int
  val <a href="#val-blocks">blocks</a> : t -&gt; int list list
  val <a href="#val-blocksizes">blockSizes</a> : t -&gt; int list
  val <a href="#val-pointdegrees">pointDegrees</a> : t -&gt; int list
  val <a href="#val-incidencematrix">incidenceMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-issimple">isSimple</a> : t -&gt; bool
  val <a href="#val-isuniform">isUniform</a> : t -&gt; int option
  val <a href="#val-isdesign">isDesign</a> : t * int -&gt; design_params option
  val <a href="#val-isbalanced">isBalanced</a> : t -&gt; design_params option
  val <a href="#val-issymmetric">isSymmetric</a> : t -&gt; bool
  val <a href="#val-issteiner">isSteiner</a> : t * int -&gt; bool
  val <a href="#val-designparameters">designParameters</a> : t -&gt; design_params option
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-complement">complement</a> : t -&gt; t
  val <a href="#val-derived">derived</a> : t * int -&gt; t
  val <a href="#val-residual">residual</a> : t * int -&gt; t
  val <a href="#val-restriction">restriction</a> : t * int list -&gt; t
  val <a href="#val-blockgraph">blockGraph</a> : t -&gt; GraphCsr.t
  val <a href="#val-incidencegraph">incidenceGraph</a> : t -&gt; GraphCsr.t
  val <a href="#val-pointgraph">pointGraph</a> : t -&gt; GraphCsr.t
  val <a href="#val-parallelclasses">parallelClasses</a> : t -&gt; int list list list
  val <a href="#val-resolution">resolution</a> : t -&gt; int list list list option
  val <a href="#val-isresolvable">isResolvable</a> : t -&gt; bool
  val <a href="#val-automorphismgroup">automorphismGroup</a> : t -&gt; aut_group
  val <a href="#val-isisomorphic">isIsomorphic</a> : t * t -&gt; Perm.t option
  val <a href="#val-canonicalform">canonicalForm</a> : t -&gt; t * Perm.t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable finite incidence structure on 1-based points `1..v` and blocks `1..b`.

### <a name="type-design_params"></a>`design_params`

```sml
type design_params = {
  t : int,
  v : int,
  k : int,
  lambda : int
}
```

Parameters of a `t-(v, k, lambda)` combinatorial block design.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-design_params.t"></a>`t` | `int` | Design strength `t >= 0`. |
| <a name="fld-design_params.v"></a>`v` | `int` | Number of points `v >= 0`. |
| <a name="fld-design_params.k"></a>`k` | `int` | Common block size `k`. |
| <a name="fld-design_params.lambda"></a>`lambda` | `int` | Number of blocks containing each [`t`](#type-t)\-subset of points. |

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = {
  generators : Perm.t list,
  order : IntInf.int,
  orbits : int list list
}
```

Automorphism group summary computed via [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty) using right-action [`Perm.t`](../../algebra/sig/PERM.md#type-t) generators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aut_group.generators"></a>`generators` | `Perm.t list` | Strong generating set acting on points `1..v` (or points + blocks). |
| <a name="fld-aut_group.order"></a>`order` | `IntInf.int` | Exact automorphism group order `\|Aut(D)\|`. |
| <a name="fld-aut_group.orbits"></a>`orbits` | `int list list` | Sorted disjoint orbits of the automorphism action. |

## Construction

### <a name="val-fromblocks"></a>`fromBlocks`

```sml
val fromBlocks : int * int list list -> t
```

`fromBlocks (v, blocks)` builds an incidence structure on points `1..v` from block point-lists.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v < 0` or any block entry lies outside `1..v`.

**Equivalents** Magma V2.30 `IncidenceStructure`, [`Design`](../str/Design.md).

### <a name="val-fromincidencematrix"></a>`fromIncidenceMatrix`

```sml
val fromIncidenceMatrix : IntMat.t -> t
```

`fromIncidenceMatrix m` builds an incidence structure from a `v`\-by-`b` 0-1 point-block incidence matrix.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry is not `0` or `1`.

**Equivalents** Magma V2.30 `IncidenceStructure`.

### <a name="val-differenceset"></a>`differenceSet`

```sml
val differenceSet : {modulus : int, blocks : int list list} -> t
```

`differenceSet {modulus, blocks}` develops cyclic base blocks modulo `modulus` into an incidence structure.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `modulus <= 0`.

**Equivalents** Magma V2.30 `DifferenceSet`, [`Design`](../str/Design.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-differenceset.modulus"></a>`modulus` | `int` |  |
| <a name="fld-differenceset.blocks"></a>`blocks` | `int list list` |  |

### <a name="val-steinertriple"></a>`steinerTriple`

```sml
val steinerTriple : int -> t
```

`steinerTriple v` constructs a Steiner triple system `STS(v)` (`2-(v, 3, 1)` design) for admissible `v = 1, 3 (mod 6)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v < 1` or `v mod 6` is not `1` or `3`, or `Budget` if `v` exceeds budget.

**Equivalents** Magma V2.30 `SteinerTripleSystem`.

### <a name="val-wittdesign"></a>`wittDesign`

```sml
val wittDesign : int -> t
```

`wittDesign n` constructs the classical Witt design on `n` points (`n in {9, 10, 11, 12, 21, 22, 23, 24}`).

Produces `S(5, 6, 12)`, `S(5, 8, 24)`, and their derived/punctured Mathieu designs.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n` is not a supported Witt order.

**Equivalents** Magma V2.30 `WittDesign`.

### <a name="val-projectiveplane"></a>`projectivePlane`

```sml
val projectivePlane : int -> t
```

`projectivePlane q` constructs the Desarguesian projective plane `PG(2, q)` as a `2-(q^2+q+1, q+1, 1)` design.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not a prime power, or `Budget` if `q` exceeds budget.

**Equivalents** Magma V2.30 `ProjectivePlane`.

### <a name="val-affineplane"></a>`affinePlane`

```sml
val affinePlane : int -> t
```

`affinePlane q` constructs the Desarguesian affine plane `AG(2, q)` as a `2-(q^2, q, 1)` design.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not a prime power, or `Budget` if `q` exceeds budget.

**Equivalents** Magma V2.30 `AffinePlane`.

## Inspection and t-design tests

### <a name="val-numpoints"></a>`numPoints`

```sml
val numPoints : t -> int
```

`numPoints d` returns the number of points `v`.

**Equivalents** Magma V2.30 `NumberOfPoints`.

### <a name="val-numblocks"></a>`numBlocks`

```sml
val numBlocks : t -> int
```

`numBlocks d` returns the number of blocks `b`.

**Equivalents** Magma V2.30 `NumberOfBlocks`.

### <a name="val-blocks"></a>`blocks`

```sml
val blocks : t -> int list list
```

`blocks d` returns the list of blocks as sorted 1-based point lists.

**Equivalents** Magma V2.30 `Blocks`.

### <a name="val-blocksizes"></a>`blockSizes`

```sml
val blockSizes : t -> int list
```

`blockSizes d` returns the list of cardinalities of all blocks of `d`.

**Equivalents** Magma V2.30 `BlockSizes`.

### <a name="val-pointdegrees"></a>`pointDegrees`

```sml
val pointDegrees : t -> int list
```

`pointDegrees d` returns the replication numbers `r_p` for points `1..v`.

**Equivalents** Magma V2.30 `PointDegrees`.

### <a name="val-incidencematrix"></a>`incidenceMatrix`

```sml
val incidenceMatrix : t -> IntMat.t
```

`incidenceMatrix d` returns the `v`\-by-`b` 0-1 point-block incidence matrix of `d`.

**Equivalents** Magma V2.30 `IncidenceMatrix`.

### <a name="val-issimple"></a>`isSimple`

```sml
val isSimple : t -> bool
```

`isSimple d` returns `true` iff `d` has no repeated blocks.

**Equivalents** Magma V2.30 `IsSimple`.

### <a name="val-isuniform"></a>`isUniform`

```sml
val isUniform : t -> int option
```

`isUniform d` returns `SOME k` iff every block has size `k`, or `NONE`.

### <a name="val-isdesign"></a>`isDesign`

```sml
val isDesign : t * int -> design_params option
```

`isDesign (d, strength)` checks whether `d` is a `t-(v, k, lambda)` design with `t = strength`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `strength < 0`.

**Equivalents** Magma V2.30 `IsDesign`.

### <a name="val-isbalanced"></a>`isBalanced`

```sml
val isBalanced : t -> design_params option
```

`isBalanced d` checks whether `d` is a balanced incomplete block design (2-design).

**Equivalents** Magma V2.30 `IsBalanced`.

### <a name="val-issymmetric"></a>`isSymmetric`

```sml
val isSymmetric : t -> bool
```

`isSymmetric d` returns `true` iff `d` is a balanced 2-design with `v = b`.

**Equivalents** Magma V2.30 `IsSymmetric`.

### <a name="val-issteiner"></a>`isSteiner`

```sml
val isSteiner : t * int -> bool
```

`isSteiner (d, strength)` returns `true` iff `d` is a `strength-(v, k, 1)` Steiner system.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `strength < 1`.

**Equivalents** Magma V2.30 `IsSteiner`.

### <a name="val-designparameters"></a>`designParameters`

```sml
val designParameters : t -> design_params option
```

`designParameters d` returns `SOME params` for the maximum strength [`t`](#type-t) at which `d` is a [`t`](#type-t)\-design, or `NONE`.

**Equivalents** Magma V2.30 `Parameters`.

## Derived structures and associated graphs

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual d` returns the dual incidence structure whose incidence matrix is the transpose of `incidenceMatrix d`.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-complement"></a>`complement`

```sml
val complement : t -> t
```

`complement d` replaces each block `B` with `{1..v} \ B`.

**Equivalents** Magma V2.30 `Complement`.

### <a name="val-derived"></a>`derived`

```sml
val derived : t * int -> t
```

`derived (d, p)` constructs the derived design at point `p`: blocks containing `p`, with `p` deleted.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is outside `1..v`.

**Equivalents** Magma V2.30 `Contraction`, `DerivedDesign`.

### <a name="val-residual"></a>`residual`

```sml
val residual : t * int -> t
```

`residual (d, p)` constructs the residual design at point `p`: blocks not containing `p`, on `{1..v} \ {p}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is outside `1..v`.

**Equivalents** Magma V2.30 `Residual`.

### <a name="val-restriction"></a>`restriction`

```sml
val restriction : t * int list -> t
```

`restriction (d, pts)` restricts `d` to the induced substructure on subset `pts` of `1..v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any point in `pts` is outside `1..v`.

**Equivalents** Magma V2.30 `Restriction`.

### <a name="val-blockgraph"></a>`blockGraph`

```sml
val blockGraph : t -> GraphCsr.t
```

`blockGraph d` returns the graph whose vertices are blocks of `d` joined iff they intersect non-trivially.

**Equivalents** Magma V2.30 `BlockGraph`.

### <a name="val-incidencegraph"></a>`incidenceGraph`

```sml
val incidenceGraph : t -> GraphCsr.t
```

`incidenceGraph d` returns the bipartite Levi incidence graph on `v + b` vertices (`0..v-1` points, `v..v+b-1` blocks).

**Equivalents** Magma V2.30 `IncidenceGraph`.

### <a name="val-pointgraph"></a>`pointGraph`

```sml
val pointGraph : t -> GraphCsr.t
```

`pointGraph d` returns the collinearity graph on `v` points joined iff some block contains both.

**Equivalents** Magma V2.30 `PointGraph`.

## Resolutions, canonical form, and automorphisms

### <a name="val-parallelclasses"></a>`parallelClasses`

```sml
val parallelClasses : t -> int list list list
```

`parallelClasses d` enumerates all parallel classes (partitions of `1..v` into disjoint blocks of `d`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if search exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `ParallelClasses`.

### <a name="val-resolution"></a>`resolution`

```sml
val resolution : t -> int list list list option
```

`resolution d` finds one resolution partitioning all blocks of `d` into parallel classes, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if search exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `HasResolution`, `Resolution`.

### <a name="val-isresolvable"></a>`isResolvable`

```sml
val isResolvable : t -> bool
```

`isResolvable d` returns `true` iff `d` admits a resolution into parallel classes.

**Equivalents** Magma V2.30 `IsResolvable`.

### <a name="val-automorphismgroup"></a>`automorphismGroup`

```sml
val automorphismGroup : t -> aut_group
```

`automorphismGroup d` computes the point automorphism group of `d` via colored Levi graph [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty).

**Equivalents** Magma V2.30 `AutomorphismGroup`, `PointGroup`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : t * t -> Perm.t option
```

`isIsomorphic (d1, d2)` finds a 1-based point bijection mapping `d1` onto `d2`, or `NONE` if non-isomorphic.

**Equivalents** Magma V2.30 `IsIsomorphic`.

### <a name="val-canonicalform"></a>`canonicalForm`

```sml
val canonicalForm : t -> t * Perm.t
```

`canonicalForm d` returns `(dCanon, perm)` where `dCanon` is the canonical relabeling of `d` under `perm`.

---

<sub>Generated by runedoc from lib/math/comb/design\_sig.sml; do not edit.</sub>
