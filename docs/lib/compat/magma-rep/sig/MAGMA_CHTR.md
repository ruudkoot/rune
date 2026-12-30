# signature MAGMA_CHTR

[Magma V2.30 Representation Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CHTR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/rep/magma\_chtr\_sig.sml](../../../../../lib/compat/magma/rep/magma_chtr_sig.sml) |

## Synopsis

```sml
signature MAGMA_CHTR
structure MagmaChtr :> MAGMA_CHTR where type 'g table = 'g CharTable.t and type chtr = CharTable.char_elt and type 'g brauer_table = 'g CharTable.brauer_table
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaChtr`](../str/MagmaChtr.md) | Typed Magma V2.30 finite-group character facade (`H100`: `AlgChtr`), dispatching directly to `CharTable`. | [lib/compat/magma/rep/magma\_chtr.sml](../../../../../lib/compat/magma/rep/magma_chtr.sml) |

Typed Magma V2.30 finite-group character facade (`H100`: `AlgChtr`),
wrapping [`CHAR_TABLE`](../../../math/rep/sig/CHAR_TABLE.md) Dixon-Schneider ordinary character tables, Brauer
tables, decomposition/Cartan matrices, `p`\-blocks, and Schur indices.

**Equivalents** Magma V2.30 `H100` (`Characters of Finite Groups`),
[`CharacterTable`](#val-charactertable), [`InnerProduct`](#val-innerproduct), [`IsIrreducible`](#val-isirreducible), [`Decomposition`](#val-decomposition),
[`Symmetrization`](#val-symmetrization), [`Indicator`](#val-indicator), [`Induction`](#val-induction), [`Restriction`](#val-restriction),
[`PermutationCharacter`](#val-permutationcharacter), [`Kernel`](#val-kernel), [`Centre`](#val-centre), [`Determinant`](#val-determinant),
[`GaloisConjugate`](#val-galoisconjugate), [`BrauerCharacterTable`](#val-brauercharactertable), [`DecompositionMatrix`](#val-decompositionmatrix),
[`CartanMatrix`](#val-cartanmatrix), [`Blocks`](#val-blocks), [`SchurIndex`](#val-schurindex), [`RationalCharacterTable`](#val-rationalcharactertable).

## Contents

[Types](#types) &middot;
[Ordinary character tables and character ring operations](#ordinary-character-tables-and-character-ring-operations) &middot;
[Brauer tables, blocks, Schur indices, and rational characters](#brauer-tables-blocks-schur-indices-and-rational-characters)

## Interface

<pre>
signature MAGMA_CHTR =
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
  type <a href="#type-cyc_val">cyc_val</a> = {
    <a href="#fld-cyc_val.conductor">conductor</a> : int,
    <a href="#fld-cyc_val.coeffs">coeffs</a> : Rational.t vector
  }
  type 'g <a href="#type-table">table</a>
  type <a href="#type-chtr">chtr</a>
  type 'g <a href="#type-brauer_table">brauer_table</a>
  type <a href="#type-p_block">p_block</a> = {
    <a href="#fld-p_block.blockid">blockId</a> : int,
    <a href="#fld-p_block.defect">defect</a> : int,
    <a href="#fld-p_block.ordinaryindices">ordinaryIndices</a> : int list,
    <a href="#fld-p_block.brauerindices">brauerIndices</a> : int list
  }
  val <a href="#val-charactertable">CharacterTable</a> : budget -&gt; 'g RingCtx.group_ctx * 'g list -&gt; 'g table
  val <a href="#val-charactertableperm">CharacterTablePerm</a> : budget -&gt; Perm.t list -&gt; Perm.t table
  val <a href="#val-irreducibles">Irreducibles</a> : 'g table -&gt; chtr vector
  val <a href="#val-characterdegrees">CharacterDegrees</a> : 'g table -&gt; (int * int) list
  val <a href="#val-innerproduct">InnerProduct</a> : 'g table * chtr * chtr -&gt; cyc_val
  val <a href="#val-isirreducible">IsIrreducible</a> : 'g table * chtr -&gt; bool
  val <a href="#val-decomposition">Decomposition</a> : 'g table * chtr -&gt; (int * IntInf.int) list
  val <a href="#val-tensorproduct">TensorProduct</a> : chtr * chtr -&gt; chtr
  val <a href="#val-symmetrization">Symmetrization</a> : 'g table * chtr * int list -&gt; chtr
  val <a href="#val-indicator">Indicator</a> : 'g table * chtr -&gt; int
  val <a href="#val-kernel">Kernel</a> : 'g table * chtr -&gt; int list
  val <a href="#val-centre">Centre</a> : 'g table * chtr -&gt; int list
  val <a href="#val-determinant">Determinant</a> : 'g table * chtr -&gt; chtr
  val <a href="#val-galoisconjugate">GaloisConjugate</a> : 'g table * chtr * int -&gt; chtr
  val <a href="#val-permutationcharacter">PermutationCharacter</a> : 'g table * ('g -&gt; int) -&gt; chtr
  val <a href="#val-induction">Induction</a> : 'h table * 'g table * ('h -&gt; 'g) * chtr -&gt; chtr
  val <a href="#val-restriction">Restriction</a> : 'g table * 'h table * ('h -&gt; 'g) * chtr -&gt; chtr
  val <a href="#val-brauercharactertable">BrauerCharacterTable</a> : budget -&gt; 'g table * IntInf.int * Random.gen -&gt; 'g brauer_table * Random.gen
  val <a href="#val-decompositionmatrix">DecompositionMatrix</a> : 'g brauer_table -&gt; IntMat.t
  val <a href="#val-cartanmatrix">CartanMatrix</a> : 'g brauer_table -&gt; IntMat.t
  val <a href="#val-blocks">Blocks</a> : 'g brauer_table -&gt; p_block list
  val <a href="#val-schurindex">SchurIndex</a> : budget -&gt; 'g table * int -&gt; int * (IntInf.int * int) list * int
  val <a href="#val-rationalcharactertable">RationalCharacterTable</a> : budget -&gt; 'g table -&gt; IntInf.int vector vector * int vector * int vector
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

### <a name="type-cyc_val"></a>`cyc_val`

```sml
type cyc_val = {
  conductor : int,
  coeffs : Rational.t vector
}
```

Exact cyclotomic value matching [`CHAR_TABLE.cyc_val`](../../../math/rep/sig/CHAR_TABLE.md#type-cyc_val).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cyc_val.conductor"></a>`conductor` | `int` |  |
| <a name="fld-cyc_val.coeffs"></a>`coeffs` | `Rational.t vector` |  |

### <a name="type-table"></a>`table`

```sml
type 'g table
```

Ordinary character table handle ([`CHAR_TABLE.t`](../../../math/rep/sig/CHAR_TABLE.md#type-t), refined via `where type`).

### <a name="type-chtr"></a>`chtr`

```sml
type chtr
```

Class function / character ([`CHAR_TABLE.char_elt`](../../../math/rep/sig/CHAR_TABLE.md#type-char_elt), refined via `where type`).

### <a name="type-brauer_table"></a>`brauer_table`

```sml
type 'g brauer_table
```

Brauer character table handle ([`CHAR_TABLE.brauer_table`](../../../math/rep/sig/CHAR_TABLE.md#type-brauer_table), refined via `where type`).

### <a name="type-p_block"></a>`p_block`

```sml
type p_block = {
  blockId : int,
  defect : int,
  ordinaryIndices : int list,
  brauerIndices : int list
}
```

Modular `p`\-block descriptor matching [`CHAR_TABLE.p_block`](../../../math/rep/sig/CHAR_TABLE.md#type-p_block).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-p_block.blockid"></a>`blockId` | `int` |  |
| <a name="fld-p_block.defect"></a>`defect` | `int` |  |
| <a name="fld-p_block.ordinaryindices"></a>`ordinaryIndices` | `int list` |  |
| <a name="fld-p_block.brauerindices"></a>`brauerIndices` | `int list` |  |

## Ordinary character tables and character ring operations

### <a name="val-charactertable"></a>`CharacterTable`

```sml
val CharacterTable : budget -> 'g RingCtx.group_ctx * 'g list -> 'g table
```

`CharacterTable bdg (gCtx, gens)` computes the Dixon-Schneider ordinary character table of `<gens>`.

### <a name="val-charactertableperm"></a>`CharacterTablePerm`

```sml
val CharacterTablePerm : budget -> Perm.t list -> Perm.t table
```

`CharacterTablePerm bdg gens` computes the ordinary character table of permutation group `<gens>`.

### <a name="val-irreducibles"></a>`Irreducibles`

```sml
val Irreducibles : 'g table -> chtr vector
```

`Irreducibles tbl` returns all irreducible ordinary characters of `tbl`.

### <a name="val-characterdegrees"></a>`CharacterDegrees`

```sml
val CharacterDegrees : 'g table -> (int * int) list
```

`CharacterDegrees tbl` returns `(degree, count)` pairs for `tbl`.

### <a name="val-innerproduct"></a>`InnerProduct`

```sml
val InnerProduct : 'g table * chtr * chtr -> cyc_val
```

`InnerProduct (tbl, a, b)` returns `<a, b>_G`.

### <a name="val-isirreducible"></a>`IsIrreducible`

```sml
val IsIrreducible : 'g table * chtr -> bool
```

`IsIrreducible (tbl, a)` tests whether `a` is an irreducible character of `tbl`.

### <a name="val-decomposition"></a>`Decomposition`

```sml
val Decomposition : 'g table * chtr -> (int * IntInf.int) list
```

`Decomposition (tbl, a)` decomposes virtual character `a` into `(irredIdx, multiplicity)` pairs.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : chtr * chtr -> chtr
```

`TensorProduct (a, b)` returns the pointwise product character `a * b`.

### <a name="val-symmetrization"></a>`Symmetrization`

```sml
val Symmetrization : 'g table * chtr * int list -> chtr
```

`Symmetrization (tbl, a, partition)` computes the Schur symmetrization of `a` by `partition`.

### <a name="val-indicator"></a>`Indicator`

```sml
val Indicator : 'g table * chtr -> int
```

`Indicator (tbl, a)` returns the Frobenius-Schur indicator `nu_2(a)` in `{~1, 0, 1}`.

### <a name="val-kernel"></a>`Kernel`

```sml
val Kernel : 'g table * chtr -> int list
```

`Kernel (tbl, a)` returns the class indices lying in `ker(a)`.

### <a name="val-centre"></a>`Centre`

```sml
val Centre : 'g table * chtr -> int list
```

`Centre (tbl, a)` returns the class indices lying in `Z(a)`.

### <a name="val-determinant"></a>`Determinant`

```sml
val Determinant : 'g table * chtr -> chtr
```

`Determinant (tbl, a)` returns the linear determinant character `det(a)`.

### <a name="val-galoisconjugate"></a>`GaloisConjugate`

```sml
val GaloisConjugate : 'g table * chtr * int -> chtr
```

`GaloisConjugate (tbl, a, k)` returns the `k`\-th Galois conjugate of `a`.

### <a name="val-permutationcharacter"></a>`PermutationCharacter`

```sml
val PermutationCharacter : 'g table * ('g -> int) -> chtr
```

`PermutationCharacter (tbl, fixedCount)` constructs the permutation character `g |-> fixedCount g`.

### <a name="val-induction"></a>`Induction`

```sml
val Induction : 'h table * 'g table * ('h -> 'g) * chtr -> chtr
```

`Induction (subTbl, grpTbl, embed, chi)` computes `Ind_H^G(chi)`.

### <a name="val-restriction"></a>`Restriction`

```sml
val Restriction : 'g table * 'h table * ('h -> 'g) * chtr -> chtr
```

`Restriction (grpTbl, subTbl, embed, chi)` computes `Res_H^G(chi)`.

## Brauer tables, blocks, Schur indices, and rational characters

### <a name="val-brauercharactertable"></a>`BrauerCharacterTable`

```sml
val BrauerCharacterTable : budget -> 'g table * IntInf.int * Random.gen -> 'g brauer_table * Random.gen
```

`BrauerCharacterTable bdg (tbl, p, rng)` computes the `p`\-modular Brauer table of `tbl`.

### <a name="val-decompositionmatrix"></a>`DecompositionMatrix`

```sml
val DecompositionMatrix : 'g brauer_table -> IntMat.t
```

`DecompositionMatrix bt` returns the integer decomposition matrix `D` of Brauer table `bt`.

### <a name="val-cartanmatrix"></a>`CartanMatrix`

```sml
val CartanMatrix : 'g brauer_table -> IntMat.t
```

`CartanMatrix bt` returns the Cartan matrix `C = D^T * D` of Brauer table `bt`.

### <a name="val-blocks"></a>`Blocks`

```sml
val Blocks : 'g brauer_table -> p_block list
```

`Blocks bt` returns the `p`\-blocks of Brauer table `bt`.

### <a name="val-schurindex"></a>`SchurIndex`

```sml
val SchurIndex : budget -> 'g table * int -> int * (IntInf.int * int) list * int
```

`SchurIndex bdg (tbl, idx)` returns `(rationalIndex, localIndices, realIndex)` for `idx`\-th irreducible.

### <a name="val-rationalcharactertable"></a>`RationalCharacterTable`

```sml
val RationalCharacterTable : budget -> 'g table -> IntInf.int vector vector * int vector * int vector
```

`RationalCharacterTable bdg tbl` returns `(irreds, schurIndices, orbitSizes)` over `Q`.

---

<sub>Generated by runedoc from lib/compat/magma/rep/magma\_chtr\_sig.sml; do not edit.</sub>
