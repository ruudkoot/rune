# signature MAGMA_DESIGN

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_DESIGN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph_sig.sml) |

## Synopsis

```sml
signature MAGMA_DESIGN
structure MagmaDesign :> MAGMA_DESIGN where type design = Design.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaDesign`](../str/MagmaDesign.md) | Magma V2.30 typed Incidence Structures and Designs compatibility facade (`H160`). | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |

Magma V2.30 Incidence Structures and Designs compatibility facade (`H160`).

**Equivalents** Magma V2.30 `H160` ([`IncidenceStructure`](#val-incidencestructure), [`DifferenceSet`](#val-differenceset),
[`SteinerTripleSystem`](#val-steinertriplesystem), [`WittDesign`](#val-wittdesign), [`ProjectivePlane`](#val-projectiveplane), [`AffinePlane`](#val-affineplane),
[`NumberOfPoints`](#val-numberofpoints), [`NumberOfBlocks`](#val-numberofblocks), [`Blocks`](#val-blocks), [`IncidenceMatrix`](#val-incidencematrix), [`IsDesign`](#val-isdesign),
[`IsBalanced`](#val-isbalanced), [`IsSymmetric`](#val-issymmetric), [`IsSteiner`](#val-issteiner), [`Parameters`](#val-parameters), [`Dual`](#val-dual), [`Complement`](#val-complement),
[`Contraction`](#val-contraction), [`Residual`](#val-residual), [`BlockGraph`](#val-blockgraph), [`IncidenceGraph`](#val-incidencegraph), [`ParallelClasses`](#val-parallelclasses),
[`Resolution`](#val-resolution), [`IsResolvable`](#val-isresolvable), [`AutomorphismGroup`](#val-automorphismgroup), [`IsIsomorphic`](#val-isisomorphic)).

## Interface

<pre>
signature MAGMA_DESIGN =
sig
  eqtype <a href="#type-design">design</a>
  type <a href="#type-design_params">design_params</a> = Design.design_params
  type <a href="#type-aut_group">aut_group</a> = Design.aut_group
  val <a href="#val-incidencestructure">IncidenceStructure</a> : int * int list list -&gt; design
  val <a href="#val-fromincidencematrix">FromIncidenceMatrix</a> : IntMat.t -&gt; design
  val <a href="#val-differenceset">DifferenceSet</a> : {<a href="#fld-differenceset.modulus">modulus</a> : int, <a href="#fld-differenceset.blocks">blocks</a> : int list list} -&gt; design
  val <a href="#val-steinertriplesystem">SteinerTripleSystem</a> : int -&gt; design
  val <a href="#val-wittdesign">WittDesign</a> : int -&gt; design
  val <a href="#val-projectiveplane">ProjectivePlane</a> : int -&gt; design
  val <a href="#val-affineplane">AffinePlane</a> : int -&gt; design
  val <a href="#val-numberofpoints">NumberOfPoints</a> : design -&gt; int
  val <a href="#val-numberofblocks">NumberOfBlocks</a> : design -&gt; int
  val <a href="#val-blocks">Blocks</a> : design -&gt; int list list
  val <a href="#val-blocksizes">BlockSizes</a> : design -&gt; int list
  val <a href="#val-pointdegrees">PointDegrees</a> : design -&gt; int list
  val <a href="#val-incidencematrix">IncidenceMatrix</a> : design -&gt; IntMat.t
  val <a href="#val-issimple">IsSimple</a> : design -&gt; bool
  val <a href="#val-isuniform">IsUniform</a> : design -&gt; int option
  val <a href="#val-isdesign">IsDesign</a> : design * int -&gt; design_params option
  val <a href="#val-isbalanced">IsBalanced</a> : design -&gt; design_params option
  val <a href="#val-issymmetric">IsSymmetric</a> : design -&gt; bool
  val <a href="#val-issteiner">IsSteiner</a> : design * int -&gt; bool
  val <a href="#val-parameters">Parameters</a> : design -&gt; design_params option
  val <a href="#val-dual">Dual</a> : design -&gt; design
  val <a href="#val-complement">Complement</a> : design -&gt; design
  val <a href="#val-contraction">Contraction</a> : design * int -&gt; design
  val <a href="#val-residual">Residual</a> : design * int -&gt; design
  val <a href="#val-restriction">Restriction</a> : design * int list -&gt; design
  val <a href="#val-blockgraph">BlockGraph</a> : design -&gt; GraphCsr.t
  val <a href="#val-incidencegraph">IncidenceGraph</a> : design -&gt; GraphCsr.t
  val <a href="#val-pointgraph">PointGraph</a> : design -&gt; GraphCsr.t
  val <a href="#val-parallelclasses">ParallelClasses</a> : design -&gt; int list list list
  val <a href="#val-resolution">Resolution</a> : design -&gt; int list list list option
  val <a href="#val-isresolvable">IsResolvable</a> : design -&gt; bool
  val <a href="#val-automorphismgroup">AutomorphismGroup</a> : design -&gt; aut_group
  val <a href="#val-isisomorphic">IsIsomorphic</a> : design * design -&gt; bool * Perm.t option
  val <a href="#val-canonicalform">CanonicalForm</a> : design -&gt; design * Perm.t
end
</pre>

### <a name="type-design"></a>`design`

```sml
eqtype design
```

Incidence structure / block design handle ([`Design.t`](../../../math/comb/sig/DESIGN.md#type-t), refined via `where type`).

### <a name="type-design_params"></a>`design_params`

```sml
type design_params = Design.design_params
```

`t-(v, k, lambda)` design parameter record ([`Design.design_params`](../../../math/comb/sig/DESIGN.md#type-design_params)).

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = Design.aut_group
```

Automorphism group summary ([`Design.aut_group`](../../../math/comb/sig/DESIGN.md#type-aut_group)).

### <a name="val-incidencestructure"></a>`IncidenceStructure`

```sml
val IncidenceStructure : int * int list list -> design
```

`IncidenceStructure (v, blocks)` builds an incidence structure on points `1..v`.

### <a name="val-fromincidencematrix"></a>`FromIncidenceMatrix`

```sml
val FromIncidenceMatrix : IntMat.t -> design
```

`FromIncidenceMatrix m` builds an incidence structure from 0-1 incidence matrix `m`.

### <a name="val-differenceset"></a>`DifferenceSet`

```sml
val DifferenceSet : {modulus : int, blocks : int list list} -> design
```

`DifferenceSet spec` develops cyclic base blocks `{modulus, blocks}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-differenceset.modulus"></a>`modulus` | `int` |  |
| <a name="fld-differenceset.blocks"></a>`blocks` | `int list list` |  |

### <a name="val-steinertriplesystem"></a>`SteinerTripleSystem`

```sml
val SteinerTripleSystem : int -> design
```

`SteinerTripleSystem v` constructs a Steiner triple system `STS(v)`.

### <a name="val-wittdesign"></a>`WittDesign`

```sml
val WittDesign : int -> design
```

`WittDesign n` constructs the classical Witt design on `n` points (`9..12`, `21..24`).

### <a name="val-projectiveplane"></a>`ProjectivePlane`

```sml
val ProjectivePlane : int -> design
```

`ProjectivePlane q` constructs `PG(2, q)` as a `2-(q^2+q+1, q+1, 1)` design.

### <a name="val-affineplane"></a>`AffinePlane`

```sml
val AffinePlane : int -> design
```

`AffinePlane q` constructs `AG(2, q)` as a `2-(q^2, q, 1)` design.

### <a name="val-numberofpoints"></a>`NumberOfPoints`

```sml
val NumberOfPoints : design -> int
```

`NumberOfPoints d` returns `v`.

### <a name="val-numberofblocks"></a>`NumberOfBlocks`

```sml
val NumberOfBlocks : design -> int
```

`NumberOfBlocks d` returns `b`.

### <a name="val-blocks"></a>`Blocks`

```sml
val Blocks : design -> int list list
```

`Blocks d` returns all blocks of `d`.

### <a name="val-blocksizes"></a>`BlockSizes`

```sml
val BlockSizes : design -> int list
```

`BlockSizes d` returns block cardinalities of `d`.

### <a name="val-pointdegrees"></a>`PointDegrees`

```sml
val PointDegrees : design -> int list
```

`PointDegrees d` returns point replication numbers of `d`.

### <a name="val-incidencematrix"></a>`IncidenceMatrix`

```sml
val IncidenceMatrix : design -> IntMat.t
```

`IncidenceMatrix d` returns the `v`\-by-`b` 0-1 incidence matrix of `d`.

### <a name="val-issimple"></a>`IsSimple`

```sml
val IsSimple : design -> bool
```

`IsSimple d` tests whether `d` has no repeated blocks.

### <a name="val-isuniform"></a>`IsUniform`

```sml
val IsUniform : design -> int option
```

`IsUniform d` returns `SOME k` iff every block has size `k`, else `NONE`.

### <a name="val-isdesign"></a>`IsDesign`

```sml
val IsDesign : design * int -> design_params option
```

`IsDesign (d, t)` checks whether `d` is a `t`\-design.

### <a name="val-isbalanced"></a>`IsBalanced`

```sml
val IsBalanced : design -> design_params option
```

`IsBalanced d` checks whether `d` is a BIBD (`2`\-design).

### <a name="val-issymmetric"></a>`IsSymmetric`

```sml
val IsSymmetric : design -> bool
```

`IsSymmetric d` tests whether `d` is a symmetric `2`\-design.

### <a name="val-issteiner"></a>`IsSteiner`

```sml
val IsSteiner : design * int -> bool
```

`IsSteiner (d, t)` tests whether `d` is a `t`\-Steiner system (`lambda = 1`).

### <a name="val-parameters"></a>`Parameters`

```sml
val Parameters : design -> design_params option
```

`Parameters d` returns parameters at the maximum design strength `t`, or `NONE`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : design -> design
```

`Dual d` returns the dual incidence structure of `d`.

### <a name="val-complement"></a>`Complement`

```sml
val Complement : design -> design
```

`Complement d` returns the complementary incidence structure of `d`.

### <a name="val-contraction"></a>`Contraction`

```sml
val Contraction : design * int -> design
```

`Contraction (d, p)` returns the derived design of `d` at point `p`.

### <a name="val-residual"></a>`Residual`

```sml
val Residual : design * int -> design
```

`Residual (d, p)` returns the residual design of `d` at point `p`.

### <a name="val-restriction"></a>`Restriction`

```sml
val Restriction : design * int list -> design
```

`Restriction (d, pts)` restricts `d` to subset `pts`.

### <a name="val-blockgraph"></a>`BlockGraph`

```sml
val BlockGraph : design -> GraphCsr.t
```

`BlockGraph d` returns the block intersection graph of `d`.

### <a name="val-incidencegraph"></a>`IncidenceGraph`

```sml
val IncidenceGraph : design -> GraphCsr.t
```

`IncidenceGraph d` returns the bipartite Levi incidence graph of `d`.

### <a name="val-pointgraph"></a>`PointGraph`

```sml
val PointGraph : design -> GraphCsr.t
```

`PointGraph d` returns the collinearity graph of `d`.

### <a name="val-parallelclasses"></a>`ParallelClasses`

```sml
val ParallelClasses : design -> int list list list
```

`ParallelClasses d` enumerates all parallel classes of `d`.

### <a name="val-resolution"></a>`Resolution`

```sml
val Resolution : design -> int list list list option
```

`Resolution d` finds one resolution of `d`, or `NONE`.

### <a name="val-isresolvable"></a>`IsResolvable`

```sml
val IsResolvable : design -> bool
```

`IsResolvable d` returns `true` iff `d` is resolvable.

### <a name="val-automorphismgroup"></a>`AutomorphismGroup`

```sml
val AutomorphismGroup : design -> aut_group
```

`AutomorphismGroup d` computes `Aut(d)` via [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty).

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : design * design -> bool * Perm.t option
```

`IsIsomorphic (d1, d2)` returns `(true, SOME perm)` if `d1` and `d2` are isomorphic, else `(false, NONE)`.

### <a name="val-canonicalform"></a>`CanonicalForm`

```sml
val CanonicalForm : design -> design * Perm.t
```

`CanonicalForm d` returns `(dCanon, perm)` for `d`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml; do not edit.</sub>
