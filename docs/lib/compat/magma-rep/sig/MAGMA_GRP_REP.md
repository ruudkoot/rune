# signature MAGMA_GRP_REP

[Magma V2.30 Representation Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_REP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/rep/magma\_grp\_rep\_sig.sml](../../../../../lib/compat/magma/rep/magma_grp_rep_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_REP
structure MagmaGrpRep :> MAGMA_GRP_REP where type ('g, 'k) rep = ('g, 'k) GrpRep.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpRep`](../str/MagmaGrpRep.md) | Typed Magma V2.30 abstract group representation facade (`H103`: `GrpRep`, new in V2.29), dispatching directly to `GrpRep`. | [lib/compat/magma/rep/magma\_grp\_rep.sml](../../../../../lib/compat/magma/rep/magma_grp_rep.sml) |

Typed Magma V2.30 abstract group representation facade (`H103`: [`GrpRep`](../../../math/rep/str/GrpRep.md),
new in V2.29), wrapping [`GRP_REP`](../../../math/rep/sig/GRP_REP.md) over arbitrary [`RingCtx.group_ctx`](../../../math/algebra/sig/RING_CTX.md#type-group_ctx) and
[`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx).

**Equivalents** Magma V2.30 `H103` (`Group Representations`), [`Representation`](#val-representation),
[`Degree`](#val-degree), [`Character`](#val-character), [`DirectSum`](#val-directsum), [`TensorProduct`](#val-tensorproduct), [`Dual`](#val-dual),
[`ExteriorPower`](#val-exteriorpower), [`SymmetricPower`](#val-symmetricpower), [`Restriction`](#val-restriction), [`Induction`](#val-induction), [`Inflation`](#val-inflation),
`IsIrreducible`, `IsEquivalent`, `Decomposition`, [`HomomorphismSpace`](#val-homomorphismspace).

## Contents

[Types](#types) &middot;
[Construction, operations, hom spaces, and decomposition](#construction-operations-hom-spaces-and-decomposition)

## Interface

<pre>
signature MAGMA_GRP_REP =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type ('g, 'k) <a href="#type-rep">rep</a>
  val <a href="#val-representation">Representation</a> :
      'g RingCtx.group_ctx * 'k RingCtx.field_ctx * int * 'g list * ('g, 'k MatCtx.mat) MathMap.hom
      -&gt; ('g, 'k) rep
  val <a href="#val-trivialrepresentation">TrivialRepresentation</a> : 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list -&gt; ('g, 'k) rep
  val <a href="#val-permutationrepresentation">PermutationRepresentation</a> : 'k RingCtx.field_ctx * int * Perm.t list -&gt; (Perm.t, 'k) rep
  val <a href="#val-degree">Degree</a> : ('g, 'k) rep -&gt; int
  val <a href="#val-evaluate">Evaluate</a> : ('g, 'k) rep * 'g -&gt; 'k MatCtx.mat
  val <a href="#val-character">Character</a> : ('g, 'k) rep -&gt; 'g -&gt; 'k
  val <a href="#val-directsum">DirectSum</a> : ('g, 'k) rep list -&gt; ('g, 'k) rep
  val <a href="#val-tensorproduct">TensorProduct</a> : ('g, 'k) rep * ('g, 'k) rep -&gt; ('g, 'k) rep
  val <a href="#val-dual">Dual</a> : ('g, 'k) rep -&gt; ('g, 'k) rep
  val <a href="#val-exteriorpower">ExteriorPower</a> : budget -&gt; ('g, 'k) rep * int -&gt; ('g, 'k) rep
  val <a href="#val-symmetricpower">SymmetricPower</a> : budget -&gt; ('g, 'k) rep * int -&gt; ('g, 'k) rep
  val <a href="#val-restriction">Restriction</a> : ('g, 'k) rep * 'h RingCtx.group_ctx * 'h list * ('h -&gt; 'g) -&gt; ('h, 'k) rep
  val <a href="#val-induction">Induction</a> :
      budget
      -&gt; ('h, 'k) rep * 'g RingCtx.group_ctx
         * {<a href="#fld-induction.groupgens">groupGens</a> : 'g list, <a href="#fld-induction.cosetreps">cosetReps</a> : 'g vector, <a href="#fld-induction.insub">inSub</a> : 'g -&gt; bool, <a href="#fld-induction.tosub">toSub</a> : 'g -&gt; 'h}
      -&gt; ('g, 'k) rep
  val <a href="#val-inflation">Inflation</a> : ('q, 'k) rep * 'g RingCtx.group_ctx * 'g list * ('g -&gt; 'q) -&gt; ('g, 'k) rep
  val <a href="#val-homomorphismspace">HomomorphismSpace</a> : budget -&gt; ('g, 'k) rep * ('g, 'k) rep -&gt; 'k MatCtx.mat list
  val <a href="#val-isirreduciblefinite">IsIrreducibleFinite</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; Random.gen * ('g, 'k) rep
      -&gt; bool MathError.verified * Random.gen
  val <a href="#val-isequivalentfinite">IsEquivalentFinite</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * ('g, 'k) rep * ('g, 'k) rep
      -&gt; bool * 'k MatCtx.mat option * Random.gen
  val <a href="#val-decompositionfinite">DecompositionFinite</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * ('g, 'k) rep
      -&gt; ('g, 'k) rep list * 'k MatCtx.mat * Random.gen
  val <a href="#val-decompositionmaschke">DecompositionMaschke</a> :
      budget -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list)
      -&gt; ('g, 'k) rep -&gt; ('g, 'k) rep list * 'k MatCtx.mat
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra and representation budget matching [`NCALG_BUDGET.t`](../../../math/ncalg/sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-rep"></a>`rep`

```sml
type ('g, 'k) rep
```

Group representation handle ([`GRP_REP.t`](../../../math/rep/sig/GRP_REP.md#type-t), refined via `where type`).

## Construction, operations, hom spaces, and decomposition

### <a name="val-representation"></a>`Representation`

```sml
val Representation :
    'g RingCtx.group_ctx * 'k RingCtx.field_ctx * int * 'g list * ('g, 'k MatCtx.mat) MathMap.hom
    -> ('g, 'k) rep
```

`Representation (gCtx, fCtx, deg, gens, hom)` builds a degree-`deg` representation from `hom : G -> GL_deg(K)`.

### <a name="val-trivialrepresentation"></a>`TrivialRepresentation`

```sml
val TrivialRepresentation : 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list -> ('g, 'k) rep
```

`TrivialRepresentation (gCtx, fCtx, gens)` constructs the 1-dimensional trivial representation.

### <a name="val-permutationrepresentation"></a>`PermutationRepresentation`

```sml
val PermutationRepresentation : 'k RingCtx.field_ctx * int * Perm.t list -> (Perm.t, 'k) rep
```

`PermutationRepresentation (fCtx, deg, gens)` constructs the permutation representation on `K^deg`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : ('g, 'k) rep -> int
```

`Degree r` returns the representation degree `n`.

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : ('g, 'k) rep * 'g -> 'k MatCtx.mat
```

`Evaluate (r, g)` evaluates `rho(g) in GL_n(K)`.

### <a name="val-character"></a>`Character`

```sml
val Character : ('g, 'k) rep -> 'g -> 'k
```

`Character r` returns the trace function `g |-> tr(rho(g))`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : ('g, 'k) rep list -> ('g, 'k) rep
```

`DirectSum reps` builds the block-diagonal direct sum `(+) reps`.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : ('g, 'k) rep * ('g, 'k) rep -> ('g, 'k) rep
```

`TensorProduct (r1, r2)` builds the Kronecker tensor product `r1 (x) r2`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : ('g, 'k) rep -> ('g, 'k) rep
```

`Dual r` builds the contragredient dual representation `(rho(g)^-1)^T`.

### <a name="val-exteriorpower"></a>`ExteriorPower`

```sml
val ExteriorPower : budget -> ('g, 'k) rep * int -> ('g, 'k) rep
```

`ExteriorPower bdg (r, k)` constructs `Lambda^k(r)`.

### <a name="val-symmetricpower"></a>`SymmetricPower`

```sml
val SymmetricPower : budget -> ('g, 'k) rep * int -> ('g, 'k) rep
```

`SymmetricPower bdg (r, k)` constructs `Sym^k(r)`.

### <a name="val-restriction"></a>`Restriction`

```sml
val Restriction : ('g, 'k) rep * 'h RingCtx.group_ctx * 'h list * ('h -> 'g) -> ('h, 'k) rep
```

`Restriction (r, subCtx, subGens, embed)` restricts `r` along `embed : H -> G`.

### <a name="val-induction"></a>`Induction`

```sml
val Induction :
    budget
    -> ('h, 'k) rep * 'g RingCtx.group_ctx
       * {groupGens : 'g list, cosetReps : 'g vector, inSub : 'g -> bool, toSub : 'g -> 'h}
    -> ('g, 'k) rep
```

`Induction bdg (subRep, grpCtx, args)` induces `subRep` from subgroup coset transversals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-induction.groupgens"></a>`groupGens` | `'g list` |  |
| <a name="fld-induction.cosetreps"></a>`cosetReps` | `'g vector` |  |
| <a name="fld-induction.insub"></a>`inSub` | `'g -> bool` |  |
| <a name="fld-induction.tosub"></a>`toSub` | `'g -> 'h` |  |

### <a name="val-inflation"></a>`Inflation`

```sml
val Inflation : ('q, 'k) rep * 'g RingCtx.group_ctx * 'g list * ('g -> 'q) -> ('g, 'k) rep
```

`Inflation (quotRep, grpCtx, grpGens, proj)` inflates `quotRep` along `proj : G -> Q`.

### <a name="val-homomorphismspace"></a>`HomomorphismSpace`

```sml
val HomomorphismSpace : budget -> ('g, 'k) rep * ('g, 'k) rep -> 'k MatCtx.mat list
```

`HomomorphismSpace bdg (r1, r2)` returns a matrix basis of `Hom_G(r1, r2)`.

### <a name="val-isirreduciblefinite"></a>`IsIrreducibleFinite`

```sml
val IsIrreducibleFinite :
    budget -> 'k RingCtx.finite_field_ctx -> MathError.rand_mode
    -> Random.gen * ('g, 'k) rep
    -> bool MathError.verified * Random.gen
```

`IsIrreducibleFinite bdg ffCtx mode (rng, r)` decides irreducibility over finite field `ffCtx`.

### <a name="val-isequivalentfinite"></a>`IsEquivalentFinite`

```sml
val IsEquivalentFinite :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * ('g, 'k) rep * ('g, 'k) rep
    -> bool * 'k MatCtx.mat option * Random.gen
```

`IsEquivalentFinite bdg ffCtx (rng, r1, r2)` returns `(true, SOME P, rng')` iff `r1` and `r2` are equivalent.

### <a name="val-decompositionfinite"></a>`DecompositionFinite`

```sml
val DecompositionFinite :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * ('g, 'k) rep
    -> ('g, 'k) rep list * 'k MatCtx.mat * Random.gen
```

`DecompositionFinite bdg ffCtx (rng, r)` returns `(summands, basisMat, rng')` over finite field `ffCtx`.

### <a name="val-decompositionmaschke"></a>`DecompositionMaschke`

```sml
val DecompositionMaschke :
    budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
    -> ('g, 'k) rep -> ('g, 'k) rep list * 'k MatCtx.mat
```

`DecompositionMaschke bdg factorPoly r` returns `(summands, basisMat)` for semisimple `r`.

---

<sub>Generated by runedoc from lib/compat/magma/rep/magma\_grp\_rep\_sig.sml; do not edit.</sub>
